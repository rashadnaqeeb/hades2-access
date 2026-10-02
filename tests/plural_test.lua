local plural = require("core.plural")

local function forms(language, numbers)
    local list = {}
    for _, n in ipairs(numbers) do
        list[#list + 1] = plural.form(language, n)
    end
    return list
end

test("English has one and other", function()
    eq(forms("en", { 0, 1, 2, 11, 1.5 }), { 2, 1, 2, 2, 2 })
    eq(plural.forms("en"), { "one", "other" })
end)

test("French and Portuguese count zero as one", function()
    eq(forms("fr", { 0, 1, 1.5, 2 }), { 1, 1, 1, 2 })
    eq(forms("pt-BR", { 0, 1, 2 }), { 1, 1, 2 })
end)

test("Russian and Ukrainian have one, few and many", function()
    eq(forms("ru", { 1, 2, 4, 5, 11, 12, 14, 21, 22, 25, 101, 111, 1.5 }), { 1, 2, 2, 3, 3, 3, 3, 1, 2, 3, 1, 3, 2 })
    eq(forms("uk", { 1, 3, 5 }), { 1, 2, 3 })
end)

test("Polish counts only 1 as one", function()
    eq(forms("pl", { 1, 2, 5, 12, 21, 22, 1.5 }), { 1, 2, 3, 3, 3, 2, 2 })
end)

test("Chinese, Japanese and Korean have one form", function()
    eq(forms("zh-CN", { 1, 2 }), { 1, 1 })
    eq(#plural.forms("ja"), 1)
end)

test("an unknown language counts as English; a non-number takes the last form", function()
    eq(plural.known("xx"), false)
    eq(forms("xx", { 1, 2 }), { 1, 2 })
    eq(plural.form("ru", "many"), 3)
end)
