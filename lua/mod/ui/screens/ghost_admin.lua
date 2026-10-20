-- The cauldron (ScreenData.GhostAdmin, OpenGhostAdminScreen): incantations
-- that change the Crossroads and the nights, bought with reagents.
--
-- Its tabs are mod.ui.tabs, switched by GhostAdminSelectCategory,
-- NextCategory and PrevCategory; the game makes tab buttons
-- (Components["Category<i>"]) only for the tabs it shows. A tab's items are
-- mod.ui.upgrade_list's, paged by GhostAdminUpdateVisibility; an
-- incantation once bought (the game's INCANT) is cast for good. A recipe
-- (CookTime, counted in the game's Whiles) can be cast again. Buying one closes the screen
-- for the incantation's scene. The tab, scroll and pin buttons are left
-- out.

local fallback = require("mod.ui.screens.fallback")
local message = require("core.message")
local tabs = require("mod.ui.tabs")
local upgrade_list = require("mod.ui.upgrade_list")

local adapter = { name = "GhostAdmin" }

local switching = tabs.switching(adapter.name,
    { "GhostAdminSelectCategory", "GhostAdminNextCategory", "GhostAdminPrevCategory" })
adapter.load = switching.load
adapter.ready = switching.ready

function adapter.tab(screen)
    return tabs.tab(screen, function(index)
        return type((screen.Components or {})["Category" .. index]) == "table"
    end)
end

local list = upgrade_list.new({
    update = "GhostAdminUpdateVisibility",
    per_page = 5,
    bought = function()
        return message.t("state.cast")
    end,
})

local SKIP = { ScrollUp = true, ScrollDown = true, ScrollLeft = true, ScrollRight = true, PinButton = true }

local function skip_button(key, component)
    return SKIP[key] or (type(key) == "string" and key:find("^Category") ~= nil) or upgrade_list.is_item(component)
end

function adapter.build(screen, b, name)
    list.add(screen, b, name)
    for _, entry in ipairs(fallback.buttons(screen, name, { hover = false, skip = skip_button })) do
        b:add(entry.key, entry.control)
    end
end

return adapter
