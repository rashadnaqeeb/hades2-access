-- The boon tray: each tab a list of items read from the details the game
-- pins on hover, switched with the game's MenuLeft and MenuRight controls;
-- before them, the mod's own Status tab.

local ui = dofile("tests/ui.lua")
local setup, press = ui.setup, ui.press

local SHIFT = 1

-- The tray during a run opens on Status; Tab shows the game's first tab,
-- Boons, which the game had shown beneath all along.
local function on_boons(sim)
    local screen = ui.open_trait_tray(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Tab")
    sim.host.tick(0.016, 0)
    return screen
end

test("the tray announces its tab and reads each item from its pin, the HUD's first", function()
    local sim = setup()
    on_boons(sim)
    eq(sim.spoken[#sim.spoken - 1], "! Boons, tab, 2 of 3")
    eq(sim.spoken[#sim.spoken], "Aspect of A, Rank V, Strikes are faster. Attack Speed: +40%, Swift as night. 1 of 4")
    press(sim, "Down")
    eq(sim.spoken[#sim.spoken], "! Moon Beam, Grants +5 upgrades. Luck boosted. From Selene. Her light. 2 of 4")
    press(sim, "Down")
    eq(sim.spoken[#sim.spoken], "! Bolt A, Rare, Does A. Sky-born. 3 of 4")
    press(sim, "Down")
    eq(sim.spoken[#sim.spoken], "! 0 Earth, 2 Water, 1 Air, 0 Fire, 0 Aether, 4 of 4")
end)

test("the tray's buttons leave out the tab and Exit buttons", function()
    local sim = setup()
    on_boons(sim)
    press(sim, "Right")
    eq(sim.spoken[#sim.spoken], "Aspect of A, Rank V, Strikes are faster. Attack Speed: +40%, Swift as night. 1 of 4",
        "no column of buttons beside the items")
end)

test("Tab and Shift+Tab press the game's MenuRight and MenuLeft, the player's way", function()
    local sim = setup()
    local screen = on_boons(sim)
    eq(sim.pressed, {}, "from Status to Boons, the game's tab is already shown")
    press(sim, "Tab")
    eq(sim.pressed, { "key 124" })
    sim.G.TraitTrayScreenNextCategory(screen)
    sim.host.tick(0.016, 0)
    press(sim, "Tab", SHIFT)
    eq(sim.pressed, { "key 124", "key 123" })
    sim.gamepad = true
    press(sim, "Tab", SHIFT)
    eq(sim.pressed[#sim.pressed], "button 9")
end)

test("a new tab is announced once it is built, starting at its top", function()
    local sim = setup()
    local screen = on_boons(sim)
    press(sim, "Down")
    sim.spoken = {}
    sim.switch_frames = 10
    sim.G.TraitTrayScreenNextCategory(screen)
    eq(sim.spoken, {}, "nothing while the old tab clears")
    sim.host.tick(0.016, 0)
    eq(table.concat(sim.spoken, " / "), "! Arcana, tab, 3 of 3 / The Card, Rank III, Restores Life.")
    sim.G.TraitTrayScreenPrevCategory(screen)
    sim.host.tick(0.016, 0)
    eq(sim.spoken[#sim.spoken - 1], "! Boons, tab, 2 of 3")
    eq(sim.spoken[#sim.spoken], "Aspect of A, Rank V, Strikes are faster. Attack Speed: +40%, Swift as night. 1 of 4",
        "back at the top, not where the cursor was")
end)

test("Tab is the game's only on screens with tabs", function()
    local sim = setup()
    ui.open_boons(sim)
    sim.host.tick(0.016, 0)
    ok(not sim.swallowed:find("k48:", 1, true), "a boon choice leaves Tab alone")
    ok(not sim.swallowed:find("b9", 1, true), "and its bumpers")
    sim.G.ActiveScreens.UpgradeChoice = nil
    sim.G.ActiveScreenOrder = {}
    ui.open_trait_tray(sim)
    sim.host.tick(0.016, 0)
    sim.host.tick(0.016, 0)
    ok(sim.swallowed:find("k48:0", 1, true) and sim.swallowed:find("k48:1", 1, true), sim.swallowed)
    ok(sim.swallowed:find("b9", 1, true) and sim.swallowed:find("b10", 1, true),
        "the tray's bumpers come to the mod, for its Status tab: " .. sim.swallowed)
end)

-- A hero partway through a run, for the Status tab.
local function mid_run(sim)
    local G = sim.G
    ui.TEXT.UI_RoomCount = { "{$Keywords.RoomAlt} {$CurrentRun.RunDepthCache}" }
    ui.TEXT.RoomAlt = { "Location" }
    ui.TEXT.Health = { "{!Icons.Health} Life" }
    ui.TEXT.Mana = { "{!Icons.Mana} Magick" }
    ui.TEXT.PlayerArmor = { "{!Icons.ArmorTotal} Armor" }
    ui.TEXT.Money_Short = { "Gold" }
    ui.TEXT.ExtraChance = { "{!Icons.ExtraChance} Death Defiance" }
    G.Keywords.RoomAlt = "RoomAlt"
    G.CurrentRun = { RunDepthCache = 12, NumRerolls = 1,
        Hero = { Health = 24.6, MaxHealth = 90, HealthBuffer = 10, Mana = 40.4, MaxMana = 120,
            LastStands = { {}, {} }, MaxLastStands = 3 } }
    G.GetTotalHeroTraitValue = function(name)
        return name == "MetaConversionUses" and 1 or 0
    end
    G.HeroHasTrait = function(name)
        return name == "MetaToRunMetaUpgrade"
    end
    G.GetHeroTrait = function()
        return { RarityMultiplier = 3 }
    end
    G.GetHeroMaxAvailableHealth = function()
        return 75
    end
    G.GetHeroMaxAvailableMana = function()
        return 100
    end
    G.GetResourceAmount = function(name)
        return name == "Money" and 150 or 0
    end
    G.IsHealthHidden = function()
        return false
    end
end

test("during a run the tray opens on Status: Life, Magick, Death Defiances, Gold, rerolls, transforms, Location",
    function()
        local sim = setup()
        mid_run(sim)
        ui.open_trait_tray(sim)
        sim.host.tick(0.016, 0)
        eq(sim.spoken[#sim.spoken - 1], "! Status, tab, 1 of 3")
        eq(sim.spoken[#sim.spoken], "Life 25/75, 10 Armor, 1 of 7")
        press(sim, "Down")
        eq(sim.spoken[#sim.spoken], "! Magick 40/100, 20 primed, 2 of 7")
        press(sim, "Down")
        eq(sim.spoken[#sim.spoken], "! Death Defiances 2/3, 3 of 7")
        press(sim, "Down")
        eq(sim.spoken[#sim.spoken], "! Gold 150, 4 of 7")
        press(sim, "Down")
        eq(sim.spoken[#sim.spoken], "! Rerolls 1, 5 of 7")
        press(sim, "Down")
        eq(sim.spoken[#sim.spoken], "! Transforms 1/3, 6 of 7")
        press(sim, "Down")
        eq(sim.spoken[#sim.spoken], "! Location 12, 7 of 7")
    end)

test("a Status line is read as it is now, and spoken again when it changes under the cursor", function()
    local sim = setup()
    mid_run(sim)
    ui.open_trait_tray(sim)
    sim.host.tick(0.016, 0)
    sim.G.CurrentRun.Hero.Health = 10
    press(sim, "Down")
    press(sim, "Up")
    eq(sim.spoken[#sim.spoken], "! Life 10/75, 10 Armor, 1 of 7")
    sim.host.tick(0.016, 0)
    sim.G.CurrentRun.Hero.Health = 30
    for _ = 1, 3 do
        sim.host.tick(0.016, 0)
    end
    eq(sim.spoken[#sim.spoken], "Life 30/75, 10 Armor")
end)

test("Status leaves out rerolls and transforms at none, and one Death Defiance is singular", function()
    local sim = setup()
    mid_run(sim)
    sim.G.CurrentRun.NumRerolls = 0
    sim.G.CurrentRun.Hero.LastStands, sim.G.CurrentRun.Hero.MaxLastStands = { {} }, 1
    sim.G.GetTotalHeroTraitValue = function()
        return 0
    end
    ui.open_trait_tray(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Down")
    press(sim, "Down")
    eq(sim.spoken[#sim.spoken], "! Death Defiance 1/1, 3 of 5")
    press(sim, "End")
    eq(sim.spoken[#sim.spoken], "! Location 12, 5 of 5", "no rerolls or transforms before it")
end)

test("Shift+Tab from the game's first tab returns to Status; from Status it lets the game wrap to its last", function()
    local sim = setup()
    mid_run(sim)
    on_boons(sim)
    eq(sim.spoken[#sim.spoken - 1], "! Boons, tab, 2 of 3")
    press(sim, "Tab", SHIFT)
    sim.host.tick(0.016, 0)
    eq(sim.pressed, {}, "the game's tab stays as it is")
    eq(sim.spoken[#sim.spoken - 1], "! Status, tab, 1 of 3")
    press(sim, "Tab", SHIFT)
    eq(sim.pressed, { "key 123" }, "the game wraps to its last tab")
end)

test("the bumpers reach Status too, pressing the game's own controls for its tabs", function()
    local sim = setup()
    mid_run(sim)
    ui.open_trait_tray(sim)
    sim.gamepad = true
    sim.host.tick(0.016, 0)
    ui.pad(sim, "button 10 down")
    ui.pad(sim, "button 10 up")
    sim.host.tick(0.016, 0)
    eq(sim.spoken[#sim.spoken - 1], "! Boons, tab, 2 of 3")
    ui.pad(sim, "button 10 down")
    ui.pad(sim, "button 10 up")
    eq(sim.pressed, { "button 10" }, "from Boons, the game's own next")
    ui.pad(sim, "button 9 down")
    ui.pad(sim, "button 9 up")
    sim.host.tick(0.016, 0)
    eq(sim.spoken[#sim.spoken - 1], "! Status, tab, 1 of 3")
end)

test("at the Crossroads there is no Status: the tray opens on the game's first tab", function()
    local sim = setup()
    mid_run(sim)
    sim.G.CurrentHubRoom = { Name = "Hub_Main" }
    ui.open_trait_tray(sim)
    sim.host.tick(0.016, 0)
    eq(sim.spoken[#sim.spoken - 1], "! Boons, tab, 1 of 2")
    press(sim, "Tab", SHIFT)
    eq(sim.pressed, { "key 123" }, "Shift+Tab is the game's own")
end)
