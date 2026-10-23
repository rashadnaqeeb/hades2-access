-- The keepsake display case: a grid as the game lays it out, with no
-- positions, each keepsake read from the info panel hovering fills.

local ui = dofile("tests/ui.lua")
local setup, press = ui.setup, ui.press

local function said(sim)
    return sim.spoken[#sim.spoken]
end

test("the case opens on the equipped keepsake, read from the panel", function()
    local sim = setup()
    ui.open_keepsake_rack(sim)
    sim.host.tick(0.016, 0)
    eq(sim.spoken, { "! Keepsakes", "Moon Beam, Rank III, equipped, Grants +5 upgrades. From Selene. Her light." })
end)

test("a keepsake reads its rank-up progress and warnings; a swapped one is locked", function()
    local sim = setup()
    ui.open_keepsake_rack(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Left")
    eq(said(sim), "! Gorgon Amulet, Rank III, Athena may appear. Clear 2 Encounters with this to rank up! Inactive")
    press(sim, "Right")
    press(sim, "Right")
    eq(said(sim), "! Gold Purse, Rank III, locked, Gain Gold. Clear 5 Encounters with this to rank up!")
end)

test("rows keep the column, a shorter row taking its last slot, then the buttons", function()
    local sim = setup()
    ui.open_keepsake_rack(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Right")
    press(sim, "Down")
    eq(said(sim), "! (Empty Slot), Give someone a gift to earn this Keepsake.")
    press(sim, "Up")
    eq(said(sim), "! Gorgon Amulet, Rank III, Athena may appear. Clear 2 Encounters with this to rank up! Inactive")
    press(sim, "Down")
    press(sim, "Down")
    eq(said(sim), "! (Empty Slot), Give someone a gift to earn this Keepsake.",
        "nothing below: prioritize is the game's control alone, and Exit is left out")
end)

test("Enter equips a keepsake; prioritizing with the game's control is announced", function()
    local sim = setup()
    local screen = ui.open_keepsake_rack(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Left")
    press(sim, "Return")
    eq(sim.G.GameState.LastAwardTrait, "KeepsakeG")
    eq(said(sim), "! equipped")
    sim.host.tick(0.016, 0)
    sim.G.KeepsakeScreenSaveFirst(screen)
    sim.host.tick(0.016, 0)
    eq(said(sim), "equipped, prioritized")
    press(sim, "Right")
    press(sim, "Left")
    eq(said(sim), "! Gorgon Amulet, Rank III, equipped, prioritized, Athena may appear. "
        .. "Clear 2 Encounters with this to rank up! Inactive")
end)
