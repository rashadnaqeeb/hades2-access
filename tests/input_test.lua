local input = require("core.input")
local keys = require("core.keys")

local mac = keys.map("macos")

local function registry()
    local reg = input.new()
    local fired = {}
    reg:add({ id = "speech.repeat", category = "global", bindings = { "Ctrl+Shift+R" },
        perform = function() fired[#fired + 1] = "repeat" end })
    reg:add({ id = "menu.down", category = "menu", repeats = true, bindings = { "Down", "S" },
        perform = function() fired[#fired + 1] = "down" end })
    reg:add({ id = "menu.search", category = "menu", bindings = { "Ctrl+Shift+R" },
        perform = function() fired[#fired + 1] = "search" end })
    return reg, fired
end

local function key(name, mods, extra)
    local event = { kind = "key", code = mac.code(name), action = "down", mods = mods or 0 }
    for k, v in pairs(extra or {}) do
        event[k] = v
    end
    return event
end

test("parses and formats chords", function()
    eq({ keys.parse("Ctrl+Shift+R") }, { "R", keys.CTRL + keys.SHIFT })
    eq({ keys.parse("Down") }, { "Down", 0 })
    eq(keys.format("R", keys.SHIFT + keys.CTRL), "Ctrl+Shift+R")
    eq(select(2, keys.parse("Ctrl+Bogus")), "unknown key Bogus")
    eq(select(2, keys.parse("Ctrl+Shift")), "no key in Ctrl+Shift")
    eq(select(2, keys.parse("Ctrl+RightShift")), "a chord cannot end in a modifier: Ctrl+RightShift")
    eq(select(2, keys.parse("R+Ctrl")), "the key must come last in R+Ctrl")
end)

test("maps names and codes on both platforms", function()
    eq(mac.code("R"), 15)
    eq(mac.name(126), "Up")
    local win = keys.map("windows")
    eq(win.code("R"), 0x52)
    eq(win.code("F5"), 0x74)
    eq(win.name(0x28), "Down")
end)

test("matches exact chords only", function()
    local reg = registry()
    local live = reg:live({ "global" })
    eq(reg:match(key("R", keys.CTRL + keys.SHIFT), live, mac.name).id, "speech.repeat")
    eq(reg:match(key("R", keys.CTRL), live, mac.name), nil)
    eq(reg:match(key("R"), live, mac.name), nil)
end)

test("the most specific live category claims a chord", function()
    local reg = registry()
    local live = reg:live({ "menu", "global" })
    eq(reg:match(key("R", keys.CTRL + keys.SHIFT), live, mac.name).id, "menu.search")
    eq(reg:match(key("S"), live, mac.name).id, "menu.down")
end)

test("repeats only fire repeating actions", function()
    local reg = registry()
    local live = reg:live({ "menu", "global" })
    eq(reg:match(key("Down", 0, { ["repeat"] = true }), live, mac.name).id, "menu.down")
    live = reg:live({ "global" })
    eq(reg:match(key("R", keys.CTRL + keys.SHIFT, { ["repeat"] = true }), live, mac.name), nil)
end)

test("ignores injected keys, releases and modifier keys", function()
    local reg = registry()
    local live = reg:live({ "menu" })
    eq(reg:match(key("S", 0, { injected = true }), live, mac.name), nil)
    eq(reg:match(key("S", 0, { action = "up" }), live, mac.name), nil)
    eq(reg:match(key("Shift", keys.SHIFT), live, mac.name), nil)
end)

test("builds the swallow spec from live chords", function()
    local reg = registry()
    eq(reg:swallow_spec(reg:live({ "global" }), mac.code), "k15:3")
    eq(reg:swallow_spec(reg:live({ "menu", "global" }), mac.code), "k125:0 k15:3 k1:0")
end)

test("rebinding replaces chords and reports bad ones", function()
    local reg = registry()
    local rejected = reg:set_bindings("speech.repeat", { "F5", "Nope" })
    eq(rejected, { "Nope: unknown key Nope" })
    local live = reg:live({ "global" })
    eq(reg:match(key("F5"), live, mac.name).id, "speech.repeat")
end)

test("parses native event lines", function()
    local events = input.parse_events("key 15 down 3 0\nkey 1 down 0 1 injected\nbutton 11 up\n")
    eq(events[1], { kind = "key", code = 15, action = "down", mods = 3, ["repeat"] = false, injected = false })
    eq(events[2].injected, true)
    eq(events[2]["repeat"], true)
    eq(events[3], { kind = "button", button = 11, action = "up" })
end)
