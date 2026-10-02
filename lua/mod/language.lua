-- The player's language: loads the mod's string tables for it and follows
-- the game's language setting. Game text follows the same language
-- (mod.gametext).
--
-- The game's language is polled every frame (GetLanguage), so a change in
-- the game's options is heard at once. Tables are read from
-- locale/<language>/*.json; English is always loaded as the fallback.

local json = require("core.json")
local locale = require("core.locale")
local log = require("core.log")
local gametext = require("mod.gametext")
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

local function game_language()
    local get = rawget(_G, "GetLanguage")
    return get and get({}) or locale.FALLBACK
end

function language.load()
    locale.clear()
    load_tables(locale.FALLBACK)
    gametext.load()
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
