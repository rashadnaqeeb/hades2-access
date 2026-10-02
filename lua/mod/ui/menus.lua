-- The C++ menus (main menu, pause, settings, save slots): following the
-- game's focus.
--
-- These menus are drawn by the engine, not by Lua screens, and the mod
-- cannot list their contents yet. The native layer reports each focus move
-- (native menu_events) with what the focused control shows: its kind, its
-- label and the text id it came from, the value it shows, and for a
-- settings control the config option it edits. Each event becomes a
-- control (core.graph.controls), spoken by the announcer like any other:
-- label, role, value, then the option's description from the game's text.
--
-- A value is read as the control shows it, since the game shows stored
-- values its own way (a God Mode limit of 0.8 as "80%", a reticle speed of
-- 1800 as "20%"). Sliders and number boxes change only in their edit mode,
-- which select turns on and off; native reports both, and each change to
-- the value shown. Entering edit mode rereads the value, and each change
-- is spoken. A choice's value is read with its own help text, if it has
-- one ("Hold: hold the button to strike repeatedly").
--
-- A control that shows no value text (a toggle, or any control whose text
-- native could not read) is read from its config option through
-- GetConfigOptionValue, checked every few frames: a
-- boolean (on or off), a number (a slider's 0 to 1 as a percentage), or a
-- game text id (a choice, such as "TurboStyle_Hold").
--
-- The game's menus go back with Escape and change a choice only with A and
-- D; while a C++ menu has the keys, Backspace and the left and right
-- arrows are given to the game as those.

local announcer = require("core.graph.announcer")
local controls = require("core.graph.controls")
local message = require("core.message")
local native = require("mod.native")
local speech = require("mod.speech")

local menus = {}

local POLL_FRAMES = 6

local focus = nil -- the last focus event
local last_value = nil
local frame = 0

local FIELDS = { "kind", "name", "option", "label", "label_id", "shown" }
local EVENTS = { focus = true, edit = true, done = true, value = true }

-- One event line as a table ({ event = "focus", "edit", "done" or "value",
-- and the FIELDS }), or nil.
function menus.parse(line)
    local values = {}
    for value in (line .. "\t"):gmatch("([^\t]*)\t") do
        values[#values + 1] = value
    end
    if not EVENTS[values[1]] then
        return nil
    end
    local event = { event = values[1] }
    for i, name in ipairs(FIELDS) do
        event[name] = values[i + 1] or ""
    end
    return event
end

-- Whether a C++ menu has the keys: the pause menu (and the screens opened
-- from it) is up, or no save is loaded yet (the main menu).
function menus.active()
    local state = rawget(_G, "SessionMapState")
    return rawget(_G, "GameState") == nil or (type(state) == "table" and state.IsPaused == true)
end

local function config(option)
    local get = rawget(_G, "GetConfigOptionValue")
    if option == "" or not get then
        return nil
    end
    local ok, value = pcall(get, { Name = option })
    if not ok then
        return nil
    end
    return value
end

-- Game text for an id, or nil when the id has none.
local function game_text(id, description)
    if id == "" then
        return nil
    end
    local text = message.game(id, { description = description })
    return text:resolve() ~= "" and text or nil
end

-- The value a control shows, as a Message, or nil.
function menus.value(event)
    if event.shown ~= "" then
        return message.raw(event.shown)
    end
    local value = config(event.option)
    if value == true then
        return message.t("value.on")
    elseif value == false then
        return message.t("value.off")
    elseif type(value) == "number" then
        if event.kind == "slider" then
            -- Truncated as the engine shows it (the value is a float, so
            -- 0.3 arrives as 0.30000001).
            return message.t("value.percent", { value = math.floor(value * 100 + 1e-4) })
        end
        return message.raw(string.format("%g", math.floor(value * 100 + 0.5) / 100))
    elseif type(value) == "string" and value ~= "" then
        return game_text(value) or message.raw(value)
    end
    return nil
end

-- The value with a choice's help text, for when the value is what is
-- being changed.
function menus.value_with_help(event)
    local value = config(event.option)
    local help = type(value) == "string" and game_text(value, true) or nil
    return message.join(", ", menus.value(event), help)
end

local TYPES = { slider = "slider", numbox = "choice", dropdown = "choice" }

-- The control an event stands for.
function menus.control(event)
    local label = (event.label ~= "" and message.raw(event.label)) or game_text(event.option)
        or message.raw(event.option ~= "" and event.option or event.name)
    local type_key = TYPES[event.kind] or "button"
    if type(config(event.option)) == "boolean" then
        type_key = "toggle"
    end
    return controls.make(type_key, {
        label = label,
        value = function()
            return menus.value(event)
        end,
        -- The option's description, else the current choice's help, as
        -- the screen's description box shows.
        description = game_text(event.label_id, true) or game_text(event.option, true) or function()
            local value = config(event.option)
            return type(value) == "string" and game_text(value, true) or nil
        end,
    })
end

local function remember_value(event)
    local value = menus.value(event)
    last_value = value and value:resolve()
end

local function same_control(a, b)
    return a ~= nil and b ~= nil and a.kind == b.kind and a.name == b.name and a.option == b.option
end

-- Each handler returns what to say, or nil.
local HANDLERS = {
    focus = function(event)
        focus = event
        remember_value(event)
        return announcer.leaf({ key = event.name, control = menus.control(event) })
    end,
    edit = function(event)
        focus = event
        remember_value(event)
        return menus.value_with_help(event)
    end,
    -- Only a change to the focused control's value, and only once.
    value = function(event)
        local value = menus.value(event)
        local text = value and value:resolve()
        if not same_control(event, focus) or text == last_value then
            return nil
        end
        focus = event
        last_value = text
        return menus.value_with_help(event)
    end,
    -- Leaving edit mode is heard as the game's sound.
    done = function() end,
}

-- Keys the game's menus lack, given to the game as the keys it knows.
local KEYS = {
    { id = "menu.back", bindings = { "Backspace" }, key = "Escape" },
    { id = "menu.left", bindings = { "Left" }, key = "A", repeats = true },
    { id = "menu.right", bindings = { "Right" }, key = "D", repeats = true },
}

function menus.load(input)
    for _, entry in ipairs(KEYS) do
        input.register({
            id = entry.id,
            category = "menu",
            bindings = entry.bindings,
            repeats = entry.repeats,
            perform = function()
                input.press_key(entry.key)
            end,
        })
    end
    focus = nil
    last_value = nil
    frame = 0
    -- Events from before this load are stale.
    native.menu_events()
end

function menus.tick()
    frame = frame + 1
    local events = native.menu_events()
    if events ~= "" then
        -- Every event updates the state; only the last thing to say is
        -- said, so one frame speaks at most once.
        local say = nil
        for line in events:gmatch("[^\n]+") do
            local event = menus.parse(line)
            if event then
                say = HANDLERS[event.event](event) or say
            end
        end
        if say then
            speech.say(say, { interrupt = true })
        end
        return
    end
    -- What shows no value text is followed through its config option.
    if focus and focus.shown == "" and focus.option ~= "" and frame % POLL_FRAMES == 0 then
        local value = menus.value(focus)
        local text = value and value:resolve()
        if text and text ~= last_value then
            last_value = text
            speech.say(menus.value_with_help(focus), { interrupt = true })
        end
    end
end

return menus
