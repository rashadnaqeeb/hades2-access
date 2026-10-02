-- Key names and the platforms' key codes.
--
-- The native layer reports platform virtual key codes (macOS kVK_*, Windows
-- VK_*). Bindings and settings use the names here, which are the same on
-- both platforms. Modifiers are a bit mask: shift 1, ctrl 2, alt 4 (Option
-- on macOS), cmd 8 (Command on macOS, the Windows key on Windows).

local keys = {}

keys.SHIFT = 1
keys.CTRL = 2
keys.ALT = 4
keys.CMD = 8

-- Modifier names in chord strings, in the order chords are written.
keys.MODIFIERS = {
    { name = "Ctrl", bit = 2 },
    { name = "Alt", bit = 4 },
    { name = "Shift", bit = 1 },
    { name = "Cmd", bit = 8 },
}

local mac = {
    A = 0, S = 1, D = 2, F = 3, H = 4, G = 5, Z = 6, X = 7, C = 8, V = 9, B = 11, Q = 12,
    W = 13, E = 14, R = 15, Y = 16, T = 17, ["1"] = 18, ["2"] = 19, ["3"] = 20, ["4"] = 21,
    ["6"] = 22, ["5"] = 23, Equal = 24, ["9"] = 25, ["7"] = 26, Minus = 27, ["8"] = 28,
    ["0"] = 29, RightBracket = 30, O = 31, U = 32, LeftBracket = 33, I = 34, P = 35,
    Return = 36, L = 37, J = 38, Quote = 39, K = 40, Semicolon = 41, Backslash = 42,
    Comma = 43, Slash = 44, N = 45, M = 46, Period = 47, Tab = 48, Space = 49, Grave = 50,
    Backspace = 51, Escape = 53, Cmd = 55, Shift = 56, CapsLock = 57, Alt = 58, Ctrl = 59,
    RightShift = 60, RightAlt = 61, RightCtrl = 62, RightCmd = 54,
    NumpadDecimal = 65, NumpadMultiply = 67, NumpadAdd = 69, NumpadDivide = 75,
    NumpadEnter = 76, NumpadSubtract = 78, Numpad0 = 82, Numpad1 = 83, Numpad2 = 84,
    Numpad3 = 85, Numpad4 = 86, Numpad5 = 87, Numpad6 = 88, Numpad7 = 89, Numpad8 = 91,
    Numpad9 = 92,
    F1 = 122, F2 = 120, F3 = 99, F4 = 118, F5 = 96, F6 = 97, F7 = 98, F8 = 100, F9 = 101,
    F10 = 109, F11 = 103, F12 = 111, F13 = 105, F14 = 107, F15 = 113, F16 = 106, F17 = 64,
    F18 = 79, F19 = 80, F20 = 90,
    Home = 115, PageUp = 116, Delete = 117, End = 119, PageDown = 121,
    Left = 123, Right = 124, Down = 125, Up = 126,
}

local windows = {
    Backspace = 0x08, Tab = 0x09, Return = 0x0D, Shift = 0x10, Ctrl = 0x11, Alt = 0x12,
    CapsLock = 0x14, Escape = 0x1B, Space = 0x20, PageUp = 0x21, PageDown = 0x22, End = 0x23,
    Home = 0x24, Left = 0x25, Up = 0x26, Right = 0x27, Down = 0x28, Insert = 0x2D,
    Delete = 0x2E, Cmd = 0x5B, RightCmd = 0x5C,
    Numpad0 = 0x60, Numpad1 = 0x61, Numpad2 = 0x62, Numpad3 = 0x63, Numpad4 = 0x64,
    Numpad5 = 0x65, Numpad6 = 0x66, Numpad7 = 0x67, Numpad8 = 0x68, Numpad9 = 0x69,
    NumpadMultiply = 0x6A, NumpadAdd = 0x6B, NumpadSubtract = 0x6D, NumpadDecimal = 0x6E,
    NumpadDivide = 0x6F,
    RightShift = 0xA1, RightCtrl = 0xA3, RightAlt = 0xA5,
    Semicolon = 0xBA, Equal = 0xBB, Comma = 0xBC, Minus = 0xBD, Period = 0xBE, Slash = 0xBF,
    Grave = 0xC0, LeftBracket = 0xDB, Backslash = 0xDC, RightBracket = 0xDD, Quote = 0xDE,
}
for i = 0, 25 do
    local letter = string.char(65 + i)
    windows[letter] = 0x41 + i
end
for i = 0, 9 do
    windows[tostring(i)] = 0x30 + i
end
for i = 1, 20 do
    windows["F" .. i] = 0x6F + i
end

keys.codes = { macos = mac, windows = windows }

-- Controller buttons and stick directions, named by position so every
-- controller reads alike: the game reads controllers through SDL's layout,
-- where South is A on Xbox and Cross on PlayStation. Each name maps to the
-- native input: b<button>, or a<axis> and a direction for a stick or
-- trigger pushed one way. A pad name takes no modifiers.
keys.pad = {
    PadSouth = "b0", PadEast = "b1", PadWest = "b2", PadNorth = "b3",
    PadBack = "b4", PadGuide = "b5", PadStart = "b6",
    PadLeftStickPress = "b7", PadRightStickPress = "b8",
    PadLeftShoulder = "b9", PadRightShoulder = "b10",
    PadUp = "b11", PadDown = "b12", PadLeft = "b13", PadRight = "b14",
    PadLeftStickLeft = "a0-", PadLeftStickRight = "a0+", PadLeftStickUp = "a1-", PadLeftStickDown = "a1+",
    PadRightStickLeft = "a2-", PadRightStickRight = "a2+", PadRightStickUp = "a3-", PadRightStickDown = "a3+",
    PadLeftTrigger = "a4+", PadRightTrigger = "a5+",
}
local pad_names = {}
for name, input in pairs(keys.pad) do
    pad_names[input] = name
end

-- The pad name for a native input ("b11", "a1-"), or nil.
function keys.pad_name(input)
    return pad_names[input]
end

-- What the native swallow spec hides for a pad name: the button, or the
-- whole axis.
function keys.pad_swallow(name)
    local input = keys.pad[name]
    return input and (input:gsub("[+-]$", ""))
end

-- Keys that are modifiers themselves; a chord never ends in one.
local modifier_keys = {
    Shift = true, Ctrl = true, Alt = true, Cmd = true, CapsLock = true,
    RightShift = true, RightCtrl = true, RightAlt = true, RightCmd = true,
}

function keys.is_modifier(name)
    return modifier_keys[name] == true
end

-- A platform's map both ways: code(name) and name(code).
function keys.map(platform)
    local codes = keys.codes[platform]
    assert(codes, "keys: unknown platform " .. tostring(platform))
    local names = {}
    for name, code in pairs(codes) do
        names[code] = name
    end
    return {
        code = function(name)
            return codes[name]
        end,
        name = function(code)
            return names[code]
        end,
    }
end

-- Parses "Ctrl+Shift+R" into the key name and modifier mask; nil and an
-- error if it is not a chord.
function keys.parse(chord)
    if type(chord) ~= "string" or chord == "" then
        return nil, "empty chord"
    end
    local mods, key = 0, nil
    for part in chord:gmatch("[^+]+") do
        local bit = nil
        for _, modifier in ipairs(keys.MODIFIERS) do
            if modifier.name == part then
                bit = modifier.bit
            end
        end
        if key then
            return nil, "the key must come last in " .. chord
        elseif keys.pad[part] then
            if mods ~= 0 then
                return nil, "a controller button takes no modifiers: " .. chord
            end
            key = part
        elseif bit then
            mods = mods + (mods % (bit * 2) >= bit and 0 or bit)
        elseif mac[part] or windows[part] then
            if keys.is_modifier(part) then
                return nil, "a chord cannot end in a modifier: " .. chord
            end
            key = part
        else
            return nil, "unknown key " .. part
        end
    end
    if not key then
        return nil, "no key in " .. chord
    end
    return key, mods
end

-- The chord string for a key name and modifier mask.
function keys.format(key, mods)
    local parts = {}
    for _, modifier in ipairs(keys.MODIFIERS) do
        if mods % (modifier.bit * 2) >= modifier.bit then
            parts[#parts + 1] = modifier.name
        end
    end
    parts[#parts + 1] = key
    return table.concat(parts, "+")
end

return keys
