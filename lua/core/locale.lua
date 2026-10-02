-- The mod's string tables.
--
-- Every string the mod speaks comes from a table here, looked up by key:
-- locale/<language>/<table>.json holds { "key": "template" } for one table
-- in one language. Language codes are the game's own (GetLanguage). English
-- is always loaded and is the fallback for a key the current language
-- lacks. A key missing from English too is logged once and spoken as the
-- key itself, so the gap is heard and found.
--
-- Templates name their variables in braces, such as "{index} of {count}",
-- and write a plural as the variable and its forms, such as
-- "{count} {count|boon|boons}" (core.plural gives each language's forms).
-- format() fills them, leaving unknown names as they are.
--
-- The "punctuation" table holds what joins pieces of speech (see
-- punctuation()), so a language that writes lists with "、" or words
-- without spaces says so in its table rather than in code. docs/translating.md
-- says how every string is translated.

local log = require("core.log")
local plural = require("core.plural")

local locale = {}

locale.FALLBACK = "en"

-- What punctuation() gives when no table is loaded (pure code and its
-- tests); locale/en/punctuation.json says the same.
locale.PUNCTUATION = {
    list = ", ", -- between items or facts in a list
    words = " ", -- between words, and after a sentence's end mark
    sentence = ". ", -- a sentence break where a line ended with no mark
}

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

-- The template for a key and the language it came from: the current
-- language, else English; nil, logged once, if neither has it.
function locale.get(table_name, key)
    local template = find(current, table_name, key)
    if template ~= nil then
        return template, current
    end
    template = find(locale.FALLBACK, table_name, key)
    if template == nil then
        log.warn_once("locale:" .. table_name .. "." .. key, "missing string %s.%s", table_name, key)
        return nil
    end
    return template, locale.FALLBACK
end

-- Like get, but silent when missing: for optional strings.
function locale.find(table_name, key)
    return find(current, table_name, key) or find(locale.FALLBACK, table_name, key)
end

-- Punctuation for joining speech in the current language: "list", "words"
-- or "sentence" (locale.PUNCTUATION).
function locale.punctuation(name)
    local mark = locale.find("punctuation", name) or locale.PUNCTUATION[name]
    assert(mark, "locale: unknown punctuation " .. tostring(name))
    return mark
end

-- Splits "boon|boons" into its forms.
local function split_forms(forms)
    local list = {}
    for form in (forms .. "|"):gmatch("([^|]*)|") do
        list[#list + 1] = form
    end
    return list
end

-- Fills {name} placeholders and {name|form|form...} plurals from vars.
-- Each value is passed through `render` if given, else tostring; a plural
-- picks its form by the rendered number in `language` (the template's,
-- default the current one).
function locale.format(template, vars, render, language)
    if not vars then
        return template
    end
    language = language or current
    return (template:gsub("{([A-Za-z_][A-Za-z0-9_]*)(|?[^{}]*)}", function(name, forms)
        local value = vars[name]
        if value == nil then
            return nil
        end
        local rendered = render and render(value) or tostring(value)
        if forms == "" then
            return rendered
        end
        local list = split_forms(forms:sub(2))
        return list[math.min(plural.form(language, rendered), #list)]
    end))
end

-- The variables a template uses, as name -> list of plural form counts
-- (empty for a plain placeholder): for checking translations against
-- English.
function locale.placeholders(template)
    local found = {}
    for name, forms in template:gmatch("{([A-Za-z_][A-Za-z0-9_]*)(|?[^{}]*)}") do
        found[name] = found[name] or {}
        if forms ~= "" then
            local counts = found[name]
            counts[#counts + 1] = #split_forms(forms:sub(2))
        end
    end
    return found
end

return locale
