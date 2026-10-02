local locale = require("core.locale")
local log = require("core.log")

local function setup()
    locale.clear()
    locale.set_language_tables("en", { ui = { hello = "Hello {name}", only_en = "English" } })
    locale.set_language_tables("fr", { ui = { hello = "Bonjour {name}" } })
end

test("looks up the current language, then English", function()
    setup()
    locale.set_language("fr")
    eq(locale.get("ui", "hello"), "Bonjour {name}")
    eq(locale.get("ui", "only_en"), "English")
end)

test("logs a missing key once", function()
    setup()
    local lines = {}
    log.set_sink(function(line) lines[#lines + 1] = line end)
    eq(locale.get("ui", "absent"), nil)
    eq(locale.get("ui", "absent"), nil)
    log.set_sink(nil)
    eq(#lines, 1)
    ok(lines[1]:find("ui.absent", 1, true), lines[1])
end)

test("find is silent", function()
    setup()
    local lines = {}
    log.set_sink(function(line) lines[#lines + 1] = line end)
    eq(locale.find("ui", "absent2"), nil)
    log.set_sink(nil)
    eq(#lines, 0)
end)

test("formats placeholders and leaves unknown ones", function()
    eq(locale.format("{a} of {b} {c}", { a = 1, b = "two" }), "1 of two {c}")
    eq(locale.format("{a}", { a = 2 }, function(v) return "<" .. v .. ">" end), "<2>")
    eq(locale.format("{a}", nil), "{a}")
end)
