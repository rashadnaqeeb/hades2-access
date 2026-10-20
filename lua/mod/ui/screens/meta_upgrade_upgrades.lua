-- The Altar of Ashes' Insights (ScreenData.MetaUpgradeCardUpgradeLayout,
-- OpenMetaUpgradeCardUpgradeScreen): ranking Arcana up with Moon Dust. The
-- cards are read by mod.ui.arcana, each with what its next rank costs
-- (else the game's MAX) and, from the panel, the next rank's values.
-- Pressing one ranks it up (UpgradeMetaUpgradeCardAction). The buttons are
-- the return to the cards (the game's Confirm, Enter, left to the game as
-- in the cards view) and close; the pin button, acting on the card hovered
-- last, is left out.

local arcana = require("mod.ui.arcana")
local fallback = require("mod.ui.screens.fallback")
local game = require("mod.ui.game")
local info = require("mod.ui.info")
local message = require("core.message")
local resources = require("mod.resources")

local adapter = { name = "MetaUpgradeCardUpgradeLayout", game_controls = { "Confirm" } }

function adapter.title()
    return message.t("arcana.insights", { amount = resources.held("CardUpgradePoints") })
end

local function upgrade_value(button)
    if button.CardState ~= "UNLOCKED" then
        return nil
    end
    local cost = arcana.upgrade_cost(button.CardName)
    return cost and resources.price(cost) or message.game("Max_MetaUpgrade")
end

local function card_extra(button, item)
    if button.CardState == "LOCKED" then
        item.state = message.join("list", item.state, message.t("state.locked"))
    end
    item.value = upgrade_value(button)
end

local function card_control(name, key)
    local fields = game.bind(name, key, { land_group = "cards" })
    fields.feedback = function()
        local button = game.component(name, key)
        if not button or button.CardState ~= "UNLOCKED" then
            return nil
        end
        return message.join("list", message.game("MetaRank" .. arcana.rank(button.CardName)), upgrade_value(button))
    end
    return info.control(function()
        return arcana.card_item(name, key, card_extra)
    end, fields)
end

local function skip_button(key)
    return key == "PinButton" or arcana.is_card(key)
end

function adapter.build(screen, b, name)
    local start = arcana.grid(screen, b, function(key)
        return card_control(name, key)
    end)
    for _, entry in ipairs(fallback.buttons(screen, name, { hover = false, skip = skip_button })) do
        b:add(entry.key, entry.control)
    end
    if start then
        b:start(start)
    end
end

return adapter
