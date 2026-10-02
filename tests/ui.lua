-- Fixtures for the screen tests: a simulated game with the module loaded,
-- the game text its screens use, screens drawn with text boxes as the
-- game draws them, and keys and controller input as the player gives them.
-- Load with dofile("tests/ui.lua").

local game = dofile("tests/sim.lua")

local ui = {}

-- macOS key codes.
ui.KEY = { Down = 125, Up = 126, Right = 124, Left = 123, Return = 36, Space = 49, Escape = 53, S = 1,
    Backspace = 51 }

ui.TEXT = {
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
    Health = { "{!Icons.Health} Life" },
    HealButton = { "Restore 10{!Icons.Health}" },
    NPC_Hecate_01 = { "Hecate", "Witch of the Crossroads" },
    Hecate_0001 = { "Focus, Melinoë." },
    Hecate_0002 = { "Again." },
    Choice_Accept = { "{CF} GO TO HER" },
    Choice_Decline = { "{CN} HOLD OFF" },
}

-- The game's Confirm and Cancel controls: Enter and Escape, A and B.
ui.CONTROLS = "Confirm\t{CF}\t127\t\t50\t\nCancel\t{CN}\t0\t\t51\t"


function ui.setup()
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
    sim.options = {}
    G.GetConfigOptionValue = function(args)
        return sim.options[args.Name]
    end
    sim.pressed = {}
    G.Hades2AccessNative.press_key = function(code)
        sim.pressed[#sim.pressed + 1] = "key " .. code
    end
    G.Hades2AccessNative.press_button = function(button)
        sim.pressed[#sim.pressed + 1] = "button " .. button
    end
    sim.controls = ui.CONTROLS
    -- A line of a conversation, drawn as the game's DisplayTextLine draws
    -- it (the waits for the player left out).
    local next_id = 900
    G.DisplayTextLine = function(screen, _, line)
        if line.Append then
            G.ModifyTextBox({ Id = screen.BackgroundId, Text = line.Text, RawText = line.RawText, Append = true })
            return
        end
        G.Destroy({ Ids = { screen.BackgroundId, screen.NameplateId, screen.NameplateDescriptionId } })
        screen.NameplateId, screen.NameplateDescriptionId = nil, nil
        next_id = next_id + 3
        screen.BackgroundId = next_id
        if line.Speaker then
            screen.NameplateId, screen.NameplateDescriptionId = next_id + 1, next_id + 2
            G.CreateTextBox({ Id = screen.NameplateId, Text = line.Speaker })
            G.CreateTextBox({ Id = screen.NameplateDescriptionId, Text = line.Speaker, UseDescription = true })
        end
        G.CreateTextBox({ Id = screen.BackgroundId, Text = line.Text, RawText = line.RawText })
        screen.ChoiceIds = {}
        for k, choice in ipairs(line.Choices or {}) do
            local id = next_id + 100 + k
            G.CreateTextBox({ Id = id, Text = choice })
            screen.ChoiceIds[#screen.ChoiceIds + 1] = id
        end
    end
    G.Keywords = { Echo = "Echo" }
    G.ActiveScreens = {}
    G.ActiveScreenOrder = {}
    G.Hades2AccessNative.game_text = function(_, id)
        local entry = ui.TEXT[id]
        if entry then
            return entry[1], entry[2]
        end
    end
    sim.host.tick(0, 0)
    assert(sim.host.module, "module loaded: " .. table.concat(sim.logged, "\n"))
    return sim
end

-- A boon choice: two boons, a reroll button and a rarify button the game
-- has faded out.
function ui.open_boons(sim)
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

-- A conversation, as PlayTextLines opens it, before its first line.
function ui.open_dialog(sim)
    local G = sim.G
    local screen = {
        Name = "Dialog",
        ChoiceIds = {},
        ComponentData = {
            ChoiceButtons = {
                { X = 1350, Data = { ControlHotkeys = { "Cancel" } } },
                { X = 950, Data = { ControlHotkeys = { "Confirm" } } },
            },
        },
    }
    G.ActiveScreens.Dialog = screen
    G.ActiveScreenOrder[#G.ActiveScreenOrder + 1] = "Dialog"
    return screen
end

-- Shows a line: { Cue, Speaker, Text (a text id), RawText, Append,
-- Choices (text ids) }.
function ui.line(sim, screen, line)
    sim.G.DisplayTextLine(screen, {}, line)
    sim.host.tick(0.016, 0)
end

function ui.press(sim, key, mods)
    sim.events = { "key " .. ui.KEY[key] .. " down " .. (mods or 0) .. " 0" }
    sim.host.tick(0.016, 0)
end

function ui.last_call(sim, name)
    for i = #sim.calls, 1, -1 do
        if sim.calls[i].name == name then
            return sim.calls[i].args
        end
    end
end

function ui.pad(sim, line)
    sim.events = { line }
    sim.host.tick(0.016, 0)
end

-- A boon list of four boons shown three to a page, its page functions
-- rebuilding the entries as the game's do.
function ui.open_boon_info(sim)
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

return ui
