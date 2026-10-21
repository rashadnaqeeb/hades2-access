-- The Learned Sage: every night in one list, newest first, the selected
-- one read in full; pressing one opens its boons and vows as tabs, and the
-- back keys return to the list.

local ui = dofile("tests/ui.lua")
local setup, press, last_call = ui.setup, ui.press, ui.last_call

local function said(sim)
    return sim.spoken[#sim.spoken]
end

test("the selected night reads its result, who slew Melinoë and its details", function()
    local sim = setup()
    ui.open_run_history(sim)
    sim.host.tick(0.016, 0)
    eq(table.concat(sim.spoken, " / "), "! Past Deeds / Surface Night 2, Failed in EREBUS, "
        .. "slain by Wretched Shade, time: 12:34.56, Weapon: Witch's Staff, Keepsakes: Moon Beam, Gold Purse, 2 of 3")
end)

test("the nights turn the game's pages; the night under way comes first", function()
    local sim = setup()
    local screen = ui.open_run_history(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Down")
    eq(said(sim), "! Underworld Night 1, Prevailed!! time: Underworld clear, Weapon: Witch's Staff, "
        .. "Keepsakes: Moon Beam, 3 of 3")
    eq(screen.ScrollOffset, 2)
    eq(last_call(sim, "RunHistoryUpdateVisibility"), 2)
    eq(screen.RunIndex, 1)
end)

test("pressing a night opens its tabs; boons say their rarity, but not an aspect's; vows their rank", function()
    local sim = setup()
    local screen = ui.open_run_history(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Return")
    sim.host.tick(0.016, 0)
    eq(sim.spoken[#sim.spoken - 1], "! Boons, 2, tab, 1 of 2")
    eq(said(sim), "Aspect of A, 1 of 2")
    press(sim, "Down")
    eq(said(sim), "! Divine Strike, Rare, 2 of 2")
    sim.G.RunHistoryScreenNextCategory(screen)
    sim.host.tick(0.016, 0)
    eq(sim.spoken[#sim.spoken - 1], "! Vows, 2 Fear, tab, 2 of 2")
    eq(said(sim), "Vow of Pain, rank 1")
end)

test("the back keys return to the list on the same night, without closing the screen", function()
    local sim = setup()
    local screen = ui.open_run_history(sim)
    sim.host.tick(0.016, 0)
    ok(not sim.swallowed:find("k" .. ui.KEY.Escape .. ":", 1, true), "Escape is the game's in the list")
    press(sim, "Return")
    sim.host.tick(0.016, 0)
    ok(sim.swallowed:find("k" .. ui.KEY.Escape .. ":", 1, true), "Escape is the mod's in a view")
    press(sim, "Escape")
    sim.host.tick(0.016, 0)
    eq(said(sim):sub(1, 16), "Surface Night 2,")
    eq(last_call(sim, "pressed CloseRunHistoryScreen"), nil)
    press(sim, "Return")
    sim.host.tick(0.016, 0)
    press(sim, "Backspace")
    sim.host.tick(0.016, 0)
    eq(said(sim):sub(1, 16), "Surface Night 2,")
    eq(screen.RunIndex, 2)
end)
