-- The Chaos Trials: each trial read from its data in a fixed order, the
-- game's pages turning as focus moves.

local ui = dofile("tests/ui.lua")
local setup, press, last_call = ui.setup, ui.press, ui.last_call

local function said(sim)
    return sim.spoken[#sim.spoken]
end

test("a trial reads its name, intensity, description, then its loadout and reward", function()
    local sim = setup()
    ui.open_bounty_board(sim)
    sim.host.tick(0.016, 0)
    eq(sim.spoken, {
        "! The Chaos Trials",
        "Trial of Vigor, intensity 2 of 5, Scour the depths of Oceanus. region: Oceanus, "
            .. "weapon: Aspect of Momus, keepsake: Blackened Fleece, reward: 1 Star Dust, 1 of 2",
    })
end)

test("a cleared trial reads its repeat reward and record (streaks for a random weapon), on its own page", function()
    local sim = setup()
    local screen = ui.open_bounty_board(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Down")
    eq(said(sim), "! Trial of Origin, intensity 1 of 5, Cleanse the woods of Erebus. region: Erebus, "
        .. "weapon: Random Weapon, reward: 50 Bones, current streak: 2 best streak: 3, 2 of 2")
    eq(screen.ScrollOffset, 1)
    eq(last_call(sim, "WeaponShopUpdateVisibility"), 1)
    eq(screen.MouseOverButton, screen.Components.BountyButton2)
end)
