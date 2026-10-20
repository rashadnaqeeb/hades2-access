-- From the Fields entry (H_Intro, reached with goto-room.lua): leave for a
-- Fields room through the door, keeping the cage rewards the game chose
-- for the door's own room. A Fields room without them raises a script
-- error on loading ("Corrupted Save Data"), so this refuses to go unless
-- the door has them. Replace ROOM with the room's name.
local name = "ROOM"
local door
for _, offered in pairs(MapState.OfferedExitDoors) do
    door = door or offered
end
local cages = door and door.Room and door.Room.CageRewards
if type(cages) ~= "table" or #cages == 0 or not RoomData[name] then
    return "not going: no door with cage rewards, or no room " .. name
end
local room = CreateRoom(RoomData[name])
room.CageRewards = cages
AssignRoomToExitDoor(door, room)
thread(AttemptUseDoor, door)
return "leaving for " .. name .. " with " .. #cages .. " cages"
