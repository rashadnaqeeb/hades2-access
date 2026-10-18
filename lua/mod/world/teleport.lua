-- Moving the player beside a thing, as the teleport spike did (S9 in
-- docs/devlog.md).
--
-- Stand spots are tried from the side facing the player outward: 80, 110
-- and 140 units from the thing toward the player, then rings of 16 at 60
-- to 150 units. A spot is free when an invisible probe spawned there is
-- not blocked. After each move the game gets a moment to pick the use
-- target; the first spot where the thing becomes it is kept. A thing that
-- cannot be used (an urn) is reached at the first free spot. If the thing
-- never becomes the use target within MAX_TRIES spots, the player stands
-- at the first.
--
-- Gateways: a few places track where the player is by the player crossing
-- a gateway, a distance trigger on a group of points, rather than by where
-- they stand: the two sides of the Crossroads' main grounds (which move
-- Dora), the tent's doorway, the altar, the overlooks at the edge of some
-- regions' rooms, the floors after the Tartarus boss. Walking always
-- crosses them; a teleport would jump over them. Each pair splits the
-- ground in three along the line between its two groups: beyond the first
-- group's gateway, beyond the second's, and the stretch between them (the
-- main grounds' passage, which the tent opens onto). The game's state is
-- the last gateway crossed, so walking into the middle from either side
-- leaves it alone, and walking to one end crosses that end's gateway last.
-- So a teleport to one end, from anywhere not already there, first stops on
-- that end's gateway point nearest the destination, long enough for the
-- game to see the crossing. The engine watches the player's position, so
-- stopping on a point fires its trigger as walking onto it would (tried on
-- the Crossroads' west side: Dora moved to the Taverna).

local log = require("core.log")

local teleport = {}

local MAX_TRIES = 8
local SETTLE = 0.05
-- How long the player stands on a gateway: enough frames for the engine's
-- distance check and the game's trigger thread to run.
local GATEWAY_SETTLE = 0.1

-- The gateway pairs: each the two trigger groups of one boundary.
local GATEWAYS = {
    { "WestSideEntrance", "EastSideEntrance" },
    { "TentEntrance", "TentExit" },
    { "AltarIn", "AltarOut" },
    { "FloorEntrance", "FloorExit" },
    { "OverlookIn", "OverlookOut" },
}

local function global(name)
    return rawget(_G, name)
end

local function hero_id()
    local run = global("CurrentRun")
    return type(run) == "table" and type(run.Hero) == "table" and run.Hero.ObjectId or nil
end

local function use_target()
    local state = global("SessionMapState")
    local target = type(state) == "table" and state.ActiveUseTarget or nil
    return type(target) == "table" and target.ObjectId or nil
end

local function free(x, y)
    local probe = SpawnObstacle({ Name = "InvisibleTarget", Group = "Standing", LocationX = x, LocationY = y })
    local blocked = IsLocationBlocked({ Id = probe })
    Destroy({ Id = probe })
    return not blocked
end

-- Free stand spots around the thing, best first, at most `limit`.
local function spots(id, hero, limit)
    local t = GetLocation({ Id = id })
    local h = GetLocation({ Id = hero })
    if not (t and h and t.X and h.X) then
        return {}
    end
    local dx, dy = h.X - t.X, h.Y - t.Y
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 1 then
        dx, dy, length = 0, 1, 1
    end
    local ux, uy = dx / length, dy / length
    local found = {}
    local function try(x, y)
        if #found < limit and free(x, y) then
            found[#found + 1] = { X = x, Y = y }
        end
    end
    for _, d in ipairs({ 80, 110, 140 }) do
        try(t.X + ux * d, t.Y + uy * d)
    end
    for _, r in ipairs({ 60, 90, 120, 150 }) do
        for i = 0, 15 do
            local a = i * math.pi / 8
            try(t.X + math.cos(a) * r, t.Y + math.sin(a) * r)
        end
    end
    return found
end

local function distance(a, b)
    return math.sqrt((a.X - b.X) ^ 2 + (a.Y - b.Y) ^ 2)
end

-- The gateway points of one group: { X, Y } each.
local function points(group)
    local ids = GetIds({ Name = group })
    local found = {}
    for _, id in ipairs(type(ids) == "table" and ids or {}) do
        local at = GetLocation({ Id = id })
        if at and at.X then
            found[#found + 1] = { X = at.X, Y = at.Y }
        end
    end
    return found
end

-- The nearest of the points to a place, and how far it is.
local function nearest(list, at)
    local best, best_distance = nil, math.huge
    for _, point in ipairs(list) do
        local d = distance(point, at)
        if d < best_distance then
            best, best_distance = point, d
        end
    end
    return best, best_distance
end

local function centre(list)
    local x, y = 0, 0
    for _, point in ipairs(list) do
        x, y = x + point.X, y + point.Y
    end
    return { X = x / #list, Y = y / #list }
end

-- Which end of a pair a place is at: 1 beyond the first group's gateway, 2
-- beyond the second's, nil between them. Measured along the line from the
-- first group's centre to the second's.
local function region(a, b, at)
    local ca, cb = centre(a), centre(b)
    local dx, dy = cb.X - ca.X, cb.Y - ca.Y
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 1 then
        return nil
    end
    local along = ((at.X - ca.X) * dx + (at.Y - ca.Y) * dy) / length
    if along <= 0 then
        return 1
    elseif along >= length then
        return 2
    end
    return nil
end

-- The gateway points to stop on between two places, in the order walking
-- would meet them.
local function crossings(from, to)
    local stops = {}
    for _, pair in ipairs(GATEWAYS) do
        local groups = { points(pair[1]), points(pair[2]) }
        if #groups[1] > 0 and #groups[2] > 0 then
            local to_end = region(groups[1], groups[2], to)
            if to_end and region(groups[1], groups[2], from) ~= to_end then
                local stop = nearest(groups[to_end], to)
                stops[#stops + 1] = { X = stop.X, Y = stop.Y, distance = distance(stop, from), group = pair[to_end] }
            end
        end
    end
    table.sort(stops, function(x, y)
        return x.distance < y.distance
    end)
    return stops
end

-- Moves the player beside the thing, in a game thread (the game must get
-- a moment to pick the use target). done(result) follows: "reached",
-- "near" (standing by it, but it did not become the use target) or
-- "blocked" (no free spot; the player has not moved).
function teleport.to(id, done)
    thread(function()
        local ok, err = xpcall(function()
            local hero = hero_id()
            if not hero then
                return
            end
            local useable = IsUseable({ Id = id }) == true
            local found = spots(id, hero, useable and MAX_TRIES or 1)
            if #found == 0 then
                done("blocked")
                return
            end
            for _, stop in ipairs(crossings(GetLocation({ Id = hero }), found[1])) do
                log.info("teleport: crossing %s", stop.group)
                Teleport({ Id = hero, OffsetX = stop.X, OffsetY = stop.Y })
                wait(GATEWAY_SETTLE)
            end
            for _, spot in ipairs(found) do
                Teleport({ Id = hero, OffsetX = spot.X, OffsetY = spot.Y })
                if not useable then
                    done("reached")
                    return
                end
                wait(SETTLE)
                if use_target() == id then
                    done("reached")
                    return
                end
            end
            Teleport({ Id = hero, OffsetX = found[1].X, OffsetY = found[1].Y })
            done("near")
        end, debug.traceback)
        if not ok then
            log.report("teleport", err)
        end
    end)
end

return teleport
