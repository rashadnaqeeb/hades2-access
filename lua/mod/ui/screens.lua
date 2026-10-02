-- The screen manager: which screen has the player's cursor.
--
-- Each frame it walks the game's open Lua screens from the top and takes
-- the first one it can read: one with an adapter (mod/ui/screens/*.lua),
-- else any screen with buttons, read by the fallback adapter. While the
-- pause menu (a C++ menu, read by mod.ui.menus) is up, no Lua screen has
-- the cursor.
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
--   title    function(screen) -> Message, spoken when it opens (optional)
--   build    function(screen, builder, name) declaring its controls
-- `screen` is the game's live screen table, looked up afresh each time.

local announcer = require("core.graph.announcer")
local fallback = require("mod.ui.screens.fallback")
local game = require("mod.ui.game")
local log = require("core.log")
local message = require("core.message")
local menus = require("mod.ui.menus")
local native = require("mod.native")
local navigator = require("core.graph.navigator")
local speech = require("mod.speech")

local screens = {}

local adapters = {}
local nav = nil
local frame = 0
local focused_key = nil
local open = {} -- instance key -> true for game screens seen open
local introduced = {} -- instance key -> true once its title was spoken

function screens.register(adapter)
    adapters[adapter.name] = adapter
end

local function adapter_for(name, screen)
    local adapter = adapters[name]
    if adapter then
        if adapter.owns == nil or adapter.owns(screen) then
            return adapter
        end
        return nil
    end
    if fallback.owns(screen) then
        return fallback
    end
    return nil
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
            if current then
                adapter.build(current, b, name)
            end
        end,
    }
end

local function ready(name, screen)
    local adapter = adapters[name]
    if adapter and adapter.ready then
        return adapter.ready(screen)
    end
    return screen.KeepOpen == true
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
            if screen.IgnoreOtherScreenInput then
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
            nav:closed(key)
        end
    end
end

local function speak_title(screen)
    local ok, title = pcall(screen.title)
    if not ok then
        log.warn("screen title failed: %s", tostring(title))
    elseif title then
        speech.say(title, { interrupt = true })
    end
end

function screens.tick()
    frame = frame + 1
    menus.tick(frame)
    forget_closed()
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

-- The input categories live now, most specific first.
function screens.categories()
    if focused_key then
        return { "ui", "global" }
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

function screens.load(input)
    adapters = {}
    open = {}
    introduced = {}
    focused_key = nil
    nav = navigator.new({
        say = function(msg, options)
            speech.say(msg, options)
        end,
        clock = function()
            return native.clock()
        end,
        report = function(context, err)
            log.error("ui %s: %s", context, tostring(err))
        end,
    })
    announcer.configure({
        position = function(index, count)
            return message.t("ui.position", { index = index, count = count })
        end,
        expansion = function(expanded)
            return message.t(expanded and "ui.expanded" or "ui.collapsed")
        end,
    })
    menus.load()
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
    input.set_categories(screens.categories)
    for _, name in ipairs({ "upgrade_choice", "boon_info" }) do
        screens.register(require("mod.ui.screens." .. name))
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
