-- The Learned Sage's record of past nights (ScreenData.RunHistory,
-- OpenRunHistoryScreen).
--
-- The nights are GameState.RunHistory and the night under way (CurrentRun,
-- the last, screen.NumItems), newest first; the game makes buttons only for
-- the page shown (RunHistoryUpdateVisibility, ItemsPerPage from
-- ScrollOffset, counted from the newest), Components["RunButton<i>"].
-- Landing on a night turns the page to it and hovers it
-- (RunHistoryMouseOverRun), which selects it (screen.RunIndex) and fills
-- the details (ShowRunHistory): result, subtitle (the night's victory
-- message, its Chaos Trial, or a Dream Dive's regions), time, God Mode,
-- "Lost in Time..." for an erased night, and up to six labelled lines
-- (weapon or aspect, familiar, keepsakes). A night reads its name ("Night
-- 127", after its route's picture: Underworld, Surface, Chaos Trial, Dream
-- Dive), its result, worked out as ShowRunHistory does so every night has
-- it, and, once selected, the details as shown, with who slew Melinoë: the
-- game shows only a portrait (KilledByCard), named here as it picks it.
--
-- Decision (player): the nights are one list; pressing one opens that
-- night's view, its boons, Arcana and vows as tabs (mod.ui.tabs, the game's
-- RunHistoryScreenSelectCategory, Next and PrevCategory; the game locks the
-- ones a night lacks and may change tab when a night is selected), each
-- with the count shown beside it (boons, Grasp, Fear), and Escape,
-- Backspace or the controller's right face button go back to the list on
-- the same night. A tab's items are the components made in screen.IconIds
-- with MouseOverRunHistoryItem, which shows only a name. A boon adds its
-- rarity (its frame; the aspect, hex, Path of Stars and hammer frames say
-- nothing), a vow its rank.

local fallback = require("mod.ui.screens.fallback")
local game = require("mod.ui.game")
local info = require("mod.ui.info")
local message = require("core.message")
local tabs = require("mod.ui.tabs")
local textboxes = require("mod.textboxes")

local adapter = { name = "RunHistory" }

local function global(name)
    return rawget(_G, name)
end

local switching = tabs.switching(adapter.name,
    { "RunHistoryScreenSelectCategory", "RunHistoryScreenNextCategory", "RunHistoryScreenPrevCategory" })
adapter.ready = switching.ready

local viewing = nil -- { instance, run } while a night's view is open

function adapter.load(host)
    switching.load(host)
    viewing = nil
end

local function view_of(screen)
    local instance = game.instance_key(adapter.name, screen)
    if viewing and viewing.instance == instance and viewing.run == screen.RunIndex then
        return viewing
    end
    return nil
end

function adapter.view(screen)
    return view_of(screen) ~= nil
end

function adapter.back()
    viewing = nil
end

local function run_at(index)
    local history = (global("GameState") or {}).RunHistory or {}
    return history[index] or global("CurrentRun")
end

local function call(name, ...)
    local fn = global(name)
    return fn ~= nil and fn(...) or nil
end

function adapter.title()
    return message.game("RunHistoryScreen_Title")
end

-- The count the game shows beside a tab.
local COUNTS = {
    TraitTray_Category_Traits = function(screen)
        return message.raw(tostring(#(screen.SortedTraits or {})))
    end,
    TraitTray_Category_MetaUpgrades = function(_, run)
        return message.t("arcana.grasp", { n = run.MetaUpgradeCostCache or 0 })
    end,
    TraitTray_Category_ShrineUpgrades = function(_, run)
        return message.t("state.price", { n = run.ShrinePointsCache or 0, resource = message.game("ShrinePoints") })
    end,
}

-- The tab shown, while a night's view is open: a fresh place for each night.
function adapter.tab(screen)
    if not view_of(screen) then
        return nil
    end
    local tab = tabs.tab(screen)
    if tab then
        tab.key = tab.key .. "@" .. tostring(screen.RunIndex)
    end
    local run = screen.RunIndex and run_at(screen.RunIndex)
    local category = (screen.ItemCategories or {})[screen.ActiveCategoryIndex]
    local count = tab and run and type(category) == "table" and COUNTS[category.Name]
    if count then
        tab.label = message.join("list", tab.label, count(screen, run))
    end
    return tab
end

local ROUTES = {
    { test = "WasDreamRun", name = "RunHistoryScreen_RouteDream" },
    { test = "WasBountyRun", name = "RunHistoryScreen_RouteBounty" },
    { test = "WasSurfaceRun", name = "RunHistoryScreen_RouteN" },
    { test = "WasUnderworldRun", name = "RunHistoryScreen_RouteF" },
}

local function run_name(index, run)
    local route = "MysteryResource"
    for _, entry in ipairs(ROUTES) do
        if call(entry.test, run) then
            route = entry.name
            break
        end
    end
    return message.game("RunHistoryScreen_RunName", { data = { TempTextData = { RunNum = index, RouteName = route } } })
end

-- A night's result, as ShowRunHistory works it out.
local function result(run)
    local results = global("RunResultData") or {}
    if run.RunResult ~= nil and run.RunResult == results.BountySuccess then
        return message.game("RunHistoryScreenResult_BountyCleared")
    elseif run.RunResult ~= nil and run.RunResult == results.BountyFail then
        return message.game("RunHistoryScreenResult_BountyFailed")
    elseif call("WasRunSuccess", run) then
        return message.game("RunHistoryScreen_Cleared")
    end
    local room = (global("RoomData") or {})[run.EndingRoomName]
    if type(room) == "table" then
        local text = call("WasDreamRun", run) and room.DreamResultText or room.ResultText
        return text and message.game(text) or nil
    end
    return message.game("RunHistoryScreenResult_UnknownFail")
end

local function contains(list, value)
    for _, item in ipairs(type(list) == "table" and list or {}) do
        if item == value then
            return true
        end
    end
    return false
end

-- Who slew Melinoë, named as ShowRunHistory picks the portrait it shows.
local function killed_by(run)
    if call("WasRunSuccess", run) or run.KilledByName == nil then
        return nil
    end
    local name = run.KilledByName
    local enemy = (global("EnemyData") or {})[name]
    if type(enemy) == "table" and enemy.RunHistoryPortrait == nil then
        if enemy.RunHistoryKilledByName ~= nil then
            name = enemy.RunHistoryKilledByName
        elseif contains(enemy.InheritFrom, "Shadow") or contains(enemy.InheritFrom, "Elite") then
            for _, parent in ipairs(enemy.InheritFrom) do
                if parent ~= "Shadow" and parent ~= "Elite" then
                    name = parent
                    break
                end
            end
        elseif enemy.GenusName ~= nil then
            name = enemy.GenusName
        end
    end
    return message.t("history.killed_by", { name = message.game(name) })
end

-- The text a component shows, while it is shown.
local function shown(screen, key)
    local component = (screen.Components or {})[key]
    if type(component) ~= "table" or not game.visible(component) then
        return nil
    end
    local box = textboxes.shown(component.Id)
    return box and textboxes.message(box) or nil
end

-- The selected night's details, as the screen shows them.
local function details(screen, run)
    local lines = {}
    local function add(line)
        if line then
            lines[#lines + 1] = line
        end
    end
    add(shown(screen, "SubtitleResultText") or shown(screen, "DreamRunSubtitleResultText"))
    add(killed_by(run))
    local time = shown(screen, "TimeText")
    add(time and message.t("history.time", { time = time }) or nil)
    add(shown(screen, "EasyModeLabel"))
    add(shown(screen, "RunErasedText"))
    -- Labelled lines; keepsakes after the first carry no label of their
    -- own and join the first's line.
    local fields = {}
    for i = 1, type(screen.MaxVisibleRunDataEntries) == "number" and screen.MaxVisibleRunDataEntries or 6 do
        local title = shown(screen, "RunDataTitle" .. i)
        local value = shown(screen, "RunDataValue" .. i)
        if value then
            if title or #fields == 0 then
                fields[#fields + 1] = { title = title, values = { value } }
            else
                local values = fields[#fields].values
                values[#values + 1] = value
            end
        end
    end
    for _, field in ipairs(fields) do
        local value = message.join("list", table.unpack(field.values))
        add(field.title and message.t("history.field", { name = field.title, value = value }) or value)
    end
    return lines
end

local function run_item(name, index)
    local run = run_at(index)
    if type(run) ~= "table" then
        return nil
    end
    local item = { name = run_name(index, run), value = result(run), lines = {}, notes = {} }
    local screen = game.screen(name)
    if screen and screen.RunIndex == index then
        item.lines = details(screen, run)
    end
    return item
end

-- Lands on a night, turning the page to it first.
local function land_run(name, index)
    local screen = game.screen(name)
    if not screen then
        return
    end
    local per_page = type(screen.ItemsPerPage) == "number" and screen.ItemsPerPage or 14
    local offset = math.floor((screen.NumItems - index) / per_page) * per_page
    local update = global("RunHistoryUpdateVisibility")
    if offset ~= screen.ScrollOffset and update then
        screen.ScrollOffset = offset
        update(screen)
    end
    game.hover(name, (screen.Components or {})[(screen.ButtonName or "RunButton") .. index])
end

-- Trait slots whose frame is not a rarity.
local NO_RARITY = { Spell = true, Aspect = true, Familiar = true, Keepsake = true, Weapon = true }

local function tab_item(name, find)
    local button, screen = game.component(name, find)
    local data = button and button.Data
    if type(data) ~= "table" then
        return nil
    end
    local item = { name = message.game(data.Name), lines = {}, notes = {} }
    local run = run_at(screen.RunIndex)
    local rank = type(run) == "table" and (run.ShrineUpgradesCache or {})[data.Name]
    if rank and (global("MetaUpgradeData") or {})[data.Name] == data then
        item.value = message.t("history.rank", { n = rank })
    elseif (global("TraitData") or {})[data.Name] == data and not data.IsTalent and not data.IsHammerTrait
        and not NO_RARITY[data.Slot] then
        local rarity = call("GetBoonRarityFromData", data)
        item.rarity = rarity and message.game("Boon_" .. rarity) or nil
    end
    return item
end

-- The tab's items, in the order the game made them.
local function tab_items(screen)
    local by_id = {}
    for _, component in pairs(screen.Components or {}) do
        if type(component) == "table" and component.Id and component.OnMouseOverFunctionName == "MouseOverRunHistoryItem" then
            by_id[component.Id] = component
        end
    end
    local list = {}
    for _, id in ipairs(screen.IconIds or {}) do
        if by_id[id] then
            list[#list + 1] = id
        end
    end
    return list
end

local SKIP = { ScrollUp = true, ScrollDown = true, ScrollLeft = true, ScrollRight = true }

local function skip_button(key, component)
    return SKIP[key] or component.CategoryIndex ~= nil or component.RunIndex ~= nil
end

-- Whether a night has a tab to show (an erased night has none).
local function has_tabs(screen)
    for _, category in ipairs(screen.ItemCategories or {}) do
        if type(category) == "table" and not category.Locked then
            return true
        end
    end
    return false
end

local function build_view(screen, b, name)
    for _, id in ipairs(tab_items(screen)) do
        local find = function(live)
            for _, component in pairs(live.Components or {}) do
                if type(component) == "table" and component.Id == id then
                    return component
                end
            end
            return nil
        end
        local fields = game.bind(name, find, { ref = "item" .. id, land_group = "items", press = false })
        b:add("item" .. id, info.control(function()
            return tab_item(name, find)
        end, fields))
    end
end

function adapter.build(screen, b, name)
    if view_of(screen) then
        build_view(screen, b, name)
        return
    end
    for index = type(screen.NumItems) == "number" and screen.NumItems or 0, 1, -1 do
        local fields = { ref = "run" .. index, land_group = "nights" }
        fields.land = function()
            land_run(name, index)
        end
        -- Pressing a night opens its view, once the game has selected it.
        fields.activate = function()
            local live = game.screen(name)
            if live and live.RunIndex == index and has_tabs(live) then
                viewing = { instance = game.instance_key(name, live), run = index }
            end
        end
        b:add("run" .. index, info.control(function()
            return run_item(name, index)
        end, fields))
    end
    for _, button in ipairs(fallback.buttons(screen, name, { hover = false, skip = skip_button })) do
        b:add(button.key, button.control)
    end
    if screen.RunIndex then
        b:start("run" .. screen.RunIndex)
    end
end

return adapter
