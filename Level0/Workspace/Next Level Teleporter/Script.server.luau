local TPS = game:GetService("TeleportService")
local PlaceID = 15911804376

script.Parent.Touched:Connect(function(hit)
	if hit.Parent:FindFirstChild("Humanoid") then
		TPS:TeleportAsync(PlaceID, game.Players:GetChildren())
	end
end)