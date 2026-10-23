-- A familiar's forms: every costume in the game's order, each saying
-- whether it is worn, owned or for sale, then Exit.

local ui = dofile("tests/ui.lua")
local setup, press = ui.setup, ui.press

local function said(sim)
    return sim.spoken[#sim.spoken]
end

test("the screen opens with the familiar's name, on the first costume", function()
    local sim = setup()
    ui.open_costumes(sim)
    sim.host.tick(0.016, 0)
    eq(sim.spoken, { "! Frinos", "Familiar, owned, Standard appearance. 1 of 4" })
end)

test("the worn costume is equipped; one for sale says its price, new and can't afford", function()
    local sim = setup()
    ui.open_costumes(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Down")
    eq(said(sim), "! Daemonic, equipped, Monstrous appearance. 2 of 4")
    press(sim, "Down")
    eq(said(sim), "! Cherubic, 400 Kudos, new, Lovable appearance. 3 of 4")
    press(sim, "Down")
    eq(said(sim), "! Draconic, 3400 Kudos, can't afford, Scaly appearance. 4 of 4")
    press(sim, "Down")
    eq(said(sim), "! Draconic, 3400 Kudos, can't afford, Scaly appearance. 4 of 4", "the pin and Exit buttons are left out")
end)

test("Enter switches to a bought costume", function()
    local sim = setup()
    ui.open_costumes(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Return")
    eq(sim.G.GameState.FamiliarCostumes.FrogFamiliar, "CostumeA")
end)
