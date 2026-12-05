
-- // Services

-- Internal services
local replicatedStorage = game:GetService("ReplicatedStorage")
local playersService = game:GetService("Players")

-- // Variables

-- Comms variables
local sprintEvent = replicatedStorage:WaitForChild("SprintEvent")

-- // Events

-- Comms events
sprintEvent.OnServerEvent:Connect(function(player, walkSpeed)
	
	local character = player.Character
	local humanoid = character:WaitForChild("Humanoid")

	humanoid.WalkSpeed = walkSpeed
	
end)