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
-- The save slots and their delete buttons are named by their slot number
-- (the event's index), the slot followed by the summary it shows.
--
-- A key binding row (kind "remap") names the control it binds; its value
-- is what that control is bound to on the device in use (mod.controls),
-- followed every few frames, so a new binding is heard. While the game
-- waits for the key to bind, its prompt is the value, and the mod takes no
-- keys (menus.remapping), so any key can be bound.
--
-- The first focus on a new screen (told by the screen a button belongs
-- to) is spoken only once it has held for a moment: as a screen opens, the
-- game can pass focus through a component on its way to the real one.
-- It is spoken after the screen's own text (native menu_texts: its title,
-- a dialog's message) and before text about the focused item (a hint box,
-- told by its name in the screen's layout: FOCUS_TEXTS). Any of that text
-- that changes later (an error under the pause menu) is spoken as it
-- changes. Text the focus readout already said (a description box) is
-- left out.
--
-- The game's menus go back with Escape and change a choice only with A and
-- D; while a C++ menu has the keys, Backspace and the left and right
-- arrows are given to the game as those.

local announcer = require("core.graph.announcer")
local controls = require("core.graph.controls")
local message = require("core.message")
local controls_list = require("mod.controls")
local native = require("mod.native")
local speech = require("mod.speech")

local menus = {}

local POLL_FRAMES = 6
-- Seconds the first focus on a new screen waits, in case the game moves on
-- at once (opening the save slots passes through a hidden OK button).
local SETTLE = 0.1

local focus = nil -- the last focus event
local last_value = nil
local frame = 0
local remapping = false
local screen = "" -- the screen of the last focused button
local pending = nil -- { say, at }: a focus on a new screen, not yet spoken
local heard = "" -- what has been said about the focus since it landed
local texts = nil -- the focused screen's texts as last read, by position

local FIELDS = { "kind", "name", "option", "label", "label_id", "shown", "index", "screen" }
local EVENTS = { focus = true, edit = true, done = true, value = true }

-- One event line as a table ({ event = "focus", "edit", "done" or "value",
-- and the FIELDS, index a number }), or nil.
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
    event.index = tonumber(event.index) or 0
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

-- Whether the key mapping screen is waiting for a key to bind.
function menus.remapping()
    return remapping
end

-- A key binding row's value: what its control is bound to, or the game's
-- prompt while it waits for a new binding.
local function binding(event)
    local control = controls_list.find(event.option)
    if not control then
        return nil
    end
    if control.remapping then
        return game_text(controls_list.gamepad() and "Menu_PressAnyButton" or "Menu_PressAnyKey")
    end
    local words = controls_list.bindings(control)
    if #words == 0 then
        return message.t("value.unbound")
    end
    return message.raw(table.concat(words, ", "))
end

-- The value a control shows, as a Message, or nil.
function menus.value(event)
    if event.kind == "remap" then
        return binding(event)
    end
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
    if event.kind == "remap" then
        return menus.value(event)
    end
    local value = config(event.option)
    local help = type(value) == "string" and game_text(value, true) or nil
    return message.join("list", menus.value(event), help)
end

local TYPES = { slider = "slider", numbox = "choice", dropdown = "choice" }

-- The save slot screen's buttons, named by their slot: the slot's own text
-- follows its number, then its God Mode; a delete button shows none.
local SLOT_BUTTONS = {
    ProfileButton = { key = "menu.save_slot", text = true },
    DeleteButton = { key = "menu.delete_slot" },
}

-- A save slot's God Mode, on or off, for a slot holding a save. The screen
-- shows a God Mode label under each slot whose save has it on; read with
-- every slot, the labels named no slot.
local function god_mode(index)
    local saved, on, label = native.save_slot(index)
    if not saved or label == nil or label == "" then
        return nil
    end
    return message.t("menu.slot_setting", { name = message.raw(label), value = message.t(on and "value.on" or "value.off") })
end

-- The control an event stands for.
function menus.control(event)
    local label = (event.label ~= "" and message.raw(event.label)) or game_text(event.option)
        or message.raw(event.option ~= "" and event.option or event.name)
    local slot = SLOT_BUTTONS[event.name]
    if slot and event.index > 0 then
        local number = message.t(slot.key, { number = event.index })
        if slot.text and event.label ~= "" then
            label = message.join("list", number, message.raw(event.label), god_mode(event.index))
        else
            label = number
        end
        return controls.make("button", { label = label })
    end
    if event.kind == "remap" then
        return controls.make("button", {
            label = label,
            value = function()
                return menus.value(event)
            end,
        })
    end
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

-- Says a message about the focus, interrupting; it counts as heard.
local function say_heard(msg)
    heard = heard .. "\n" .. msg:resolve()
    speech.say(msg, { interrupt = true })
end

-- A screen's text boxes that tell about the focused item rather than the
-- screen, by the name the screen's layout gives them: spoken after the
-- focus.
local FOCUS_TEXTS = {
    DescriptionBox = true, -- the focused option's description
    LastSaveTimeHint = true, -- under the pause menu's Quit
}

-- Text boxes read with the control they belong to rather than as the
-- screen's text.
local CONTROL_TEXTS = {
    EasyModeLabel = true, -- a save slot's God Mode (god_mode)
}

-- The focused screen's texts by position, as { name, text } with the text
-- cleaned, or nil once it has closed.
local function screen_texts()
    local source = native.menu_texts()
    if source == nil then
        return nil
    end
    local list = {}
    for line in source:gmatch("[^\n]+") do
        local name, text = line:match("^([^\t]*)\t[^\t]*\t(.*)$")
        if not CONTROL_TEXTS[name] then
            list[#list + 1] = { name = name or "", text = message.raw(text or ""):resolve() }
        end
    end
    return list
end

local function unheard(text)
    return text ~= "" and not heard:find(text, 1, true)
end

-- Each handler returns what to say, or nil.
local HANDLERS = {
    focus = function(event)
        -- A component with no name, option or label is passed through on
        -- the way to another (opening the Controls page); it says nothing.
        if event.name == "" and event.option == "" and event.label == "" then
            return nil
        end
        focus = event
        remember_value(event)
        local say = announcer.leaf({ key = event.name, control = menus.control(event) })
        local new_screen = event.screen ~= "" and event.screen ~= screen
        if event.screen ~= "" then
            screen = event.screen
        end
        heard = ""
        if new_screen then
            pending = { say = say, at = native.clock() + SETTLE }
            return nil
        end
        pending = nil
        return say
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
    remapping = false
    screen = ""
    pending = nil
    heard = ""
    texts = nil
    -- Events from before this load are stale.
    native.menu_events()
end

-- Speaks text the focused screen changes, beyond what the focus said.
local function follow_screen_text()
    local now = screen_texts()
    if now == nil then
        -- Closed: the next focus on it, reopened, is a new screen. A
        -- screen under it (the pause menu under a dialog) has focus back
        -- without the game saying so; native reports it.
        if screen ~= "" then
            native.menu_refocus()
        end
        screen = ""
        texts = nil
        return
    end
    local changed = {}
    for i, entry in ipairs(now) do
        local old = texts and texts[i]
        if texts and (not old or entry.text ~= old.text) and unheard(entry.text) then
            changed[#changed + 1] = message.raw(entry.text)
        end
    end
    texts = now
    if #changed > 0 then
        local msg = message.join("list", table.unpack(changed))
        heard = heard .. "\n" .. msg:resolve()
        speech.say(msg)
    end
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
            say_heard(say)
        end
        return
    end
    if pending then
        if native.clock() >= pending.at then
            -- The screen's text first, then the focus.
            -- The screen's own text, the focus, then text about the focus.
            heard = pending.say:resolve()
            texts = screen_texts() or {}
            local before, after = {}, {}
            for _, entry in ipairs(texts) do
                if unheard(entry.text) then
                    local list = FOCUS_TEXTS[entry.name] and after or before
                    list[#list + 1] = message.raw(entry.text)
                end
            end
            before[#before + 1] = pending.say
            for _, part in ipairs(after) do
                before[#before + 1] = part
            end
            pending = nil
            say_heard(message.join("list", table.unpack(before)))
        end
        return
    end
    if frame % POLL_FRAMES == 0 then
        follow_screen_text()
    end
    -- What shows no value text is followed through its config option, and
    -- a key binding row through its control.
    local followed = focus and focus.option ~= "" and (focus.kind == "remap" or focus.shown == "")
    if followed and frame % POLL_FRAMES == 0 then
        if focus.kind == "remap" then
            local control = controls_list.find(focus.option)
            remapping = control ~= nil and control.remapping
        end
        local value = menus.value(focus)
        local text = value and value:resolve()
        if text and text ~= last_value then
            last_value = text
            say_heard(menus.value_with_help(focus))
        end
    elseif not followed then
        remapping = false
    end
end

return menus
