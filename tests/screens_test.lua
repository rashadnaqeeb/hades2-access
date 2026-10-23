-- The screen manager and its input in a simulated game: which screen has
-- the cursor, the fallback reader, and the keys and controller.

local ui = dofile("tests/ui.lua")
local setup, press, pad, last_call = ui.setup, ui.press, ui.pad, ui.last_call

test("a screen still being built is not read until its input loop starts", function()
    local sim = setup()
    local screen = ui.open_boons(sim)
    screen.KeepOpen = nil
    sim.spoken = {}
    sim.host.tick(0.016, 0)
    eq(sim.spoken, {})
    screen.KeepOpen = true
    sim.host.tick(0.016, 0)
    eq(sim.spoken[1], "! Boon of Zeus, Thunder answers.")
end)

test("the fallback speaks the panel a hover fills", function()
    local sim = setup()
    local G = sim.G
    G.TeleportCursor = function(args)
        if args.DestinationId == 31 then
            G.ModifyTextBox({ Id = 40, Text = "ZeusCast", UseDescription = true })
        end
    end
    G.ActiveScreens.UnadaptedScreen = {
        Name = "UnadaptedScreen",
        KeepOpen = true,
        Components = {
            TitleText = { Id = 39, X = 0, Y = 0 },
            First = { Id = 30, OnPressedFunctionName = "Equip", X = 10, Y = 100 },
            Second = { Id = 31, OnPressedFunctionName = "Equip", X = 20, Y = 100 },
            InfoBoxDescription = { Id = 40, X = 500, Y = 500 },
        },
    }
    G.ActiveScreenOrder[1] = "UnadaptedScreen"
    G.ModifyTextBox({ Id = 39, Text = "MenuTitle" })
    G.CreateTextBox({ Id = 30, Text = "Boon_Rare" })
    G.CreateTextBox({ Id = 31, Text = "Boon_Common" })
    sim.host.tick(0.016, 0)
    eq(sim.spoken, { "! Boon of Zeus", "Rare, button, 1 of 2" })
    press(sim, "Down")
    eq(sim.spoken[#sim.spoken], "! Common, button, Your cast strikes. 2 of 2")
end)

test("W, A, S, D and Space work as the arrows and Enter; Escape is the game's", function()
    local sim = setup()
    ui.open_boons(sim)
    sim.host.tick(0.016, 0)
    press(sim, "S")
    eq(sim.spoken[#sim.spoken], "! Storm Cast, Common, Your cast strikes. 2 of 2")
    press(sim, "Space")
    eq(last_call(sim, "pressed HandleUpgradeChoiceSelection").Id, 11)
    ok(not sim.swallowed:find("k" .. ui.KEY.Escape .. ":", 1, true), sim.swallowed)
end)

test("the d-pad, the left stick and the bottom face button drive the screen", function()
    local sim = setup()
    ui.open_boons(sim)
    sim.host.tick(0.016, 0)
    for _, item in ipairs({ "b11", "b12", "b13", "b14", "b0", "a0", "a1" }) do
        ok((" " .. sim.swallowed .. " "):find(" " .. item .. " ", 1, true), item .. " taken: " .. sim.swallowed)
    end
    pad(sim, "button 12 down")
    eq(sim.spoken[#sim.spoken], "! Storm Cast, Common, Your cast strikes. 2 of 2")
    pad(sim, "button 12 up")
    pad(sim, "axis 1 - down")
    eq(sim.spoken[#sim.spoken]:sub(1, 15), "! Divine Strike")
    pad(sim, "axis 1 - up")
    pad(sim, "button 0 down")
    eq(last_call(sim, "pressed HandleUpgradeChoiceSelection").Id, 10)
end)

test("a held d-pad direction repeats after a pause", function()
    local sim = setup()
    local screen = ui.open_boons(sim)
    screen.Components.PurchaseButton3 = { Id = 12, OnPressedFunctionName = "HandleUpgradeChoiceSelection", Index = 3 }
    sim.G.CreateTextBox({ Id = 12, Text = "Boon_Common" })
    sim.G.CreateTextBox({ Id = 12, Text = "ZeusCast", LuaKey = "TooltipData", LuaValue = {} })
    sim.time = 10
    sim.host.tick(0.016, 0)
    pad(sim, "button 12 down")
    eq(sim.spoken[#sim.spoken]:sub(1, 3), "! S", "the press moves at once")
    local count = #sim.spoken
    sim.time = 10.2
    sim.host.tick(0.016, 0)
    eq(#sim.spoken, count, "no repeat before the pause")
    sim.time = 10.5
    sim.host.tick(0.016, 0)
    eq(#sim.spoken, count + 1, "repeats once held")
    eq(sim.spoken[#sim.spoken]:sub(-6), "3 of 3")
    pad(sim, "button 12 up")
    sim.time = 11
    sim.host.tick(0.016, 0)
    eq(#sim.spoken, count + 1, "stops when released")
end)

test("without a screen the controller is the game's but for the teleport list's d-pad down", function()
    local sim = setup()
    sim.host.tick(0.016, 0)
    eq(sim.swallowed:gsub("k%d+:%d+ ?", ""):gsub(" $", ""), "b12")
end)

test("while the game shows a screen the mod does not read, d-pad down is the game's", function()
    local sim = setup()
    sim.G.AreScreensActive = function()
        return true
    end
    sim.host.tick(0.016, 0)
    ok(not sim.swallowed:find("b", 1, true), sim.swallowed)
end)

test("the pause menu takes the keys back", function()
    local sim = setup()
    ui.open_boons(sim)
    sim.host.tick(0.016, 0)
    sim.G.SessionMapState = { IsPaused = true }
    sim.host.tick(0.016, 0)
    sim.host.tick(0.016, 0)
    ok(not sim.swallowed:find("k125", 1, true), "arrows go to the game: " .. sim.swallowed)
end)

local function logged_count(sim, fragment)
    local count = 0
    for _, line in ipairs(sim.logged) do
        if line:find(fragment, 1, true) then
            count = count + 1
        end
    end
    return count
end

test("an adapter that fails is reported once and its screen read by the fallback", function()
    local sim = setup()
    local screen = ui.open_boons(sim)
    screen.Components.PurchaseButton1.Data = { Name = "ZeusStrike" }
    sim.G.TraitData = setmetatable({}, { __index = function()
        error("broken trait data")
    end })
    for _ = 1, 10 do
        sim.host.tick(0.016, 0)
    end
    eq(logged_count(sim, "screen UpgradeChoice (UpgradeChoice)"), 1, table.concat(sim.logged, "\n"))
    press(sim, "Down")
    ok(sim.spoken[#sim.spoken]:find("^! Rare, Divine Strike.* button, .*, 2 of 3$"), "the fallback reads on: "
        .. sim.spoken[#sim.spoken])
end)

test("a failing stage of the tick leaves the keys working", function()
    local sim = setup()
    ui.open_boons(sim)
    sim.host.tick(0.016, 0)
    sim.G.GetLanguage = function()
        error("language broke")
    end
    press(sim, "Down")
    eq(sim.spoken[#sim.spoken], "! Storm Cast, Common, Your cast strikes. 2 of 2")
    eq(logged_count(sim, "language broke"), 1)
end)

test("an icon is spoken as the game's words for it, which show the icon too", function()
    local sim = setup()
    local G = sim.G
    G.ActiveScreens.Shop = {
        Name = "Shop",
        KeepOpen = true,
        Components = { Heal = { Id = 60, OnPressedFunctionName = "Buy", X = 0, Y = 0 } },
    }
    G.ActiveScreenOrder[1] = "Shop"
    G.CreateTextBox({ Id = 60, Text = "HealButton" })
    sim.spoken = {}
    sim.host.tick(0.016, 0)
    eq(sim.spoken[1], "Restore 10 Life, button")
end)

test("an icon the mod does not name is spoken as one drawn with the same picture", function()
    local sim = setup()
    local G = sim.G
    G.IconData = {
        FireNoTooltip = { TexturePath = "GUI\\Icons\\Element_Fire_Text" },
        AllElementsBoonHack = { TexturePath = "GUI\\Icons\\Element_Fire_Text" },
    }
    G.ActiveScreens.Shop = {
        Name = "Shop",
        KeepOpen = true,
        Components = { Boon = { Id = 61, OnPressedFunctionName = "Buy", X = 0, Y = 0 } },
    }
    G.ActiveScreenOrder[1] = "Shop"
    G.CreateTextBox({ Id = 61, Text = "AnyElement" })
    sim.spoken = {}
    sim.host.tick(0.016, 0)
    eq(sim.spoken[1], "Have 8 Earth or 8 Fire, button")
end)

test("a screen that never becomes ready is logged once, by name", function()
    local sim = setup()
    local G = sim.G
    G.ActiveScreens.Unbuilt = { Name = "Unbuilt", Components = {} }
    G.ActiveScreenOrder[1] = "Unbuilt"
    local function warnings()
        local count = 0
        for _, line in ipairs(sim.logged) do
            if line:find("screen Unbuilt is open but not ready", 1, true) then
                count = count + 1
            end
        end
        return count
    end
    sim.time = 10
    sim.host.tick(0.016, 0)
    sim.time = 12
    sim.host.tick(0.016, 0)
    eq(warnings(), 0)
    sim.time = 13
    sim.host.tick(0.016, 0)
    sim.time = 20
    sim.host.tick(0.016, 0)
    eq(warnings(), 1)
end)

test("Home and End go to the top and bottom of a screen", function()
    local sim = setup()
    ui.open_keepsake_rack(sim)
    sim.host.tick(0.016, 0)
    press(sim, "End")
    eq(sim.spoken[#sim.spoken], "! (Empty Slot), Give someone a gift to earn this Keepsake.")
    press(sim, "Home")
    eq(sim.spoken[#sim.spoken]:sub(1, 15), "! Gorgon Amulet")
end)

test("the fallback leaves out a screen's Exit, but keeps a choice bound to Cancel", function()
    local sim = setup()
    local G = sim.G
    ui.TEXT.TradeScreen_Decline = { "{CN} DECLINE" }
    G.ActiveScreens.UnadaptedScreen = {
        Name = "UnadaptedScreen",
        KeepOpen = true,
        Components = {
            Accept = { Id = 50, OnPressedFunctionName = "Accept", X = 10, Y = 100 },
            Decline = { Id = 51, OnPressedFunctionName = "Decline", ControlHotkeys = { "Cancel" }, X = 20, Y = 100 },
            CloseButton = { Id = 52, OnPressedFunctionName = "Close", ControlHotkeys = { "Cancel" }, X = 30, Y = 100 },
        },
    }
    G.ActiveScreenOrder[1] = "UnadaptedScreen"
    G.CreateTextBox({ Id = 50, Text = "Boon_Rare" })
    G.CreateTextBox({ Id = 51, Text = "TradeScreen_Decline" })
    G.CreateTextBox({ Id = 52, Text = "Menu_Exit" })
    sim.host.tick(0.016, 0)
    press(sim, "Down")
    eq(sim.spoken[#sim.spoken], "! Escape DECLINE, button, 2 of 2")
    press(sim, "Down")
    eq(sim.spoken[#sim.spoken], "! Escape DECLINE, button, 2 of 2", "Exit is left out")
end)

-- A screen of two buttons; pressing the first takes it away, as a shop
-- takes away a ware bought.
local function vanishing(sim)
    local G = sim.G
    G.Take = function(screen)
        screen.Components.First = nil
    end
    G.ActiveScreens.UnadaptedScreen = {
        Name = "UnadaptedScreen",
        KeepOpen = true,
        Components = {
            First = { Id = 60, OnPressedFunctionName = "Take", X = 10, Y = 100 },
            Second = { Id = 61, OnPressedFunctionName = "Take", X = 20, Y = 100 },
        },
    }
    G.ActiveScreenOrder[1] = "UnadaptedScreen"
    G.CreateTextBox({ Id = 60, Text = "Boon_Rare" })
    G.CreateTextBox({ Id = 61, Text = "Boon_Common" })
    sim.host.tick(0.016, 0)
end

test("a button pressed away as its screen closes is followed by nothing", function()
    local sim = setup()
    vanishing(sim)
    press(sim, "Return")
    local count = #sim.spoken
    sim.host.tick(0.016, 0)
    sim.G.ActiveScreens.UnadaptedScreen = nil
    sim.G.ActiveScreenOrder[1] = nil
    for _ = 1, 5 do
        sim.host.tick(0.016, 0)
    end
    eq(#sim.spoken, count)
end)

test("a button pressed away on a screen that stays says where focus went, two frames on", function()
    local sim = setup()
    vanishing(sim)
    press(sim, "Return")
    local count = #sim.spoken
    sim.host.tick(0.016, 0)
    eq(#sim.spoken, count, "held")
    for _ = 1, 3 do
        sim.host.tick(0.016, 0)
    end
    eq(sim.spoken[#sim.spoken], "Common, button")
end)
