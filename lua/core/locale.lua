-- The mod's string tables.
--
-- Every string the mod speaks comes from a table here, looked up by key:
-- locale/<language>/<table>.json holds { "key": "template" } for one table
-- in one language. Language codes are the game's own (GetLanguage). English
-- is always loaded and is the fallback for a key the current language
-- lacks. A key missing from English too is logged once and spoken as the
-- key itself, so the gap is heard and found.
--
-- Templates name their variables in braces, such as "{index} of {count}";
-- format() fills them, leaving unknown names as they are.

local log = require("core.log")

local locale = {}

locale.FALLBACK = "en"

-- language -> table name -> key -> template
local tables = {}
local current = locale.FALLBACK

-- Replaces one language's tables, such as { ui = { ["a.b"] = "..." } }.
function locale.set_language_tables(language, by_table)
    tables[language] = by_table
end

function locale.clear()
    tables = {}
    current = locale.FALLBACK
end

function locale.language()
    return current
end

function locale.set_language(language)
    current = language or locale.FALLBACK
end

-- Whether a language's tables are loaded.
function locale.loaded(language)
    return tables[language] ~= nil
end

local function find(language, table_name, key)
    local by_table = tables[language]
    local entries = by_table and by_table[table_name]
    return entries and entries[key]
end

-- The template for a key in the current language or English; nil, logged
-- once, if neither has it.
function locale.get(table_name, key)
    local template = find(current, table_name, key) or find(locale.FALLBACK, table_name, key)
    if template == nil then
        log.warn_once("locale:" .. table_name .. "." .. key, "missing string %s.%s", table_name, key)
    end
    return template
end

-- Like get, but silent when missing: for optional strings.
function locale.find(table_name, key)
    return find(current, table_name, key) or find(locale.FALLBACK, table_name, key)
end

-- Fills {name} placeholders from vars. Each value is passed through
-- `render` if given, else tostring.
function locale.format(template, vars, render)
    if not vars then
        return template
    end
    return (template:gsub("{([A-Za-z_][A-Za-z0-9_]*)}", function(name)
        local value = vars[name]
        if value == nil then
            return nil
        end
        return render and render(value) or tostring(value)
    end))
end

return locale
