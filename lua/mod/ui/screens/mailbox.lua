-- The mailbox (ScreenData.MailboxScreen, OpenMailboxScreen): Charon's
-- Crossroads stash, where Obol Points (earned by spending Gold in runs)
-- order resources delivered some Whiles later.
--
-- Laid out as the Broker's trades (mod.ui.screens.market): the orders of
-- the one category are Components["PurchaseButton<i>"] up to
-- screen.NumItems, each with Data (BuyName, BuyAmount, Cost, DeliveryTime),
-- paged by WeaponShopUpdateVisibility. An order reads what it delivers and
-- how many ("Ashes x20"), its price, can't afford, how many are held, "new"
-- until hovered (MailboxScreenMouseOverItem marks
-- WorldUpgradesViewed["Mailbox_<name>"]), when it arrives (the button's
-- MailboxScreen_DeliveryTime: "delivered in 20 Whiles"), and its silent
-- tooltips (a Forget-Me-Not needing it). Pressing one orders it
-- (HandleMailboxPurchase): the game marks it SoldOut, fades it, and closes
-- the screen 0.3 seconds later. It stays in the list, saying "ordered",
-- so focus stays on it while the screen closes; the mailbox's countdown is
-- then its label (mod.world.prompts).
--
-- The title is the screen's ("Gold Rewards"). Below the orders, the Obol
-- Points held (BasicResourceButton, as a line with no "n of m"), then
-- Exit. Order is a hint with no press of its own.

local controls = require("core.graph.controls")
local fallback = require("mod.ui.screens.fallback")
local game = require("mod.ui.game")
local info = require("mod.ui.info")
local market = require("mod.ui.screens.market")
local message = require("core.message")
local resources = require("mod.resources")
local textboxes = require("mod.textboxes")

local adapter = { name = "MailboxScreen" }

local CURRENCY = "CharonPoints"

local function global(name)
    return rawget(_G, name)
end

local fresh = nil -- the order hovered last, when it was unviewed until then

function adapter.load(host)
    fresh = nil
    host.wrap("MailboxScreenMouseOverItem", {
        before = function(button)
            local upgrade = type(button) == "table" and button.WorldUpgradeName
            if type(upgrade) ~= "string" then
                return
            end
            local viewed = (global("GameState") or {}).WorldUpgradesViewed
            fresh = not (type(viewed) == "table" and viewed[upgrade]) and upgrade or nil
        end,
    })
end

adapter.title = fallback.title

local function order_item(name, key)
    local button = game.component(name, key)
    local data = button and button.Data
    if type(data) ~= "table" then
        return nil
    end
    if data.SoldOut then
        local item = market.buying({ lines = {}, notes = {} }, data)
        item.disabled = nil
        item.state = message.t("state.ordered")
        return item
    end
    local item = market.buying({ lines = {}, notes = {} }, data)
    item.state = function()
        return message.join("list", market.held(data.BuyName),
            fresh ~= nil and fresh == button.WorldUpgradeName and message.t("state.new") or nil)
    end
    for _, box in ipairs(textboxes.boxes(button.Id)) do
        if not box.faded and type(box.text) == "string" then
            if box.hidden then
                item.notes[#item.notes + 1] = textboxes.message(box)
            elseif box.text == "MailboxScreen_DeliveryTime" then
                item.lines[#item.lines + 1] = textboxes.message(box)
            end
        end
    end
    return item
end

local function skip_button(key)
    return key == "BasicResourceButton" or (type(key) == "string" and key:find("^PurchaseButton") ~= nil)
end

function adapter.build(screen, b, name)
    for index = 1, type(screen.NumItems) == "number" and screen.NumItems or 0 do
        local key = "PurchaseButton" .. index
        local button = (screen.Components or {})[key]
        if type(button) == "table" and type(button.Data) == "table" then
            local fields = game.bind(name, key, { land_group = "orders" })
            fields.land = function()
                market.land(name, key)
            end
            fields.feedback = function()
                local live = game.component(name, key)
                return live and type(live.Data) == "table" and live.Data.SoldOut and message.t("state.ordered") or nil
            end
            b:add(key, info.control(function()
                return order_item(name, key)
            end, fields))
        end
    end
    b:row(nil, { positions = false })
    b:add("currency", controls.line(function()
        return resources.held(CURRENCY)
    end))
    b:end_row()
    for _, entry in ipairs(fallback.buttons(screen, name, { hover = false, skip = skip_button })) do
        b:add(entry.key, entry.control)
    end
end

return adapter
