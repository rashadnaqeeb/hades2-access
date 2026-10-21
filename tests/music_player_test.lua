-- The Music Maker: every song in one list, the game's pages turned as the
-- cursor moves, and each change of song said.

local ui = dofile("tests/ui.lua")
local setup, press, last_call = ui.setup, ui.press, ui.last_call

local function said(sim)
    return sim.spoken[#sim.spoken]
end

test("the songs start on the one playing; one for sale reads its price and new", function()
    local sim = setup()
    ui.open_music_player(sim)
    sim.host.tick(0.016, 0)
    eq(table.concat(sim.spoken, " / "), "! Music Maker / Death to Chronos, playing, Theme for the Princess. 1 of 3")
    press(sim, "Down")
    eq(said(sim), "! In the Darkness, Theme for the god of the dead. 2 of 3")
    eq(last_call(sim, "MusicPlayerUpdateVisibility"), 1)
    press(sim, "Down")
    eq(said(sim), "! Edge of Erebus, 200 Kudos, new, can't afford, Theme for the woods. 3 of 3")
end)

test("playing, stopping and randomizing say what plays now", function()
    local sim = setup()
    ui.open_music_player(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Return")
    sim.host.tick(0.016, 0)
    eq(said(sim), "! stopped")
    press(sim, "Down")
    press(sim, "Return")
    sim.host.tick(0.016, 0)
    eq(said(sim), "! playing In the Darkness")
    press(sim, "End")
    press(sim, "Up")
    eq(said(sim), "! Enter RANDOMIZE, button, 1 of 2")
    press(sim, "Return")
    sim.host.tick(0.016, 0)
    eq(said(sim), "! playing Death to Chronos")
end)
