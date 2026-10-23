-- The lists of the Crossroads' world upgrades: the cauldron's incantations
-- (GhostAdmin), Dora's cosmetics (CosmeticsShop), the Music Maker's songs
-- and the familiars' costumes, drawn the same way.
--
-- The items are screen.AvailableItems (for sale) then screen.PurchasedItems,
-- each a WorldUpgradeData entry; the game makes buttons only for the page
-- shown (ItemsPerPage from ScrollOffset, through the screen's own update
-- function), Components["<name>Button"], the live ones those in
-- screen.ButtonIds (a scroll leaves the old ones in Components). Each item
-- is read from its data, so every item is in the list: its name, its
-- description and its flavor (<name>_Flavor, a description only) are the
-- game's entries for it. Landing on an item turns the game's page to it
-- and hovers its button (MouseOverGhostAdminItem, which the pin button and
-- cost display follow). An item for sale says its price, and can't afford
-- when the player lacks it; a bought one what the screen says of it.

local game = require("mod.ui.game")
local info = require("mod.ui.info")
local message = require("core.message")
local resources = require("mod.resources")

local upgrade_list = {}

local function global(name)
    return rawget(_G, name)
end

-- Every item in the game's order: { data, index, purchased }. entries:
-- the list option of that name, or nil.
local function items(screen, entries)
    local list = {}
    if entries then
        for _, data in ipairs(entries(screen)) do
            list[#list + 1] = { data = data, index = #list + 1 }
        end
        return list
    end
    for _, data in ipairs(type(screen.AvailableItems) == "table" and screen.AvailableItems or {}) do
        list[#list + 1] = { data = data, index = #list + 1 }
    end
    for _, data in ipairs(type(screen.PurchasedItems) == "table" and screen.PurchasedItems or {}) do
        list[#list + 1] = { data = data, index = #list + 1, purchased = true }
    end
    return list
end

local function find(screen, item_name, entries)
    for _, entry in ipairs(items(screen, entries)) do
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

-- A list for one screen. options:
--   update   the game function showing the page at ScrollOffset (nil
--            for a screen showing every item at once)
--   per_page the page size when the screen has none
--   bought   function(item name) -> what a bought item's state is
--   owned    function(data) -> whether an item of AvailableItems is bought,
--            for a screen listing both there (the music player) (optional)
--   entries  function(screen) -> the items' data in order, for a screen
--            with neither list (familiar costumes); each is bought by
--            `owned` (optional)
--   new      function(item name) -> whether to say "new" (optional)
--   pressed  function(item name), before an item is pressed (optional)
function upgrade_list.new(options)
    local list = {}

    local function item_of(name, item_name)
        local screen = game.screen(name)
        local entry = screen and find(screen, item_name, options.entries)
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
        local flavor = message.game(item_name .. "_Flavor", { description = true })
        if flavor:resolve() ~= "" then
            item.flavor = flavor
        end
        if entry.purchased or (options.owned and options.owned(data)) then
            item.state = options.bought(item_name)
        else
            item.value = resources.price(data.Cost)
            if not resources.affordable(data.Cost or {}) then
                item.disabled = message.t("state.unaffordable")
            end
            local pinned = global("HasStoreItemPin")
            if pinned and pinned(item_name) then
                item.notes[#item.notes + 1] = message.game("StoreItemPinTooltip")
            end
            if options.new then
                item.state = function()
                    return options.new(item_name) and message.t("state.new") or nil
                end
            end
        end
        return item
    end

    -- Shows the item's page if it is not shown, and returns its button.
    local function show(name, item_name)
        local screen = game.screen(name)
        local entry = screen and find(screen, item_name, options.entries)
        if not entry then
            return nil
        end
        local per_page = type(screen.ItemsPerPage) == "number" and screen.ItemsPerPage or options.per_page
        local update = global(options.update)
        if not button_of(screen, item_name) and update and per_page then
            screen.ScrollOffset = math.floor((entry.index - 1) / per_page) * per_page
            update(screen)
        end
        return button_of(screen, item_name), screen
    end

    local function control(name, item_name)
        return info.control(function()
            return item_of(name, item_name)
        end, {
            ref = "upgrade:" .. item_name,
            land_group = "upgrades",
            land = function()
                local button = show(name, item_name)
                if button then
                    game.hover(name, button)
                end
            end,
            activate = function()
                local button, screen = show(name, item_name)
                if button and button.OnPressedFunctionName then
                    if options.pressed then
                        options.pressed(item_name)
                    end
                    game.press(screen, button)
                end
            end,
        })
    end

    -- Adds the items to a builder; returns the key of the item named
    -- `start`, if listed.
    function list.add(screen, b, name, start)
        local start_key = nil
        for _, entry in ipairs(items(screen, options.entries)) do
            local key = "upgrade:" .. entry.data.Name
            b:add(key, control(name, entry.data.Name))
            if entry.data.Name == start then
                start_key = key
            end
        end
        return start_key
    end

    return list
end

-- Whether a component is one of the items' buttons (the game's own
-- buttons carry Data too, but not a world upgrade's), for fallback.buttons.
function upgrade_list.is_item(component)
    local data = type(component) == "table" and component.Data
    return type(data) == "table" and type(data.Name) == "string"
        and (global("WorldUpgradeData") or {})[data.Name] ~= nil
end

return upgrade_list
