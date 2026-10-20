-- The Silver Pool (ScreenData.WeaponShop, OpenWeaponShopScreen): weapons,
-- each weapon's aspects and the gathering tools, bought with silver and
-- other resources.
--
-- Its tabs are mod.ui.tabs (switched by WeaponShopScreenSelectCategory,
-- NextCategory and PrevCategory). A tab's wares are
-- Components["PurchaseButton<i>"] up to screen.NumItems, those for sale
-- first, then those bought (Purchased), each with Data (the ware: Name,
-- Cost) and, for an aspect, TraitData. The game shows ItemsPerPage at a
-- time from ScrollOffset (WeaponShopUpdateVisibility); landing on a ware
-- on another page turns to it the same way, so the wares are one list.
--
-- Hovering a ware (MouseOverWeaponShopItem) fills the info panel
-- (InfoBoxName, InfoBoxRarity, InfoBoxDescription, the stat line pair,
-- InfoBoxFlavor) and records it as screen.SelectedItem; a ware is read
-- from the panel while it is the selected one, else from its own text.
-- Pressing one buys it (HandleWeaponShopPurchase), which closes the
-- screen. The pin button (the game's ItemPin control) acts on the ware
-- hovered last and is left out, as are the tab, page and scroll buttons.

local fallback = require("mod.ui.screens.fallback")
local game = require("mod.ui.game")
local info = require("mod.ui.info")
local message = require("core.message")
local resources = require("mod.resources")
local tabs = require("mod.ui.tabs")
local textboxes = require("mod.textboxes")

local adapter = { name = "WeaponShop" }

local switching = tabs.switching(adapter.name,
    { "WeaponShopScreenSelectCategory", "WeaponShopScreenNextCategory", "WeaponShopScreenPrevCategory" })
adapter.load = switching.load
adapter.ready = switching.ready
function adapter.tab(screen)
    return tabs.tab(screen)
end

local function shown(screen, key)
    local component = (screen.Components or {})[key]
    if type(component) ~= "table" or not game.visible(component) then
        return nil
    end
    local box = textboxes.shown(component.Id)
    return box and textboxes.message(box) or nil, box
end

-- The ware's text as the panel shows it, when it is the selected one.
local function from_panel(screen, button, item)
    if screen.SelectedItem ~= button then
        return false
    end
    local description, box = shown(screen, "InfoBoxDescription")
    if not description then
        return false
    end
    item.name = shown(screen, "InfoBoxName") or item.name
    item.rarity = shown(screen, "InfoBoxRarity")
    item.description = description
    if box.value ~= nil then
        item.data = { [box.key or "TooltipData"] = box.value }
    end
    local _, left = shown(screen, "InfoBoxStatLineLeft")
    local _, right = shown(screen, "InfoBoxStatLineRight")
    if left and right then
        item.lines[#item.lines + 1] = textboxes.stat_line(left, right)
    end
    item.flavor = shown(screen, "InfoBoxFlavor")
    return true
end

-- The ware's silent tooltips: its description, the name of its stat line
-- and whether it is pinned. With the panel, only the pin.
local function tooltips(button, item, panel)
    for _, box in ipairs(textboxes.boxes(button.Id)) do
        if box.hidden and not box.faded and type(box.text) == "string" then
            if box.text == "StoreItemPinTooltip" then
                item.notes[#item.notes + 1] = textboxes.message(box)
            elseif not panel and box.description and not item.description then
                item.description = textboxes.message(box)
                item.data = box.value ~= nil and { [box.key or "TooltipData"] = box.value } or nil
            elseif not panel and not box.description then
                -- Only the stat line's name is drawn; its value is the
                -- same entry's description, as the panel shows it.
                local data = box.value ~= nil and { [box.key or "TooltipData"] = box.value } or nil
                item.lines[#item.lines + 1] = message.join("words", textboxes.message(box),
                    message.game(box.text, { description = true, data = data }))
            end
        end
    end
end

local function ware_item(name, key)
    local button, screen = game.component(name, key)
    if not button or type(button.Data) ~= "table" then
        return nil
    end
    local item = { name = game.label(button), lines = {}, notes = {} }
    tooltips(button, item, from_panel(screen, button, item))
    if button.Purchased then
        item.state = message.t("state.owned")
    else
        item.value = resources.price(button.Data.Cost)
        if not button.Free and not resources.affordable(button.Data.Cost or {}) then
            item.disabled = message.t("state.unaffordable")
        end
    end
    return item
end

-- Lands on a ware, turning the page to it first.
local function land(name, key)
    local button, screen = game.component(name, key)
    if not button then
        return
    end
    local per_page = type(screen.ItemsPerPage) == "number" and screen.ItemsPerPage or 6
    local offset = math.floor(((button.Index or 1) - 1) / per_page) * per_page
    local update = rawget(_G, "WeaponShopUpdateVisibility")
    if offset ~= screen.ScrollOffset and update then
        screen.ScrollOffset = offset
        update(screen)
    end
    game.hover(name, button)
end

local function ware_control(name, key)
    local fields = game.bind(name, key, { land_group = "wares" })
    fields.land = function()
        land(name, key)
    end
    return info.control(function()
        return ware_item(name, key)
    end, fields)
end

local SKIP = { ScrollLeft = true, ScrollRight = true, ScrollUp = true, ScrollDown = true, PinButton = true }

local function skip_button(key)
    return SKIP[key] or (type(key) == "string" and (key:find("^PurchaseButton") or key:find("^Category")) ~= nil)
end

function adapter.build(screen, b, name)
    local wares = {}
    for index = 1, type(screen.NumItems) == "number" and screen.NumItems or 0 do
        local key = "PurchaseButton" .. index
        local button = (screen.Components or {})[key]
        if type(button) == "table" and type(button.Data) == "table" then
            wares[#wares + 1] = { key = key, control = ware_control(name, key) }
        end
    end
    b:columns("shop", { wares, fallback.buttons(screen, name, { hover = false, skip = skip_button }) })
end

return adapter
