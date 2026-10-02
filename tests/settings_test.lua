local settings = require("core.settings")
local json = require("core.json")

-- A store over an in-memory file.
local function memory(text)
    local file = { text = text, writes = 0 }
    file.store = settings.new({
        read = function()
            return file.text
        end,
        write = function(new_text)
            file.text = new_text
            file.writes = file.writes + 1
            return true
        end,
    })
    return file
end

local function build(store)
    local speech = store.root:category("speech")
    return {
        interrupt = speech:bool("interrupt_focus", true),
        rate = speech:int("rate", 50, { min = 0, max = 100 }),
        voice = speech:choice("voice", "reader", { "reader", "system" }),
        keys = store.root:category("input"):bindings("speech.repeat", { "Ctrl+Shift+R" }),
    }
end

test("defaults hold without a file", function()
    local file = memory(nil)
    local s = build(file.store)
    file.store:load()
    eq(s.interrupt:get(), true)
    eq(s.keys:get(), { "Ctrl+Shift+R" })
    eq(file.writes, 0)
end)

test("setting a value saves the flat file", function()
    local file = memory(nil)
    local s = build(file.store)
    file.store:load()
    eq(s.rate:set(70), true)
    eq(s.rate:set(70), false)
    eq(file.writes, 1)
    local values = json.decode(file.text)
    eq(values["speech.rate"], 70)
    eq(values["speech.interrupt_focus"], true)
    eq(values["input.speech.repeat"], { "Ctrl+Shift+R" })
end)

test("loading applies values, checks them, and keeps unknown keys", function()
    local file = memory(json.encode({
        ["speech.rate"] = 500,
        ["speech.voice"] = "nonsense",
        ["speech.interrupt_focus"] = false,
        ["future.option"] = "kept",
    }))
    local s = build(file.store)
    local heard = {}
    s.interrupt:on_change(function(value) heard[#heard + 1] = value end)
    file.store:load()
    eq(s.rate:get(), 100)
    eq(s.voice:get(), "reader")
    eq(s.interrupt:get(), false)
    eq(heard, { false })
    eq(json.decode(file.text)["future.option"], "kept")
end)

test("a setting defined after loading takes its saved value", function()
    local file = memory(json.encode({ ["late.flag"] = false }))
    file.store:load()
    local flag = file.store.root:category("late"):bool("flag", true)
    eq(flag:get(), false)
end)

test("a damaged file leaves defaults", function()
    local file = memory("{ not json")
    local s = build(file.store)
    file.store:load()
    eq(s.rate:get(), 50)
end)

test("a batch saves once", function()
    local file = memory(nil)
    local s = build(file.store)
    file.store:load()
    file.store:batch(function()
        s.rate:set(10)
        s.voice:set("system")
    end)
    eq(file.writes, 1)
end)

test("values handed out are copies", function()
    local file = memory(nil)
    local s = build(file.store)
    local keys = s.keys:get()
    keys[1] = "changed"
    eq(s.keys:get(), { "Ctrl+Shift+R" })
end)

test("reset restores the default", function()
    local file = memory(nil)
    local s = build(file.store)
    s.rate:set(1)
    s.rate:reset()
    eq(s.rate:get(), 50)
    eq(s.rate:label_key(), "speech.rate")
end)

test("duplicate keys are refused", function()
    local file = memory(nil)
    file.store.root:bool("x", true)
    fails(function() file.store.root:bool("x", true) end, "duplicate key x")
end)
