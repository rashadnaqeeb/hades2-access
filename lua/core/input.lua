-- Input actions: what the player's keys do in the mod.
--
-- An action has an id (such as "speech.repeat"), a category, the chords
-- bound to it, and what it does. Which categories are live is decided every
-- frame from what is on screen, most specific first (global last); a chord
-- belongs to the first live category that binds it, so the same chord can
-- mean different things in different places. Chords match exactly: Ctrl+R
-- does not fire an action bound to R.
--
-- Controller buttons and stick directions are chords too, by their pad
-- names (core.keys.pad), with no modifiers.
--
-- Every live chord is also kept from the game (the swallow spec the native
-- layer applies), so a key does one thing, never the mod's and the game's
-- both. Held keys repeat as the system repeats them, only for actions marked
-- repeats; the controller does not repeat, so mod.input does.

local keys = require("core.keys")

local input = {}

local Registry = {}
Registry.__index = Registry

function input.new()
    return setmetatable({ actions = {}, by_id = {} }, Registry)
end

-- spec: { id, category, perform = function(), repeats = bool, bindings = { chord strings } }
function Registry:add(spec)
    assert(spec.id and spec.category and spec.perform, "input: an action needs id, category and perform")
    assert(not self.by_id[spec.id], "input: duplicate action " .. spec.id)
    local action = {
        id = spec.id,
        category = spec.category,
        perform = spec.perform,
        repeats = spec.repeats == true,
        default_bindings = spec.bindings or {},
        chords = {},
    }
    self.actions[#self.actions + 1] = action
    self.by_id[spec.id] = action
    self:set_bindings(spec.id, action.default_bindings)
    return action
end

function Registry:get(id)
    return self.by_id[id]
end

-- Replaces an action's chords. Returns the chords that did not parse, with
-- why, so the caller can log them.
function Registry:set_bindings(id, chords)
    local action = assert(self.by_id[id], "input: no action " .. tostring(id))
    local parsed, rejected = {}, {}
    for _, chord in ipairs(chords) do
        local key, mods = keys.parse(chord)
        if key then
            parsed[#parsed + 1] = { key = key, mods = mods, text = keys.format(key, mods) }
        else
            rejected[#rejected + 1] = chord .. ": " .. tostring(mods)
        end
    end
    action.chords = parsed
    return rejected
end

local function chord_id(key, mods)
    return key .. ":" .. mods
end

-- The live chords for categories in priority order: chord id -> action.
-- released: a set of key and pad names left to the game (their chords
-- without modifiers are not live), or nil.
function Registry:live(categories, released)
    local live = {}
    for _, category in ipairs(categories) do
        for _, action in ipairs(self.actions) do
            if action.category == category then
                for _, chord in ipairs(action.chords) do
                    local id = chord_id(chord.key, chord.mods)
                    if live[id] == nil and not (released and released[chord.key] and chord.mods == 0) then
                        live[id] = action
                    end
                end
            end
        end
    end
    return live
end

-- The pad name of a controller event, or nil.
function input.pad_name(event)
    if event.kind == "button" then
        return keys.pad_name("b" .. tostring(event.button))
    elseif event.kind == "axis" then
        return keys.pad_name("a" .. tostring(event.axis) .. event.sign)
    end
    return nil
end

-- The action a key or controller event performs, if any. `name_of(code)`
-- names a key code.
function Registry:match(event, live, name_of)
    if event.kind == "button" or event.kind == "axis" then
        local name = input.pad_name(event)
        if event.action ~= "down" or not name then
            return nil
        end
        return live[chord_id(name, 0)]
    end
    if event.kind ~= "key" or event.action ~= "down" or event.injected then
        return nil
    end
    local name = name_of(event.code)
    if not name or keys.is_modifier(name) then
        return nil
    end
    local action = live[chord_id(name, event.mods)]
    if action and (not event["repeat"] or action.repeats) then
        return action
    end
    return nil
end

-- What the game must not see for these live chords, as the native swallow
-- spec: "k<code>:<mods>", "b<button>" and "a<axis>" items, sorted. `code_of(name)` gives a key's code.
function Registry:swallow_spec(live, code_of)
    local items = {}
    local seen = {}
    for id in pairs(live) do
        local name, mods = id:match("^(.+):(%d+)$")
        local item
        if keys.pad[name] then
            item = keys.pad_swallow(name)
        else
            local code = code_of(name)
            item = code and ("k" .. code .. ":" .. mods)
        end
        if item and not seen[item] then
            seen[item] = true
            items[#items + 1] = item
        end
    end
    table.sort(items)
    return table.concat(items, " ")
end

-- Parses the native event lines (see the bridge's input_events).
function input.parse_events(source)
    local events = {}
    for line in source:gmatch("[^\n]+") do
        local fields = {}
        for field in line:gmatch("[^ ]+") do
            fields[#fields + 1] = field
        end
        if fields[1] == "key" then
            events[#events + 1] = {
                kind = "key",
                code = tonumber(fields[2]),
                action = fields[3],
                mods = tonumber(fields[4]) or 0,
                ["repeat"] = fields[5] == "1",
                injected = fields[6] == "injected",
            }
        elseif fields[1] == "button" then
            events[#events + 1] = { kind = "button", button = tonumber(fields[2]), action = fields[3] }
        elseif fields[1] == "axis" then
            events[#events + 1] = { kind = "axis", axis = tonumber(fields[2]), sign = fields[3], action = fields[4] }
        end
    end
    return events
end

return input
