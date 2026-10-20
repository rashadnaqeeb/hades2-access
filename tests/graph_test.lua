local announcer = require("core.graph.announcer")
local builder = require("core.graph.builder")
local controls = require("core.graph.controls")
local keygraph = require("core.graph.keygraph")
local locale = require("core.locale")
local message = require("core.message")
local navigator = require("core.graph.navigator")

local function setup()
    locale.clear()
    locale.set_language_tables("en", {
        ui = {
            ["role.button"] = "button",
            ["role.toggle"] = "toggle",
            ["ui.position"] = "{index} of {count}",
            ["ui.expanded"] = "expanded",
            ["ui.collapsed"] = "collapsed",
            ["ui.no_activate"] = "No action",
        },
    })
    message.configure({})
    announcer.configure({
        position = function(index, count)
            return message.t("ui.position", { index = index, count = count })
        end,
        expansion = function(expanded)
            return message.t(expanded and "ui.expanded" or "ui.collapsed")
        end,
    })
end

local function item(label, extra)
    local spec = { label = label }
    for k, v in pairs(extra or {}) do
        spec[k] = v
    end
    return controls.item(spec)
end

local function edge(render, key, dir)
    local e = render.nodes[key].edges[dir]
    return e and e.to
end

test("a plain list wires up and down and numbers its items", function()
    setup()
    local b = builder.new()
    b:add("a", item("A")):add("b", item("B")):add("c", item("C"))
    local r = b:build()
    eq(edge(r, "a", "down"), "b")
    eq(edge(r, "b", "up"), "a")
    eq(edge(r, "c", "down"), nil)
    eq(edge(r, "a", "right"), nil)
    eq(r.nodes.b.index, 2)
    eq(r.nodes.b.count, 3)
    eq(r.start, "a")
end)

test("rows wire left and right, and keyed rows keep the column", function()
    setup()
    local b = builder.new()
    b:row("grid"):add("a1", item("A1")):add("a2", item("A2")):end_row()
    b:row("grid"):add("b1", item("B1")):add("b2", item("B2")):end_row()
    b:row():add("c1", item("C1")):add("c2", item("C2")):end_row()
    local r = b:build()
    eq(edge(r, "a1", "right"), "a2")
    eq(edge(r, "a2", "left"), "a1")
    eq(edge(r, "a2", "down"), "b2")
    eq(edge(r, "b2", "down"), "c1")
    eq(r.nodes.a2.index, 2)
    eq(r.nodes.a2.count, 2)
end)

test("a grid moves by column, into a shorter row's last cell, with no positions", function()
    setup()
    local b = builder.new()
    local function cells(...)
        local list = {}
        for _, key in ipairs({ ... }) do
            list[#list + 1] = { key = key, control = item(key:upper()) }
        end
        return list
    end
    b:grid("g", { cells("a1", "a2", "a3"), cells("b1", "b2") })
    b:add("close", controls.button({ label = "Close" }))
    b:add("info", controls.button({ label = "Info" }))
    local r = b:build()
    eq(edge(r, "a2", "down"), "b2")
    eq(edge(r, "a3", "down"), "b2", "the shorter row's last cell")
    eq(edge(r, "b1", "up"), "a1")
    eq(edge(r, "b2", "right"), nil)
    eq(edge(r, "a3", "right"), nil)
    eq(edge(r, "b2", "down"), "close")
    eq(edge(r, "close", "up"), "b1")
    eq(r.nodes.a2.index, nil)
    eq(r.nodes.b1.count, nil)
    eq(r.nodes.close.count, 2, "the controls after it are numbered as before")
end)

test("a land group is numbered apart from the controls after it", function()
    setup()
    local b = builder.new()
    b:add("a", item("A", { land_group = "boons" })):add("b", item("B", { land_group = "boons" }))
    b:add("reroll", controls.button({ label = "Reroll" }))
    local r = b:build()
    eq(r.nodes.b.count, 2)
    eq(r.nodes.reroll.count, nil)
    eq(edge(r, "b", "down"), "reroll", "every control is reached with the arrows")
end)

test("columns are lists side by side, numbered apart", function()
    setup()
    local b = builder.new()
    b:columns("cols", {
        { { key = "a", control = item("A") }, { key = "b", control = item("B") }, { key = "c", control = item("C") } },
        { { key = "x", control = item("X") }, { key = "y", control = item("Y") } },
    })
    local r = b:build()
    eq(edge(r, "a", "down"), "b")
    eq(edge(r, "b", "right"), "y")
    eq(edge(r, "c", "right"), "y", "a shorter column takes its last row")
    eq(edge(r, "x", "left"), "a")
    eq(edge(r, "y", "down"), nil)
    eq(r.nodes.c.index, 3)
    eq(r.nodes.y.count, 2)
end)

test("a column's heading is spoken on entering it and is never a stop", function()
    setup()
    local b = builder.new()
    b:columns("cols", {
        { label = "Rewards", { key = "a", control = item("A") }, { key = "b", control = item("B") } },
        { label = "Exits", { key = "x", control = item("X") } },
    })
    local r = b:build()
    eq(edge(r, "b", "right"), "x", "from the bottom of a longer column")
    eq(edge(r, "x", "left"), "a")
    eq(r.start, "a")
    eq(announcer.compose(nil, r.nodes.a):resolve(), "Rewards, A, 1 of 2")
    eq(announcer.compose(announcer.path(r.nodes.a), r.nodes.b):resolve(), "B, 2 of 2")
    eq(announcer.compose(announcer.path(r.nodes.b), r.nodes.x):resolve(), "Exits, X")
    eq(announcer.compose(announcer.path(r.nodes.x), r.nodes.a):resolve(), "Rewards, A, 1 of 2")
end)

test("raw nodes take explicit edges and seams to rows are stitched", function()
    setup()
    local b = builder.new()
    b:add("title", item("Title"))
    b:node("g1", item("G1")):node("g2", item("G2"))
    b:connect("g1", "right", "g2"):connect("g2", "left", "g1")
    b:add("done", item("Done"))
    local r = b:build()
    eq(edge(r, "title", "down"), "g1")
    eq(edge(r, "g1", "up"), "title")
    eq(edge(r, "g2", "down"), "done")
    eq(edge(r, "g1", "right"), "g2")
end)

-- A list whose contents the test changes between renders.
local function list_graph(items, extra)
    local state = keygraph.state()
    local g = keygraph.new(function()
        local b = builder.new(state.expanded)
        if extra then
            extra(b)
        end
        for _, entry in ipairs(items) do
            b:add(entry.key, item(entry.key, { ref = entry.ref, land_group = "list" }))
        end
        return b:build()
    end, state)
    return g, state
end

test("reconcile follows the game table when its key changes", function()
    setup()
    local boon = {}
    local items = { { key = "a" }, { key = "b", ref = boon }, { key = "c" } }
    local g, state = list_graph(items)
    g:move("down")
    eq(state.cur.key, "b")
    items[2] = { key = "renamed", ref = boon }
    g:rerender()
    eq(state.cur.key, "renamed")
end)

test("reconcile lands on the next survivor of a vanished row's group", function()
    setup()
    local items = { { key = "a" }, { key = "b" }, { key = "c" } }
    local g, state = list_graph(items, function(b)
        b:add("header", controls.line("Header"))
    end)
    g:move("down")
    g:move("down")
    eq(state.cur.key, "b")
    table.remove(items, 2)
    g:rerender()
    eq(state.cur.key, "c")
    table.remove(items, 2)
    g:rerender()
    eq(state.cur.key, "a", "then the previous, never the header")
end)

test("a fresh graph lands on the selected control", function()
    setup()
    local g, state = keygraph.new(function()
        local b = builder.new()
        b:add("easy", controls.choice({ label = "Easy" }))
        b:add("hard", controls.choice({ label = "Hard", selected = "selected" }))
        return b:build()
    end), nil
    g:rerender()
    eq(g.state.cur.key, "hard")
end)

test("groups expand and collapse with their children", function()
    setup()
    local state = keygraph.state()
    local g = keygraph.new(function()
        local b = builder.new(state.expanded)
        b:group("zeus", controls.group({ label = "Zeus" }))
        b:add("bolt", item("Bolt"))
        b:pop()
        b:add("other", item("Other"))
        return b:build()
    end, state)
    g:rerender()
    eq(g.current.nodes.bolt, nil)
    eq(g:tree_right(), "expanded")
    ok(g.current.nodes.bolt)
    local kind = g:tree_right()
    eq(kind, "descended")
    eq(state.cur.key, "bolt")
    kind = g:tree_left()
    eq(kind, "ascended")
    eq(state.cur.key, "zeus")
    eq(g:tree_left(), "collapsed")
    eq(g.current.nodes.bolt, nil)
end)

test("the announcer reads entered contexts, then the control and its position", function()
    setup()
    local b = builder.new()
    b:add("title", item("Title"))
    b:context("boons", "Boons", { role = "list" })
    b:add("a", item("Bolt", { value = "rare" }))
    b:add("b", item("Strike"))
    b:pop()
    local r = b:build()
    eq(announcer.compose(nil, r.nodes.a):resolve(), "Boons, list, Bolt, rare, 1 of 2")
    eq(announcer.compose(announcer.path(r.nodes.a), r.nodes.b):resolve(), "Strike, 2 of 2")
    eq(announcer.compose(announcer.path(r.nodes.b), r.nodes.title):resolve(), "Title")
end)

test("the announcer orders parts by the control type and skips empty ones", function()
    setup()
    local b = builder.new()
    b:add("t", controls.toggle({ label = "Music", value = function()
        return "on"
    end, disabled = function()
        return nil
    end }))
    local r = b:build()
    eq(announcer.compose(nil, r.nodes.t):resolve(), "Music, toggle, on")
end)

-- A navigator over a screen whose build the test controls, recording speech.
local function nav_fixture(build)
    local spoken = {}
    local nav = navigator.new({
        say = function(msg, options)
            spoken[#spoken + 1] = (options.interrupt and "! " or "") .. msg:resolve()
        end,
    })
    nav:attach({ key = "screen", build = function(_, b)
        build(b)
    end })
    return nav, spoken
end

test("the navigator announces the first landing once and moves interrupting", function()
    setup()
    local landed = {}
    local nav, spoken = nav_fixture(function(b)
        b:add("a", item("A", { land = function()
            landed[#landed + 1] = "a"
        end }))
        b:add("b", item("B", { land = function()
            landed[#landed + 1] = "b"
        end }))
    end)
    nav:tick(1)
    nav:tick(2)
    nav:tick(20)
    eq(spoken, { "A, 1 of 2" })
    nav:arrow("down")
    eq(spoken[2], "! B, 2 of 2")
    eq(landed, { "a", "b" })
end)

test("the navigator speaks a changed live part alone", function()
    setup()
    local level = 1
    local nav, spoken = nav_fixture(function(b)
        b:add("pom", item("Pom", { value = function()
            return "level " .. level
        end }))
    end)
    nav:tick(1)
    level = 2
    nav:tick(2)
    eq(spoken, { "Pom, level 1", "level 2" })
end)

test("activating speaks feedback; a control without the action says so", function()
    setup()
    local on = false
    local nav, spoken = nav_fixture(function(b)
        b:add("t", controls.toggle({ label = "Music", value = function()
            return on and "on" or "off"
        end, activate = function()
            on = not on
        end }))
        b:add("x", item("Plain"))
    end)
    nav:tick(1)
    nav:invoke("activate")
    eq(spoken[#spoken], "! on")
    nav:tick(2)
    eq(#spoken, 2, "the live watch does not repeat the feedback")
    nav:arrow("down")
    nav:invoke("activate")
    eq(spoken[#spoken], "! No action")
end)

test("a covered screen keeps its place; a closed one is forgotten", function()
    setup()
    local nav, spoken = nav_fixture(function(b)
        b:add("a", item("A")):add("b", item("B"))
    end)
    local first = nav.screen
    nav:tick(1)
    nav:arrow("down")
    nav:attach({ key = "other", build = function(_, b)
        b:add("x", item("X"))
    end })
    nav:tick(2)
    nav:attach(first)
    nav:tick(3)
    eq(spoken[#spoken], "B, 2 of 2")
    nav:closed("screen")
    nav:attach(first)
    nav:tick(4)
    eq(spoken[#spoken], "A, 1 of 2")
end)

test("a control with a source reads one snapshot per readout", function()
    setup()
    local reads = 0
    local b = builder.new()
    b:add("pom", controls.item({
        source = function()
            reads = reads + 1
            return { name = "Pom", level = 3 }
        end,
        label = function(thing)
            return thing.name
        end,
        value = function(thing)
            return "level " .. thing.level
        end,
    }))
    local r = b:build()
    eq(announcer.compose(nil, r.nodes.pom):resolve(), "Pom, level 3")
    eq(reads, 1)
end)

test("a failing part is silent and reported; the rest is still read", function()
    setup()
    local reported = {}
    announcer.configure({
        report = function(context)
            reported[#reported + 1] = context
        end,
    })
    local b = builder.new()
    b:add("x", controls.item({ label = "Bolt", description = function()
        error("broken")
    end, state = "equipped" }))
    local r = b:build()
    eq(announcer.compose(nil, r.nodes.x):resolve(), "Bolt, equipped")
    eq(reported, { "part description" })
end)

test("tooltips wait for the delay the hook gives, and none without it", function()
    setup()
    local now, delay = 0, 2
    local spoken = {}
    local nav = navigator.new({
        say = function(msg)
            spoken[#spoken + 1] = msg:resolve()
        end,
        clock = function()
            return now
        end,
        tooltip_delay = function()
            return delay
        end,
    })
    nav:attach({ key = "s", build = function(_, b)
        b:add("a", controls.item({ label = "A", tooltips = "about A" }))
    end })
    nav:tick(1)
    now = 1.9
    nav:tick(2)
    eq(spoken, { "A" })
    now = 2.1
    nav:tick(3)
    eq(spoken, { "A", "about A" })
    delay = nil
    nav:closed("s")
    nav:attach({ key = "t", build = function(_, b)
        b:add("a", controls.item({ label = "A", tooltips = "about A" }))
    end })
    nav:tick(4)
    now = 100
    nav:tick(5)
    eq(spoken, { "A", "about A", "A" })
end)

test("Home and End go to the top and bottom of a list, or of the column in columns and grids", function()
    setup()
    local function cells(...)
        local list = {}
        for _, key in ipairs({ ... }) do
            list[#list + 1] = { key = key, control = item(key:upper()) }
        end
        return list
    end
    local nav, spoken = nav_fixture(function(b)
        b:grid("g", { cells("a1", "a2"), cells("b1", "b2"), cells("c1", "c2") })
        b:add("close", controls.button({ label = "Close" }))
    end)
    nav:tick(1)
    nav:arrow("right")
    nav:jump("down")
    eq(spoken[#spoken], "! Close, button", "the bottom of the screen, below the grid")
    nav:jump("up")
    eq(spoken[#spoken], "! A1", "the top, in the column entered from below")
    nav:arrow("right")
    nav:arrow("down")
    nav:jump("down")
    eq(spoken[#spoken], "! Close, button")
    local count = #spoken
    nav:jump("down")
    eq(#spoken, count, "already at the bottom: nothing to say")

    local columns, said = nav_fixture(function(b)
        b:columns("cols", {
            cells("x", "y", "z"),
            cells("p", "q"),
        })
    end)
    columns:tick(1)
    columns:arrow("right")
    columns:jump("down")
    eq(said[#said], "! Q, 2 of 2", "stays in its column")
    columns:arrow("left")
    columns:jump("down")
    eq(said[#said], "! Z, 3 of 3")
    columns:jump("up")
    eq(said[#said], "! X, 1 of 3")
end)
