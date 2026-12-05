-- Legacy sprint remote (nothing in the game fires it any more: sprinting is client-side in
-- StarterPlayerScripts.SprintController). Kept so old scripts don't break, but it only accepts
-- speeds the game actually uses, so it can't be abused to set arbitrary speeds.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local sprintEvent = ReplicatedStorage:WaitForChild("SprintEvent")
local Config = require(ReplicatedStorage:WaitForChild("Level0"):WaitForChild("Config"))

sprintEvent.OnServerEvent:Connect(function(player, walkSpeed)
	if typeof(walkSpeed) ~= "number" or walkSpeed ~= walkSpeed then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 then
		humanoid.WalkSpeed = math.clamp(walkSpeed, 0, Config.SprintSpeed)
	end
end)
