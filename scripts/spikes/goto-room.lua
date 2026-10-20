-- In a run: leave for any room, as the game's Control+N debug key forces one
-- behind the exit doors. Replace ROOM with the room's name (RoomData key).
-- A room whose setup needs what its route prepares can fail to load: a
-- Fields combat room (H_Combat01) from Oceanus raised a script error in
-- SpawnRewardCages, which the engine reports as "Corrupted Save Data"
-- (the file was fine). After each jump, check the game log for "Script
-- error" and leave the run if there is one.
local name = "ROOM"
local door
for _, offered in pairs(MapState.OfferedExitDoors) do
    door = door or offered
end
if not door or not RoomData[name] then
    return "no door or no room " .. name
end
AssignRoomToExitDoor(door, CreateRoom(RoomData[name]))
thread(LeaveRoom, CurrentRun, door)
return "leaving for " .. name
