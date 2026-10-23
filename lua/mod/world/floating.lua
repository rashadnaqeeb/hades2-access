-- Text the game floats up over a thing for a moment, through three
-- functions, each given the text id, its data and the thing it floats
-- over:
-- - InCombatTextArgs (CombatPresentation.lua; also reached as InCombatText
--   and InCombatTextEvent), from about 380 places: "Out of Gold!", "Tool
--   Required!", "Psyche Ordered!" at the mailbox, what was picked up. Data
--   in LuaKey, LuaValue and UseDescription; over TargetId, or the hero
--   with TargetHero.
-- - FlyTextToUI (ResourcePresentation.lua): a resource gained, flying from
--   the hero to the resources display ("+2 Nightmare", the resource named
--   by its picture), and Heracles's bounties. Data TempTextData, the
--   arguments; from StartId, else the hero.
-- - PopOverheadText (EventPresentation.lua): a resource spent, Life or
--   Magick restored, a heart from a gift. Data TempTextData, the
--   arguments; over TargetId, else the hero.
-- Each is spoken as it is asked for, without interrupting, unless the game
-- would not show it: a text with a Cooldown still cooling
-- (CheckCooldownNoTrigger, which leaves the cooldown for the game to
-- start), or no thing to float over. The game also skips them when UI
-- animations are off; they are spoken anyway.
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

local function hero()
    local run = global("CurrentRun")
    return type(run) == "table" and type(run.Hero) == "table" and run.Hero.ObjectId or nil
end

-- Speaks a floating text: its id, the namespaces it is filled from, whether
-- it is the entry's description, the thing it floats over, and the game
-- entry naming what its amount is of, when the text does not say.
local function say(text_id, data, description, target, unit)
    if type(text_id) ~= "string" or type(target) ~= "number" or target <= 0 or over_enemy(target) then
        return
    end
    local text = message.game(text_id, { description = description, data = data, literal = true })
    if text:resolve() ~= "" then
        speech.say(message.join("words", text, unit and message.game(unit) or nil))
    end
end

local function in_combat_text(args)
    if type(args) ~= "table" or cooling(args) then
        return
    end
    local data = nil
    if args.LuaKey ~= nil then
        data = { [args.LuaKey] = args.LuaValue }
    end
    say(args.Text, data, args.UseDescription == true, args.TargetHero and hero() or args.TargetId)
end

-- Texts that say only an amount, the game showing what by colour alone,
-- and the game entry naming it: Life restored (green) and Magick (blue,
-- Color.RoyalBlue) share HealingAmount.
local function unit_of(args)
    if args.Text == "HealingAmount" then
        local colors = global("Color")
        local magick = type(colors) == "table" and colors.RoyalBlue ~= nil and args.Color == colors.RoyalBlue
        return magick and "Mana" or "Health"
    end
    return nil
end

local function overhead(args, target_field)
    if type(args) ~= "table" then
        return
    end
    -- Life restored while Life is hidden: "+???", no words to speak.
    if args.Text == "UI_Mystery_Plus" then
        local target = args[target_field] or hero()
        if type(target) == "number" and not over_enemy(target) then
            speech.say(message.localized("world", "floating.restored", { name = message.game("Health") }))
        end
        return
    end
    say(args.Text, { TempTextData = args }, false, args[target_field] or hero(), unit_of(args))
end

function floating.load(host)
    host.wrap("InCombatTextArgs", {
        before = function(args)
            in_combat_text(args)
        end,
    })
    host.wrap("FlyTextToUI", {
        before = function(_, args)
            overhead(args, "StartId")
        end,
    })
    host.wrap("PopOverheadText", {
        before = function(args)
            overhead(args, "TargetId")
        end,
    })
end

return floating
