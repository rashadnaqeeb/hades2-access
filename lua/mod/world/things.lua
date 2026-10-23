-- What is in the room, for the teleport list: each thing the player can go
-- to, sorted into the list's columns.
--
-- Read live from the game's tables each time; only object ids are kept.
-- Each thing is { id, name, state }: id the object to stand beside, name
-- and state Messages (state optional). The columns, in order:
-- - interactables: whatever the player can use that no other column takes
--   (fountains, statues, the Crossroads' stations, flavor objects), led by
--   what the room requires broken before its exits open (Ephyra's pylons);
-- - rewards: loot, consumables and drops, gathering points, the challenge
--   objects, the Fields' sealed cages, and urns that hold gold;
-- - npcs: characters and shades, lore points, and one entry for the
--   nearest Dora;
-- - services: Charon's well and wares, the Pool of Purging, the Shrine of
--   Hermes, and the Crossroads' cauldron, Broker and bartender (the last
--   two also under npcs);
-- - cosmetics: each Dora, by the area her shop covers;
-- - garden: the plots, numbered in the game's order;
-- - weapons and familiars: the Crossroads' stands;
-- - exits: doors, Chaos gates, the Rift's ship wheels and Tartarus's
--   chamber mover, the Crossroads' run doors and passages.
-- Enemies are never listed, nor what the game holds locked: exits until
-- it unlocks them, ship wheels while a required reward lies about, loot
-- while an enemy blocks it. Each column keeps one
-- order the player can learn, not the distance: by rank (what matters
-- more comes first, junk last), then by object id. The garden is in the game's plot order.
--
-- A thing is named by the game's text for its internal name (or genus);
-- else, for Skelly's trophies, by the banner the game shows when each is
-- erected; else, for an object a cosmetic places, by the cosmetic's name
-- (the game's catalog wording, "Bust, Hypnos"); else by a game entry that
-- names it elsewhere (GAME_NAMES); else by the mod's own name for it (the
-- world table's "name.<key>"), keyed by its internal name or, for one with
-- none, its prompt (UseText). A thing still unnamed is spoken by its
-- internal name and logged once, to be named.

local gametext = require("mod.gametext")
local locale = require("core.locale")
local log = require("core.log")
local message = require("core.message")
local resources = require("mod.resources")

local things = {}

things.COLUMNS = { "interactables", "rewards", "npcs", "services", "cosmetics", "garden", "weapons", "familiars",
    "exits" }

local function global(name)
    return rawget(_G, name)
end

local function call(name, args)
    local fn = global(name)
    if fn == nil then
        return nil
    end
    local ok, result = pcall(fn, args)
    return ok and result or nil
end

local function useable(id)
    return id ~= nil and call("IsUseable", { Id = id }) == true
end

local function t(key, vars)
    return message.localized("world", key, vars)
end

-- The game's name for the first of these ids it has text for, else the
-- first id as written (logged, to be named).
local function game_name(...)
    local first = nil
    for i = 1, select("#", ...) do
        local id = select(i, ...)
        if type(id) == "string" and id ~= "" then
            first = first or id
            if gametext.has(id) then
                return message.game(id)
            end
        end
    end
    log.warn_once("unnamed:" .. tostring(first), "world: no game text names %s", tostring(first))
    return message.raw(tostring(first or "?"))
end

-- Game entries that name a thing the game itself names no other way, by
-- its internal name or prompt: the shades by their keyword tooltips, the
-- stations by their screens' titles.
local GAME_NAMES = {
    UseMetaUpgradeWorldObject = "CardTable", -- the Altar of Ashes
    Market = "Broker",
    GameStatsScreen = "Statistican",
    RunHistoryScreen = "Historian",
    BartenderShade01 = "Bartender",
    MusicPlayerScreen = "MusicPlayer",
    QuestLog = "QuestLogScreen_Title",
    GhostAdmin = "GhostAdminScreen_Title",
    ShovelPoint = "DiggingPoint",
    StoreRewardRandomStack = "RandomPom", -- Charon's Pom Slice: "Buy Power-Up"
}

-- Skelly's trophies for clearing with Fear, by object id: the banner
-- naming each as it is erected.
local TROPHIES = {
    [589801] = "SkellyStatue_Unlocked_Subtitle_01",
    [589804] = "SkellyStatue_Unlocked_Subtitle_02",
    [589803] = "SkellyStatue_Unlocked_Subtitle_03",
}

-- The cosmetic that places an object: of those listing it, the one
-- placing the fewest objects (a terrain set lists many).
local function cosmetic_of(id)
    local data = global("WorldUpgradeData")
    local best, best_count = nil, math.huge
    for name, item in pairs(type(data) == "table" and data or {}) do
        local ids = type(item) == "table" and item.ActivateIds or nil
        if type(ids) == "table" and #ids < best_count then
            for _, placed in ipairs(ids) do
                if placed == id then
                    best, best_count = name, #ids
                    break
                end
            end
        end
    end
    return best
end

-- The resource a drop gives, when it gives just one (a boss's drop,
-- MixerNBossDrop: Wool), by the resource's name; else nil.
local function resource_drop_name(name)
    local data = (global("ConsumableData") or {})[name]
    local adds = type(data) == "table" and data.AddResources
    if type(adds) ~= "table" then
        return nil
    end
    local only = nil
    for resource in pairs(adds) do
        if only then
            return nil
        end
        only = resource
    end
    return only and resources.name(only) or nil
end

local function name_of(object)
    local trophy = TROPHIES[object.ObjectId]
    if trophy and gametext.has(trophy) then
        return message.game(trophy)
    end
    -- The healing fountains, one per region (HealthFountainG), share the
    -- game's word.
    if type(object.Name) == "string" and object.Name:match("^HealthFountain") and gametext.has("Fountain") then
        return message.game("Fountain")
    end
    -- Any may be missing, so not ipairs. A ware may be named only by its
    -- shop text (ArmorBoost: "Shield Charm").
    local ids = { object.Name, object.GenusName, object.SurfaceShopText }
    for i = 1, 3 do
        local id = ids[i]
        if type(id) == "string" and gametext.has(id) then
            return message.game(id)
        end
    end
    -- Else what its data inherits from (TimeChallengeSwitch_Money is a
    -- ChallengeSwitch: "Infernal Trove").
    local data = global("ObstacleData")
    data = type(data) == "table" and type(object.Name) == "string" and data[object.Name] or nil
    for _, parent in ipairs(type(data) == "table" and type(data.InheritFrom) == "table" and data.InheritFrom or {}) do
        if type(parent) == "string" and gametext.has(parent) then
            return message.game(parent)
        end
    end
    local resource = type(object.Name) == "string" and resource_drop_name(object.Name)
    if resource then
        return resource
    end
    local cosmetic = object.ObjectId and cosmetic_of(object.ObjectId)
    if cosmetic and gametext.has(cosmetic) then
        return message.game(cosmetic)
    end
    local keys = { object.Name, object.UseText }
    for i = 1, 2 do
        local key = keys[i]
        if type(key) == "string" then
            if GAME_NAMES[key] and gametext.has(GAME_NAMES[key]) then
                return message.game(GAME_NAMES[key])
            elseif locale.find("world", "name." .. key) then
                return t("name." .. key)
            end
        end
    end
    return game_name(object.Name, object.GenusName)
end

-- Rewards ----------------------------------------------------------------------------

local function reward_name(reward, loot, encounter)
    if reward == "Boon" and loot then
        return game_name(loot)
    elseif reward == "Devotion" and type(encounter) == "table" and encounter.LootAName then
        return t("reward.devotion", { a = game_name(encounter.LootAName), b = game_name(encounter.LootBName) })
    elseif reward == "Shop" then
        return t("reward.shop")
    elseif reward == "ClockworkGoal" then
        -- Tartarus's doors show the count of chambers left before its boss.
        local run = global("CurrentRun")
        return t("reward.clockwork", { n = type(run) == "table" and run.RemainingClockworkGoals or 0 })
    elseif reward == nil or reward == "Story" then
        return t("reward.story")
    end
    if type(reward) == "string" and not gametext.has(reward) then
        local resource = resource_drop_name(reward)
        if resource then
            return resource
        end
    end
    return game_name(reward)
end

-- Exits ------------------------------------------------------------------------------

local SUB_ICONS = {
    RoomRewardSubIcon_Boss = "exit.boss",
    RoomRewardSubIcon_Miniboss = "exit.miniboss",
}

-- Whether the door's room holds something a prophecy on the Fated List
-- asks for: an encounter not yet cleared, or the boon of a god whose
-- reward it is, as the game decides the door's Fated List mark
-- (PopulateDoorRewardPreviewSubIcons, which also shows the marks, so is not
-- called).
local function fated(room)
    local quest = global("HasActiveQuestForName")
    local state = global("GameState") or {}
    if not quest then
        return false
    end
    local completed = state.EncountersCompletedCache or {}
    local encounters = global("EncounterData") or {}
    local eligible = global("IsGameStateEligible")
    for _, name in pairs(type(room.LegalEncounters) == "table" and room.LegalEncounters or {}) do
        if not completed[name] and quest(name) then
            local data = encounters[name]
            if type(data) ~= "table" or data.GameStateRequirements == nil
                or (eligible and eligible(data, data.GameStateRequirements)) then
                return true
            end
        end
    end
    local loot = room.ForceLootName
    if type(loot) == "string" then
        local spell = (global("SpellData") or {})[loot]
        loot = type(spell) == "table" and spell.TraitName or loot
        return not (state.TraitsTaken or {})[loot] and quest(loot) == true
    end
    return false
end

local function hidden_reward(door)
    local room = door.Room
    if door.HideRewardPreview or room.HideRewardPreview then
        return true
    end
    local has_trait = global("HeroHasTrait")
    local ok, hidden = pcall(function()
        return has_trait and has_trait("HiddenRoomReward")
    end)
    return ok and hidden == true
end

-- Whether an obstacle is a door: its data inherits from the game's ExitDoor.
local function is_door(name)
    local data = global("ObstacleData")
    local seen = {}
    while type(name) == "string" and not seen[name] do
        if name == "ExitDoor" then
            return true
        end
        seen[name] = true
        local entry = type(data) == "table" and data[name] or nil
        local parents = type(entry) == "table" and entry.InheritFrom or nil
        if type(parents) ~= "table" then
            return false
        end
        for i = 2, #parents do
            if is_door(parents[i]) then
                return true
            end
        end
        name = parents[1]
    end
    return false
end

-- The region a hub room belongs to, by the game's name for it ("N_Hub":
-- BiomeN, "City of Ephyra"), or nil for a room that is no hub.
local function region_of_hub(room_name)
    local region = type(room_name) == "string" and room_name:match("^(.-)_Hub$")
    if region and gametext.has("Biome" .. region) then
        return message.game("Biome" .. region)
    end
    return nil
end

local function door_name(door)
    if door.Name == "SecretDoor" then
        return game_name("HealthGate")
    elseif type(door.Name) == "string" and locale.find("world", "name." .. door.Name) then
        -- A door with a name of its own (Zagreus's contract, offered in
        -- Charon's shops, leads to the Elysium boss).
        return t("name." .. door.Name)
    end
    local room = door.Room
    if type(room) ~= "table" then
        return t("exit.door")
    end
    -- A way back to a region's hub (Ephyra's N_Hub, which has no reward and
    -- hides its preview) is named by the region: "City of Ephyra". Ephyra's
    -- return doors keep a placeholder room; ReturnToPreviousRoomName is
    -- where they go.
    local hub = region_of_hub(door.ReturnToPreviousRoomName) or region_of_hub(room.Name)
    if hub then
        return hub
    end
    -- A side room's way out goes back to the room before it
    -- (ReturnToPreviousRoom; the game picks it with GetPreviousRoom as the
    -- door is used): by the region, if that was the hub, else "Back".
    if door.ReturnToPreviousRoom then
        local previous = call("GetPreviousRoom", global("CurrentRun"))
        return type(previous) == "table" and region_of_hub(previous.Name) or t("exit.back")
    end
    -- One of Ephyra's side rooms, whose small reward the game hides (a
    -- door to another from one, or from a combat room).
    if room.RoomSetName == "N_SubRooms" then
        return t("exit.side_room")
    end
    if hidden_reward(door) then
        return t("reward.unknown")
    end
    local name
    if type(room.CageRewards) == "table" and #room.CageRewards > 0 then
        local names = {}
        for _, cage in ipairs(room.CageRewards) do
            names[#names + 1] = reward_name(cage.RewardType, cage.ForceLootName)
        end
        name = message.join("list", table.unpack(names))
    else
        name = reward_name(room.ChosenRewardType, room.ForceLootName, room.Encounter)
    end
    local sub = SUB_ICONS[room.RewardPreviewIcon]
    return message.join("list", name, sub and t(sub) or nil, fated(room) and message.game("TraitQuestItem") or nil)
end

-- The Crossroads' doors out of the house and between its areas.
local START_BIOMES = { F = "exit.underworld", N = "exit.surface" }
local AREAS = { Hub_Main = "exit.main_grounds", Hub_PreRun = "exit.training_grounds" }

local function hub_exit_name(object)
    local fn = object.OnUsedFunctionName
    local args = type(object.OnUsedFunctionArgs) == "table" and object.OnUsedFunctionArgs or {}
    if fn == "UseEscapeDoor" then
        return t(START_BIOMES[args.StartingBiome] or "exit.door")
    elseif fn == "UseDreamRunDoor" then
        return t("exit.dream")
    elseif fn == "DeathAreaSwitchRoom" then
        return t(AREAS[args.Name] or "exit.door")
    end
    return nil
end

local EXIT_FUNCTIONS = { UseEscapeDoor = true, UseDreamRunDoor = true, DeathAreaSwitchRoom = true,
    LeaveRoomWithNoDoor = true }
-- At the Crossroads: the run doors, the Dream, then the passages.
local EXIT_RANKS = { UseEscapeDoor = 1, UseDreamRunDoor = 2, DeathAreaSwitchRoom = 3 }
local EXIT_NAMES = { TartarusChamberMover = true, ShipsSteeringWheel = true, ShipsSteeringWheelLeft = true,
    ShipsSteeringWheelRight = true, CWDoor01 = true, PalaceForcefield = true, QStoryExit = true }

-- Sorting obstacles --------------------------------------------------------------------

local HARVEST = { HarvestPoint = true, PickaxePoint = true, ShovelPoint = true, ExorcismPoint = true,
    FishingPoint = true }
-- The Crossroads' services by obstacle name; those also under npcs.
local HUB_SERVICES = { GhostAdmin = true, Market = true, BartenderShade01 = true }
local SERVICE_NPCS = { Market = true, BartenderShade01 = true }
-- Obstacles with a salute that are not characters.
local NOT_NPCS = { Shrine = true, CrossroadsFountainWall01 = true }
local DORA = "NPC_Dora_01"

local function consumable(object)
    local data = global("ConsumableData")
    return type(data) == "table" and object.Name ~= nil and data[object.Name] or nil
end

-- Ranks: what matters more comes first in its column, junk last. Fixed,
-- never depending on the player's state (health), so the order can be
-- learned.

-- Interactables: what combat needs, the health fountain, the magick
-- fountain, the rest, story objects, then flavor (objects whose use only
-- plays a line from Melinoë).
local COMBAT = { PoisonCure = true, CapturePointSwitch = true, RespawnEgg = true }
local STORY = { DreamBed01 = true, NightMirror01 = true, HadesSpear01 = true, FamilyRescue = true }
local FLAVOR_FUNCTIONS = { UseLockedSystemObjectPresentation = true, SkellyStatueAdmire = true,
    UseZagreusStatue = true }
local FLAVOR_PROMPTS = { UseChair = true, UseZoomOutObject = true }

local function interactable_rank(object)
    local name, fn = object.Name or "", object.OnUsedFunctionName
    if COMBAT[name] or name:match("^StatueTrap_") then
        return 1
    elseif name:match("^HealthFountain") then
        return 2
    elseif name == "ManaFountain" then
        return 3
    elseif STORY[name] then
        return 5
    elseif FLAVOR_FUNCTIONS[fn] or FLAVOR_PROMPTS[object.UseText] then
        return 6
    end
    return 4
end

-- Rewards: healing, the reward the room requires before its exits open,
-- loot (boons, Poms, the Hammer), other drops, challenges, gathering, then
-- urns and litter.
local REWARD_RANK = { healing = 1, required = 2, loot = 3, drop = 4, challenge = 5, gathering = 6, junk = 7 }

local function drop_rank(object, required)
    local data = consumable(object)
    if data and (data.HealFixed or data.HealFraction) then
        return REWARD_RANK.healing
    elseif required then
        return REWARD_RANK.required
    elseif object.Name == "TrashPointsDrop" then
        return REWARD_RANK.junk
    end
    return REWARD_RANK.drop
end

-- The index of a value in one of the game's ordered lists, for columns in
-- the game's own order (weapons, familiars).
local function game_order(list_name, value)
    local sets = list_name == "weapons" and global("WeaponSets") or nil
    local list = sets and sets.HeroPrimaryWeapons or global("FamiliarOrderData")
    for index, entry in ipairs(type(list) == "table" and list or {}) do
        if entry == value then
            return index
        end
    end
    return math.huge
end

-- Gathering ----------------------------------------------------------------------------

local function room()
    local run = global("CurrentRun")
    return type(run) == "table" and type(run.CurrentRoom) == "table" and run.CurrentRoom or nil
end

-- Whether a door or wheel is unlocked, by the game's own checks before
-- using one (AttemptUseDoor): unlocked, every encounter done and nothing
-- the room requires left. A door that asks something she lacks (a Chaos
-- gate's health) is not locked: it shows, as it does on screen.
local function door_open(door, current)
    if not door.ReadyToUse then
        return false
    end
    local exits_ready = global("CheckRoomExitsReady")
    local ok, ready = pcall(exits_ready or function() return true end, current)
    return ok and ready == true
end

-- Whether loot is out of reach for now: while any enemy that blocks it is
-- alive, the game refuses it (BlockedLootInteractionText, as GetUseText).
local function loot_blocked(object, current, blocking)
    return blocking and type(object) == "table" and object.BlockedLootInteractionText ~= nil
        and not current.AlwaysAllowLootInteraction
end

local function enemies_block_loot()
    local enemies = global("ActiveEnemies")
    for _, enemy in pairs(type(enemies) == "table" and enemies or {}) do
        if type(enemy) == "table" and enemy.BlocksLootInteraction then
            return true
        end
    end
    return false
end

-- What a ware costs, from the live price after any discount.
local function price(object)
    return resources.price(type(object) == "table" and object.ResourceCosts or nil)
end

local function map_state()
    local state = global("MapState")
    return type(state) == "table" and state or {}
end

local function object_id(object)
    return type(object) == "table" and object.ObjectId or nil
end

local function weapon_state(kit)
    local run = global("CurrentRun")
    local hero = type(run) == "table" and run.Hero or nil
    local equipped = type(hero) == "table" and type(hero.Weapons) == "table" and hero.Weapons[kit.Name] ~= nil
    local thirst = nil
    if call("IsBonusUnusedWeapon", kit.Name) then
        local state = global("GameState")
        local upgrades = type(state) == "table" and state.WorldUpgrades or {}
        thirst = game_name(upgrades.WorldUpgradeUnusedWeaponBonusT2 and "UnusedWeaponBonusTrait2"
            or "UnusedWeaponBonusTrait")
    end
    return message.join("list", equipped and t("state.equipped") or nil, thirst)
end

local function plot_state(plot)
    if plot.SeedName == nil then
        return t("garden.empty")
    elseif plot.ReadyForHarvest then
        return t("garden.ready")
    end
    return t("garden.growing")
end

-- Dora's spots in the main grounds (DoraTeleportHub, HubPresentation.lua):
-- she moves to the one in the area the player walks into, and her shop
-- opens on that area's section. The Taverna's once it is restored.
local DORA_SPOTS = {
    { id = 583650, category = 1 },
    { id = 560665, category = 2 },
    { id = 742268, category = 3, upgrade = "WorldUpgradeTaverna" },
}

local function cosmetics_area(index)
    local screens = global("ScreenData")
    local shop = type(screens) == "table" and screens.CosmeticsShop or nil
    local categories = type(shop) == "table" and shop.ItemCategories or {}
    local category = categories[index or 1]
    local key = type(category) == "table" and "cosmetics." .. tostring(category.Name) or nil
    return key and locale.find("world", key) and t(key) or t("cosmetics.shop")
end

local function hero_distance(id)
    local run = global("CurrentRun")
    local hero = type(run) == "table" and type(run.Hero) == "table" and run.Hero.ObjectId or nil
    return hero and call("GetDistance", { Id = hero, DestinationId = id }) or math.huge
end

local function in_order(list)
    table.sort(list, function(a, b)
        local ra, rb = a.rank or 0, b.rank or 0
        if ra ~= rb then
            return ra < rb
        end
        return a.id < b.id
    end)
end

-- Returns column name -> list of things in the column's order.
function things.gather()
    local columns = {}
    for _, column in ipairs(things.COLUMNS) do
        columns[column] = {}
    end
    local placed = {} -- id -> true once in a column
    local function add(column, id, name, state, rank)
        if id == nil then
            return
        end
        placed[id] = true
        local list = columns[column]
        list[#list + 1] = { id = id, name = name, state = state, rank = rank }
    end
    local state = map_state()
    local current = room() or {}
    local required = type(state.RoomRequiredObjects) == "table" and state.RoomRequiredObjects or {}

    -- Exits: the room's doors, then the Chaos gate, only once the game
    -- would let her through.
    for id, door in pairs(type(state.OfferedExitDoors) == "table" and state.OfferedExitDoors or {}) do
        if type(door) == "table" then
            placed[id] = true
            if door_open(door, current) then
                add("exits", id, door_name(door), nil, door.Name == "SecretDoor" and 2 or 1)
            end
        end
    end
    -- The Rift's ship wheels pick the next fight's reward mid-room: the game
    -- refuses one only while a required reward still lies about
    -- (UseShipWheelLeft), not for the room's exits.
    local required_waiting = call("HasRoomRequiredObject") == true
    for id, wheel in pairs(type(state.ShipWheels) == "table" and state.ShipWheels or {}) do
        if type(wheel) == "table" and not placed[id] then
            placed[id] = true
            if not required_waiting and useable(id) then
                add("exits", id, reward_name(wheel.ChosenRewardType, wheel.ForceLootName), nil, 1)
            end
        end
    end

    -- Charon's wares, before the rewards they would also count as: each
    -- by the thing on sale, with its price. The game blanks a ware's slot
    -- when it is bought (StoreLogic), so the list has gaps: every slot.
    local loot = global("LootObjects")
    local obstacles = type(state.ActiveObstacles) == "table" and state.ActiveObstacles or {}
    local store = type(current.Store) == "table" and current.Store.SpawnedStoreItems or nil
    for _, item in pairs(type(store) == "table" and store or {}) do
        local id = object_id(item)
        local ware = id and (type(loot) == "table" and loot[id] or obstacles[id])
        if type(ware) == "table" and useable(id) then
            add("services", id, name_of(ware), price(ware), 2)
        end
    end

    -- Rewards, those the game would let her take now.
    local blocking = enemies_block_loot()
    for id, item in pairs(type(loot) == "table" and loot or {}) do
        if type(item) == "table" and not placed[id] and call("IsAlive", { Id = id }) and useable(id)
            and not loot_blocked(item, current, blocking) then
            add("rewards", id, name_of(item), nil, required[id] and REWARD_RANK.required or REWARD_RANK.loot)
        end
    end
    for _, id in ipairs(type(current.HighValueBreakableIds) == "table" and current.HighValueBreakableIds or {}) do
        if call("IsAlive", { Id = id }) then
            add("rewards", id, t("reward.urn"), nil, REWARD_RANK.junk)
        end
    end
    for _, key in ipairs({ "ChallengeSwitch", "MetaRewardStand" }) do
        local object = current[key]
        local id = object_id(object)
        if id and useable(id) then
            add("rewards", id, name_of(object), nil, REWARD_RANK.challenge)
        end
    end

    -- Services: the room's, Charon's wares, then the Crossroads'.
    for _, key in ipairs({ "WellShop", "SellTraitShop", "SurfaceShop" }) do
        local object = current[key]
        local id = object_id(object)
        if id and useable(id) then
            add("services", id, name_of(object), nil, 1)
        end
    end

    -- The Crossroads' stands and plots, in the game's order.
    for id, kit in pairs(type(state.WeaponKits) == "table" and state.WeaponKits or {}) do
        if type(kit) == "table" and useable(id) then
            add("weapons", id, name_of(kit), weapon_state(kit), game_order("weapons", kit.Name))
        end
    end
    local game_state = global("GameState")
    local equipped_familiar = type(game_state) == "table" and game_state.EquippedFamiliar or nil
    for id, kit in pairs(type(state.FamiliarKits) == "table" and state.FamiliarKits or {}) do
        if type(kit) == "table" then
            local unit = object_id(kit.Unit)
            local equipped = kit.Name == equipped_familiar
            -- An equipped familiar is sent to rest at its stand; one resting
            -- sits on it, and is invited there.
            local target = (equipped or not useable(unit)) and id or unit
            if useable(target) then
                add("familiars", target, game_name(kit.Name), equipped and t("state.equipped") or nil,
                    game_order("familiars", kit.Name))
                placed[id] = true
                if unit then
                    placed[unit] = true
                end
            end
        end
    end
    local plots = type(game_state) == "table" and game_state.GardenPlots or nil
    if type(plots) == "table" then
        local garden = global("GardenData")
        local order = type(garden) == "table" and garden.PlotOrder or {}
        for index, id in ipairs(order) do
            local plot = plots[id]
            if type(plot) == "table" and useable(id) then
                add("garden", id, t("garden.plot", { n = index }), plot_state(plot))
            end
        end
    end

    -- Dora's spots, where the map has them.
    local upgrades = type(game_state) == "table" and type(game_state.WorldUpgrades) == "table"
        and game_state.WorldUpgrades or {}
    local spots = false
    for _, spot in ipairs(DORA_SPOTS) do
        -- The game gives an empty location, not nil, for an id not on the map.
        local at = call("GetLocation", { Id = spot.id })
        if type(at) == "table" and at.X and (not spot.upgrade or upgrades[spot.upgrade]) then
            spots = true
            add("cosmetics", spot.id, game_name(DORA), cosmetics_area(spot.category), spot.category)
        end
    end

    -- The tent, entered by walking in: its doorway.
    local entrances = call("GetIds", { Name = "TentEntrance" })
    if type(entrances) == "table" and #entrances > 0 then
        table.sort(entrances)
        add("exits", entrances[1], t("exit.tent"), nil, 3)
    end

    -- Units the room requires gone before its exits open, that are not
    -- foes (Ephyra's Soul Pylons, RoomRequiredObject): struck, not used,
    -- so listed whether or not they are useable, first among the
    -- interactables.
    local enemies = global("ActiveEnemies")
    for id in pairs(required) do
        local unit = type(enemies) == "table" and enemies[id]
        if type(unit) == "table" and unit.DamageType ~= "Enemy" and not placed[id] then
            add("interactables", id, name_of(unit), nil, 0)
        end
    end

    -- Units: characters (those with something new to say first), and Dora
    -- under both npcs and, where she has no spots, cosmetics.
    local doras = {}
    for id, unit in pairs(type(enemies) == "table" and enemies or {}) do
        -- Skelly is an enemy to the game, as the training target, and a
        -- character to talk to.
        local character = type(unit) == "table"
            and (unit.DamageType ~= "Enemy" or unit.OnUsedFunctionName == "UseNPC")
        if character and not placed[id] and useable(id) then
            if unit.Name == DORA then
                doras[#doras + 1] = id
                if not spots then
                    add("cosmetics", id, game_name(DORA), cosmetics_area(unit.DefaultCategoryIndex))
                end
            else
                add("npcs", id, name_of(unit), nil, unit.NextInteractLines ~= nil and 1 or 2)
            end
        end
    end
    for id in pairs(type(state.InspectPoints) == "table" and state.InspectPoints or {}) do
        if not placed[id] and useable(id) then
            add("npcs", id, t("npc.lore"), nil, 4)
        end
    end

    -- Every other obstacle the player can use.
    local obstacles = type(state.ActiveObstacles) == "table" and state.ActiveObstacles or {}
    for id, object in pairs(obstacles) do
        if type(object) == "table" and not placed[id] and useable(id) then
            local fn = object.OnUsedFunctionName
            if EXIT_FUNCTIONS[fn] or EXIT_NAMES[object.Name] then
                add("exits", id, hub_exit_name(object) or name_of(object), nil, EXIT_RANKS[fn] or 1)
            elseif consumable(object) then
                if not loot_blocked(object, current, blocking) then
                    add("rewards", id, name_of(object), nil, drop_rank(object, required[id]))
                end
            elseif HARVEST[object.Name] then
                add("rewards", id, name_of(object), nil, REWARD_RANK.gathering)
            elseif object.Name == "FieldsRewardCage" then
                -- A sealed cage, by the reward inside it (switched off until
                -- the cage opens, so never listed itself).
                local inside = object.RewardId and ((type(loot) == "table" and loot[object.RewardId])
                    or obstacles[object.RewardId])
                add("rewards", id, t("reward.cage", { reward = type(inside) == "table" and name_of(inside)
                    or t("reward.unknown") }), nil, REWARD_RANK.challenge)
            elseif object.Name == "ZagContract" or HUB_SERVICES[object.Name] then
                add("services", id, name_of(object), nil, object.Name == "ZagContract" and 2 or 3)
                if SERVICE_NPCS[object.Name] then
                    add("npcs", id, name_of(object), nil, 3)
                end
            elseif object.Name == "CosmeticsShop" then
                add("cosmetics", id, game_name(DORA), cosmetics_area(object.DefaultCategoryIndex))
            elseif object.SpecialInteractFunctionName ~= nil and not NOT_NPCS[object.Name] then
                -- A shade: saluted, and perhaps used too.
                add("npcs", id, name_of(object), nil, 3)
            elseif object.UseText == "UseExitDoorWhileLocked" then
                -- A door the game holds shut (its room is not on offer; the
                -- boss door and Ephyra's way out until the city is done):
                -- an exit once it opens.
                placed[id] = true
            else
                local locked = object.UseText == "UseLockedSkellyStatue" and message.t("state.locked") or nil
                add("interactables", id, name_of(object), locked, interactable_rank(object))
            end
        end
    end

    -- One entry for the nearest Dora among the characters.
    local dora, dora_distance = nil, math.huge
    for _, id in ipairs(doras) do
        local distance = hero_distance(id)
        if distance < dora_distance then
            dora, dora_distance = id, distance
        end
    end
    if dora then
        add("npcs", dora, game_name(DORA), nil, 2)
    end
    for _, column in ipairs(things.COLUMNS) do
        if column ~= "garden" then
            in_order(columns[column])
        end
    end
    return columns
end

-- A thing's name as the list gives it (with its column's words: a door's
-- reward, a Dora's area), else its name from its object, else nil.
function things.name(id)
    local columns = things.gather()
    for _, column in ipairs(things.COLUMNS) do
        for _, thing in ipairs(columns[column]) do
            if thing.id == id then
                return thing.name
            end
        end
    end
    local state = map_state()
    local obstacles = type(state.ActiveObstacles) == "table" and state.ActiveObstacles or {}
    local enemies = global("ActiveEnemies")
    local object = obstacles[id] or (type(enemies) == "table" and enemies[id]) or nil
    if type(object) ~= "table" then
        return nil
    end
    -- A door the list leaves out is shut (closed behind the player, or not
    -- on offer): named by its kind, as it no longer knows its room.
    if is_door(object.Name) then
        return locale.find("world", "name." .. object.Name) and t("name." .. object.Name) or t("exit.door")
    end
    return name_of(object)
end

return things
