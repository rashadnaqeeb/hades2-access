-- The keepsake display case (ScreenData.KeepsakeRack, OpenKeepsakeRackScreen):
-- choosing the keepsake to carry, at the Crossroads and before a run's
-- first room.
--
-- The keepsakes are a grid of screen.RowMax a row, in screen.ItemOrder:
-- Components["UpgradeToggle<i>"], each with Data (Gift, the trait's name;
-- Unlocked; New, a star until first hovered) and TraitData. An unlocked
-- one carries its description as a silent tooltip, with any warnings as
-- further silent tooltips (it would end a Fated run, an extra life it
-- would not add, an ending that bars it); they are its notes. A locked one
-- shows only a blank icon, read as the game's empty slot text.
--
-- Hovering one (MouseOverKeepsake, KeepsakeScreenShowInfo) fills the info
-- panel (InfoBoxName, InfoBoxRarity, InfoBoxDescription, the stat line
-- pair, InfoBoxFlavor: the giver's signoff) and LevelProgress (encounters
-- to the next rank, blank at the top rank), and records the keepsake as
-- screen.OpenedToButtonKey. The item is read from the panel while it shows
-- this keepsake, else from the button.
--
-- Pressing one (HandleUpgradeToggle) equips it, GameState.LastAwardTrait;
-- a keepsake already swapped away this run is Blocked and refuses.
-- Prioritizing (KeepsakeScreenSaveFirst, GameState.SaveFirstKeepsakeName)
-- has only the game's ItemPin control (Triangle; on the keyboard the
-- player maps it, as the mod keeps the mouse from the game), acting on the
-- keepsake hovered last: its button is left out, as reaching it below the
-- grid would hover other keepsakes on the way. Close keeps the game's
-- cursor where it is.

local fallback = require("mod.ui.screens.fallback")
local game = require("mod.ui.game")
local info = require("mod.ui.info")
local message = require("core.message")
local textboxes = require("mod.textboxes")

local adapter = { name = "KeepsakeRack" }

local function state()
    local value = rawget(_G, "GameState")
    return type(value) == "table" and value or {}
end

function adapter.title()
    return message.game("AwardMenu_Title")
end

local function shown(screen, key)
    local component = (screen.Components or {})[key]
    local box = type(component) == "table" and textboxes.shown(component.Id)
    return box and textboxes.message(box) or nil, box
end

-- The button's silent tooltips: its description box, and the rest as notes.
local function tooltips(button)
    local description, notes = nil, {}
    for _, box in ipairs(textboxes.boxes(button.Id)) do
        if box.hidden and not box.faded and type(box.text) == "string" then
            if not description and box.description then
                description = box
            else
                notes[#notes + 1] = textboxes.message(box)
            end
        end
    end
    return description, notes
end

-- Fills the item from the info panel, when it shows this keepsake.
local function from_panel(screen, button, item)
    if screen.OpenedToButtonKey ~= button.ButtonKey then
        return
    end
    local name = shown(screen, "InfoBoxName")
    local description, box = shown(screen, "InfoBoxDescription")
    if not name or not description then
        return
    end
    item.name, item.description = name, description
    if box.value ~= nil then
        item.data = { [box.key or "TooltipData"] = box.value }
    end
    item.rarity = shown(screen, "InfoBoxRarity")
    local _, left = shown(screen, "InfoBoxStatLineLeft")
    local _, right = shown(screen, "InfoBoxStatLineRight")
    if left and right then
        item.lines[#item.lines + 1] = textboxes.stat_line(left, right)
    end
    item.lines[#item.lines + 1] = shown(screen, "LevelProgress")
    item.flavor = shown(screen, "InfoBoxFlavor")
end

local function keepsake_state(button)
    local gift = button.Data.Gift
    local game_state = state()
    return message.join("list",
        game_state.LastAwardTrait == gift and message.t("state.equipped") or nil,
        game_state.SaveFirstKeepsakeName == gift and message.t("state.prioritized") or nil,
        button.Data.New and message.t("state.new") or nil)
end

local function keepsake_item(name, key)
    local button, screen = game.component(name, key)
    if not button or type(button.Data) ~= "table" then
        return nil
    end
    if not button.Data.Unlocked then
        return {
            name = message.game("UnknownAward"),
            description = message.game("UnknownAward", { description = true }),
            lines = {},
            notes = {},
        }
    end
    local description, notes = tooltips(button)
    local item = {
        name = game.label(button),
        description = description and textboxes.message(description),
        data = description and description.value ~= nil and { [description.key or "TooltipData"] = description.value },
        state = keepsake_state(button),
        disabled = button.Blocked and message.t("state.locked") or nil,
        lines = {},
        notes = notes,
    }
    from_panel(screen, button, item)
    return item
end

local function keepsake_control(name, key)
    local fields = game.bind(name, key, { land_group = "keepsakes" })
    fields.feedback = function()
        local button = game.component(name, key)
        if not button or type(button.Data) ~= "table" or not button.Data.Unlocked then
            return nil
        end
        return message.join("list", button.Blocked and message.t("state.locked") or nil, keepsake_state(button))
    end
    return info.control(function()
        return keepsake_item(name, key)
    end, fields)
end

local function skip_button(key)
    return key == "SaveFirstButton" or (type(key) == "string" and key:find("^UpgradeToggle%d+$") ~= nil)
end

function adapter.build(screen, b, name)
    local per_row = type(screen.RowMax) == "number" and screen.RowMax or 11
    local equipped = state().LastAwardTrait
    local grid, start = {}, nil
    for index = 1, #(screen.ItemOrder or {}) do
        local key = "UpgradeToggle" .. index
        local button = (screen.Components or {})[key]
        if type(button) == "table" and type(button.Data) == "table" then
            local row = math.floor((index - 1) / per_row) + 1
            for missing = #grid + 1, row do
                grid[missing] = {}
            end
            table.insert(grid[row], { key = key, control = keepsake_control(name, key) })
            if button.Data.Gift == equipped then
                start = key
            end
        end
    end
    b:grid("keepsakes", grid)
    for _, entry in ipairs(fallback.buttons(screen, name, { hover = false, skip = skip_button })) do
        b:add(entry.key, entry.control)
    end
    if start then
        b:start(start)
    end
end

return adapter
