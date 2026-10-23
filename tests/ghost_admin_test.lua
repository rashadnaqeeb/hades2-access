-- The cauldron: tabs as the game makes them, each a list of incantations
-- for sale or cast.

local ui = dofile("tests/ui.lua")
local setup, press = ui.setup, ui.press

test("the cauldron counts only the tabs the game shows, and reads each incantation", function()
    local sim = setup()
    ui.open_ghost_admin(sim)
    sim.host.tick(0.016, 0)
    eq(sim.spoken, { "! INCANTATIONS, tab, 1 of 2", "Fated Intervention, 3 Moly, Beseech the Three Fates. 1 of 2" })
    press(sim, "Down")
    eq(sim.spoken[#sim.spoken], "! Doomed Beckoning, cast, Beseech Moros. 2 of 2")
    press(sim, "Down")
    eq(sim.spoken[#sim.spoken], "! Doomed Beckoning, cast, Beseech Moros. 2 of 2", "the tab and Exit buttons are left out")
end)
