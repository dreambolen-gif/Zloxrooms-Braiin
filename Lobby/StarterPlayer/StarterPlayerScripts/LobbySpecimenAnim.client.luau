-- The specimen slowly turns its head to look at whoever is watching. Visual only and local to this
-- player: Lobby.Ambience still decides when the creature appears and vanishes.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local hall = workspace:WaitForChild("Site0Lobby", 15)
if not hall then
	return -- observation rooms have no specimen
end
local figure = hall:FindFirstChild("SpecimenFigure", true)
local creature = figure and figure:WaitForChild("Creature", 10)
local neck = creature and creature:FindFirstChild("Neck", true)
local head = creature and creature:FindFirstChild("Head", true)
if not (neck and head) then
	return
end

local HOLD, TURN = 0.85, 2.5
local rng = Random.new()
local neckUp = neck.WorldCFrame:VectorToObjectSpace(creature.CFrame.UpVector)
local headUp = head.WorldCFrame:VectorToObjectSpace(creature.CFrame.UpVector)
local headForward = head.WorldCFrame:VectorToObjectSpace(creature.CFrame.LookVector)
local shownAt, side = nil, 1

local function pose(yaw, tilt)
	neck.Transform = CFrame.fromAxisAngle(neckUp, yaw * 0.4)
	head.Transform = CFrame.fromAxisAngle(headUp, yaw * 0.6) * CFrame.fromAxisAngle(headForward, tilt)
end

local function ease(t)
	t = math.clamp(t, 0, 1)
	return t * t * t * (t * (t * 6 - 15) + 10)
end

creature:GetPropertyChangedSignal("Transparency"):Connect(function()
	if creature.Transparency < 0.5 then
		if not shownAt then
			shownAt = os.clock()
			side = if rng:NextNumber() < 0.5 then -1 else 1
		end
	else
		shownAt = nil
		pose(0, 0)
	end
end)

RunService.RenderStepped:Connect(function()
	if not shownAt then
		return
	end
	local elapsed = os.clock() - shownAt
	local forward = creature.CFrame.LookVector * Vector3.new(1, 0, 1)
	local toCamera = (workspace.CurrentCamera.CFrame.Position - head.TransformedWorldCFrame.Position) * Vector3.new(1, 0, 1)
	if forward.Magnitude < 0.01 or toCamera.Magnitude < 0.01 then
		return
	end
	forward, toCamera = forward.Unit, toCamera.Unit
	local aim = math.clamp(math.atan2(forward:Cross(toCamera).Y, forward:Dot(toCamera)), -0.95, 0.95)
	local away = aim + side * math.rad(62)
	local alpha = ease((elapsed - HOLD) / TURN)
	local drift = if player:GetAttribute("LobbyReducedFX") then 0 else math.sin(elapsed * 1.15) * 0.014
	local yaw = away + (aim - away) * alpha + drift
	local tilt = math.rad(-5 + 15 * alpha) * side + drift * 0.6
	pose(yaw, tilt)
end)
