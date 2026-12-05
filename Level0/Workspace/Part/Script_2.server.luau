local TPS = game:GetService("TeleportService")
local PlaceID = 15940098142

script.Parent.Touched:Connect(function(hit)
	if hit.Parent:FindFirstChild("Humanoid") then
		TPS:TeleportAsync(PlaceID, game.Players:GetChildren())
	end
end)