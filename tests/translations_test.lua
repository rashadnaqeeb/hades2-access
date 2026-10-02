-- The string tables as shipped: every language checked against English
-- (tests/translations.lua), and every key the code names present in
-- English.

local translations = dofile("tests/translations.lua")(require)

test("the string tables have no problems", function()
    local problems = translations.problems()
    eq(problems, {}, table.concat(problems, "\n"))
end)

test("every key the code names is in English", function()
    local problems = translations.unknown_code_keys()
    eq(problems, {}, table.concat(problems, "\n"))
end)
