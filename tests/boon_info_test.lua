-- The boon list behind Offerings and the Codex: every boon in one list,
-- its pages turned as the cursor moves.

local ui = dofile("tests/ui.lua")
local setup, press = ui.setup, ui.press

test("the boon list reads every boon, turning its pages as the cursor moves", function()
    local sim = setup()
    local screen = ui.open_boon_info(sim)
    sim.host.tick(0.016, 0)
    eq(sim.spoken[#sim.spoken], "Bolt A, Does A. 1 of 4")
    press(sim, "Down")
    press(sim, "Down")
    press(sim, "Down")
    eq(sim.spoken[#sim.spoken], "! Bolt D, Does D. 4 of 4")
    eq(screen.StartingIndex, 4, "the page turned")
    press(sim, "Up")
    eq(sim.spoken[#sim.spoken], "! Bolt C, Does C. 3 of 4")
    eq(screen.StartingIndex, 1, "and back")
    press(sim, "Right")
    eq(sim.spoken[#sim.spoken], "! Return, button", "page buttons are left out")
end)

test("the boon list says which required boons are owned, and nothing for none", function()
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
        else
            G.CreateTextBox({ Id = 401, Text = "BoonInfo_NoRequirements" })
        end
    end
    sim.host.tick(0.016, 0)
    eq(sim.spoken[#sim.spoken], "Bolt A, Does A. requires One of the following: Bolt B, owned, Bolt C, 1 of 4")
    press(sim, "Down")
    eq(sim.spoken[#sim.spoken], "! Bolt B, Does B. 2 of 4")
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
    eq(sim.spoken[#sim.spoken], "Bolt A, Fated Choice, Does A. 1 of 4")
    press(sim, "Down")
    eq(sim.spoken[#sim.spoken], "! Bolt B, Does B. 2 of 4", "taken already: no mark")
    ui.TEXT.TraitQuestItem, ui.TEXT.QuestItem = nil, nil
end)
