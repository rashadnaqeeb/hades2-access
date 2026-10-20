-- Kills every enemy in the room as the player would: every half second,
-- each enemy the encounter is waiting on (RequiredKillEnemies, which the
-- game's Kill takes them out of) and every other living enemy (DamageType
-- "Enemy": the Fields' roaming shades are not required; traps and NPCs are
-- "Neutral" and left alone), so the next wave spawns and is killed in
-- turn. Stops when the encounter is complete or nothing has been left to
-- kill for 3 seconds, or after 60. Read the outcome with
-- scripts/dev.sh eval 'return KillEncounter'.
KillEncounter = "running"
thread(function()
    local killed, idle = 0, 0
    for _ = 1, 120 do
        local targets = {}
        for _, enemy in pairs(ShallowCopyTable(RequiredKillEnemies or {})) do
            targets[enemy] = true
        end
        for _, enemy in pairs(ShallowCopyTable(ActiveEnemies or {})) do
            if type(enemy) == "table" and enemy.DamageType == "Enemy" then
                targets[enemy] = true
            end
        end
        local any = false
        for enemy in pairs(targets) do
            if type(enemy) == "table" and not enemy.IsDead then
                Kill(enemy)
                killed = killed + 1
                any = true
            end
        end
        idle = any and 0 or idle + 1
        local encounter = CurrentRun.CurrentRoom.Encounter
        if idle >= 6 and (not encounter or encounter.Completed or not encounter.InProgress) then
            break
        end
        wait(0.5)
    end
    local encounter = CurrentRun.CurrentRoom.Encounter
    KillEncounter = string.format("killed %d; %s completed=%s", killed, tostring(encounter and encounter.Name),
        tostring(encounter and encounter.Completed))
end)
return "killing"
