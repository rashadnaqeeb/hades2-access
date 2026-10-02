-- The C++ menus (main menu, pause, settings, save slots): following the
-- game's focus.
--
-- These menus are drawn by the engine, not by Lua screens, and the mod
-- cannot list their contents yet. The native layer reports each focus move
-- (native menu_events); this speaks the focused control, and for a
-- settings control its value, read live through GetConfigOptionValue. The
-- value is checked every few frames, so a change made with left and right
-- is heard.

local message = require("core.message")
local native = require("mod.native")
local speech = require("mod.speech")

local menus = {}

local POLL_FRAMES = 6

local focus = nil -- the last focus event
local last_value = nil
local frame = 0

local function parse(line)
    local fields = {}
    for field in (line .. "\t"):gmatch("([^\t]*)\t") do
        fields[#fields + 1] = field
    end
    if fields[1] ~= "focus" then
        return nil
    end
    return { name = fields[2] or "", text = fields[3] or "", option = fields[4] or "", button = fields[5] == "1" }
end

-- The focused option's value, as text, or nil.
local function option_value(option)
    if option == "" then
        return nil
    end
    local get = rawget(_G, "GetConfigOptionValue")
    if not get then
        return nil
    end
    local ok, value = pcall(get, { Name = option })
    if not ok then
        return nil
    end
    if value == true then
        return message.t("value.on")
    elseif value == false then
        return message.t("value.off")
    elseif type(value) == "number" then
        return message.raw(string.format("%g", math.floor(value * 100 + 0.5) / 100))
    end
    return nil
end

local function announce(event)
    local label
    if event.text ~= "" then
        label = message.raw(event.text)
    elseif event.option ~= "" then
        label = message.raw(event.option)
    else
        label = message.raw(event.name)
    end
    local value = option_value(event.option)
    last_value = value and value:resolve()
    speech.say(message.join(", ", label, value), { interrupt = true })
end

function menus.load()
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
        for line in events:gmatch("[^\n]+") do
            local event = parse(line)
            if event then
                focus = event
            end
        end
        if focus then
            announce(focus)
        end
        return
    end
    if focus and focus.option ~= "" and frame % POLL_FRAMES == 0 then
        local value = option_value(focus.option)
        local text = value and value:resolve()
        if text and text ~= last_value then
            last_value = text
            speech.say(value, { interrupt = true })
        end
    end
end

return menus
