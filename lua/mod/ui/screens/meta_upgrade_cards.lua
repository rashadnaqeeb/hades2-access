-- The Altar of Ashes' cards (ScreenData.MetaUpgradeCardLayout,
-- OpenMetaUpgradeCardScreen): choosing which Arcana are active. The cards
-- are read by mod.ui.arcana.
--
-- Below the cards: the Grasp (MemCostModuleBacking: hovering it shows what
-- the next level would add, IncreaseMetaUpgradeCardLimit buys it), the
-- sets (LayoutSet<n>: saved arrangements of active cards, the current one
-- GameState.CurrentMetaUpgradeLayout; the game's PrevLayout and NextLayout
-- controls, the bumpers, step through them), then Insights and close. The
-- previous and next set buttons are left out (the sets are there), as is
-- the pin button, which acts on the card hovered last (the game's ItemPin
-- control, Triangle). A change of set is spoken, with the Grasp it uses.
--
-- The game's Confirm control (Enter) opens Insights here, and Select
-- (Space) acts on the card, so Enter is left to the game.

local arcana = require("mod.ui.arcana")
local controls = require("core.graph.controls")
local fallback = require("mod.ui.screens.fallback")
local game = require("mod.ui.game")
local info = require("mod.ui.info")
local message = require("core.message")
local resources = require("mod.resources")
local speech = require("mod.speech")

local adapter = { name = "MetaUpgradeCardLayout", game_controls = { "Confirm" } }

-- The screen instance last watched, and the set it showed.
local watched = { key = nil, set = nil }

function adapter.load()
    watched = { key = nil, set = nil }
end

local function current_set()
    local state = rawget(_G, "GameState")
    return type(state) == "table" and state.CurrentMetaUpgradeLayout or nil
end

local function set_line()
    local set = current_set()
    return message.join("list", set and message.t("arcana.set", { n = set }) or nil, arcana.grasp_total())
end

function adapter.title()
    return set_line()
end

function adapter.watch(screen, name)
    local key, set = game.instance_key(name, screen), current_set()
    if watched.key ~= key then
        watched.key, watched.set = key, set
    elseif watched.set ~= set then
        watched.set = set
        speech.say(set_line(), { interrupt = true })
    end
end

local function card_extra(button, item)
    item.state = message.join("list", item.state, arcana.card_state(button))
    item.value = arcana.card_cost(button)
end

local function card_control(name, key)
    local fields = game.bind(name, key, { land_group = "cards" })
    fields.feedback = function()
        local button = game.component(name, key)
        return button and message.join("list", arcana.card_state(button), arcana.grasp_total()) or nil
    end
    return info.control(function()
        return arcana.card_item(name, key, card_extra)
    end, fields)
end

-- The next Grasp level, or nil at the most.
local function next_limit()
    local data, level = rawget(_G, "MetaUpgradeCostData"), rawget(_G, "GetCurrentMetaUpgradeLimitLevel")
    local levels = type(data) == "table" and data.MetaUpgradeLevelData or {}
    return level and levels[level() + 1] or nil
end

local function grasp_item()
    local item = { name = arcana.grasp_total(), lines = {}, notes = {} }
    local next_level = next_limit()
    if next_level then
        item.value = resources.price(next_level.ResourceCost)
        item.description = message.game("IncreaseMetaUpgradeCard",
            { description = true, data = { TempTextData = { Amount = next_level.CostIncrease } } })
    else
        item.value = message.game("Max_MetaUpgrade")
    end
    return item
end

local function grasp_control(name)
    local fields = game.bind(name, "MemCostModuleBacking", { land_group = "grasp" })
    fields.feedback = arcana.grasp_total
    return info.control(grasp_item, fields)
end

local function set_control(name, key, number)
    local fields = game.bind(name, key)
    fields.label = message.t("arcana.set", { n = number })
    fields.state = function()
        return current_set() == number and message.t("state.current") or nil
    end
    return controls.item(fields)
end

local SKIP = { MemCostModuleBacking = true, MemCostModule = true, PinButton = true, NextMetaUpgradeSetButton = true,
    PrevMetaUpgradeSetButton = true }

local function skip_button(key)
    return SKIP[key] or arcana.is_card(key) or (type(key) == "string" and key:find("^LayoutSet") ~= nil)
end

function adapter.build(screen, b, name)
    local start = arcana.grid(screen, b, function(key)
        return card_control(name, key)
    end)
    local grasp = screen.Components and screen.Components.MemCostModuleBacking
    if type(grasp) == "table" and game.pressable(grasp) then
        b:add("grasp", grasp_control(name))
    end
    b:row("sets")
    for number = 1, 99 do
        local key = "LayoutSet" .. number
        local set = screen.Components and screen.Components[key]
        if type(set) ~= "table" then
            break
        end
        if game.pressable(set) then
            b:add(key, set_control(name, key, number))
        end
    end
    b:end_row()
    for _, entry in ipairs(fallback.buttons(screen, name, { hover = false, skip = skip_button })) do
        b:add(entry.key, entry.control)
    end
    if start then
        b:start(start)
    end
end

return adapter
