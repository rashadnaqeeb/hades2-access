-- The boon choice screen: each boon read in full, the screen's buttons a
-- list beside the boons, and choices made the game's way.

local ui = dofile("tests/ui.lua")
local setup, press, last_call = ui.setup, ui.press, ui.last_call

test("a boon screen is introduced and its first boon read in full", function()
    local sim = setup()
    ui.open_boons(sim)
    sim.spoken = {}
    sim.host.tick(0.016, 0)
    eq(sim.spoken, {
        "! Boon of Zeus, Thunder answers.",
        "Divine Strike, Rare, Will replace Old Strike, 1 of 2, Your attacks deal 40 Blitz damage., Bonus damage: +30%, Sky-born.",
    })
    eq(last_call(sim, "TeleportCursor").DestinationId, 10)
end)

test("destroying one named text box keeps the rest of the button's text", function()
    local sim = setup()
    ui.open_boons(sim)
    sim.G.DestroyTextBox({ Id = 10, AffectText = "WillReplace" })
    sim.G.DestroyTextBox({ Id = 11, AffectText = "NeededPinBoonTooltip" })
    sim.spoken = {}
    sim.host.tick(0.016, 0)
    eq(sim.spoken[2], "Divine Strike, Rare, 1 of 2, Your attacks deal 40 Blitz damage., Bonus damage: +30%, Sky-born.")
end)

test("keyword definitions follow the readout after a pause, unless the cursor moves on", function()
    local sim = setup()
    ui.open_boons(sim)
    sim.time = 20
    sim.host.tick(0.016, 0)
    local count = #sim.spoken
    sim.time = 22.8
    sim.host.tick(0.016, 0)
    eq(#sim.spoken, count, "not yet")
    sim.time = 23.1
    sim.host.tick(0.016, 0)
    eq(sim.spoken[#sim.spoken], "Blitz: Hits again after 2 seconds.")
    press(sim, "Up")
    press(sim, "Down")
    press(sim, "Up")
    count = #sim.spoken
    press(sim, "Down")
    sim.time = 26.5
    sim.host.tick(0.016, 0)
    eq(#sim.spoken, count + 1, "the boon moved to has no keywords, and the one left behind is cancelled")
end)

test("arrows move between boons and the game's cursor follows", function()
    local sim = setup()
    ui.open_boons(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Down")
    eq(sim.spoken[#sim.spoken], "! Storm Cast, Common, 2 of 2, Your cast strikes.")
    eq(last_call(sim, "TeleportCursor").DestinationId, 11)
    ok(sim.swallowed:find("k125:0", 1, true), "the arrow is kept from the game")
end)

test("Enter presses the boon the game's way", function()
    local sim = setup()
    ui.open_boons(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Return")
    eq(last_call(sim, "pressed HandleUpgradeChoiceSelection").Id, 10)
end)

test("the screen's other buttons are a list to the right of the boons", function()
    local sim = setup()
    ui.open_boons(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Down")
    press(sim, "Down")
    eq(sim.spoken[#sim.spoken], "! Storm Cast, Common, 2 of 2, Your cast strikes.", "down stays in the boons")
    press(sim, "Right")
    eq(sim.spoken[#sim.spoken], "! Reroll, button")
    press(sim, "Return")
    eq(last_call(sim, "pressed AttemptPanelReroll").Id, 20)
    press(sim, "Left")
    eq(sim.spoken[#sim.spoken], "! Storm Cast, Common, 2 of 2, Your cast strikes.")
end)

test("rarify is listed while the game shows it, and leaves the cursor on the boon", function()
    local sim = setup()
    ui.open_boons(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Right")
    eq(sim.spoken[#sim.spoken], "! Reroll, button", "hidden rarify is not listed")
    press(sim, "Left")
    sim.G.SetAlpha({ Id = 21, Fraction = 1 })
    for _ = 1, 8 do
        sim.host.tick(0.016, 0)
    end
    press(sim, "Right")
    eq(sim.spoken[#sim.spoken], "! Reroll, button, 2 of 2", "back where the cursor was in that list")
    press(sim, "Up")
    eq(sim.spoken[#sim.spoken], "! Rarify, button, 1 of 2")
    eq(last_call(sim, "TeleportCursor").DestinationId, 10, "the game's cursor stays on the boon")
end)
