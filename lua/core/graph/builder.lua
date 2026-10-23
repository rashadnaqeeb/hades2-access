-- Building a screen's navigation graph.
--
-- A screen declares its controls afresh from live game state on every
-- build (immediate mode); the render a build produces is used once and
-- thrown away. Only the cursor (core.graph.keygraph's state) persists. The
-- idea comes from wotr-access, which took it from Tanglebeep and Factorio
-- Access's key-graph.lua. Every control is reached with the four
-- directions alone, as on a d-pad.
--
-- Two ways to place controls, freely mixed:
-- - Menu mode: rows of controls, wired automatically: left and right within
--   a row, up and down between consecutive rows. Two rows sharing a row key
--   keep the column moving vertically. A control added outside a row is a
--   row of its own, so a plain list needs no rows.
-- - Raw mode: node() and connect() for any topology (grids).
-- - columns(): side-by-side lists (a screen's items, its buttons beside).
-- - grid(): rows of cells moved through as the game's own grids are, with
--   no "n of m" (counts tell little in a grid).
-- Beside these:
-- - context(key, label) ... pop() wraps controls in a level that cannot be
--   focused, announced when focus enters it from outside ("Boons, list").
-- - group(key, control) ... pop() adds a focusable header that expands and
--   collapses with right and left; its children exist only while it is
--   expanded. Expansion is kept in the cursor state, never by the screen.
--
-- A control is a table (see core.graph.controls for the usual kinds):
--   parts       list of announcement parts { kind, text, live } (required);
--               text is a Message, a string, or a function returning one
--               or nil, called each time it is spoken
--   type        control type (core.graph.controls.types), or nil
--   ref         a value naming the game thing this control stands for (a
--               component id), by which the cursor finds it again
--   source      function returning the snapshot the parts read (see
--               core.graph.controls)
--   land_group  rows of one list: when the focused row vanishes, focus
--               lands on the nearest survivor of the same group
--   activate    function for the confirm button
--   adjust      function(sign) for left and right (sliders); they then
--               adjust instead of moving
--   feedback    function(snapshot) returning what to say after activate
--               or adjust
--   land        function called when focus lands here (moving the game's
--               cursor to match)
-- Keys are strings, unique within one build.

local builder = {}

local Builder = {}
Builder.__index = Builder

-- expanded: the cursor state's set of expanded group keys (key -> true).
function builder.new(expanded)
    return setmetatable({
        expanded = expanded or {},
        rows = {},
        row_of = {}, -- node -> its menu row (raw nodes have none)
        declared = {}, -- every node in declaration order
        raw_edges = {},
        nodes = {}, -- key -> node
        parents = {}, -- frames { node, suppressed }
        open_row = nil,
        start_key = nil,
    }, Builder)
end

local function current_parent(self)
    local frame = self.parents[#self.parents]
    return frame and frame.node
end

local function suppressed(self)
    local frame = self.parents[#self.parents]
    return frame ~= nil and frame.suppressed
end

-- Contexts and groups -----------------------------------------------------------

-- A level that cannot be focused, announced when focus enters it from
-- outside. options: role (a Message spoken after the label), positions
-- (false: its children get no "n of m"). Its key is scoped by the
-- enclosing level, so the same label in two places stays distinct.
function Builder:context(key, label, options)
    options = options or {}
    local parent = current_parent(self)
    local parts = { { kind = "label", text = label } }
    if options.role then
        parts[2] = { kind = "role", text = options.role }
    end
    local node = {
        key = "ctx:" .. (parent and parent.key or "") .. "/" .. key,
        control = { parts = parts },
        parent = parent,
        focusable = false,
        no_child_positions = options.positions == false,
    }
    self.parents[#self.parents + 1] = { node = node, suppressed = suppressed(self) }
    return self
end

-- Closes the innermost context or group.
function Builder:pop()
    assert(#self.parents > 0, "graph: no context or group to close")
    self.parents[#self.parents] = nil
    return self
end

local function make_node(self, key, control)
    assert(type(key) == "string" or type(key) == "number", "graph: a control needs a string key")
    key = tostring(key)
    assert(type(control) == "table" and type(control.parts) == "table" and #control.parts > 0,
        "graph: control " .. key .. " needs at least one part")
    assert(not self.nodes[key], "graph: duplicate control key " .. key)
    local node = {
        key = key,
        ref = control.ref,
        control = control,
        parent = current_parent(self),
        focusable = true,
        edges = {},
    }
    self.nodes[key] = node
    self.declared[#self.declared + 1] = node
    return node
end

local function add_row(self, row)
    self.rows[#self.rows + 1] = row
    for _, node in ipairs(row.items) do
        self.row_of[node] = row
    end
end

-- A focusable header whose children (declared until pop) exist only while
-- it is expanded. expanded: true or false to decide here, nil to use the
-- cursor's expansion set (default collapsed).
function Builder:group(key, control, expanded)
    assert(not self.open_row, "graph: cannot start a group inside a row")
    key = tostring(key)
    if expanded == nil then
        expanded = self.expanded[key] == true
    end
    local header = nil
    if not suppressed(self) then
        header = make_node(self, key, control)
        header.expandable = true
        header.expanded = expanded
        add_row(self, { items = { header } })
    end
    self.parents[#self.parents + 1] = {
        node = header or current_parent(self),
        suppressed = suppressed(self) or not expanded,
    }
    return self
end

-- Where focus starts when the cursor has nowhere to be (default: the
-- selected control, else the first).
function Builder:start(key)
    self.start_key = key
    return self
end

-- Menu mode -----------------------------------------------------------------------

-- Opens a row. Rows sharing a non-nil key keep the column moving up and down
-- (into a shorter row, its last control). options: positions (false: its
-- controls get no "n of m").
function Builder:row(key, options)
    assert(not self.open_row, "graph: a row is already open")
    self.open_row = { key = key, items = {}, positions = not (options and options.positions == false) }
    return self
end

function Builder:end_row()
    local row = assert(self.open_row, "graph: no row to end")
    self.open_row = nil
    if #row.items > 0 then
        add_row(self, row)
    end
    return self
end

-- Adds a control to the open row, or as a row of its own.
function Builder:add(key, control)
    if suppressed(self) then
        return self
    end
    local node = make_node(self, key, control)
    if self.open_row then
        local items = self.open_row.items
        items[#items + 1] = node
    else
        add_row(self, { items = { node } })
    end
    return self
end

-- A grid: rows, each a list of { key, control }, top first. Left and right
-- move within a row, up and down to the same column of the next row (or
-- its last control, when shorter); the rows above and below wire to it as
-- to any menu row. key names the grid. Its controls get no "n of m".
function Builder:grid(key, rows)
    for _, cells in ipairs(rows) do
        self:row("grid:" .. key, { positions = false })
        for _, cell in ipairs(cells) do
            self:add(cell.key, cell.control)
        end
        self:end_row()
    end
    return self
end

-- Raw mode ----------------------------------------------------------------------------

-- Adds a control with no automatic wiring; wire it with connect().
function Builder:node(key, control)
    if not suppressed(self) then
        make_node(self, key, control)
    end
    return self
end

-- An edge from one control to another in a direction ("up", "down", "left",
-- "right"), with an optional label (a Message) spoken when it is crossed.
-- Edges naming controls that were not declared are dropped.
function Builder:connect(from, dir, to, label)
    self.raw_edges[#self.raw_edges + 1] = { from = tostring(from), dir = dir, to = tostring(to), label = label }
    return self
end

-- Side-by-side lists: each column a list of { key, control }. Up and down
-- move within a column; left and right go back to where the cursor last
-- was in the next column, else to the same row (or the last control of a
-- shorter column). Each column is numbered on its own. Empty columns are
-- skipped. key names this set of columns, keeping each column's place. A
-- column with a label (a Message) is a context: the label is spoken when
-- focus enters the column, and is never a stop itself. options.wrap: left
-- from the first column goes to the last, right from the last to the first.
function Builder:columns(key, columns, options)
    local wrap = options and options.wrap
    local placed = {}
    for c, column in ipairs(columns) do
        if #column > 0 and not suppressed(self) then
            local parent = current_parent(self)
            local heading = nil
            if column.label then
                heading = {
                    key = "ctx:" .. (parent and parent.key or "") .. "/" .. key .. "#" .. c,
                    control = { parts = { { kind = "label", text = column.label } } },
                    parent = parent,
                    focusable = false,
                }
            end
            local nodes = {}
            for _, entry in ipairs(column) do
                local node = make_node(self, entry.key, entry.control)
                node.parent = heading or node.parent
                node.lane = key .. "#" .. c
                nodes[#nodes + 1] = node
            end
            placed[#placed + 1] = nodes
        end
    end
    for c, nodes in ipairs(placed) do
        for r, node in ipairs(nodes) do
            if r > 1 then
                node.edges.up = { to = nodes[r - 1].key }
            end
            if r < #nodes then
                node.edges.down = { to = nodes[r + 1].key }
            end
            local left, right = placed[c - 1], placed[c + 1]
            if wrap and #placed > 1 then
                left = left or placed[#placed]
                right = right or placed[1]
            end
            if left then
                node.edges.left = { to = left[math.min(r, #left)].key, lane = left[1].lane }
            end
            if right then
                node.edges.right = { to = right[math.min(r, #right)].key, lane = right[1].lane }
            end
            if #nodes > 1 then
                node.index, node.count = r, #nodes
            end
        end
    end
    return self
end

-- Building ------------------------------------------------------------------------------

local function vertical_target(from, to, pos)
    if from.key ~= nil and from.key == to.key then
        return (to.items[pos] or to.items[#to.items]).key
    end
    return to.items[1].key
end

-- Up and down between consecutive rows; left and right within a row. Rows
-- chain only while no raw node is declared between them (stitch() wires
-- those seams), so a raw block between rows stays reachable.
local function wire_rows(self)
    local segments = {}
    local segment = nil
    for _, node in ipairs(self.declared) do
        local row = self.row_of[node]
        if row then
            if not segment then
                segment = {}
                segments[#segments + 1] = segment
            end
            if segment[#segment] ~= row then
                segment[#segment + 1] = row
            end
        else
            segment = nil
        end
    end
    for _, rows in ipairs(segments) do
        for r, row in ipairs(rows) do
            for pos, node in ipairs(row.items) do
                if r > 1 then
                    node.edges.up = { to = vertical_target(row, rows[r - 1], pos) }
                end
                if r < #rows then
                    node.edges.down = { to = vertical_target(row, rows[r + 1], pos) }
                end
                if pos > 1 then
                    node.edges.left = { to = row.items[pos - 1].key }
                end
                if pos < #row.items then
                    node.edges.right = { to = row.items[pos + 1].key }
                end
            end
        end
    end
end

-- Where menu rows and raw nodes meet, fills the missing vertical edges
-- across each seam, never overriding the raw nodes' own wiring.
local function stitch(self)
    local nodes = self.declared
    for i = 2, #nodes do
        local prev, cur = nodes[i - 1], nodes[i]
        local prev_menu, cur_menu = self.row_of[prev] ~= nil, self.row_of[cur] ~= nil
        if prev_menu and not cur_menu then
            if not cur.edges.up then
                local row = self.row_of[prev]
                for _, cell in ipairs(row.items) do
                    cell.edges.down = cell.edges.down or { to = cur.key }
                end
                cur.edges.up = { to = row.items[1].key }
            end
        elseif cur_menu and not prev_menu then
            local row = self.row_of[cur]
            local bottom = nil
            local j = i - 1
            while j >= 1 and not self.row_of[nodes[j]] do
                if not nodes[j].edges.down then
                    bottom = nodes[j]
                    break
                end
                j = j - 1
            end
            if bottom then
                bottom.edges.down = { to = row.items[1].key }
                for _, cell in ipairs(row.items) do
                    cell.edges.up = cell.edges.up or { to = bottom.key }
                end
            end
        end
    end
end

local function stamp(siblings)
    if #siblings < 2 then
        return
    end
    for i, node in ipairs(siblings) do
        node.index = i
        node.count = #siblings
    end
end

-- "n of m": a row of several controls is numbered within the row; a
-- control alone on its row is numbered among the controls sharing its
-- parent and land group (a list of boons and the buttons below it count
-- apart). Raw nodes and rows made without positions (grids) get none.
local function stamp_positions(self)
    local groups, order = {}, {}
    for _, row in ipairs(self.rows) do
        if #row.items > 1 then
            if row.positions ~= false then
                stamp(row.items)
            end
        elseif row.positions ~= false then
            local node = row.items[1]
            if not (node.parent and node.parent.no_child_positions) then
                local group_key = (node.parent and node.parent.key or "") .. "\0"
                    .. tostring(node.control.land_group or "")
                local list = groups[group_key]
                if not list then
                    list = {}
                    groups[group_key] = list
                    order[#order + 1] = group_key
                end
                list[#list + 1] = node
            end
        end
    end
    for _, key in ipairs(order) do
        stamp(groups[key])
    end
end

-- Finishes the build: a render { nodes = key -> node, order = nodes in
-- declaration order, start = key }, or nil when nothing was declared.
function Builder:build()
    assert(not self.open_row, "graph: a row was left open")
    if #self.declared == 0 then
        return nil
    end
    wire_rows(self)
    for _, edge in ipairs(self.raw_edges) do
        local from = self.nodes[edge.from]
        if from and self.nodes[edge.to] then
            from.edges[edge.dir] = { to = edge.to, label = edge.label }
        end
    end
    stitch(self)
    stamp_positions(self)
    local start = self.start_key and self.nodes[tostring(self.start_key)] and tostring(self.start_key)
    return {
        nodes = self.nodes,
        order = self.declared,
        start = start or self.declared[1].key,
    }
end

return builder
