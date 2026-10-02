-- List the usable objects in the room with their distance from the player,
-- and the exit doors with whether they are unlocked and their reward.
local hero = CurrentRun.Hero.ObjectId
print("room", CurrentRun.CurrentRoom and CurrentRun.CurrentRoom.Name)
for id, obstacle in pairs(MapState.ActiveObstacles) do
	if IsUseable({ Id = id }) then
		print(id, obstacle.Name, obstacle.UseText, math.floor(GetDistance({ Id = hero, DestinationId = id })))
	end
end
for id, door in pairs(MapState.OfferedExitDoors or {}) do
	print("door", id, door.Name, "ready", door.ReadyToUse, "reward", door.Room and door.Room.ChosenRewardType)
end
for id, unit in pairs(ActiveEnemies or {}) do
	print("unit", id, unit.Name, math.floor(GetDistance({ Id = hero, DestinationId = id })))
end
