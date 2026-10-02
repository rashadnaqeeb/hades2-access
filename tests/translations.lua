-- Checking the string tables (locale/<language>/<table>.json) against
-- English: used by tests/translations_test.lua and
-- scripts/locale-status.sh. Load with dofile("tests/translations.lua") and
-- call the result with a require that reaches lua/ (the test runner's, or
-- Lua's own with package.path set).
--
-- Problems are what would be heard wrong: a file that does not parse or
-- is not a flat table of strings, a folder that is not one of the game's
-- language codes, a table or key English does not have (a typo or a
-- renamed key, never spoken), a template whose variables differ from
-- English's, and a plural with the wrong number of forms for its language.
-- A key a language lacks is not a problem (English is spoken instead);
-- missing() lists them for translators.

return function(require)
    local json = require("core.json")
    local locale = require("core.locale")
    local plural = require("core.plural")

    local translations = {}

    local function read(path)
        local file = io.open(path, "rb")
        if not file then
            return nil
        end
        local text = file:read("*a")
        file:close()
        return text
    end

    local function lines_of(command)
        local pipe = io.popen(command)
        local list = {}
        for line in pipe:read("*a"):gmatch("[^\n]+") do
            list[#list + 1] = line
        end
        pipe:close()
        return list
    end

    -- The language folders, English first.
    function translations.languages()
        local list = { locale.FALLBACK }
        for _, name in ipairs(lines_of("ls locale")) do
            if name ~= locale.FALLBACK then
                list[#list + 1] = name
            end
        end
        return list
    end

    -- A language's tables (table name -> key -> template) and the problems
    -- reading them.
    function translations.load(language)
        local tables, problems = {}, {}
        for _, file in ipairs(lines_of("ls locale/" .. language .. " 2>/dev/null")) do
            local name = file:match("^(.+)%.json$")
            local path = "locale/" .. language .. "/" .. file
            if not name then
                problems[#problems + 1] = path .. ": not a .json file"
            else
                local data, err = json.decode(read(path) or "")
                if type(data) ~= "table" then
                    problems[#problems + 1] = path .. ": " .. tostring(err)
                else
                    for key, value in pairs(data) do
                        if type(value) ~= "string" then
                            problems[#problems + 1] = path .. ": " .. tostring(key) .. " is not a string"
                            data[key] = nil
                        end
                    end
                    tables[name] = data
                end
            end
        end
        return tables, problems
    end

    local function sorted_keys(map)
        local keys = {}
        for key in pairs(map) do
            keys[#keys + 1] = key
        end
        table.sort(keys)
        return keys
    end

    local function names_of(placeholders)
        return table.concat(sorted_keys(placeholders), ", ")
    end

    -- Problems in one template of a language: plurals with the wrong
    -- number of forms, and with `english` given, variables that differ.
    local function check_template(language, where, template, english)
        local problems = {}
        local found = locale.placeholders(template)
        local forms = #plural.forms(language)
        for name, counts in pairs(found) do
            for _, count in ipairs(counts) do
                if count ~= forms then
                    problems[#problems + 1] = string.format("%s: {%s|...} has %d forms; %s needs %d (%s)", where,
                        name, count, language, forms, table.concat(plural.forms(language), ", "))
                end
            end
        end
        if english then
            local expected = locale.placeholders(english)
            if names_of(found) ~= names_of(expected) then
                problems[#problems + 1] = string.format("%s: uses {%s}, English uses {%s}", where, names_of(found),
                    names_of(expected))
            end
        end
        return problems
    end

    -- Every problem in every language, as lines.
    function translations.problems()
        local problems = {}
        local function add(list)
            for _, line in ipairs(list) do
                problems[#problems + 1] = line
            end
        end
        local english, english_problems = translations.load(locale.FALLBACK)
        add(english_problems)
        for _, language in ipairs(translations.languages()) do
            local tables = english
            if language ~= locale.FALLBACK then
                local language_problems
                tables, language_problems = translations.load(language)
                add(language_problems)
                if not plural.known(language) then
                    problems[#problems + 1] = "locale/" .. language .. ": not one of the game's language codes"
                end
            end
            for _, name in ipairs(sorted_keys(tables)) do
                local entries = tables[name]
                local base = english[name]
                if not base then
                    problems[#problems + 1] = "locale/" .. language .. "/" .. name .. ".json: English has no such table"
                end
                for _, key in ipairs(sorted_keys(entries)) do
                    local where = language .. " " .. name .. "." .. key
                    if base and base[key] == nil then
                        problems[#problems + 1] = where .. ": English has no such key"
                    else
                        add(check_template(language, where, entries[key],
                            language ~= locale.FALLBACK and base and base[key] or nil))
                    end
                end
            end
        end
        return problems
    end

    -- The English keys a language lacks, as "table.key", in order.
    function translations.missing(language)
        local english = translations.load(locale.FALLBACK)
        local tables = translations.load(language)
        local list = {}
        for _, name in ipairs(sorted_keys(english)) do
            local entries = tables[name] or {}
            for _, key in ipairs(sorted_keys(english[name])) do
                if entries[key] == nil then
                    list[#list + 1] = name .. "." .. key
                end
            end
        end
        return list
    end

    -- Keys the Lua code names literally (message.t, message.localized,
    -- locale.get and locale.find) that English lacks, as lines. Keys built
    -- at run time ("role." .. kind) are not seen.
    function translations.unknown_code_keys()
        local english = translations.load(locale.FALLBACK)
        local problems = {}
        local function check(path, line_number, table_name, key)
            if not (english[table_name] and english[table_name][key]) then
                problems[#problems + 1] = string.format("%s:%d: %s.%s is not in English", path, line_number,
                    table_name, key)
            end
        end
        for _, path in ipairs(lines_of("find lua -name '*.lua' | sort")) do
            local source = read(path) or ""
            local line_number = 0
            for line in (source .. "\n"):gmatch("([^\n]*)\n") do
                line_number = line_number + 1
                if not line:find("^ *%-%-") then
                    for key in line:gmatch("message%.t%(\"([^\"]+)\"[,)]") do
                        check(path, line_number, "ui", key)
                    end
                    for table_name, key in line:gmatch("message%.localized%(\"([^\"]+)\", \"([^\"]+)\"[,)]") do
                        check(path, line_number, table_name, key)
                    end
                    for table_name, key in line:gmatch("locale%.[gf][ei][tn]d?%(\"([^\"]+)\", \"([^\"]+)\"%)") do
                        check(path, line_number, table_name, key)
                    end
                end
            end
        end
        return problems
    end

    return translations
end
