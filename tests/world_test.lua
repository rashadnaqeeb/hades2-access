-- The teleport list: the room's things in columns, in a fixed order, and
-- choosing one teleports the player beside it.

local ui = dofile("tests/ui.lua")
local setup, press, pad = ui.setup, ui.press, ui.pad

ui.TEXT.ZeusUpgrade = { "Zeus" }
ui.TEXT.StackUpgrade = { "Pom of Power" }
ui.TEXT.HermesUpgrade = { "Hermes" }
ui.TEXT.HealthFountain = { "Fountain" }
ui.TEXT.HarvestPoint = { "Flora" }
ui.TEXT.WeaponStaffSwing = { "Witch's Staff" }
ui.TEXT.WeaponDagger = { "Sister Blades" }
ui.TEXT.UnusedWeaponBonusTrait = { "Grave Thirst" }
ui.TEXT.TraitQuestItem = { "{$Keywords.QuestItem}" }
ui.TEXT.QuestItem = { "{!Icons.FatedChoice} Fated Choice", "A Prophecy indicates you will choose this." }

local HERO = 1

-- A room: the hero at the origin, things around, and the game functions
-- the list and the teleport call. After a teleport the use target is the
-- nearest usable thing within 150 units, as the game picks one.
local function room(sim, extra)
    local G = sim.G
    local at = { [HERO] = { X = 0, Y = 0 } }
    local unusable = {}
    sim.at, sim.unusable = at, unusable
    local function place(id, x, y, object)
        at[id] = { X = x, Y = y }
        return object
    end
    G.CurrentRun = { Hero = { ObjectId = HERO, Weapons = {} }, CurrentRoom = {} }
    G.SessionMapState = {}
    G.MapState = {
        OfferedExitDoors = {
            [10] = place(10, 500, 0, { Name = "ExitDoor", ReadyToUse = false,
                Room = { ChosenRewardType = "Boon", ForceLootName = "ZeusUpgrade" } }),
            [11] = place(11, -800, 0, { Name = "ExitDoor", ReadyToUse = true,
                Room = { ChosenRewardType = "StackUpgrade", RewardPreviewIcon = "RoomRewardSubIcon_Miniboss" } }),
        },
        ActiveObstacles = {
            [30] = place(30, 0, 300, { Name = "HealthFountain", OnUsedFunctionName = "UseHealthFountain" }),
            [31] = place(31, 0, -100, { Name = "HarvestPoint" }),
            [32] = place(32, 50, 50, { Name = "Bench" }),
        },
    }
    unusable[32] = true
    G.LootObjects = { [20] = place(20, 200, 0, { Name = "HermesUpgrade" }) }
    G.ActiveEnemies = {
        [40] = place(40, 100, 100, { Name = "NPC_Hecate_01", DamageType = "Neutral" }),
        [41] = place(41, 30, 0, { Name = "Swarmer", DamageType = "Enemy" }),
    }
    if extra then
        extra(G, place)
    end
    local next_id = 1000
    sim.groups = sim.groups or {}
    G.GetIds = function(args)
        return sim.groups[args.Name] or {}
    end
    G.GetLocation = function(args)
        -- As the game: an empty location for an id not on the map.
        local p = at[args.Id]
        return p and { X = p.X, Y = p.Y } or {}
    end
    G.GetDistance = function(args)
        local a, b = at[args.Id], at[args.DestinationId]
        return math.sqrt((a.X - b.X) ^ 2 + (a.Y - b.Y) ^ 2)
    end
    G.IsUseable = function(args)
        return at[args.Id] ~= nil and not unusable[args.Id]
    end
    G.IsAlive = function()
        return true
    end
    G.SpawnObstacle = function(args)
        next_id = next_id + 1
        at[next_id] = { X = args.LocationX, Y = args.LocationY }
        return next_id
    end
    G.IsLocationBlocked = function()
        return false
    end
    G.IsLocationValid = function()
        return true
    end
    G.wait = function() end
    G.Teleport = function(args)
        sim.calls[#sim.calls + 1] = { name = "Teleport", args = args }
        at[HERO] = { X = args.OffsetX, Y = args.OffsetY }
        local best, best_d = nil, 150
        for id, p in pairs(at) do
            if id ~= HERO and id < 1000 and not unusable[id] then
                local d = math.sqrt((p.X - args.OffsetX) ^ 2 + (p.Y - args.OffsetY) ^ 2)
                if d < best_d then
                    best, best_d = id, d
                end
            end
        end
        G.SessionMapState.ActiveUseTarget = best and { ObjectId = best } or nil
    end
end

local function said(sim)
    return sim.spoken[#sim.spoken]
end

test("M opens the list on the nearest interactable, its column named", function()
    local sim = setup()
    room(sim)
    press(sim, "M")
    sim.host.tick(0.016, 0)
    eq(said(sim), "Interactables, Fountain")
end)

test("columns go left to right in a fixed order, empty ones skipped, enemies and unusable things left out", function()
    local sim = setup()
    room(sim)
    press(sim, "M")
    sim.host.tick(0.016, 0)
    press(sim, "Right")
    eq(said(sim), "! Rewards, Hermes, 1 of 2", "not by distance: Flora is nearer")
    press(sim, "Down")
    eq(said(sim), "! Flora, 2 of 2")
    press(sim, "Right")
    eq(said(sim), "! NPCs, Hecate", "from the bottom of a longer column")
    press(sim, "Right")
    eq(said(sim), "! Exits, Pom of Power, miniboss", "the locked door is left out")
    press(sim, "Right")
    eq(said(sim), "! Interactables, Fountain", "exits are last, and Right from them wraps to the first column")
    press(sim, "Left")
    eq(said(sim), "! Exits, Pom of Power, miniboss", "Left from the first column wraps to the exits")
end)

test("d-pad down opens the list, and then moves down in it", function()
    local sim = setup()
    room(sim)
    pad(sim, "button 12 down")
    pad(sim, "button 12 up")
    sim.host.tick(0.016, 0)
    eq(said(sim), "Interactables, Fountain")
    press(sim, "Right")
    pad(sim, "button 12 down")
    eq(said(sim), "! Flora, 2 of 2")
end)

test("choosing a thing closes the list and teleports beside it", function()
    local sim = setup()
    room(sim)
    press(sim, "M")
    sim.host.tick(0.016, 0)
    press(sim, "Right")
    press(sim, "Return")
    eq(said(sim), "! Hermes")
    eq(sim.G.SessionMapState.ActiveUseTarget.ObjectId, 20)
    sim.host.tick(0.016, 0)
    ok(not sim.swallowed:find("k124", 1, true), "the list closed: the arrows are the game's again")
end)

test("a thing that never becomes the use target is named as reached, and logged", function()
    local sim = setup()
    room(sim)
    -- Hecate stands right beside the bench the game would pick instead.
    sim.G.Teleport = function(args)
        sim.at[HERO] = { X = args.OffsetX, Y = args.OffsetY }
        sim.G.SessionMapState.ActiveUseTarget = { ObjectId = 30 }
    end
    press(sim, "M")
    sim.host.tick(0.016, 0)
    press(sim, "Right")
    press(sim, "Right")
    press(sim, "Return")
    eq(said(sim), "! Hecate")
    ok(sim.logged[#sim.logged]:find("not the use target", 1, true), sim.logged[#sim.logged])
end)

test("with nowhere to stand the teleport fails and the player stays", function()
    local sim = setup()
    room(sim)
    sim.G.IsLocationBlocked = function()
        return true
    end
    press(sim, "M")
    sim.host.tick(0.016, 0)
    press(sim, "Return")
    eq(said(sim), "! Teleport failed")
    eq(ui.last_call(sim, "Teleport"), nil)
end)

test("Escape closes the list without moving", function()
    local sim = setup()
    room(sim)
    press(sim, "M")
    sim.host.tick(0.016, 0)
    press(sim, "Escape")
    sim.host.tick(0.016, 0)
    ok(not sim.swallowed:find("k53", 1, true), "Escape is the game's again")
    eq(ui.last_call(sim, "Teleport"), nil)
end)

test("the list closes when the room is left", function()
    local sim = setup()
    room(sim)
    press(sim, "M")
    sim.host.tick(0.016, 0)
    sim.G.CurrentRun.CurrentRoom.Leaving = true
    sim.host.tick(0.016, 0)
    ok(not sim.swallowed:find("k124", 1, true), sim.swallowed)
end)

test("an empty room says so and opens nothing", function()
    local sim = setup()
    room(sim, function(G)
        G.MapState = {}
        G.LootObjects = {}
        G.ActiveEnemies = {}
    end)
    press(sim, "M")
    eq(said(sim), "! Nothing here")
end)

test("weapons read equipped and Grave Thirst; the garden is numbered in plot order", function()
    local sim = setup()
    room(sim, function(G, place)
        G.MapState.WeaponKits = {
            [50] = place(50, 900, 0, { Name = "WeaponStaffSwing" }),
            [51] = place(51, 60, 0, { Name = "WeaponDagger" }),
        }
        G.CurrentRun.Hero.Weapons = { WeaponStaffSwing = true }
        G.CurrentRun.BonusUnusedWeaponName = "WeaponDagger"
        G.IsBonusUnusedWeapon = function(name)
            return name == "WeaponDagger"
        end
        G.GameState = { WorldUpgrades = {}, GardenPlots = {
            [61] = place(61, 10, 0, { SeedName = "Seed", ReadyForHarvest = true }),
            [60] = place(60, 2000, 0, {}),
        } }
        G.GardenData = { PlotOrder = { 60, 61 } }
    end)
    local lines = sim.host.dev("world")
    ok(lines:find("garden\t60\tPlot 1, empty", 1, true), lines)
    ok(lines:find("garden\t61\tPlot 2, ready", 1, true), lines)
    ok(lines:find("weapons\t50\tWitch's Staff, equipped\nweapons\t51\tSister Blades, Grave Thirst", 1, true), lines)
end)

test("the button that chose stays the mod's until released, so the game sees no press", function()
    local sim = setup()
    room(sim)
    press(sim, "M")
    sim.host.tick(0.016, 0)
    pad(sim, "button 0 down")
    sim.host.tick(0.016, 0)
    sim.host.tick(0.016, 0)
    ok(not sim.swallowed:find("k124", 1, true), "the list closed")
    ok(sim.swallowed:find("b0", 1, true), "A is still held: " .. sim.swallowed)
    pad(sim, "button 0 up")
    sim.host.tick(0.016, 0)
    ok(not sim.swallowed:find("b0", 1, true), "released: " .. sim.swallowed)
end)

test("the list sounds as the game's menus: opening, each move, closing", function()
    local sim = setup()
    room(sim)
    local function sounds()
        local names = {}
        for _, call in ipairs(sim.calls) do
            if call.name == "PlaySound" then
                names[#names + 1] = call.args.Name:match("[^/]+$")
            end
        end
        return table.concat(names, " ")
    end
    press(sim, "M")
    sim.host.tick(0.016, 0)
    eq(sounds(), "GeneralWhooshMENULoud")
    press(sim, "Right")
    press(sim, "Down")
    eq(sounds(), "GeneralWhooshMENULoud DialoguePanelOutMenu DialoguePanelOutMenu")
    press(sim, "Escape")
    eq(sounds(), "GeneralWhooshMENULoud DialoguePanelOutMenu DialoguePanelOutMenu GeneralWhooshMENULoudLow")
end)

test("a teleport across a gateway stops on it first, as walking through would", function()
    local sim = setup()
    room(sim, function(_, place)
        -- The west side's gateway at x -400, the east side's at -200: the
        -- hero, at the origin, is east; the Pom door, at -800, west.
        place(70, -400, 0)
        place(71, -200, 0)
        sim.groups = { WestSideEntrance = { 70 }, EastSideEntrance = { 71 } }
    end)
    press(sim, "M")
    sim.host.tick(0.016, 0)
    for _ = 1, 3 do
        press(sim, "Right")
    end
    press(sim, "Down")
    press(sim, "Return")
    local moves = {}
    for _, call in ipairs(sim.calls) do
        if call.name == "Teleport" then
            moves[#moves + 1] = string.format("%.0f", call.args.OffsetX)
        end
    end
    eq(moves[1], "-400", "the west gateway first")
    eq(#moves, 2)
    eq(said(sim), "! Pom of Power, miniboss")
end)

test("a teleport on one side of a gateway does not stop on it", function()
    local sim = setup()
    room(sim, function(_, place)
        place(70, -400, 0)
        place(71, -200, 0)
        sim.groups = { WestSideEntrance = { 70 }, EastSideEntrance = { 71 } }
    end)
    press(sim, "M")
    sim.host.tick(0.016, 0)
    press(sim, "Return")
    local moves = 0
    for _, call in ipairs(sim.calls) do
        moves = moves + (call.name == "Teleport" and 1 or 0)
    end
    eq(moves, 1, "the fountain is east too")
end)

test("from between two gateways, as from the tent, a teleport to one end stops on its gateway", function()
    local sim = setup()
    room(sim, function(_, place)
        place(70, -400, 0)
        place(71, -200, 0)
        sim.groups = { WestSideEntrance = { 70 }, EastSideEntrance = { 71 } }
        -- The hero stands between the gateways, though nearer the west's.
        place(HERO, -320, 900)
    end)
    press(sim, "M")
    sim.host.tick(0.016, 0)
    for _ = 1, 3 do
        press(sim, "Right")
    end
    press(sim, "Down")
    press(sim, "Return")
    local moves = {}
    for _, call in ipairs(sim.calls) do
        if call.name == "Teleport" then
            moves[#moves + 1] = string.format("%.0f", call.args.OffsetX)
        end
    end
    eq(moves[1], "-400", "the west gateway first")
    ok(sim.logged[#sim.logged - 1]:find("crossing WestSideEntrance", 1, true) or
        sim.logged[#sim.logged]:find("crossing WestSideEntrance", 1, true), table.concat(sim.logged, "\n"))
end)

test("a spot where Melinoë would not fit is passed over", function()
    local sim = setup()
    room(sim)
    -- The first spot, toward the hero from the fountain, is too tight.
    sim.G.IsLocationValid = function(args)
        local at = sim.at[args.DestinationId]
        return not (math.abs(at.X) < 1 and math.abs(at.Y - 220) < 1)
    end
    press(sim, "M")
    sim.host.tick(0.016, 0)
    press(sim, "Return")
    local first = ui.last_call(sim, "Teleport")
    ok(not (math.abs(first.OffsetX) < 1 and math.abs(first.OffsetY - 220) < 1), "landed elsewhere")
    eq(said(sim), "! Fountain")
end)

test("a spot Melinoë could not walk to is passed over", function()
    local sim = setup()
    room(sim)
    -- No path to the first spot, toward the hero from the fountain.
    sim.G.Hades2AccessNative.path = function(_, x, y)
        if math.abs(x) < 1 and math.abs(y - 220) < 1 then
            return 4
        end
        return 1, x, y
    end
    press(sim, "M")
    sim.host.tick(0.016, 0)
    press(sim, "Return")
    local first = ui.last_call(sim, "Teleport")
    ok(not (math.abs(first.OffsetX) < 1 and math.abs(first.OffsetY - 220) < 1), "landed elsewhere")
    eq(said(sim), "! Fountain")
end)

-- A pathfinder where walking reaches nothing, but dashing does: a long
-- step from (0, 40) to (0, 220) on the way to each spot.
local function dash_only(sim)
    sim.G.Hades2AccessNative.path = function(_, x, y, _, hop)
        if not hop then
            return 4
        end
        return 1, x, y, "0,40,0,220"
    end
end

test("where walking reaches nothing, she dashes there, each hop in sight", function()
    local sim = setup()
    room(sim)
    dash_only(sim)
    local sighted = {}
    sim.G.HasLineOfSight = function(args)
        local a, b = sim.at[args.Id], sim.at[args.DestinationId]
        sighted[#sighted + 1] = string.format("%.0f,%.0f>%.0f,%.0f", a.X, a.Y, b.X, b.Y)
        return true
    end
    press(sim, "M")
    sim.host.tick(0.016, 0)
    press(sim, "Return")
    eq(said(sim), "! Fountain")
    local first = ui.last_call(sim, "Teleport")
    eq(string.format("%.0f %.0f", first.OffsetX, first.OffsetY), "0 220")
    eq(sighted[1], "0,40>0,220", "the hop's line was checked")
    ok(table.concat(sim.logged, "\n"):find("dashing 320", 1, true), "logged")
end)

test("a dash whose hop crosses a wall does not count", function()
    local sim = setup()
    room(sim)
    dash_only(sim)
    sim.G.HasLineOfSight = function()
        return false
    end
    press(sim, "M")
    sim.host.tick(0.016, 0)
    press(sim, "Return")
    eq(said(sim), "! Teleport failed")
    eq(ui.last_call(sim, "Teleport"), nil)
end)

test("with no walk and no dash anywhere, the teleport fails", function()
    local sim = setup()
    room(sim)
    sim.G.Hades2AccessNative.path = function()
        return 4
    end
    press(sim, "M")
    sim.host.tick(0.016, 0)
    press(sim, "Return")
    eq(said(sim), "! Teleport failed")
    eq(ui.last_call(sim, "Teleport"), nil)
end)

test("Melinoë stands where the pathfinder's walk ends", function()
    local sim = setup()
    room(sim)
    sim.G.Hades2AccessNative.path = function(_, x, y)
        return 1, x + 30, y + 10
    end
    press(sim, "M")
    sim.host.tick(0.016, 0)
    press(sim, "Return")
    local first = ui.last_call(sim, "Teleport")
    eq(string.format("%.0f %.0f", first.OffsetX, first.OffsetY), "30 230")
    eq(said(sim), "! Fountain")
end)

test("a thing usable only from a spot the walks stop short of is reached from the spot itself", function()
    local sim = setup()
    room(sim)
    -- Every walk ends 30 units off its spot; the fountain is usable only
    -- from the first spot, 80 units toward the hero from it.
    sim.G.Hades2AccessNative.path = function(_, x, y)
        return 1, x + 30, y + 10
    end
    sim.G.Teleport = function(args)
        sim.at[HERO] = { X = args.OffsetX, Y = args.OffsetY }
        local exact = math.abs(args.OffsetX) < 0.5 and math.abs(args.OffsetY - 220) < 0.5
        sim.G.SessionMapState.ActiveUseTarget = exact and { ObjectId = 30 } or nil
        sim.calls[#sim.calls + 1] = { name = "Teleport", args = args }
    end
    press(sim, "M")
    sim.host.tick(0.016, 0)
    press(sim, "Return")
    local last = ui.last_call(sim, "Teleport")
    eq(string.format("%.0f %.0f", last.OffsetX, last.OffsetY), "0 220")
    eq(said(sim), "! Fountain")
    ok(not sim.logged[#sim.logged]:find("not the use target", 1, true), sim.logged[#sim.logged])
end)

test("stands on a floor trap come after those clear of it", function()
    local sim = setup()
    room(sim)
    -- The first spot, toward the hero from the fountain, is on lava.
    sim.G.IsLocationBlocked = function(args)
        local at = sim.at[args.Id]
        return args.CheckUnits == true and math.abs(at.X) < 1 and math.abs(at.Y - 220) < 1
    end
    press(sim, "M")
    sim.host.tick(0.016, 0)
    press(sim, "Return")
    local first = ui.last_call(sim, "Teleport")
    ok(not (math.abs(first.OffsetX) < 1 and math.abs(first.OffsetY - 220) < 1), "landed clear of it")
    eq(said(sim), "! Fountain")
end)

test("a thing amid floor traps is reached from a trap", function()
    local sim = setup()
    room(sim)
    sim.G.IsLocationBlocked = function(args)
        return args.CheckUnits == true
    end
    press(sim, "M")
    sim.host.tick(0.016, 0)
    press(sim, "Return")
    eq(said(sim), "! Fountain")
end)

test("Charon's wares are named by what is on sale, with the price, once, after one was bought too", function()
    ui.TEXT.Money_Short = { "Gold" }
    ui.TEXT.ZeusUpgrade = { "Zeus" }
    local sim = setup()
    room(sim, function(G, place)
        G.LootObjects[50] = place(50, 0, -300, { Name = "ZeusUpgrade", ResourceCosts = { Money = 150 } })
        -- The first ware was bought: the game blanks its slot.
        G.CurrentRun.CurrentRoom.Store = { SpawnedStoreItems = { [1] = nil, [2] = { ObjectId = 50, KitId = 9 } } }
        G.ResourceData = { Money = { CostTextId = "Money_Short" } }
    end)
    press(sim, "M")
    sim.host.tick(0.016, 0)
    press(sim, "Right")
    eq(said(sim), "! Rewards, Hermes, 1 of 2", "the boon on sale is not a reward")
    press(sim, "Right")
    press(sim, "Right")
    eq(said(sim), "! Services, Zeus, 150 Gold")
end)

test("a Fields cage is named by its reward; a switch by what it inherits from", function()
    ui.TEXT.MaxHealthDrop = { "Centaur Heart" }
    ui.TEXT.ChallengeSwitch = { "Infernal Trove" }
    local sim = setup()
    room(sim, function(G, place)
        G.MapState.ActiveObstacles[60] = place(60, 0, -600, { Name = "FieldsRewardCage", RewardId = 61 })
        G.MapState.ActiveObstacles[61] = place(61, 0, -600, { Name = "MaxHealthDrop" })
        G.MapState.ActiveObstacles[62] = place(62, 0, -900, { Name = "TimeChallengeSwitch_Money", ObjectId = 62 })
        G.ObstacleData = { TimeChallengeSwitch_Money = { InheritFrom = { "ChallengeSwitch" } } }
        G.ConsumableData = { MaxHealthDrop = {} }
        G.CurrentRun.CurrentRoom.ChallengeSwitch = G.MapState.ActiveObstacles[62]
    end)
    sim.unusable[61] = true
    press(sim, "M")
    sim.host.tick(0.016, 0)
    press(sim, "Right")
    local heard = {}
    for _ = 1, 5 do
        heard[#heard + 1] = said(sim)
        press(sim, "Down")
    end
    local all = table.concat(heard, " / ")
    ok(all:find("Cage, Centaur Heart", 1, true), all)
    ok(all:find("Infernal Trove", 1, true), all)
    ok(all:find("1 of 4", 1, true), "Hermes, the cage, the trove and Flora; the caged reward is not listed itself: " .. all)
end)

test("a ship wheel shows mid-fight, but not while a required reward lies about", function()
    ui.TEXT.MetaCardPointsCommonBigDrop = { "Ashes" }
    local sim = setup()
    room(sim, function(G, place)
        G.MapState.ShipWheels = {
            [70] = place(70, 0, -500, { Name = "ShipsSteeringWheel", ChosenRewardType = "MetaCardPointsCommonBigDrop", ReadyToUse = true }),
        }
        G.MapState.ActiveObstacles[70] = G.MapState.ShipWheels[70]
    end)
    sim.G.CheckRoomExitsReady = function()
        return false
    end
    local required = true
    sim.G.HasRoomRequiredObject = function()
        return required
    end
    press(sim, "M")
    sim.host.tick(0.016, 0)
    press(sim, "Left")
    ok(not said(sim):find("Ashes", 1, true), "held while the reward is required: " .. said(sim))
    press(sim, "Escape")
    sim.host.tick(0.016, 0)
    required = false
    press(sim, "M")
    sim.host.tick(0.016, 0)
    press(sim, "Left")
    eq(said(sim), "! Exits, Ashes", "one Left away")
end)

test("an exit whose room holds what a prophecy asks for says so, as the game marks it", function()
    local sim = setup()
    room(sim, function(G)
        G.Keywords.QuestItem = "QuestItem"
        G.GameState.EncountersCompletedCache = {}
        G.MapState.OfferedExitDoors[11].Room.LegalEncounters = { "QuestEncounter" }
        G.HasActiveQuestForName = function(name)
            return name == "QuestEncounter"
        end
    end)
    press(sim, "M")
    sim.host.tick(0.016, 0)
    press(sim, "Right")
    press(sim, "Right")
    press(sim, "Right")
    eq(said(sim), "! Exits, Pom of Power, miniboss, Fated Choice")
end)

-- Prompts, labels and floating text -------------------------------------------

ui.TEXT.BiomeN = { "City of Ephyra" }
ui.TEXT.UseFountain = { "Drink" }
ui.TEXT.NPCUseTextTalkAndGift = { "Talk\n Gift" }
ui.TEXT.UseLoot = { "Take" }
ui.TEXT.FountainTimer = { "{$TempTextData.Left} Whiles" }
ui.TEXT.OutOfMoney = { "Out of Gold!" }
ui.TEXT.Ordered = { "{$MailboxStatus.BuyName} Ordered!" }
ui.TEXT.BlockHit = { "Blocked!" }
ui.TEXT.HealingAmount = { "+{$TempTextData.Amount}" }
ui.TEXT.UI_Mystery_Plus = { "+???" }
ui.TEXT.Health = { "{!Icons.Health} Life" }
ui.TEXT.Mana = { "{!Icons.Mana} Magick" }

-- The game's prompt, label and floating text functions, as the game draws
-- them, installed as the game does on a script run (a new generation).
local function world_text(sim)
    local G = sim.G
    local next_id = 5000
    G.ScreenAnchors = { UsePrompts = {} }
    G.ShowUseButton = function(id, target)
        next_id = next_id + 1
        G.ScreenAnchors.UsePrompts[id] = next_id
        G.CreateTextBox({ Id = next_id, Text = target.UseText, LuaKey = "TempTextData", LuaValue = target })
    end
    G.SpawnObstacle = function(args)
        next_id = next_id + 1
        sim.at[next_id] = { X = args.LocationX, Y = args.LocationY }
        return next_id
    end
    G.InCombatTextArgs = function() end
    G.FlyTextToUI = function() end
    G.PopOverheadText = function() end
    G.CheckCooldownNoTrigger = function(name)
        return name ~= "BlockedByCooldown"
    end
    sim.host.tick(0.016, 1)
end

test("coming near a thing says its name and what the player can do there", function()
    local sim = setup()
    room(sim)
    world_text(sim)
    sim.G.ShowUseButton(40, { UseText = "NPCUseTextTalkAndGift" })
    eq(said(sim), "Hecate, Talk. Gift")
end)

test("text floating over a thing is read with it, between its name and its prompt", function()
    local sim = setup()
    room(sim)
    world_text(sim)
    local G = sim.G
    local timer = G.SpawnObstacle({ Name = "BlankObstacle", DestinationId = 30 })
    G.CreateTextBox({ Id = timer, Text = "FountainTimer", LuaKey = "TempTextData", LuaValue = { Left = 3 } })
    -- Floating combat text is not a label.
    local riser = G.SpawnObstacle({ Name = "BlankObstacleNoTimeModifier", DestinationId = 30 })
    G.CreateTextBox({ Id = riser, Text = "OutOfMoney" })
    G.ShowUseButton(30, { UseText = "UseFountain" })
    eq(said(sim), "Fountain, 3 Whiles, Drink")
    G.Destroy({ Id = timer })
    G.ShowUseButton(30, { UseText = "UseFountain" })
    eq(said(sim), "Fountain, Drink", "a destroyed label is gone")
end)

test("a teleport's landing says the thing with its prompt, and things passed on the way are not spoken", function()
    local sim = setup()
    room(sim)
    world_text(sim)
    local G = sim.G
    local teleport = G.Teleport
    G.Teleport = function(args)
        teleport(args)
        G.ShowUseButton(31, { UseText = "UseLoot" })
        local target = G.SessionMapState.ActiveUseTarget
        if target then
            G.ShowUseButton(target.ObjectId, { UseText = "UseLoot" })
        end
    end
    press(sim, "M")
    sim.host.tick(0.016, 0)
    press(sim, "Right")
    local count = #sim.spoken
    press(sim, "Return")
    eq(said(sim), "! Hermes, Take")
    eq(#sim.spoken, count + 1, "only the landing is spoken")
    G.ShowUseButton(31, { UseText = "UseLoot" })
    eq(said(sim), "Flora, Take", "prompts are spoken again after the landing")
end)

test("floating text is spoken with its data, unless over an enemy or still cooling", function()
    local sim = setup()
    room(sim)
    world_text(sim)
    local G = sim.G
    G.InCombatTextArgs({ TargetHero = true, Text = "OutOfMoney" })
    eq(said(sim), "Out of Gold!")
    G.InCombatTextArgs({ TargetId = 30, Text = "Ordered", LuaKey = "MailboxStatus", LuaValue = { BuyName = "Psyche" } })
    eq(said(sim), "Psyche Ordered!")
    local count = #sim.spoken
    G.InCombatTextArgs({ TargetId = 41, Text = "BlockHit" })
    G.InCombatTextArgs({ TargetHero = true, Text = "BlockedByCooldown", Cooldown = 1 })
    eq(#sim.spoken, count, "nothing over the Swarmer, nothing still cooling")
    G.InCombatTextArgs({ TargetId = 40, Text = "BlockHit" })
    eq(said(sim), "Blocked!", "over an NPC it is spoken")
end)

test("resources gained and Life restored are spoken too, from their own functions", function()
    local sim = setup()
    room(sim)
    world_text(sim)
    local G = sim.G
    G.FlyTextToUI(nil, { Amount = 2, Text = "OutOfMoney" })
    eq(said(sim), "Out of Gold!")
    G.PopOverheadText({ Amount = 30, Text = "HealingAmount", TargetId = 40 })
    eq(said(sim), "+30 Life", "the game tells Life from Magick by colour alone")
    G.Color = { RoyalBlue = { 0, 0, 1, 1 }, UpgradeGreen = { 0, 1, 0, 1 } }
    G.PopOverheadText({ Amount = 20, Text = "HealingAmount", Color = G.Color.RoyalBlue })
    eq(said(sim), "+20 Magick")
    G.PopOverheadText({ Text = "UI_Mystery_Plus", Color = G.Color.UpgradeGreen })
    eq(said(sim), "Life restored", "an amount hidden as +??? has no words of its own")
    local count = #sim.spoken
    G.PopOverheadText({ Amount = 5, Text = "HealingAmount", TargetId = 41 })
    eq(#sim.spoken, count, "nothing over the Swarmer")
end)

test("a door the game holds shut is left out; an overlook is named", function()
    local sim = setup()
    room(sim, function(G, place)
        G.MapState.ActiveObstacles[33] = place(33, 0, 600, { Name = "EphyraExitDoor", UseText = "UseExitDoorWhileLocked" })
        G.MapState.ActiveObstacles[34] = place(34, 0, 700, { Name = "EphyraZoomObject", UseText = "UseZoomOutObject",
            OnUsedFunctionName = "EphyraZoomOut" })
    end)
    press(sim, "M")
    sim.host.tick(0.016, 0)
    eq(said(sim), "Interactables, Fountain, 1 of 2")
    press(sim, "Down")
    eq(said(sim), "! Overlook, 2 of 2", "last, with the flavor objects; the shut door is not listed")
end)

test("a unit the room requires broken, not a foe, leads the interactables", function()
    local sim = setup()
    room(sim, function(G, place)
        G.ActiveEnemies[42] = place(42, 0, 900, { Name = "SoulPylon", DamageType = "Ally" })
        G.MapState.RoomRequiredObjects = { [42] = G.ActiveEnemies[42] }
    end)
    sim.unusable[42] = true
    press(sim, "M")
    sim.host.tick(0.016, 0)
    eq(said(sim), "Interactables, Pylon, 1 of 2")
end)

test("a door back to a region's hub is named by the region", function()
    local sim = setup()
    room(sim, function(G)
        G.MapState.OfferedExitDoors[11].Room = { Name = "N_Hub", RoomSetName = "N", NoReward = true,
            HideRewardPreview = true }
    end)
    press(sim, "M")
    sim.host.tick(0.016, 0)
    press(sim, "Left")
    eq(said(sim), "! Exits, City of Ephyra")
end)

test("Ephyra's return doors go back to the city; a side room's door hides its reward, as the game does", function()
    local sim = setup()
    room(sim, function(G)
        G.MapState.OfferedExitDoors[11] = G.MapState.OfferedExitDoors[11]
        G.MapState.OfferedExitDoors[11].Name = "EphyraExitDoorReturnNE"
        G.MapState.OfferedExitDoors[11].ReturnToPreviousRoomName = "N_Hub"
        G.MapState.OfferedExitDoors[11].HideRewardPreview = true
        G.MapState.OfferedExitDoors[11].Room = { Name = "N_Combat22", RoomSetName = "N", ChosenRewardType = "MaxHealthDropBig" }
        G.MapState.OfferedExitDoors[10].ReadyToUse = true
        G.MapState.OfferedExitDoors[10].Room = { Name = "N_Sub09", RoomSetName = "N_SubRooms", ChosenRewardType = "RoomMoneyDrop" }
    end)
    press(sim, "M")
    sim.host.tick(0.016, 0)
    press(sim, "Left")
    eq(said(sim), "! Exits, Side room, 1 of 2")
    press(sim, "Down")
    eq(said(sim), "! City of Ephyra, 2 of 2")
end)

test("a side room's way out says it goes back, or to the city when it came from there", function()
    local sim = setup()
    local previous = { Name = "N_Combat10" }
    room(sim, function(G)
        G.MapState.OfferedExitDoors[11].Name = "N_SubRoomDoorReturn"
        G.MapState.OfferedExitDoors[11].ReturnToPreviousRoom = true
        G.MapState.OfferedExitDoors[11].HideRewardPreview = true
        G.MapState.OfferedExitDoors[11].Room = { Name = "N_Sub03", RoomSetName = "N_SubRooms" }
        G.GetPreviousRoom = function()
            return previous
        end
    end)
    press(sim, "M")
    sim.host.tick(0.016, 0)
    press(sim, "Left")
    eq(said(sim), "! Exits, Back")
    press(sim, "Escape")
    sim.host.tick(0.016, 0)
    previous = { Name = "N_Hub" }
    press(sim, "M")
    sim.host.tick(0.016, 0)
    press(sim, "Left")
    eq(said(sim), "! Exits, City of Ephyra")
end)

test("coming near a shut door names it by its kind, not its internal name", function()
    local sim = setup()
    room(sim, function(G, place)
        G.ObstacleData = { ExitDoor = {}, N_SubRoomDoor = { InheritFrom = { "ExitDoor" } },
            EphyraExitDoor = { InheritFrom = { "ExitDoor" } } }
        G.MapState.ActiveObstacles[35] = place(35, 0, 800, { Name = "N_SubRoomDoor", UseText = "UseExitDoorWhileLocked" })
        G.MapState.ActiveObstacles[36] = place(36, 0, 900, { Name = "EphyraExitDoor", UseText = "UseExitDoorWhileLocked" })
    end)
    world_text(sim)
    ui.TEXT.UseExitDoorWhileLocked = { "Proceed?" }
    sim.G.ShowUseButton(35, { UseText = "UseExitDoorWhileLocked" })
    eq(said(sim), "Side room, Proceed?")
    sim.G.ShowUseButton(36, { UseText = "UseExitDoorWhileLocked" })
    eq(said(sim), "Exit, Proceed?")
end)

test("Charon's Pom Slice, and a drop giving one resource named by the resource", function()
    local sim = setup()
    ui.TEXT.RandomPom = { "{!Icons.RandomPom} Pom Slice" }
    ui.TEXT.MixerNBoss = { "Wool" }
    room(sim, function(G, place)
        G.ConsumableData = { MixerNBossDrop = { AddResources = { MixerNBoss = 1 } } }
        G.MapState.OfferedExitDoors[11].Room = { ChosenRewardType = "MixerNBossDrop" }
        G.MapState.ActiveObstacles[37] = place(37, 0, 1000, { Name = "StoreRewardRandomStack",
            OnUsedFunctionName = "UseConsumableItem", UseText = "UseStoreRewardRandomStack" })
    end)
    sim.G.ConsumableData.StoreRewardRandomStack = {}
    press(sim, "M")
    sim.host.tick(0.016, 0)
    press(sim, "Left")
    eq(said(sim), "! Exits, Wool")
end)
