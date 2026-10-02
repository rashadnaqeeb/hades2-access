-- S6: speak every focus move on Lua screens through the native bridge.
-- Registers an extra global OnMouseOver handler beside the game's own, once.
Hades2AccessSpike = Hades2AccessSpike or {}
local S = Hades2AccessSpike
if not S.focus_listening then
	S.focus_listening = true
	OnMouseOver{ function(triggerArgs)
		local button = triggerArgs.TriggeredByTable
		if button == nil then return end
		local name
		if button.Data and button.Data.Name then
			name = GetDisplayName({ Text = button.Data.Name })
		elseif button.ResourceData and button.ResourceData.Name then
			local resource = button.ResourceData.Name
			name = GetDisplayName({ Text = resource }) .. ", " .. tostring(GameState.Resources[resource] or 0)
		else
			name = tostring(button.Name)
		end
		Hades2AccessNative.speak(name, true)
	end }
end
return "focus listener on"
