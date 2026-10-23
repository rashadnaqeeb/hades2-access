-- What text the game has put on each screen component, and which
-- components it has faded out.
--
-- The game never keeps the text it shows: it calls CreateTextBox with a
-- component id, a text id and the data the engine fills placeholders from
-- (LuaKey and LuaValue), and later ModifyTextBox to change it. The engine
-- does the filling, out of Lua's reach. So the mod records those calls, per
-- component id, and fills the text itself (core.gametext) when it is read.
-- This covers every screen alike: what a boon button shows, an info panel
-- updated on hover, the silent tooltips a screen hangs on a button.
--
-- Screens also hide a button by fading it to nothing (SetAlpha) rather than
-- disabling it, so the last fade asked of each component is kept too.
--
-- Records are keyed by component id and dropped when the game destroys the
-- component or its text. The data tables recorded are the game's own
-- display data, the same ones the engine holds for the text it draws.

local message = require("core.message")

local textboxes = {}

-- Bound the records (combat text on world objects is recorded too).
local MAX_RECORDS = 3000

-- The records: component id -> list of boxes, with .changed; their count;
-- and a count of every change (each list keeps it at its last change, so a
-- reader can ask what changed since a moment). Kept on the Lua host, which
-- outlives module reloads, so a reload keeps an open screen's text; a fresh
-- Lua environment (a save load) starts empty.
-- Labels are kept as label id -> the id of the thing they float over
-- (owners), with their count (owned).
local S = { records = {}, count = 0, serial = 0, alpha = {}, owners = {}, owned = 0 }

local function transparent(color)
    return type(color) == "table" and color[4] == 0
end

local function new_box(args)
    return {
        text = args.Text,
        raw = args.RawText,
        description = args.UseDescription == true,
        key = args.LuaKey,
        value = args.LuaValue,
        hidden = transparent(args.Color),
        faded = false,
    }
end

-- Drops a component's text: all of it, or with `affect` only the boxes
-- showing that text id (the game's AffectText).
local function drop_text(id, affect)
    local boxes = S.records[id]
    if not boxes then
        return
    end
    if affect ~= nil then
        for i = #boxes, 1, -1 do
            if boxes[i].text == affect then
                table.remove(boxes, i)
            end
        end
        S.serial = S.serial + 1
        boxes.changed = S.serial
        return
    end
    S.records[id] = nil
    S.count = S.count - 1
end

-- A destroyed component: its text, its fade and its owner.
local function forget(id)
    S.alpha[id] = nil
    if S.owners[id] then
        S.owners[id] = nil
        S.owned = S.owned - 1
    end
    drop_text(id)
end

-- Keeps only the records of components on open screens and of labels.
local function prune()
    local kept, kept_count = {}, 0
    for id in pairs(S.owners) do
        if S.records[id] then
            kept[id] = S.records[id]
            kept_count = kept_count + 1
        end
    end
    for _, screen in pairs(rawget(_G, "ActiveScreens") or {}) do
        for _, component in pairs(type(screen) == "table" and screen.Components or {}) do
            local id = type(component) == "table" and component.Id
            if id and S.records[id] and not kept[id] then
                kept[id] = S.records[id]
                kept_count = kept_count + 1
            end
        end
    end
    S.records, S.count = kept, kept_count
end

-- Forgets the owners of labels that never got text (a blank obstacle
-- used for an animation, or one left behind by a room change).
local function prune_owners()
    local owners, owned = {}, 0
    for id, owner in pairs(S.owners) do
        if S.records[id] then
            owners[id] = owner
            owned = owned + 1
        end
    end
    S.owners, S.owned = owners, owned
end

local function on_create(args)
    local id = type(args) == "table" and args.Id
    if not id then
        return
    end
    local boxes = S.records[id]
    if not boxes then
        if S.count >= MAX_RECORDS then
            prune()
        end
        boxes = {}
        S.records[id] = boxes
        S.count = S.count + 1
    end
    boxes[#boxes + 1] = new_box(args)
    S.serial = S.serial + 1
    boxes.changed = S.serial
end

local function modify(id, args)
    local boxes = S.records[id]
    if not boxes then
        if args.Text == nil and args.RawText == nil then
            return
        end
        on_create(setmetatable({ Id = id }, { __index = args }))
        return
    end
    -- A component's text is changed through its id: with AffectText, the
    -- box showing that text id; else, with several boxes, the first visible
    -- one is the one a screen updates.
    local box = nil
    if args.AffectText ~= nil then
        for _, candidate in ipairs(boxes) do
            if candidate.text == args.AffectText then
                box = candidate
                break
            end
        end
        if not box then
            return
        end
    else
        box = boxes[1]
        for _, candidate in ipairs(boxes) do
            if not candidate.hidden then
                box = candidate
                break
            end
        end
    end
    S.serial = S.serial + 1
    boxes.changed = S.serial
    if not box then
        return
    end
    if args.Text ~= nil or args.RawText ~= nil then
        box.text, box.raw = args.Text, args.RawText
    end
    if args.UseDescription ~= nil then
        box.description = args.UseDescription == true
    end
    if args.LuaKey ~= nil then
        box.key = args.LuaKey
    end
    if args.LuaValue ~= nil then
        box.value = args.LuaValue
    end
    if args.Color ~= nil then
        box.hidden = transparent(args.Color)
    end
    if args.ColorTarget ~= nil then
        box.hidden = transparent(args.ColorTarget)
    end
    if args.FadeTarget ~= nil then
        for _, each in ipairs(boxes) do
            each.faded = args.FadeTarget == 0
        end
    end
end

local function each_id(args, fn)
    if type(args) ~= "table" then
        return
    end
    if args.Id then
        fn(args.Id)
    end
    if type(args.Ids) == "table" then
        for _, id in ipairs(args.Ids) do
            fn(id)
        end
    end
end

-- Installs the wraps. host: the Lua host (its wrap function).
function textboxes.load(host)
    host.textboxes = host.textboxes or { records = {}, count = 0, serial = 0 }
    S = host.textboxes
    S.alpha = S.alpha or {}
    S.owners = S.owners or {}
    S.owned = S.owned or 0
    host.wrap("CreateTextBox", {
        after = function(_, args)
            on_create(args)
        end,
    })
    host.wrap("ModifyTextBox", {
        after = function(_, args)
            each_id(args, function(id)
                modify(id, args)
            end)
        end,
    })
    host.wrap("SetAlpha", {
        after = function(_, args)
            if type(args) == "table" and type(args.Fraction) == "number" then
                each_id(args, function(id)
                    S.alpha[id] = args.Fraction
                end)
            end
        end,
    })
    -- A label is a blank obstacle spawned at a thing in the world, with
    -- text put on it later: a timer over the mailbox or the cauldron, a
    -- chat bubble over a shade. Floating combat text uses
    -- BlankObstacleNoTimeModifier and is not a label.
    host.wrap("SpawnObstacle", {
        after = function(results, args)
            local id = results[1]
            if type(args) == "table" and args.Name == "BlankObstacle" and args.DestinationId ~= nil
                and type(id) == "number" and id > 0 then
                if S.owned >= MAX_RECORDS then
                    prune_owners()
                end
                if not S.owners[id] then
                    S.owned = S.owned + 1
                end
                S.owners[id] = args.DestinationId
            end
        end,
    })
    host.wrap("DestroyTextBox", {
        after = function(_, args)
            each_id(args, function(id)
                drop_text(id, args.AffectText)
            end)
        end,
    })
    host.wrap("Destroy", {
        after = function(_, args)
            each_id(args, forget)
        end,
    })
end

-- The change count now (see changed_since).
function textboxes.serial()
    return S.serial
end

-- Whether a component's text changed after the change count was `mark`.
function textboxes.changed_since(id, mark)
    local boxes = id and S.records[id]
    return boxes ~= nil and (boxes.changed or 0) > mark
end

-- The last fade asked of a component (0 to 1), or nil if none was seen.
function textboxes.alpha(id)
    return id and S.alpha[id]
end

-- The labels floating over a thing in the world (object id), as Messages
-- in the order they were made: the text shown on each, none faded out.
function textboxes.labels(owner)
    local ids = {}
    for id, of in pairs(S.owners) do
        if of == owner and S.alpha[id] ~= 0 then
            ids[#ids + 1] = id
        end
    end
    table.sort(ids)
    local labels = {}
    for _, id in ipairs(ids) do
        local box = textboxes.shown(id)
        if box then
            labels[#labels + 1] = textboxes.message(box)
        end
    end
    return labels
end

-- The boxes recorded on a component, or an empty list.
function textboxes.boxes(id)
    return id and S.records[id] or {}
end

-- The text a component shows, as its last box, or nil when it is faded,
-- silent or blank (info panels blank an unused slot with " "). A number is
-- text too (a count, drawn as written).
function textboxes.shown(id)
    local boxes = textboxes.boxes(id)
    local box = boxes[#boxes]
    if box and not box.faded and not box.hidden
        and (type(box.text) == "number" or type(box.text) == "string" and box.text:find("[^ ]")) then
        return box
    end
    return nil
end

-- A box's text as a Message. A box given RawText (written-out text, such as
-- a dialogue line with no text entry) and no text id reads as written, as
-- does a number.
function textboxes.message(box)
    if box.text == nil and box.raw ~= nil then
        return message.raw(box.raw)
    end
    if type(box.text) == "number" then
        return message.raw(tostring(box.text))
    end
    local data = nil
    if box.value ~= nil then
        data = { [box.key or "TooltipData"] = box.value }
    end
    return message.game(box.text or "", { description = box.description, data = data, literal = true })
end

-- Whether two boxes in a row are one stat line: the same text id drawn as
-- its name and then its description ("Damage:" "+30%"), both shown or
-- both silent. A boon's title and description look the same, so a reader
-- of boons (mod.ui.trait) pairs only after the description.
function textboxes.stat_pair(box, next_box)
    return next_box ~= nil and next_box.text == box.text and not box.description and next_box.description
        and next_box.hidden == box.hidden and not next_box.faded
end

-- A stat line's text: the two boxes joined.
function textboxes.stat_line(box, next_box)
    return message.join("words", textboxes.message(box), textboxes.message(next_box))
end

-- A component's text as lines: { visible = { Message... }, hidden = {
-- Message... } }, a stat line (textboxes.stat_pair) as one line. Faded
-- boxes are left out.
function textboxes.lines(id)
    local visible, hidden = {}, {}
    local boxes = textboxes.boxes(id)
    local i = 1
    while i <= #boxes do
        local box = boxes[i]
        local next_box = boxes[i + 1]
        if not box.faded and (box.text ~= nil or box.raw ~= nil) then
            local target = box.hidden and hidden or visible
            if textboxes.stat_pair(box, next_box) then
                target[#target + 1] = textboxes.stat_line(box, next_box)
                i = i + 1
            else
                target[#target + 1] = textboxes.message(box)
            end
        end
        i = i + 1
    end
    return { visible = visible, hidden = hidden }
end

-- All of a component's visible text as one Message.
function textboxes.text(id)
    return message.join("list", table.unpack(textboxes.lines(id).visible))
end

function textboxes.describe()
    return "text box records: " .. S.count
end

return textboxes
