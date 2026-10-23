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
-- A screen with tabs (an adapter's tab) is a fresh navigator screen for
-- each tab shown: the tab is announced ("Arcana, tab, 3 of 4") and the
-- cursor starts at its top, every time it is shown. The game switches
-- tabs with its MenuLeft and MenuRight controls (the bumpers), which the
-- mod leaves to it; Tab and Shift+Tab press those controls.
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
--   tab      function(screen) -> the tab shown, { key, label (Message),
--            index, count } among the tabs shown, or nil (optional)
--   build    function(screen, builder, name) declaring its controls
--   game_controls  the game's controls whose keys and buttons the mod
--            leaves to the game while it has the cursor, where the game
--            gives one a meaning of its own (the Altar of Ashes switches
--            views with Confirm, which the mod's Enter would take)
--            (optional)
--   view     function(screen) -> whether an inner view of the adapter's own
--            is open (a past night's tabs in the Learned Sage's record);
--            while it is, Escape, Backspace and the controller's right
--            face button call back instead of reaching the game (optional)
--   back     function(screen): closes the inner view (with view)
--   switch_tab  function(screen, direction) -> true when the adapter
--            switched the tab itself (a tab of the mod's own beside the
--            game's, as the boon tray's status), else false to let the
--            game's MenuLeft or MenuRight do it; direction is 1 or -1.
--            While a screen with one has the cursor, the bumpers come to
--            the mod too, so they reach its tabs (optional)
-- `screen` is the game's live screen table, looked up afresh each time.
--
-- The mod also opens screens of its own (the teleport list), at most one
-- at a time, over the game's world: screens.open(spec) with
--   key      a name for it
--   title    function(first) -> Message, spoken when it opens (optional)
--   build    function(builder) declaring its controls
--   alive    function() -> whether it may stay open (optional), asked
--            every frame
--   closed   function(), once it has closed, however (optional)
-- It closes with Escape, Backspace or the controller's right face button,
-- with screens.close(), when alive says no, and whenever the game opens a
-- screen of its own or pauses. It starts at its top each time it opens.

local fallback = require("mod.ui.screens.fallback")
local game = require("mod.ui.game")
local game_controls = require("mod.controls")
local log = require("core.log")
local menus = require("mod.ui.menus")
local message = require("core.message")
local native = require("mod.native")
local navigator = require("core.graph.navigator")
local presentation = require("mod.ui.presentation")
local speech = require("mod.speech")

-- The adapters, by file in mod/ui/screens.
local ADAPTERS = { "upgrade_choice", "boon_info", "dialog", "trait_tray", "spell_screen", "talent_screen",
    "keepsake_rack", "meta_upgrade_cards", "meta_upgrade_upgrades",
    "weapon_shop", "weapon_upgrade", "shrine", "cosmetics_shop",
    "bounty_board", "ghost_admin", "quest_log", "codex", "inventory", "market", "music_player", "run_history", "game_stats",
    "familiar_shop", "familiar_costume", "mailbox" }

local NOT_READY_WARNING = 3

local screens = {}

local adapters = {}
local nav = nil
local frame = 0
local focused_key = nil
local focused_tabs = false -- whether the focused screen has tabs
local focused_controls = nil -- the focused screen's game_controls
local focused_back = nil -- closes the focused screen's inner view, while one is open
local focused_switch = nil -- the focused screen's own tab switching, if it has any
-- Navigator screens are game screen instances, or one tab of one.
local open = {} -- navigator key -> instance key, for screens given the cursor
local introduced = {} -- navigator key -> true once announced
local titled = {} -- instance key -> true once its title was spoken
local tab_shown = {} -- instance key -> navigator key of the tab last shown
local broken = {} -- instance key -> true once its adapter failed
local waiting = {} -- instance key -> when it was first seen not ready
local own = nil -- the mod's own screen while open (see screens.open)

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

local function tab_title(tab)
    return message.join("list", tab.label, message.t("role.tab"),
        message.t("ui.position", { index = tab.index, count = tab.count }))
end

-- A navigator screen for an open game screen, or the tab it shows. It
-- keeps the screen's name and instance key, never the screen table: build
-- and title look it up.
local function game_screen(name, screen, adapter)
    local instance = game.instance_key(name, screen)
    local tab = adapter.tab and adapter.tab(screen) or nil
    local function live()
        local current = game.screen(name)
        if current and game.instance_key(name, current) == instance then
            return current
        end
        return nil
    end
    return {
        key = tab and (instance .. "#" .. tab.key) or instance,
        instance = instance,
        tabbed = tab ~= nil,
        game_controls = adapter.game_controls,
        back = adapter.view and adapter.view(screen) and function()
            local current = live()
            if current then
                adapter.back(current)
            end
        end or nil,
        switch_tab = adapter.switch_tab and function(direction)
            local current = live()
            return current ~= nil and adapter.switch_tab(current, direction) == true
        end or nil,
        -- first: whether the screen itself is new, not only the tab.
        title = function(first)
            local current = live()
            if not current then
                return nil
            end
            local title = first and adapter.title and adapter.title(current) or nil
            return tab and message.join("list", title, tab_title(tab)) or title
        end,
        build = function(_, b)
            local current = live()
            if not current then
                return
            end
            local ok, err = xpcall(adapter.build, debug.traceback, current, b, name)
            if not ok then
                broken[instance] = true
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

local OWN_PREFIX = "own:"

local function own_screen(spec)
    local key = OWN_PREFIX .. spec.key
    return {
        key = key,
        instance = key,
        tabbed = false,
        title = function(first)
            return first and spec.title and spec.title() or nil
        end,
        build = function(_, b)
            local ok, err = xpcall(spec.build, debug.traceback, b)
            if not ok then
                log.report("screen " .. key, err)
            end
        end,
    }
end

function screens.open(spec)
    screens.close()
    own = spec
end

-- Closes the mod's own screen, if one is open.
function screens.close()
    if not own then
        return
    end
    local spec = own
    local key = OWN_PREFIX .. spec.key
    own = nil
    open[key] = nil
    introduced[key] = nil
    titled[key] = nil
    if nav then
        nav:closed(key)
    end
    if spec.closed then
        local ok, err = xpcall(spec.closed, debug.traceback)
        if not ok then
            log.report("screen closed " .. key, err)
        end
    end
end

function screens.own_open()
    return own ~= nil
end

local function own_alive()
    if game.paused() or game.screens_active() or menus.active() then
        return false
    end
    if own.alive then
        local ok, alive = xpcall(own.alive, debug.traceback)
        if not ok then
            log.report("screen alive " .. own.key, alive)
            return false
        end
        return alive
    end
    return true
end

local function find_top()
    if game.paused() then
        return nil
    end
    if own then
        return own_screen(own)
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
    if own then
        alive[OWN_PREFIX .. own.key] = true
    end
    for _, name in ipairs(game.screen_order()) do
        local screen = game.screen(name)
        if screen then
            alive[game.instance_key(name, screen)] = true
        end
    end
    for key, instance in pairs(open) do
        if not alive[instance] then
            open[key] = nil
            introduced[key] = nil
            nav:closed(key)
        end
    end
    for _, by_instance in ipairs({ titled, tab_shown, broken, waiting }) do
        for instance in pairs(by_instance) do
            if not alive[instance] then
                by_instance[instance] = nil
            end
        end
    end
end

-- Forgets the tab a screen showed before this one, so showing it again
-- starts afresh.
local function left_tab(screen)
    local previous = tab_shown[screen.instance]
    tab_shown[screen.instance] = screen.key
    if previous and previous ~= screen.key then
        open[previous] = nil
        introduced[previous] = nil
        nav:closed(previous)
    end
end

local function speak_title(screen)
    local first = not titled[screen.instance]
    titled[screen.instance] = true
    local ok, title = xpcall(screen.title, debug.traceback, first)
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
    if own and not own_alive() then
        screens.close()
    end
    forget_closed()
    watch()
    local focused = find_top()
    if focused then
        if focused.tabbed then
            left_tab(focused)
        end
        open[focused.key] = focused.instance
        focused_tabs = focused.tabbed
        focused_controls = focused.game_controls
        focused_back = focused.back
        focused_switch = focused.switch_tab
        if focused.key ~= focused_key and not introduced[focused.key] then
            introduced[focused.key] = true
            speak_title(focused)
        end
        focused_key = focused.key
        nav:attach(focused)
    elseif focused_key then
        focused_key = nil
        focused_tabs = false
        focused_controls = nil
        focused_back = nil
        focused_switch = nil
        nav:attach(nil)
    end
    nav:tick(frame)
end

-- The input categories live now, most specific first: the Lua screen's
-- keys while one has the cursor (with the tab keys when it has tabs, the
-- closing keys on the mod's own screen), the C++ menus' while one of those
-- is up, the world's keys while the game shows no screen, and none while
-- the key mapping screen waits for a key to bind. Second, the keys and
-- buttons left to the game: those of the focused screen's game_controls.
local function released()
    local names = {}
    for _, control in ipairs(focused_controls or {}) do
        for _, name in ipairs(game_controls.inputs(control)) do
            names[#names + 1] = name
        end
    end
    return names
end

function screens.categories()
    if menus.remapping() then
        return {}
    elseif focused_key then
        if own then
            return { "own", "ui", "global" }
        end
        local categories = focused_tabs and { "tabs", "ui", "global" } or { "ui", "global" }
        if focused_tabs and focused_switch then
            table.insert(categories, 1, "own_tabs")
        end
        if focused_back then
            table.insert(categories, 1, "view")
        end
        return categories, released()
    elseif menus.active() then
        return { "menu", "global" }
    elseif not game.paused() and not game.screens_active() then
        return { "world", "global" }
    end
    return { "global" }
end

local function action(input, id, bindings, perform, repeats, category)
    input.register({
        id = id,
        category = category or "ui",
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
    titled = {}
    tab_shown = {}
    broken = {}
    waiting = {}
    own = nil
    focused_key = nil
    focused_tabs = false
    focused_controls = nil
    focused_back = nil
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
    -- Home and End: the top and bottom of the list, or of the column.
    action(input, "ui.top", { "Home" }, function()
        nav:jump("up")
    end)
    action(input, "ui.bottom", { "End" }, function()
        nav:jump("down")
    end)
    action(input, "ui.activate", { "Return", "Space", "PadSouth" }, function()
        nav:invoke("activate")
    end)
    -- Backspace goes back, as Escape does in the game.
    action(input, "ui.back", { "Backspace" }, function()
        input.press_key("Escape")
    end)
    -- Tab and Shift+Tab switch tabs as the game's bumpers do.
    local function switch(direction)
        if not (focused_switch and focused_switch(direction)) then
            game_controls.press(direction > 0 and "MenuRight" or "MenuLeft")
        end
    end
    action(input, "ui.next_tab", { "Tab" }, function()
        switch(1)
    end, false, "tabs")
    action(input, "ui.previous_tab", { "Shift+Tab" }, function()
        switch(-1)
    end, false, "tabs")
    -- The bumpers, on a screen with tabs of the mod's own; the game's
    -- tabs are still switched by pressing its controls.
    action(input, "ui.next_tab_pad", { "PadRightShoulder" }, function()
        switch(1)
    end, false, "own_tabs")
    action(input, "ui.previous_tab_pad", { "PadLeftShoulder" }, function()
        switch(-1)
    end, false, "own_tabs")
    -- The mod's own screen closes as the game's screens go back.
    action(input, "own.close", { "Escape", "Backspace", "PadEast" }, screens.close, false, "own")
    -- An adapter's inner view closes with the same keys.
    action(input, "ui.view_back", { "Escape", "Backspace", "PadEast" }, function()
        if focused_back then
            focused_back()
        end
    end, false, "view")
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
    if own then
        names[#names + 1] = OWN_PREFIX .. own.key
    end
    lines[#lines + 1] = "open: " .. (#names > 0 and table.concat(names, ", ") or "none")
    lines[#lines + 1] = nav and nav:describe() or "not loaded"
    return table.concat(lines, "\n")
end

return screens
