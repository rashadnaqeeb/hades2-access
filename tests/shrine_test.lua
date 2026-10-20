-- The Oath of the Unseen: a table of vows, each with increase and decrease
-- buttons saying the Fear they add and take away.

local ui = dofile("tests/ui.lua")
local setup, press = ui.setup, ui.press

local function said(sim)
    return sim.spoken[#sim.spoken]
end

test("the Oath opens with the Fear in use, on the first vow", function()
    local sim = setup()
    ui.open_shrine(sim)
    sim.host.tick(0.016, 0)
    eq(sim.spoken, { "! 1 Fear", "Vow of Pain, rank 1 of 3, Foes deal +10% damage." })
end)

test("each vow's buttons say the Fear they add and take away, and what they did", function()
    local sim = setup()
    ui.open_shrine(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Right")
    eq(said(sim), "! Increase, button, +1 Fear, Foes deal +20% damage.")
    press(sim, "Return")
    eq(said(sim), "! rank 2 of 3, 2 Fear")
    press(sim, "Right")
    eq(said(sim), "! Decrease, button, -1 Fear, Foes deal +10% damage.")
    press(sim, "Left")
    eq(said(sim), "! Increase, button, +2 Fear, Foes deal +40% damage.", "the next rank's Fear and effect")
    press(sim, "Left")
    eq(said(sim), "! Vow of Pain, rank 2 of 3, Foes deal +20% damage.", "the game's own values are untouched")
end)

test("a button acts on its own vow, whichever the game's cursor was on", function()
    local sim = setup()
    local screen = ui.open_shrine(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Right")
    press(sim, "Right")
    press(sim, "Down")
    eq(said(sim), "! Decrease, button, Inactive")
    press(sim, "Left")
    eq(said(sim), "! Increase, button, +1 Fear, Foes have Barrier.")
    press(sim, "Return")
    eq(sim.G.GameState.ShrineUpgrades.VowB, 1)
    eq(sim.G.GameState.ShrineUpgrades.VowA, 1)
    eq(screen.SelectedItem, screen.Components.ItemButton2)
    press(sim, "Return")
    eq(said(sim), "! rank 2 of 2, 4 Fear")
    press(sim, "Right")
    press(sim, "Left")
    eq(said(sim), "! Increase, button, maxed")
end)
