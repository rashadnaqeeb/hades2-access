-- The Wretched Broker: each tab one list of trades, the game's pages
-- turning as the cursor moves, with the tab's currency held below.

local ui = dofile("tests/ui.lua")
local setup, press, last_call = ui.setup, ui.press, ui.last_call

local function said(sim)
    return sim.spoken[#sim.spoken]
end

test("a trade reads what it gives, its price, and how many are held; the currency follows", function()
    local sim = setup()
    local screen = ui.open_market(sim)
    sim.host.tick(0.016, 0)
    eq(table.concat(sim.spoken, " / "), "! Reagent Market, tab, 1 of 2 / Ashes x1, 15 Bones, you have 580, new, 1 of 3")
    press(sim, "Down")
    eq(said(sim), "! Psyche x5, 30 Bones, you have 0, 2 of 3")
    eq(last_call(sim, "WeaponShopUpdateVisibility"), 1)
    press(sim, "Down")
    eq(said(sim), "! Nightmare x1, 1200 Bones, you have 0, new, can't afford, Limited Quantities! 3 of 3")
    eq(screen.ScrollOffset, 2)
    press(sim, "Down")
    eq(said(sim), "! 100 Bones")
    press(sim, "Up")
    press(sim, "Return")
    eq(last_call(sim, "pressed HandleMarketPurchase"), screen.Components.PurchaseButton3)
end)

test("a selling trade reads what it takes and gives", function()
    local sim = setup()
    local screen = ui.open_market(sim)
    sim.host.tick(0.016, 0)
    sim.G.MarketScreenSelectCategory(screen, { CategoryIndex = 2 })
    sim.host.tick(0.016, 0)
    eq(said(sim), "Fangs, 1 for 30 Bones, you have 4, Needed Resource")
end)

test("a confirmation reads its description after its title", function()
    local sim = setup()
    local G = sim.G
    G.ActiveScreens.Prompt = {
        Name = "Prompt",
        KeepOpen = true,
        Components = {
            TitleText = { Id = 9401 },
            DescriptionText = { Id = 9402 },
            CloseButton = { Id = 9403, OnPressedFunctionName = "Cancel", X = 0, Y = 0 },
        },
    }
    G.ActiveScreenOrder[1] = "Prompt"
    G.CreateTextBox({ Id = 9401, Text = "SellAllPrompt" })
    G.CreateTextBox({ Id = 9402, Text = "SellAllPrompt", UseDescription = true })
    G.CreateTextBox({ Id = 9403, Text = "Menu_Cancel" })
    sim.spoken = {}
    sim.host.tick(0.016, 0)
    eq(table.concat(sim.spoken, " / "), "! Confirm Exchange, You shall donate 4 Fangs. / Cancel, button")
end)
