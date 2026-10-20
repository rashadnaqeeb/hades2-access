-- The Chaos Trials (ScreenData.BountyBoard, OpenBountyBoardScreen): runs
-- set up in advance, chosen at the Pitch-Black Stone.
--
-- The trials are Components["BountyButton<i>"] up to screen.NumItems, those
-- not yet cleared first, each with Data (BountyData: Name, Text, the
-- trial's region, weapon and keepsake, DifficultyRating of up to five,
-- its reward). The game shows ItemsPerPage of them from ScrollOffset
-- (WeaponShopUpdateVisibility, as the Silver Pool does); landing on one on
-- another page turns to it. Hovering one (MouseOverBounty) fills the
-- detail panel from the same data, so each trial is read from its data,
-- in order: its name, intensity, description, then its region, weapon and
-- keepsake (labelled, as the panel shows them as pictures with names),
-- its reward and its clear record. The reward is worked out as the panel
-- does (MouseOverBounty), whose own line draws the resource as a picture
-- named by a variable. Pressing one starts it (StartPackagedBounty).

local fallback = require("mod.ui.screens.fallback")
local game = require("mod.ui.game")
local info = require("mod.ui.info")
local message = require("core.message")
local resources = require("mod.resources")

local adapter = { name = "BountyBoard" }

local function global(name)
    return rawget(_G, name)
end

local function game_state()
    local state = global("GameState")
    return type(state) == "table" and state or {}
end

local function repeatable()
    local upgrades = game_state().WorldUpgrades
    return type(upgrades) == "table" and upgrades.WorldUpgradeBountyBoardRepeat ~= nil
end

local function cleared(data)
    local clears = game_state().PackagedBountyClears
    return type(clears) == "table" and clears[data.Name] ~= nil
end

function adapter.title()
    return message.game("PackageBountyDefault")
end

local function weapon(data)
    if data.WeaponKitName then
        local upgrades = game_state().WorldUpgrades
        local aspects = type(upgrades) == "table" and upgrades.WorldUpgradeWeaponUpgradeSystem
        return message.game(aspects and data.WeaponUpgradeName or data.WeaponKitName)
    elseif data.RandomWeaponKitNames then
        return message.game("BountyBoard_RandomWeapon")
    end
    return nil
end

local function keepsake(data)
    if data.KeepsakeName then
        return message.game(data.KeepsakeName)
    elseif data.RandomKeepsakeNames then
        return message.game("BountyBoard_RandomKeepsake")
    end
    return nil
end

-- The resource the trial gives, as MouseOverBounty picks it.
local function reward(data)
    if cleared(data) and not repeatable() then
        return message.game("BountyBoard_RewardEarned")
    end
    local consumables = global("ConsumableData") or {}
    local drop
    if type(data.LootOptions) == "table" and type(data.LootOptions[1]) == "table" then
        local loot = data.LootOptions[1]
        drop = (type(loot.Overrides) == "table" and loot.Overrides.AddResources) and loot.Overrides or consumables[loot.Name]
    elseif cleared(data) then
        drop = consumables[data.ForcedRewardRepeat]
    else
        drop = consumables[data.ForcedReward]
    end
    local price = type(drop) == "table" and resources.price(drop.AddResources)
    return price and message.t("trial.reward", { reward = price }) or nil
end

local function clear_record(data)
    if not cleared(data) then
        return nil
    end
    if not repeatable() then
        return message.game("BountyBoard_ClearMessage_NonRepeatable")
    end
    local state = game_state()
    if data.RandomWeaponKitNames then
        return message.game("BountyBoard_ClearMessageStreaks", { data = { TempTextData = {
            CurrentStreak = (state.PackagedBountyClearStreak or {})[data.Name],
            BestStreak = (state.PackagedBountyHighestClearStreak or {})[data.Name],
        } } })
    end
    local timer = global("GetTimerString")
    local record = (state.PackagedBountyClearRecordTime or {})[data.Name]
    return message.game("BountyBoard_ClearMessage", { data = { TempTextData = {
        BestClearTimeString = timer and record and timer(record, 2) or nil,
        ClearCount = (state.PackagedBountyClears or {})[data.Name],
    } } })
end

local function trial_item(name, key)
    local button = game.component(name, key)
    local data = button and button.Data
    if type(data) ~= "table" then
        return nil
    end
    local item = {
        name = message.game(data.Text or data.Name),
        value = data.DifficultyRating and message.t("trial.intensity", { n = data.DifficultyRating }) or nil,
        description = message.game(data.Name, { description = true }),
        lines = {},
        notes = {},
    }
    local region = data.BiomeText or (data.StartingBiome and "Biome" .. data.StartingBiome)
    for _, line in ipairs({
        region and message.t("trial.region", { name = message.game(region) }) or false,
        weapon(data) and message.t("trial.weapon", { name = weapon(data) }) or false,
        keepsake(data) and message.t("trial.keepsake", { name = keepsake(data) }) or false,
        reward(data) or false,
        clear_record(data) or false,
    }) do
        if line then
            item.lines[#item.lines + 1] = line
        end
    end
    return item
end

-- Lands on a trial, turning the page to it first.
local function land(name, key)
    local button, screen = game.component(name, key)
    if not button then
        return
    end
    local per_page = type(screen.ItemsPerPage) == "number" and screen.ItemsPerPage or 10
    local offset = math.floor(((button.Index or 1) - 1) / per_page) * per_page
    local update = global("WeaponShopUpdateVisibility")
    if offset ~= screen.ScrollOffset and update then
        screen.ScrollOffset = offset
        update(screen)
    end
    game.hover(name, button)
end

local function skip_button(key)
    return key == "ScrollUp" or key == "ScrollDown" or (type(key) == "string" and key:find("^BountyButton") ~= nil)
end

function adapter.build(screen, b, name)
    for index = 1, type(screen.NumItems) == "number" and screen.NumItems or 0 do
        local key = "BountyButton" .. index
        if type((screen.Components or {})[key]) == "table" then
            local fields = game.bind(name, key, { land_group = "trials" })
            fields.land = function()
                land(name, key)
            end
            b:add(key, info.control(function()
                return trial_item(name, key)
            end, fields))
        end
    end
    for _, entry in ipairs(fallback.buttons(screen, name, { hover = false, skip = skip_button })) do
        b:add(entry.key, entry.control)
    end
end

return adapter
