-- The run's status, as the HUD shows it: Life, Magick, Death Defiances,
-- Gold, rerolls, the Artificer's transforms, and where the run is. The boon tray reads it as a
-- tab of the mod's own (mod.ui.screens.trait_tray). Each line is read live
-- from the hero, as the HUD's own update functions read it (HUDLogic.lua),
-- each a label (the game's word) then its value.
--
-- - Location: the game's UI_RoomCount, "Location 12" (RunDepthCache).
-- - Life: current of the maximum available (UpdateHealthUI: Health,
--   GetHeroMaxAvailableHealth), "Life 25/75", then Armor when there is any
--   (HealthBuffer). While Life is hidden (IsHealthHidden) the game shows
--   "???".
-- - Magick: current of the maximum available (UpdateManaMeterUIReal:
--   Mana, GetHeroMaxAvailableMana), then how much is primed (MaxMana less
--   the available: "Magick 40/100, 20 primed").
-- - Gold: the Money resource.
-- - Death Defiances: how many the hero holds of the most this run
--   (Hero.LastStands of Hero.MaxLastStands). The game names it only in
--   the singular, so the label is the mod's, plural by the most.
-- - Rerolls: those left (CurrentRun.NumRerolls), left out at none. The
--   game shows them only as a picture.
-- - Transforms: minor rewards the Artificer's card can still transform,
--   of its most (GetTotalHeroTraitValue "MetaConversionUses" of the
--   MetaToRunMetaUpgrade trait's RarityMultiplier, as ShowUseButton fills
--   the "Transform [1/3]" prompt), left out at none. Mod words: the game
--   has none for either count.

local message = require("core.message")

local run_status = {}

-- Whether there is a run to show: during one, not at the Crossroads
-- (CurrentHubRoom), where none of it applies.
function run_status.available()
    local run = rawget(_G, "CurrentRun")
    return rawget(_G, "CurrentHubRoom") == nil and type(run) == "table" and type(run.Hero) == "table"
end

local function global(name)
    return rawget(_G, name)
end

local function call(name, ...)
    local fn = global(name)
    if type(fn) ~= "function" then
        return nil
    end
    local ok, result = pcall(fn, ...)
    return ok and result or nil
end

local function t(key, vars)
    return message.localized("ui", key, vars)
end

local function number(n)
    return message.raw(tostring(math.floor(n + 0.5)))
end

local function labelled(label, value)
    return message.join("words", message.game(label), value)
end

local function hero()
    local run = global("CurrentRun")
    return type(run) == "table" and type(run.Hero) == "table" and run.Hero or nil
end

local function location()
    local run = global("CurrentRun")
    if type(run) ~= "table" or run.RunDepthCache == nil then
        return nil
    end
    return message.game("UI_RoomCount")
end

local function life()
    local unit = hero()
    if not unit or type(unit.Health) ~= "number" then
        return nil
    end
    local amount
    if call("IsHealthHidden") then
        amount = t("status.amount", { current = message.game("UI_Mystery"), max = message.game("UI_Mystery") })
    else
        local max = call("GetHeroMaxAvailableHealth") or unit.MaxHealth or 0
        amount = t("status.amount", { current = number(math.ceil(unit.Health)), max = number(math.ceil(max)) })
    end
    local armor = type(unit.HealthBuffer) == "number" and unit.HealthBuffer > 0
        and message.join("words", number(math.ceil(unit.HealthBuffer)), message.game("PlayerArmor")) or nil
    return message.join("list", labelled("Health", amount), armor)
end

local function magick()
    local unit = hero()
    if not unit or type(unit.Mana) ~= "number" then
        return nil
    end
    local max = call("GetHeroMaxAvailableMana") or unit.MaxMana or 0
    local amount = t("status.amount", { current = number(math.floor(unit.Mana)), max = number(max) })
    local primed = (unit.MaxMana or max) - max
    return message.join("list", labelled("Mana", amount),
        primed > 0 and t("status.primed", { n = number(primed) }) or nil)
end

local function gold()
    local amount = call("GetResourceAmount", "Money")
    return labelled("Money_Short", number(amount or 0))
end

local function death_defiance()
    local unit = hero()
    if not unit then
        return nil
    end
    local count = type(unit.LastStands) == "table" and #unit.LastStands or 0
    local max = math.max(unit.MaxLastStands or 0, count)
    return t("status.death_defiance", { max = max,
        amount = t("status.amount", { current = number(count), max = number(max) }) })
end

local function rerolls()
    local run = global("CurrentRun")
    local count = type(run) == "table" and run.NumRerolls or 0
    if type(count) ~= "number" or count <= 0 then
        return nil
    end
    return t("status.rerolls", { n = number(count) })
end

local function transforms()
    local left = call("GetTotalHeroTraitValue", "MetaConversionUses") or 0
    if type(left) ~= "number" or left <= 0 then
        return nil
    end
    local card = call("HeroHasTrait", "MetaToRunMetaUpgrade") and call("GetHeroTrait", "MetaToRunMetaUpgrade")
    local max = type(card) == "table" and card.RarityMultiplier or left
    return t("status.transforms", { amount = t("status.amount", { current = number(left), max = number(max) }) })
end

-- The status lines, in order: { key, read } each, read() giving a Message
-- or nil when the game has nothing to show for it.
-- What matters most comes first (decision, player): Life, Magick and
-- Death Defiances, then Gold, rerolls and transforms, and Location last.
run_status.LINES = {
    { key = "life", read = life },
    { key = "magick", read = magick },
    { key = "death_defiance", read = death_defiance },
    { key = "gold", read = gold },
    { key = "rerolls", read = rerolls },
    { key = "transforms", read = transforms },
    { key = "location", read = location },
}

return run_status
