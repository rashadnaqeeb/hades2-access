-- The boon tray: each tab a list of items read from the details the game
-- pins on hover, switched with the game's MenuLeft and MenuRight controls.

local ui = dofile("tests/ui.lua")
local setup, press = ui.setup, ui.press

local SHIFT = 1

test("the tray announces its tab and reads each item from its pin, the HUD's first", function()
    local sim = setup()
    ui.open_trait_tray(sim)
    sim.host.tick(0.016, 0)
    eq(sim.spoken, {
        "! Boons, tab, 1 of 2",
        "Aspect of A, Rank V, Strikes are faster. Attack Speed: +40%, Swift as night. 1 of 4",
    })
    press(sim, "Down")
    eq(sim.spoken[#sim.spoken], "! Moon Beam, Grants +5 upgrades. Luck boosted. From Selene. Her light. 2 of 4")
    press(sim, "Down")
    eq(sim.spoken[#sim.spoken], "! Bolt A, Rare, Does A. Sky-born. 3 of 4")
    press(sim, "Down")
    eq(sim.spoken[#sim.spoken], "! 0 Earth, 2 Water, 1 Air, 0 Fire, 0 Aether, 4 of 4")
end)

test("the tray's buttons leave out the tab and Exit buttons", function()
    local sim = setup()
    ui.open_trait_tray(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Right")
    eq(sim.spoken[#sim.spoken], "Aspect of A, Rank V, Strikes are faster. Attack Speed: +40%, Swift as night. 1 of 4",
        "no column of buttons beside the items")
end)

test("Tab and Shift+Tab press the game's MenuRight and MenuLeft, the player's way", function()
    local sim = setup()
    ui.open_trait_tray(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Tab")
    press(sim, "Tab", SHIFT)
    eq(sim.pressed, { "key 124", "key 123" })
    sim.gamepad = true
    press(sim, "Tab")
    eq(sim.pressed[#sim.pressed], "button 10")
end)

test("a new tab is announced once it is built, starting at its top", function()
    local sim = setup()
    local screen = ui.open_trait_tray(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Down")
    sim.spoken = {}
    sim.switch_frames = 10
    sim.G.TraitTrayScreenNextCategory(screen)
    eq(sim.spoken, {}, "nothing while the old tab clears")
    sim.host.tick(0.016, 0)
    eq(table.concat(sim.spoken, " / "), "! Arcana, tab, 2 of 2 / The Card, Rank III, Restores Life.")
    sim.G.TraitTrayScreenPrevCategory(screen)
    sim.host.tick(0.016, 0)
    eq(sim.spoken[#sim.spoken - 1], "! Boons, tab, 1 of 2")
    eq(sim.spoken[#sim.spoken], "Aspect of A, Rank V, Strikes are faster. Attack Speed: +40%, Swift as night. 1 of 4",
        "back at the top, not where the cursor was")
end)

test("Tab is the game's only on screens with tabs", function()
    local sim = setup()
    ui.open_boons(sim)
    sim.host.tick(0.016, 0)
    ok(not sim.swallowed:find("k48:", 1, true), "a boon choice leaves Tab alone")
    sim.G.ActiveScreens.UpgradeChoice = nil
    sim.G.ActiveScreenOrder = {}
    ui.open_trait_tray(sim)
    sim.host.tick(0.016, 0)
    sim.host.tick(0.016, 0)
    ok(sim.swallowed:find("k48:0", 1, true) and sim.swallowed:find("k48:1", 1, true), sim.swallowed)
    ok(not sim.swallowed:find("b9", 1, true) and not sim.swallowed:find("b10", 1, true), "the bumpers stay the game's")
end)
