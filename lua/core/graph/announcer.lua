-- What is spoken when focus lands on a control.
--
-- A landing is described by diffing the old and new focus paths: each
-- control's chain of parents (contexts and groups) and the control itself.
-- Levels both paths share stay silent; newly entered levels are read
-- outermost first, then the control: "Boons, list, Zeus boon, rare". A move
-- to a sibling reads just the control, and stepping from a group into its
-- own child reads just the child.
--
-- A control's own readout is its effective parts: the parts its control
-- type gives every control of the type (the role word), overridden by the
-- control's parts of the same kind, in the type's order, filtered by the
-- player's settings, with the expanded or collapsed state of a group and
-- the "n of m" position at the type's "position" slot. Parts whose text is nil or empty are silent, which
-- is how states such as "selected" say nothing when false.
--
-- Parts of the "tooltips" kind (explanations of terms used in the text)
-- are not part of the readout: deferred() gives them, for the navigator to
-- speak after a pause.
--
-- A control with a source (core.graph.controls) is read from one snapshot
-- per readout. A part whose function fails is silent and reported, so one
-- broken part never silences the rest.
--
-- Everything returned is a core.message Message, resolved when spoken.

local message = require("core.message")

local announcer = {}

-- Hooks the mod sets (all optional):
-- position(index, count) -> Message; expansion(expanded) -> Message;
-- filter(type, part) -> false to silence a part; report(context, err) for
-- a part or source that failed.
local hooks = {}

function announcer.configure(options)
    hooks = options or {}
end

local function to_message(value)
    if value == nil then
        return nil
    end
    if message.is(value) then
        return value
    end
    return message.raw(value)
end

local function report(context, err)
    if hooks.report then
        hooks.report(context, err)
    end
end

-- A node's snapshot for one readout (its control's source), or nil.
function announcer.snapshot(node)
    local source = node.control.source
    if not source then
        return nil
    end
    local ok, snapshot = xpcall(source, debug.traceback)
    if not ok then
        report("source of " .. tostring(node.key), snapshot)
        return nil
    end
    return snapshot
end

-- A part's current text as a Message, or nil. snapshot: the node's
-- snapshot (announcer.snapshot), passed to a part function.
function announcer.part_text(part, snapshot)
    local text = part.text
    if type(text) == "function" then
        local ok, value = xpcall(text, debug.traceback, snapshot)
        if not ok then
            report("part " .. tostring(part.kind), value)
            return nil
        end
        text = value
    end
    return to_message(text)
end

local function has_kind(parts, kind)
    if kind == nil then
        return false
    end
    for _, part in ipairs(parts) do
        if part.kind == kind then
            return true
        end
    end
    return false
end

local function order_index(order, kind)
    if kind ~= nil then
        for i, k in ipairs(order) do
            if k == kind then
                return i
            end
        end
    end
    return #order + 1
end

-- The control's parts as spoken: type parts merged in, ordered, filtered.
function announcer.effective_parts(node)
    local control = node.control
    local type_ = control.type
    local parts = {}
    if type_ and type_.parts then
        for _, part in ipairs(type_.parts) do
            if not has_kind(control.parts, part.kind) then
                parts[#parts + 1] = part
            end
        end
    end
    for _, part in ipairs(control.parts) do
        parts[#parts + 1] = part
    end
    if type_ and type_.order and #parts > 1 then
        local keyed = {}
        for i, part in ipairs(parts) do
            keyed[i] = { rank = order_index(type_.order, part.kind), index = i, part = part }
        end
        table.sort(keyed, function(a, b)
            if a.rank ~= b.rank then
                return a.rank < b.rank
            end
            return a.index < b.index
        end)
        for i, entry in ipairs(keyed) do
            parts[i] = entry.part
        end
    end
    if hooks.filter then
        local kept = {}
        for _, part in ipairs(parts) do
            if hooks.filter(type_, part) ~= false then
                kept[#kept + 1] = part
            end
        end
        parts = kept
    end
    return parts
end

local POSITION_PROBE = { kind = "position" }

-- Kinds spoken after a pause rather than in the readout.
local DEFERRED = { tooltips = true }

-- The "n of m" for a node, or nil.
local function auto_position(node)
    if node.count and node.count > 1 and hooks.position and not has_kind(node.control.parts, "position")
        and not (hooks.filter and hooks.filter(node.control.type, POSITION_PROBE) == false) then
        return hooks.position(node.index, node.count)
    end
    return nil
end

-- A control's own readout, or nil if it has nothing to say. The expanded
-- state and the "n of m" go where the type's order puts "position" (before
-- a long description), else last.
function announcer.leaf(node)
    local order = node.control.type and node.control.type.order
    local slot = order and order_index(order, "position") or math.huge
    local tail = {}
    if node.expandable and hooks.expansion then
        tail[#tail + 1] = hooks.expansion(node.expanded == true)
    end
    tail[#tail + 1] = auto_position(node)
    local snapshot = announcer.snapshot(node)
    local pieces = {}
    local placed = false
    for _, part in ipairs(announcer.effective_parts(node)) do
        if DEFERRED[part.kind] then
            goto continue
        end
        if not placed and order and order_index(order, part.kind) > slot then
            placed = true
            for _, piece in ipairs(tail) do
                pieces[#pieces + 1] = piece
            end
        end
        pieces[#pieces + 1] = announcer.part_text(part, snapshot)
        ::continue::
    end
    if not placed then
        for _, piece in ipairs(tail) do
            pieces[#pieces + 1] = piece
        end
    end
    local joined = message.join("list", table.unpack(pieces, 1, #pieces))
    if joined:resolve() == "" then
        return nil
    end
    return joined
end

-- What a control says after a pause (its tooltips), or nil.
function announcer.deferred(node)
    local snapshot = announcer.snapshot(node)
    local pieces = {}
    for _, part in ipairs(announcer.effective_parts(node)) do
        if DEFERRED[part.kind] then
            pieces[#pieces + 1] = announcer.part_text(part, snapshot)
        end
    end
    local joined = message.join("list", table.unpack(pieces, 1, #pieces))
    if joined:resolve() == "" then
        return nil
    end
    return joined
end

-- The first part's text, resolved: the control's label.
function announcer.label(node)
    local first = node.control.parts[1]
    local text = first and announcer.part_text(first, announcer.snapshot(node))
    return text and text:resolve() or nil
end

local function path_of(node)
    local path = {}
    while node do
        table.insert(path, 1, node)
        node = node.parent
    end
    return path
end

-- The keys of a node's levels, outermost first: what compose needs to know
-- of where focus was, kept between frames instead of the node.
function announcer.path(node)
    local keys = {}
    for i, level in ipairs(path_of(node)) do
        keys[i] = level.key
    end
    return keys
end

-- A level is skipped when the next level's readout starts with its label
-- (a section named like the one control inside it).
local function duplicates_next(label, next_label)
    if not label or not next_label or label == "" then
        return false
    end
    if next_label:sub(1, #label) ~= label then
        return false
    end
    local after = next_label:sub(#label + 1, #label + 1)
    return after == "" or after == ","
end

-- The readout for landing on `to` from the levels in `from_path`
-- (announcer.path of where focus was; nil: from nothing, so the whole path
-- is read), led by the crossed edge's label if any.
function announcer.compose(from_path, to, edge_label)
    if not to then
        return nil
    end
    local to_path = path_of(to)
    from_path = from_path or {}
    local shared = 0
    while shared < #from_path and shared < #to_path and from_path[shared + 1] == to_path[shared + 1].key do
        shared = shared + 1
    end
    local pieces = { edge_label }
    if shared >= #to_path then
        pieces[#pieces + 1] = announcer.leaf(to)
    else
        for j = shared + 1, #to_path do
            local level = to_path[j]
            local skip = j < #to_path and duplicates_next(announcer.label(level), announcer.label(to_path[j + 1]))
            if not skip then
                pieces[#pieces + 1] = announcer.leaf(level)
            end
        end
    end
    local joined = message.join("list", table.unpack(pieces, 1, #to_path + 2))
    if joined:resolve() == "" then
        return nil
    end
    return joined
end

return announcer
