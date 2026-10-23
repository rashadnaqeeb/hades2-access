-- Fixtures for the screen tests: a simulated game with the module loaded,
-- the game text its screens use, screens drawn with text boxes as the
-- game draws them, and keys and controller input as the player gives them.
-- Load with dofile("tests/ui.lua").

local game = dofile("tests/sim.lua")

local ui = {}

-- macOS key codes.
ui.KEY = { Down = 125, Up = 126, Right = 124, Left = 123, Return = 36, Space = 49, Escape = 53, S = 1,
    Backspace = 51, Tab = 48, M = 46, Home = 115, End = 119 }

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
    BoonInfo_NoRequirements = { "(None In Particular)" },
    BoonInfo_BulletPoint = { "{$TempTextData.TraitName}" },
    Health = { "{!Icons.Health} Life" },
    HealButton = { "Restore 10{!Icons.Health}" },
    NPC_Hecate_01 = { "Hecate", "Witch of the Crossroads" },
    Hecate_0001 = { "Focus, Melinoë." },
    Hecate_0002 = { "Again." },
    Choice_Accept = { "{CF} GO TO HER" },
    Choice_Decline = { "{CN} HOLD OFF" },
    TraitTray_Category_Traits = { "Boons" },
    TraitTray_Category_OverflowTraits = { "Boons, Extra" },
    TraitTray_Category_MetaUpgrades = { "Arcana" },
    AspectA = { "Aspect of A", "Strikes are faster." },
    TraitLevel_AspectLvl5 = { "Rank V" },
    SpeedStat = { "Attack Speed:", "+40%" },
    AspectFlavor = { "Swift as night." },
    KeepsakeA = { "Moon Beam", "Grants +5 upgrades." },
    KeepsakeSignoff = { "From {#AwardMaxFormat}Selene{#Prev}{!Icons.ObjectiveSeparatorDark}Her light." },
    LuckNote = { "Boosted Luck", "Luck boosted." },
    CardA = { "The Card", "Restores Life." },
    MetaRank3 = { "{!Icons.MetaRank3_Icon}" },
    ShrineLevel3 = { "Rank III" },
    Earth = { "Earth" }, Water = { "Water" }, Air = { "Air" }, Fire = { "Fire" }, Aether = { "Aether" },
    Menu_Exit = { "{CN} EXIT" },
    Menu_NextCategory = { "{MR} NEXT" },
    Menu_PrevCategory = { "{ML} PREVIOUS" },
    SpellScreenMenu_Title = { "Selene's Gift" },
    HexA = { "Twilight Curse", "Turn foes into sheep." },
    HexB = { "Lunar Ray", "Fire a beam." },
    HexDuration = { "Duration:", "{$TooltipData.Duration} Sec." },
    MoonBonus = { "Bonus Path of Stars point" },
    TalentScreenMenu_Title = { "Path of Stars" },
    TraitLevel_TalentLvl1 = { "Minor" },
    TraitLevel_TalentLvl3 = { "Major" },
    StarA = { "Quick Spell", "Charges faster." },
    StarB = { "Long Curse", "Lasts longer." },
    StarC = { "Big Curse", "Bigger." },
    StarD = { "Fast Curse", "Faster." },
    StarE = { "Keen Curse", "Sharper." },
    StarF = { "Odd Curse", "Stranger." },
    StarG = { "Final Curse", "Ends it." },
    AwardMenu_Title = { "Keepsakes" },
    UnknownAward = { "(Empty Slot)", "Give someone a gift to earn this Keepsake." },
    Menu_SaveKeepsake = { "PRIORITIZE" },
    KeepsakeRank3 = { "Rank III" },
    KeepsakeG = { "Gorgon Amulet", "Athena may appear." },
    KeepsakeC = { "Gold Purse", "Gain Gold." },
    InactiveTip = { "", "Inactive" },
    Keepsake_Level_Progress = { "Clear {$TempTextData.Chambers} Encounters with this to rank up!" },
    Keepsake_Level_Progress_Max = { " " },
    ArcanaA = { "The Sorceress", "Moves are faster." },
    ArcanaAUp = { "", "Moves are much faster." },
    ArcanaB = { "The Huntress", "Strikes harder." },
    ArcanaC = { "The Moon", "Hex charges." },
    MoonAwakening = { "Awakening: Activate {$TooltipData.Requirement} Cards." },
    MetaRank1 = { "{!Icons.MetaRank1_Icon}" },
    MetaRank2 = { "{!Icons.MetaRank2_Icon}" },
    ShrineLevel1 = { "Rank I" },
    ShrineLevel2 = { "Rank II" },
    MetaUpgrade_Hidden = { "Unlock an adjacent Card to reveal this" },
    Max_MetaUpgrade = { "MAX" },
    MetaCardPointsCommon = { "Ashes" },
    CardUpgradePoints = { "Moon Dust" },
    MetaUpgradeMem_UpgradeMode = { "{CF} INSIGHTS" },
    MetaUpgradeMem_ExitUpgradeMode = { "{CF} RETURN" },
    WeaponShop_Weapons = { "Nocturnal Arms" },
    WeaponShop_Tools = { "Gathering Tools" },
    WeaponPointsRare = { "Nightmare" },
    WeaponPointsRare_Short = { "N·mare" },
    WareA = { "Witch's Staff", "A staff." },
    WareB = { "Sister Blades", "Blades." },
    WareC = { "Umbral Flames", "Flames." },
    VowA = { "Vow of Pain", "Foes deal +{$MetaUpgradeData.VowA.DisplayValue}% damage." },
    VowB = { "Vow of Wards", "Foes have Barrier." },
    ShrineLevel0 = { "Inactive" },
    ShrinePoints = { "Fear" },
    ShrineScreen_ActivePoints = { "{$GameState.SpentShrinePointsCache}{!Icons.ShrinePoint}" },
    DecorA = { "Charm, Avian", "Extra Decor: Beaked embellishment." },
    DecorA_Flavor = { "", "The raven is a portent." },
    DecorB = { "Dais, Stone", "Plain Decor: Stone platform." },
    DecorC = { "Dais, Morbid", "Alt Decor: Chthonic platform." },
    CosmeticsPoints = { "Kudos" },
    PackageBountyDefault = { "The Chaos Trials", "Within the Stone are ways to influence reality." },
    TrialA = { "Trial of Vigor", "Scour the depths of Oceanus." },
    TrialA_Short = { "Trial of Vigor" },
    TrialB = { "Trial of Origin", "Cleanse the woods of Erebus." },
    BiomeG = { "Oceanus" },
    BiomeF = { "Erebus" },
    StaffSelfHitAspect = { "Aspect of Momus" },
    WeaponStaffSwing = { "Witch's Staff" },
    KeepsakeG2 = { "Blackened Fleece" },
    BountyBoard_RandomWeapon = { "Random Weapon" },
    BountyBoard_ClearMessageStreaks = { "current streak: {$TempTextData.CurrentStreak}        best streak: {$TempTextData.BestStreak}" },
    StarDust = { "Star Dust" },
    MetaCurrency = { "Bones", "Trade for more." },
    WorldUpgradeScreen_Critical = { "INCANTATIONS" },
    WorldUpgradeScreen_Hidden = { "SECRETS" },
    SpellA = { "Fated Intervention", "Beseech the Three Fates." },
    SpellB = { "Doomed Beckoning", "Beseech Moros." },
    PlantFMoly = { "Moly" },
    QuestA = { "Power Beyond Legend", "Earn the rarest blessings." },
    QuestB = { "Unfinished Business", "Aid a great tactician." },
    QuestC = { "Bearing Dark Gifts", "Win with each Aspect." },
    LegendA = { "Shocking Loss" },
    LegendB = { "Fire Away" },
    QuestAspectA = { "Aspect of Circe" },
    Unknown = { "???" },
    QuestBDone = { "Keep Faith in Odysseus" },
    SuperGiftPoints = { "Ambrosia" },
    Codex = { "Book of Shadows" },
    Codex_ChthonicGodsChapter = { "The Unseen" },
    Codex_EnemiesUWChapter = { "Underworld Threats" },
    NPC_Moros_01 = { "Moros", "Harbinger of Doom" },
    Guard = { "Wretched Shade" },
    CodexData_Hecate_01 = { "{#CodexItalicFormat}Witch of old." },
    CodexData_Hecate_02 = { "{#CodexItalicFormat}Witch of old. Your mentor." },
    CodexData_Moros_01 = { "Doom's herald." },
    CodexData_Guard_01 = { "A shade." },
    Codex_Custom_Story_Requirement = { "\\n {#CodexStandardFormat}{!Icons.CodexEntryIncompleteIcon}  "
        .. "{#CodexChapterClearFormat}More is to be learned... {#CodexStandardFormat}" },
    Codex_EnemyStats = { "— vanquished: {#CodexVanquishedFormat}{$TempTextData.KillCount}" },
    Codex_DefaultGiftHint = { "{$TempTextData.CharacterName} would welcome an offering of {!TempTextData.ResourceIcon}." },
    GiftPoints = { "Nectar" },
    InventoryScreen_ResourcesTab = { "Reagents" },
    InventoryScreen_PinTab = { "Forget-Me-Nots" },
    InventoryScreen_LineHistoryTab = { "Recent Remarks" },
    MetaCurrency_Details = { "", "· Found in Erebus" },
    MetaCurrency_Flavor = { "", "Old remains." },
    MetaCardPointsCommon = { "Ashes", "Unlock Arcana." },
    InventoryScreen_GiftNotWanted = { "Not Interested", "This does not seem a suitable gift." },
    MoonPhase3 = { "Waxing Gibbous" },
    Badge_Rank01_Tier01 = { "Wraith X" },
    PlayerUnit = { "Melinoë" },
    MarketScreen_Resources = { "Reagent Market" },
    MarketScreen_Sell = { "Bone Exchange" },
    MarketScreen_BuyAmount = { "x{$TempTextData.BuyAmount}" },
    Market_LimitedTimeOffer = { "{!Icons.LimitedTimeOffer}" },
    LimitedTimeOffer = { "{!Icons.LimitedTimeOfferBanner} Limited Quantities!", "Only 1 in stock." },
    MemPointsCommon = { "Psyche" },
    PlantQFang = { "Fangs" },
    MarketEarlySellWarningTooltip = { "Needed Resource" },
    SellAllPrompt = { "Confirm Exchange", "You shall donate 4 Fangs." },
    Menu_Cancel = { "Cancel" },
    MusicPlayer = { "Music Maker" },
    SongA = { "Death to Chronos", "Theme for the Princess." },
    SongB = { "In the Darkness", "Theme for the god of the dead." },
    SongC = { "Edge of Erebus", "Theme for the woods." },
    Menu_MusicPlayerShuffle = { "{CF} RANDOMIZE" },
    RunHistoryScreen_Title = { "Past Deeds" },
    RunHistoryScreen_RunName = { "{$TempTextData.RouteName} Night {$TempTextData.RunNum}" },
    RunHistoryScreen_RouteF = { "{!Icons.UnderworldIcon}" },
    RunHistoryScreen_RouteN = { "{!Icons.SurfaceIcon}" },
    BountyBoard_UnderworldRun = { "Underworld" },
    BountyBoard_SurfaceRun = { "Surface" },
    RunHistoryScreen_Cleared = { "{#RunHistorySuccessFormat}Prevailed!!" },
    ResultErebus = { "Failed in {#RunHistoryFailureFormat}EREBUS" },
    RunHistoryScreen_Weapon = { "Weapon" },
    RunHistoryScreen_KeepsakePlural = { "Keepsakes" },
    TraitTray_Category_ShrineUpgrades = { "Vows" },
    GameStatsScreen_Title = { "Archived Trivia" },
    BaseStaffAspect = { "Aspect of Melinoë" },
    GameStats_Weapons = { "Nocturnal Arms" },
    GameStats_Keepsakes = { "Special Keepsakes" },
    GameStatsScreen_Usage = { "Times Used" },
    RunClearScreen_Header_Clears = { "Clears" },
    WeaponUpgradeScreen_ClearTimeRecord_Underworld = { "{!Icons.UnderworldIcon} Swiftest Victory:" },
    WeaponUpgradeScreen_ShrinePointRecord_Underworld = { "{!Icons.UnderworldIcon} Highest {!Icons.ShrinePoint}Fear:" },
    WeaponUpgradeScreen_ClearTimeRecord_Surface = { "{!Icons.SurfaceIcon} Swiftest Victory:" },
    WeaponUpgradeScreen_ShrinePointRecord_Surface = { "{!Icons.SurfaceIcon} Highest {!Icons.ShrinePoint}Fear:" },
    Menu_Sort = { "{I} SORT" },
    WeaponDagger_Aspects = { "Lim and Oros", "The Sister Blades" },
    AspectB = { "Aspect of B", "Parries." },
    TraitLevel_AspectLvl1 = { "" },
    WeaponUpgradeScreen_Kills = { "Foes Vanquished:" },
    WeaponUpgradeScreen_Clears = { "Nights Prevailed:" },
    Menu_ChangeAspect = { "{SL} CHOOSE" },
    FrogFamiliar = { "Frinos" },
    CostumeA = { "Familiar", "Standard appearance." },
    CostumeB = { "Daemonic", "Monstrous appearance." },
    CostumeC = { "Cherubic", "Lovable appearance." },
    CostumeD = { "Draconic", "Scaly appearance." },
    Menu_Pin = { "{IP} PIN" },
    FamiliarShopScreen_Title = { "Familiar Bonds" },
    MailboxScreen_Title = { "Gold Rewards" },
    MailboxScreen_DeliveryTime = { "delivered in {$TempTextData.DeliveryTime} Whiles" },
    CharonPoints = { "Obol Points" },
    Menu_Order = { "{SL} ORDER" },
    NeededPinResourceTooltip = { "Needed for a Forget-Me-Not" },
    FamiliarShopScreen_Hint = { "a familiar can grow mighty" },
    FamiliarShopUpgrade = { "{$TooltipData.UpgradeName} {#AltUpgradeFormat}{$TooltipData.AspectRarityText}" },
    FamiliarShop_Select = { "{SL} CHOOSE" },
    TraitLevel_AspectLvl2 = { "Rank II" },
    TraitLevel_AspectLvl3 = { "Rank III" },
    LifeBond2 = { "Life Bond", "You have +{$TooltipData.ExtractData.Bonus} Life." },
    LifeBond2_Upgrade = { nil, "You have +{$TooltipData.Old.ExtractData.Bonus} → +{$TooltipData.New.ExtractData.Bonus} Life." },
    ClawBond3 = { "Claw Bond", "Claws {$TooltipData.ExtractData.Count} times." },
    AnyElement = { "Have 8{!Icons.EarthNoTooltip} or 8{!Icons.AllElementsBoonHack}" },
}

-- The game's Confirm and Cancel controls: Enter and Escape, A and B; and
-- MenuLeft and MenuRight: the arrows and the bumpers.
ui.CONTROLS = "Confirm\t{CF}\t127\t\t50\t\nCancel\t{CN}\t0\t\t51\t\n"
    .. "MenuLeft\t{ML}\t97\t\t54\t\nMenuRight\t{MR}\t98\t\t55\t"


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
    ui.trait_tray_functions(sim)
    ui.talent_functions(sim)
    ui.codex_functions(sim)
    ui.inventory_functions(sim)
    ui.market_functions(sim)
    ui.music_player_functions(sim)
    ui.costume_functions(sim)
    ui.familiar_shop_functions(sim)
    ui.mailbox_functions(sim)
    ui.run_history_functions(sim)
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
            CloseButton = { Id = 402, OnPressedFunctionName = "CloseBoonInfoScreen", ControlHotkeys = { "Cancel" }, X = 100, Y = 900 },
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

-- The boon tray's functions, as the game's (TraitTrayLogic.lua) work, waits
-- left out: hovering an item fills a pin with its details, and switching
-- tabs clears the items, lets frames pass (sim.switch_frames) and makes the
-- new tab's. Defined before the module loads, which wraps them.
function ui.trait_tray_functions(sim)
    local G = sim.G
    local next_id = 3000
    local function id()
        next_id = next_id + 1
        return next_id
    end
    G.HUDScreen = { SlottedTraitOrder = { "Aspect", "Familiar", "Melee" } }
    G.CurrentRun = { Hero = { Elements = { Earth = 0, Water = 2, Air = 1, Fire = 0, Aether = 0 } } }
    G.TraitTrayIconButtonMouseOver = function(button)
        local screen = button.Screen
        screen.MouseOverButton = button
        if button.PinIndex then
            -- As PinTraitDetails does: hovering a hovered item again takes
            -- its pin down.
            table.remove(screen.Pins, button.PinIndex)
            button.PinIndex = nil
            return
        end
        local data, pin = button.TraitData, { Button = button, Components = {} }
        local parts = pin.Components
        for _, key in ipairs({ "TitleBox", "RarityBox", "DetailsBacking", "BlessingBacking", "FlavorText",
            "StatlineBackings1Left", "StatlineBackings1Right", "StatlineBackings2Left", "StatlineBackings2Right" }) do
            parts[key] = { Id = id() }
            G.CreateTextBox({ Id = parts[key].Id })
        end
        screen.Pins[#screen.Pins + 1] = pin
        button.PinIndex = #screen.Pins
        G.ModifyTextBox({ Id = parts.TitleBox.Id, Text = data.Name, LuaKey = "TooltipData", LuaValue = data })
        G.ModifyTextBox({ Id = parts.RarityBox.Id, Text = data.RarityText or " " })
        G.ModifyTextBox({ Id = parts.DetailsBacking.Id, Text = data.Name, UseDescription = true, LuaKey = "TooltipData",
            LuaValue = data })
        G.ModifyTextBox({ Id = parts.FlavorText.Id, Text = data.FlavorText or data.SignoffText or " " })
        G.DestroyTextBox({ Id = button.Id })
        G.CreateTextBox({ Id = button.Id, Text = data.Name, UseDescription = true, Color = { 0, 0, 0, 0 } })
        for n, stat in ipairs(data.StatLines or {}) do
            G.ModifyTextBox({ Id = parts["StatlineBackings" .. n .. "Left"].Id, Text = stat })
            G.ModifyTextBox({ Id = parts["StatlineBackings" .. n .. "Right"].Id, Text = stat, UseDescription = true })
            G.CreateTextBox({ Id = button.Id, Text = stat, UseDescription = true, Color = { 0, 0, 0, 0 } })
        end
        for _, note in ipairs(data.Notes or {}) do
            G.CreateTextBox({ Id = button.Id, Text = note, UseDescription = true, Color = { 0, 0, 0, 0 } })
        end
    end
    local function icon(screen, data)
        local component = { Id = id(), TraitData = data, Screen = screen,
            OnPressedFunctionName = "PinTraitDetails", OnMouseOverFunctionName = "TraitTrayIconButtonMouseOver" }
        screen.Icons[component.Id] = component
    end
    G.TraitTrayScreenShowCategory = function(screen, index)
        for icon_id in pairs(screen.Icons) do
            G.Destroy({ Ids = { icon_id } })
        end
        for _, pin in ipairs(screen.Pins) do
            pin.Button.PinIndex = nil
        end
        screen.Icons, screen.Pins = {}, {}
        for _ = 1, sim.switch_frames or 0 do
            sim.host.tick(0.016, 0)
        end
        screen.ActiveCategoryIndex = index
        for _, data in ipairs(screen.TabItems[index] or {}) do
            icon(screen, data)
        end
    end
    local function step(screen, delta)
        local index = screen.ActiveCategoryIndex
        repeat
            index = (index - 1 + delta) % #screen.ItemCategories + 1
        until not screen.ItemCategories[index].Locked
        G.TraitTrayScreenShowCategory(screen, index)
    end
    G.TraitTrayScreenNextCategory = function(screen)
        step(screen, 1)
    end
    G.TraitTrayScreenPrevCategory = function(screen)
        step(screen, -1)
    end
end

-- The boon tray on its Boons tab: an aspect and a keepsake from the HUD, a
-- boon icon and the element panel; Boons Extra is locked, Arcana has one
-- card. The game's MenuLeft and MenuRight presses are sim.pressed.
function ui.open_trait_tray(sim)
    local G = sim.G
    local screen = {
        Name = "TraitTrayScreen", KeepOpen = true, ActiveCategoryIndex = 1, Icons = {}, Pins = {},
        ItemCategories = {
            { Name = "TraitTray_Category_Traits", DisplayFunctionName = "TraitTrayShowTraits" },
            { Name = "TraitTray_Category_OverflowTraits", DisplayFunctionName = "TraitTrayShowOverflowTraits",
                Locked = true },
            { Name = "TraitTray_Category_MetaUpgrades", DisplayFunctionName = "TraitTrayShowMetaUpgrades" },
        },
        TabItems = {
            { { Name = "BoonA", RarityText = "Boon_Rare", FlavorText = "StrikeFlavor" } },
            nil,
            { { Name = "CardA", RarityText = "MetaRank3" } },
        },
    }
    local function hud(key, id, data, offset)
        local component = { Id = id, TraitData = data, Screen = screen, ActiveOffsetIndex = offset,
            OnPressedFunctionName = "PinTraitDetails", OnMouseOverFunctionName = "TraitTrayIconButtonMouseOver" }
        screen.Components[key] = component
    end
    screen.Components = {
        CloseButton = { Id = 2001, OnPressedFunctionName = "TraitTrayScreenClose", ControlHotkeys = { "Cancel" }, X = 1750, Y = 1000 },
        ScrollLeft = { Id = 2002, OnPressedFunctionName = "TraitTrayScreenPrevCategory", X = 1600, Y = 1000 },
        ScrollRight = { Id = 2003, OnPressedFunctionName = "TraitTrayScreenNextCategory", X = 1650, Y = 1000 },
        CategoryTraitTray_Category_Traits = { Id = 2004, OnPressedFunctionName = "TraitTrayScreenSelectCategory",
            X = 200, Y = 100 },
        ElementPanel = { Id = 2005 },
    }
    -- Keepsake before aspect in the table: the HUD's order decides.
    hud("ActiveTraitKeepsakeA0", 2011, { Name = "KeepsakeA", Slot = "Keepsake", SignoffText = "KeepsakeSignoff",
        Notes = { "LuckNote" } }, 0)
    hud("ActiveTraitAspectA", 2010, { Name = "AspectA", Slot = "Aspect", RarityText = "TraitLevel_AspectLvl5",
        StatLines = { "SpeedStat" }, FlavorText = "AspectFlavor" })
    G.CreateTextBox({ Id = 2001, Text = "Menu_Exit" })
    G.CreateTextBox({ Id = 2002, Text = "Menu_PrevCategory" })
    G.CreateTextBox({ Id = 2003, Text = "Menu_NextCategory" })
    G.CreateTextBox({ Id = 2005, Text = "ElementalTooltipHeader" })
    G.TraitTrayScreenShowCategory(screen, 1)
    -- The game puts its cursor on an item, which hovers it.
    G.TraitTrayIconButtonMouseOver(screen.Components.ActiveTraitAspectA)
    G.ActiveScreens.TraitTrayScreen = screen
    G.ActiveScreenOrder[#G.ActiveScreenOrder + 1] = "TraitTrayScreen"
    return screen
end

-- The hex choice: two hexes drawn as CreateSpellButtons draws them, the
-- first with the moon icon's bonus point.
function ui.open_hexes(sim)
    local G = sim.G
    local data = { Duration = 4 }
    local screen = {
        Name = "SpellScreen",
        KeepOpen = true,
        Components = {
            TitleText = { Id = 1 },
            FlavorText = { Id = 2 },
            PurchaseButton1 = { Id = 10, OnPressedFunctionName = "AcceptAndCloseSpellScreen", TraitName = "HexA",
                TitleId = 12 },
            PurchaseButtonTitle1 = { Id = 12 },
            PurchaseButton2 = { Id = 11, OnPressedFunctionName = "AcceptAndCloseSpellScreen", TraitName = "HexB",
                TitleId = 13 },
            PurchaseButtonTitle2 = { Id = 13 },
            BoonListButton = { Id = 20, OnPressedFunctionName = "AttemptOpenUpgradeChoiceBoonInfo", X = 100, Y = 900 },
        },
    }
    G.ActiveScreens.SpellScreen = screen
    G.ActiveScreenOrder[1] = "SpellScreen"
    G.CreateTextBox({ Id = 1, Text = "SpellScreenMenu_Title" })
    G.CreateTextBox({ Id = 12, Text = "HexA", LuaKey = "TooltipData", LuaValue = data })
    G.CreateTextBox({ Id = 10, Text = "HexA", UseDescription = true, LuaKey = "TooltipData", LuaValue = data })
    G.CreateTextBox({ Id = 10, Text = "HexDuration", LuaKey = "TooltipData", LuaValue = data })
    G.CreateTextBox({ Id = 10, Text = "HexDuration", UseDescription = true, LuaKey = "TooltipData", LuaValue = data })
    G.CreateTextBox({ Id = 10, Text = "MoonBonus", Color = { 0, 0, 0, 0 }, LuaKey = "TempTextData", LuaValue = {} })
    G.CreateTextBox({ Id = 13, Text = "HexB", LuaKey = "TooltipData", LuaValue = {} })
    G.CreateTextBox({ Id = 11, Text = "HexB", UseDescription = true, LuaKey = "TooltipData", LuaValue = {} })
    G.CreateTextBox({ Id = 20, Text = "Boon_Reroll" })
    return screen
end

-- The Path of Stars' functions, as the game's (TalentScreenLogic.lua) work,
-- waits and pictures left out: hovering a star shows its details, pressing
-- one spends a point and, with points left, redraws the tree.
function ui.talent_functions(sim)
    local G = sim.G
    local function components(screen, star)
        return screen.Components["TalentObject" .. star]
    end
    -- As UpdateTalentButtons marks the stars that can be chosen.
    sim.update_talents = function(screen)
        for i, tier in ipairs(G.CurrentRun.Hero.SlottedSpell.Talents) do
            for s, talent in pairs(tier) do
                local object = components(screen, i .. "_" .. s)
                local valid = talent.LinkFrom == nil
                for _, from in ipairs(talent.LinkFrom or {}) do
                    local before = G.CurrentRun.Hero.SlottedSpell.Talents[i - 1][from]
                    valid = valid or before.Invested or before.QueuedInvested
                end
                if not valid and talent.Bidirectional then
                    for _, to in ipairs(talent.LinkTo or {}) do
                        local after = G.CurrentRun.Hero.SlottedSpell.Talents[i + 1][to]
                        valid = valid or (after and (after.Invested or after.QueuedInvested))
                    end
                end
                object.Valid = object.Valid or (valid and not talent.Invested and not talent.QueuedInvested)
            end
        end
    end
    G.MouseOverTalentButton = function(button)
        local screen, data = button.Screen, button.Data
        local parts = screen.Components
        local trait = { Name = data.Name, Rarity = data.Rarity }
        G.ModifyTextBox({ Id = parts.TitleBox.Id, Text = data.Name, LuaKey = "TooltipData", LuaValue = trait })
        G.ModifyTextBox({ Id = parts.RarityBox.Id, Text = data.RarityText or " " })
        G.ModifyTextBox({ Id = parts.DetailsBacking.Id, Text = data.Name, UseDescription = true, LuaKey = "TooltipData",
            LuaValue = trait })
        local shown = data.StatLine ~= nil and 1 or 0
        G.SetAlpha({ Id = parts.StatLineLeft.Id, Fraction = shown })
        G.SetAlpha({ Id = parts.StatLineRight.Id, Fraction = shown })
        G.SetAlpha({ Id = parts.StatLineLeft2.Id, Fraction = 0 })
        G.SetAlpha({ Id = parts.StatLineRight2.Id, Fraction = 0 })
        if data.StatLine then
            G.ModifyTextBox({ Id = parts.StatLineLeft.Id, Text = data.StatLine, LuaKey = "TooltipData", LuaValue = trait })
            G.ModifyTextBox({ Id = parts.StatLineRight.Id, Text = data.StatLine, UseDescription = true,
                LuaKey = "TooltipData", LuaValue = trait })
        end
    end
    G.OnTalentPressed = function(screen, button)
        local talent = button.Data
        if talent.Invested or talent.QueuedInvested or not button.Valid then
            sim.calls[#sim.calls + 1] = { name = "invalid talent", args = button }
            return
        end
        talent.QueuedInvested = true
        if G.CurrentRun.NumTalentPoints > 0 then
            G.CurrentRun.NumTalentPoints = G.CurrentRun.NumTalentPoints - 1
            sim.update_talents(screen)
        else
            sim.calls[#sim.calls + 1] = { name = "talents closing", args = button }
        end
    end
end

-- A Path of Stars, two points to spend, its four tiers (rows are sparse,
-- as the game's are):
--   tier 1: A (learned, leads to C), B (leads to E)
--   tier 2: C (leads to D and F), E (leads to F)
--   tier 3: D (leads nowhere), F (reached from C or E, leads to G)
--   tier 4: G
-- The keepsake display case's hover, equip and prioritize functions, with
-- the text box calls the game's make.
function ui.keepsake_functions(sim)
    local G = sim.G
    local panel = { "InfoBoxName", "InfoBoxRarity", "InfoBoxDescription", "InfoBoxStatLineLeft",
        "InfoBoxStatLineRight", "InfoBoxFlavor" }
    G.MouseOverKeepsake = function(button)
        local screen, parts = button.Screen, button.Screen.Components
        if not button.Data.Unlocked then
            return
        end
        screen.SelectedButton = button
        local data = button.TraitData
        G.ModifyTextBox({ Id = parts.InfoBoxName.Id, Text = data.Name, LuaKey = "TooltipData", LuaValue = data,
            FadeTarget = 1 })
        G.ModifyTextBox({ Id = parts.InfoBoxRarity.Id, Text = data.RarityText, FadeTarget = 1 })
        G.ModifyTextBox({ Id = parts.InfoBoxDescription.Id, Text = data.Name, UseDescription = true,
            LuaKey = "TooltipData", LuaValue = data, FadeTarget = 1 })
        if data.SignoffText then
            G.ModifyTextBox({ Id = parts.InfoBoxFlavor.Id, Text = data.SignoffText, FadeTarget = 1 })
        end
        if data.Chambers then
            G.ModifyTextBox({ Id = parts.LevelProgress.Id, Text = "Keepsake_Level_Progress",
                LuaKey = "TempTextData", LuaValue = { Chambers = data.Chambers } })
        else
            G.ModifyTextBox({ Id = parts.LevelProgress.Id, Text = "Keepsake_Level_Progress_Max" })
        end
        G.SetAlpha({ Id = parts.SaveFirstButton.Id, Fraction = 1 })
        screen.OpenedToButtonKey = button.ButtonKey
    end
    G.MouseOffKeepsake = function(button)
        local parts = button.Screen.Components
        for _, key in ipairs(panel) do
            G.ModifyTextBox({ Id = parts[key].Id, FadeTarget = 0 })
        end
        G.SetAlpha({ Id = parts.SaveFirstButton.Id, Fraction = 0 })
    end
    G.HandleUpgradeToggle = function(_, button)
        if button.Data.Unlocked then
            G.GameState.LastAwardTrait = button.Data.Gift
        end
    end
    G.KeepsakeScreenSaveFirst = function(screen)
        local gift = screen.SelectedButton and screen.SelectedButton.Data.Gift
        G.GameState.SaveFirstKeepsakeName = G.GameState.SaveFirstKeepsakeName ~= gift and gift or nil
    end
    G.BlockedKeepsakePresentation = function() end
end

-- The keepsake display case, three a row: Gorgon Amulet (inactive, two
-- encounters from ranking up), Moon Beam (equipped, at the top rank), Gold
-- Purse (swapped away this run), then a locked slot on a row of its own.
function ui.open_keepsake_rack(sim)
    local G = sim.G
    ui.keepsake_functions(sim)
    G.GameState = G.GameState or {}
    G.GameState.LastAwardTrait = "KeepsakeA"
    local screen = { Name = "KeepsakeRack", KeepOpen = true, RowMax = 3, ItemOrder = { "G", "A", "C", "Z" },
        Components = {} }
    local next_id = 5000
    local function part(key, fields)
        next_id = next_id + 1
        local component = fields or {}
        component.Id = next_id
        screen.Components[key] = component
        return component
    end
    for _, key in ipairs({ "InfoBoxName", "InfoBoxRarity", "InfoBoxDescription", "InfoBoxStatLineLeft",
        "InfoBoxStatLineRight", "InfoBoxFlavor", "LevelProgress" }) do
        G.CreateTextBox({ Id = part(key).Id, Text = " " })
    end
    G.CreateTextBox({ Id = part("CloseButton", { OnPressedFunctionName = "KeepsakeScreenClose", ControlHotkeys = { "Cancel" }, X = 1700,
        Y = 1000 }).Id, Text = "Menu_Exit" })
    G.CreateTextBox({ Id = part("SaveFirstButton", { OnPressedFunctionName = "KeepsakeScreenSaveFirst", X = 1500,
        Y = 1000, Alpha = 0 }).Id, Text = "Menu_SaveKeepsake" })
    local keepsakes = {
        { Gift = "KeepsakeG", Unlocked = true, Data = { Name = "KeepsakeG", RarityText = "KeepsakeRank3", Chambers = 2 },
            Notes = { "InactiveTip" } },
        { Gift = "KeepsakeA", Unlocked = true, Data = { Name = "KeepsakeA", RarityText = "KeepsakeRank3",
            SignoffText = "KeepsakeSignoff" } },
        { Gift = "KeepsakeC", Unlocked = true, Blocked = true, Data = { Name = "KeepsakeC", RarityText = "KeepsakeRank3",
            Chambers = 5 } },
        { Gift = "KeepsakeZ", Unlocked = false, Data = { Name = "KeepsakeZ" } },
    }
    for i, keepsake in ipairs(keepsakes) do
        local key = "UpgradeToggle" .. i
        local button = part(key, {
            Data = { Gift = keepsake.Gift, Unlocked = keepsake.Unlocked }, TraitData = keepsake.Data,
            ButtonKey = key, Screen = screen, Blocked = keepsake.Blocked,
            OnPressedFunctionName = keepsake.Blocked and "BlockedKeepsakePresentation" or "HandleUpgradeToggle",
            OnMouseOverFunctionName = "MouseOverKeepsake", OnMouseOffFunctionName = "MouseOffKeepsake",
            X = 100 * i, Y = 100,
        })
        if keepsake.Unlocked then
            G.CreateTextBox({ Id = button.Id, Text = keepsake.Data.Name, UseDescription = true, Color = { 0, 0, 0, 0 },
                LuaKey = "TooltipData", LuaValue = keepsake.Data })
            for _, note in ipairs(keepsake.Notes or {}) do
                G.CreateTextBox({ Id = button.Id, Text = note, UseDescription = true, Color = { 0, 0, 0, 0 } })
            end
        end
    end
    -- The game puts its cursor on the equipped keepsake, which hovers it.
    G.MouseOverKeepsake(screen.Components.UpgradeToggle2)
    G.ActiveScreens.KeepsakeRack = screen
    G.ActiveScreenOrder[#G.ActiveScreenOrder + 1] = "KeepsakeRack"
    return screen
end

-- The Altar of Ashes in either view (view: "cards" or "insights"), as
-- OpenMetaUpgradeCardScreen and OpenMetaUpgradeCardUpgradeScreen draw it:
-- a 2 by 2 grid of The Sorceress (active, rank 2, upgradable), The Huntress
-- (revealed, locked), The Moon (inactive, at its top rank, with an
-- awakening condition) and a hidden card; then the Grasp, two sets and the
-- view's buttons.
function ui.open_altar(sim, view)
    local G = sim.G
    G.MetaUpgradeCardData = {
        ArcanaA = { Cost = 1, UpgradeResourceCost = { { CardUpgradePoints = 1 }, { CardUpgradePoints = 3 } } },
        ArcanaB = { Cost = 2, ResourceCost = { MetaCardPointsCommon = 1 }, UpgradeResourceCost = {} },
        ArcanaC = { Cost = 0, UpgradeResourceCost = {}, AutoEquipText = "MoonAwakening" },
        ArcanaD = { Cost = 4, UpgradeResourceCost = {} },
    }
    G.GameState.MetaUpgradeState = {
        ArcanaA = { Unlocked = true, Equipped = true, Level = 2 },
        ArcanaB = { Level = 1 }, ArcanaC = { Unlocked = true, Level = 1 }, ArcanaD = { Level = 1 },
    }
    G.GameState.CurrentMetaUpgradeLayout = 2
    G.GetMetaUpgradeLevel = function(name)
        return G.GameState.MetaUpgradeState[name].Level
    end
    G.GetCurrentMetaUpgradeCost = function()
        local total = 0
        for name, state in pairs(G.GameState.MetaUpgradeState) do
            total = total + (state.Equipped and G.MetaUpgradeCardData[name].Cost or 0)
        end
        return total
    end
    G.GetMaxMetaUpgradeCost = function()
        return 10
    end
    G.GetCurrentMetaUpgradeLimitLevel = function()
        return 3
    end
    G.MetaUpgradeCostData = { MetaUpgradeLevelData = {} }
    G.GetResourceAmount = function()
        return 11
    end
    local insights = view == "insights"
    local screen = { Name = insights and "MetaUpgradeCardUpgradeLayout" or "MetaUpgradeCardLayout", KeepOpen = true,
        ZoomLevel = 2, Components = {} }
    local next_id = 6000
    local function part(key, fields)
        next_id = next_id + 1
        local component = fields or {}
        component.Id = next_id
        screen.Components[key] = component
        return component
    end
    for _, key in ipairs({ "MetaUpgradeCardTitle", "MetaUpgradeCardText", "MetaUpgradeCardAutoEquipText",
        "MetaUpgradeCardFlavorText" }) do
        G.CreateTextBox({ Id = part(key).Id, Text = " " })
    end
    local function select(_, button)
        local parts = screen.Components
        screen.SelectedButton = button
        G.ModifyTextBox({ Id = parts.MetaUpgradeCardTitle.Id, Text = button.CardName })
        local text = button.CardName
        if insights and G.MetaUpgradeCardData[button.CardName].UpgradeResourceCost[G.GetMetaUpgradeLevel(text)] then
            text = text .. "Up"
        end
        G.ModifyTextBox({ Id = parts.MetaUpgradeCardText.Id, Text = text, UseDescription = true,
            LuaKey = "TooltipData", LuaValue = { Requirement = 2 } })
        local awakening = G.MetaUpgradeCardData[button.CardName].AutoEquipText
        if awakening then
            G.ModifyTextBox({ Id = parts.MetaUpgradeCardAutoEquipText.Id, Text = awakening, LuaKey = "TooltipData",
                LuaValue = { Requirement = 2 }, FadeTarget = 1 })
        else
            G.ModifyTextBox({ Id = parts.MetaUpgradeCardAutoEquipText.Id, FadeTarget = 0 })
        end
    end
    G.MouseOverMetaUpgrade = function(button)
        select(screen, button)
    end
    G.MouseOverUpgradeMetaUpgrade = G.MouseOverMetaUpgrade
    G.MetaUpgradeCardAction = function(_, button)
        local state = G.GameState.MetaUpgradeState[button.CardName]
        if button.CardState == "UNLOCKED" then
            state.Equipped = not state.Equipped or nil
        end
    end
    G.UpgradeMetaUpgradeCardAction = function(_, button)
        local state = G.GameState.MetaUpgradeState[button.CardName]
        if G.MetaUpgradeCardData[button.CardName].UpgradeResourceCost[state.Level] then
            state.Level = state.Level + 1
        end
        select(screen, button)
    end
    G.MetaUpgradeCardScreenNextLayout = function()
        G.GameState.CurrentMetaUpgradeLayout = G.GameState.CurrentMetaUpgradeLayout % 2 + 1
    end
    local cards = { { "ArcanaA", "UNLOCKED" }, { "ArcanaB", "LOCKED" }, { "ArcanaC", "UNLOCKED" }, { "ArcanaD", "HIDDEN" } }
    for i, card in ipairs(cards) do
        local row, column = math.floor((i - 1) / 2) + 1, (i - 1) % 2 + 1
        local button = part(row .. "_" .. column .. "MetaUpgrade", {
            CardName = card[1], CardState = card[2], Row = row, Column = column, Screen = screen,
            OnPressedFunctionName = insights and "UpgradeMetaUpgradeCardAction" or "MetaUpgradeCardAction",
            OnMouseOverFunctionName = insights and "MouseOverUpgradeMetaUpgrade" or "MouseOverMetaUpgrade",
            X = 100 * column, Y = 100 * row,
        })
        if card[2] ~= "HIDDEN" then
            G.CreateTextBox({ Id = button.Id, Text = card[1], UseDescription = true, Color = { 0, 0, 0, 0 },
                LuaKey = "TooltipData", LuaValue = { Requirement = 2 } })
            local awakening = G.MetaUpgradeCardData[card[1]].AutoEquipText
            if awakening then
                G.CreateTextBox({ Id = button.Id, Text = awakening, Color = { 0, 0, 0, 0 } })
            end
        end
    end
    if insights then
        G.CreateTextBox({ Id = part("UpgradeModeButton", { OnPressedFunctionName = "ExitUpgradeMode", X = 1500,
            Y = 1000 }).Id, Text = "MetaUpgradeMem_ExitUpgradeMode" })
    else
        part("MemCostModuleBacking", { OnPressedFunctionName = "IncreaseMetaUpgradeCardLimit", X = 100, Y = 900 })
        for n = 1, 2 do
            part("LayoutSet" .. n, { OnPressedFunctionName = "MetaUpgradeCardScreenSelectLayout",
                MetaUpgradeLayoutNum = n, X = 100 * n, Y = 950 })
        end
        G.CreateTextBox({ Id = part("UpgradeModeButton", { OnPressedFunctionName = "EnterUpgradeMode", X = 1500,
            Y = 1000 }).Id, Text = "MetaUpgradeMem_UpgradeMode" })
    end
    G.CreateTextBox({ Id = part("CloseButton", { OnPressedFunctionName = "CloseMetaUpgradeCardScreen", ControlHotkeys = { "Cancel" }, X = 1700,
        Y = 1000 }).Id, Text = "Menu_Exit" })
    -- The game puts its cursor on the first unlocked card, which hovers it.
    select(screen, screen.Components["1_1MetaUpgrade"])
    G.ActiveScreens[screen.Name] = screen
    G.ActiveScreenOrder[#G.ActiveScreenOrder + 1] = screen.Name
    return screen
end

-- The Silver Pool on its first tab (of two): seven wares, six a page, the
-- first two for sale (the second too dear), the rest bought.
function ui.open_weapon_shop(sim)
    local G = sim.G
    local screen = { Name = "WeaponShop", KeepOpen = true, ActiveCategoryIndex = 1, ItemsPerPage = 6,
        ScrollOffset = 0, NumItems = 7, Components = {},
        ItemCategories = { { Name = "WeaponShop_Weapons" }, { Name = "WeaponShop_Tools" } } }
    G.HasResources = function(cost)
        return (cost.WeaponPointsRare or 0) <= 2
    end
    G.ResourceData = { WeaponPointsRare = { CostTextId = "WeaponPointsRare_Short" } }
    G.WeaponShopUpdateVisibility = function(live)
        sim.calls[#sim.calls + 1] = { name = "WeaponShopUpdateVisibility", args = live.ScrollOffset }
    end
    local next_id = 7000
    local function part(key, fields)
        next_id = next_id + 1
        local component = fields or {}
        component.Id = next_id
        screen.Components[key] = component
        return component
    end
    for _, key in ipairs({ "InfoBoxName", "InfoBoxRarity", "InfoBoxDescription", "InfoBoxStatLineLeft",
        "InfoBoxStatLineRight", "InfoBoxFlavor" }) do
        G.CreateTextBox({ Id = part(key).Id, Text = " " })
    end
    local names = { "WareA", "WareB", "WareC", "WareA", "WareB", "WareC", "WareA" }
    for i, ware in ipairs(names) do
        local data = { Name = ware, Cost = { WeaponPointsRare = i == 2 and 5 or 2 } }
        local button = part("PurchaseButton" .. i, { Data = data, Index = i, Screen = screen, Purchased = i > 2 or nil,
            OnPressedFunctionName = i <= 2 and "HandleWeaponShopPurchase" or nil,
            OnMouseOverFunctionName = "MouseOverWeaponShopItem", X = 100, Y = 100 * i })
        G.CreateTextBox({ Id = button.Id, Text = ware })
        G.CreateTextBox({ Id = button.Id, Text = ware, UseDescription = true, Color = { 0, 0, 0, 0 } })
    end
    G.MouseOverWeaponShopItem = function(button)
        local parts = screen.Components
        screen.SelectedItem = button
        G.ModifyTextBox({ Id = parts.InfoBoxName.Id, Text = button.Data.Name, FadeTarget = 1 })
        G.ModifyTextBox({ Id = parts.InfoBoxDescription.Id, Text = button.Data.Name, UseDescription = true,
            FadeTarget = 1 })
    end
    G.CreateTextBox({ Id = part("CloseButton", { OnPressedFunctionName = "CloseWeaponShopScreen", ControlHotkeys = { "Cancel" }, X = 1700,
        Y = 1000 }).Id, Text = "Menu_Exit" })
    part("ScrollRight", { OnPressedFunctionName = "WeaponShopScreenNextCategory", X = 1650, Y = 1000 })
    G.CreateTextBox({ Id = screen.Components.ScrollRight.Id, Text = "Menu_NextCategory" })
    G.ActiveScreens.WeaponShop = screen
    G.ActiveScreenOrder[#G.ActiveScreenOrder + 1] = "WeaponShop"
    return screen
end

-- A weapon's aspects, as OpenWeaponUpgradeScreen draws them: Aspect of A
-- (equipped, rank V, with a stat line and flavor) and Aspect of B (rank I,
-- which the game leaves blank); records for kills, clears and the
-- Underworld's best time, the rest never set.
function ui.open_aspects(sim)
    local G = sim.G
    G.GameState = G.GameState or {}
    G.GameState.LastWeaponUpgradeName = { WeaponDagger = "AspectA" }
    G.HandleWeaponUpgradeSelection = function(_, button)
        G.GameState.LastWeaponUpgradeName[button.WeaponName] = button.TraitData.Name
    end
    G.MouseOverWeaponUpgrade = function() end
    local screen = { Name = "WeaponUpgradeScreen", KeepOpen = true, Components = {} }
    local next_id = 7500
    local function part(key, fields)
        next_id = next_id + 1
        local component = fields or {}
        component.Id = next_id
        screen.Components[key] = component
        return component
    end
    G.CreateTextBox({ Id = part("TitleText").Id, Text = "WeaponDagger_Aspects" })
    G.CreateTextBox({ Id = part("TitleFlavorText").Id, Text = "WeaponDagger_Aspects", UseDescription = true })
    local aspects = {
        { Name = "AspectA", Rarity = "TraitLevel_AspectLvl5", StatLines = { "SpeedStat" }, FlavorText = "AspectFlavor" },
        { Name = "AspectB", Rarity = "TraitLevel_AspectLvl1" },
    }
    for i, data in ipairs(aspects) do
        local button = part("PurchaseButton" .. i, { WeaponName = "WeaponDagger", TraitData = data, Screen = screen,
            OnPressedFunctionName = "HandleWeaponUpgradeSelection", OnMouseOverFunctionName = "MouseOverWeaponUpgrade",
            X = 970, Y = 185 + 230 * (i - 1) })
        G.CreateTextBox({ Id = button.Id, Text = data.Name, UseDescription = true, Color = { 0, 0, 0, 0 },
            LuaKey = "TooltipData", LuaValue = data })
        G.CreateTextBox({ Id = part("InfoBoxName" .. i).Id, Text = data.Name, LuaKey = "TooltipData", LuaValue = data })
        G.CreateTextBox({ Id = part("InfoBoxRarity" .. i).Id, Text = data.Rarity })
        G.CreateTextBox({ Id = part("InfoBoxDescription" .. i).Id, Text = data.Name, UseDescription = true,
            LuaKey = "TooltipData", LuaValue = data })
        local stat = data.StatLines and data.StatLines[1]
        G.CreateTextBox({ Id = part("InfoBoxStatLineLeft" .. i).Id, Text = stat or " " })
        G.CreateTextBox({ Id = part("InfoBoxStatLineRight" .. i).Id, Text = stat or " ", UseDescription = true })
        G.CreateTextBox({ Id = part("InfoBoxFlavor" .. i).Id, Text = data.FlavorText or " " })
    end
    local records = { Kills = { "WeaponUpgradeScreen_Kills", 6073 }, Clears = { "WeaponUpgradeScreen_Clears", 10 },
        UnderworldClearTimeRecord = { "WeaponUpgradeScreen_ClearTimeRecord_Underworld", "23:51.15" },
        SurfaceClearTimeRecord = { "WeaponUpgradeScreen_ClearTimeRecord_Surface" } }
    for key, record in pairs(records) do
        G.CreateTextBox({ Id = part(key .. "Label").Id, Text = record[1] })
        G.CreateTextBox({ Id = part(key .. "Value").Id, Text = record[2] })
    end
    G.CreateTextBox({ Id = part("SelectButton", { X = 1500, Y = 1000 }).Id, Text = "Menu_ChangeAspect" })
    G.CreateTextBox({ Id = part("CloseButton", { OnPressedFunctionName = "CloseWeaponUpgradeScreen", ControlHotkeys = { "Cancel" }, X = 1700,
        Y = 1000 }).Id, Text = "Menu_Exit" })
    G.ActiveScreens.WeaponUpgradeScreen = screen
    G.ActiveScreenOrder[#G.ActiveScreenOrder + 1] = "WeaponUpgradeScreen"
    return screen
end

-- The familiar costume screen's functions: hovering marks a costume viewed,
-- switching wears a bought one.
function ui.costume_functions(sim)
    local G = sim.G
    G.MouseOverFamiliarCostumeItem = function(button)
        G.GameState.WorldUpgradesViewed[button.Data.Name] = true
    end
    G.HandleFamiliarCostumeShopReAdd = function(screen, button)
        G.GameState.FamiliarCostumes[screen.OpenedFrom.Name] = button.Data.Name
    end
end

-- Frinos's forms, as FamiliarCostumeShopUpdateVisibility draws them: A
-- bought and not worn, B worn, C for sale and unviewed, D too dear.
function ui.open_costumes(sim)
    local G = sim.G
    G.GameState.Resources = { CosmeticsPoints = 1000 }
    G.GameState.WorldUpgrades = { CostumeA = true, CostumeB = true }
    G.GameState.WorldUpgradesViewed = { CostumeD = true }
    G.GameState.FamiliarCostumes = { FrogFamiliar = "CostumeB" }
    G.HasResources = function(costs)
        for resource, amount in pairs(costs) do
            if (G.GameState.Resources[resource] or 0) < amount then
                return false
            end
        end
        return true
    end
    G.WorldUpgradeData = {
        CostumeA = { Name = "CostumeA", Cost = { CosmeticsPoints = 50 } },
        CostumeB = { Name = "CostumeB", Cost = { CosmeticsPoints = 900 } },
        CostumeC = { Name = "CostumeC", Cost = { CosmeticsPoints = 400 } },
        CostumeD = { Name = "CostumeD", Cost = { CosmeticsPoints = 3400 } },
    }
    local screen = { Name = "FamiliarCostumeShop", KeepOpen = true, ItemsPerPage = 5, ButtonIds = {},
        OpenedFrom = { Name = "FrogFamiliar" },
        ItemCategories = { FrogFamiliar = { "CostumeA", "CostumeB", "CostumeC", "CostumeD" } },
        Components = {
            CloseButton = { Id = 9591, OnPressedFunctionName = "CloseFamiliarCostumeScreen", ControlHotkeys = { "Cancel" }, X = 1700, Y = 1000 },
            PinButton = { Id = 9592, OnPressedFunctionName = "GhostAdminPinItem", X = 1500, Y = 1000 },
        } }
    G.CreateTextBox({ Id = 9591, Text = "Menu_Exit" })
    G.CreateTextBox({ Id = 9592, Text = "Menu_Pin" })
    for i, costume in ipairs(screen.ItemCategories.FrogFamiliar) do
        local purchased = G.GameState.WorldUpgrades[costume]
        local pressed = nil
        if not purchased then
            pressed = "HandleFamiliarCostumeShopPurchase"
        elseif G.GameState.FamiliarCostumes.FrogFamiliar ~= costume then
            pressed = "HandleFamiliarCostumeShopReAdd"
        end
        local button = { Id = 9500 + i, Data = G.WorldUpgradeData[costume], Purchased = purchased, Screen = screen,
            OnPressedFunctionName = pressed, OnMouseOverFunctionName = "MouseOverFamiliarCostumeItem",
            X = 515, Y = 120 + 110 * i }
        screen.Components[costume .. "Button"] = button
        screen.ButtonIds[#screen.ButtonIds + 1] = button.Id
        G.CreateTextBox({ Id = button.Id, Text = costume })
        G.CreateTextBox({ Id = button.Id, Text = costume, UseDescription = true, Color = { 0, 0, 0, 0 } })
    end
    G.ActiveScreens.FamiliarCostumeShop = screen
    G.ActiveScreenOrder[#G.ActiveScreenOrder + 1] = "FamiliarCostumeShop"
    return screen
end

-- The familiar screen's functions: hovering marks an upgrade viewed,
-- choosing one buys it.
function ui.familiar_shop_functions(sim)
    local G = sim.G
    G.MouseOverFamiliarShopItem = function(button)
        G.GameState.WorldUpgradesViewed[button.Data.Name] = true
    end
    G.HandleFamiliarShopPurchase = function(_, button)
        G.GameState.FamiliarUpgrades[button.Data.Name] = true
    end
end

-- Frinos's bonds, as FamiliarShopScreenDisplayCategory draws them: choosing
-- (Life Bond rank II to get, unviewed; Claw Bond at rank III), or read-only
-- (both had).
function ui.open_familiar_shop(sim, read_only)
    local G = sim.G
    G.GameState.WorldUpgradesViewed = {}
    G.GameState.FamiliarUpgrades = { ClawBond3 = true }
    G.TraitRarityData = { AspectRarityText = { "TraitLevel_AspectLvl1", "TraitLevel_AspectLvl2", "TraitLevel_AspectLvl3" } }
    local screen = { Name = "FamiliarShop", KeepOpen = true, ReadOnly = read_only, NumItems = 0, ScrollOffset = 0,
        ItemsPerPage = 5, OpenedFrom = { Name = "FrogFamiliar" },
        Components = {
            TitleText = { Id = 9691 }, HintText = { Id = 9692 },
            CloseButton = { Id = 9693, OnPressedFunctionName = read_only and "CloseFamiliarShopScreen" or nil, ControlHotkeys = { "Cancel" },
                X = 1700, Y = 1000 },
            SelectButton = { Id = 9694, X = 1500, Y = 1000 },
        } }
    G.CreateTextBox({ Id = 9691, Text = "FamiliarShopScreen_Title" })
    G.CreateTextBox({ Id = 9692, Text = "FamiliarShopScreen_Hint" })
    G.CreateTextBox({ Id = 9693, Text = "Menu_Exit" })
    G.CreateTextBox({ Id = 9694, Text = "FamiliarShop_Select" })
    local upgrades = {
        { Data = { Name = "LifeBond2", RarityLevel = 2 }, Purchased = read_only,
            TraitData = { Old = { ExtractData = { Bonus = 20 } }, New = { ExtractData = { Bonus = 30 } } } },
        { Data = { Name = "ClawBond3", RarityLevel = 3 }, Purchased = true, TraitData = { ExtractData = { Count = 10 } } },
    }
    for i, upgrade in ipairs(upgrades) do
        screen.NumItems = i
        local data = upgrade.Data
        local tooltip = upgrade.Purchased and { ExtractData = { Bonus = 30, Count = 10 } } or upgrade.TraitData
        tooltip.UpgradeName = data.Name
        tooltip.AspectRarityText = G.TraitRarityData.AspectRarityText[data.RarityLevel]
        local button = { Id = 9600 + i, Data = data, Index = i, Screen = screen, Purchased = upgrade.Purchased,
            TraitData = tooltip, OnMouseOverFunctionName = "MouseOverFamiliarShopItem",
            OnPressedFunctionName = not upgrade.Purchased and not read_only and "HandleFamiliarShopPurchase" or nil,
            X = 500, Y = 100 * i }
        screen.Components["PurchaseButton" .. i] = button
        G.CreateTextBox({ Id = button.Id, Text = "FamiliarShopUpgrade", LuaKey = "TooltipData", LuaValue = tooltip })
        G.CreateTextBox({ Id = button.Id, Text = upgrade.Purchased and data.Name or data.Name .. "_Upgrade",
            UseDescription = true, Color = { 0, 0, 0, 0 }, LuaKey = "TooltipData", LuaValue = tooltip })
    end
    G.ActiveScreens.FamiliarShop = screen
    G.ActiveScreenOrder[#G.ActiveScreenOrder + 1] = "FamiliarShop"
    return screen
end

-- The mailbox's hover, as the game's: it marks an order viewed.
function ui.mailbox_functions(sim)
    local G = sim.G
    G.MailboxScreenMouseOverItem = function(button)
        G.GameState.WorldUpgradesViewed[button.WorldUpgradeName] = true
    end
    G.HandleMailboxPurchase = function(_, button)
        button.Data.SoldOut = true
        G.GameState.Resources.CharonPoints = G.GameState.Resources.CharonPoints - button.Data.Cost.CharonPoints
        G.GameState.MailboxStatus = { [1] = button.Data }
    end
end

-- The mailbox with 3 Obol Points: Ashes (1, viewed) and Psyche (2, unviewed,
-- needed for a Forget-Me-Not), and Nightmare (5, too dear).
function ui.open_mailbox(sim)
    local G = sim.G
    G.GameState.Resources = { CharonPoints = 3, MetaCardPointsCommon = 580, MemPointsCommon = 240 }
    G.GameState.WorldUpgradesViewed = { Mailbox_MetaCardPointsCommon = true }
    G.HasResources = function(costs)
        for resource, amount in pairs(costs) do
            if (G.GameState.Resources[resource] or 0) < amount then
                return false
            end
        end
        return true
    end
    G.GetResourceAmount = function(resource)
        return G.GameState.Resources[resource] or 0
    end
    local screen = { Name = "MailboxScreen", KeepOpen = true, NumItems = 0, ScrollOffset = 0, ItemsPerPage = 5,
        Components = {
            TitleText = { Id = 9791 },
            BasicResourceButton = { Id = 9792, X = 1600, Y = 100 },
            SelectButton = { Id = 9793, X = 1500, Y = 1000 },
            CloseButton = { Id = 9794, OnPressedFunctionName = "CloseMailboxScreen", ControlHotkeys = { "Cancel" }, X = 1700, Y = 1000 },
        } }
    G.CreateTextBox({ Id = 9791, Text = "MailboxScreen_Title" })
    G.CreateTextBox({ Id = 9792, Text = 3 })
    G.CreateTextBox({ Id = 9793, Text = "Menu_Order" })
    G.CreateTextBox({ Id = 9794, Text = "Menu_Exit" })
    local orders = {
        { BuyName = "MetaCardPointsCommon", BuyAmount = 20, Cost = { CharonPoints = 1 }, DeliveryTime = 20 },
        { BuyName = "MemPointsCommon", BuyAmount = 80, Cost = { CharonPoints = 2 }, DeliveryTime = 30, Pinned = true },
        { BuyName = "WeaponPointsRare", BuyAmount = 2, Cost = { CharonPoints = 5 }, DeliveryTime = 100 },
    }
    for i, order in ipairs(orders) do
        screen.NumItems = i
        local button = { Id = 9700 + i, Data = order, Index = i, Screen = screen,
            WorldUpgradeName = "Mailbox_" .. order.BuyName,
            OnPressedFunctionName = "HandleMailboxPurchase", OnMouseOverFunctionName = "MailboxScreenMouseOverItem",
            X = 734, Y = 335 + 118 * i }
        screen.Components["PurchaseButton" .. i] = button
        G.CreateTextBox({ Id = button.Id, Text = order.BuyName, LuaKey = "TempTextData", LuaValue = order })
        G.CreateTextBox({ Id = button.Id, Text = "MailboxScreen_DeliveryTime", LuaKey = "TempTextData", LuaValue = order })
        G.CreateTextBox({ Id = button.Id, Text = "MarketScreen_BuyAmount", LuaKey = "TempTextData", LuaValue = order })
        if order.Pinned then
            G.CreateTextBox({ Id = button.Id, Text = "NeededPinResourceTooltip", Color = { 0, 0, 0, 0 } })
        end
    end
    G.ActiveScreens.MailboxScreen = screen
    G.ActiveScreenOrder[#G.ActiveScreenOrder + 1] = "MailboxScreen"
    return screen
end

-- The Oath of the Unseen with two vows: Pain at rank 1 of 3 (1, 1 and 2
-- Fear a rank) and Wards at 0 of 2 (1 and 2 Fear).
function ui.open_shrine(sim)
    local G = sim.G
    local vows = {
        { Name = "VowA", InactiveChangeValue = 1,
            Ranks = { { Points = 1, ChangeValue = 1.1 }, { Points = 1, ChangeValue = 1.2 }, { Points = 2, ChangeValue = 1.4 } } },
        { Name = "VowB", Ranks = { { Points = 1 }, { Points = 2 } } },
    }
    G.GameState.ShrineUpgrades = { VowA = 1 }
    G.MetaUpgradeData = { VowA = vows[1], VowB = vows[2] }
    G.ProcessSimpleExtractValues = function(data)
        data.DisplayValue = math.floor(((data.ChangeValue or 1) - 1) * 100 + 0.5)
    end
    -- As ShrineUpgradeExtractValues, after each change.
    local function extract()
        for _, vow in ipairs(vows) do
            local rank = G.GameState.ShrineUpgrades[vow.Name] or 0
            vow.ChangeValue = rank >= 1 and vow.Ranks[rank].ChangeValue or vow.InactiveChangeValue
            G.ProcessSimpleExtractValues(vow)
        end
    end
    extract()
    local function total()
        local sum = 0
        for _, vow in ipairs(vows) do
            for rank = 1, G.GameState.ShrineUpgrades[vow.Name] or 0 do
                sum = sum + vow.Ranks[rank].Points
            end
        end
        G.GameState.SpentShrinePointsCache = sum
        return sum
    end
    total()
    G.GetShrineUpgradeMaxRank = function(data)
        return #data.Ranks
    end
    local screen = { Name = "Shrine", KeepOpen = true, NumItems = 2, Components = {} }
    local next_id = 8000
    local function part(key, fields)
        next_id = next_id + 1
        local component = fields or {}
        component.Id = next_id
        screen.Components[key] = component
        return component
    end
    G.CreateTextBox({ Id = part("InfoBoxDescription").Id, Text = " " })
    G.CreateTextBox({ Id = part("ActiveShrinePoints", { X = 100, Y = 800 }).Id, Text = "ShrineScreen_ActivePoints" })
    part("RankDown", { OnPressedFunctionName = "ShrineScreenRankDown" })
    part("RankUp", { OnPressedFunctionName = "ShrineScreenRankUp" })
    G.CreateTextBox({ Id = part("CloseButton", { OnPressedFunctionName = "CloseShrineUpgradeScreen", ControlHotkeys = { "Cancel" }, X = 1700,
        Y = 1000 }).Id, Text = "Menu_Exit" })
    for i, vow in ipairs(vows) do
        local button = part("ItemButton" .. i, { Data = vow, Screen = screen, X = 100 * i, Y = 100,
            OnPressedFunctionName = "ShrineScreenRankUp", OnMouseOverFunctionName = "ShrineScreenMouseOverItem" })
        G.CreateTextBox({ Id = button.Id, Text = vow.Name, UseDescription = true, Color = { 0, 0, 0, 0 } })
    end
    local function refresh()
        total()
        extract()
        G.ModifyTextBox({ Id = screen.Components.ActiveShrinePoints.Id, Text = "ShrineScreen_ActivePoints" })
    end
    G.ShrineScreenMouseOverItem = function(button)
        screen.SelectedItem = button
        G.ModifyTextBox({ Id = screen.Components.InfoBoxDescription.Id, Text = button.Data.Name, UseDescription = true,
            FadeTarget = 1 })
    end
    G.ShrineScreenRankUp = function(live)
        local name = live.SelectedItem.Data.Name
        local rank = G.GameState.ShrineUpgrades[name] or 0
        if rank < #live.SelectedItem.Data.Ranks then
            G.GameState.ShrineUpgrades[name] = rank + 1
        end
        refresh()
    end
    G.ShrineScreenRankDown = function(live)
        local name = live.SelectedItem.Data.Name
        local rank = G.GameState.ShrineUpgrades[name] or 0
        if rank > 0 then
            G.GameState.ShrineUpgrades[name] = rank - 1
        end
        refresh()
    end
    G.ShrineScreenMouseOverItem(screen.Components.ItemButton1)
    G.ActiveScreens.Shrine = screen
    G.ActiveScreenOrder[#G.ActiveScreenOrder + 1] = "Shrine"
    return screen
end

-- Dora's cosmetics, two a page: Charm, Avian for sale, then two daises
-- bought, the stone one away and the morbid one placed.
function ui.open_cosmetics(sim)
    local G = sim.G
    local items = {
        { Name = "DecorA", Cost = { CosmeticsPoints = 450 } },
        { Name = "DecorB", Removable = true, RotateOnly = true },
        { Name = "DecorC", Removable = true, RotateOnly = true },
    }
    G.WorldUpgradeData = { DecorA = items[1], DecorB = items[2], DecorC = items[3] }
    G.GameState.WorldUpgrades = { DecorC = true }
    G.HasResources = function()
        return true
    end
    local screen = { Name = "CosmeticsShop", KeepOpen = true, ItemsPerPage = 2, ScrollOffset = 0, NumItems = 3,
        AvailableItems = { items[1] }, PurchasedItems = { items[2], items[3] }, Components = {}, ButtonIds = {} }
    local next_id = 9000
    local function part(key, fields)
        next_id = next_id + 1
        local component = fields or {}
        component.Id = next_id
        screen.Components[key] = component
        return component
    end
    G.CreateTextBox({ Id = part("CloseButton", { OnPressedFunctionName = "CloseCosmeticsShopScreen", ControlHotkeys = { "Cancel" }, X = 1700,
        Y = 1000, Data = { OnPressedFunctionName = "CloseCosmeticsShopScreen", ControlHotkeys = { "Cancel" } } }).Id, Text = "Menu_Exit" })
    -- As CosmeticShopUpdateVisibility: buttons for the page shown only.
    G.CosmeticShopUpdateVisibility = function(live)
        live.ButtonIds = {}
        for index = live.ScrollOffset + 1, math.min(live.NumItems, live.ScrollOffset + live.ItemsPerPage) do
            local purchased = index > #live.AvailableItems
            local data = purchased and live.PurchasedItems[index - #live.AvailableItems] or live.AvailableItems[index]
            local button = part(data.Name .. "Button", { Data = data, Purchased = purchased, Screen = live,
                X = 100, Y = 100 * index, OnMouseOverFunctionName = "MouseOverGhostAdminItem" })
            if not purchased then
                button.OnPressedFunctionName = "HandleCosmeticShopPurchase"
            elseif G.GameState.WorldUpgrades[data.Name] then
                button.OnPressedFunctionName = "HandleCosmeticShopRemoval"
            else
                button.OnPressedFunctionName = "HandleCosmeticShopReAdd"
            end
            live.ButtonIds[#live.ButtonIds + 1] = button.Id
        end
        sim.calls[#sim.calls + 1] = { name = "CosmeticShopUpdateVisibility", args = live.ScrollOffset }
    end
    G.MouseOverGhostAdminItem = function(button)
        screen.SelectedItem = button
    end
    G.CosmeticShopUpdateVisibility(screen)
    G.ActiveScreens.CosmeticsShop = screen
    G.ActiveScreenOrder[#G.ActiveScreenOrder + 1] = "CosmeticsShop"
    return screen
end

-- The Chaos Trials, one a page: Trial of Vigor not yet cleared, then
-- Trial of Origin cleared once, with trials repeatable.
function ui.open_bounty_board(sim)
    local G = sim.G
    G.GameState.WorldUpgrades = { WorldUpgradeWeaponUpgradeSystem = true, WorldUpgradeBountyBoardRepeat = true }
    G.GameState.PackagedBountyClears = { TrialB = 1 }
    G.ConsumableData = { StarDrop = { AddResources = { StarDust = 1 } }, BonesDrop = { AddResources = { MetaCurrency = 50 } } }
    local trials = {
        { Name = "TrialA", Text = "TrialA_Short", DifficultyRating = 2, StartingBiome = "G", WeaponKitName = "WeaponStaffSwing",
            WeaponUpgradeName = "StaffSelfHitAspect", KeepsakeName = "KeepsakeG2", ForcedReward = "StarDrop" },
        { Name = "TrialB", DifficultyRating = 1, StartingBiome = "F", RandomWeaponKitNames = { "WeaponStaffSwing" },
            ForcedReward = "StarDrop", ForcedRewardRepeat = "BonesDrop" },
    }
    G.GameState.PackagedBountyClearStreak = { TrialB = 2 }
    G.GameState.PackagedBountyHighestClearStreak = { TrialB = 3 }
    local screen = { Name = "BountyBoard", KeepOpen = true, ItemsPerPage = 1, ScrollOffset = 0, NumItems = 2,
        Components = {} }
    for i, data in ipairs(trials) do
        screen.Components["BountyButton" .. i] = { Id = 9500 + i, Data = data, Index = i, Screen = screen,
            OnPressedFunctionName = "StartPackagedBounty", OnMouseOverFunctionName = "MouseOverBounty", X = 100, Y = 100 * i }
        G.CreateTextBox({ Id = 9500 + i, Text = data.Text or data.Name })
    end
    screen.Components.CloseButton = { Id = 9510, OnPressedFunctionName = "CloseBountyBoardScreen", ControlHotkeys = { "Cancel" }, X = 1700, Y = 1000 }
    G.CreateTextBox({ Id = 9510, Text = "Menu_Exit" })
    G.WeaponShopUpdateVisibility = function(live)
        sim.calls[#sim.calls + 1] = { name = "WeaponShopUpdateVisibility", args = live.ScrollOffset }
    end
    G.MouseOverBounty = function(button)
        screen.MouseOverButton = button
    end
    G.ActiveScreens.BountyBoard = screen
    G.ActiveScreenOrder[#G.ActiveScreenOrder + 1] = "BountyBoard"
    return screen
end

-- The cauldron on its first tab of three, the third not yet shown (no
-- tab button): one incantation for sale, one owned.
function ui.open_ghost_admin(sim)
    local G = sim.G
    local items = { { Name = "SpellA", Cost = { PlantFMoly = 3 } }, { Name = "SpellB" } }
    G.WorldUpgradeData = { SpellA = items[1], SpellB = items[2] }
    G.HasResources = function()
        return true
    end
    local screen = { Name = "GhostAdmin", KeepOpen = true, ItemsPerPage = 5, ScrollOffset = 0, NumItems = 2,
        ActiveCategoryIndex = 1, AvailableItems = { items[1] }, PurchasedItems = { items[2] }, ButtonIds = {},
        ItemCategories = { { Name = "WorldUpgradeScreen_Critical" }, { Name = "WorldUpgradeScreen_Hidden" },
            { Name = "WorldUpgradeScreen_Later" } },
        Components = {
            Category1 = { Id = 9601, OnPressedFunctionName = "GhostAdminSelectCategory", X = 100, Y = 50 },
            Category2 = { Id = 9602, OnPressedFunctionName = "GhostAdminSelectCategory", X = 200, Y = 50 },
            CloseButton = { Id = 9603, OnPressedFunctionName = "CloseGhostAdminScreen", ControlHotkeys = { "Cancel" }, X = 1700, Y = 1000 },
        } }
    G.CreateTextBox({ Id = 9603, Text = "Menu_Exit" })
    for i, data in ipairs(items) do
        local button = { Id = 9610 + i, Data = data, Purchased = i == 2 or nil, Screen = screen, X = 100, Y = 100 * i,
            OnPressedFunctionName = i == 1 and "HandleGhostAdminPurchase" or nil,
            OnMouseOverFunctionName = "MouseOverGhostAdminItem" }
        screen.Components[data.Name .. "Button"] = button
        screen.ButtonIds[#screen.ButtonIds + 1] = button.Id
    end
    G.MouseOverGhostAdminItem = function() end
    G.ActiveScreens.GhostAdmin = screen
    G.ActiveScreenOrder[#G.ActiveScreenOrder + 1] = "GhostAdmin"
    return screen
end

-- The Fated List, two a page: Power Beyond Legend fulfilled (both its
-- boons found), Bearing Dark Gifts under way (2 of 3 wins, one aspect not
-- found yet, shown as ???), Unfinished Business claimed.
function ui.open_quest_log(sim)
    local G = sim.G
    G.GameState.QuestStatus = { QuestB = "CashedOut" }
    G.GameState.TraitsTaken = { LegendA = true, LegendB = true }
    G.GameState.Wins = 2
    G.GameState.AspectsWon = { QuestAspectA = true }
    G.IsGameStateEligible = function(data)
        return data.Name ~= "QuestC"
    end
    local quests = {
        { Name = "QuestA", RewardResourceName = "SuperGiftPoints", RewardResourceAmount = 4,
            CompleteGameStateRequirements = { { Path = { "GameState", "TraitsTaken" }, HasAll = { "LegendA", "LegendB" } } } },
        { Name = "QuestC", RewardResourceName = "SuperGiftPoints", RewardResourceAmount = 1, IncompleteName = "Unknown",
            CompleteGameStateRequirements = {
                { Path = { "GameState", "Wins" }, Comparison = ">=", Value = 3 },
                { Path = { "GameState", "AspectsWon" }, HasAll = { "QuestAspectA", "QuestAspectB" } },
            } },
        { Name = "QuestB", CustomCompleteString = "QuestBDone" },
    }
    local screen = { Name = "QuestLog", KeepOpen = true, ItemsPerPage = 2, ScrollOffset = 0, NumItems = 3, Components = {} }
    for i, data in ipairs(quests) do
        screen.Components["QuestButton" .. i] = { Id = 9700 + i, Data = data, Index = i, Screen = screen, X = 100, Y = 100 * i,
            OnPressedFunctionName = i == 1 and "CashOutQuest" or nil, OnMouseOverFunctionName = "MouseOverQuest" }
        G.CreateTextBox({ Id = 9700 + i, Text = data.Name })
    end
    screen.Components.CloseButton = { Id = 9710, OnPressedFunctionName = "CloseQuestLogScreen", ControlHotkeys = { "Cancel" }, X = 1700, Y = 1000 }
    G.CreateTextBox({ Id = 9710, Text = "Menu_Exit" })
    G.QuestLogUpdateVisibility = function(live)
        sim.calls[#sim.calls + 1] = { name = "QuestLogUpdateVisibility", args = live.ScrollOffset }
    end
    G.MouseOverQuest = function(button)
        screen.SelectedButton = button
    end
    G.ActiveScreens.QuestLog = screen
    G.ActiveScreenOrder[#G.ActiveScreenOrder + 1] = "QuestLog"
    return screen
end

-- The Codex's functions, as CodexLogic draws them (the waits left out):
-- opening a chapter makes its entries and opens the one the game chose;
-- opening an entry marks it read and, for a character with gift events
-- (NarrativeData), draws its heart row and the hint beneath.
function ui.codex_functions(sim)
    local G = sim.G
    local next_id = 9800
    G.CodexOpenEntry = function(screen, button)
        if screen.OpenEntryName == button.EntryName then
            return
        end
        screen.OpenEntryName = button.EntryName
        G.CodexStatus.SelectedEntryNames[button.ChapterName] = button.EntryName
        G.GameState.CodexEntriesViewed[button.EntryName] = true
        local hint = screen.Components.RelationshipBarHint
        screen.Components.RelationshipIcons = nil
        G.SetAlpha({ Id = hint.Id, Fraction = 0 })
        if (G.NarrativeData or {})[button.EntryName] then
            screen.Components.RelationshipIcons = {}
            G.ModifyTextBox({ Id = hint.Id, Text = "Codex_DefaultGiftHint", LuaKey = "TempTextData",
                LuaValue = { CharacterName = button.EntryName, ResourceName = "GiftPoints",
                    ResourceIcon = "Items\\Resources\\Other\\GiftDrop_Text" } })
            G.SetAlpha({ Id = hint.Id, Fraction = 1 })
        end
    end
    G.MouseOverCodexEntry = function(button)
        G.CodexOpenEntry(button.Screen, button)
    end
    G.CodexUpdateVisibility = function(screen)
        sim.calls[#sim.calls + 1] = { name = "CodexUpdateVisibility", args = screen.ScrollOffset }
    end
    G.CodexOpenChapter = function(screen, button)
        local chapter = button.ChapterName
        for _, name in ipairs(screen.ActiveEntries or {}) do
            G.Destroy({ Id = screen.Components[name].Id })
            screen.Components[name] = nil
        end
        G.CodexStatus.SelectedChapterName = chapter
        screen.ActiveEntries, screen.ScrollOffset, screen.OpenEntryName = {}, 0, nil
        for i, name in ipairs(G.CodexOrdering[chapter]) do
            next_id = next_id + 1
            screen.Components[name] = { Id = next_id, EntryName = name, EntryIndex = i, ChapterName = chapter,
                EntryData = G.CodexData[chapter].Entries[name], Screen = screen,
                OnMouseOverFunctionName = "MouseOverCodexEntry" }
            screen.ActiveEntries[i] = name
        end
        local selected = G.CodexStatus.SelectedEntryNames[chapter] or screen.ActiveEntries[1]
        G.CodexOpenEntry(screen, screen.Components[selected])
        local per_page = screen.MaxVisibleEntries
        screen.ScrollOffset = math.floor((screen.Components[selected].EntryIndex - 1) / per_page) * per_page
    end
    G.CodexNextChapter = function(screen)
        G.CodexOpenChapter(screen, screen.Components.EnemiesUW)
    end
end

-- The Codex on The Unseen, a page an entry: Hecate (unread, her second
-- part locked) and Moros (read, chosen by the game, with gift events: two
-- had, one passed over for its alternative, one open, one locked); a foe
-- chapter after it.
function ui.open_codex(sim)
    local G = sim.G
    G.GameState.CodexEntriesViewed = { NPC_Moros_01 = true }
    G.GameState.EnemyKills = { Guard = 3, GuardElite = 2 }
    G.IsGameStateEligible = function(_, requirements)
        return not requirements.Locked
    end
    G.ResourceData = { GiftPoints = { TextIconPath = "Items\\Resources\\Other\\GiftDrop_Text" } }
    G.CodexOrdering = { ChthonicGods = { "NPC_Hecate_01", "NPC_Moros_01" }, EnemiesUW = { "Guard" } }
    G.CodexData = {
        ChthonicGods = { TitleText = "Codex_ChthonicGodsChapter", Entries = {
            NPC_Hecate_01 = { Entries = {
                { UnlockGameStateRequirements = {}, Text = "CodexData_Hecate_01" },
                { UnlockGameStateRequirements = { Locked = true }, Text = "CodexData_Hecate_02" },
            } },
            NPC_Moros_01 = { Entries = { { UnlockGameStateRequirements = {}, Text = "CodexData_Moros_01" } } },
        } },
        EnemiesUW = { TitleText = "Codex_EnemiesUWChapter", ShowKillCount = true, Entries = {
            Guard = { Entries = { { UnlockGameStateRequirements = { { SumOf = { "Guard", "GuardElite" } } },
                Text = "CodexData_Guard_01" } } },
        } },
    }
    G.CodexStatus = { SelectedChapterName = "ChthonicGods", SelectedEntryNames = { ChthonicGods = "NPC_Moros_01" } }
    G.GameState.TextLinesRecord = { MorosGift01 = true, MorosGift02 = true, MorosAlt = true }
    G.NarrativeData = { NPC_Moros_01 = {
        GiftTextLinePriorities = { "MorosGift01", "MorosGift02", "MorosGift03", "MorosGift04", "MorosGift05", "MorosChat" },
    } }
    G.EnemyData = { NPC_Moros_01 = { GiftTextLineSets = {
        MorosGift01 = { Name = "MorosGift01", OnGiftTrack = true },
        MorosGift02 = { Name = "MorosGift02", OnGiftTrack = true },
        MorosGift03 = { Name = "MorosGift03", OnGiftTrack = true, AltEvent = "MorosAlt" },
        MorosGift04 = { Name = "MorosGift04", OnGiftTrack = true },
        MorosGift05 = { Name = "MorosGift05", OnGiftTrack = true, GameStateRequirements = { Locked = true } },
        MorosChat = { Name = "MorosChat" },
    } } }
    local screen = { Name = "Codex", KeepOpen = true, MaxVisibleEntries = 1, UnlockedChapterNames = { "ChthonicGods", "EnemiesUW" } }
    screen.Components = {
        RelationshipBarHint = { Id = 9790 },
        CloseButton = { Id = 9791, OnPressedFunctionName = "CloseCodexScreen", ControlHotkeys = { "Cancel" }, X = 1700, Y = 1000 },
        ScrollRight = { Id = 9792, OnPressedFunctionName = "CodexNextChapter", X = 1600, Y = 1000 },
        ScrollDown = { Id = 9793, OnPressedFunctionName = "CodexScrollDown", X = 300, Y = 900 },
        ChthonicGods = { Id = 9794, ChapterName = "ChthonicGods", OnPressedFunctionName = "CodexOpenChapter", X = 300, Y = 100 },
        EnemiesUW = { Id = 9795, ChapterName = "EnemiesUW", OnPressedFunctionName = "CodexOpenChapter", X = 400, Y = 100 },
    }
    G.CreateTextBox({ Id = 9790, Text = " " })
    G.CreateTextBox({ Id = 9791, Text = "Menu_Exit" })
    G.CreateTextBox({ Id = 9792, Text = "Menu_NextCategory" })
    G.CodexOpenChapter(screen, screen.Components.ChthonicGods)
    G.ActiveScreens.Codex = screen
    G.ActiveScreenOrder[#G.ActiveScreenOrder + 1] = "Codex"
    return screen
end

-- The inventory's functions, as ResourceLogic draws them (the waits and
-- pictures left out): a grid tab makes a button per item shown, the
-- Forget-Me-Nots tab draws a page of tracked items from ScrollOffset, and
-- hovering an item marks it viewed.
function ui.inventory_functions(sim)
    local G = sim.G
    local next_id = 9600
    G.MouseOverResourceItem = function(button)
        G.GameState.ResourcesViewed[button.ResourceData.Name] = true
        button.Screen.SelectedItem = button
    end
    G.InventoryScreenMouseOverPin = function(button)
        button.Screen.SelectedPin = button
    end
    G.InventoryScreenUpdateVisibility = function(screen)
        sim.calls[#sim.calls + 1] = { name = "InventoryScreenUpdateVisibility", args = screen.ScrollOffset }
        local pins = G.GameState.StoreItemPins
        for _, pin in ipairs(pins) do
            screen.Components[pin.Name .. "Backing"] = nil
        end
        local first = #pins - screen.ScrollOffset
        for index = first, math.max(1, first - screen.PinsPerPage + 1), -1 do
            next_id = next_id + 1
            local data = G[pins[index].StoreName][pins[index].Name]
            screen.Components[data.Name .. "Backing"] = { Id = next_id, ItemData = data, Screen = screen,
                OnMouseOverFunctionName = "InventoryScreenMouseOverPin" }
        end
    end
    G.InventoryScreenSelectCategory = function(screen, button)
        for _, name in ipairs(screen.ItemCategories[screen.ActiveCategoryIndex]) do
            screen.Components[name] = nil
        end
        screen.ActiveCategoryIndex = button.CategoryIndex
        local category = screen.ItemCategories[button.CategoryIndex]
        if category.ShowPins then
            screen.ScrollOffset = 0
            G.InventoryScreenUpdateVisibility(screen)
            return
        end
        for _, name in ipairs(category) do
            next_id = next_id + 1
            local button_data = { Id = next_id, ResourceData = G.ResourceData[name], Screen = screen, Viewable = true,
                OnMouseOverFunctionName = "MouseOverResourceItem" }
            local gift = screen.Args.GiftTarget
            if gift and gift.Wants[name] then
                button_data.OnPressedFunctionName = "GiveSelectedGift"
            elseif gift then
                button_data.MouseOverText = "InventoryScreen_GiftNotWanted"
            end
            screen.Components[name] = button_data
        end
    end
end

-- The inventory: Reagents (Bones, held and unviewed, one detail found and
-- one not; Ashes, none held), Forget-Me-Nots (two tracked, one page each)
-- and Recent Remarks (two lines). args: the screen's Args (GiftTarget).
function ui.open_inventory(sim, args)
    local G = sim.G
    G.GameState.Resources = { MetaCurrency = 12, CosmeticsPoints = 100 }
    G.GameState.ResourcesViewed = { MetaCardPointsCommon = true }
    G.GameState.StoreItemPins = { { Name = "DecorA", StoreName = "WorldUpgradeData" },
        { Name = "DecorB", StoreName = "WorldUpgradeData" } }
    G.GameState.GamePhase, G.GameState.BadgeRank = 3, 1
    G.GamePhaseData = { GamePhases = { [3] = { Text = "MoonPhase3" } } }
    G.BadgeOrderData, G.BadgeData = { "BadgeA" }, { BadgeA = { Name = "Badge_Rank01_Tier01" } }
    G.WorldUpgradeData = { DecorA = { Name = "DecorA", Cost = { CosmeticsPoints = 450 } },
        DecorB = { Name = "DecorB", Cost = { CosmeticsPoints = 5 } } }
    G.HasResources = function(costs)
        for resource, amount in pairs(costs) do
            if (G.GameState.Resources[resource] or 0) < amount then
                return false
            end
        end
        return true
    end
    G.IsGameStateEligible = function(_, requirements)
        return not requirements.Locked
    end
    G.ResourceData = {
        MetaCurrency = { Name = "MetaCurrency", ExtraDescriptions = {
            { TextId = "MetaCurrency_Details" },
            { TextId = "BonesSecret", Requirements = { Locked = true } },
        } },
        MetaCardPointsCommon = { Name = "MetaCardPointsCommon" },
    }
    G.EnemyData = { NPC_Hecate_01 = { Name = "NPC_Hecate_01" } }
    G.CurrentRun.LineHistory = { { SourceName = "NPC_Hecate_01", Text = "Hecate_0001" },
        { SourceName = "Default", SpeakerName = "PlayerUnit", RawText = "{#Emph}Hello." } }
    local screen = {
        Name = "InventoryScreen", KeepOpen = true, ActiveCategoryIndex = 1, ScrollOffset = 0, PinsPerPage = 1,
        Args = args or {},
        ItemCategories = {
            { Name = "InventoryScreen_ResourcesTab", "MetaCurrency", "MetaCardPointsCommon" },
            { Name = "InventoryScreen_PinTab", ShowPins = true, OpenFunctionName = "InventoryScreenDisplayPins" },
            { Name = "InventoryScreen_LineHistoryTab", OpenFunctionName = "InventoryScreenDisplayLineHistory" },
        },
        Components = {
            CloseButton = { Id = 9591, OnPressedFunctionName = "CloseInventoryScreen", ControlHotkeys = { "Cancel" }, X = 1700, Y = 1000 },
            ScrollRight = { Id = 9592, OnPressedFunctionName = "InventoryScreenNextCategory", X = 1600, Y = 1000 },
        },
    }
    G.CreateTextBox({ Id = 9591, Text = "Menu_Exit" })
    G.CreateTextBox({ Id = 9592, Text = "Menu_NextCategory" })
    G.InventoryScreenSelectCategory(screen, { CategoryIndex = 1 })
    G.ActiveScreens.InventoryScreen = screen
    G.ActiveScreenOrder[#G.ActiveScreenOrder + 1] = "InventoryScreen"
    return screen
end

-- The Broker's functions, as MarketLogic draws them (the waits and
-- pictures left out): a tab makes a button per trade, with the trade's
-- silent tooltips; hovering one marks it viewed.
function ui.market_functions(sim)
    local G = sim.G
    local next_id = 9500
    G.MarketScreenMouseOverItem = function(button)
        button.Screen.SelectedItem = button
        if not button.Category.FlipSides then
            G.GameState.ItemsViewed[button.Data.BuyName] = true
        end
    end
    G.WeaponShopUpdateVisibility = function(screen)
        sim.calls[#sim.calls + 1] = { name = "WeaponShopUpdateVisibility", args = screen.ScrollOffset }
    end
    G.MarketScreenSelectCategory = function(screen, button)
        for i = 1, screen.NumItems do
            screen.Components["PurchaseButton" .. i] = nil
        end
        screen.ActiveCategoryIndex, screen.ScrollOffset, screen.NumItems = button.CategoryIndex, 0, 0
        local category = screen.ItemCategories[button.CategoryIndex]
        for _, data in ipairs(category.Trades) do
            screen.NumItems = screen.NumItems + 1
            next_id = next_id + 1
            local key = "PurchaseButton" .. screen.NumItems
            screen.Components[key] = { Id = next_id, Data = data, Index = screen.NumItems, Category = category,
                Screen = screen, OnPressedFunctionName = "HandleMarketPurchase",
                OnMouseOverFunctionName = "MarketScreenMouseOverItem" }
            G.CreateTextBox({ Id = next_id, Text = data.BuyName })
            if not data.Priority then
                G.CreateTextBox({ Id = next_id, Text = "Market_LimitedTimeOffer", Color = { 0, 0, 0, 0 } })
            elseif data.HasUnmetRequirements then
                G.CreateTextBox({ Id = next_id, Text = "MarketEarlySellWarningTooltip", Color = { 0, 0, 0, 0 } })
            end
        end
    end
end

-- The Broker on Reagent Market (Ashes, held and unviewed; Psyche, viewed;
-- Nightmare, limited and too dear, one page each) with Bone Exchange (4
-- Fangs, still needed, for 30 Bones each) beside it.
function ui.open_market(sim)
    local G = sim.G
    G.GameState.Resources = { MetaCurrency = 100, MetaCardPointsCommon = 580, PlantQFang = 4 }
    G.GameState.ItemsViewed = { MemPointsCommon = true }
    G.HasResources = function(costs)
        for resource, amount in pairs(costs) do
            if (G.GameState.Resources[resource] or 0) < amount then
                return false
            end
        end
        return true
    end
    G.GetResourceAmount = function(resource)
        return G.GameState.Resources[resource] or 0
    end
    local screen = {
        Name = "MarketScreen", KeepOpen = true, ActiveCategoryIndex = 1, ScrollOffset = 0, ItemsPerPage = 1,
        NumItems = 0,
        ItemCategories = {
            { Name = "MarketScreen_Resources", CurrencyResourceName = "MetaCurrency", Trades = {
                { BuyName = "MetaCardPointsCommon", BuyAmount = 1, Cost = { MetaCurrency = 15 }, Priority = true },
                { BuyName = "MemPointsCommon", BuyAmount = 5, Cost = { MetaCurrency = 30 }, Priority = true },
                { BuyName = "WeaponPointsRare", BuyAmount = 1, Cost = { MetaCurrency = 1200 } },
            } },
            { Name = "MarketScreen_Sell", CurrencyResourceName = "MetaCurrency", FlipSides = true, Trades = {
                { BuyName = "MetaCurrency", BuyAmount = 30, Cost = { PlantQFang = 1 }, Priority = true,
                    HasUnmetRequirements = true },
            } },
        },
        Components = {
            CloseButton = { Id = 9491, OnPressedFunctionName = "CloseMarketScreen", ControlHotkeys = { "Cancel" }, X = 1700, Y = 1000 },
            ScrollRight = { Id = 9492, OnPressedFunctionName = "MarketScreenNextCategory", X = 1600, Y = 1000 },
        },
    }
    G.CreateTextBox({ Id = 9491, Text = "Menu_Exit" })
    G.CreateTextBox({ Id = 9492, Text = "Menu_NextCategory" })
    G.MarketScreenSelectCategory(screen, { CategoryIndex = 1 })
    G.ActiveScreens.MarketScreen = screen
    G.ActiveScreenOrder[#G.ActiveScreenOrder + 1] = "MarketScreen"
    return screen
end

-- The Music Maker's functions: hovering a song marks it viewed, pressing a
-- bought one plays or stops it, Randomize plays song A.
function ui.music_player_functions(sim)
    local G = sim.G
    G.MouseOverMusicPlayerItem = function(button)
        G.GameState.WorldUpgradesViewed[button.Data.Name] = true
    end
    G.SelectMusicPlayerItem = function(_, button)
        local song = button.Data.Name
        G.GameState.MusicPlayerSongName = G.GameState.MusicPlayerSongName ~= song and song or nil
    end
    G.MusicPlayerShuffle = function()
        G.GameState.MusicPlayerSongName = "SongA"
    end
end

-- The Music Maker: two songs bought (A playing), one for sale and unviewed,
-- a page each, drawn as MusicPlayerUpdateVisibility draws them.
function ui.open_music_player(sim)
    local G = sim.G
    G.GameState.WorldUpgrades = { SongA = true, SongB = true }
    G.GameState.WorldUpgradesViewed = {}
    G.GameState.MusicPlayerSongName = "SongA"
    G.GameState.Resources = { CosmeticsPoints = 100 }
    G.HasResources = function(costs)
        for resource, amount in pairs(costs) do
            if (G.GameState.Resources[resource] or 0) < amount then
                return false
            end
        end
        return true
    end
    G.WorldUpgradeData = { SongA = { Name = "SongA" }, SongB = { Name = "SongB" },
        SongC = { Name = "SongC", Cost = { CosmeticsPoints = 200 } } }
    local next_id = 9300
    local screen = { Name = "MusicPlayer", KeepOpen = true, ItemsPerPage = 1, ScrollOffset = 0, ButtonIds = {},
        AvailableItems = { G.WorldUpgradeData.SongA, G.WorldUpgradeData.SongB, G.WorldUpgradeData.SongC },
        Components = {
            CloseButton = { Id = 9291, OnPressedFunctionName = "CloseMusicPlayerScreen", ControlHotkeys = { "Cancel" }, X = 1700, Y = 1000 },
            ShuffleButton = { Id = 9292, OnPressedFunctionName = "MusicPlayerShuffle", X = 1600, Y = 1000 },
        } }
    G.CreateTextBox({ Id = 9291, Text = "Menu_Exit" })
    G.CreateTextBox({ Id = 9292, Text = "Menu_MusicPlayerShuffle" })
    G.MusicPlayerUpdateVisibility = function(live)
        sim.calls[#sim.calls + 1] = { name = "MusicPlayerUpdateVisibility", args = live.ScrollOffset }
        live.ButtonIds = {}
        local data = live.AvailableItems[live.ScrollOffset + 1]
        next_id = next_id + 1
        local purchased = G.GameState.WorldUpgrades[data.Name]
        live.Components[data.Name .. "Button"] = { Id = next_id, Data = data, Purchased = purchased, Screen = live,
            OnPressedFunctionName = purchased and "SelectMusicPlayerItem" or "HandleMusicPlayerPurchase",
            OnMouseOverFunctionName = "MouseOverMusicPlayerItem" }
        live.ButtonIds[1] = next_id
    end
    G.MusicPlayerUpdateVisibility(screen)
    G.ActiveScreens.MusicPlayer = screen
    G.ActiveScreenOrder[#G.ActiveScreenOrder + 1] = "MusicPlayer"
    return screen
end

-- The Learned Sage's functions, as RunHistoryLogic draws them (the waits
-- and pictures left out): a page of night buttons from the newest; hovering
-- a night selects it, fills its details and shows its tab's items.
function ui.run_history_functions(sim)
    local G = sim.G
    local next_id = 9100
    G.RunHistoryScreenShowCategory = function(screen, index)
        for _, id in ipairs(screen.IconIds or {}) do
            for key, component in pairs(screen.Components) do
                if type(component) == "table" and component.Id == id then
                    screen.Components[key] = nil
                end
            end
        end
        screen.IconIds = {}
        screen.ActiveCategoryIndex = index
        local run = G.GameState.RunHistory[screen.RunIndex] or G.CurrentRun
        screen.SortedTraits = run.Traits
        local category = screen.ItemCategories[index]
        for _, data in ipairs(category.Vows and run.Vows or run.Traits) do
            next_id = next_id + 1
            screen.Components["Icon" .. data.Name] = { Id = next_id, Data = data, Screen = screen,
                OnMouseOverFunctionName = "MouseOverRunHistoryItem" }
            screen.IconIds[#screen.IconIds + 1] = next_id
        end
    end
    G.RunHistoryScreenNextCategory = function(screen)
        G.RunHistoryScreenShowCategory(screen, screen.ActiveCategoryIndex % #screen.ItemCategories + 1)
    end
    G.RunHistoryMouseOverRun = function(button)
        local screen = button.Screen
        screen.RunIndex = button.RunIndex
        local run = button.Run
        local c = screen.Components
        G.ModifyTextBox({ Id = c.TimeText.Id, Text = run.Time })
        G.ModifyTextBox({ Id = c.RunDataTitle1.Id, Text = "RunHistoryScreen_Weapon" })
        G.ModifyTextBox({ Id = c.RunDataValue1.Id, Text = run.Weapon })
        G.ModifyTextBox({ Id = c.RunDataTitle2.Id, Text = "RunHistoryScreen_KeepsakePlural" })
        G.ModifyTextBox({ Id = c.RunDataValue2.Id, Text = run.Keepsakes[1] })
        G.ModifyTextBox({ Id = c.RunDataTitle3.Id, Text = " " })
        G.ModifyTextBox({ Id = c.RunDataValue3.Id, Text = run.Keepsakes[2] or " " })
        G.RunHistoryScreenShowCategory(screen, screen.ActiveCategoryIndex)
    end
    G.RunHistoryUpdateVisibility = function(screen)
        sim.calls[#sim.calls + 1] = { name = "RunHistoryUpdateVisibility", args = screen.ScrollOffset }
        local first = screen.NumItems - screen.ScrollOffset
        for index = first, math.max(1, first - screen.ItemsPerPage + 1), -1 do
            next_id = next_id + 1
            screen.Components["RunButton" .. index] = { Id = next_id, RunIndex = index, Screen = screen,
                Run = G.GameState.RunHistory[index] or G.CurrentRun, OnMouseOverFunctionName = "RunHistoryMouseOverRun" }
        end
    end
end

-- The Learned Sage: two past nights (Underworld, cleared; Surface, slain in
-- Erebus by an elite Wretched Shade) and the night under way, a page of two;
-- boons and vows tabs.
function ui.open_run_history(sim)
    local G = sim.G
    G.RunResultData = { BountySuccess = 3, BountyFail = 4 }
    G.WasRunSuccess = function(run)
        return run.Cleared == true
    end
    G.WasSurfaceRun = function(run)
        return run.Surface == true
    end
    G.WasUnderworldRun = function(run)
        return not run.Surface
    end
    G.RoomData = { F_Boss01 = { ResultText = "ResultErebus" } }
    G.EnemyData = { GuardElite = { InheritFrom = { "Elite", "Guard" } } }
    G.GetBoonRarityFromData = function(data)
        return data.Rarity or "Common"
    end
    G.TraitData = { ZeusStrike = { Name = "ZeusStrike", Slot = "Melee", Rarity = "Rare" },
        AspectA = { Name = "AspectA", Slot = "Aspect", Rarity = "Rare" } }
    G.MetaUpgradeData = { VowA = { Name = "VowA" } }
    local traits = { G.TraitData.AspectA, G.TraitData.ZeusStrike }
    G.GameState.RunHistory = {
        { Cleared = true, Time = "Underworld clear", Weapon = "WeaponStaffSwing", Keepsakes = { "KeepsakeA" },
            Traits = traits, Vows = { G.MetaUpgradeData.VowA }, ShrineUpgradesCache = { VowA = 2 }, ShrinePointsCache = 4 },
        { Surface = true, EndingRoomName = "F_Boss01", KilledByName = "GuardElite", Time = "12:34.56",
            Weapon = "WeaponStaffSwing", Keepsakes = { "KeepsakeA", "KeepsakeC" }, Traits = traits,
            Vows = { G.MetaUpgradeData.VowA }, ShrineUpgradesCache = { VowA = 1 }, ShrinePointsCache = 2 },
    }
    G.CurrentRun.Traits, G.CurrentRun.Vows, G.CurrentRun.Keepsakes = traits, {}, {}
    local screen = { Name = "RunHistory", KeepOpen = true, NumItems = 3, ItemsPerPage = 2, ScrollOffset = 0,
        ButtonName = "RunButton", ActiveCategoryIndex = 1, MaxVisibleRunDataEntries = 3, IconIds = {},
        ItemCategories = { { Name = "TraitTray_Category_Traits" }, { Name = "TraitTray_Category_ShrineUpgrades", Vows = true } },
        Components = { CloseButton = { Id = 9091, OnPressedFunctionName = "CloseRunHistoryScreen", ControlHotkeys = { "Cancel" }, X = 1700, Y = 1000 } } }
    G.CreateTextBox({ Id = 9091, Text = "Menu_Exit" })
    for i, key in ipairs({ "TimeText", "RunDataTitle1", "RunDataValue1", "RunDataTitle2", "RunDataValue2",
        "RunDataTitle3", "RunDataValue3" }) do
        screen.Components[key] = { Id = 9080 + i }
        G.CreateTextBox({ Id = 9080 + i, Text = " " })
    end
    G.RunHistoryUpdateVisibility(screen)
    -- The game selects the newest past night on opening.
    G.RunHistoryMouseOverRun(screen.Components.RunButton2)
    G.ActiveScreens.RunHistory = screen
    G.ActiveScreenOrder[#G.ActiveScreenOrder + 1] = "RunHistory"
    return screen
end

-- The Record Keeper on Nocturnal Arms: the staff's base aspect (merged
-- with the staff itself) and Aspect A, sorted by times used; Sort cycles
-- the column.
function ui.open_game_stats(sim)
    local G = sim.G
    G.TraitData = { BaseStaffAspect = { Name = "BaseStaffAspect", Slot = "Aspect", RequiredWeapon = "WeaponStaffSwing" },
        AspectA = { Name = "AspectA", Slot = "Aspect", RequiredWeapon = "WeaponStaffSwing" },
        WeaponStaffDummy = { Name = "WeaponStaffDummy", Slot = "Aspect" } }
    G.ScreenData = { WeaponUpgradeScreen = { FreeUnlocks = { WeaponStaffSwing = "BaseStaffAspect" } } }
    G.GameState.LifetimeTraitStats = {
        BaseStaffAspect = { UseCount = 3, ClearCount = 1, FastestTimeUnderworld = 900 },
        WeaponStaffDummy = { UseCount = 2, FastestTimeUnderworld = 800, HighestShrinePointsUnderworld = 4 },
        AspectA = { UseCount = 4, ClearCount = 2, FastestTimeUnderworld = 1000, HighestShrinePointsUnderworld = 8 },
    }
    G.GameState.RunHistoryGameStatsSortMode = 1
    G.PassesTraitFilter = function(filter, name)
        return filter == "GameStats_Weapons" and G.TraitData[name] ~= nil
    end
    G.GetDisplayName = function(args)
        local entry = ui.TEXT[args.Text]
        return entry and entry[1] or args.Text
    end
    G.GetTimerString = function(seconds)
        return string.format("%02d:%02d.00", math.floor(seconds / 60), seconds % 60)
    end
    G.GameStatsScreenSort = function(a, b)
        if a.Value ~= b.Value then
            if a.Value == nil then
                return false
            elseif b.Value == nil then
                return true
            end
            return a.Value > b.Value
        end
        return a.DisplayName < b.DisplayName
    end
    G.GameStatsChangeSortMode = function()
        G.GameState.RunHistoryGameStatsSortMode = G.GameState.RunHistoryGameStatsSortMode % 6 + 1
    end
    local screen = { Name = "GameStats", KeepOpen = true, ActiveCategoryIndex = 1,
        TraitFilters = { { Name = "GameStats_Weapons" }, { Name = "GameStats_Keepsakes" } },
        WeaponBaseAspectMapping = { BaseStaffAspect = "WeaponStaffDummy" },
        SortKeys = { "UseCount", "ClearCount", "FastestTimeUnderworld", "HighestShrinePointsUnderworld",
            "FastestTimeSurface", "HighestShrinePointsSurface" },
        SortInReverse = { FastestTimeUnderworld = true, FastestTimeSurface = true },
        Components = {
            ChangeSortMode = { Id = 9001, OnPressedFunctionName = "GameStatsChangeSortMode", X = 1500, Y = 1000 },
            CloseButton = { Id = 9002, OnPressedFunctionName = "CloseGameStatsScreen", ControlHotkeys = { "Cancel" }, X = 1700, Y = 1000 },
        } }
    G.CreateTextBox({ Id = 9001, Text = "Menu_Sort" })
    G.CreateTextBox({ Id = 9002, Text = "Menu_Exit" })
    G.ActiveScreens.GameStats = screen
    G.ActiveScreenOrder[#G.ActiveScreenOrder + 1] = "GameStats"
    return screen
end

function ui.open_talents(sim, read_only)
    local G = sim.G
    local tree = {
        { [2] = { Name = "StarA", LinkTo = { 2 }, Invested = true }, [4] = { Name = "StarB", LinkTo = { 4 } } },
        { [2] = { Name = "StarC", LinkTo = { 1, 3 }, RarityText = "TraitLevel_TalentLvl3", StatLine = "SpeedStat" },
            [4] = { Name = "StarE", LinkTo = { 3 } } },
        { [1] = { Name = "StarD" }, [3] = { Name = "StarF", LinkTo = { 3 } } },
        { [3] = { Name = "StarG" } },
        Name = "Test",
    }
    -- As CreateTalentTree adds the back links.
    for depth, tier in ipairs(tree) do
        for s, node in pairs(tier) do
            for _, to in ipairs(node.LinkTo or {}) do
                local target = tree[depth + 1] and tree[depth + 1][to]
                if target then
                    target.LinkFrom = target.LinkFrom or {}
                    table.insert(target.LinkFrom, s)
                end
            end
        end
    end
    G.CurrentRun.Hero.SlottedSpell = { Name = "Polymorph", Talents = tree }
    G.CurrentRun.NumTalentPoints = 1
    local screen = { Name = "TalentScreen", KeepOpen = true, ReadOnly = read_only, Components = {} }
    local next_id = 4000
    local function part(key)
        next_id = next_id + 1
        screen.Components[key] = { Id = next_id }
        G.CreateTextBox({ Id = next_id, Text = " " })
        return next_id
    end
    for _, key in ipairs({ "TitleBox", "RarityBox", "DetailsBacking", "StatLineLeft", "StatLineRight", "StatLineLeft2",
        "StatLineRight2", "TitleText", "FlavorText", "SpellText", "SpellDescription" }) do
        part(key)
    end
    G.ModifyTextBox({ Id = screen.Components.TitleText.Id, Text = "TalentScreenMenu_Title" })
    G.ModifyTextBox({ Id = screen.Components.SpellText.Id, Text = "HexA", LuaKey = "TooltipData", LuaValue = {} })
    G.ModifyTextBox({ Id = screen.Components.SpellDescription.Id, Text = "HexA", UseDescription = true,
        LuaKey = "TooltipData", LuaValue = {} })
    for i, tier in ipairs(tree) do
        for s, talent in pairs(tier) do
            next_id = next_id + 1
            screen.Components["TalentObject" .. i .. "_" .. s] = {
                Id = next_id, Data = talent, Screen = screen, TalentColumn = i, TalentRow = s,
                OnPressedFunctionName = not read_only and "OnTalentPressed" or nil,
                OnMouseOverFunctionName = "MouseOverTalentButton",
            }
        end
    end
    sim.update_talents(screen)
    G.ActiveScreens.TalentScreen = screen
    G.ActiveScreenOrder[#G.ActiveScreenOrder + 1] = "TalentScreen"
    return screen
end

return ui
