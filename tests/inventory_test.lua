-- The inventory: each tab one list, items read from their data, the tracked
-- Forget-Me-Nots and the night's remarks newest first, with the moon phase
-- and rank below.

local ui = dofile("tests/ui.lua")
local setup, press, last_call = ui.setup, ui.press, ui.last_call

local function said(sim)
    return sim.spoken[#sim.spoken]
end

test("an item reads its count, details and flavor; the moon phase and rank follow the items", function()
    local sim = setup()
    ui.open_inventory(sim)
    sim.host.tick(0.016, 0)
    eq(table.concat(sim.spoken, " / "),
        "! Reagents, tab, 1 of 3 / Bones, 12, new, Trade for more. Found in Erebus, Found in Erebus, unknown, Old remains. 1 of 2")
    press(sim, "Down")
    eq(said(sim), "! Ashes, 0, Unlock Arcana. 2 of 2")
    press(sim, "Up")
    eq(said(sim), "! Bones, 12, Trade for more. Found in Erebus, Found in Erebus, unknown, Old remains. 1 of 2",
        "viewed now")
    press(sim, "Down")
    press(sim, "Down")
    eq(said(sim), "! moon phase: Waxing Gibbous")
    press(sim, "Down")
    eq(said(sim), "! rank: Wraith X")
end)

test("giving a gift, each item says first whether it can be given, and the cursor starts on one that can", function()
    local sim = setup()
    local screen = ui.open_inventory(sim, { GiftTarget = { Wants = { MetaCardPointsCommon = true } } })
    sim.host.tick(0.016, 0)
    eq(said(sim), "Ashes, gift, 0, Unlock Arcana. 2 of 2")
    press(sim, "Return")
    eq(last_call(sim, "pressed GiveSelectedGift"), screen.Components.MetaCardPointsCommon)
    press(sim, "Up")
    eq(said(sim), "! Bones, Not Interested, 12, new, Trade for more. "
        .. "Found in Erebus, Found in Erebus, unknown, Old remains. 1 of 2")
    press(sim, "Return")
    eq(said(sim), "! This does not seem a suitable gift.", "pressed, the game's reason")
end)

test("Forget-Me-Nots read newest first with their cost, turning the game's page", function()
    local sim = setup()
    local screen = ui.open_inventory(sim)
    sim.host.tick(0.016, 0)
    sim.G.InventoryScreenSelectCategory(screen, { CategoryIndex = 2 })
    sim.host.tick(0.016, 0)
    eq(said(sim), "Dais, Stone, 5 Kudos, 1 of 2")
    press(sim, "Down")
    eq(said(sim), "! Charm, Avian, 450 Kudos, can't afford, 2 of 2")
    eq(last_call(sim, "InventoryScreenUpdateVisibility"), 1)
    eq(screen.SelectedPin, screen.Components.DecorABacking)
end)

test("Recent Remarks read newest first, each with its speaker", function()
    local sim = setup()
    local screen = ui.open_inventory(sim)
    sim.host.tick(0.016, 0)
    sim.G.InventoryScreenSelectCategory(screen, { CategoryIndex = 3 })
    sim.host.tick(0.016, 0)
    eq(said(sim), "Melinoë: Hello. 1 of 2")
    press(sim, "Down")
    eq(said(sim), "! Hecate: Focus, Melinoë. 2 of 2")
end)
