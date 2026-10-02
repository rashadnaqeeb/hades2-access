-- The player's language: loads the mod's string tables for it and follows
-- the game's language setting, and tells core.message how to read the
-- game's own text and markup.
--
-- The game's language is polled every frame (GetLanguage), so a change in
-- the game's options is heard at once. Tables are read from
-- locale/<language>/*.json; English is always loaded as the fallback.

local json = require("core.json")
local locale = require("core.locale")
local log = require("core.log")
local message = require("core.message")
local native = require("mod.native")

local language = {}

local function load_tables(code)
    local tables = {}
    local list = native.list("locale/" .. code)
    if list then
        for path in list:gmatch("[^\n]+") do
            local name = path:match("([^/]+)%.json$")
            if name then
                local source, read_err = native.read(path)
                local data, decode_err = json.decode(source or "")
                if type(data) == "table" then
                    tables[name] = data
                else
                    log.error("cannot load %s: %s", path, tostring(read_err or decode_err))
                end
            end
        end
    end
    locale.set_language_tables(code, tables)
end

-- The game's text for a text key, or nil. GetDisplayName returns the key
-- itself when it has no text for it.
local function game_text(key)
    local lookup = rawget(_G, "GetDisplayName")
    if not lookup or key == nil then
        return nil
    end
    local text = lookup({ Text = key })
    if text == nil or text == "" or text == key then
        return nil
    end
    return text
end

-- Follows a dotted path from the globals.
local function global_path(path)
    local value = _G
    for part in path:gmatch("[^.]+") do
        if type(value) ~= "table" then
            return nil
        end
        value = value[part]
    end
    return value
end

-- Words for markup in game text (core.text). First version: keywords and
-- variables that name a text key are spoken; icons and control glyphs are
-- dropped.
local function markup(kind, name)
    if kind ~= "var" then
        return nil
    end
    local keyword = name:match("^Keywords%.(.+)$")
    if keyword then
        return game_text(keyword)
    end
    local value = global_path(name)
    if type(value) == "number" then
        return tostring(value)
    elseif type(value) == "string" then
        return game_text(value)
    end
    return nil
end

local function game_language()
    local get = rawget(_G, "GetLanguage")
    return get and get({}) or locale.FALLBACK
end

function language.load()
    locale.clear()
    load_tables(locale.FALLBACK)
    message.configure({ game = game_text, markup = markup })
    language.tick()
end

function language.tick()
    local code = game_language()
    if code == locale.language() then
        return
    end
    if not locale.loaded(code) then
        load_tables(code)
    end
    locale.set_language(code)
    log.info("language: %s", code)
end

return language
