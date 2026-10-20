-- Dora's cosmetics: every item read from its data, those for sale with
-- their price, those bought placed or not; the game's pages turn as focus
-- moves, and focus returns to the item pressed when the shop reopens.

local ui = dofile("tests/ui.lua")
local setup, press, last_call = ui.setup, ui.press, ui.last_call

local function said(sim)
    return sim.spoken[#sim.spoken]
end

test("an item for sale reads its price, a bought one whether it is placed", function()
    local sim = setup()
    ui.open_cosmetics(sim)
    sim.host.tick(0.016, 0)
    eq(sim.spoken, { "Charm, Avian, 450 Kudos, 1 of 3, Extra Decor: Beaked embellishment. The raven is a portent." })
    press(sim, "Down")
    eq(said(sim), "! Dais, Stone, not placed, 2 of 3, Plain Decor: Stone platform.")
    press(sim, "Down")
    eq(said(sim), "! Dais, Morbid, placed, 3 of 3, Alt Decor: Chthonic platform.")
end)

test("an item on another page turns the game's page and hovers its button", function()
    local sim = setup()
    local screen = ui.open_cosmetics(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Down")
    press(sim, "Down")
    eq(screen.ScrollOffset, 2)
    eq(last_call(sim, "CosmeticShopUpdateVisibility"), 2)
    eq(screen.SelectedItem, screen.Components.DecorCButton)
end)

test("pressing a bought item takes it away the game's way, and the reopened shop lands on it", function()
    local sim = setup()
    ui.open_cosmetics(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Down")
    press(sim, "Down")
    press(sim, "Return")
    eq(last_call(sim, "pressed HandleCosmeticShopRemoval").Data.Name, "DecorC")
    -- The game closes the shop, takes the item away and opens it again.
    sim.G.ActiveScreens.CosmeticsShop = nil
    sim.G.ActiveScreenOrder = {}
    sim.host.tick(0.016, 0)
    ui.open_cosmetics(sim)
    sim.G.GameState.WorldUpgrades.DecorC = nil
    sim.host.tick(0.016, 0)
    eq(said(sim), "Dais, Morbid, not placed, 3 of 3, Alt Decor: Chthonic platform.")
end)
