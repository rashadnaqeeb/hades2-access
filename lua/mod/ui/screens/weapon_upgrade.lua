-- A weapon's aspects (ScreenData.WeaponUpgradeScreen, OpenWeaponUpgradeScreen),
-- opened by taking up a weapon at the Crossroads: choosing the aspect it
-- is wielded with.
--
-- Each unlocked aspect, in screen.DisplayOrder, is a
-- Components["PurchaseButton<i>"] with WeaponName and TraitData; locked
-- aspects are not drawn. Its panel is drawn beside it as components of
-- their own, always shown: InfoBoxName<i>, InfoBoxRarity<i> (the rank,
-- blank at rank I), InfoBoxDescription<i>, the stat line pair and
-- InfoBoxFlavor<i>; an aspect is read from them. The equipped one is
-- GameState.LastWeaponUpgradeName[weapon] (the game marks it with an icon,
-- by HeroHasTrait, which agrees). Pressing an aspect
-- (HandleWeaponUpgradeSelection) equips it; pressing the equipped one does
-- nothing. The game's cursor starts on the equipped aspect.
--
-- Below the aspects, the weapon's records: <Record>Label and
-- <Record>Value, the value left blank when there is none. Then Exit. The
-- Choose button is a hint shown while an unequipped aspect is hovered,
-- with no press of its own, so it is left out.

local controls = require("core.graph.controls")
local fallback = require("mod.ui.screens.fallback")
local game = require("mod.ui.game")
local info = require("mod.ui.info")
local message = require("core.message")
local textboxes = require("mod.textboxes")

local adapter = { name = "WeaponUpgradeScreen" }

local MAX_ASPECTS = 5

-- The records in the order the screen lays them out.
local RECORDS = { "Kills", "Clears", "UnderworldClearTimeRecord", "UnderworldShrinePointRecord",
    "SurfaceClearTimeRecord", "SurfaceShrinePointRecord" }

local function shown(screen, key)
    local component = (screen.Components or {})[key]
    local box = type(component) == "table" and textboxes.shown(component.Id)
    if not box then
        return nil
    end
    local msg = textboxes.message(box)
    if msg:resolve() == "" then
        return nil
    end
    return msg, box
end

function adapter.title(screen)
    return message.join("list", (shown(screen, "TitleText")), (shown(screen, "TitleFlavorText")))
end

local function equipped(button)
    local last = ((rawget(_G, "GameState") or {}).LastWeaponUpgradeName or {})[button.WeaponName]
    return type(button.TraitData) == "table" and last == button.TraitData.Name
end

local function aspect_item(name, index)
    local button, screen = game.component(name, "PurchaseButton" .. index)
    if not button then
        return nil
    end
    local description, box = shown(screen, "InfoBoxDescription" .. index)
    local item = {
        name = shown(screen, "InfoBoxName" .. index) or game.label(button),
        rarity = shown(screen, "InfoBoxRarity" .. index),
        state = function()
            return equipped(button) and message.t("state.equipped") or nil
        end,
        description = description,
        data = box and box.value ~= nil and { [box.key or "TooltipData"] = box.value } or nil,
        lines = {},
        notes = {},
        flavor = shown(screen, "InfoBoxFlavor" .. index),
    }
    local parts = screen.Components
    local left = parts["InfoBoxStatLineLeft" .. index]
    local right = parts["InfoBoxStatLineRight" .. index]
    local left_box = type(left) == "table" and textboxes.shown(left.Id)
    local right_box = type(right) == "table" and textboxes.shown(right.Id)
    if left_box and right_box then
        item.lines[1] = textboxes.stat_line(left_box, right_box)
    end
    return item
end

local function aspect_control(name, index)
    local key = "PurchaseButton" .. index
    local fields = game.bind(name, key, { land_group = "aspects" })
    fields.feedback = function()
        local button = game.component(name, key)
        return button and equipped(button) and message.t("state.equipped") or nil
    end
    return info.control(function()
        return aspect_item(name, index)
    end, fields)
end

local function skip_button(key)
    return type(key) == "string" and key:find("^PurchaseButton%d+$") ~= nil
end

function adapter.build(screen, b, name)
    local parts = screen.Components or {}
    local start = nil
    -- At most one a slot of DisplayOrder, as UpdateWeaponUpgradeButtons counts.
    for index = 1, MAX_ASPECTS do
        local button = parts["PurchaseButton" .. index]
        if type(button) == "table" and type(button.TraitData) == "table" then
            b:add("PurchaseButton" .. index, aspect_control(name, index))
            if equipped(button) then
                start = "PurchaseButton" .. index
            end
        end
    end
    for _, record in ipairs(RECORDS) do
        local label = shown(screen, record .. "Label")
        local value = shown(screen, record .. "Value")
        if label and value then
            b:row(nil, { positions = false })
            b:add(record, controls.line(message.join("words", label, value)))
            b:end_row()
        end
    end
    for _, entry in ipairs(fallback.buttons(screen, name, { hover = false, skip = skip_button })) do
        b:add(entry.key, entry.control)
    end
    if start then
        b:start(start)
    end
end

return adapter
