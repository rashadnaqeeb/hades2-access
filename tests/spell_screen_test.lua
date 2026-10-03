-- The hex choice: each hex read with its name from its own component and
-- its silent tooltips, the screen's buttons beside, as boon choice reads.

local ui = dofile("tests/ui.lua")
local setup, press, last_call = ui.setup, ui.press, ui.last_call

test("the hex choice is introduced and each hex read in full", function()
    local sim = setup()
    ui.open_hexes(sim)
    sim.host.tick(0.016, 0)
    eq(sim.spoken, {
        "! Selene's Gift",
        "Twilight Curse, Bonus Path of Stars point, 1 of 2, Turn foes into sheep. Duration: 4 Sec.",
    })
    press(sim, "Down")
    eq(sim.spoken[#sim.spoken], "! Lunar Ray, 2 of 2, Fire a beam.")
    eq(last_call(sim, "TeleportCursor").DestinationId, 11)
end)

test("Enter takes the hex the game's way, and the other buttons are beside", function()
    local sim = setup()
    ui.open_hexes(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Return")
    eq(last_call(sim, "pressed AcceptAndCloseSpellScreen").Id, 10)
    press(sim, "Right")
    eq(sim.spoken[#sim.spoken], "! Reroll, button")
end)
