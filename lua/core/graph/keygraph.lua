-- The navigation engine over a graph rebuilt on every operation.
--
-- A key graph holds a render function (returning a render from
-- core.graph.builder, or nil) and a cursor state, the only thing kept
-- between renders. Every operation renders afresh and reconciles the cursor
-- into the new render first, so the graph always matches the game. The
-- engine never speaks: moves return what happened and the navigator
-- (core.graph.navigator) decides what to say.
--
-- Reconcile finds the focused control again, in order:
-- 1. the same game thing (the control's ref), even if its key changed;
-- 2. the same key, even if the game table behind it was rebuilt;
-- 3. the nearest survivor of the vanished control's land group, next row
--    first, then the previous;
-- 4. the nearest survivor walking the previous order backwards;
-- 5. the selected control (the equipped one, the current option), else the
--    start control.
--
-- The order is "down-right": from the start, go right until stuck, queueing
-- each down edge; controls never reached follow in declaration order.

local keygraph = {}

-- A fresh cursor state.
function keygraph.state()
    return {
        cur = nil, -- { key, ref } of the focused control
        order = nil, -- keys in the previous render's order
        land_group = nil, -- the focused control's land group
        lanes = {}, -- column (builder columns) -> the control last focused in it
        expanded = {}, -- group key -> true while expanded
    }
end

local Graph = {}
Graph.__index = Graph

function keygraph.new(render_fn, state)
    return setmetatable({ render_fn = render_fn, state = state or keygraph.state(), current = nil }, Graph)
end

local function index_of(order, key)
    for i, k in ipairs(order) do
        if k == key then
            return i
        end
    end
    return nil
end

local function safe_call(fn, ...)
    local ok, value = pcall(fn, ...)
    return ok and value or nil
end

local function part_text(part, snapshot)
    local text = part.text
    if type(text) == "function" then
        text = safe_call(text, snapshot)
    end
    if text == nil then
        return nil
    end
    text = tostring(text)
    return text ~= "" and text or nil
end

-- The control a fresh screen lands on: one with a non-empty "selected"
-- part (the equipped item, the current option), else nil.
function keygraph.selected(render)
    for _, node in ipairs(render.order) do
        for _, part in ipairs(node.control.parts) do
            if part.kind == "selected" then
                local source = node.control.source
                if part_text(part, source and safe_call(source)) then
                    return node
                end
            end
        end
    end
    return nil
end

function keygraph.compute_order(render)
    local order, seen = {}, {}
    local fringe = { render.start }
    local i = 1
    while i <= #fringe do
        local key = fringe[i]
        while key and not seen[key] do
            seen[key] = true
            order[#order + 1] = key
            local node = render.nodes[key]
            if not node then
                break
            end
            if node.edges.down then
                fringe[#fringe + 1] = node.edges.down.to
            end
            key = node.edges.right and node.edges.right.to
        end
        i = i + 1
    end
    for _, node in ipairs(render.order) do
        if not seen[node.key] then
            seen[node.key] = true
            order[#order + 1] = node.key
        end
    end
    return order
end

local function remember(state, node)
    state.cur = { key = node.key, ref = node.ref }
    if node.lane then
        state.lanes[node.lane] = node.key
    end
    state.land_group = node.control.land_group
end

local function group_survivor(render, state, index)
    local key = state.order[index]
    local node = key and render.nodes[key]
    if node and node.control.land_group == state.land_group then
        return node.key
    end
    return nil
end

function keygraph.reconcile(render, state)
    local old = state.cur
    local resolved = nil
    if old then
        if old.ref ~= nil then
            for _, node in ipairs(render.order) do
                if rawequal(node.ref, old.ref) then
                    resolved = node.key
                    break
                end
            end
        end
        if not resolved and render.nodes[old.key] then
            resolved = old.key
        end
        local old_index = state.order and index_of(state.order, old.key)
        if not resolved and old_index and state.land_group ~= nil then
            for offset = 1, #state.order do
                resolved = group_survivor(render, state, old_index + offset)
                    or group_survivor(render, state, old_index - offset)
                if resolved then
                    break
                end
            end
        end
        if not resolved and old_index then
            for i = old_index, 1, -1 do
                if render.nodes[state.order[i]] then
                    resolved = state.order[i]
                    break
                end
            end
        end
    end
    if not resolved then
        resolved = (keygraph.selected(render) or render.nodes[render.start]).key
    end
    remember(state, render.nodes[resolved])
    state.order = keygraph.compute_order(render)
end

-- Renders and reconciles. False when the render is empty.
function Graph:rerender()
    local render = self.render_fn()
    if not render or not next(render.nodes) then
        self.current = nil
        return false
    end
    self.current = render
    keygraph.reconcile(render, self.state)
    return true
end

-- The focused node in the current render, or nil.
function Graph:node()
    local cur = self.state.cur
    return self.current and cur and self.current.nodes[cur.key] or nil
end

function Graph:set(node)
    remember(self.state, node)
end

-- A move's result: { moved, from, to, label } (label: the crossed edge's).
local function result(from)
    return { moved = false, from = from, to = from }
end

-- One step in a direction.
function Graph:move(dir)
    if not self:rerender() then
        return result(nil)
    end
    local node = self:node()
    local res = result(node)
    local edge = node and node.edges[dir]
    local dest = edge and self.current.nodes[edge.to]
    -- Into another column: back to where the cursor was in it.
    if edge and edge.lane then
        local remembered = self.current.nodes[self.state.lanes[edge.lane] or ""]
        if remembered and remembered.lane == edge.lane then
            dest = remembered
        end
    end
    if not dest or dest == node then
        return res
    end
    self:set(dest)
    res.to, res.moved, res.label = dest, true, edge.label
    return res
end

-- Moves as far as the edges in one direction go: the top or bottom of a
-- list, or of a column in columns and tables (their up and down edges
-- stay in the column). A loop of edges stops where it would come back.
function Graph:jump(dir)
    if not self:rerender() then
        return result(nil)
    end
    local node = self:node()
    local res = result(node)
    local dest, seen = node, {}
    while dest and not seen[dest] do
        seen[dest] = true
        local edge = dest.edges[dir]
        local next_node = edge and self.current.nodes[edge.to]
        if not next_node or seen[next_node] then
            break
        end
        dest = next_node
    end
    if not dest or dest == node then
        return res
    end
    self:set(dest)
    res.to, res.moved = dest, true
    return res
end

-- Whether a node is a group or inside one.
function keygraph.in_tree(node)
    while node do
        if node.expandable then
            return true
        end
        node = node.parent
    end
    return false
end

local function first_child(render, group)
    for _, node in ipairs(render.order) do
        if node.parent == group then
            return node
        end
    end
    return nil
end

-- Right on a group: expand it, or step into an expanded one. Returns a kind
-- ("expanded", "collapsed", "empty", "descended", "ascended", "leaf" or
-- nil when this is not a tree) and, for steps, a move result.
function Graph:tree_right()
    if not self:rerender() then
        return nil
    end
    local node = self:node()
    if not node then
        return nil
    end
    if node.expandable and not node.expanded then
        self.state.expanded[node.key] = true
        if not self:rerender() then
            return nil
        end
        local header = self.current.nodes[node.key]
        if header and not first_child(self.current, header) then
            self.state.expanded[node.key] = nil
            self:rerender()
            return "empty"
        end
        return "expanded"
    end
    if node.expandable and node.expanded then
        local child = first_child(self.current, node)
        if not child then
            return "leaf"
        end
        self:set(child)
        return "descended", { moved = true, from = node, to = child }
    end
    return keygraph.in_tree(node) and "leaf" or nil
end

-- Left on an expanded group collapses it; elsewhere in a tree, steps out to
-- the nearest focusable parent.
function Graph:tree_left()
    if not self:rerender() then
        return nil
    end
    local node = self:node()
    if not node then
        return nil
    end
    if node.expandable and node.expanded then
        self.state.expanded[node.key] = nil
        self:rerender()
        return "collapsed"
    end
    local parent = node.parent
    while parent do
        if parent.focusable and self.current.nodes[parent.key] then
            local target = self.current.nodes[parent.key]
            self:set(target)
            return "ascended", { moved = true, from = node, to = target }
        end
        parent = parent.parent
    end
    return keygraph.in_tree(node) and "leaf" or nil
end

-- Runs a behavior of the focused control (such as activate) after a
-- fresh render. Returns the node if it had the behavior.
function Graph:invoke(name, ...)
    if not self:rerender() then
        return nil
    end
    local node = self:node()
    local fn = node and node.control[name]
    if not fn then
        return nil
    end
    fn(...)
    return node
end

return keygraph
