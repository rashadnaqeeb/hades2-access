-- Items: what the mod knows about one game thing, however a screen shows it.
--
-- Boons, keepsakes, arcana cards, aspects, resources and shop wares are
-- laid out differently on every screen, but each is a name with some of the
-- same facts. A screen adapter fills an item and gets a control from it, so
-- every screen reads the same way and a new kind of thing needs only a new
-- way to fill the item. Fields (Messages, or functions returning one,
-- unless noted):
--   name         what it is called (the label)
--   rarity       its rarity or rank ("Rare", "Duo with Hera")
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
-- moving on interrupts what is left. PARTS below is the whole mapping from
-- item fields to what the control speaks.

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
    local leaves = {}
    for _, msg in pairs(texts) do
        message.leaves(msg, leaves)
    end
    return gametext.keywords_of(leaves)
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
    return message.join("list", table.unpack(pieces, 1, #pieces))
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
    return message.join("list", table.unpack(pieces, 1, #pieces))
end

-- A part reading the item snapshot, silent when there is none (its
-- source failed and was reported).
local function from_item(read)
    return function(item)
        if item ~= nil then
            return read(item)
        end
    end
end

local function field(name)
    return from_item(function(item)
        return value_of(item[name])
    end)
end

-- Item fields to control parts (core.graph.controls), each read from the
-- item snapshot the control takes once per readout. Live parts are
-- watched while the cursor stays.
local PARTS = {
    { kind = "label", text = field("name") },
    { kind = "value", text = field("rarity") },
    { kind = "value", text = field("value"), live = true },
    { kind = "state", text = field("state"), live = true },
    { kind = "disabled", text = field("disabled"), live = true },
    { kind = "description", text = field("description") },
    { kind = "details", text = from_item(info.details) },
    { kind = "panel", text = field("panel"), live = true },
    { kind = "tooltips", text = from_item(info.tooltips) },
}

-- A control for an item: the item itself, or a function returning it,
-- read afresh for each readout (for an entry whose game component comes
-- and goes, as a list turns its pages). extra: further control fields
-- (ref, land, activate, land_group, ...; see game.bind).
function info.control(item, extra)
    local spec = {
        source = type(item) == "function" and item or function()
            return item
        end,
        parts = PARTS,
    }
    for key, value in pairs(extra or {}) do
        spec[key] = value
    end
    return controls.item(spec)
end

return info
