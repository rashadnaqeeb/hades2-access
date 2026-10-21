-- The Record Keeper's statistics (ScreenData.GameStats,
-- OpenGameStatsScreen): for each aspect, boon, hammer upgrade, keepsake and
-- familiar ever used, how often, how many clears, and the swiftest clear
-- and highest Fear on each route.
--
-- Its tabs are screen.TraitFilters, the one shown screen.ActiveCategoryIndex
-- (GameStatsSelectCategory, NextCategory, PrevCategory). The game draws a
-- table, a page at a time (ItemsPerPage from ScrollOffset), whose rows are
-- only text: they are worked out here from GameState.LifetimeTraitStats as
-- ShowTraitStats does (the game's PassesTraitFilter, the base aspects
-- merged with their weapons, the game's sort), so every row is read. A row
-- reads its name (an aspect as its weapon, RequiredWeapon, then the aspect,
-- "Sister Blades, Aspect of Artemis": the game labels a base aspect with
-- the weapon's name alone), then each
-- column it has a value for, labelled with the
-- game's words for it (Times Used, Clears, and the Silver Pool's
-- "Swiftest Victory" and "Highest Fear" records for each route, as the
-- table's headers are pictures), "record" after a column's best value (the
-- game's highlight), and leaves out a column it has none for (the game's
-- "--").
--
-- Sort (GameStatsChangeSortMode) cycles the column the rows are sorted by;
-- it says which, and any change of order is said, by Sort or the game's
-- own key for it. The column headers, which also sort, and the scroll
-- buttons are left out.

local controls = require("core.graph.controls")
local fallback = require("mod.ui.screens.fallback")
local game = require("mod.ui.game")
local info = require("mod.ui.info")
local message = require("core.message")
local speech = require("mod.speech")
local tabs = require("mod.ui.tabs")

local adapter = { name = "GameStats" }

local function global(name)
    return rawget(_G, name)
end

local switching = tabs.switching(adapter.name, { "GameStatsSelectCategory", "GameStatsNextCategory", "GameStatsPrevCategory" })
adapter.ready = switching.ready

local heard = nil -- { instance, mode } of the sort order last said

function adapter.load(host)
    switching.load(host)
    heard = nil
end

function adapter.title()
    return message.game("GameStatsScreen_Title")
end

function adapter.tab(screen)
    local filters = type(screen.TraitFilters) == "table" and screen.TraitFilters or {}
    local filter = filters[screen.ActiveCategoryIndex]
    if type(filter) ~= "table" then
        return nil
    end
    return { key = filter.Name, label = message.game(filter.Name), index = screen.ActiveCategoryIndex, count = #filters }
end

-- The columns in the table's order: the stat, its label, whether lower is
-- better and whether it is a time.
local COLUMNS = {
    { key = "UseCount", label = "GameStatsScreen_Usage" },
    { key = "ClearCount", label = "RunClearScreen_Header_Clears" },
    { key = "FastestTimeUnderworld", label = "WeaponUpgradeScreen_ClearTimeRecord_Underworld", lower = true, time = true },
    { key = "HighestShrinePointsUnderworld", label = "WeaponUpgradeScreen_ShrinePointRecord_Underworld" },
    { key = "FastestTimeSurface", label = "WeaponUpgradeScreen_ClearTimeRecord_Surface", lower = true, time = true },
    { key = "HighestShrinePointsSurface", label = "WeaponUpgradeScreen_ShrinePointRecord_Surface" },
}

local MERGED = { "UseCount", "ClearCount" }

-- The rows of the tab shown, as ShowTraitStats works them out: { name,
-- stat } each, sorted as the game sorts them, and each column's best.
local function rows(screen)
    local filters = screen.TraitFilters or {}
    local filter = (filters[screen.ActiveCategoryIndex] or {}).Name
    local passes = global("PassesTraitFilter")
    local stats = {}
    for name, stat in pairs((global("GameState") or {}).LifetimeTraitStats or {}) do
        if passes and passes(filter, name) then
            stats[name] = stat
        end
    end
    -- A weapon's base aspect and the weapon itself are one row.
    for aspect, dummy in pairs(screen.WeaponBaseAspectMapping or {}) do
        local a, d = stats[aspect], stats[dummy]
        if a ~= nil and d ~= nil then
            local merged = {}
            for k, v in pairs(a) do
                merged[k] = v
            end
            for _, key in ipairs(MERGED) do
                if a[key] ~= nil or d[key] ~= nil then
                    merged[key] = (a[key] or 0) + (d[key] or 0)
                end
            end
            for _, column in ipairs(COLUMNS) do
                if column.key ~= "UseCount" and column.key ~= "ClearCount" and (a[column.key] or d[column.key]) then
                    local values = { a[column.key], d[column.key] }
                    local best = nil
                    for _, value in pairs(values) do
                        if best == nil or (column.lower and value < best) or (not column.lower and value > best) then
                            best = value
                        end
                    end
                    merged[column.key] = best
                end
            end
            stats[aspect], stats[dummy] = merged, nil
        end
    end
    local best = {}
    for _, stat in pairs(stats) do
        for _, column in ipairs(COLUMNS) do
            local value = stat[column.key]
            if value ~= nil and (best[column.key] == nil or (column.lower and value < best[column.key])
                or (not column.lower and value > best[column.key])) then
                best[column.key] = value
            end
        end
    end
    local sort_key = (screen.SortKeys or {})[((global("GameState") or {}).RunHistoryGameStatsSortMode) or 1]
    local reverse = (screen.SortInReverse or {})[sort_key]
    local traits = global("TraitData") or {}
    local free = ((global("ScreenData") or {}).WeaponUpgradeScreen or {}).FreeUnlocks or {}
    local list = {}
    for name, stat in pairs(stats) do
        local display, aspect_name, weapon_of = name, nil, nil
        local trait = traits[name]
        if type(trait) == "table" and trait.Slot == "Aspect" then
            -- Sorted as the game labels it: a base aspect by its weapon.
            for weapon, aspect in pairs(free) do
                if aspect == name then
                    display = weapon
                end
            end
            aspect_name = trait.CustomName or name
            display = display ~= name and display or aspect_name
            weapon_of = trait.RequiredWeapon
        end
        local value = stat[sort_key]
        if value ~= nil and reverse then
            value = -value
        end
        local lookup = global("GetDisplayName")
        list[#list + 1] = { name = name, display = display, aspect = aspect_name, weapon = weapon_of, stat = stat,
            Value = value,
            DisplayName = lookup and lookup({ Text = display }) or display }
    end
    local sort = global("GameStatsScreenSort")
    table.sort(list, sort or function(a, b)
        return a.DisplayName < b.DisplayName
    end)
    return list, best
end

local function time_of(value)
    local timer = global("GetTimerString")
    return timer and timer(value, 2) or tostring(value)
end

local function row_item(row, best)
    local lines = {}
    for _, column in ipairs(COLUMNS) do
        local value = row.stat[column.key]
        if value ~= nil then
            local shown = message.raw(column.time and time_of(value) or tostring(value))
            local label = message.game(column.label)
            local text = label:resolve():find(":$") and message.join("words", label, shown)
                or message.t("history.field", { name = label, value = shown })
            lines[#lines + 1] = message.join("list", text, best[column.key] == value and message.t("stats.record") or nil)
        end
    end
    -- An aspect is read as its weapon, then the aspect (decision, player):
    -- the game labels a base aspect with the weapon's name alone.
    local name = message.game(row.display)
    if row.aspect then
        name = message.join("list", row.weapon and message.game(row.weapon) or nil, message.game(row.aspect))
    end
    return { name = name, lines = lines, notes = {} }
end

-- The column the rows are sorted by.
local function sorted_by(screen)
    local key = (screen.SortKeys or {})[((global("GameState") or {}).RunHistoryGameStatsSortMode) or 1]
    for _, column in ipairs(COLUMNS) do
        if column.key == key then
            -- The record labels end in a colon.
            local label = message.game(column.label):resolve():gsub(":$", "")
            return message.t("stats.sorted_by", { name = message.raw(label) })
        end
    end
    return nil
end

-- Says the new order whenever the sort changes, however it changed (the
-- Sort button, the game's own key for it, a column header).
function adapter.watch(screen, name)
    local instance = game.instance_key(name, screen)
    local mode = (global("GameState") or {}).RunHistoryGameStatsSortMode
    if heard == nil or heard.instance ~= instance then
        heard = { instance = instance, mode = mode }
        return
    end
    if heard.mode ~= mode then
        heard.mode = mode
        local order = sorted_by(screen)
        if order then
            speech.say(order, { interrupt = true })
        end
    end
end

local SKIP = { ScrollUp = true, ScrollDown = true, ScrollLeft = true, ScrollRight = true, ChangeSortMode = true }

local function skip_button(key, component)
    return SKIP[key] or component.CategoryIndex ~= nil or component.SortModeIndex ~= nil
end

function adapter.build(screen, b, name)
    local list, best = rows(screen)
    for _, row in ipairs(list) do
        b:add("row:" .. row.name, info.control(row_item(row, best), { ref = "row:" .. row.name, land_group = "rows" }))
    end
    local sort = (screen.Components or {}).ChangeSortMode
    if type(sort) == "table" and game.pressable(sort) then
        local fields = game.bind(name, "ChangeSortMode", { hover = false })
        fields.label = game.label(sort)
        -- Not a live part: the watch says a change of order.
        fields.description = function()
            local live = game.screen(name)
            return live and sorted_by(live) or nil
        end
        b:add("sort", controls.button(fields))
    end
    for _, button in ipairs(fallback.buttons(screen, name, { hover = false, skip = skip_button })) do
        b:add(button.key, button.control)
    end
end

return adapter
