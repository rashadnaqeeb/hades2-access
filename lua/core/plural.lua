-- Plural forms: which of a template's forms a number takes, by language.
--
-- A string table template writes a plural as {count|form|form...}: the
-- variable, then one form per plural category of the template's language,
-- in the order FORMS gives. English has two ("{count} {count|boon|boons}"),
-- Russian three ("{count} {count|бог|бога|богов}"), Japanese one. The rules
-- are CLDR's cardinal rules for whole numbers; a number with a fraction
-- takes the form CLDR's "other" uses for fractions in that language.
--
-- Languages are the game's own codes (GetLanguage); one with no rule here
-- uses English's.

local plural = {}

-- The names of each language's forms, in the order a template lists them.
local ONE_OTHER = { "one", "other" }
local ONE_FEW_MANY = { "one", "few", "many" }
local OTHER = { "other" }

-- Language -> { forms = names, form = function(n) -> index }.
local function one_other(n)
    return n == 1 and 1 or 2
end

-- French and Portuguese count 0 and 1 (and fractions below 2) as one.
local function zero_one_other(n)
    return math.floor(n) <= 1 and 1 or 2
end

-- Russian, Ukrainian: 1, 21, 31... one; 2-4, 22-24... few; the rest many.
-- Fractions take the few form ("1,5 часа").
local function east_slavic(n)
    if n ~= math.floor(n) then
        return 2
    end
    local ten, hundred = n % 10, n % 100
    if ten == 1 and hundred ~= 11 then
        return 1
    elseif ten >= 2 and ten <= 4 and (hundred < 12 or hundred > 14) then
        return 2
    end
    return 3
end

-- Polish: only 1 is one; 2-4, 22-24... few; the rest many. Fractions take
-- the few form.
local function polish(n)
    if n ~= math.floor(n) then
        return 2
    end
    local ten, hundred = n % 10, n % 100
    if n == 1 then
        return 1
    elseif ten >= 2 and ten <= 4 and (hundred < 12 or hundred > 14) then
        return 2
    end
    return 3
end

local function only(_)
    return 1
end

local RULES = {
    en = { forms = ONE_OTHER, form = one_other },
    de = { forms = ONE_OTHER, form = one_other },
    el = { forms = ONE_OTHER, form = one_other },
    es = { forms = ONE_OTHER, form = one_other },
    it = { forms = ONE_OTHER, form = one_other },
    tr = { forms = ONE_OTHER, form = one_other },
    fr = { forms = ONE_OTHER, form = zero_one_other },
    ["pt-BR"] = { forms = ONE_OTHER, form = zero_one_other },
    ru = { forms = ONE_FEW_MANY, form = east_slavic },
    uk = { forms = ONE_FEW_MANY, form = east_slavic },
    pl = { forms = ONE_FEW_MANY, form = polish },
    ja = { forms = OTHER, form = only },
    ko = { forms = OTHER, form = only },
    ["zh-CN"] = { forms = OTHER, form = only },
    ["zh-TW"] = { forms = OTHER, form = only },
}

local function rule(language)
    return RULES[language] or RULES.en
end

-- Whether the mod knows this language code.
function plural.known(language)
    return RULES[language] ~= nil
end

-- The names of a language's forms, in template order.
function plural.forms(language)
    return rule(language).forms
end

-- Which form (1-based) a number takes in a language. A value that is not a
-- number takes the last form.
function plural.form(language, n)
    local r = rule(language)
    n = tonumber(n)
    if n == nil then
        return #r.forms
    end
    return r.form(math.abs(n))
end

return plural
