-- S10: alternate a game sound and the mod's chime at one object, for about
-- two minutes, so their panning and distance fading can be compared by ear.
-- Set Hades2AccessSpike.beacon_target to an object id first; stop with
-- Hades2AccessSpike.beacon_on = false.
-- Pick a game sound that is loaded in the current room: PlaySound returns 0
-- for an event it cannot start, and an event whose samples are not loaded
-- plays silently.
Hades2AccessSpike = Hades2AccessSpike or {}
local S = Hades2AccessSpike
local target = S.beacon_target
if target == nil then return "set Hades2AccessSpike.beacon_target first" end
S.beacon_on = true
thread(function()
	local n = 0
	while S.beacon_on and n < 60 do
		PlaySound({ Name = "/SFX/GoldCoinRewardDrop", Id = target })
		wait(0.7)
		local p = GetLocation({ Id = target })
		if Hades2AccessNative.play_chime then Hades2AccessNative.play_chime(p.X, p.Y) end
		n = n + 1
		wait(1.5)
	end
end)
return "beacon on at " .. tostring(target)
