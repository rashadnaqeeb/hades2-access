-- Reading any Lua screen that has no adapter of its own.
--
-- Its usable buttons, in reading order, each labelled with the text the
-- game put on it (or the name of the thing it stands for), with its silent
-- tooltips as details. Landing on one moves the game's cursor there, so the
-- screen's hover handler fills its info panel as it would for a sighted
-- player; the text that changed since the landing (that panel) is the
-- button's panel part, which is live: a panel the game fills a frame later
-- is spoken when it arrives.
--
-- Adapters use fallback.buttons for the plain buttons beside what they
-- read themselves.
--
-- A screen's Exit or Close button is left out (decision, player): it is
-- bound to the game's Cancel control, so Escape, Backspace or the
-- controller's B already does what it does. A button bound to Cancel that
-- is a choice of its own (Nemesis's Decline, the end of a run's Continue)
-- stays.

local controls = require("core.graph.controls")
local game = require("mod.ui.game")
local message = require("core.message")
local textboxes = require("mod.textboxes")

local fallback = {}

-- The component focus last landed on, and the text change count then.
local landed = { id = nil, mark = 0 }

-- Whether the fallback can read a screen: it has a button to press.
function fallback.owns(screen)
    for _, component in pairs(screen.Components or {}) do
        if type(component) == "table" and component.Id and game.pressable(component) then
            return true
        end
    end
    return false
end

local TITLE_KEYS = { "TitleText", "Title", "TitleBox", "Header" }

-- The screen's title, then its description: confirmation prompts (the
-- Broker's sell all, element and Arcana prompts) say what they ask in a
-- DescriptionText under the title.
function fallback.title(screen)
    local title = nil
    for _, key in ipairs(TITLE_KEYS) do
        local component = screen.Components and screen.Components[key]
        if type(component) == "table" and component.Id then
            local text = textboxes.text(component.Id)
            if text:resolve() ~= "" then
                title = text
                break
            end
        end
    end
    local description = screen.Components and screen.Components.DescriptionText
    local text = type(description) == "table" and description.Id and game.visible(description)
        and textboxes.text(description.Id) or nil
    if text and text:resolve() ~= "" then
        return message.join("list", title, text)
    end
    return title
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
    return message.join("list", table.unpack(lines, 1, #lines))
end

-- A control for one of the screen's buttons. options.hover = false keeps
-- the game's cursor where it is on landing (a button that acts on the item
-- the cursor is on).
function fallback.button(name, key, component, options)
    local id = component.Id
    local fields = game.bind(name, key, { hover = not (options and options.hover == false) })
    local hover = fields.land
    fields.label = game.label(component) or message.raw(tostring(key))
    fields.details = function()
        return message.join("list", table.unpack(textboxes.lines(id).hidden))
    end
    fields.panel = function()
        local screen = game.screen(name)
        if screen and landed.id == id then
            return panel_since(screen, landed.mark)
        end
    end
    fields.land = function()
        landed.id, landed.mark = id, textboxes.serial()
        if hover then
            hover()
        end
    end
    return controls.button(fields)
end

-- The texts of buttons that only close their screen.
local CLOSE_TEXTS = { Menu_Exit = true, Menu_Close = true, Menu_CloseSubmenu = true }

-- Whether a component is the screen's Exit button: bound to Cancel, and
-- saying it closes.
function fallback.is_exit(component)
    local cancel = false
    for _, control in ipairs(type(component.ControlHotkeys) == "table" and component.ControlHotkeys or {}) do
        cancel = cancel or control == "Cancel"
    end
    if not cancel then
        return false
    end
    for _, box in ipairs(textboxes.boxes(component.Id)) do
        if CLOSE_TEXTS[box.text] then
            return true
        end
    end
    return false
end

-- The screen's pressable buttons in reading order, as { key, control }
-- entries for a list or a column. options: skip(key, component) to leave
-- some out (those an adapter reads itself), hover (as for button).
function fallback.buttons(screen, name, options)
    options = options or {}
    local entries = {}
    for _, entry in ipairs(game.reading_order(screen, function(key, component)
        return game.pressable(component) and not fallback.is_exit(component)
            and not (options.skip and options.skip(key, component))
    end)) do
        entries[#entries + 1] = {
            key = tostring(entry.key),
            control = fallback.button(name, entry.key, entry.component, options),
        }
    end
    return entries
end

function fallback.build(screen, b, name)
    for _, entry in ipairs(fallback.buttons(screen, name)) do
        b:add(entry.key, entry.control)
    end
end

return fallback
