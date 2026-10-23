-- Text the game floats up over a thing for a moment: "Out of Gold!",
-- "Tool Required!", "Psyche Ordered!" at the mailbox, what was picked up.
--
-- All of it goes through InCombatTextArgs (CombatPresentation.lua; also
-- reached as InCombatText and InCombatTextEvent), from about 380 places,
-- with the text id, its data (LuaKey, LuaValue, UseDescription) and the
-- thing it floats over (TargetId, or TargetHero). It is spoken as it is
-- asked for, without interrupting, unless the game would not show it: a
-- text with a Cooldown still cooling (CheckCooldownNoTrigger, which leaves
-- the cooldown for the game to start), or no thing to float over. The game
-- also skips it when UI animations are off; it is spoken anyway.
--
-- Text over enemies (hits blocked, alerts, statuses landing) is combat
-- feedback, left for later: an enemy is a unit of ActiveEnemies whose
-- DamageType is "Enemy".

local message = require("core.message")
local speech = require("mod.speech")

local floating = {}

local function global(name)
    return rawget(_G, name)
end

local function over_enemy(target)
    local enemies = global("ActiveEnemies")
    local unit = type(enemies) == "table" and enemies[target]
    return type(unit) == "table" and unit.DamageType == "Enemy"
end

local function cooling(args)
    if args.Cooldown == nil then
        return false
    end
    local check = global("CheckCooldownNoTrigger")
    return check ~= nil and check(args.Text, args.Cooldown) == false
end

local function floated(args)
    if type(args) ~= "table" or type(args.Text) ~= "string" then
        return
    end
    local target = args.TargetId
    if args.TargetHero then
        local run = global("CurrentRun")
        target = type(run) == "table" and type(run.Hero) == "table" and run.Hero.ObjectId or nil
    end
    if type(target) ~= "number" or target <= 0 or over_enemy(target) or cooling(args) then
        return
    end
    local data = nil
    if args.LuaKey ~= nil then
        data = { [args.LuaKey] = args.LuaValue }
    end
    local text = message.game(args.Text, { description = args.UseDescription == true, data = data, literal = true })
    if text:resolve() ~= "" then
        speech.say(text)
    end
end

function floating.load(host)
    host.wrap("InCombatTextArgs", {
        before = function(args)
            floated(args)
        end,
    })
end

return floating
