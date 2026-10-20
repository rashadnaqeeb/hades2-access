-- Teleports to every thing in the teleport list in turn, as the list would,
-- and records where Melinoë landed and whether the thing became the use
-- target. Read the result afterwards with
--   scripts/dev.sh eval 'return TeleportSweep'
-- Each line: id, name, "use" when the thing became the use target (or
-- "not use: <target>"), the landing point, and "UNITS" when the landing
-- touches a unit the game counts as blocking (lava, a trap). Exits are
-- skipped unless SweepExits is set: the Crossroads' are walk-in, and
-- leaving ends the sweep (a run's need the use button).
TeleportSweep = "running"
local describe = Hades2AccessHost.dev("world")
thread(function()
    local lines = {}
    local hero = CurrentRun.Hero.ObjectId
    for column, id in describe:gmatch("([^\t\n]+)\t(%d+)\t[^\n]*") do
        if column ~= "exits" or SweepExits then
            local name = Hades2AccessHost.dev("teleport", id)
            wait(1.2)
            local at = GetLocation({ Id = hero })
            local target = SessionMapState.ActiveUseTarget
            local target_id = type(target) == "table" and target.ObjectId or nil
            local probe = SpawnObstacle({ Name = "BlankObstacle", Group = "Standing", LocationX = at.X, LocationY = at.Y })
            local units = IsLocationBlocked({ Id = probe, CheckUnits = true })
            Destroy({ Id = probe })
            lines[#lines + 1] = string.format("%s\t%s\t%s\t%.0f,%.0f%s", id, tostring(name),
                target_id == tonumber(id) and "use" or ("not use: " .. tostring(target_id)),
                at.X, at.Y, units and "\tUNITS" or "")
            TeleportSweep = table.concat(lines, "\n") .. "\n(running)"
        end
    end
    TeleportSweep = table.concat(lines, "\n")
end)
return "sweeping"
