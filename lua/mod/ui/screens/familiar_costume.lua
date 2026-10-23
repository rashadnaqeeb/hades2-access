-- A familiar's forms (ScreenData.FamiliarCostumeShop, OpenFamiliarCostumeScreen),
-- opened at the familiar in the Crossroads: costumes bought with Kudos and
-- the like, and switched between for free once bought.
--
-- The costumes are mod.ui.upgrade_list's, all shown at once, in
-- screen.ItemCategories[screen.OpenedFrom.Name] (WorldUpgradeData names);
-- bought is GameState.WorldUpgrades, worn GameState.FamiliarCostumes for
-- the familiar. One for sale reads its price, can't afford and "new" until
-- hovered (MouseOverFamiliarCostumeItem marks it viewed); a bought one
-- "equipped" when worn, else "owned". Pressing one buys it
-- (HandleFamiliarCostumeShopPurchase) or switches to it
-- (HandleFamiliarCostumeShopReAdd); either closes the screen. The worn one
-- has no press. The cursor starts on the first, as the game's does.
--
-- The screen has no title; the familiar's name is said on opening. The pin
-- button (the game's ItemPin control) acts on the costume hovered last and
-- is left out; Unlock and Switch are hints with no press of their own.

local fallback = require("mod.ui.screens.fallback")
local game = require("mod.ui.game")
local message = require("core.message")
local upgrade_list = require("mod.ui.upgrade_list")

local adapter = { name = "FamiliarCostumeShop" }

local function global(name)
    return rawget(_G, name)
end

local function state()
    local value = global("GameState")
    return type(value) == "table" and value or {}
end

local fresh = nil -- the costume hovered last, when it was unviewed until then

function adapter.load(host)
    fresh = nil
    host.wrap("MouseOverFamiliarCostumeItem", {
        before = function(button)
            local data = type(button) == "table" and button.Data
            if type(data) ~= "table" or button.Purchased then
                return
            end
            local viewed = state().WorldUpgradesViewed
            fresh = not (type(viewed) == "table" and viewed[data.Name]) and data.Name or nil
        end,
    })
end

local function familiar_of(screen)
    local from = screen.OpenedFrom
    return type(from) == "table" and from.Name or nil
end

function adapter.title(screen)
    local name = familiar_of(screen)
    return name and message.game(name) or nil
end

local function worn(costume)
    local screen = game.screen(adapter.name)
    local familiar = screen and familiar_of(screen)
    return familiar ~= nil and (state().FamiliarCostumes or {})[familiar] == costume
end

local list = upgrade_list.new({
    entries = function(screen)
        local names = ((screen.ItemCategories or {})[familiar_of(screen)]) or {}
        local data = global("WorldUpgradeData") or {}
        local entries = {}
        for _, costume in ipairs(names) do
            if type(data[costume]) == "table" then
                entries[#entries + 1] = data[costume]
            end
        end
        return entries
    end,
    owned = function(data)
        return (state().WorldUpgrades or {})[data.Name] ~= nil
    end,
    bought = function(costume)
        return message.t(worn(costume) and "state.equipped" or "state.owned")
    end,
    new = function(costume)
        return fresh == costume
    end,
})

local SKIP = { PinButton = true }

local function skip_button(key, component)
    return SKIP[key] or upgrade_list.is_item(component)
end

function adapter.build(screen, b, name)
    list.add(screen, b, name)
    for _, entry in ipairs(fallback.buttons(screen, name, { hover = false, skip = skip_button })) do
        b:add(entry.key, entry.control)
    end
end

return adapter
