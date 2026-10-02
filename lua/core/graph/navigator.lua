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
-- The navigator speaks through say(msg, { interrupt = bool }); edge() is
-- called when a move goes nowhere.
--
-- A control's tooltips (announcer.deferred) are spoken a moment after its
-- readout, so they are heard apart from it; moving on before then cancels
-- them.

local announcer = require("core.graph.announcer")
local builder = require("core.graph.builder")
local keygraph = require("core.graph.keygraph")
local message = require("core.message")

local navigator = {}

local IDLE_RENDER_FRAMES = 6
-- Seconds between a readout and its tooltips. To become a setting.
local TOOLTIP_DELAY = 3

local Nav = {}
Nav.__index = Nav

-- hooks: say(msg, options), clock() (seconds, for tooltips), edge()
-- (optional), report(context, err) (optional, for errors inside control
-- callbacks).
function navigator.new(hooks)
    return setmetatable({
        hooks = hooks,
        states = {}, -- screen key -> cursor state
        screen = nil,
        graph = nil,
        frame = 0,
        last_render = nil,
        spoken = nil, -- key of the control last announced
        spoken_node = nil,
        live_key = nil,
        live_values = {},
        pending_focus = nil,
        pending_announce = true,
    }, Nav)
end

local function say(self, msg, interrupt)
    if msg then
        self.hooks.say(msg, { interrupt = interrupt })
    end
end

local function call(self, context, fn, ...)
    local ok, err = xpcall(fn, debug.traceback, ...)
    if not ok and self.hooks.report then
        self.hooks.report(context, err)
    end
    return ok
end

local function forget_spoken(self)
    self.tooltip = nil
    self.spoken = nil
    self.spoken_node = nil
    self.live_key = nil
    self.pending_focus = nil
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

-- Focuses a control by key at the next tick; announce = false lands
-- silently.
function Nav:focus(key, announce)
    self.pending_focus = key and tostring(key)
    self.pending_announce = announce ~= false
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
    for i, part in ipairs(parts) do
        local value = false
        if part.live then
            local ok, text = pcall(announcer.part_text, part)
            value = ok and text and text:resolve() or ""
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

-- Focus landed on `node`, coming from `from` across an edge labelled
-- `label`: move the game's cursor, then speak. Landing comes first because
-- it can change what the control says (a hover fills an info panel).
local function landed(self, node, from, label, interrupt)
    self.tooltip = nil
    if node.control.land then
        call(self, "land " .. node.key, node.control.land)
    end
    say(self, announcer.compose(from, node, label), interrupt)
    self.spoken = node.key
    self.spoken_node = node
    baseline_live(self)
    if self.hooks.clock then
        self.tooltip = { key = node.key, at = self.hooks.clock() + TOOLTIP_DELAY }
    end
end

-- The per-frame pull. frame: a frame counter.
local function speak_tooltip(self)
    local pending = self.tooltip
    if not pending or self.hooks.clock() < pending.at then
        return
    end
    self.tooltip = nil
    local node = self.graph and self.graph:node()
    if node and node.key == pending.key then
        local ok, msg = pcall(announcer.deferred, node)
        if ok and msg then
            say(self, msg, false)
        end
    end
end

function Nav:tick(frame)
    self.frame = frame
    local graph = self.graph
    if not graph then
        return
    end
    speak_tooltip(self)
    local state = graph.state
    local must = state.cur == nil or self.pending_focus ~= nil
    if not must and self.last_render and frame - self.last_render < IDLE_RENDER_FRAMES then
        local cached = graph:node()
        if cached then
            watch_live(self, cached)
        end
        return
    end
    self.last_render = frame
    if not graph:rerender() then
        return
    end
    if self.pending_focus then
        local node = graph.current.nodes[self.pending_focus]
        if node then
            graph:set(node)
            if not self.pending_announce then
                self.spoken, self.spoken_node = node.key, node
                if node.control.land then
                    call(self, "land " .. node.key, node.control.land)
                end
            end
        end
        self.pending_focus = nil
    end
    local node = graph:node()
    if not node then
        return
    end
    if self.spoken ~= node.key then
        landed(self, node, self.spoken_node, nil, false)
    end
    watch_live(self, node)
end

local function after_move(self, res)
    if res.moved then
        landed(self, res.to, res.from, res.label, true)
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
        local ok, text = pcall(fn)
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
