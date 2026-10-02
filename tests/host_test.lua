-- The Lua host and the module together, in a simulated game: a global
-- table standing in for the game's, a fake native layer reading the
-- repository's files, and the few game functions the module calls.

local function read_file(path)
    local file = io.open(path, "rb")
    if not file then
        return nil, path .. ": not found"
    end
    local text = file:read("*a")
    file:close()
    return text
end

local function list_files(folder)
    local pipe = io.popen("find " .. folder .. " -type f 2>/dev/null | sort")
    local text = pipe:read("*a")
    pipe:close()
    if text == "" then
        return nil, folder .. ": not found"
    end
    return (text:gsub("\n$", ""))
end

-- A fresh simulated game with the host loaded.
local function game()
    local sim = { spoken = {}, logged = {}, data = {}, events = {}, swallowed = nil, version = 1 }
    local G = {}
    for name, value in pairs(_G) do
        G[name] = value
    end
    G._G = G
    G.io, G.os, G.package, G.require = nil, nil, nil, nil
    G.GetLanguage = function()
        return "en"
    end
    G.GetDisplayName = function(args)
        return args.Text
    end
    G.Hades2AccessNative = {
        speak = function(text, interrupt)
            sim.spoken[#sim.spoken + 1] = (interrupt and "! " or "") .. text
        end,
        stop = function() end,
        log = function(text)
            sim.logged[#sim.logged + 1] = text
        end,
        platform = function()
            return "macos"
        end,
        clock = function()
            return 1.5
        end,
        read = read_file,
        list = list_files,
        hash = function(folder)
            return folder .. sim.version
        end,
        read_data = function(name)
            return sim.data[name]
        end,
        write_data = function(name, text)
            sim.data[name] = text
            return true
        end,
        input_events = function()
            local text = table.concat(sim.events, "\n")
            sim.events = {}
            return text
        end,
        set_swallowed = function(spec)
            sim.swallowed = spec
        end,
    }
    local chunk = assert(load(assert(read_file("lua/host/host.lua")), "@lua/host/host.lua", "t", G))
    chunk()
    sim.G = G
    sim.host = G.Hades2AccessHost
    return sim
end

local function logged(sim, fragment)
    for _, line in ipairs(sim.logged) do
        if line:find(fragment, 1, true) then
            return true
        end
    end
    return false
end

test("the first tick loads the module", function()
    local sim = game()
    sim.host.tick(0, 0)
    ok(sim.host.module, "module loaded")
    ok(logged(sim, "info: module loaded"), table.concat(sim.logged, "\n"))
    eq(sim.swallowed, "k15:3")
end)

test("a bound key performs its action and is swallowed", function()
    local sim = game()
    sim.host.tick(0, 0)
    sim.events = { "key 15 down 3 0" }
    sim.host.tick(0.016, 0)
    eq(sim.spoken, { "! Nothing to repeat" })
    sim.events = { "key 15 down 3 1" }
    sim.host.tick(0.016, 0)
    eq(#sim.spoken, 1, "a held key does not repeat this action")
end)

test("the dev server can perform an action", function()
    local sim = game()
    sim.host.tick(0, 0)
    eq(sim.host.dev("action", "speech.repeat"), "performed speech.repeat")
    ok(sim.host.dev("action", "nope"):find("unknown action nope", 1, true))
end)

test("reload refuses unchanged files and reloads changed ones", function()
    local sim = game()
    sim.host.tick(0, 0)
    eq(sim.host.reload(false), "lua module: unchanged")
    sim.version = 2
    eq(sim.host.reload(false), "lua module: loaded (load 2)")
    eq(sim.host.reload(true), "lua module: loaded (load 3)")
end)

test("rebinding is saved and applied", function()
    local sim = game()
    sim.host.tick(0, 0)
    -- Rebind through the settings file, as a later load would see it.
    sim.data["settings.json"] = '{ "keys.speech.repeat": ["F5"] }'
    sim.host.reload(true)
    sim.host.tick(0, 0)
    eq(sim.swallowed, "k96:0")
end)

test("wraps forward to the current handlers and survive script re-runs", function()
    local sim = game()
    local G, host = sim.G, sim.host
    -- Loading the module first: a module load drops all handlers.
    host.tick(0, 0)
    local calls = {}
    G.GameFunction = function(x)
        calls[#calls + 1] = "original " .. x
        return x * 2
    end
    host.wrap("GameFunction", {
        before = function(x)
            calls[#calls + 1] = "before " .. x
        end,
        after = function(results, x)
            calls[#calls + 1] = "after " .. results[1] .. " " .. x
        end,
    })
    eq(G.GameFunction(3), 6)
    eq(calls, { "before 3", "original 3", "after 6 3" })
    -- The game re-runs its scripts: a fresh function replaces the forwarder.
    G.GameFunction = function(x)
        return x + 100
    end
    host.tick(0, 1)
    calls = {}
    eq(G.GameFunction(1), 101)
    eq(calls, { "before 1", "after 101 1" })
    -- A handler error is logged and the game's function still runs.
    host.wrap("GameFunction", { before = function() error("boom") end })
    eq(G.GameFunction(1), 101)
    ok(logged(sim, "boom"))
end)

test("a module tick error is logged once", function()
    local sim = game()
    sim.host.tick(0, 0)
    sim.host.module.tick = function()
        error("tick broke")
    end
    sim.host.tick(0, 0)
    sim.host.tick(0, 0)
    local count = 0
    for _, line in ipairs(sim.logged) do
        if line:find("tick broke", 1, true) then
            count = count + 1
        end
    end
    eq(count, 1)
    ok(sim.host.describe():find("errors since load: 2", 1, true), sim.host.describe())
end)

test("module files leave no globals behind", function()
    local sim = game()
    local before = {}
    for name in pairs(sim.G) do
        before[name] = true
    end
    sim.host.tick(0, 0)
    for name in pairs(sim.G) do
        ok(before[name], "new global " .. name)
    end
end)
