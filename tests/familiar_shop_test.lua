-- A familiar's bonds: the upgrades to choose from (or, read-only, those
-- had), each its name, rank and description, then Exit when it can close.

local ui = dofile("tests/ui.lua")
local setup, press = ui.setup, ui.press

local function said(sim)
    return sim.spoken[#sim.spoken]
end

test("choosing: the title, then an upgrade to get with its old and new values, new until hovered", function()
    local sim = setup()
    ui.open_familiar_shop(sim)
    sim.host.tick(0.016, 0)
    eq(sim.spoken, { "! Familiar Bonds, Frinos, a familiar can grow mighty",
        "Life Bond, Rank II, new, You have +20 → +30 Life. 1 of 2" })
    press(sim, "Down")
    press(sim, "Up")
    eq(said(sim), "! Life Bond, Rank II, You have +20 → +30 Life. 1 of 2")
end)

test("choosing: an upgrade at its top rank is owned, and Exit has no press", function()
    local sim = setup()
    ui.open_familiar_shop(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Down")
    eq(said(sim), "! Claw Bond, Rank III, owned, Claws 10 times. 2 of 2")
    press(sim, "Down")
    eq(said(sim), "! Claw Bond, Rank III, owned, Claws 10 times. 2 of 2", "nothing below")
end)

test("choosing: Enter takes the upgrade", function()
    local sim = setup()
    ui.open_familiar_shop(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Return")
    eq(sim.G.GameState.FamiliarUpgrades.LifeBond2, true)
end)

test("read-only: every bond had, no owned", function()
    local sim = setup()
    ui.open_familiar_shop(sim, true)
    sim.host.tick(0.016, 0)
    eq(said(sim), "Life Bond, Rank II, You have +30 Life. 1 of 2")
    press(sim, "Down")
    eq(said(sim), "! Claw Bond, Rank III, Claws 10 times. 2 of 2")
    press(sim, "Down")
    eq(said(sim), "! Claw Bond, Rank III, Claws 10 times. 2 of 2", "Exit is left out")
end)
