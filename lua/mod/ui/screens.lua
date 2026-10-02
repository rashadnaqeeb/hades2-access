-- The screen manager: which screen has the player's cursor.
--
-- Each frame it walks the game's open Lua screens from the top and takes
-- the first one it can read: one with an adapter (mod/ui/screens/*.lua),
-- else any screen with buttons, read by the fallback adapter. While the
-- pause menu (a C++ menu, read by mod.ui.menus) is up, no Lua screen has
-- the cursor.
--
-- An adapter that fails while building is reported once and the screen is
-- read by the fallback until it closes, so one broken adapter costs only
-- its own screen's detail.
--
-- A screen is read once the game has finished building it (an adapter's
-- ready, by default its input loop having started). Until then it holds
-- the cursor back from the screens beneath it. A screen that never starts
-- the loop (Dialog has none) would stay silent, so one still not ready
-- after NOT_READY_WARNING seconds is logged once by name: it needs an
-- adapter with its own ready, as Dialog's has.
--
-- Some screens speak as they change rather than as the cursor moves (a
-- conversation's lines): their adapter's watch runs every frame while they
-- are open, before the cursor is placed, so what the screen says comes
-- before where the cursor landed.
--
-- The cursor itself is core.graph.navigator, one per mod load, which keeps
-- each open screen's place. A screen's title is spoken when it first gets
-- the cursor; the navigator then announces where focus landed.
--
-- An adapter is a table:
--   name     the game screen's name (its key in ActiveScreens)
--   ready    function(screen): whether the game has finished building it
--            (optional; default: its input loop has started, which
--            HandleScreenInput marks with KeepOpen)
--   owns     function(screen): whether to read it now (optional)
--   covers   true when the screens beneath get no cursor while it is open,
--            even when it has nothing to read itself (optional)
--   watch    function(screen, name), every frame while it is open, for
--            speech that follows the screen rather than the cursor
--            (optional)
--   load     function(host), when the module loads: wraps of the game
--            functions it follows (optional)
--   title    function(screen) -> Message, spoken when it opens (optional)
--   build    function(screen, builder, name) declaring its controls
-- `screen` is the game's live screen table, looked up afresh each time.

local fallback = require("mod.ui.screens.fallback")
local game = require("mod.ui.game")
local log = require("core.log")
local menus = require("mod.ui.menus")
local native = require("mod.native")
local navigator = require("core.graph.navigator")
local presentation = require("mod.ui.presentation")
local speech = require("mod.speech")

-- The adapters, by file in mod/ui/screens.
local ADAPTERS = { "upgrade_choice", "boon_info", "dialog" }

local NOT_READY_WARNING = 3

local screens = {}

local adapters = {}
local nav = nil
local frame = 0
local focused_key = nil
local open = {} -- instance key -> true for game screens seen open
local introduced = {} -- instance key -> true once its title was spoken
local broken = {} -- instance key -> true once its adapter failed
local waiting = {} -- instance key -> when it was first seen not ready

function screens.register(adapter)
    adapters[adapter.name] = adapter
end

local function adapter_for(name, screen)
    local adapter = adapters[name]
    if adapter and not broken[game.instance_key(name, screen)] then
        return (adapter.owns == nil or adapter.owns(screen)) and adapter or nil
    end
    return fallback.owns(screen) and fallback or nil
end

-- A navigator screen for an open game screen. It keeps the screen's name
-- and instance key, never the screen table: build and title look it up.
local function game_screen(name, screen, adapter)
    local key = game.instance_key(name, screen)
    local function live()
        local current = game.screen(name)
        if current and game.instance_key(name, current) == key then
            return current
        end
        return nil
    end
    return {
        key = key,
        title = function()
            local current = live()
            return current and adapter.title and adapter.title(current) or nil
        end,
        build = function(_, b)
            local current = live()
            if not current then
                return
            end
            local ok, err = xpcall(adapter.build, debug.traceback, current, b, name)
            if not ok then
                broken[key] = true
                log.report("screen " .. name .. " (" .. (adapter.name or "fallback") .. ")", err)
            end
        end,
    }
end

local function ready(name, screen)
    local adapter = adapters[name]
    local is_ready
    if adapter and adapter.ready then
        is_ready = adapter.ready(screen)
    else
        is_ready = screen.KeepOpen == true
    end
    local key = game.instance_key(name, screen)
    if is_ready then
        waiting[key] = nil
        return true
    end
    local now = native.clock()
    waiting[key] = waiting[key] or now
    if now - waiting[key] >= NOT_READY_WARNING then
        log.warn_once("screen not ready:" .. name,
            "screen %s is open but not ready after %d seconds; the screens beneath it are silent", name,
            NOT_READY_WARNING)
    end
    return false
end

local function find_top()
    if game.paused() then
        return nil
    end
    for _, name in ipairs(game.screen_order()) do
        local screen = game.screen(name)
        if screen then
            -- A screen still being built holds the cursor back: taking it
            -- early lands on whatever was made first.
            if not ready(name, screen) then
                return nil
            end
            local adapter = adapter_for(name, screen)
            if adapter then
                return game_screen(name, screen, adapter)
            end
            if screen.IgnoreOtherScreenInput or (adapters[name] and adapters[name].covers) then
                return nil
            end
        end
    end
    return nil
end

local function forget_closed()
    local alive = {}
    for _, name in ipairs(game.screen_order()) do
        local screen = game.screen(name)
        if screen then
            alive[game.instance_key(name, screen)] = true
        end
    end
    for key in pairs(open) do
        if not alive[key] then
            open[key] = nil
            introduced[key] = nil
            broken[key] = nil
            nav:closed(key)
        end
    end
    for key in pairs(waiting) do
        if not alive[key] then
            waiting[key] = nil
        end
    end
end

local function speak_title(screen)
    local ok, title = xpcall(screen.title, debug.traceback)
    if not ok then
        log.report("screen title " .. screen.key, title)
    elseif title then
        speech.say(title, { interrupt = true })
    end
end

local function watch()
    for _, name in ipairs(game.screen_order()) do
        local adapter = adapters[name]
        local screen = adapter and adapter.watch and game.screen(name)
        if screen then
            local ok, err = xpcall(adapter.watch, debug.traceback, screen, name)
            if not ok then
                log.report("screen watch " .. name, err)
            end
        end
    end
end

function screens.tick()
    frame = frame + 1
    forget_closed()
    watch()
    local focused = find_top()
    if focused then
        open[focused.key] = true
        if focused.key ~= focused_key and not introduced[focused.key] then
            introduced[focused.key] = true
            speak_title(focused)
        end
        focused_key = focused.key
        nav:attach(focused)
    elseif focused_key then
        focused_key = nil
        nav:attach(nil)
    end
    nav:tick(frame)
end

-- The input categories live now, most specific first: the Lua screen's
-- keys while one has the cursor, the C++ menus' while one of those is up,
-- and none while the key mapping screen waits for a key to bind.
function screens.categories()
    if menus.remapping() then
        return {}
    elseif focused_key then
        return { "ui", "global" }
    elseif menus.active() then
        return { "menu", "global" }
    end
    return { "global" }
end

local function action(input, id, bindings, perform, repeats)
    input.register({
        id = id,
        category = "ui",
        bindings = bindings,
        repeats = repeats,
        perform = perform,
    })
end

-- host: the Lua host, for adapters that wrap game functions.
function screens.load(input, host)
    adapters = {}
    open = {}
    introduced = {}
    broken = {}
    waiting = {}
    focused_key = nil
    nav = navigator.new(presentation.navigator_hooks())
    -- The arrows, the game's own W, A, S and D, the d-pad and the left
    -- stick; Enter, Space and the controller's bottom face button.
    local direction_keys = { up = "W", down = "S", left = "A", right = "D" }
    for _, dir in ipairs({ "up", "down", "left", "right" }) do
        local arrow = dir:sub(1, 1):upper() .. dir:sub(2)
        action(input, "ui." .. dir, { arrow, direction_keys[dir], "Pad" .. arrow, "PadLeftStick" .. arrow }, function()
            nav:arrow(dir)
        end, true)
    end
    action(input, "ui.activate", { "Return", "Space", "PadSouth" }, function()
        nav:invoke("activate")
    end)
    -- Backspace goes back, as Escape does in the game.
    action(input, "ui.back", { "Backspace" }, function()
        input.press_key("Escape")
    end)
    input.set_categories(screens.categories)
    for _, file in ipairs(ADAPTERS) do
        local adapter = require("mod.ui.screens." .. file)
        if adapter.load then
            adapter.load(host)
        end
        screens.register(adapter)
    end
end

-- The focused screen's graph as text, for the dev server.
function screens.describe()
    local lines = { "focused: " .. tostring(focused_key) .. (game.paused() and " (paused)" or "") }
    local names = {}
    for _, name in ipairs(game.screen_order()) do
        local screen = game.screen(name)
        local adapter = screen and adapter_for(name, screen)
        names[#names + 1] = name .. (adapter and (" [" .. (adapter.name or "fallback") .. "]") or "")
    end
    lines[#lines + 1] = "open: " .. (#names > 0 and table.concat(names, ", ") or "none")
    lines[#lines + 1] = nav and nav:describe() or "not loaded"
    return table.concat(lines, "\n")
end

return screens
