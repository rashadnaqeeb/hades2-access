-- The Silver Pool: tabs the game's way, each a list of wares read from the
-- panel hovering fills, turning the game's pages as focus moves.

local ui = dofile("tests/ui.lua")
local setup, press, last_call = ui.setup, ui.press, ui.last_call

local function said(sim)
    return sim.spoken[#sim.spoken]
end

test("the shop announces its tab, then each ware with its price in full names", function()
    local sim = setup()
    ui.open_weapon_shop(sim)
    sim.host.tick(0.016, 0)
    eq(sim.spoken, { "! Nocturnal Arms, tab, 1 of 2", "Witch's Staff, 2 Nightmare, A staff. 1 of 7" })
    press(sim, "Down")
    eq(said(sim), "! Sister Blades, 5 Nightmare, can't afford, Blades. 2 of 7")
    press(sim, "Down")
    eq(said(sim), "! Umbral Flames, owned, Flames. 3 of 7")
end)

test("a ware on another page turns the game's page to it first", function()
    local sim = setup()
    local screen = ui.open_weapon_shop(sim)
    sim.host.tick(0.016, 0)
    for _ = 1, 6 do
        press(sim, "Down")
    end
    eq(screen.ScrollOffset, 6)
    eq(last_call(sim, "WeaponShopUpdateVisibility"), 6)
    eq(said(sim), "! Witch's Staff, owned, A staff. 7 of 7")
    press(sim, "Up")
    eq(screen.ScrollOffset, 0)
end)

test("no buttons beside the wares: the tab and Exit buttons are left out", function()
    local sim = setup()
    ui.open_weapon_shop(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Right")
    eq(said(sim), "Witch's Staff, 2 Nightmare, A staff. 1 of 7")
end)
