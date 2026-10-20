-- Acting on the game's Lua screens the game's own way.
--
-- Screens are looked up by name each time (ActiveScreens), never kept:
-- the game rebuilds its tables on a save load and a closed screen's table
-- lingers. Pressing a button repeats what the game's HandleScreenInput does
-- (UILogic.lua), guards, sound and all, with the handler run in a game
-- thread because handlers wait.

local message = require("core.message")
local textboxes = require("mod.textboxes")

local game = {}

local function global(name)
    return rawget(_G, name)
end

-- The open screen with this name, or nil (also nil while it closes).
function game.screen(name)
    local active = global("ActiveScreens")
    local screen = active and active[name]
    if type(screen) ~= "table" or screen.Closing then
        return nil
    end
    return screen
end

-- The names of open screens, topmost first.
function game.screen_order()
    local order = global("ActiveScreenOrder") or {}
    local names = {}
    for i = #order, 1, -1 do
        names[#names + 1] = order[i]
    end
    return names
end

-- Whether the game has a pause menu (a C++ menu) over its screens.
function game.paused()
    local state = global("SessionMapState")
    return type(state) == "table" and state.IsPaused == true
end

-- Whether the game shows a screen of its own (AreScreensActive: one open,
-- opening or closing). The HUD is not one.
function game.screens_active()
    local active = global("AreScreensActive")
    return active ~= nil and active() == true
end

-- One of the game's settings (GetConfigOptionValue), or nil.
function game.option(name)
    local get = global("GetConfigOptionValue")
    if not get then
        return nil
    end
    local ok, value = pcall(get, { Name = name })
    if ok then
        return value
    end
    return nil
end

-- A string naming one opening of a screen: stable while it stays open.
function game.instance_key(name, screen)
    return name .. "@" .. tostring(screen):gsub("^table: ", "")
end

function game.useable(id)
    local useable = global("IsUseable")
    return id ~= nil and useable ~= nil and useable({ Id = id }) == true
end

-- Whether a component is shown: not faded out (its last SetAlpha, else the
-- alpha it was made fading to, else its starting Alpha).
function game.visible(component)
    local alpha = textboxes.alpha(component.Id)
    if alpha == nil then
        alpha = component.AlphaTarget
    end
    if type(alpha) ~= "number" then
        alpha = type(component.Alpha) == "number" and component.Alpha or 1
    end
    return alpha > 0
end

-- A button the player can press now: it has a handler, is usable, and is
-- shown.
function game.pressable(component)
    return component.OnPressedFunctionName ~= nil and game.useable(component.Id) and game.visible(component)
end

-- The component the mod last hovered, and on which screen. The one game
-- table the mod keeps between frames: the engine keeps the same, so the
-- next hover can tell it the cursor left.
local hovered = { screen = nil, component = nil }

-- Moves the game's cursor onto a component and runs its hover handlers as
-- the engine would: the mouse-off handler of the component hovered before
-- (on the same screen), then this one's mouse-over handler. Moving the
-- cursor alone does not run them in every input mode (with the mouse in
-- use it did not), and screens fill their info panels and choose what
-- their side buttons act on there. Handlers run in a game thread, which
-- runs at once up to its first wait.
function game.hover(screen_name, component)
    if type(component) ~= "table" or not component.Id then
        return
    end
    local teleport = global("TeleportCursor")
    if teleport then
        teleport({ DestinationId = component.Id, ForceUseCheck = true })
    end
    local previous = hovered.screen == screen_name and hovered.component or nil
    hovered.screen, hovered.component = screen_name, component
    if previous == component then
        return
    end
    local thread, call = global("thread"), global("CallFunctionName")
    if previous and previous.OnMouseOffFunctionName then
        thread(call, previous.OnMouseOffFunctionName, previous)
    end
    if component.OnMouseOverFunctionName then
        thread(call, component.OnMouseOverFunctionName, component)
    end
end

-- Records that the game itself has hovered a component (its handlers have
-- run), so the next hover tells it the cursor left without running this
-- one's handlers again.
function game.hovered(screen_name, component)
    hovered.screen, hovered.component = screen_name, component
end

-- Presses a screen's button as HandleScreenInput would. Returns true if the
-- press went through.
function game.press(screen, button)
    if type(button) ~= "table" or not button.OnPressedFunctionName then
        return false
    end
    for _, other in pairs(global("ActiveScreens") or {}) do
        if other ~= screen and type(other) == "table" and other.IgnoreOtherScreenInput then
            return false
        end
    end
    local allowed = global("IsInputAllowed")
    if allowed and not allowed({}) then
        return false
    end
    if not game.useable(button.Id) then
        return false
    end
    if button.Sound then
        global("PlaySound")({ Name = button.Sound })
    end
    global("thread")(global("CallFunctionName"), button.OnPressedFunctionName, screen, button)
    return true
end

-- A component of an open screen, found afresh: `find` is its key in the
-- screen's Components, or a function(screen) returning it (which may turn
-- a paged screen to it). Returns the component and its screen, or nil.
function game.component(name, find)
    local screen = game.screen(name)
    if not screen then
        return nil
    end
    local component
    if type(find) == "function" then
        component = find(screen)
    else
        component = (screen.Components or {})[find]
    end
    if type(component) ~= "table" then
        return nil
    end
    return component, screen
end

-- Control fields that tie a control to a screen component, found afresh
-- each time (game.component): landing on the control hovers the component
-- and activating presses it, the game's way. fields: further control
-- fields (ref, land_group, ...), plus hover = false to leave the game's
-- cursor where it is on landing (a button acting on the item the cursor is
-- on) and press = false for a component that is not pressed. With `find`
-- a key, ref defaults to the component's id.
function game.bind(name, find, fields)
    local control = {}
    for field, value in pairs(fields or {}) do
        control[field] = value
    end
    local hover, press = control.hover ~= false, control.press ~= false
    control.hover, control.press = nil, nil
    if control.ref == nil and type(find) ~= "function" then
        local component = game.component(name, find)
        control.ref = component and component.Id
    end
    if hover then
        control.land = function()
            game.hover(name, (game.component(name, find)))
        end
    end
    if press then
        control.activate = function()
            local component, screen = game.component(name, find)
            if component then
                game.press(screen, component)
            end
        end
    end
    return control
end

-- Turns a paged screen to `page`: current() gives the page shown, turn(1)
-- and turn(-1) call the screen's own next and previous functions (which
-- must not wait). Stops if a turn does not change the page.
function game.turn_to(page, current, turn)
    for _ = 1, 100 do
        local now = current()
        if now == page then
            return true
        end
        turn(page > now and 1 or -1)
        if current() == now then
            return false
        end
    end
    return false
end

-- A component's position on screen, for reading order: its X and Y, else
-- the engine's location, else nil.
function game.position(component)
    if type(component.X) == "number" and type(component.Y) == "number" then
        return component.X, component.Y
    end
    local locate = global("GetLocation")
    if locate and component.Id then
        local ok, location = pcall(locate, { Id = component.Id })
        if ok and type(location) == "table" and location.X then
            return location.X, location.Y
        end
    end
    return nil
end

-- The components of a screen in reading order: top to bottom, then left
-- to right, rows within `tolerance` units counting as one. Components
-- with no position keep their declaration order at the end. Each entry is
-- { key, component }.
function game.reading_order(screen, filter, tolerance)
    tolerance = tolerance or 20
    local placed, unplaced = {}, {}
    for key, component in pairs(screen.Components or {}) do
        if type(component) == "table" and component.Id and (not filter or filter(key, component)) then
            local x, y = game.position(component)
            local entry = { key = key, component = component, x = x, y = y }
            if x then
                placed[#placed + 1] = entry
            else
                unplaced[#unplaced + 1] = entry
            end
        end
    end
    table.sort(placed, function(a, b)
        if math.abs(a.y - b.y) > tolerance then
            return a.y < b.y
        end
        if a.x ~= b.x then
            return a.x < b.x
        end
        return tostring(a.key) < tostring(b.key)
    end)
    table.sort(unplaced, function(a, b)
        return tostring(a.key) < tostring(b.key)
    end)
    for _, entry in ipairs(unplaced) do
        placed[#placed + 1] = entry
    end
    return placed
end

-- A component's label: its visible text, else the name of the game thing it
-- stands for, else nil.
function game.label(component)
    local text = textboxes.text(component.Id)
    if text:resolve() ~= "" then
        return text
    end
    local data = component.TraitData or component.ResourceData or (type(component.Data) == "table" and component.Data)
    local name = type(data) == "table" and data.Name
    if type(name) == "string" then
        local named = message.game(name)
        if named:resolve() ~= "" then
            return named
        end
    end
    if type(component.Text) == "string" then
        local text_label = message.game(component.Text, { literal = true })
        if text_label:resolve() ~= "" then
            return text_label
        end
    end
    return nil
end

return game
