-- S10: sample the audio listener's offset from the player every half second
-- for 20 seconds while the player moves.
Hades2AccessSpike = Hades2AccessSpike or {}
local S = Hades2AccessSpike
S.samples = {}
thread(function()
	for _ = 1, 40 do
		local h = GetLocation({ Id = CurrentRun.Hero.ObjectId })
		local x, y = (Hades2AccessNative.listener() or ""):match("(%S+) (%S+)")
		x, y = tonumber(x), tonumber(y)
		if x then
			S.samples[#S.samples + 1] = string.format("%.0f,%.0f d=%.0f", x - h.X, y - h.Y, math.sqrt((x - h.X) ^ 2 + (y - h.Y) ^ 2))
		end
		wait(0.5)
	end
end)
return "sampling for 20 seconds"
