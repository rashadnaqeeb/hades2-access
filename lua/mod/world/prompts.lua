-- What the player can do with the thing she comes near: the game's use
-- prompt, spoken as it appears, with the thing's name and its labels.
--
-- On a new use target the game calls ShowUseButton (UILogic.lua), which
-- draws the prompt (GetUseText: "{I} Talk\n {G} Gift\n {SI} Salute", with
-- the thing's data for its placeholders) on ScreenAnchors.UsePrompts[id];
-- it draws none while a screen is open or for a thing with nothing to do.
-- The prompt is read from that text box, so it is exactly what the screen
-- shows (its lines become sentences, as any game text's). The thing's
-- labels (text floating over it, such as the mailbox's delivery timer:
-- mod.textboxes.labels) come between its name and the prompt: "Mailbox,
-- 36 Whiles, E Check?".
--
-- While the teleport list moves the player (hold), prompts are kept rather
-- than spoken: she passes other things on the way, and the landing is
-- spoken by the list with the prompt of the thing she landed by (release).

local message = require("core.message")
local native = require("mod.native")
local speech = require("mod.speech")
local textboxes = require("mod.textboxes")
local things = require("mod.world.things")

local prompts = {}

-- A teleport ends within a second or two; a hold older than this was never
-- released (the teleport failed) and is let go.
local HOLD_LIMIT = 5

local holding = nil -- when the hold began, while holding
local held = {} -- object id -> its labels and prompt, while holding

local function global(name)
    return rawget(_G, name)
end

-- The prompt shown for the thing, as a Message, or nil.
local function prompt_of(id)
    local anchors = global("ScreenAnchors")
    local anchor = type(anchors) == "table" and type(anchors.UsePrompts) == "table" and anchors.UsePrompts[id]
    local box = anchor and textboxes.shown(anchor)
    return box and textboxes.message(box) or nil
end

-- The thing's labels and prompt, as one Message, or nil when it has none.
local function actions(id)
    local prompt = prompt_of(id)
    if not prompt then
        return nil
    end
    local parts = textboxes.labels(id)
    parts[#parts + 1] = prompt
    return message.join("list", table.unpack(parts))
end

local function shown(id)
    local what = actions(id)
    if not what then
        return
    end
    if holding and native.clock() - holding > HOLD_LIMIT then
        holding, held = nil, {}
    end
    if holding then
        held[id] = what
        return
    end
    speech.say(message.join("list", things.name(id), what))
end

function prompts.load(host)
    holding, held = nil, {}
    host.wrap("ShowUseButton", {
        after = function(_, id)
            if id ~= nil then
                shown(id)
            end
        end,
    })
end

-- Keeps prompts unspoken until release.
function prompts.hold()
    holding, held = native.clock(), {}
end

-- Speaks prompts again, and returns the one kept for the thing `id` (its
-- labels and prompt), or nil.
function prompts.release(id)
    local what = held[id]
    holding, held = nil, {}
    return what
end

return prompts
