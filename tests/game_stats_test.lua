-- The Record Keeper: each tab's rows worked out from the lifetime stats as
-- the game does, every column labelled and its record marked; Sort says the
-- new order.

local ui = dofile("tests/ui.lua")
local setup, press = ui.setup, ui.press

local function said(sim)
    return sim.spoken[#sim.spoken]
end

test("rows read every column they have, labelled, with each column's record marked", function()
    local sim = setup()
    ui.open_game_stats(sim)
    sim.host.tick(0.016, 0)
    eq(table.concat(sim.spoken, " / "), "! Archived Trivia, Nocturnal Arms, tab, 1 of 2 / Witch's Staff, Aspect of Melinoë, Times Used: 5, record, "
        .. "Clears: 1, Underworld Swiftest Victory: 13:20.00, record, Underworld Highest Fear: 4, 1 of 2")
    press(sim, "Down")
    eq(said(sim), "! Witch's Staff, Aspect of A, Times Used: 4, Clears: 2, record, Underworld Swiftest Victory: 16:40.00, "
        .. "Underworld Highest Fear: 8, record, 2 of 2")
end)

test("a change of sort says the new order, however made, and the rows follow it", function()
    local sim = setup()
    ui.open_game_stats(sim)
    sim.host.tick(0.016, 0)
    press(sim, "End")
    press(sim, "Up")
    eq(said(sim), "! SORT, button, sorted by Times Used, 1 of 2")
    press(sim, "Return")
    sim.host.tick(0.016, 0)
    eq(said(sim), "! sorted by Clears")
    -- The game's own key for it, past the mod.
    sim.G.GameStatsChangeSortMode()
    sim.host.tick(0.016, 0)
    eq(said(sim), "! sorted by Underworld Swiftest Victory")
    press(sim, "Home")
    eq(said(sim):sub(1, 37), "! Witch's Staff, Aspect of Melinoë, ")
end)
