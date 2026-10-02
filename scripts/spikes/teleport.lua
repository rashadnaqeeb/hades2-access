-- S9: teleport beside a usable target and verify it became the active use target.
-- Usage after loading: Hades2AccessSpike.teleport_verified(id), then read
-- Hades2AccessSpike.result a second or two later.
Hades2AccessSpike = Hades2AccessSpike or {}
local S = Hades2AccessSpike
if not S.use_target_listening then
	S.use_target_listening = true
	OnActiveUseTarget{ function(args) if not args.AutoActivate then S.active = args.triggeredById end end }
	OnActiveUseTargetLost{ function(args) if not args.AutoActivate then S.active = nil end end }
end

-- Unblocked stand points around the target: toward the player first, then rings.
function S.candidates(targetId)
	local hero = CurrentRun.Hero.ObjectId
	local t = GetLocation({ Id = targetId })
	local h = GetLocation({ Id = hero })
	if not (t and h and t.X and h.X) then return {} end
	local dx, dy = h.X - t.X, h.Y - t.Y
	local len = math.sqrt(dx * dx + dy * dy)
	if len < 1 then dx, dy, len = 0, 1, 1 end
	local ux, uy = dx / len, dy / len
	local out = {}
	local function add(x, y)
		local probe = SpawnObstacle({ Name = "InvisibleTarget", Group = "Standing", LocationX = x, LocationY = y })
		local blocked = IsLocationBlocked({ Id = probe })
		Destroy({ Id = probe })
		if not blocked then out[#out + 1] = { X = x, Y = y } end
	end
	for _, d in ipairs({ 80, 110, 140 }) do add(t.X + ux * d, t.Y + uy * d) end
	for _, r in ipairs({ 60, 90, 120, 150 }) do
		for i = 0, 15 do
			local a = i * math.pi / 8
			add(t.X + math.cos(a) * r, t.Y + math.sin(a) * r)
		end
	end
	return out
end

-- Tries each candidate until the target is the active use target; returns the
-- player to the start if none works.
function S.teleport_verified(targetId)
	S.result = "running"
	thread(function()
		local hero = CurrentRun.Hero.ObjectId
		local start = GetLocation({ Id = hero })
		local list = S.candidates(targetId)
		for i, c in ipairs(list) do
			Teleport({ Id = hero, OffsetX = c.X, OffsetY = c.Y })
			wait(0.05)
			if S.active == targetId then
				S.result = string.format("ok candidate %d of %d", i, #list)
				return
			end
		end
		Teleport({ Id = hero, OffsetX = start.X, OffsetY = start.Y })
		S.result = string.format("failed after %d candidates, returned", #list)
	end)
	return "started"
end
return "teleport helpers loaded"
