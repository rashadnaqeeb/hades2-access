-- The navigator: the player's cursor on the focused screen.
--
-- It owns one key graph per screen, so a covered screen keeps its place and
-- a closed one is forgotten. Announcements are pulled, not pushed: every
-- frame (tick) it checks which control is focused, and if that changed for
-- any reason (a move, a rebuilt screen, a vanished row, a fresh screen) it
-- speaks the landing once. A move the player makes speaks at once,
-- interrupting; other landings queue behind what is being said.
--
-- Rebuilding a screen every frame is wasted work, so idle frames rebuild
-- only every few frames; in between, the focused control's live parts
-- (functions reading game state) are still checked every frame and a
-- changed one is spoken alone.
--
-- A screen given to attach() is a table with:
--   key      a string naming this screen instance, stable while it is open
--   build    function(screen, builder) declaring the controls
--
-- A control's tooltips (announcer.deferred) are spoken a moment after its
-- readout, so they are heard apart from it; moving on before then cancels
-- them.
--
-- A control that vanishes as it is pressed (a ware bought) was most often
-- pressed to close its screen, which goes a frame or two later. So the
-- landing that follows waits that long, and is never spoken if the screen
-- goes first; one that stays open says where focus went.
--
-- Between frames it keeps only keys (the focused control's and the path of
-- levels it was announced under), never a node: nodes belong to one render.

local announcer = require("core.graph.announcer")
local builder = require("core.graph.builder")
local keygraph = require("core.graph.keygraph")
local message = require("core.message")

local navigator = {}

local IDLE_RENDER_FRAMES = 6

-- Frames after a press in which its control vanishing holds the landing
-- that follows, and how many frames that landing waits.
local PRESS_VANISH = 2
local VANISH_WAIT = 2

local Nav = {}
Nav.__index = Nav

-- hooks:
--   say(msg, { interrupt = bool })
--   clock() -> seconds, for tooltips
--   tooltip_delay() -> seconds between a readout and its tooltips, or nil
--     to leave tooltips unspoken (optional: none without it)
--   edge() when a move goes nowhere (optional)
--   report(context, err) for errors inside control callbacks (optional)
function navigator.new(hooks)
    return setmetatable({
        hooks = hooks,
        states = {}, -- screen key -> cursor state
        screen = nil,
        graph = nil,
        frame = 0,
        last_render = nil,
        spoken = nil, -- key of the control last announced
        spoken_path = nil, -- announcer.path of it
        live_key = nil,
        live_values = {},
        tooltip = nil, -- { key, at } of tooltips waiting to be spoken
        pressed = nil, -- { key, at, wait } of the control pressed last (frames)
    }, Nav)
end

local function say(self, msg, interrupt)
    if msg then
        self.hooks.say(msg, { interrupt = interrupt })
    end
end

local function call(self, context, fn, ...)
    local results = table.pack(xpcall(fn, debug.traceback, ...))
    if not results[1] and self.hooks.report then
        self.hooks.report(context, results[2])
    end
    return table.unpack(results, 1, results.n)
end

local function forget_spoken(self)
    self.tooltip = nil
    self.pressed = nil
    self.spoken = nil
    self.spoken_path = nil
    self.live_key = nil
end

-- Makes `screen` the focused screen. Attaching the same key again only
-- refreshes the table (screens may be rebuilt every frame).
function Nav:attach(screen)
    if screen == nil then
        self.screen, self.graph = nil, nil
        forget_spoken(self)
        return
    end
    local same = self.screen ~= nil and self.screen.key == screen.key
    self.screen = screen
    if same then
        return
    end
    local state = self.states[screen.key]
    if not state then
        state = keygraph.state()
        self.states[screen.key] = state
    end
    self.graph = keygraph.new(function()
        local b = builder.new(state.expanded)
        self.screen:build(b)
        return b:build()
    end, state)
    self.last_render = nil
    forget_spoken(self)
end

-- Forgets a closed screen's cursor.
function Nav:closed(key)
    self.states[key] = nil
    if self.screen and self.screen.key == key then
        self:attach(nil)
    end
end

-- The focused control's node, from the last render.
function Nav:node()
    return self.graph and self.graph:node()
end

local function baseline_live(self)
    self.live_key = nil
end

local function watch_live(self, node)
    local parts = announcer.effective_parts(node)
    local fresh = self.live_key ~= node.key or #self.live_values ~= #parts
    if fresh then
        self.live_key = node.key
        self.live_values = {}
    end
    local snapshot = announcer.snapshot(node)
    for i, part in ipairs(parts) do
        local value = false
        if part.live then
            local text = announcer.part_text(part, snapshot)
            value = text and text:resolve() or ""
        end
        if fresh then
            self.live_values[i] = value
        elseif value ~= self.live_values[i] then
            self.live_values[i] = value
            if value ~= "" then
                say(self, message.raw(value), false)
            end
        end
    end
end

-- Focus landed on `node`, coming from the levels in `from_path` across an
-- edge labelled `label`: move the game's cursor, then speak. Landing comes
-- first because it can change what the control says (a hover fills an
-- info panel).
local function landed(self, node, from_path, label, interrupt)
    self.tooltip = nil
    if node.control.land then
        call(self, "land " .. node.key, node.control.land)
    end
    local ok, readout = call(self, "readout " .. node.key, announcer.compose, from_path, node, label)
    if ok then
        say(self, readout, interrupt)
    end
    self.spoken = node.key
    self.spoken_path = announcer.path(node)
    baseline_live(self)
    local delay = self.hooks.tooltip_delay and self.hooks.tooltip_delay()
    if delay and self.hooks.clock then
        self.tooltip = { key = node.key, at = self.hooks.clock() + delay }
    end
end

local function speak_tooltip(self)
    local pending = self.tooltip
    if not pending or self.hooks.clock() < pending.at then
        return
    end
    self.tooltip = nil
    local node = self.graph and self.graph:node()
    if node and node.key == pending.key then
        local ok, msg = call(self, "tooltips " .. node.key, announcer.deferred, node)
        if ok then
            say(self, msg, false)
        end
    end
end

-- Whether to hold back a landing because the control pressed just before
-- vanished (called when focus is about to move off it).
local function holding_after_press(self)
    local pressed = self.pressed
    if not pressed or pressed.key ~= self.spoken or self.graph.current.nodes[pressed.key] then
        return false
    end
    pressed.wait = pressed.wait or self.frame + VANISH_WAIT
    if self.frame < pressed.wait then
        return true
    end
    self.pressed = nil
    return false
end

-- Forgets the press once its control has had its frames to vanish.
local function expire_press(self)
    local pressed = self.pressed
    if pressed and not pressed.wait and self.frame - pressed.at > PRESS_VANISH then
        self.pressed = nil
    end
end

-- The per-frame pull. frame: a frame counter.
function Nav:tick(frame)
    self.frame = frame
    local graph = self.graph
    if not graph then
        return
    end
    speak_tooltip(self)
    -- Just after a press, every frame is rebuilt, to see its control vanish.
    if graph.state.cur ~= nil and self.last_render and frame - self.last_render < IDLE_RENDER_FRAMES
        and not self.pressed then
        local cached = graph:node()
        if cached then
            watch_live(self, cached)
        end
        return
    end
    self.last_render = frame
    if not graph:rerender() then
        self.pressed = nil
        return
    end
    local node = graph:node()
    if not node then
        self.pressed = nil
        return
    end
    if self.spoken ~= node.key then
        if holding_after_press(self) then
            return
        end
        landed(self, node, self.spoken_path, nil, false)
    end
    expire_press(self)
    watch_live(self, node)
end

local function after_move(self, res)
    if res.moved then
        landed(self, res.to, announcer.path(res.from), res.label, true)
        return true
    end
    if res.from and self.hooks.edge then
        self.hooks.edge()
    end
    return false
end

-- Speaks the control's feedback after it acted, interrupting.
local function speak_state(self, node)
    local fn = node.control.feedback
    if type(fn) == "function" then
        local ok, text = call(self, "feedback " .. node.key, fn, announcer.snapshot(node))
        if ok and text then
            say(self, message.is(text) and text or message.raw(text), true)
        end
    end
    baseline_live(self)
end

-- The four directions. Left and right adjust a slider, else move, else
-- open, close or step through a tree.
function Nav:arrow(dir)
    if not self.graph then
        return
    end
    if dir == "left" or dir == "right" then
        if self.graph:rerender() then
            local node = self.graph:node()
            if node and node.control.adjust then
                if call(self, "adjust " .. node.key, node.control.adjust, dir == "left" and -1 or 1) then
                    speak_state(self, node)
                end
                return
            end
        end
        local res = self.graph:move(dir)
        if res.moved then
            after_move(self, res)
            return
        end
        local kind, step
        if dir == "right" then
            kind, step = self.graph:tree_right()
        else
            kind, step = self.graph:tree_left()
        end
        if kind == "descended" or kind == "ascended" then
            after_move(self, step)
        elseif kind == "expanded" or kind == "collapsed" then
            local node = self.graph:node()
            say(self, node and announcer.leaf(node), true)
        elseif kind == "empty" then
            say(self, message.t("ui.empty_group"), true)
        else
            after_move(self, res)
        end
        return
    end
    after_move(self, self.graph:move(dir))
end

-- Home and End: as far up or down as the screen goes ("up", "down").
function Nav:jump(dir)
    if not self.graph then
        return
    end
    after_move(self, self.graph:jump(dir))
end

-- Runs a behavior of the focused control, such as "activate". Says so
-- when the control has none.
function Nav:invoke(name)
    if not self.graph then
        return
    end
    local node = nil
    local ok = call(self, name, function()
        node = self.graph:invoke(name)
    end)
    if not ok then
        return
    end
    self.tooltip = nil
    if not node then
        say(self, message.t("ui.no_" .. name), true)
        return
    end
    if name == "activate" then
        self.pressed = { key = node.key, at = self.frame }
        speak_state(self, node)
    end
end

-- The current render as text, for the dev server's /gui.
function Nav:describe()
    if not self.graph then
        return "no screen attached"
    end
    if not self.graph:rerender() then
        return "screen " .. self.screen.key .. ": empty"
    end
    local focused = self.graph:node()
    local lines = { "screen " .. self.screen.key }
    for _, node in ipairs(self.graph.current.order) do
        local depth, parent = 0, node.parent
        while parent do
            depth = depth + 1
            parent = parent.parent
        end
        local leaf = announcer.leaf(node)
        local edges = {}
        for _, dir in ipairs({ "up", "down", "left", "right" }) do
            if node.edges[dir] then
                edges[#edges + 1] = dir:sub(1, 1) .. "=" .. node.edges[dir].to
            end
        end
        lines[#lines + 1] = string.format("%s%s%s: %s {%s}",
            node == focused and "> " or "  ", string.rep("  ", depth), node.key,
            leaf and leaf:resolve() or "", table.concat(edges, " "))
    end
    return table.concat(lines, "\n")
end

return navigator
