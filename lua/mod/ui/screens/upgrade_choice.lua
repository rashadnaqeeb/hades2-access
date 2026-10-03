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
    return message.join("list", text_of(screen, "TitleText"), text_of(screen, "FlavorText"))
end

-- The silent tooltips are short and matter to the choice (what it
-- replaces, a bonus it brings), so they are spoken with it rather than
-- kept apart.
function adapter.notes_as_state(item)
    if #item.notes > 0 then
        item.state = message.join("list", table.unpack(item.notes))
    end
    item.notes = nil
    return item
end

local function boon_item(screen, button)
    local item = trait.item(textboxes.boxes(button.Id), {
        data = button.Data,
        source = type(screen.Source) == "table" and screen.Source.Name or nil,
    })
    adapter.notes_as_state(item)
    local blocked = screen.BlockedIndexes
    for _, index in ipairs(type(blocked) == "table" and blocked or {}) do
        if index == button.Index then
            item.disabled = message.t("state.locked")
        end
    end
    item.name = item.name or message.raw(tostring(button.UpgradeName or "?"))
    return item
end

local function choice_buttons(screen)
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

-- The offered choices as a list, read by item_of(screen, button), with the
-- screen's other buttons a list to their right. Shared with the hex choice
-- (mod.ui.screens.spell_screen), which draws its buttons the same way.
function adapter.choices(screen, b, name, item_of)
    local choices, is_choice = {}, {}
    for _, entry in ipairs(choice_buttons(screen)) do
        is_choice[entry.key] = true
        choices[#choices + 1] = {
            key = entry.key,
            control = info.control(item_of(screen, entry.button), game.bind(name, entry.key, { land_group = "boons" })),
        }
    end
    -- Rarify acts on the boon the game's cursor is on, so landing on these
    -- leaves the cursor on the boon the player came from.
    local buttons = fallback.buttons(screen, name, {
        hover = false,
        skip = function(key)
            return is_choice[key]
        end,
    })
    b:columns("choice", { choices, buttons })
end

function adapter.build(screen, b, name)
    adapter.choices(screen, b, name, boon_item)
end

return adapter
