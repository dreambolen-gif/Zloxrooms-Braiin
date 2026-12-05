-- Local footstep sounds by floor material (only you hear your own steps).
-- Fixed: respawning no longer piles up copies of the sound group in SoundService, a floor
-- material without a sound no longer errors, and dying mid-step no longer leaves a footstep
-- loop playing forever.

local SoundService = game:GetService("SoundService")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local level = game:GetService("ReplicatedStorage"):WaitForChild("Level0")
local mine = script:WaitForChild("FootstepSounds")
for _, sound in mine:GetChildren() do
	if sound:IsA("Sound") then
		sound:SetAttribute("LongBlackoutAudible", true)
		sound:SetAttribute("NormalStepVolume", sound.Volume)
	end
end
local materials = SoundService:FindFirstChild("FootstepSounds")
if materials then
	mine:Destroy()
else
	mine.Parent = SoundService
	materials = mine
end

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()
local humanoid = character:WaitForChild("Humanoid")
local walking = false
local lastSound = nil

local function stopAll()
	for _, sound in materials:GetChildren() do
		if sound:IsA("Sound") then
			sound.Playing = false
		end
	end
	lastSound = nil
end

humanoid.Running:Connect(function(speed)
	walking = speed > humanoid.WalkSpeed / 2
end)

local connection
connection = RunService.Heartbeat:Connect(function()
	if not humanoid.Parent or humanoid.Health <= 0 then
		stopAll()
		connection:Disconnect()
		return
	end
	if walking then
		local sound = materials:FindFirstChild(humanoid.FloorMaterial.Name)
		if sound ~= lastSound and lastSound then
			lastSound.Playing = false
		end
		if sound and sound:IsA("Sound") then
			local base = sound:GetAttribute("NormalStepVolume") or sound.Volume
			local blackout = (level:GetAttribute("LongBlackoutUntil") or 0) > workspace:GetServerTimeNow()
			local boost = if blackout and character:GetPivot().Position.Y < 38 then 1.7 else 1
			sound.Volume = math.min(base * boost, 1.5)
			sound.PlaybackSpeed = humanoid.WalkSpeed / 12
			sound.Playing = true
		end
		lastSound = sound
	elseif lastSound then
		stopAll()
	end
end)
humanoid.Died:Connect(stopAll)
script.Destroying:Connect(stopAll)
