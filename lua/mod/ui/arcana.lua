-- The Arcana cards of the Altar of Ashes, as both of its views show them:
-- the cards themselves (ScreenData.MetaUpgradeCardLayout, choosing which
-- are active) and Insights (MetaUpgradeCardUpgradeLayout, ranking them up).
-- Each view is a screen of its own; the game's Confirm control (Enter,
-- Square) switches between them, closing one and opening the other.
--
-- The cards are a grid, Components["<row>_<column>MetaUpgrade"] up to
-- screen.ZoomLevel each way, each with CardName and CardState: HIDDEN (not
-- yet revealed: an unlocked card beside it reveals it), LOCKED (revealed,
-- unlocked with the Ashes of MetaUpgradeCardData[name].ResourceCost) or
-- UNLOCKED. An unlocked card has a rank (GetMetaUpgradeLevel, the game's
-- MetaRank<n> text), costs MetaUpgradeCardData[name].Cost Grasp while
-- active (GameState.MetaUpgradeState[name].Equipped), and ranks up with
-- UpgradeResourceCost[rank] until that runs out. A revealed card carries
-- its description as a silent tooltip, with any warning (an extra life it
-- would not add) and its awakening condition (AutoEquipText) as further
-- ones.
--
-- Hovering a card (SelectMetaUpgradeButton, through each view's hover
-- handler) fills the info panel: MetaUpgradeCardTitle, MetaUpgradeCardText
-- (in Insights, the next rank's values), MetaUpgradeCardAutoEquipText and
-- MetaUpgradeCardFlavorText, and records it as screen.SelectedButton. A
-- card is read from the panel while it is the selected one, else from its
-- tooltips.
--
-- The player picks a card up to swap it with another with the game's
-- Attack3 control (Triangle; HandleCardSwapInput): screen.PickedUpButton.

local game = require("mod.ui.game")
local message = require("core.message")
local resources = require("mod.resources")
local textboxes = require("mod.textboxes")

local arcana = {}

local function global(name)
    return rawget(_G, name)
end

local function card_data(name)
    local data = (global("MetaUpgradeCardData") or {})[name]
    return type(data) == "table" and data or {}
end

local function card_state(name)
    local state = (global("GameState") or {}).MetaUpgradeState
    local card = type(state) == "table" and state[name]
    return type(card) == "table" and card or {}
end

function arcana.rank(name)
    local level = global("GetMetaUpgradeLevel")
    return level and level(name) or 1
end

-- The Ashes (or other resources) a rank-up costs now, or nil at the top
-- rank.
function arcana.upgrade_cost(name)
    local costs = card_data(name).UpgradeResourceCost
    return type(costs) == "table" and costs[arcana.rank(name)] or nil
end

-- The Grasp in use and the most there is.
function arcana.grasp()
    local used, most = global("GetCurrentMetaUpgradeCost"), global("GetMaxMetaUpgradeCost")
    return used and used() or 0, most and most() or 0
end

function arcana.grasp_total()
    local used, most = arcana.grasp()
    return message.t("arcana.grasp_total", { used = used, max = most })
end

local function shown(screen, key)
    local component = (screen.Components or {})[key]
    local box = type(component) == "table" and textboxes.shown(component.Id)
    return box and textboxes.message(box) or nil, box
end

local function data_of(box)
    if box and box.value ~= nil then
        return { [box.key or "TooltipData"] = box.value }
    end
    return nil
end

-- The card's silent tooltips: its description, and the rest as notes. The
-- game draws its awakening condition with no data; the panel fills it from
-- the card's, as this does.
local function tooltips(button, item)
    for _, box in ipairs(textboxes.boxes(button.Id)) do
        if box.hidden and not box.faded and type(box.text) == "string" then
            if not item.description and box.description then
                item.description = textboxes.message(box)
                item.data = data_of(box)
            elseif box.value == nil and item.data then
                item.notes[#item.notes + 1] = message.game(box.text,
                    { description = box.description, data = item.data, literal = true })
            else
                item.notes[#item.notes + 1] = textboxes.message(box)
            end
        end
    end
end

-- The panel's text, when it shows this card: its title, description,
-- awakening condition and flavor.
local function from_panel(screen, button, item)
    if screen.SelectedButton ~= button then
        return false
    end
    local description, box = shown(screen, "MetaUpgradeCardText")
    if not description then
        return false
    end
    item.name = shown(screen, "MetaUpgradeCardTitle") or item.name
    item.description, item.data = description, data_of(box)
    item.notes = { (shown(screen, "MetaUpgradeCardAutoEquipText")) }
    for _, note in ipairs(textboxes.boxes(button.Id)) do
        if note.hidden and not note.faded and note.text == "ExtraLivesWarning_Tooltip" then
            item.notes[#item.notes + 1] = textboxes.message(note)
        end
    end
    item.flavor = shown(screen, "MetaUpgradeCardFlavorText")
    return true
end

-- An item (mod.ui.info) for the card at a component key. extra(button,
-- item) adds what the view shows of it (state, cost).
function arcana.card_item(name, key, extra)
    local button, screen = game.component(name, key)
    if not button or type(button.CardName) ~= "string" then
        return nil
    end
    local item = { lines = {}, notes = {} }
    if button.CardState == "HIDDEN" then
        item.name = message.t("arcana.hidden")
        item.description = message.game("MetaUpgrade_Hidden")
        return item
    end
    item.name = message.game(button.CardName)
    if not from_panel(screen, button, item) then
        tooltips(button, item)
    end
    if button.CardState == "UNLOCKED" then
        item.rarity = message.game("MetaRank" .. arcana.rank(button.CardName))
    end
    if screen.PickedUpButton == button then
        item.state = message.t("arcana.picked_up")
    end
    extra(button, item)
    return item
end

-- What a card in the cards view says of itself: active or not and its
-- Grasp; locked, its price and Grasp.
function arcana.card_state(button)
    if button.CardState == "LOCKED" then
        return message.t("state.locked")
    elseif button.CardState == "UNLOCKED" then
        return message.t(card_state(button.CardName).Equipped and "arcana.active" or "arcana.inactive")
    end
    return nil
end

function arcana.card_cost(button)
    local data = card_data(button.CardName)
    local grasp = type(data.Cost) == "number" and message.t("arcana.grasp", { n = data.Cost }) or nil
    if button.CardState == "LOCKED" then
        return message.join("list", resources.price(data.ResourceCost), grasp)
    end
    return grasp
end

-- The cards in a grid as the game lays them out, each control made by
-- control(key). Returns the key of the card the game's cursor is on.
function arcana.grid(screen, b, control)
    local size = type(screen.ZoomLevel) == "number" and screen.ZoomLevel or 5
    local rows, start = {}, nil
    for row = 1, size do
        local cells = {}
        for column = 1, size do
            local key = row .. "_" .. column .. "MetaUpgrade"
            local button = (screen.Components or {})[key]
            if type(button) == "table" and type(button.CardName) == "string" then
                cells[#cells + 1] = { key = key, control = control(key) }
                if button == screen.SelectedButton then
                    start = key
                end
            end
        end
        rows[#rows + 1] = cells
    end
    b:grid("cards", rows)
    return start
end

function arcana.is_card(key)
    return type(key) == "string" and key:find("^%d+_%d+MetaUpgrade$") ~= nil
end

return arcana
