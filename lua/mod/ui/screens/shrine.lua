-- The Oath of the Unseen (ScreenData.Shrine, OpenShrineScreen): the vows
-- that raise the Fear of a night.
--
-- The vows are Components["ItemButton<i>"] up to screen.NumItems, each with
-- Data (MetaUpgradeData: Name, Ranks, each rank's Points of Fear); the rank
-- taken is GameState.ShrineUpgrades[name], the most GetShrineUpgradeMaxRank.
-- The game lays them out four a row; here each is a row of a table: the
-- vow (name, rank, description), an increase button saying the Fear the
-- next rank adds and what the vow would then do, and a decrease button
-- saying the Fear the current rank takes away and what the vow would do. The game raises the vow the cursor is on when it is pressed
-- (ShrineScreenRankUp) and lowers it with its RankDown control
-- (ShrineScreenRankDown, which no key is bound to by default): both act on
-- screen.SelectedItem, so each button hovers its vow before pressing.
--
-- Hovering a vow (ShrineScreenMouseOverItem) fills the info panel
-- (InfoBoxName, InfoBoxDescription, the stat line pair, InfoBoxFlavor);
-- a vow is read from it while it is the selected one, else from its
-- silent tooltip. Below the table: the Fear in use (ActiveShrinePoints),
-- the game's note on it (ThermometerText), the Testaments (a Guardian to
-- defeat with a weapon at some Fear: BountyAvailable<n>, active when both
-- are met, screen.ActiveBounty), the Night's Champion goals, then reset,
-- info and close.

local controls = require("core.graph.controls")
local fallback = require("mod.ui.screens.fallback")
local game = require("mod.ui.game")
local gametext = require("mod.gametext")
local info = require("mod.ui.info")
local message = require("core.message")
local textboxes = require("mod.textboxes")

local adapter = { name = "Shrine" }

local function global(name)
    return rawget(_G, name)
end

local function rank_of(data)
    local ranks = (global("GameState") or {}).ShrineUpgrades
    return type(ranks) == "table" and ranks[data.Name] or 0
end

local function max_rank(data)
    local max = global("GetShrineUpgradeMaxRank")
    return max and max(data) or #(data.Ranks or {})
end

-- The Fear a rank adds, or nil.
local function points(data, rank)
    local entry = (data.Ranks or {})[rank]
    return type(entry) == "table" and entry.Points or nil
end

local function shown(screen, key)
    local component = (screen.Components or {})[key]
    if type(component) ~= "table" or not game.visible(component) then
        return nil
    end
    local box = textboxes.shown(component.Id)
    return box and textboxes.message(box) or nil, box
end

local function fear_total(screen)
    return (shown(screen, "ActiveShrinePoints"))
end

function adapter.title(screen)
    return fear_total(screen)
end

local function vow_rank(data)
    return message.t("oath.rank", { n = rank_of(data), max = max_rank(data) })
end

local function vow_item(name, key)
    local button, screen = game.component(name, key)
    if not button or type(button.Data) ~= "table" then
        return nil
    end
    local data = button.Data
    local item = { name = message.game(data.Name), value = vow_rank(data), lines = {}, notes = {} }
    local description, box = nil, nil
    if screen.SelectedItem == button then
        description, box = shown(screen, "InfoBoxDescription")
    end
    if description then
        item.description = description
        local _, left = shown(screen, "InfoBoxStatLineLeft")
        local _, right = shown(screen, "InfoBoxStatLineRight")
        if left and right then
            item.lines[#item.lines + 1] = textboxes.stat_line(left, right)
        end
        item.flavor = shown(screen, "InfoBoxFlavor")
    else
        for _, tooltip in ipairs(textboxes.boxes(button.Id)) do
            if tooltip.hidden and tooltip.description and not tooltip.faded and not box then
                box = tooltip
                item.description = textboxes.message(tooltip)
            end
        end
    end
    if box and box.value ~= nil then
        item.data = { [box.key or "TooltipData"] = box.value }
    end
    return item
end

-- A copy of the vow as it would be at a rank, worked out as the game's
-- ShrineUpgradeExtractValues does for the rank taken (the game's own table
-- is left alone).
local function at_rank(data, rank)
    local copy = {}
    for field, value in pairs(data) do
        copy[field] = value
    end
    local entry = (data.Ranks or {})[rank]
    copy.ChangeValue = rank >= 1 and type(entry) == "table" and entry.ChangeValue or data.InactiveChangeValue
    local process = global("ProcessSimpleExtractValues")
    if process then
        process(copy)
    end
    if rank == 0 and data.InactiveDisplayValue ~= nil then
        copy.DisplayValue = data.InactiveDisplayValue
    end
    return copy
end

-- The vow's description at a rank. Its text reads its values from the
-- vow's entry in MetaUpgradeData, so the copy stands in for it there.
local function description_at(data, rank)
    local copy = at_rank(data, rank)
    local text = data.Name
    local plural = global("GetPluralizedForm")
    if data.UsePluralizedForm and plural and type(copy.ChangeValue) == "number" then
        text = plural(text, copy.ChangeValue)
    end
    return message.game(text, { description = true,
        data = { TooltipData = copy, MetaUpgradeData = { [data.Name] = copy } } })
end

-- What a change did: the vow's rank and the Fear in use.
local function changed(name, key)
    local button, screen = game.component(name, key)
    if not button then
        return nil
    end
    return message.join("list", vow_rank(button.Data), fear_total(screen))
end

-- A button changing the vow at `key`: hovers the vow on landing, as the
-- game's own buttons act on the vow the cursor is on, and presses `press`
-- (a component key, or the vow itself when nil).
local function change_control(name, key, label, fear, limit, press, step)
    -- Its own ref: the vow's id names the vow's control.
    local fields = game.bind(name, key, { press = false, ref = key .. (press and ":down" or ":up") })
    fields.label = label
    fields.value = function()
        local button = game.component(name, key)
        return button and fear(button.Data) or nil
    end
    fields.disabled = function()
        local button = game.component(name, key)
        return button and limit(button.Data) or nil
    end
    -- The vow as this button would leave it.
    fields.description = function()
        local button = game.component(name, key)
        if not button or limit(button.Data) then
            return nil
        end
        return description_at(button.Data, rank_of(button.Data) + step)
    end
    fields.activate = function()
        local button, screen = game.component(name, key)
        if not button then
            return
        end
        game.hover(name, button)
        local target = press and (screen.Components or {})[press] or button
        game.press(screen, target)
    end
    fields.feedback = function()
        return changed(name, key)
    end
    return controls.button(fields)
end

local function increase_fear(data)
    local rank = rank_of(data)
    local add = rank < max_rank(data) and points(data, rank + 1)
    return add and message.t("oath.fear_up", { n = add }) or nil
end

local function decrease_fear(data)
    local take = points(data, rank_of(data))
    return take and message.t("oath.fear_down", { n = take }) or nil
end

local function at_max(data)
    return rank_of(data) >= max_rank(data) and message.t("oath.maxed") or nil
end

local function at_min(data)
    return rank_of(data) <= 0 and message.game("ShrineLevel0") or nil
end

-- The name of the Guardian a Testament is fought against.
local function guardian(bounty)
    local encounters = type(bounty.Encounters) == "table" and bounty.Encounters or {}
    local encounter = (global("EncounterData") or {})[encounters[1]]
    local enemy = type(encounter) == "table" and encounter.WipeEnemiesOnKill or nil
    if type(enemy) == "string" and gametext.has(enemy) then
        return message.game(enemy)
    end
    return nil
end

local function testament_lines(screen)
    local lines = {}
    for n = 1, 99 do
        local item = (screen.Components or {})["BountyAvailable" .. n .. "ShrinePoints"]
        if type(item) ~= "table" then
            break
        end
        local bounty = type(item.BountyData) == "table" and item.BountyData or {}
        lines[#lines + 1] = message.join("list",
            type(item.WeaponName) == "string" and message.game(item.WeaponName) or nil,
            guardian(bounty),
            (shown(screen, "BountyAvailable" .. n .. "ShrinePoints")),
            screen.ActiveBounty ~= nil and screen.ActiveBounty == bounty.Name and message.t("state.active") or nil)
    end
    return lines
end

local INFO_KEYS = { "ActiveShrinePoints", "ThermometerText", "BountyHeader" }
local CHAMPION_KEYS = { "SkellyHeader", "SkellyHeader_Complete", "SkellyQuestUnderworld", "SkellyQuestSurface" }

local function add_line(b, key, text)
    b:add(key, controls.make("text", { label = text, land_group = "info" }))
end

local function skip_button(key)
    return key == "RankUp" or key == "RankDown" or (type(key) == "string" and key:find("^ItemButton") ~= nil)
end

function adapter.build(screen, b, name)
    local rows = {}
    for index = 1, type(screen.NumItems) == "number" and screen.NumItems or 0 do
        local key = "ItemButton" .. index
        local button = (screen.Components or {})[key]
        if type(button) == "table" and type(button.Data) == "table" then
            local vow = game.bind(name, key, { land_group = "vows" })
            rows[#rows + 1] = {
                { key = key, control = info.control(function()
                    return vow_item(name, key)
                end, vow) },
                { key = key .. ":up", control = change_control(name, key, message.t("oath.increase"), increase_fear,
                    at_max, nil, 1) },
                { key = key .. ":down", control = change_control(name, key, message.t("oath.decrease"), decrease_fear,
                    at_min, "RankDown", -1) },
            }
        end
    end
    b:grid("vows", rows)
    for _, key in ipairs(INFO_KEYS) do
        local text = shown(screen, key)
        if text then
            add_line(b, key, text)
        end
    end
    for n, line in ipairs(testament_lines(screen)) do
        add_line(b, "testament" .. n, line)
    end
    for _, key in ipairs(CHAMPION_KEYS) do
        local text = shown(screen, key)
        if text then
            add_line(b, key, text)
        end
    end
    for _, entry in ipairs(fallback.buttons(screen, name, { hover = false, skip = skip_button })) do
        b:add(entry.key, entry.control)
    end
end

return adapter
