-- Items: what the mod knows about one game thing, however a screen shows it.
--
-- Boons, keepsakes, arcana cards, aspects, resources and shop wares are
-- laid out differently on every screen, but each is a name with some of the
-- same facts. A screen adapter fills an item and gets a control from it, so
-- every screen reads the same way and a new kind of thing needs only a new
-- way to fill the item. Fields (Messages, or functions returning one,
-- unless noted):
--   name         what it is called (the label)
--   kind         its rarity, rank or kind ("Rare", "Aspect")
--   value        a level, count or cost
--   state        equipped, purchased, will replace X (live)
--   disabled     why it cannot be chosen now (live)
--   description  what it does
--   lines        list: further facts, such as stat lines
--   notes        list: the game's silent tooltips and side notes
--   flavor       the flavor text
--   keywords     list of keyword text ids; found in the text if nil
--   data         the namespaces the text was filled from, which keyword
--                definitions read too ({ TooltipData = ... })
--   panel        text the screen shows beside the item, often filled a
--                frame after the cursor lands (a boon's requirements, an
--                info panel): spoken last, and alone whenever it changes
-- Everything is spoken on focus, in that order, with the position before
-- the description, and the keyword definitions after a pause: the game is
-- played with a controller, so nothing waits behind an extra key, and
-- moving on interrupts what is left.

local controls = require("core.graph.controls")
local gametext = require("mod.gametext")
local message = require("core.message")

local info = {}

local function value_of(field)
    if type(field) == "function" then
        return field()
    end
    return field
end

-- The keyword ids an item's text refers to.
function info.keywords(item)
    if item.keywords then
        return item.keywords
    end
    local texts = { item.name, value_of(item.state), item.description }
    for _, line in ipairs(item.lines or {}) do
        texts[#texts + 1] = line
    end
    for _, note in ipairs(item.notes or {}) do
        texts[#texts + 1] = note
    end
    local flat = {}
    for _, msg in pairs(texts) do
        if message.is(msg) then
            if msg.kind == "join" then
                for _, part in ipairs(msg.parts) do
                    flat[#flat + 1] = part
                end
            else
                flat[#flat + 1] = msg
            end
        end
    end
    return gametext.keywords_of(flat)
end

-- What follows the description: lines, notes and flavor, as one Message.
function info.details(item)
    local pieces = {}
    for _, line in ipairs(item.lines or {}) do
        pieces[#pieces + 1] = line
    end
    for _, note in ipairs(item.notes or {}) do
        pieces[#pieces + 1] = note
    end
    pieces[#pieces + 1] = item.flavor
    return message.join(", ", table.unpack(pieces, 1, #pieces))
end

-- The definitions of the keywords an item's text uses, as one Message
-- (spoken after a pause, apart from the readout).
function info.tooltips(item)
    local pieces = {}
    for _, keyword in ipairs(info.keywords(item)) do
        local definition = message.game(keyword, { description = true, data = item.data })
        -- Some keywords are only a styled word, with nothing to explain.
        if definition:resolve() ~= "" then
            pieces[#pieces + 1] = message.t("item.keyword", { name = message.game(keyword), definition = definition })
        end
    end
    return message.join(", ", table.unpack(pieces, 1, #pieces))
end

-- A control for an item: the item itself, or a function returning it,
-- read afresh each time the control speaks (for an entry whose game
-- component comes and goes, as a list turns its pages). extra: further
-- control fields (ref, land, activate, land_group, ...).
function info.control(item, extra)
    local get = type(item) == "function" and item or function()
        return item
    end
    local function field(name)
        return function()
            return value_of(get()[name])
        end
    end
    local spec = {
        label = field("name"),
        value = field("kind"),
        state = field("state"),
        disabled = field("disabled"),
        description = field("description"),
        details = function()
            return info.details(get())
        end,
        tooltips = function()
            return info.tooltips(get())
        end,
        parts = {
            { kind = "value", text = field("value"), live = true },
            { kind = "details", text = field("panel"), live = true },
        },
    }
    for key, field in pairs(extra or {}) do
        spec[key] = field
    end
    return controls.item(spec)
end

return info
