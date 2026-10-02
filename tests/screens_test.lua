-- The screen layer in a simulated game: a boon choice screen drawn with
-- text boxes, read and driven with keys as the player would.

local game = dofile("tests/sim.lua")

-- macOS key codes.
local KEY = { Down = 125, Up = 126, Right = 124, Left = 123, Return = 36, Space = 49, Escape = 53, S = 1 }

local TEXT = {
    MenuTitle = { "Boon of Zeus" },
    CloseBoonInfoScreen = { "Return" },
    ZeusQuote = { "Thunder answers." },
    Boon_Rare = { "Rare" },
    Boon_Common = { "Common" },
    ZeusStrike = { "Divine Strike", "Your attacks deal {#BoldFormat}{$TooltipData.ExtractData.Damage}{#Prev} {$Keywords.Echo} damage." },
    ZeusCast = { "Storm Cast", "Your cast strikes." },
    DamageStat = { "{!Icons.Bullet}Bonus damage:", "{$TooltipData.NewTotal1:P}" },
    StrikeFlavor = { "Sky-born." },
    Echo = { "Blitz", "Hits again after {$TooltipData.ExtractData.Delay} seconds." },
    WillReplace = { "Will replace {$PurchaseTraitData.TraitToReplace}" },
    OldBoon = { "Old Strike" },
    Boon_Reroll = { "Reroll" },
    Boon_Upgrade = { "Rarify" },
    BoonA = { "Bolt A", "Does A." },
    BoonB = { "Bolt B", "Does B." },
    BoonC = { "Bolt C", "Does C." },
    BoonD = { "Bolt D", "Does D." },
    BoonInfo_OneOf = { "One of the following:" },
    BoonInfo_BulletPoint = { "{$TempTextData.TraitName}" },
}

local function setup()
    local sim = game()
    local G = sim.G
    sim.calls = {}
    local function record(name)
        return function(args)
            sim.calls[#sim.calls + 1] = { name = name, args = args }
        end
    end
    G.CreateTextBox = record("CreateTextBox")
    G.ModifyTextBox = record("ModifyTextBox")
    G.DestroyTextBox = record("DestroyTextBox")
    G.Destroy = record("Destroy")
    G.SetAlpha = record("SetAlpha")
    G.TeleportCursor = record("TeleportCursor")
    G.PlaySound = record("PlaySound")
    G.IsUseable = function()
        return true
    end
    G.IsInputAllowed = function()
        return true
    end
    G.thread = function(fn, ...)
        fn(...)
    end
    G.CallFunctionName = function(name, screen, button)
        if type(G[name]) == "function" then
            return G[name](screen, button)
        end
        sim.calls[#sim.calls + 1] = { name = "pressed " .. name, args = button }
    end
    G.Keywords = { Echo = "Echo" }
    G.ActiveScreens = {}
    G.ActiveScreenOrder = {}
    G.Hades2AccessNative.game_text = function(_, id)
        local entry = TEXT[id]
        if entry then
            return entry[1], entry[2]
        end
    end
    sim.host.tick(0, 0)
    ok(sim.host.module, "module loaded: " .. table.concat(sim.logged, "\n"))
    return sim
end

local function open_boons(sim)
    local G = sim.G
    local data = { ExtractData = { Damage = 40, Delay = 2 }, NewTotal1 = 30 }
    local screen = {
        Name = "UpgradeChoice",
        KeepOpen = true,
        Components = {
            TitleText = { Id = 1 },
            FlavorText = { Id = 2 },
            PurchaseButton1 = { Id = 10, OnPressedFunctionName = "HandleUpgradeChoiceSelection", Index = 1 },
            PurchaseButton2 = { Id = 11, OnPressedFunctionName = "HandleUpgradeChoiceSelection", Index = 2 },
            RerollButton = { Id = 20, OnPressedFunctionName = "AttemptPanelReroll", X = 100, Y = 900 },
            RarifyButton = { Id = 21, OnPressedFunctionName = "UpgradeMouseOverUpgradeChoice", X = 100, Y = 850 },
        },
    }
    G.ActiveScreens.UpgradeChoice = screen
    G.ActiveScreenOrder[1] = "UpgradeChoice"
    G.ModifyTextBox({ Id = 1, Text = "MenuTitle" })
    G.ModifyTextBox({ Id = 2, Text = "ZeusQuote" })
    G.CreateTextBox({ Id = 10, Text = "Boon_Rare" })
    G.CreateTextBox({ Id = 10, Text = "ZeusStrike", LuaKey = "TooltipData", LuaValue = data })
    G.CreateTextBox({ Id = 10, Text = "ZeusStrike", UseDescription = true, LuaKey = "TooltipData", LuaValue = data })
    G.CreateTextBox({ Id = 10, Text = "DamageStat", LuaKey = "TooltipData", LuaValue = data })
    G.CreateTextBox({ Id = 10, Text = "DamageStat", UseDescription = true, LuaKey = "TooltipData", LuaValue = data })
    G.CreateTextBox({ Id = 10, Text = "StrikeFlavor" })
    G.CreateTextBox({ Id = 10, Text = "WillReplace", Color = { 0, 0, 0, 0 }, LuaKey = "PurchaseTraitData",
        LuaValue = { TraitToReplace = "OldBoon" } })
    G.CreateTextBox({ Id = 11, Text = "Boon_Common" })
    G.CreateTextBox({ Id = 11, Text = "ZeusCast", LuaKey = "TooltipData", LuaValue = {} })
    G.CreateTextBox({ Id = 11, Text = "ZeusCast", UseDescription = true, LuaKey = "TooltipData", LuaValue = {} })
    G.CreateTextBox({ Id = 20, Text = "Boon_Reroll" })
    G.CreateTextBox({ Id = 21, Text = "Boon_Upgrade" })
    G.SetAlpha({ Id = 21, Fraction = 0 })
    return screen
end

local function press(sim, key, mods)
    sim.events = { "key " .. KEY[key] .. " down " .. (mods or 0) .. " 0" }
    sim.host.tick(0.016, 0)
end

local function last_call(sim, name)
    for i = #sim.calls, 1, -1 do
        if sim.calls[i].name == name then
            return sim.calls[i].args
        end
    end
end

test("a boon screen is introduced and its first boon read in full", function()
    local sim = setup()
    open_boons(sim)
    sim.spoken = {}
    sim.host.tick(0.016, 0)
    eq(sim.spoken, {
        "! Boon of Zeus, Thunder answers.",
        "Divine Strike, Rare, Will replace Old Strike, 1 of 2, Your attacks deal 40 Blitz damage., Bonus damage: +30%, Sky-born.",
    })
    eq(last_call(sim, "TeleportCursor").DestinationId, 10)
end)

test("a screen still being built is not read until its input loop starts", function()
    local sim = setup()
    local screen = open_boons(sim)
    screen.KeepOpen = nil
    sim.spoken = {}
    sim.host.tick(0.016, 0)
    eq(sim.spoken, {})
    screen.KeepOpen = true
    sim.host.tick(0.016, 0)
    eq(sim.spoken[1], "! Boon of Zeus, Thunder answers.")
end)

test("destroying one named text box keeps the rest of the button's text", function()
    local sim = setup()
    open_boons(sim)
    sim.G.DestroyTextBox({ Id = 10, AffectText = "WillReplace" })
    sim.G.DestroyTextBox({ Id = 11, AffectText = "NeededPinBoonTooltip" })
    sim.spoken = {}
    sim.host.tick(0.016, 0)
    eq(sim.spoken[2], "Divine Strike, Rare, 1 of 2, Your attacks deal 40 Blitz damage., Bonus damage: +30%, Sky-born.")
end)

test("keyword definitions follow the readout after a pause, unless the cursor moves on", function()
    local sim = setup()
    open_boons(sim)
    sim.time = 20
    sim.host.tick(0.016, 0)
    local count = #sim.spoken
    sim.time = 22.8
    sim.host.tick(0.016, 0)
    eq(#sim.spoken, count, "not yet")
    sim.time = 23.1
    sim.host.tick(0.016, 0)
    eq(sim.spoken[#sim.spoken], "Blitz: Hits again after 2 seconds.")
    press(sim, "Up")
    press(sim, "Down")
    press(sim, "Up")
    count = #sim.spoken
    press(sim, "Down")
    sim.time = 26.5
    sim.host.tick(0.016, 0)
    eq(#sim.spoken, count + 1, "the boon moved to has no keywords, and the one left behind is cancelled")
end)

test("arrows move between boons and the game's cursor follows", function()
    local sim = setup()
    open_boons(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Down")
    eq(sim.spoken[#sim.spoken], "! Storm Cast, Common, 2 of 2, Your cast strikes.")
    eq(last_call(sim, "TeleportCursor").DestinationId, 11)
    ok(sim.swallowed:find("k125:0", 1, true), "the arrow is kept from the game")
end)

test("Enter presses the boon the game's way", function()
    local sim = setup()
    open_boons(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Return")
    eq(last_call(sim, "pressed HandleUpgradeChoiceSelection").Id, 10)
end)

test("W, A, S, D and Space work as the arrows and Enter; Escape is the game's", function()
    local sim = setup()
    open_boons(sim)
    sim.host.tick(0.016, 0)
    press(sim, "S")
    eq(sim.spoken[#sim.spoken], "! Storm Cast, Common, 2 of 2, Your cast strikes.")
    press(sim, "Space")
    eq(last_call(sim, "pressed HandleUpgradeChoiceSelection").Id, 11)
    ok(not sim.swallowed:find("k" .. KEY.Escape .. ":", 1, true), sim.swallowed)
end)

test("the fallback speaks the panel a hover fills", function()
    local sim = setup()
    local G = sim.G
    G.TeleportCursor = function(args)
        if args.DestinationId == 31 then
            G.ModifyTextBox({ Id = 40, Text = "ZeusCast", UseDescription = true })
        end
    end
    G.ActiveScreens.KeepsakeRack = {
        Name = "KeepsakeRack",
        KeepOpen = true,
        Components = {
            TitleText = { Id = 39, X = 0, Y = 0 },
            First = { Id = 30, OnPressedFunctionName = "Equip", X = 10, Y = 100 },
            Second = { Id = 31, OnPressedFunctionName = "Equip", X = 20, Y = 100 },
            InfoBoxDescription = { Id = 40, X = 500, Y = 500 },
        },
    }
    G.ActiveScreenOrder[1] = "KeepsakeRack"
    G.ModifyTextBox({ Id = 39, Text = "MenuTitle" })
    G.CreateTextBox({ Id = 30, Text = "Boon_Rare" })
    G.CreateTextBox({ Id = 31, Text = "Boon_Common" })
    sim.host.tick(0.016, 0)
    eq(sim.spoken, { "! Boon of Zeus", "Rare, button, 1 of 2" })
    press(sim, "Down")
    eq(sim.spoken[#sim.spoken], "! Common, button, 2 of 2, Your cast strikes.")
end)

test("the screen's other buttons are a list to the right of the boons", function()
    local sim = setup()
    open_boons(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Down")
    press(sim, "Down")
    eq(sim.spoken[#sim.spoken], "! Storm Cast, Common, 2 of 2, Your cast strikes.", "down stays in the boons")
    press(sim, "Right")
    eq(sim.spoken[#sim.spoken], "! Reroll, button")
    press(sim, "Return")
    eq(last_call(sim, "pressed AttemptPanelReroll").Id, 20)
    press(sim, "Left")
    eq(sim.spoken[#sim.spoken], "! Storm Cast, Common, 2 of 2, Your cast strikes.")
end)

test("rarify is listed while the game shows it, and leaves the cursor on the boon", function()
    local sim = setup()
    open_boons(sim)
    sim.host.tick(0.016, 0)
    press(sim, "Right")
    eq(sim.spoken[#sim.spoken], "! Reroll, button", "hidden rarify is not listed")
    press(sim, "Left")
    sim.G.SetAlpha({ Id = 21, Fraction = 1 })
    for _ = 1, 8 do
        sim.host.tick(0.016, 0)
    end
    press(sim, "Right")
    eq(sim.spoken[#sim.spoken], "! Reroll, button, 2 of 2", "back where the cursor was in that list")
    press(sim, "Up")
    eq(sim.spoken[#sim.spoken], "! Rarify, button, 1 of 2")
    eq(last_call(sim, "TeleportCursor").DestinationId, 10, "the game's cursor stays on the boon")
end)

local function pad(sim, line)
    sim.events = { line }
    sim.host.tick(0.016, 0)
end

test("the d-pad, the left stick and the bottom face button drive the screen", function()
    local sim = setup()
    open_boons(sim)
    sim.host.tick(0.016, 0)
    for _, item in ipairs({ "b11", "b12", "b13", "b14", "b0", "a0", "a1" }) do
        ok((" " .. sim.swallowed .. " "):find(" " .. item .. " ", 1, true), item .. " taken: " .. sim.swallowed)
    end
    pad(sim, "button 12 down")
    eq(sim.spoken[#sim.spoken], "! Storm Cast, Common, 2 of 2, Your cast strikes.")
    pad(sim, "button 12 up")
    pad(sim, "axis 1 - down")
    eq(sim.spoken[#sim.spoken]:sub(1, 15), "! Divine Strike")
    pad(sim, "axis 1 - up")
    pad(sim, "button 0 down")
    eq(last_call(sim, "pressed HandleUpgradeChoiceSelection").Id, 10)
end)

test("a held d-pad direction repeats after a pause", function()
    local sim = setup()
    local screen = open_boons(sim)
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

test("without a screen the controller is the game's", function()
    local sim = setup()
    sim.host.tick(0.016, 0)
    ok(not sim.swallowed:find("b", 1, true) and not sim.swallowed:find("a", 1, true), sim.swallowed)
end)

-- A boon list of four boons shown three to a page, its page functions
-- rebuilding the entries as the game's do.
local function open_boon_info(sim)
    local G = sim.G
    local next_id = 500
    local screen = {
        Name = "BoonInfo", KeepOpen = true, StartingIndex = 1, NumPerPage = 3,
        TraitList = { "BoonA", "BoonB", "BoonC", "BoonD" }, TraitContainers = {},
        Components = {
            TitleText = { Id = 400 },
            RequirementsText = { Id = 401 },
            CloseButton = { Id = 402, OnPressedFunctionName = "CloseBoonInfoScreen", X = 100, Y = 900 },
            PageUp = { Id = 403, OnPressedFunctionName = "BoonInfoScreenPrevious", X = 100, Y = 100 },
            PageDown = { Id = 404, OnPressedFunctionName = "BoonInfoScreenNext", X = 100, Y = 800 },
        },
    }
    local function build_page()
        -- As the game does: old entries are destroyed but stay in the list.
        for _, old in ipairs(screen.TraitContainers) do
            G.Destroy({ Ids = { old.PurchaseButton.Id, old.TitleBox.Id } })
        end
        for i = screen.StartingIndex, math.min(screen.StartingIndex + 2, #screen.TraitList) do
            local name = screen.TraitList[i]
            next_id = next_id + 2
            local container = {
                TraitName = name,
                PurchaseButton = { Id = next_id, TraitData = { Name = name }, Screen = screen,
                    OnMouseOverFunctionName = "MouseOverBoonInfoItem" },
                TitleBox = { Id = next_id + 1 },
            }
            screen.TraitContainers[#screen.TraitContainers + 1] = container
            G.CreateTextBox({ Id = next_id + 1, Text = name })
            G.CreateTextBox({ Id = next_id, Text = name, UseDescription = true })
        end
    end
    G.BoonInfoScreenNext = function(s)
        s.StartingIndex = s.StartingIndex + 3
        build_page()
    end
    G.BoonInfoScreenPrevious = function(s)
        s.StartingIndex = s.StartingIndex - 3
        build_page()
    end
    build_page()
    G.ModifyTextBox({ Id = 400, Text = "MenuTitle" })
    G.CreateTextBox({ Id = 402, Text = "CloseBoonInfoScreen" })
    G.ActiveScreens.BoonInfo = screen
    G.ActiveScreenOrder[#G.ActiveScreenOrder + 1] = "BoonInfo"
    return screen
end

test("the boon list reads every boon, turning its pages as the cursor moves", function()
    local sim = setup()
    local screen = open_boon_info(sim)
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
    open_boon_info(sim)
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
    eq(sim.spoken[#sim.spoken], "Bolt A, 1 of 4, Does A., One of the following:, Bolt B, owned, Bolt C")
    press(sim, "Down")
    eq(sim.spoken[#sim.spoken], "! Bolt B, 2 of 4, Does B.")
end)

test("the pause menu takes the keys back", function()
    local sim = setup()
    open_boons(sim)
    sim.host.tick(0.016, 0)
    sim.G.SessionMapState = { IsPaused = true }
    sim.host.tick(0.016, 0)
    sim.host.tick(0.016, 0)
    ok(not sim.swallowed:find("k125", 1, true), "arrows go to the game: " .. sim.swallowed)
end)
