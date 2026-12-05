-- (Disabled) Free-model leftover: it sent anyone who touched the door to someone else's
-- "Level 1" game (place 7873558684). The exit is handled by ServerScriptService.Level0Director.
local TeleportService = game:GetService("TeleportService")
local Place = 7873558684 --Put the ID of the place here--

script.Parent.Touched:Connect(function(hit)
	local player = game.Players:GetPlayerFromCharacter(hit.Parent)
	if player then
		TeleportService:Teleport(Place, player)
	end
end)