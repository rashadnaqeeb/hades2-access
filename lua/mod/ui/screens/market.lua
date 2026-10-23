-- The Wretched Broker (ScreenData.MarketScreen, OpenMarketScreen): trading
-- resources at the Crossroads.
--
-- Its tabs are mod.ui.tabs (switched by MarketScreenSelectCategory,
-- NextCategory and PrevCategory, which wait): Reagent Market and Exotic
-- Goods buy with the tab's currency (CurrencyResourceName); Bone Exchange
-- and Recycling Service (FlipSides) sell, one at a time, for it. A tab's
-- trades are Components["PurchaseButton<i>"] up to screen.NumItems, each
-- with Data (BuyName and BuyAmount, what the Broker gives; Cost, what he
-- takes; SoldOut once a limited one is bought). The game shows ItemsPerPage
-- from ScrollOffset (WeaponShopUpdateVisibility); landing on one on another
-- page turns to it, so the trades are one list.
--
-- A buying trade reads what it gives and how many ("Psyche x5", the game's
-- MarketScreen_BuyAmount), its price, can't afford, and how many are held
-- (the game's CurrentAmount); a selling one what it takes, "1 for" what it
-- gives, and how many are held. Then "new" (until hovered,
-- MarketScreenMouseOverItem marks it viewed) and the trade's silent
-- tooltips: Limited Quantities! (one in stock tonight), Needed Resource
-- (selling something still needed, or one a Forget-Me-Not needs).
-- Pressing one buys or sells it (HandleMarketPurchase); the count held is
-- live, so a trade says it.
--
-- Sell All and Recycle All (MarketScreenShowSellAllPrompt, the game's
-- ItemPin control) act on the trade hovered last and show while one is;
-- they are among the buttons below. The tab's currency held is a line
-- below the trades, with no "n of m". The tab, page and scroll buttons are
-- left out.

local controls = require("core.graph.controls")
local fallback = require("mod.ui.screens.fallback")
local game = require("mod.ui.game")
local info = require("mod.ui.info")
local message = require("core.message")
local resources = require("mod.resources")
local tabs = require("mod.ui.tabs")
local textboxes = require("mod.textboxes")

local adapter = { name = "MarketScreen" }

local function global(name)
    return rawget(_G, name)
end

local fresh = nil -- the trade hovered last, when it was unviewed until then

local switching = tabs.switching(adapter.name,
    { "MarketScreenSelectCategory", "MarketScreenNextCategory", "MarketScreenPrevCategory" })
adapter.ready = switching.ready

function adapter.load(host)
    switching.load(host)
    fresh = nil
    host.wrap("MarketScreenMouseOverItem", {
        before = function(button)
            local data = type(button) == "table" and button.Data
            if type(data) ~= "table" or type(button.Category) ~= "table" or button.Category.FlipSides then
                return
            end
            if type(button.Screen) == "table" and button.Screen.SelectedItem == button then
                return
            end
            local viewed = (global("GameState") or {}).ItemsViewed
            fresh = not (type(viewed) == "table" and viewed[data.BuyName]) and data.BuyName or nil
        end,
    })
end

function adapter.tab(screen)
    return tabs.tab(screen)
end

local function category(screen)
    local active = (screen.ItemCategories or {})[screen.ActiveCategoryIndex]
    return type(active) == "table" and active or {}
end

local function held(resource)
    return ((global("GameState") or {}).Resources or {})[resource] or 0
end

-- "you have 580": how many of a resource the player holds, read live.
function adapter.held(resource)
    return message.t("market.held", { n = held(resource) })
end

-- Fills an item from a trade that buys (data: BuyName, BuyAmount, Cost):
-- what it gives and how many ("Psyche x5"), its price, and can't afford.
-- Shared with the mailbox (mod.ui.screens.mailbox), which takes orders
-- the same way.
function adapter.buying(item, data)
    item.name = message.join("words", message.game(data.BuyName),
        message.game("MarketScreen_BuyAmount", { data = { TempTextData = data } }))
    item.value = resources.price(data.Cost)
    if not resources.affordable(data.Cost or {}) then
        item.disabled = message.t("state.unaffordable")
    end
    return item
end

-- The resource a selling trade takes.
local function taken(data)
    for resource in pairs(type(data.Cost) == "table" and data.Cost or {}) do
        return resource
    end
    return nil
end

local function trade_item(name, key)
    local button = game.component(name, key)
    local data = button and button.Data
    if type(data) ~= "table" then
        return nil
    end
    local selling = type(button.Category) == "table" and button.Category.FlipSides
    local item = { lines = {}, notes = {} }
    local shown = nil
    if selling then
        shown = taken(data)
        item.name = message.game(shown or data.BuyName)
        item.value = message.t("market.trade", { get = resources.price({ [data.BuyName] = data.BuyAmount }) })
    else
        shown = data.BuyName
        adapter.buying(item, data)
    end
    item.state = function()
        return message.join("list", adapter.held(shown),
            fresh == data.BuyName and not selling and message.t("state.new") or nil)
    end
    for _, box in ipairs(textboxes.boxes(button.Id)) do
        if box.hidden and not box.faded and type(box.text) == "string" then
            item.notes[#item.notes + 1] = textboxes.message(box)
        end
    end
    return item
end

-- Lands on a trade, turning the page to it first (WeaponShopUpdateVisibility,
-- which the mailbox pages with too).
function adapter.land(name, key)
    local button, screen = game.component(name, key)
    if not button then
        return
    end
    local per_page = type(screen.ItemsPerPage) == "number" and screen.ItemsPerPage or 5
    local offset = math.floor(((button.Index or 1) - 1) / per_page) * per_page
    local update = global("WeaponShopUpdateVisibility")
    if offset ~= screen.ScrollOffset and update then
        screen.ScrollOffset = offset
        update(screen)
    end
    game.hover(name, button)
end

local SKIP = { ScrollLeft = true, ScrollRight = true, ScrollUp = true, ScrollDown = true }

local function skip_button(key, component)
    return SKIP[key] or component.CategoryIndex ~= nil
        or (type(key) == "string" and key:find("^PurchaseButton") ~= nil)
end

function adapter.build(screen, b, name)
    for index = 1, type(screen.NumItems) == "number" and screen.NumItems or 0 do
        local key = "PurchaseButton" .. index
        local button = (screen.Components or {})[key]
        if type(button) == "table" and type(button.Data) == "table" and not button.Data.SoldOut then
            local fields = game.bind(name, key, { land_group = "trades" })
            fields.land = function()
                adapter.land(name, key)
            end
            b:add(key, info.control(function()
                return trade_item(name, key)
            end, fields))
        end
    end
    local currency = category(screen).CurrencyResourceName
    if currency then
        b:row(nil, { positions = false })
        b:add("currency", controls.line(function()
            return resources.held(currency)
        end))
        b:end_row()
    end
    for _, button in ipairs(fallback.buttons(screen, name, { hover = false, skip = skip_button })) do
        b:add(button.key, button.control)
    end
end

return adapter
