-- The Codex: its chapters as tabs, each entry with its newest text, a foe's
-- vanquished count, and a character's hearts and the hint beneath them.

local ui = dofile("tests/ui.lua")
local setup, press, last_call = ui.setup, ui.press, ui.last_call

local function said(sim)
    return sim.spoken[#sim.spoken]
end

test("the Codex opens on the entry the game chose, reading its hearts and hint", function()
    local sim = setup()
    ui.open_codex(sim)
    sim.host.tick(0.016, 0)
    eq(sim.spoken, {
        "! Book of Shadows, The Unseen, tab, 1 of 2",
        "Moros, 2 of 4 hearts, Moros would welcome an offering of Nectar. Doom's herald. 2 of 2",
    })
end)

test("a track with no heart to earn now says locked before the game's hint", function()
    local sim = setup()
    ui.open_codex(sim)
    sim.G.EnemyData.NPC_Moros_01.GiftTextLineSets.MorosGift04.AlwaysLocked = true
    sim.host.tick(0.016, 0)
    eq(said(sim), "Moros, 2 of 4 hearts, locked, Moros would welcome an offering of Nectar. Doom's herald. 2 of 2")
end)

test("an unread entry is new until another opens, and says when more is to be learned", function()
    local sim = setup()
    local screen = ui.open_codex(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Up")
    eq(said(sim), "! Hecate, More is to be learned... new, Witch of old. 1 of 2")
    eq(screen.ScrollOffset, 0)
    eq(last_call(sim, "CodexUpdateVisibility"), 0)
    press(sim, "Down")
    press(sim, "Up")
    eq(said(sim), "! Hecate, More is to be learned... Witch of old. 1 of 2")
end)

test("a foe's chapter reads its vanquished count; the chapter and scroll buttons are left out", function()
    local sim = setup()
    local screen = ui.open_codex(sim)
    sim.host.tick(0.016, 0)
    sim.G.CodexNextChapter(screen)
    sim.host.tick(0.016, 0)
    eq(sim.spoken[#sim.spoken - 1], "! Underworld Threats, tab, 2 of 2")
    eq(said(sim), "Wretched Shade, — vanquished: 5, new, A shade.")
    press(sim, "Down")
    eq(said(sim), "Wretched Shade, — vanquished: 5, new, A shade.", "nothing below: no chapter, scroll or Exit button")
end)
