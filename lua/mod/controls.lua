-- The game's controls and what they are bound to, as words.
--
-- Native lists every control (native controls, read live at each call):
-- its name (a text id: "Use" is shown as "Interact"), the glyph code game
-- text uses for it ({I}), its keys, its mouse button and its gamepad
-- button, as the engine's own ids. This module turns those into words from
-- the "input" string table:
-- - key.<name>, by the engine's key name (KEYS below); a key with no entry
--   is spoken as its name ("Q", "F5"), and a platform's own word comes
--   first (key.LeftAlt.macos: "Left Option").
-- - mouse.<id> and pad.<id>, by the engine's mouse and gamepad button ids;
--   a controller family's own word comes first (pad.playstation.50:
--   "Cross"). The family is the set of pictures the game draws
--   (Controls::GetPlatformGraphic): the Button Labels setting (Type A
--   Xbox, Type B PlayStation, Type C Switch) or, on Auto, the connected
--   controller's type (native gamepad_type, SDL's numbering).
--
-- What the game draws for a control, and so what a glyph speaks: with
-- gamepad glyphs, the gamepad button; otherwise the mouse button when the
-- control has one and the mouse is in use or it has no keys, else its first
-- key (RemappableControl::GetTexturePath).

local input = require("mod.input")
local keys = require("core.keys")
local locale = require("core.locale")
local native = require("mod.native")

local controls = {}

-- The engine's KeyboardButtonId values and their names
-- (RemappableControl::ToString), except the numpad's minus, which the
-- engine also calls OemMinus. Ids with no key are left out.
local KEYS = {
    [0] = "Escape", "F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8", "F9", "F10", "F11", "F12",
    [32] = "Space", [39] = "OemQuotes", [44] = "OemComma", [45] = "OemMinus", [46] = "OemPeriod",
    [92] = "OemPipe",
    [97] = "Left", [98] = "Right", [99] = "Up", [100] = "Down", [101] = "Insert", [102] = "Home",
    [103] = "Delete", [104] = "End", [105] = "PageUp", [106] = "PageDown",
    [109] = "Divide", [110] = "Multiply", [111] = "Subtract", [112] = "Add",
    [124] = "Decimal", [125] = "Back", [126] = "Tab", [127] = "Enter", [128] = "CapsLock",
    [129] = "LeftShift", [130] = "LeftControl", [131] = "LeftWindows", [132] = "LeftAlt",
    [133] = "RightAlt", [134] = "RightWindows", [136] = "RightControl", [137] = "RightShift",
    [158] = "OemPlus", [171] = "OemOpenBrackets", [172] = "OemCloseBrackets", [173] = "OemQuestion",
    [175] = "OemTilde", [176] = "OemSemicolon",
}
for i = 0, 9 do
    KEYS[48 + i] = "D" .. i
    KEYS[114 + i] = "NumPad" .. i
end
for i = 0, 25 do
    KEYS[65 + i] = string.char(65 + i)
end

-- The engine's key names that core.keys names otherwise; the rest are the
-- same in both.
local KEY_NAMES = {
    Enter = "Return", Back = "Backspace", LeftShift = "Shift", LeftControl = "Ctrl", LeftAlt = "Alt",
    LeftWindows = "Cmd", RightControl = "RightCtrl", RightWindows = "RightCmd",
    Divide = "NumpadDivide", Multiply = "NumpadMultiply", Subtract = "NumpadSubtract", Add = "NumpadAdd",
    Decimal = "NumpadDecimal", OemQuotes = "Quote", OemComma = "Comma", OemMinus = "Minus",
    OemPeriod = "Period", OemPipe = "Backslash", OemPlus = "Equal", OemOpenBrackets = "LeftBracket",
    OemCloseBrackets = "RightBracket", OemQuestion = "Slash", OemTilde = "Grave", OemSemicolon = "Semicolon",
}
for i = 0, 9 do
    KEY_NAMES["D" .. i] = tostring(i)
    KEY_NAMES["NumPad" .. i] = "Numpad" .. i
end

-- The engine's gamepad button ids and SDL's button numbers, for the
-- buttons SDL reports as buttons (the triggers are axes).
local SDL_BUTTONS = {
    [44] = 6, [45] = 4, [46] = 13, [47] = 14, [48] = 11, [49] = 12,
    [50] = 0, [51] = 1, [52] = 2, [53] = 3, [54] = 9, [55] = 10, [58] = 7, [59] = 8,
}

local FIELDS = { "name", "glyph", "keys", "mouse", "gamepad", "remap" }

-- Every control, in the game's order, as { name, glyph, keys = { ids },
-- mouse = id or nil, gamepad = id or nil, remapping = bool }.
function controls.list()
    local text = native.controls()
    local list = {}
    for line in text:gmatch("[^\n]+") do
        local values, i = {}, 0
        for value in (line .. "\t"):gmatch("([^\t]*)\t") do
            i = i + 1
            values[FIELDS[i] or i] = value
        end
        local keys = {}
        for id in (values.keys or ""):gmatch("[0-9]+") do
            keys[#keys + 1] = tonumber(id)
        end
        list[#list + 1] = {
            name = values.name or "",
            glyph = values.glyph or "",
            keys = keys,
            mouse = tonumber(values.mouse or ""),
            gamepad = tonumber(values.gamepad or ""),
            remapping = values.remap == "remap",
        }
    end
    return list
end

-- The control with this name, or nil.
function controls.find(name)
    for _, control in ipairs(controls.list()) do
        if control.name == name then
            return control
        end
    end
    return nil
end

-- The control a glyph code names ("I" or "{I}"), or nil.
function controls.by_glyph(code)
    local glyph = code:find("^{") and code or "{" .. code .. "}"
    for _, control in ipairs(controls.list()) do
        if control.glyph == glyph then
            return control
        end
    end
    return nil
end

-- Presses a control for the game as the player would: its gamepad button
-- while the game shows gamepad buttons (a key would turn the game's
-- pictures to the keyboard's), else its first key, else its button.
-- Returns whether there was anything to press.
function controls.press(name)
    local control = controls.find(name)
    if not control then
        return false
    end
    local button = control.gamepad and SDL_BUTTONS[control.gamepad]
    if button and controls.gamepad() then
        input.press_button(button)
        return true
    end
    for _, id in ipairs(control.keys) do
        local key = KEYS[id] and (KEY_NAMES[KEYS[id]] or KEYS[id])
        if key and input.press_key(key) then
            return true
        end
    end
    if button then
        input.press_button(button)
        return true
    end
    return false
end

-- The key and pad names (core.keys) a control is bound to, for the input
-- pipeline: its keys and its gamepad button.
function controls.inputs(name)
    local control = controls.find(name)
    local names = {}
    if not control then
        return names
    end
    for _, id in ipairs(control.keys) do
        local key = KEYS[id]
        if key then
            names[#names + 1] = KEY_NAMES[key] or key
        end
    end
    local button = control.gamepad and SDL_BUTTONS[control.gamepad]
    local pad = button and keys.pad_name("b" .. button)
    if pad then
        names[#names + 1] = pad
    end
    return names
end

-- Whether the game shows gamepad buttons for its controls.
function controls.gamepad()
    return native.gamepad_glyphs() == true
end

local function uses_mouse()
    local get = rawget(_G, "GetConfigOptionValue")
    if not get then
        return false
    end
    local ok, value = pcall(get, { Name = "UseMouse" })
    return ok and value == true
end

function controls.key_name(id)
    local name = KEYS[id]
    if not name then
        return nil
    end
    return locale.find("input", "key." .. name .. "." .. native.platform())
        or locale.find("input", "key." .. name)
        or name
end

function controls.mouse_name(id)
    return locale.find("input", "mouse." .. id)
end

-- The controller pictures each Button Labels choice draws.
local STYLES = {
    ControlsStyle_TypeA = "xbox",
    ControlsStyle_TypeB = "playstation",
    ControlsStyle_TypeC = "switch",
}

-- SDL_GameControllerType values and the pictures the game draws on Auto.
local SDL_TYPES = {
    [1] = "xbox360",
    [3] = "playstation", [4] = "playstation", [7] = "playstation",
    [5] = "switch", [11] = "switch", [12] = "switch", [13] = "switch",
}

-- The controller family whose pictures the game draws.
function controls.family()
    local get = rawget(_G, "GetConfigOptionValue")
    local ok, style = false, nil
    if get then
        ok, style = pcall(get, { Name = "ControlsStyle" })
    end
    local fixed = ok and STYLES[style]
    if fixed then
        return fixed
    end
    return SDL_TYPES[native.gamepad_type() or 0] or "xbox"
end

function controls.pad_name(id)
    return locale.find("input", "pad." .. controls.family() .. "." .. id) or locale.find("input", "pad." .. id)
end

-- Words for what the game shows for a control, or nil when it is unbound.
function controls.shown(control)
    if controls.gamepad() then
        return control.gamepad and controls.pad_name(control.gamepad) or nil
    end
    if control.mouse and (uses_mouse() or #control.keys == 0) then
        return controls.mouse_name(control.mouse)
    end
    return control.keys[1] and controls.key_name(control.keys[1]) or nil
end

-- Words for everything the control is bound to on the device in use
-- ({ "Left Mouse Button", "Q" }), possibly empty.
function controls.bindings(control)
    local words = {}
    local function add(word)
        if word then
            words[#words + 1] = word
        end
    end
    if controls.gamepad() then
        add(control.gamepad and controls.pad_name(control.gamepad))
        return words
    end
    add(control.mouse and controls.mouse_name(control.mouse))
    for _, id in ipairs(control.keys) do
        add(controls.key_name(id))
    end
    return words
end

-- Words for a glyph code, as the game draws it, or nil.
function controls.glyph(code)
    local control = controls.by_glyph(code)
    return control and controls.shown(control) or nil
end

return controls
