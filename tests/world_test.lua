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
        local p = at[args.Id]
        return p and { X = p.X, Y = p.Y }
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
    eq(said(sim), "! Exits, Zeus, locked, 1 of 2")
    press(sim, "Down")
    eq(said(sim), "! Pom of Power, miniboss, 2 of 2")
    press(sim, "Right")
    eq(said(sim), "! Pom of Power, miniboss, 2 of 2", "exits are last")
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
