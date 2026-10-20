-- Screens with tabs the game's way: the tabs are screen.ItemCategories,
-- less the Locked ones, the one shown screen.ActiveCategoryIndex, switched
-- with the game's MenuLeft and MenuRight controls (see mod.ui.screens). A
-- switch fades the old items out, waits, then makes the new ones, so the
-- screen is held (not ready) until the switching function returns.

local game = require("mod.ui.game")
local message = require("core.message")

local tabs = {}

local function unlocked(_, category)
    return not category.Locked
end

-- The tab shown, for an adapter's tab: { key, label, index, count } among
-- the tabs shown, or nil. shown(index, category) says whether the game
-- shows a tab (default: it is not Locked).
function tabs.tab(screen, shown)
    shown = shown or unlocked
    local categories = type(screen.ItemCategories) == "table" and screen.ItemCategories or {}
    local category = categories[screen.ActiveCategoryIndex]
    if type(category) ~= "table" then
        return nil
    end
    local index, count = 0, 0
    for i, other in ipairs(categories) do
        if shown(i, other) then
            count = count + 1
            if i == screen.ActiveCategoryIndex then
                index = count
            end
        end
    end
    return { key = category.Name, label = message.game(category.Name), index = index, count = count }
end

-- An adapter's load and ready for a screen whose tabs switch through these
-- game functions, each called with the screen first.
function tabs.switching(name, functions)
    local switching = nil
    local hooks = {}
    function hooks.load(host)
        switching = nil
        for _, fn in ipairs(functions) do
            host.wrap(fn, {
                before = function(screen)
                    switching = game.instance_key(name, screen)
                end,
                after = function()
                    switching = nil
                end,
            })
        end
    end
    function hooks.ready(screen)
        return screen.KeepOpen == true and switching ~= game.instance_key(name, screen)
    end
    return hooks
end

return tabs
