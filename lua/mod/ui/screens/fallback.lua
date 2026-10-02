-- Reading any Lua screen that has no adapter of its own.
--
-- Its usable buttons, in reading order, each labelled with the text the
-- game put on it (or the name of the thing it stands for). Landing on one
-- moves the game's cursor there, so the screen's hover handler fills its
-- info panel as it would for a sighted player; the text that changed since
-- the landing (that panel) is spoken after the button, with the button's
-- silent tooltips. It is a live part: a panel the game fills a frame later
-- is spoken when it arrives.

local controls = require("core.graph.controls")
local game = require("mod.ui.game")
local message = require("core.message")
local textboxes = require("mod.textboxes")

local fallback = {}

-- The component focus last landed on, and the text change count then.
local landed = { id = nil, mark = 0 }

local function is_button(_, component)
    return game.pressable(component)
end

-- Whether the fallback can read a screen: it has a button to press.
function fallback.owns(screen)
    for key, component in pairs(screen.Components or {}) do
        if type(component) == "table" and component.Id and is_button(key, component) then
            return true
        end
    end
    return false
end

local TITLE_KEYS = { "TitleText", "Title", "TitleBox", "Header" }

function fallback.title(screen)
    for _, key in ipairs(TITLE_KEYS) do
        local component = screen.Components and screen.Components[key]
        if type(component) == "table" and component.Id then
            local text = textboxes.text(component.Id)
            if text:resolve() ~= "" then
                return text
            end
        end
    end
    return nil
end

-- The text of the screen's other components that changed after `mark`,
-- in reading order.
local function panel_since(screen, mark)
    local lines = {}
    local entries = game.reading_order(screen, function(_, component)
        return component.OnPressedFunctionName == nil and textboxes.changed_since(component.Id, mark)
    end)
    for _, entry in ipairs(entries) do
        for _, line in ipairs(textboxes.lines(entry.component.Id).visible) do
            lines[#lines + 1] = line
        end
    end
    return lines
end

-- What follows a button's label: its silent tooltips, then the panel its
-- hover filled in.
local function details(name, id)
    local lines = {}
    for _, line in ipairs(textboxes.lines(id).hidden) do
        lines[#lines + 1] = line
    end
    local screen = game.screen(name)
    if screen and landed.id == id then
        for _, line in ipairs(panel_since(screen, landed.mark)) do
            lines[#lines + 1] = line
        end
    end
    return message.join(", ", table.unpack(lines, 1, #lines))
end

-- A control for one of the screen's buttons. Exposed for adapters that
-- read most of a screen themselves and leave plain buttons to this.
-- options.hover = false keeps the game's cursor where it is on landing (a
-- button that acts on the item the cursor is on).
function fallback.button(name, key, component, options)
    local hover = not (options and options.hover == false)
    local id = component.Id
    return controls.button({
        label = game.label(component) or message.raw(tostring(key)),
        ref = id,
        parts = {
            {
                kind = "details",
                live = true,
                text = function()
                    return details(name, id)
                end,
            },
        },
        land = function()
            landed.id, landed.mark = id, textboxes.serial()
            if hover then
                local screen = game.screen(name)
                game.hover(name, screen and screen.Components[key])
            end
        end,
        activate = function()
            local screen = game.screen(name)
            local current = screen and screen.Components[key]
            if current then
                game.press(screen, current)
            end
        end,
    })
end

function fallback.build(screen, b, name)
    for _, entry in ipairs(game.reading_order(screen, is_button)) do
        b:add(tostring(entry.key), fallback.button(name, entry.key, entry.component))
    end
end

return fallback
