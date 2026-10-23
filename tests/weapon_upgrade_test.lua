-- A weapon's aspects: a list of the unlocked aspects, each read from the
-- panel drawn beside it, then the weapon's records and Exit.

local ui = dofile("tests/ui.lua")
local setup, press = ui.setup, ui.press

local function said(sim)
    return sim.spoken[#sim.spoken]
end

test("the screen opens on the equipped aspect, read from its panel", function()
    local sim = setup()
    ui.open_aspects(sim)
    sim.host.tick(0.016, 0)
    eq(sim.spoken, { "! Lim and Oros, The Sister Blades",
        "Aspect of A, Rank V, equipped, Strikes are faster. Attack Speed: +40%, Swift as night. 1 of 2" })
end)

test("a rank I aspect reads no rank, as the game shows none", function()
    local sim = setup()
    ui.open_aspects(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Down")
    eq(said(sim), "! Aspect of B, Parries. 2 of 2")
end)

test("the records follow, those never set left out; Choose and Exit are left out", function()
    local sim = setup()
    ui.open_aspects(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Down")
    press(sim, "Down")
    eq(said(sim), "! Foes Vanquished: 6073")
    press(sim, "Down")
    eq(said(sim), "! Nights Prevailed: 10")
    press(sim, "Down")
    eq(said(sim), "! Underworld Swiftest Victory: 23:51.15")
    press(sim, "Down")
    eq(said(sim), "! Underworld Swiftest Victory: 23:51.15", "nothing below")
end)

test("Enter equips an aspect", function()
    local sim = setup()
    ui.open_aspects(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Down")
    press(sim, "Return")
    eq(sim.G.GameState.LastWeaponUpgradeName.WeaponDagger, "AspectB")
    eq(said(sim), "! equipped")
    press(sim, "Up")
    eq(said(sim), "! Aspect of A, Rank V, Strikes are faster. Attack Speed: +40%, Swift as night. 1 of 2")
end)
