-- Moving the player beside a thing, as the teleport spike did (S9 in
-- docs/devlog.md).
--
-- Stand spots are tried from the side facing the player outward: 80, 110
-- and 140 units from the thing toward the player, then rings of 16 from 60
-- units out to 500, the game's largest interaction distance. A thing's
-- interaction distance counts from the edge of its outline, which on a
-- big thing (the Crossroads' sun and moon sculpture) is hundreds of units
-- from its centre; spots inside the outline are not free, so the rings
-- find the edge themselves. A spot is free when an invisible probe spawned
-- there is not blocked and Melinoë fits there: the game's own check before
-- the Sister Blades' blink moves her (IsLocationValid with the hero, which
-- knows her size but not the floor). Then the engine's own pathfinder (the
-- native `path`, which the game's units walk by) is asked for a walk to
-- each free spot: one off the floor, beyond a wall or in a closed-off
-- pocket has none and is passed over, one past a pillar has one. The
-- pathfinder walks a lattice of points from where she stands and stops at
-- a point near the spot, so she stands there, where it says she can
-- walk, rather than on the spot itself. A pathfinder that is missing or
-- gives up leaves her on the spot. A dash crosses what walking cannot
-- (the water channels between Oceanus's platforms: from where she lands
-- in its rest room, nothing is walkable, and one dash reaches the
-- fountain). So when she could walk to none of the spots, the pathfinder
-- is asked again with long steps of a dash's length (DASHES), which hop
-- whatever lies between; each hop counts only if nothing that stops
-- projectiles lies along it, as walls do and water does not. After each move the game gets a moment
-- to pick the use target; the first stand where the thing becomes it is
-- kept. A thing that cannot be used (an urn) is reached at the first stand.
-- If the thing never becomes the use target within the stands tried, the
-- spots those walks stopped short of are tried themselves; failing those
-- too, the player stands at the first stand.
--
-- Floor traps: stands clear of the floor traps (lava tiles, oil, spike
-- pads, brambles, steam vents; anything blocking once units count, by its
-- outline) are tried first, then those on them, so a thing lying in lava
-- is still reached, from the lava beside it, as walking in would.
-- Attacks and lit fuses are not avoided: they move or go off within
-- moments, and would strike her standing just outside them too.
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
local native = require("mod.native")

local teleport = {}

-- Stands tried for a thing to become the use target. Most things become it
-- at the first; a door whose use point lies far before its centre (an
-- Ephyra side room's: only from 180 to 220 units straight out) needs the
-- far rings, past the stands nearer it on every side.
local MAX_TRIES = 32
-- Free spots gathered at most, for the pathfinder to choose among: enough
-- to reach the far rings past the near ones.
local MAX_SPOTS = 96
-- How near the pathfinder's last point must come to a spot. Any spot is
-- within 40 units of a lattice point; the rest lets the walk end at a
-- point further out when the nearest are too tight for her.
local ARRIVAL = 72
local RINGS = { 60, 90, 120, 150, 200, 250, 300, 350, 400, 450, 500 }
-- Pathfinder.Result: a whole path, and no path at all.
local WALKED = 1
local NO_PATH = 4
-- Long steps tried when walking reaches nothing: the dash's range (the
-- blink's 320), then a shorter one for a landing too small for it.
local DASHES = { 320, 180 }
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

local function free(hero, x, y)
    local probe = SpawnObstacle({ Name = "BlankObstacle", Group = "Standing", LocationX = x, LocationY = y })
    local ok = not IsLocationBlocked({ Id = probe }) and IsLocationValid({ Id = hero, DestinationId = probe }) == true
    Destroy({ Id = probe })
    return ok
end

-- Whether a point is on a floor trap: blocked once units count.
local function on_trap(x, y)
    local probe = SpawnObstacle({ Name = "BlankObstacle", Group = "Standing", LocationX = x, LocationY = y })
    local blocked = IsLocationBlocked({ Id = probe, CheckUnits = true }) == true
    Destroy({ Id = probe })
    return blocked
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
        if #found < limit and free(hero, x, y) then
            found[#found + 1] = { X = x, Y = y }
        end
    end
    for _, d in ipairs({ 80, 110, 140 }) do
        try(t.X + ux * d, t.Y + uy * d)
    end
    for _, r in ipairs(RINGS) do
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

-- Whether nothing that stops projectiles lies between two points: walls
-- do, water does not. (With no such filter, HasLineOfSight sees through
-- everything.)
local function in_sight(ax, ay, bx, by)
    local a = SpawnObstacle({ Name = "BlankObstacle", Group = "Standing", LocationX = ax, LocationY = ay })
    local b = SpawnObstacle({ Name = "BlankObstacle", Group = "Standing", LocationX = bx, LocationY = by })
    local clear = HasLineOfSight({ Id = a, DestinationId = b, StopsProjectiles = true }) == true
    Destroy({ Ids = { a, b } })
    return clear
end

-- Whether a dash could make every long step of a path: the pathfinder's
-- text, "x1,y1,x2,y2" each, separated by ";".
local NUMBER = "([-0-9.e]+)"
local function hops_clear(hops)
    for ax, ay, bx, by in (hops or ""):gmatch(NUMBER .. "," .. NUMBER .. "," .. NUMBER .. "," .. NUMBER) do
        if not in_sight(tonumber(ax), tonumber(ay), tonumber(bx), tonumber(by)) then
            return false
        end
    end
    return true
end

-- Where Melinoë would stand for a spot: the point her walk (or, with a
-- hop, her dashes) there ends at, or the spot itself when the pathfinder
-- is missing, gives up or finds her already there; nil when she cannot
-- get there. Dashing, only a whole path whose every hop is in sight
-- counts. Also whether the pathfinder was asked.
local function stand(hero, spot, hop)
    local ok, result, x, y, hops = pcall(function()
        return native.path(hero, spot.X, spot.Y, ARRIVAL, hop > 0 and hop or nil)
    end)
    if not ok or result == nil then
        return hop == 0 and spot or nil, false
    elseif result == WALKED and x then
        if hop > 0 and not hops_clear(hops) then
            return nil, true
        end
        return { X = x, Y = y }, true
    elseif result == NO_PATH or hop > 0 then
        return nil, true
    end
    return spot, true
end

-- The stands for the free spots she could walk to (or, with a hop, dash
-- to), each once: those clear of floor traps in order, then those on them,
-- at most `limit` of each.
local function stands(hero, found, limit, hop)
    local clear, trapped, asked = {}, {}, 0
    local seen = {}
    local started = native.clock()
    for _, spot in ipairs(found) do
        if #clear >= limit then
            break
        end
        local at, was_asked = stand(hero, spot, hop)
        asked = asked + (was_asked and 1 or 0)
        if at and at ~= spot then
            at.spot = spot
        end
        local key = at and (tostring(at.X) .. "," .. tostring(at.Y))
        if at and not seen[key] then
            seen[key] = true
            local list = on_trap(at.X, at.Y) and trapped or clear
            if #list < limit then
                list[#list + 1] = at
            end
        end
    end
    if asked > 0 then
        log.info("teleport: %d stands and %d on traps from %d spots, %d paths in %.1f ms", #clear, #trapped,
            #found, asked, (native.clock() - started) * 1000)
    end
    for _, at in ipairs(trapped) do
        clear[#clear + 1] = at
    end
    return clear
end

-- Moves the player beside the thing, in a game thread (the game must get
-- a moment to pick the use target). done(result) follows: "reached",
-- "near" (standing by it, but it did not become the use target) or
-- "blocked" (no free spot she could walk to; the player has not moved).
function teleport.to(id, done)
    thread(function()
        local ok, err = xpcall(function()
            local hero = hero_id()
            if not hero then
                return
            end
            local useable = IsUseable({ Id = id }) == true
            local candidates = spots(id, hero, MAX_SPOTS)
            local limit = useable and MAX_TRIES or 1
            local found = stands(hero, candidates, limit, 0)
            for _, hop in ipairs(#found == 0 and DASHES or {}) do
                found = stands(hero, candidates, limit, hop)
                if #found > 0 then
                    log.info("teleport: no walk to any of %d spots; dashing %d units at a time", #candidates, hop)
                    break
                end
            end
            if #found == 0 then
                done("blocked")
                return
            end
            for _, stop in ipairs(crossings(GetLocation({ Id = hero }), found[1])) do
                log.info("teleport: crossing %s", stop.group)
                Teleport({ Id = hero, OffsetX = stop.X, OffsetY = stop.Y })
                wait(GATEWAY_SETTLE)
            end
            for _, at in ipairs(found) do
                Teleport({ Id = hero, OffsetX = at.X, OffsetY = at.Y })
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
            -- A walk stops short of its spot by up to ARRIVAL, which can be
            -- short of a use point far out (an Ephyra side room's door,
            -- usable only from 190 units straight out): the spots
            -- themselves, free for her, are tried after.
            for _, at in ipairs(found) do
                local spot = at.spot
                if spot and distance(spot, at) > 8 then
                    Teleport({ Id = hero, OffsetX = spot.X, OffsetY = spot.Y })
                    wait(SETTLE)
                    if use_target() == id then
                        log.info("teleport: reached from a spot the walk stopped short of")
                        done("reached")
                        return
                    end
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
