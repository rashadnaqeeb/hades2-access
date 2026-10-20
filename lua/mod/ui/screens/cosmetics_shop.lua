-- Dora's cosmetics (ScreenData.CosmeticsShop, OpenCosmeticsShopScreen):
-- decor for one area of the Crossroads, bought with Kudos and the like,
-- and placed or taken away again.
--
-- The items are screen.AvailableItems (for sale) then screen.PurchasedItems,
-- each a WorldUpgradeData entry; the game makes buttons only for the page
-- shown (ItemsPerPage from ScrollOffset, CosmeticShopUpdateVisibility),
-- Components["<name>Button"]. Each item is read from its data, so every
-- item is in the list: its name, its description (Extra Decor and the
-- like) and its flavor (<name>_Flavor) are the game's entries for it.
-- Landing on an item turns the game's page to it and hovers its button
-- (MouseOverGhostAdminItem, which the pin button and cost display follow).
--
-- An item for sale says its price, and can't afford when the player lacks
-- it. A bought item is placed when GameState.WorldUpgrades has it; a
-- Removable one is taken away when pressed (HandleCosmeticShopRemoval) and
-- placed again for free when pressed while away (HandleCosmeticShopReAdd).
-- Some come in families where placing one takes another away (RotateOnly).
-- Buying, placing and taking away close the screen and open it again; the
-- item pressed is where focus lands in the new one.

local fallback = require("mod.ui.screens.fallback")
local game = require("mod.ui.game")
local info = require("mod.ui.info")
local message = require("core.message")
local resources = require("mod.resources")

local adapter = { name = "CosmeticsShop" }

-- The name of the item last pressed, for the screen opened after it.
local pressed = nil

function adapter.load()
    pressed = nil
end

local function global(name)
    return rawget(_G, name)
end

-- Every item in the game's order: { data, index, purchased }.
local function items(screen)
    local list = {}
    for _, data in ipairs(type(screen.AvailableItems) == "table" and screen.AvailableItems or {}) do
        list[#list + 1] = { data = data, index = #list + 1 }
    end
    for _, data in ipairs(type(screen.PurchasedItems) == "table" and screen.PurchasedItems or {}) do
        list[#list + 1] = { data = data, index = #list + 1, purchased = true }
    end
    return list
end

local function find(screen, item_name)
    for _, entry in ipairs(items(screen)) do
        if entry.data.Name == item_name then
            return entry
        end
    end
    return nil
end

-- The item's button, when its page is shown.
local function button_of(screen, item_name)
    local button = (screen.Components or {})[item_name .. "Button"]
    if type(button) ~= "table" or button.Data == nil or button.Data.Name ~= item_name then
        return nil
    end
    for _, id in ipairs(screen.ButtonIds or {}) do
        if id == button.Id then
            return button
        end
    end
    return nil
end

local function placed(item_name)
    local upgrades = (global("GameState") or {}).WorldUpgrades
    return type(upgrades) == "table" and upgrades[item_name] ~= nil and upgrades[item_name] ~= false
end

local function cosmetic_item(name, item_name)
    local screen = game.screen(name)
    local entry = screen and find(screen, item_name)
    if not entry then
        return nil
    end
    local data = entry.data
    local item = {
        name = message.game(item_name),
        description = message.game(item_name, { description = true, data = { TooltipData = data } }),
        lines = {},
        notes = {},
    }
    -- The flavor entry has only a description.
    local flavor = message.game(item_name .. "_Flavor", { description = true })
    if flavor:resolve() ~= "" then
        item.flavor = flavor
    end
    if entry.purchased then
        item.state = message.t(placed(item_name) and "state.placed" or "state.not_placed")
    else
        item.value = resources.price(data.Cost)
        if not resources.affordable(data.Cost or {}) then
            item.disabled = message.t("state.unaffordable")
        end
        local pinned = global("HasStoreItemPin")
        if pinned and pinned(item_name) then
            item.notes[#item.notes + 1] = message.game("StoreItemPinTooltip")
        end
    end
    return item
end

-- Shows the item's page if it is not shown, and returns its button.
local function show(name, item_name)
    local screen = game.screen(name)
    local entry = screen and find(screen, item_name)
    if not entry then
        return nil
    end
    local per_page = type(screen.ItemsPerPage) == "number" and screen.ItemsPerPage or 5
    local offset = math.floor((entry.index - 1) / per_page) * per_page
    local update = global("CosmeticShopUpdateVisibility")
    if not button_of(screen, item_name) and update then
        screen.ScrollOffset = offset
        update(screen)
    end
    return button_of(screen, item_name), screen
end

local function cosmetic_control(name, item_name)
    return info.control(function()
        return cosmetic_item(name, item_name)
    end, {
        ref = "cosmetic:" .. item_name,
        land_group = "cosmetics",
        land = function()
            local button = show(name, item_name)
            if button then
                game.hover(name, button)
            end
        end,
        activate = function()
            local button, screen = show(name, item_name)
            if button and button.OnPressedFunctionName then
                pressed = item_name
                game.press(screen, button)
            end
        end,
    })
end

local SKIP = { ScrollUp = true, ScrollDown = true, PinButton = true }

-- The item buttons are read from the items; the game's own buttons carry
-- Data too, but not a cosmetic's.
local function skip_button(key, component)
    local data = type(component) == "table" and component.Data
    return SKIP[key] or (type(data) == "table" and type(data.Name) == "string"
        and (global("WorldUpgradeData") or {})[data.Name] ~= nil)
end

function adapter.build(screen, b, name)
    local start = nil
    for _, entry in ipairs(items(screen)) do
        local key = "cosmetic:" .. entry.data.Name
        b:add(key, cosmetic_control(name, entry.data.Name))
        if entry.data.Name == pressed then
            start = key
        end
    end
    for _, entry in ipairs(fallback.buttons(screen, name, { hover = false, skip = skip_button })) do
        b:add(entry.key, entry.control)
    end
    if start then
        b:start(start)
    end
end

return adapter
