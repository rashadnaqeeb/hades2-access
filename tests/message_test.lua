local message = require("core.message")
local locale = require("core.locale")
local text = require("core.text")

local function setup()
    locale.clear()
    locale.set_language_tables("en", { ui = { position = "{index} of {count}", item = "{name}, {state}" } })
    locale.set_language_tables("fr", { ui = { position = "{index} sur {count}" } })
    message.configure({
        game = function(key)
            local texts = { Boon = "{#BoldFormat}Zeus{#Prev} Boon", Empty = "" }
            return texts[key] and text.clean(texts[key])
        end,
    })
end

test("resolves templates with variables", function()
    setup()
    eq(message.t("position", { index = 2, count = 5 }):resolve(), "2 of 5")
end)

test("resolves at speak time, following the language", function()
    setup()
    local m = message.t("position", { index = 1, count = 3 })
    locale.set_language("fr")
    eq(m:resolve(), "1 sur 3")
    locale.set_language("en")
    eq(m:resolve(), "1 of 3")
end)

test("variables can be messages", function()
    setup()
    local m = message.t("item", { name = message.game("Boon"), state = message.t("position", { index = 1, count = 2 }) })
    eq(m:resolve(), "Zeus Boon, 1 of 2")
end)

test("game text comes from the hook", function()
    setup()
    eq(message.game("Boon"):resolve(), "Zeus Boon")
    eq(message.game("Missing"):resolve(), "")
end)

test("join skips nil and empty parts", function()
    setup()
    local m = message.join(", ", message.raw("a"), nil, message.raw(""), message.game("Empty"), "b")
    eq(m:resolve(), "a, b")
    eq(message.join(", "):resolve(), "")
end)

test("concatenation joins with a space", function()
    setup()
    eq((message.raw("a") .. "b" .. message.raw("c")):resolve(), "a b c")
    eq(tostring(message.raw("x")), "x")
end)

test("a missing key speaks the key", function()
    setup()
    eq(message.t("no.such.key"):resolve(), "no.such.key")
end)

test("leaves reach into nested joins and template variables", function()
    setup()
    local boon = message.game("Boon")
    local nested = message.join(", ", message.raw("a"), message.join(" ", boon, message.t("item", { name = boon })))
    local kinds = {}
    for _, leaf in ipairs(message.leaves(nested)) do
        kinds[#kinds + 1] = leaf.kind .. (leaf.key and (":" .. leaf.key) or "")
    end
    eq(kinds, { "raw", "game:Boon", "localized:item", "game:Boon" })
end)
