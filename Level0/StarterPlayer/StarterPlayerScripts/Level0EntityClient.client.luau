-- Drives the faces of the Level 0 entities and plays their scares (visual only).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Entities = ReplicatedStorage:WaitForChild("Level0Entities")
local Rig = require(Entities:WaitForChild("Rig"))
local scare = Entities:WaitForChild("Scare")
local sounds = ReplicatedStorage:WaitForChild("ScrapMonster"):WaitForChild("Sounds")
local actors = workspace:WaitForChild("Level0Actors")
local drivers = {}
require(script:WaitForChild("WandererAppearance"))(Rig)

local function add(model)
	if model:IsA("Model") and model:GetAttribute("BaseHeight") then
		task.spawn(function()
			local ok, driver = pcall(Rig.attach, model)
			if ok and driver and model.Parent then drivers[model] = driver end
		end)
	end
end
actors.ChildAdded:Connect(add)
actors.ChildRemoved:Connect(function(m) drivers[m] = nil end)
for _, m in actors:GetChildren() do add(m) end

RunService.RenderStepped:Connect(function(dt)
	local at = workspace.CurrentCamera.CFrame.Position
	for m, d in drivers do
		if not d.update(dt, at, m:GetAttribute("Smile") or 1) then drivers[m] = nil end
	end
end)

local active = false
scare.OnClientEvent:Connect(function(model, kind)
	if active or not model then return end
	active = true
	local cam = workspace.CurrentCamera
	local fov = cam.FieldOfView
	local started = os.clock()
	local length = if kind == "Absorb" then 2.5 else 1.05
	local s = sounds:FindFirstChild(if kind == "Absorb" then "Scream" else "ScreamAlt")
	if s then
		s = s:Clone(); s.Volume = 1.5; s.PlaybackSpeed = if kind == "Absorb" then 0.72 else 1.05; s.Parent = cam; s:Play()
		task.delay(4, function() s:Destroy() end)
	end
	local name = "Level0EntityScare"
	RunService:BindToRenderStep(name, Enum.RenderPriority.Last.Value + 1, function()
		local t = os.clock() - started
		local head = model.Parent and (model:FindFirstChild("Head") or model:FindFirstChild("UpperTeeth"))
		if head then
			local target = head.Position + Vector3.new(math.noise(t * 22, 1) * 0.35, math.noise(t * 22, 2) * 0.35, math.noise(t * 22, 3) * 0.35)
			local from = cam.CFrame.Position
			cam.CFrame = CFrame.lookAt(from, target)
			cam.FieldOfView = fov - math.min(1, t * 5) * 28
		end
		if t > length then
			RunService:UnbindFromRenderStep(name)
			cam.FieldOfView = fov
			active = false
		end
	end)
end)
