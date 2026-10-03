-- The hex choice (ScreenData.SpellScreen, OpenSpellScreen): Selene's offer
-- of up to three hexes.
--
-- Each hex is a PurchaseButton<i> drawn as boon choice draws a boon
-- (CreateSpellButtons), except that its name is on a component of its own
-- (PurchaseButtonTitle<i>). Its silent tooltips (the Path of Stars points
-- the moon icon brings, a Fated List item, a duo star its tree may hold)
-- are spoken with it. The list and the buttons beside it (boon tray, boon
-- list) are boon choice's.

local message = require("core.message")
local textboxes = require("mod.textboxes")
local trait = require("mod.ui.trait")
local upgrade_choice = require("mod.ui.screens.upgrade_choice")

local adapter = { name = "SpellScreen" }

adapter.title = upgrade_choice.title

local function hex_item(_, button)
    local name = nil
    if button.TitleId and #textboxes.lines(button.TitleId).visible > 0 then
        name = textboxes.text(button.TitleId)
    end
    local data = (rawget(_G, "TraitData") or {})[button.TraitName]
    local item = trait.item(textboxes.boxes(button.Id), { name = name, data = data })
    upgrade_choice.notes_as_state(item)
    item.name = item.name or message.game(tostring(button.TraitName or "?"))
    return item
end

function adapter.build(screen, b, name)
    upgrade_choice.choices(screen, b, name, hex_item)
end

return adapter
