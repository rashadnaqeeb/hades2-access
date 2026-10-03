-- The Path of Stars: each star read with its coordinate (tier, then place
-- in the tier), state and the stars it leads to, in a grid of tiers.

local ui = dofile("tests/ui.lua")
local setup, press, last_call = ui.setup, ui.press, ui.last_call

local function said(sim)
    return sim.spoken[#sim.spoken]
end

test("the screen opens with the points left, on the first star that can be chosen", function()
    local sim = setup()
    ui.open_talents(sim)
    sim.host.tick(0.016, 0)
    eq(sim.spoken, {
        "! Path of Stars, 2 points left",
        "Long Curse, 1 2, available, leads to 2 2, Lasts longer.",
    })
end)

test("a star reads its rarity, links both ways and stat lines", function()
    local sim = setup()
    ui.open_talents(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Up")
    eq(said(sim), "! Quick Spell, 1 1, learned, leads to 2 1, Charges faster.")
    press(sim, "Right")
    eq(said(sim), "! Big Curse, 2 1, Major, available, leads to 3 1, 3 2, Bigger. Attack Speed: +40%")
    eq(last_call(sim, "TeleportCursor").DestinationId, sim.G.ActiveScreens.TalentScreen.Components.TalentObject2_2.Id)
end)

test("in the grid, right follows a star's first link, and left keeps the place in the tier", function()
    local sim = setup()
    ui.open_talents(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Up")
    press(sim, "Right")
    eq(said(sim), "! Big Curse, 2 1, Major, available, leads to 3 1, 3 2, Bigger. Attack Speed: +40%")
    press(sim, "Down")
    press(sim, "Right")
    eq(said(sim), "! Odd Curse, 3 2, locked, leads to 4 1, Stranger.", "Keen Curse leads to 3 2, not 3 1")
    press(sim, "Right")
    eq(said(sim), "! Final Curse, 4 1, locked, Ends it.")
    press(sim, "Left")
    eq(said(sim), "! Fast Curse, 3 1, locked, Faster.", "the same place in tier 3")
    press(sim, "Right")
    eq(said(sim), "! Final Curse, 4 1, locked, Ends it.", "Fast Curse leads nowhere: the same place, or the last")
    press(sim, "Left")
    press(sim, "Down")
    press(sim, "Left")
    eq(said(sim), "! Keen Curse, 2 2, locked, leads to 3 2, Sharper.")
end)

test("the hex stands before tier 1", function()
    local sim = setup()
    ui.open_talents(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Left")
    eq(said(sim), "! Twilight Curse, 2 points left, Turn foes into sheep.")
    press(sim, "Right")
    eq(said(sim), "! Quick Spell, 1 1, learned, leads to 2 1, Charges faster.")
end)

test("choosing a star says so with the points left, and opens the stars it leads to", function()
    local sim = setup()
    ui.open_talents(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Return")
    eq(said(sim), "! chosen, 1 point left")
    press(sim, "Right")
    eq(said(sim), "! Keen Curse, 2 2, available, leads to 3 2, Sharper.")
end)

test("choosing with the last point says only that it was chosen", function()
    local sim = setup()
    ui.open_talents(sim)
    sim.G.CurrentRun.NumTalentPoints = 0
    sim.host.tick(0.016, 0)
    press(sim, "Return")
    eq(said(sim), "! chosen")
end)

test("a locked star is refused by the game and said to be locked", function()
    local sim = setup()
    ui.open_talents(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Right")
    press(sim, "Return")
    ok(last_call(sim, "invalid talent"), "the game's refusal")
    eq(said(sim), "! locked")
end)

test("read-only, the stars are read but not pressed, and no points are spoken", function()
    local sim = setup()
    ui.open_talents(sim, true)
    sim.host.tick(0.016, 0)
    eq(sim.spoken[1], "! Path of Stars")
    local calls = #sim.calls
    press(sim, "Return")
    for i = calls + 1, #sim.calls do
        ok(sim.calls[i].name ~= "invalid talent", "not pressed")
    end
end)
