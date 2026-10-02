-- A simulated game for tests that run the Lua host and the module together:
-- a global table standing in for the game's, a fake native layer reading
-- the repository's files, and the few game functions the module calls.
-- Load with dofile("tests/sim.lua"); it returns the function making one.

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
    -- A save is loaded (at the main menu, GameState is nil).
    G.GameState = {}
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
            return sim.time or 1.5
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
        menu_events = function()
            return ""
        end,
        controls = function()
            return sim.controls or ""
        end,
        menu_texts = function()
            return sim.menu_texts
        end,
        menu_refocus = function()
            return false
        end,
        save_slot = function() end,
        gamepad_glyphs = function()
            return sim.gamepad == true
        end,
        gamepad_type = function()
            return sim.gamepad_type
        end,
        game_text = function()
            return nil
        end,
        game_text_status = function()
            return "en: simulated"
        end,
    }
    local chunk = assert(load(assert(read_file("lua/host/host.lua")), "@lua/host/host.lua", "t", G))
    chunk()
    sim.G = G
    sim.host = G.Hades2AccessHost
    return sim
end

return game
