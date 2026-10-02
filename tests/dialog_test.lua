-- Conversations: each line spoken as it appears while subtitles are on,
-- unvoiced lines always, and choices taken through their game controls.

local ui = dofile("tests/ui.lua")
local setup, press, line = ui.setup, ui.press, ui.line

test("each line is spoken once with its speaker, interrupting the one before", function()
    local sim = setup()
    local screen = ui.open_dialog(sim)
    sim.host.tick(0.016, 0)
    sim.spoken = {}
    line(sim, screen, { Cue = "/VO/Hecate_0001", Speaker = "NPC_Hecate_01", Text = "Hecate_0001" })
    sim.host.tick(0.016, 0)
    line(sim, screen, { Cue = "/VO/Hecate_0002", Speaker = "NPC_Hecate_01", Text = "Hecate_0002" })
    eq(sim.spoken, { "! Hecate: Focus, Melinoë.", "! Hecate: Again." })
end)

test("narration has no speaker, and an appended part is spoken alone", function()
    local sim = setup()
    local screen = ui.open_dialog(sim)
    sim.spoken = {}
    line(sim, screen, { Cue = "/VO/Hecate_0001", Text = "Hecate_0001" })
    line(sim, screen, { Cue = "/VO/Hecate_0002", Text = "Hecate_0002", Append = true })
    eq(sim.spoken, { "! Focus, Melinoë.", "! Again." })
end)

test("with subtitles off only lines with no voice are spoken", function()
    local sim = setup()
    sim.options.Subtitles = false
    local screen = ui.open_dialog(sim)
    sim.spoken = {}
    line(sim, screen, { Cue = "/VO/Hecate_0001", Speaker = "NPC_Hecate_01", Text = "Hecate_0001" })
    line(sim, screen, { RawText = "The {#Emph}stars{#Prev} wheel." })
    line(sim, screen, { Cue = "/EmptyCue", Speaker = "NPC_Hecate_01", RawText = "Hm." })
    eq(sim.spoken, { "! The stars wheel.", "! Hecate: Hm." })
    sim.options.Subtitles = true
    line(sim, screen, { Cue = "/VO/Hecate_0002", Speaker = "NPC_Hecate_01", Text = "Hecate_0002" })
    eq(sim.spoken[#sim.spoken], "! Hecate: Again.")
end)

test("a line takes no keys, so the game's own keys move it on", function()
    local sim = setup()
    local screen = ui.open_dialog(sim)
    line(sim, screen, { Cue = "/VO/Hecate_0001", Speaker = "NPC_Hecate_01", Text = "Hecate_0001" })
    sim.host.tick(0.016, 0)
    ok(not sim.swallowed:find("k36:", 1, true), "Enter reaches the game")
end)

test("choices are read left to right after the line and taken with their controls", function()
    local sim = setup()
    local screen = ui.open_dialog(sim)
    sim.spoken = {}
    line(sim, screen, { Speaker = "NPC_Hecate_01", RawText = "Go?", Choices = { "Choice_Decline", "Choice_Accept" } })
    eq(sim.spoken, { "! Hecate: Go?", "Enter GO TO HER, button, 1 of 2" })
    press(sim, "Return")
    eq(sim.pressed, { "key 36" })
    press(sim, "Down")
    eq(sim.spoken[#sim.spoken], "! Escape HOLD OFF, button, 2 of 2")
    press(sim, "Return")
    eq(sim.pressed, { "key 36", "key 53" })
end)

test("with the game showing controller buttons, a choice is taken with the button", function()
    local sim = setup()
    sim.gamepad = true
    local screen = ui.open_dialog(sim)
    line(sim, screen, { Speaker = "NPC_Hecate_01", RawText = "Go?", Choices = { "Choice_Decline", "Choice_Accept" } })
    press(sim, "Return")
    eq(sim.pressed, { "button 0" })
end)

test("the screens beneath a conversation get no cursor", function()
    local sim = setup()
    ui.open_boons(sim)
    local screen = ui.open_dialog(sim)
    sim.host.tick(0.016, 0)
    line(sim, screen, { Cue = "/VO/Hecate_0001", Speaker = "NPC_Hecate_01", Text = "Hecate_0001" })
    sim.spoken = {}
    press(sim, "Down")
    eq(sim.spoken, {})
end)
