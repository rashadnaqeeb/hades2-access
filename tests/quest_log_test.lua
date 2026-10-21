-- The Fated List: each prophecy with its state, reward, description and its
-- whole checklist, worked out from its requirements.

local ui = dofile("tests/ui.lua")
local setup, press, last_call = ui.setup, ui.press, ui.last_call

local function said(sim)
    return sim.spoken[#sim.spoken]
end

test("a fulfilled prophecy reads its reward and checklist", function()
    local sim = setup()
    ui.open_quest_log(sim)
    sim.host.tick(0.016, 0)
    eq(said(sim), "Power Beyond Legend, reward: 4 Ambrosia, fulfilled, Earn the rarest blessings. "
        .. "Shocking Loss, done, Fire Away, done, 1 of 3")
end)

test("counts read against their goal, and what is not found yet by the game's stand-in", function()
    local sim = setup()
    ui.open_quest_log(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Down")
    eq(said(sim), "! Bearing Dark Gifts, reward: 1 Ambrosia, Win with each Aspect. 2 of 3, "
        .. "Aspect of Circe, done, unknown, not done, 2 of 3")
end)

test("a claimed prophecy on another page turns the page and reads as claimed", function()
    local sim = setup()
    local screen = ui.open_quest_log(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Down")
    press(sim, "Down")
    eq(said(sim), "! Unfinished Business, claimed, Aid a great tactician. Keep Faith in Odysseus, 3 of 3")
    eq(screen.ScrollOffset, 2)
    eq(last_call(sim, "QuestLogUpdateVisibility"), 2)
end)
