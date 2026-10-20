-- The boon list behind Offerings and the Codex: every boon in one list,
-- its pages turned as the cursor moves.

local ui = dofile("tests/ui.lua")
local setup, press = ui.setup, ui.press

test("the boon list reads every boon, turning its pages as the cursor moves", function()
    local sim = setup()
    local screen = ui.open_boon_info(sim)
    sim.host.tick(0.016, 0)
    eq(sim.spoken[#sim.spoken], "Bolt A, 1 of 4, Does A.")
    press(sim, "Down")
    press(sim, "Down")
    press(sim, "Down")
    eq(sim.spoken[#sim.spoken], "! Bolt D, 4 of 4, Does D.")
    eq(screen.StartingIndex, 4, "the page turned")
    press(sim, "Up")
    eq(sim.spoken[#sim.spoken], "! Bolt C, 3 of 4, Does C.")
    eq(screen.StartingIndex, 1, "and back")
    press(sim, "Right")
    eq(sim.spoken[#sim.spoken], "! Return, button", "page buttons are left out")
end)

test("the boon list says which required boons are owned, from the hover the mod runs", function()
    local sim = setup()
    ui.open_boon_info(sim)
    local G = sim.G
    G.HeroHasTrait = function(name)
        return name == "BoonB"
    end
    G.MouseOverBoonInfoItem = function(button)
        button.Screen.SelectedItem = button
        G.DestroyTextBox({ Id = 401 })
        if button.TraitData.Name == "BoonA" then
            G.CreateTextBox({ Id = 401, Text = "BoonInfo_OneOf" })
            G.CreateTextBox({ Id = 401, Text = "BoonInfo_BulletPoint", LuaKey = "TempTextData", LuaValue = { TraitName = "BoonB" } })
            G.CreateTextBox({ Id = 401, Text = "BoonInfo_BulletPoint", LuaKey = "TempTextData", LuaValue = { TraitName = "BoonC" } })
        end
    end
    sim.host.tick(0.016, 0)
    eq(sim.spoken[#sim.spoken], "Bolt A, 1 of 4, Does A. One of the following: Bolt B, owned, Bolt C")
    press(sim, "Down")
    eq(sim.spoken[#sim.spoken], "! Bolt B, 2 of 4, Does B.")
end)

test("a boon a prophecy asks for, not yet taken, says so as the game's picture does", function()
    local sim = setup()
    ui.open_boon_info(sim)
    local G = sim.G
    G.Keywords.QuestItem = "QuestItem"
    ui.TEXT.TraitQuestItem = { "{$Keywords.QuestItem}" }
    ui.TEXT.QuestItem = { "Fated Choice", "A Prophecy indicates you will choose this." }
    G.GameState.TraitsTaken = { BoonB = true }
    G.HasActiveQuestForName = function(name)
        return name == "BoonA" or name == "BoonB"
    end
    sim.host.tick(0.016, 0)
    eq(sim.spoken[#sim.spoken], "Bolt A, Fated Choice, 1 of 4, Does A.")
    press(sim, "Down")
    eq(sim.spoken[#sim.spoken], "! Bolt B, 2 of 4, Does B.", "taken already: no mark")
    ui.TEXT.TraitQuestItem, ui.TEXT.QuestItem = nil, nil
end)
