-- Dora's cosmetics (ScreenData.CosmeticsShop, OpenCosmeticsShopScreen):
-- decor for one area of the Crossroads, bought with Kudos and the like,
-- and placed or taken away again. The items are mod.ui.upgrade_list's,
-- paged by CosmeticShopUpdateVisibility, five a page.
--
-- A bought item is placed when GameState.WorldUpgrades has it; a Removable
-- one is taken away when pressed (HandleCosmeticShopRemoval) and placed
-- again for free when pressed while away (HandleCosmeticShopReAdd). Some
-- come in families where placing one takes another away (RotateOnly).
-- Buying, placing and taking away close the screen and open it again; the
-- item pressed is where focus lands in the new one.

local fallback = require("mod.ui.screens.fallback")
local message = require("core.message")
local upgrade_list = require("mod.ui.upgrade_list")

local adapter = { name = "CosmeticsShop" }

-- The name of the item last pressed, for the screen opened after it.
local pressed = nil

function adapter.load()
    pressed = nil
end

local function placed(item_name)
    local upgrades = (rawget(_G, "GameState") or {}).WorldUpgrades
    return type(upgrades) == "table" and upgrades[item_name] ~= nil and upgrades[item_name] ~= false
end

local list = upgrade_list.new({
    update = "CosmeticShopUpdateVisibility",
    per_page = 5,
    bought = function(item_name)
        return message.t(placed(item_name) and "state.placed" or "state.not_placed")
    end,
    pressed = function(item_name)
        pressed = item_name
    end,
})

local SKIP = { ScrollUp = true, ScrollDown = true, PinButton = true }

local function skip_button(key, component)
    return SKIP[key] or upgrade_list.is_item(component)
end

function adapter.build(screen, b, name)
    local start = list.add(screen, b, name, pressed)
    for _, entry in ipairs(fallback.buttons(screen, name, { hover = false, skip = skip_button })) do
        b:add(entry.key, entry.control)
    end
    if start then
        b:start(start)
    end
end

return adapter
