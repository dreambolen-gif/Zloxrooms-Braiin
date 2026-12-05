local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")
local ContentProvider = game:GetService("ContentProvider")

local player = Players.LocalPlayer
local presets = {
	SkylightCourt = { fov = 64, tint = Color3.fromRGB(224, 239, 220), saturation = -0.21, contrast = 0.035, glow = 0.09, toneSpeed = 0.78 },
	EmptyOffice = { fov = 53, tint = Color3.fromRGB(247, 235, 197), saturation = -0.27, contrast = -0.05, glow = 0.16, toneSpeed = 0.93 },
}
local gui = Instance.new("ScreenGui")
gui.Name = "SecretRoomFade"
gui.ScreenInsets = Enum.ScreenInsets.None
gui.DisplayOrder = 45
gui.ResetOnSpawn = false
local shutter = Instance.new("Frame")
shutter.Size = UDim2.fromScale(1, 1)
shutter.BackgroundColor3 = Color3.fromRGB(9, 10, 9)
shutter.BackgroundTransparency = 1
shutter.BorderSizePixel = 0
shutter.Parent = gui
gui.Parent = player:WaitForChild("PlayerGui")

local grade = Instance.new("ColorCorrectionEffect")
grade.Name = "SecretRoomGrade"
local bloom = Instance.new("BloomEffect")
bloom.Name = "SecretRoomHalation"
bloom.Size = 25
bloom.Threshold = 0.92
local tone
local lens, originalFov, roomFov
local tween
local activeRoom
local dipTween, dipHumanoid, dipStart
local transition = 0
local preloaded = {}

local function clearDip()
	if dipTween then dipTween:Cancel() end
	if dipHumanoid and dipHumanoid.Parent then dipHumanoid.CameraOffset = dipStart end
	dipTween, dipHumanoid, dipStart = nil, nil, nil
end

local function faceRoom(camera, room)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not camera or not humanoid or camera.CameraSubject ~= humanoid or camera.CameraType == Enum.CameraType.Scriptable then return end
	local pocket = workspace:FindFirstChild("Level0SecretRooms")
	local model = pocket and pocket:FindFirstChild(room)
	local arrival = model and model:FindFirstChild("Arrival")
	if arrival then
		local eye = camera.CFrame.Position
		local direction = arrival.CFrame.LookVector
		camera.CFrame = CFrame.lookAt(eye, eye + direction)
		camera.Focus = CFrame.new(eye + direction * 8)
	end
end

local function clearLens()
	if lens and lens.Parent and originalFov and math.abs(lens.FieldOfView - roomFov) < 0.05 then
		lens.FieldOfView = originalFov
	end
	lens, originalFov, roomFov = nil, nil, nil
end

local function apply()
	local room = player:GetAttribute("SecretRoom")
	local preset = presets[room]
	local camera = workspace.CurrentCamera
	local reduced = player:GetAttribute("ReducedEffects")
	if reduced and dipTween then clearDip() end
	if not preset or lens ~= camera or room ~= activeRoom then clearLens() end
	if preset and camera then
		if not lens and camera.CameraType ~= Enum.CameraType.Scriptable then
			lens, originalFov, roomFov = camera, camera.FieldOfView, preset.fov
			camera.FieldOfView = roomFov
		end
		grade.TintColor, grade.Saturation, grade.Contrast = preset.tint, preset.saturation, preset.contrast
		grade.Brightness = 0.035
		grade.Parent = camera
		bloom.Intensity = preset.glow
		bloom.Enabled = not reduced
		bloom.Parent = camera
	else
		grade.Parent = nil
		bloom.Parent = nil
	end
	if room ~= activeRoom then
		activeRoom = room
		if preset then faceRoom(camera, room) end
		if tone then tone:Destroy(); tone = nil end
		local sounds = ReplicatedStorage:FindFirstChild("Level0")
		sounds = sounds and sounds:FindFirstChild("Sounds")
		local source = sounds and sounds:FindFirstChild("Drone")
		if preset and source and source:IsA("Sound") then
			tone = source:Clone()
			tone.Name = "SecretRoomTone"
			tone.PlaybackSpeed, tone.Volume, tone.Looped = preset.toneSpeed, 0.075, true
			tone.Parent = SoundService
			tone:Play()
		end
	end
end

local function travel()
	if tween then tween:Cancel() end
	clearDip()
	transition += 1
	local current = transition
	local step = player:GetAttribute("SecretRoomTravel")
	local reduced = player:GetAttribute("ReducedEffects")
	local time = if step == "fall" then 0.67 elseif step then 0.29 else 0.61
	local function fade()
		if current ~= transition then return end
		tween = TweenService:Create(shutter, TweenInfo.new(time, Enum.EasingStyle.Sine), {
			BackgroundTransparency = if step then 0 else 1,
		})
		tween:Play()
	end

	local id = player:GetAttribute("SecretRoom")
	local pocket = id and workspace:FindFirstChild("Level0SecretRooms")
	local room = pocket and pocket:FindFirstChild(id)
	local meshes = room and room:FindFirstChild("BlenderGeometry")
	if not step and meshes and not preloaded[id] then
		local revealed = false
		local function show()
			if revealed then return end
			revealed = true
			fade()
		end
		task.delay(2.8, show)
		task.spawn(function()
			local ok = pcall(function() ContentProvider:PreloadAsync(meshes:GetDescendants()) end)
			preloaded[id] = ok or nil
			task.wait(0.15)
			show()
		end)
	else
		fade()
	end
	local cam = workspace.CurrentCamera
	if cam and step and not reduced then cam:SetAttribute("VHSGlitch", os.clock()) end
	if cam and step == "fall" and not reduced and cam.CameraType ~= Enum.CameraType.Scriptable then
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if humanoid and cam.CameraSubject == humanoid then
			dipHumanoid, dipStart = humanoid, humanoid.CameraOffset
			dipTween = TweenService:Create(humanoid, TweenInfo.new(0.62, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				CameraOffset = dipStart - Vector3.yAxis * 2.5,
			})
			dipTween:Play()
		end
	end
end

player:GetAttributeChangedSignal("SecretRoom"):Connect(apply)
player:GetAttributeChangedSignal("SecretRoomTravel"):Connect(travel)
player:GetAttributeChangedSignal("ReducedEffects"):Connect(apply)
local cameraConnection
local function cameraChanged()
	if cameraConnection then cameraConnection:Disconnect() end
	local camera = workspace.CurrentCamera
	if camera then cameraConnection = camera:GetPropertyChangedSignal("CameraType"):Connect(apply) end
	apply()
end
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(cameraChanged)
cameraChanged()
travel()
