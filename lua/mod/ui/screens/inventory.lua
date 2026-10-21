-- The inventory (ScreenData.InventoryScreen, OpenInventoryScreen): what
-- Melinoë carries, the Forget-Me-Nots she tracks and the night's remarks.
-- The same screen opens for giving a gift (Args.GiftTarget) and for planting
-- (Args.PlantTarget).
--
-- Its tabs are mod.ui.tabs (switched by InventoryScreenSelectCategory,
-- NextCategory and PrevCategory, which wait).
--
-- Reagents, Garden, Gifts and Fish lay their items out in a grid; the mod
-- reads each tab as one list (decision, player: the rows group nothing).
-- An item is Components[resource name] with ResourceData, made only for
-- those shown (CanShowResourceInInventory), in the tab's order. Hovering one
-- (MouseOverResourceItem) fills the info panel and marks it viewed; an
-- unviewed one is "new" until another is hovered. The item is read from
-- its data as the panel draws it: name, count, description, its details
-- (<name>_Details and the ExtraDescriptions met, "unknown" for the game's
-- "???" for the rest), then
-- its flavor (<name>_Flavor). Giving or planting, pressing an item gives or
-- plants it, and straight after its name each says "gift" or "plant", or
-- the game's short word for why it cannot be used (button.MouseOverText,
-- "Not Interested", which the panel shows in its stead), whose explanation
-- is said when it is pressed; a seed growing into something a
-- Forget-Me-Not needs carries the game's pin picture, said as its keyword.
-- The cursor then starts where the game's does: the seed planted last, else
-- the first item that can be used.
--
-- Forget-Me-Nots (InventoryScreenDisplayPins) are GameState.StoreItemPins,
-- newest at the top, drawn six a page (InventoryScreenUpdateVisibility, from
-- ScrollOffset) as Components["<item name>Backing"]; landing on one on
-- another page turns to it. Each reads its name, cost and whether it can be
-- afforded; a tracked boon reads its prerequisites, drawn on hover. Remove
-- (the game's ItemPin control) acts on the one hovered.
--
-- Recent Remarks (InventoryScreenDisplayLineHistory) is one scrolling text
-- box of CurrentRun.LineHistory; the mod reads it as one line per remark,
-- "speaker: text", newest first (decision, player).
--
-- The moon phase (a picture with a silent label) and the badge rank (a
-- picture) are lines below every tab's items, with no "n of m" (decision,
-- player: they are information, not items). The scroll and tab buttons are
-- left out.

local controls = require("core.graph.controls")
local fallback = require("mod.ui.screens.fallback")
local game = require("mod.ui.game")
local info = require("mod.ui.info")
local message = require("core.message")
local resources = require("mod.resources")
local tabs = require("mod.ui.tabs")
local textboxes = require("mod.textboxes")
local trait = require("mod.ui.trait")

local adapter = { name = "InventoryScreen" }

local function global(name)
    return rawget(_G, name)
end

local fresh = nil -- the item hovered last, when it was unviewed until then

local switching = tabs.switching(adapter.name,
    { "InventoryScreenSelectCategory", "InventoryScreenNextCategory", "InventoryScreenPrevCategory" })
adapter.ready = switching.ready

function adapter.load(host)
    switching.load(host)
    fresh = nil
    host.wrap("MouseOverResourceItem", {
        before = function(button)
            local data = type(button) == "table" and button.ResourceData
            if type(data) ~= "table" or (type(button.Screen) == "table" and button.Screen.SelectedItem == button) then
                return
            end
            local viewed = (global("GameState") or {}).ResourcesViewed
            fresh = button.Viewable and not (type(viewed) == "table" and viewed[data.Name]) and data.Name or nil
        end,
    })
end

function adapter.tab(screen)
    return tabs.tab(screen)
end

local function category(screen)
    local categories = type(screen.ItemCategories) == "table" and screen.ItemCategories or {}
    local active = categories[screen.ActiveCategoryIndex]
    return type(active) == "table" and active or {}
end

local function eligible(source, requirements)
    local check = global("IsGameStateEligible")
    return check ~= nil and check(source, requirements) == true
end

-- An item's details, as MouseOverResourceItem draws them.
local function details(data)
    local lines = { message.game(data.Name .. "_Details", { description = true }) }
    for _, extra in ipairs(type(data.ExtraDescriptions) == "table" and data.ExtraDescriptions or {}) do
        if extra.Requirements == nil or eligible(data, extra.Requirements) then
            lines[#lines + 1] = message.game(extra.TextId, { description = true })
        elseif not extra.HideIfRequirementsFailed then
            -- The game's "???" for a detail not yet found.
            lines[#lines + 1] = message.t("quest.unknown")
        end
    end
    return lines
end

-- What pressing an item does, giving or planting.
local USES = { GiveSelectedGift = "inventory.gift", GardenPlantSeed = "inventory.plant" }

local function resource_item(name, key)
    local button = game.component(name, key)
    local data = button and button.ResourceData
    if type(data) ~= "table" then
        return nil
    end
    local count = ((global("GameState") or {}).Resources or {})[data.Name] or 0
    local item = {
        name = message.game(data.Name),
        value = message.raw(tostring(count)),
        state = function()
            local pin = nil
            if type(button.PinIcon) == "table" then
                -- The seed grows into something a Forget-Me-Not needs.
                local growth = global("GardenData") and global("GardenData").Seeds[data.Name]
                local grows = growth and growth.RandomOutcomes and growth.RandomOutcomes[1]
                local into = grows and next(grows.AddResources or {})
                local needed = into and global("GetResourceAmountNeededByPins") and global("GetResourceAmountNeededByPins")(into)
                local complete = needed and global("HasResource") and global("HasResource")(into, needed)
                pin = message.game(complete and "CompletedPinResource" or "NeededPinResource")
            end
            return message.join("list", fresh == data.Name and message.t("state.new") or nil, pin)
        end,
        description = message.game(data.Name, { description = true }),
        lines = details(data),
        notes = {},
        flavor = message.game(data.Name .. "_Flavor", { description = true }),
    }
    -- Giving or planting, whether this one can be used comes straight after
    -- its name (decision, player), so finding one takes no pressing; why
    -- not is said when it is pressed (see adapter.build).
    if button.MouseOverText then
        item.rarity = message.game(button.MouseOverText)
    elseif USES[button.OnPressedFunctionName] then
        item.rarity = message.t(USES[button.OnPressedFunctionName])
    end
    return item
end

-- The tracked items, newest first, as the game lists them: { pin, store,
-- data } each.
local function pins()
    local list = {}
    local tracked = ((global("GameState") or {}).StoreItemPins) or {}
    for index = #tracked, 1, -1 do
        local pin = tracked[index]
        local store = type(pin) == "table" and global(pin.StoreName)
        local data = type(store) == "table" and store[pin.Name]
        if type(data) == "table" then
            list[#list + 1] = { pin = pin, store = store, data = data }
        end
    end
    return list
end

-- A tracked item's name as InventoryScreenUpdateVisibility draws it.
local function pin_name(data)
    local text = data.DisplayName or data.HelpTextId or data.Name
    local tooltip = {}
    if data.TraitUpgrade ~= nil then
        text = data.TraitUpgrade .. "_Upgrade"
        local level = global("GetWeaponUpgradeLevel")
        tooltip.NextLevel = (level and level(data.TraitUpgrade) or 0) + 1
        local rarity = global("TraitRarityData")
        tooltip.AspectRarityText = rarity and rarity.AspectRarityText and rarity.AspectRarityText[tooltip.NextLevel]
    end
    if data.CostIncrease ~= nil then
        local current = (global("GameState") or {}).MaxMetaUpgradeCostCache or 0
        tooltip.CurrentValue, tooltip.NextValue = current, current + data.CostIncrease
    end
    return message.game(text, { data = { TooltipData = tooltip } })
end

local function pin_item(name, entry)
    local item = { name = pin_name(entry.data), lines = {}, notes = {} }
    if entry.store == global("TraitData") then
        local screen = game.screen(name)
        local selected = screen and screen.SelectedPin
        if type(selected) == "table" and selected.ItemData == entry.data then
            item.panel = trait.requirements(screen)
        end
    else
        local cost = entry.data.UpgradeResoureCost or entry.data.ResourceCost or entry.data.Cost
        item.value = resources.price(cost)
        if cost and not resources.affordable(cost) then
            item.disabled = message.t("state.unaffordable")
        end
    end
    return item
end

-- Lands on the tracked item shown `index` from the top, turning the page.
local function land_pin(name, index, entry)
    local screen = game.screen(name)
    if not screen then
        return
    end
    local per_page = type(screen.PinsPerPage) == "number" and screen.PinsPerPage or 6
    local offset = math.floor((index - 1) / per_page) * per_page
    local update = global("InventoryScreenUpdateVisibility")
    if offset ~= screen.ScrollOffset and update then
        screen.ScrollOffset = offset
        update(screen)
    end
    game.hover(name, (screen.Components or {})[entry.data.Name .. "Backing"])
end

-- The night's remarks, newest first: "speaker: text" each.
local function remarks()
    local list = {}
    local history = ((global("CurrentRun") or {}).LineHistory) or {}
    for index = #history, 1, -1 do
        local entry = history[index]
        if type(entry) == "table" then
            local source = ((global("EnemyData") or {})[entry.SourceName]) or ((global("LootData") or {})[entry.SourceName])
                or { Name = "NPC_Unnamed_01" }
            local speaker = entry.SpeakerName or source.Speaker or source.Name
            local line = entry.Text and message.game(entry.Text, { literal = true }) or message.raw(entry.RawText or "")
            list[#list + 1] = message.t("inventory.remark", { speaker = message.game(speaker), text = line })
        end
    end
    return list
end

local function moon_phase()
    local phases = (global("GamePhaseData") or {}).GamePhases
    local phase = type(phases) == "table" and phases[(global("GameState") or {}).GamePhase]
    return type(phase) == "table" and phase.Text and message.t("inventory.moon", { name = message.game(phase.Text) })
        or nil
end

local function badge_rank()
    local rank = (global("GameState") or {}).BadgeRank
    local order, badges = global("BadgeOrderData"), global("BadgeData")
    local badge = rank and type(order) == "table" and type(badges) == "table" and badges[order[rank]]
    return type(badge) == "table" and badge.Name and message.t("inventory.badge", { name = message.game(badge.Name) })
        or nil
end

local SKIP = { ScrollUp = true, ScrollDown = true, ScrollLeft = true, ScrollRight = true, LineHistoryScrollbar = true }

local function skip_button(key, component)
    return SKIP[key] or component.ResourceData ~= nil or component.ItemData ~= nil or component.CategoryIndex ~= nil
end

function adapter.build(screen, b, name)
    local active = category(screen)
    local lines = {}
    if active.ShowPins then
        for index, entry in ipairs(pins()) do
            local fields = { ref = "pin:" .. entry.pin.Name, land_group = "items" }
            fields.land = function()
                land_pin(name, index, entry)
            end
            b:add("pin:" .. entry.pin.Name, info.control(function()
                return pin_item(name, entry)
            end, fields))
        end
        local hint = (screen.Components or {}).EmptyCategoryHint
        local box = type(hint) == "table" and textboxes.shown(hint.Id)
        if box then
            b:add("hint", controls.line(textboxes.message(box)))
        end
    elseif active.OpenFunctionName == "InventoryScreenDisplayLineHistory" then
        for index, line in ipairs(remarks()) do
            local control = controls.line(line)
            control.land_group = "items"
            b:add("remark" .. index, control)
        end
    else
        -- Giving or planting, the cursor starts on the item the game
        -- chose: the seed planted last, else the first that can be used.
        local args = type(screen.Args) == "table" and screen.Args or {}
        local start = nil
        for _, resource in ipairs(active) do
            local button = (screen.Components or {})[resource]
            if type(button) == "table" then
                local fields = game.bind(name, resource, { land_group = "items" })
                -- An item that cannot be given or planted does nothing when
                -- pressed; the game's reason is said instead.
                fields.feedback = function()
                    local live = game.component(name, resource)
                    local why = live and live.MouseOverText
                    return why and message.game(why, { description = true }) or nil
                end
                b:add(resource, info.control(function()
                    return resource_item(name, resource)
                end, fields))
                if button.OnPressedFunctionName and (args.GiftTarget or args.PlantTarget)
                    and (start == nil or resource == (global("GameState") or {}).GardenLastSeedPlanted) then
                    start = resource
                end
            end
        end
        if start then
            b:start(start)
        end
    end
    -- The moon phase and rank follow the items, as information: no count.
    for key, line in pairs({ moon = moon_phase(), badge = badge_rank() }) do
        lines[key] = line
    end
    for _, key in ipairs({ "moon", "badge" }) do
        if lines[key] then
            b:row(nil, { positions = false })
            b:add(key, controls.line(lines[key]))
            b:end_row()
        end
    end
    for _, button in ipairs(fallback.buttons(screen, name, { hover = false, skip = skip_button })) do
        b:add(button.key, button.control)
    end
end

return adapter
