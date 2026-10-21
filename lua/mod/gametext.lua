-- The game's text, filled in as the engine would (core.gametext), in the
-- game's current language.
--
-- Entries come from the native text database (the game's text files, read
-- on the player's machine), English filling any gap. While a language is
-- still loading, a display name falls back to the game's GetDisplayName and
-- a description is empty. Icons are spoken through the mod's "icons" string
-- table, keyed by the icon's name: "game:<id>" speaks the game's own text
-- for that id (so it follows the game's language), anything else is the
-- mod's words. Inline images (@GUI\Icons\LoadingSymbol_01) are named in
-- the same table, by file name. Icons and images it does not name are
-- dropped: most images are decoration (bullets, dividers). A control glyph ({I})
-- is spoken as what the control is bound to (mod.controls).

local core_gametext = require("core.gametext")
local locale = require("core.locale")
local message = require("core.message")
local controls = require("mod.controls")
local native = require("mod.native")

local gametext = {}

local function display_name(id)
    local lookup = rawget(_G, "GetDisplayName")
    local text = lookup and lookup({ Text = id })
    if text == nil or text == "" or text == id then
        return nil
    end
    return text
end

local function entry(id)
    if type(id) ~= "string" or id == "" then
        return nil
    end
    local name, description, status = native.game_text(locale.language(), id)
    if status == "loading" then
        return display_name(id), nil
    end
    return name, description
end

-- Icon names carry variants ("EarthNoTooltip", "Health_Small"); the base
-- name is tried after the full one, then the resource it names, then an
-- icon drawn with the same picture. An icon named by an entry being read
-- is dropped (see core.gametext): "Health" is "{!Icons.Health} Life".
local resolver

-- A resource's icon is named after the resource ("MixerShadowIconAlt" for
-- MixerShadow, Shadow), or is the picture it is drawn with in text (its
-- TextIconPath, "GiftDrop_Text" for Nectar): its game name, when the icon
-- table has none.
local function resource_icon(name)
    local resources = rawget(_G, "ResourceData")
    if type(resources) ~= "table" then
        return nil
    end
    local base = name:gsub("_?NoTooltip$", ""):gsub("IconAlt$", ""):gsub("Icon$", "")
    if resources[base] ~= nil then
        return "game:" .. base
    end
    for resource, data in pairs(resources) do
        local path = type(data) == "table" and data.TextIconPath
        if type(path) == "string" and path:match("([^\\/]+)$") == name then
            return "game:" .. resource
        end
    end
    return nil
end

-- The icon table's words for an icon, by its name or base name.
local function named_icon(name)
    return locale.find("icons", name)
        or locale.find("icons", (name:gsub("_?NoTooltip$", ""):gsub("_[A-Za-z]+$", "")))
end

-- An icon drawn with the same picture as one the icon table names
-- (IconData's TexturePath): "AllElementsBoonHack" is the Fire picture.
local function same_picture(name)
    local icons = rawget(_G, "IconData")
    local data = type(icons) == "table" and icons[name]
    local texture = type(data) == "table" and data.TexturePath
    if type(texture) ~= "string" then
        return nil
    end
    local names = {}
    for other, other_data in pairs(icons) do
        if other ~= name and type(other_data) == "table" and other_data.TexturePath == texture then
            names[#names + 1] = other
        end
    end
    table.sort(names)
    for _, other in ipairs(names) do
        local words = named_icon(other)
        if words then
            return words
        end
    end
    return nil
end

local function icon(name, reading)
    local words = named_icon(name) or resource_icon(name) or same_picture(name)
    local id = words and words:match("^game:(.+)$")
    if not id then
        return words
    end
    if reading[id] then
        return nil
    end
    return resolver:text(id)
end

resolver = core_gametext.new({
    entry = entry,
    global = function(name)
        return rawget(_G, name)
    end,
    icon = icon,
    glyph = controls.glyph,
})

function gametext.load()
    message.configure({
        game = function(key, options)
            return resolver:text(key, options)
        end,
        markup = function(kind, name)
            return resolver:resolve_markup(kind, name, {}, 0)
        end,
    })
end

-- Whether the game has a name for a text id, for choosing among ids that
-- might name a thing (its own name, its genus).
function gametext.has(id)
    local name = entry(id)
    return name ~= nil and name ~= ""
end

-- The keyword ids a text refers to (options as for message.game), in the
-- order they appear.
function gametext.keywords(id, options)
    local keywords = {}
    local copy = {}
    for k, v in pairs(options or {}) do
        copy[k] = v
    end
    copy.keywords = keywords
    resolver:text(id, copy)
    return keywords
end

-- The keywords several messages from message.game refer to, without
-- repeats.
function gametext.keywords_of(messages)
    local seen, list = {}, {}
    for _, msg in ipairs(messages) do
        if msg.kind == "game" then
            for _, keyword in ipairs(gametext.keywords(msg.key, msg.options)) do
                if not seen[keyword] then
                    seen[keyword] = true
                    list[#list + 1] = keyword
                end
            end
        end
    end
    return list
end

function gametext.describe()
    local ok, status = pcall(function()
        return native.game_text_status()
    end)
    return "game text: " .. (ok and tostring(status) or "unavailable")
end

return gametext
