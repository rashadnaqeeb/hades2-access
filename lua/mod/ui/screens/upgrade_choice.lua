-- Boon choice (ScreenData.UpgradeChoice, opened by OpenUpgradeChoiceMenu).
--
-- Each offered boon is a PurchaseButton<i> whose text the game drew as
-- text boxes on the button (CreateUpgradeChoiceButton), read by mod.ui.trait
-- with the exact data the game gave the engine: a boon's bonus level is
-- rolled when the button is made, so it cannot be worked out again. Its
-- silent tooltips (will replace, needed for a pin, a Fated List item) are
-- spoken with it. The boons are a list, and the buttons
-- the screen shows (offerings, rarify, reroll, boon info) a second list to
-- their right. Rarify is shown only for a boon it can upgrade and acts on
-- the boon the game's cursor is on, so landing on these buttons leaves the
-- cursor on the boon the player came from.

local fallback = require("mod.ui.screens.fallback")
local game = require("mod.ui.game")
local info = require("mod.ui.info")
local message = require("core.message")
local textboxes = require("mod.textboxes")
local trait = require("mod.ui.trait")

local adapter = { name = "UpgradeChoice" }

local MAX_OPTIONS = 6

local function text_of(screen, key)
    local component = screen.Components[key]
    return component and textboxes.text(component.Id) or nil
end

function adapter.title(screen)
    return message.join(", ", text_of(screen, "TitleText"), text_of(screen, "FlavorText"))
end

local function boon_item(screen, button)
    local item = trait.item(textboxes.boxes(button.Id), {
        data = button.Data,
        source = type(screen.Source) == "table" and screen.Source.Name or nil,
    })
    -- The silent tooltips are short and matter to the choice (what it
    -- replaces), so they are spoken with the boon rather than kept apart.
    if #item.notes > 0 then
        item.state = message.join(", ", table.unpack(item.notes))
    end
    item.notes = nil
    local blocked = screen.BlockedIndexes
    for _, index in ipairs(type(blocked) == "table" and blocked or {}) do
        if index == button.Index then
            item.disabled = message.t("state.locked")
        end
    end
    item.name = item.name or message.raw(tostring(button.UpgradeName or "?"))
    return item
end

local function boon_buttons(screen)
    local buttons = {}
    for i = 1, MAX_OPTIONS do
        local key = "PurchaseButton" .. i
        local button = screen.Components[key]
        if type(button) == "table" and button.Id and button.OnPressedFunctionName then
            buttons[#buttons + 1] = { key = key, button = button }
        end
    end
    return buttons
end

function adapter.build(screen, b, name)
    local boons, buttons = {}, {}
    local is_boon = {}
    for _, entry in ipairs(boon_buttons(screen)) do
        is_boon[entry.key] = true
        local id = entry.button.Id
        local key = entry.key
        boons[#boons + 1] = { key = key, control = info.control(boon_item(screen, entry.button), {
            ref = id,
            land_group = "boons",
            land = function()
                local live = game.screen(name)
                game.hover(name, live and live.Components[key])
            end,
            activate = function()
                local live = game.screen(name)
                local button = live and live.Components[key]
                if button then
                    game.press(live, button)
                end
            end,
        }) }
    end
    -- Rarify acts on the boon the game's cursor is on, so landing on these
    -- leaves the cursor on the boon the player came from.
    for _, entry in ipairs(game.reading_order(screen, function(key, component)
        return not is_boon[key] and game.pressable(component)
    end)) do
        buttons[#buttons + 1] = {
            key = tostring(entry.key),
            control = fallback.button(name, entry.key, entry.component, { hover = false }),
        }
    end
    b:columns("choice", { boons, buttons })
end

return adapter
