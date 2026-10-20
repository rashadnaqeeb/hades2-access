-- The input pipeline: native key events to the mod's actions.
--
-- Each frame: drain the native events, decide the live categories (from
-- what is on screen; for now only "global"), perform the action each key
-- press matches, and tell the native layer which chords the game must not
-- see. Each action's chords are a setting under "keys.<action id>", so
-- they persist and can be rebound.

local core_input = require("core.input")
local keys = require("core.keys")
local log = require("core.log")
local native = require("mod.native")
local settings = require("mod.settings")

local input = {}

local registry = nil
local keymap = nil
local categories = nil
-- The swallow spec last sent; native compares too, but this skips building it.
local live_key = nil
local live = nil
local spec = ""
-- Controller inputs held down for an action that repeats: pad name ->
-- { action, next = clock time of the next repeat }.
local held = {}
-- Controller inputs the mod took while they are still down: swallow item
-- ("b0", "a1") -> true. The game reads the controller's state every frame
-- rather than its presses, so a button freed while still held (an action
-- closing the screen that took it) would reach the game as a press. Each
-- stays swallowed until it is released.
local taken = {}
local REPEAT_DELAY = 0.4
local REPEAT_INTERVAL = 0.1

-- fn returns the live categories, most specific first, and optionally the
-- key and pad names (core.keys) left to the game. The screen manager
-- replaces this.
function input.set_categories(fn)
    categories = fn
end

function input.load()
    registry = core_input.new()
    keymap = keys.map(native.platform())
    categories = function()
        return { "global" }
    end
    live_key = nil
    held = {}
    taken = {}
end

-- Adds an action (see core.input) with a setting for its chords.
function input.register(spec_fields)
    local action = registry:add(spec_fields)
    local setting = settings.category("keys"):bindings(action.id, action.default_bindings)
    local function apply(chords)
        for _, problem in ipairs(registry:set_bindings(action.id, chords)) do
            log.warn("keys.%s: %s", action.id, problem)
        end
        live_key = nil
    end
    apply(setting:get())
    setting:on_change(apply)
    return action
end

local function perform(action)
    local ok, err = xpcall(action.perform, debug.traceback)
    if not ok then
        log.report("action " .. action.id, err)
    end
end

-- The swallow spec with the controller inputs still held from before.
local function with_taken(base)
    if next(taken) == nil then
        return base
    end
    local items, seen = {}, {}
    for item in base:gmatch("%S+") do
        items[#items + 1] = item
        seen[item] = true
    end
    for item in pairs(taken) do
        if not seen[item] then
            items[#items + 1] = item
        end
    end
    table.sort(items)
    return table.concat(items, " ")
end

local function in_spec(item)
    for present in spec:gmatch("%S+") do
        if present == item then
            return true
        end
    end
    return false
end

function input.tick()
    local current, released = categories()
    released = released or {}
    local key = table.concat(current, " ") .. "|" .. table.concat(released, " ")
    if key ~= live_key then
        live_key = key
        local set = {}
        for _, name in ipairs(released) do
            set[name] = true
        end
        live = registry:live(current, set)
        spec = registry:swallow_spec(live, keymap.code)
    end
    native.set_swallowed(with_taken(spec))
    local now = native.clock()
    local events = native.input_events()
    if events ~= "" then
        for _, event in ipairs(core_input.parse_events(events)) do
            local action = registry:match(event, live, keymap.name)
            if action then
                perform(action)
            end
            local pad = core_input.pad_name(event)
            local item = pad and keys.pad_swallow(pad)
            if item and event.action == "down" and in_spec(item) then
                taken[item] = true
            elseif item and event.action == "up" then
                taken[item] = nil
            end
            if pad and event.action == "down" and action and action.repeats then
                held[pad] = { action = action, next = now + REPEAT_DELAY }
            elseif pad and event.action == "up" then
                held[pad] = nil
            end
        end
    end
    for pad, hold in pairs(held) do
        if live[pad .. ":0"] ~= hold.action then
            held[pad] = nil
        elseif now >= hold.next then
            hold.next = now + REPEAT_INTERVAL
            perform(hold.action)
        end
    end
end

-- Presses a key for the game, by name (core.keys), as a short tap: how the
-- mod gives the game a key it already knows for one the player pressed.
local TAP_MS = 50

-- Returns whether the platform has the key.
function input.press_key(name)
    local code = keymap.code(name)
    if code then
        native.press_key(code, TAP_MS)
    end
    return code ~= nil
end

-- Presses a gamepad button for the game (SDL's button number) as a short
-- tap.
function input.press_button(button)
    native.press_button(button, TAP_MS)
end

-- Performs an action by id, as its key would (the dev server's POST /input).
function input.fire(id)
    local action = registry and registry:get(id)
    if not action then
        local ids = {}
        for _, known in ipairs(registry and registry.actions or {}) do
            ids[#ids + 1] = known.id
        end
        return "unknown action " .. tostring(id) .. "; actions: " .. table.concat(ids, ", ")
    end
    perform(action)
    return "performed " .. id
end

function input.describe()
    local lines = {}
    for _, action in ipairs(registry.actions) do
        local chords = {}
        for _, chord in ipairs(action.chords) do
            chords[#chords + 1] = chord.text
        end
        lines[#lines + 1] = action.id .. " (" .. action.category .. "): " .. table.concat(chords, ", ")
    end
    return "live categories: " .. tostring(live_key) .. "\nswallowed: " .. spec .. "\n" .. table.concat(lines, "\n")
end

function input.dispose()
    native.set_swallowed("")
end

return input
