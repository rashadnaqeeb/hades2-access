-- The mailbox: Charon's orders, read as the Broker's trades with when they
-- arrive, then the Obol Points held and Exit.

local ui = dofile("tests/ui.lua")
local setup, press = ui.setup, ui.press

local function said(sim)
    return sim.spoken[#sim.spoken]
end

test("the mailbox opens with its title, on the first order", function()
    local sim = setup()
    ui.open_mailbox(sim)
    sim.host.tick(0.016, 0)
    eq(sim.spoken, { "! Gold Rewards", "Ashes x20, 1 Obol Points, you have 580, delivered in 20 Whiles, 1 of 3" })
end)

test("an order says new until hovered, its Forget-Me-Not note, and can't afford", function()
    local sim = setup()
    ui.open_mailbox(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Down")
    eq(said(sim), "! Psyche x80, 2 Obol Points, you have 240, new, delivered in 30 Whiles, "
        .. "Needed for a Forget-Me-Not, 2 of 3")
    press(sim, "Down")
    eq(said(sim), "! Nightmare x2, 5 Obol Points, you have 0, new, can't afford, delivered in 100 Whiles, 3 of 3")
end)

test("below the orders, the Obol Points held; Exit is left out", function()
    local sim = setup()
    ui.open_mailbox(sim)
    sim.host.tick(0.016, 0)
    press(sim, "End")
    eq(said(sim), "! 3 Obol Points")
end)

test("Enter orders, says so, and nothing else is read as the screen closes", function()
    local sim = setup()
    ui.open_mailbox(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Down")
    press(sim, "Return")
    eq(sim.G.GameState.MailboxStatus[1].BuyName, "MemPointsCommon")
    eq(said(sim), "! ordered")
    local count = #sim.spoken
    for _ = 1, 20 do
        sim.host.tick(0.016, 0)
    end
    eq(#sim.spoken, count, "the order stays focused, its price not read again as now too dear")
end)
