-- The teleport list: what is in the room (mod.world.things), as columns
-- left to right, opened with d-pad down or M while the game shows no
-- screen. Moving into a column speaks its heading, then the thing; empty
-- columns are skipped. Choosing a thing closes the list and teleports the
-- player beside it (mod.world.teleport), then names it. The list is a
-- screen of the mod's own (mod.ui.screens), built afresh from the room
-- each time, and closes when the room is left or the game takes input
-- away. It sounds as the game's Boon Info does: a whoosh opening and
-- closing, and the Codex's tick on each move.

local controls = require("core.graph.controls")
local log = require("core.log")
local message = require("core.message")
local prompts = require("mod.world.prompts")
local screens = require("mod.ui.screens")
local speech = require("mod.speech")
local teleport = require("mod.world.teleport")
local things = require("mod.world.things")

local list = {}

local SOUNDS = {
    open = "/SFX/Menu Sounds/GeneralWhooshMENULoud",
    close = "/SFX/Menu Sounds/GeneralWhooshMENULoudLow",
    move = "/SFX/Menu Sounds/DialoguePanelOutMenu",
}

-- Set when a thing is chosen: the list closes on the next frame, outside
-- the navigator's own call.
local chosen = false
-- Whether the cursor has landed since the list opened: the first landing
-- is the opening, which has its own sound.
local landed = false

local function global(name)
    return rawget(_G, name)
end

local function t(key, vars)
    return message.localized("world", key, vars)
end

local function play(sound)
    local play_sound = global("PlaySound")
    if play_sound then
        play_sound({ Name = SOUNDS[sound] })
    end
end

-- Whether the player is in the world and may be moved.
local function in_world()
    local run = global("CurrentRun")
    if type(run) ~= "table" or type(run.Hero) ~= "table" or run.Hero.ObjectId == nil then
        return false
    end
    if type(run.CurrentRoom) == "table" and run.CurrentRoom.Leaving then
        return false
    end
    local allowed = global("IsInputAllowed")
    return allowed == nil or allowed({}) == true
end

-- A landing where the thing did not become the use target should not
-- happen; it is logged and spoken as a landing.
-- The landing speaks the thing with what the player can do there (its use
-- prompt, kept back by mod.world.prompts while she moved).
local function arrived(thing)
    prompts.hold()
    return function(result)
        local actions = prompts.release(thing.id)
        if result == "blocked" then
            speech.say(t("teleport.failed"), { interrupt = true })
            return
        elseif result == "near" then
            log.warn("teleport: landed by %s, but it is not the use target", thing.name:resolve())
        end
        speech.say(message.join("list", thing.name, actions), { interrupt = true })
    end
end

local function control(thing)
    return controls.item({
        label = thing.name,
        state = thing.state,
        activate = function()
            chosen = true
            teleport.to(thing.id, arrived(thing))
        end,
        land = function()
            if landed then
                play("move")
            end
            landed = true
        end,
    })
end

local function build(b)
    local gathered = things.gather()
    local columns = {}
    for _, name in ipairs(things.COLUMNS) do
        local column = { label = t("column." .. name) }
        for _, thing in ipairs(gathered[name]) do
            column[#column + 1] = { key = name .. ":" .. tostring(thing.id), control = control(thing) }
        end
        columns[#columns + 1] = column
    end
    -- Wrapping, so the exits (the last column) are one Left away.
    b:columns("world", columns, { wrap = true })
end

local function empty(gathered)
    for _, name in ipairs(things.COLUMNS) do
        if #gathered[name] > 0 then
            return false
        end
    end
    return true
end

function list.open()
    if screens.own_open() or not in_world() then
        return
    end
    if empty(things.gather()) then
        speech.say(t("list.empty"), { interrupt = true })
        return
    end
    chosen = false
    landed = false
    -- The first readout queues; this one answers a key, so it cuts in.
    speech.stop()
    play("open")
    screens.open({
        key = "world",
        build = build,
        alive = function()
            return not chosen and in_world()
        end,
        closed = function()
            play("close")
        end,
    })
end

function list.load(input)
    chosen = false
    input.register({
        id = "world.list",
        category = "world",
        bindings = { "PadDown", "M" },
        perform = list.open,
    })
end

-- Teleports to the thing with this id as choosing it would, for the dev
-- server.
function list.go(id)
    local gathered = things.gather()
    for _, name in ipairs(things.COLUMNS) do
        for _, thing in ipairs(gathered[name]) do
            if tostring(thing.id) == tostring(id) then
                teleport.to(thing.id, arrived(thing))
                return thing.name:resolve()
            end
        end
    end
    return "no thing " .. tostring(id)
end

-- The room's things by column, for the dev server.
function list.describe()
    local lines = {}
    local gathered = things.gather()
    for _, name in ipairs(things.COLUMNS) do
        for _, thing in ipairs(gathered[name]) do
            lines[#lines + 1] = string.format("%s\t%s\t%s", name, tostring(thing.id),
                message.join("list", thing.name, thing.state):resolve())
        end
    end
    return #lines > 0 and table.concat(lines, "\n") or "nothing"
end

return list
