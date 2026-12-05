-- Blend a forward lean and a slight lean into turns over Roblox's walk/run tracks.
local RunService = game:GetService("RunService")
local Config = require(game.ReplicatedStorage:WaitForChild("Level0"):WaitForChild("Config"))
local character = script.Parent
local humanoid = character:WaitForChild("Humanoid")
local root = character:WaitForChild("HumanoidRootPart")
local r15 = humanoid.RigType == Enum.HumanoidRigType.R15
local torso = character:WaitForChild(if r15 then "UpperTorso" else "Torso", 10)
if not torso then return end
local joint
for _, motor in character:GetDescendants() do
	if motor:IsA("Motor6D") and motor.Part1 == torso then
		joint = motor
		break
	end
end
if not joint then return end

local previousPose
local appliedPose
local function restore()
	if previousPose and joint.Parent and joint.Transform == appliedPose then
		joint.Transform = previousPose
	end
	previousPose = nil
end

local pre = RunService.PreAnimation:Connect(restore)
local lean, bank = 0, 0
local post = RunService.PreSimulation:Connect(function(dt)
	if not joint.Parent or not root.Parent then return end
	local velocity = root.CFrame:VectorToObjectSpace(root.AssemblyLinearVelocity)
	local running = humanoid.Health > 0 and humanoid:GetState() == Enum.HumanoidStateType.Running
		and humanoid.WalkSpeed >= Config.SprintSpeed and humanoid.MoveDirection.Magnitude > 0.1
	local target = if running then math.clamp(-velocity.Z / Config.SprintSpeed, 0, 1) else 0
	local turn = if running then math.clamp(root.AssemblyAngularVelocity.Y / 4, -1, 1) * target else 0
	local blend = 1 - math.exp(-10 * dt)
	lean += (target - lean) * blend
	bank += (turn - bank) * blend
	if lean < 0.002 and math.abs(bank) < 0.002 then return end
	local basis = joint.C0.Rotation
	local tilt = CFrame.Angles(math.rad(-9 * lean), 0, math.rad(5 * bank))
	previousPose = joint.Transform
	joint.Transform = basis:Inverse() * tilt * basis * previousPose
	appliedPose = joint.Transform
end)
script.Destroying:Connect(function()
	pre:Disconnect()
	post:Disconnect()
	restore()
end)