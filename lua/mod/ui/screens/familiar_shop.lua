-- A familiar's bonds (ScreenData.FamiliarShop, OpenFamiliarShopScreen):
-- upgrades chosen by giving the familiar a gift in the Crossroads, or shown
-- read-only from the boon tray's Info on the familiar (screen.ReadOnly).
--
-- The upgrades are Components["PurchaseButton<i>"] up to screen.NumItems,
-- each with Data (FamiliarShopItemData: Name, RarityLevel). When choosing,
-- those still to get come first (pressed with HandleFamiliarShopPurchase,
-- which closes the screen), then those at their top rank (Purchased);
-- read-only, every upgrade the familiar has. A button carries its own
-- text: its name with its rank (FamiliarShopUpgrade, with UpgradeName and
-- AspectRarityText in its data), and its description as a silent tooltip
-- (<name>_Upgrade, the old value and the new, for one still to get). An
-- upgrade is read as its name, its rank (blank at rank I), then the
-- description; one still to get says "new" until hovered
-- (MouseOverFamiliarShopItem marks it viewed), one at its top rank "owned"
-- when choosing. Hovering fills an info panel with the same text.
--
-- The title is the screen's, the familiar's name and the hint beneath.
-- When choosing, Exit has no press (a gift must be spent); read-only it
-- returns to the boon tray. Choose is a hint with no press of its own.
-- The game pages ItemsPerPage at a time, but a familiar has at most three
-- upgrades listed at once (one rank of each bond).

local fallback = require("mod.ui.screens.fallback")
local game = require("mod.ui.game")
local info = require("mod.ui.info")
local message = require("core.message")
local textboxes = require("mod.textboxes")

local adapter = { name = "FamiliarShop" }

local function global(name)
    return rawget(_G, name)
end

local fresh = nil -- the upgrade hovered last, when it was unviewed until then

function adapter.load(host)
    fresh = nil
    host.wrap("MouseOverFamiliarShopItem", {
        before = function(button)
            local data = type(button) == "table" and button.Data
            if type(data) ~= "table" or button.Purchased then
                return
            end
            local viewed = (global("GameState") or {}).WorldUpgradesViewed
            fresh = not (type(viewed) == "table" and viewed[data.Name]) and data.Name or nil
        end,
    })
end

local function text_of(screen, key)
    local component = (screen.Components or {})[key]
    local box = type(component) == "table" and textboxes.shown(component.Id)
    return box and textboxes.message(box) or nil
end

function adapter.title(screen)
    local from = screen.OpenedFrom
    local familiar = type(from) == "table" and type(from.Name) == "string" and message.game(from.Name) or nil
    return message.join("list", text_of(screen, "TitleText"), familiar, text_of(screen, "HintText"))
end

local function rank(data)
    local ranks = (global("TraitRarityData") or {}).AspectRarityText
    local text = type(ranks) == "table" and ranks[data.RarityLevel or 1]
    if type(text) ~= "string" then
        return nil
    end
    local msg = message.game(text)
    return msg:resolve() ~= "" and msg or nil
end

local function upgrade_item(name, key)
    local button, screen = game.component(name, key)
    if not button or type(button.Data) ~= "table" then
        return nil
    end
    local data = button.Data
    local item = { name = message.game(data.Name), rarity = rank(data), lines = {}, notes = {} }
    for _, box in ipairs(textboxes.boxes(button.Id)) do
        if box.hidden and box.description and not item.description then
            item.description = textboxes.message(box)
            if box.value ~= nil then
                item.data = { [box.key or "TooltipData"] = box.value }
            end
        end
    end
    if button.Purchased then
        if not screen.ReadOnly then
            item.state = message.t("state.owned")
        end
    else
        item.state = function()
            return fresh == data.Name and message.t("state.new") or nil
        end
    end
    return item
end

local function skip_button(key)
    return type(key) == "string" and key:find("^PurchaseButton%d+$") ~= nil
end

function adapter.build(screen, b, name)
    for index = 1, type(screen.NumItems) == "number" and screen.NumItems or 0 do
        local key = "PurchaseButton" .. index
        local button = (screen.Components or {})[key]
        if type(button) == "table" and type(button.Data) == "table" then
            b:add(key, info.control(function()
                return upgrade_item(name, key)
            end, game.bind(name, key, { land_group = "upgrades" })))
        end
    end
    for _, entry in ipairs(fallback.buttons(screen, name, { hover = false, skip = skip_button })) do
        b:add(entry.key, entry.control)
    end
end

return adapter
