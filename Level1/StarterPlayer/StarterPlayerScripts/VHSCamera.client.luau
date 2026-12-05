-- VHS camcorder look (same as Level 0), switched on by the story: it comes back once the sad noob
-- has warned you (the VHS attribute on ReplicatedStorage.Story).
--
-- Film grain, scanlines, a rolling hum bar, a soft vignette and a camcorder readout (blinking
-- REC, tape speed, date, clock, timecode), a faint handheld drift and the odd tracking slip.
-- The story drives extra interference through attributes on the camera: VHSInterference,
-- VHSShake, VHSGlitch (a one-off burst) and VHSBlack (0..1 fade to black).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

-- Don't run in Edit mode (Studio editor)
if RunService:IsStudio() and not RunService:IsRunning() then
	return
end

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local story = ReplicatedStorage:WaitForChild("Story")

local GRAIN_IMAGE = "rbxassetid://133071901810248"
local STATIC_IMAGE = "rbxassetid://111170376588693"
local FONT = Font.new("rbxasset://fonts/families/Inconsolata.json", Enum.FontWeight.Bold)

local rng = Random.new()
local clamp, noise, max = math.clamp, math.noise, math.max
local startTime = os.clock()

local gui = Instance.new("ScreenGui")
gui.Name = "VHSOverlay"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.DisplayOrder = 2
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Enabled = false

local area = Instance.new("Frame")
area.Name = "Picture"
area.BackgroundTransparency = 1
area.ClipsDescendants = true
area.Size = UDim2.fromScale(1, 1)
area.Parent = gui

local grain = Instance.new("ImageLabel")
grain.Image = GRAIN_IMAGE
grain.ScaleType = Enum.ScaleType.Tile
grain.TileSize = UDim2.fromOffset(180, 180)
grain.Size = UDim2.new(1, 180, 1, 180)
grain.BackgroundTransparency = 1
grain.ImageTransparency = 0.93
grain.ZIndex = 1
grain.Parent = area

local scanlines = Instance.new("Frame")
scanlines.BackgroundTransparency = 1
scanlines.Size = UDim2.fromScale(1, 1)
scanlines.ZIndex = 2
scanlines.Parent = area

local humBar = Instance.new("Frame")
humBar.BorderSizePixel = 0
humBar.BackgroundColor3 = Color3.new(1, 1, 1)
humBar.Size = UDim2.fromScale(1, 0.16)
humBar.ZIndex = 2
humBar.Parent = area
local humGradient = Instance.new("UIGradient")
humGradient.Rotation = 90
humGradient.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.5, 0.95),
	NumberSequenceKeypoint.new(1, 1),
})
humGradient.Parent = humBar

local function vignetteEdge(rotation, size, position)
	local edge = Instance.new("Frame")
	edge.BorderSizePixel = 0
	edge.BackgroundColor3 = Color3.new(0, 0, 0)
	edge.Size = size
	edge.Position = position
	edge.ZIndex = 3
	edge.Parent = area
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = rotation
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.3),
		NumberSequenceKeypoint.new(0.45, 0.78),
		NumberSequenceKeypoint.new(1, 1),
	})
	gradient.Parent = edge
end
vignetteEdge(90, UDim2.fromScale(1, 0.24), UDim2.fromScale(0, 0))
vignetteEdge(270, UDim2.fromScale(1, 0.24), UDim2.fromScale(0, 0.76))
vignetteEdge(0, UDim2.fromScale(0.2, 1), UDim2.fromScale(0, 0))
vignetteEdge(180, UDim2.fromScale(0.2, 1), UDim2.fromScale(0.8, 0))

local band = Instance.new("ImageLabel")
band.Image = STATIC_IMAGE
band.ScaleType = Enum.ScaleType.Tile
band.TileSize = UDim2.fromOffset(256, 48)
band.BackgroundTransparency = 1
band.Visible = false
band.ZIndex = 4
band.Parent = area

local tears = {}
for i = 1, 8 do
	local tear = Instance.new("Frame")
	tear.BorderSizePixel = 0
	tear.BackgroundColor3 = Color3.fromRGB(235, 235, 225)
	tear.Visible = false
	tear.ZIndex = 4
	tear.Parent = area
	tears[i] = tear
end

local black = Instance.new("Frame")
black.Name = "Black"
black.BorderSizePixel = 0
black.BackgroundColor3 = Color3.new(0, 0, 0)
black.BackgroundTransparency = 1
black.Size = UDim2.fromScale(1, 1)
black.ZIndex = 4
black.Parent = area

local readouts = {}
local function readout(anchor, position, size, alignment)
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = anchor
	holder.Position = position
	holder.Size = size
	holder.ZIndex = 5
	holder.Parent = area
	local layers = {}
	for _, spec in {
		{ color = Color3.fromRGB(255, 50, 50), offset = 2, transparency = 0.55, z = 5 },
		{ color = Color3.fromRGB(50, 255, 255), offset = -2, transparency = 0.62, z = 5 },
		{ color = Color3.fromRGB(242, 242, 232), offset = 0, transparency = 0.05, z = 6 },
	} do
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.FontFace = FONT
		label.TextScaled = true
		label.TextColor3 = spec.color
		label.TextTransparency = spec.transparency
		label.TextStrokeTransparency = if spec.offset == 0 then 0.8 else 1
		label.TextXAlignment = alignment
		label.Size = UDim2.fromScale(1, 1)
		label.Position = UDim2.fromOffset(spec.offset, 0)
		label.ZIndex = spec.z
		label.Text = ""
		label.Parent = holder
		table.insert(layers, label)
	end
	local item = { holder = holder, layers = layers, base = position, text = "" }
	table.insert(readouts, item)
	return item
end

local function setText(item, text)
	if item.text ~= text then
		item.text = text
		for _, label in item.layers do
			label.Text = text
		end
	end
end

local recLabel = readout(Vector2.new(0, 0), UDim2.fromScale(0.085, 0.06), UDim2.fromScale(0.2, 0.045), Enum.TextXAlignment.Left)
local speedLabel = readout(Vector2.new(1, 0), UDim2.fromScale(0.915, 0.06), UDim2.fromScale(0.2, 0.045), Enum.TextXAlignment.Right)
local clockLabel = readout(Vector2.new(0, 1), UDim2.fromScale(0.085, 0.885), UDim2.fromScale(0.3, 0.042), Enum.TextXAlignment.Left)
local dateLabel = readout(Vector2.new(0, 1), UDim2.fromScale(0.085, 0.935), UDim2.fromScale(0.3, 0.042), Enum.TextXAlignment.Left)
local timecodeLabel = readout(Vector2.new(1, 1), UDim2.fromScale(0.915, 0.935), UDim2.fromScale(0.3, 0.042), Enum.TextXAlignment.Right)
setText(speedLabel, "SP")

local recDot = Instance.new("TextLabel")
recDot.BackgroundTransparency = 1
recDot.FontFace = FONT
recDot.TextScaled = true
recDot.Text = "\u{25CF}"
recDot.TextColor3 = Color3.fromRGB(235, 30, 30)
recDot.AnchorPoint = Vector2.new(1, 0)
recDot.Position = UDim2.fromScale(0.08, 0.06)
recDot.Size = UDim2.fromScale(0.04, 0.045)
recDot.ZIndex = 6
recDot.Parent = area

gui.Parent = playerGui

local function buildScanlines()
	scanlines:ClearAllChildren()
	local height = area.AbsoluteSize.Y
	for y = 0, height, 3 do
		local line = Instance.new("Frame")
		line.BorderSizePixel = 0
		line.BackgroundColor3 = Color3.new(0, 0, 0)
		line.BackgroundTransparency = 0.87
		line.Size = UDim2.new(1, 0, 0, 1)
		line.Position = UDim2.fromOffset(0, y)
		line.Parent = scanlines
	end
end
local lastHeight = -1

local grade = Instance.new("ColorCorrectionEffect")
grade.Name = "VHSGrade"

local hiss
do
	local template = story:WaitForChild("Sounds"):FindFirstChild("Static")
	if template then
		hiss = template:Clone()
		hiss.Looped = true
		hiss.Volume = 0
		hiss.Parent = gui
		hiss:Play()
	end
end

local function on()
	return story:GetAttribute("VHS") == true
end

local seed = rng:NextNumber(0, 1000)
RunService:BindToRenderStep("VHSHandheld", Enum.RenderPriority.Camera.Value + 5, function()
	local camera = workspace.CurrentCamera
	if not on() or camera.CameraType == Enum.CameraType.Scriptable then
		return
	end
	local t = os.clock()
	local interference = camera:GetAttribute("VHSInterference") or 0
	local shake = camera:GetAttribute("VHSShake") or 0
	local amplitude = 0.16 + interference * 0.55
	local jitter = shake * 1.8 + interference * interference * 0.35
	local pitch = noise(t * 0.32, seed) * amplitude + (rng:NextNumber() - 0.5) * jitter
	local yaw = noise(t * 0.27, seed + 10) * amplitude + (rng:NextNumber() - 0.5) * jitter
	local roll = noise(t * 0.21, seed + 20) * amplitude * 0.7
	camera.CFrame *= CFrame.Angles(math.rad(pitch), math.rad(yaw), math.rad(roll))
end)

local nextGrain, nextClock = 0, 0
local glitch = nil
local nextGlitch = os.clock() + rng:NextNumber(8, 18)
local lastGlitchStamp = workspace.CurrentCamera:GetAttribute("VHSGlitch")
local burstUntil = 0

RunService.RenderStepped:Connect(function()
	local camera = workspace.CurrentCamera
	local enabled = on()
	gui.Enabled = enabled
	grade.Enabled = enabled
	if grade.Parent ~= camera then
		grade.Parent = camera
	end
	if not enabled then
		if hiss then
			hiss.Volume = 0
		end
		return
	end
	local now = os.clock()
	local interference = camera:GetAttribute("VHSInterference") or 0

	if area.AbsoluteSize.Y ~= lastHeight then
		lastHeight = area.AbsoluteSize.Y
		task.defer(buildScanlines)
	end
	if now >= nextGrain then
		nextGrain = now + 1 / 24
		grain.Position = UDim2.fromOffset(-rng:NextInteger(0, 179), -rng:NextInteger(0, 179))
	end
	grain.ImageTransparency = 0.93 - interference * 0.3
	humBar.Position = UDim2.fromScale(0, -0.16 + ((now / 9) % 1) * 1.16)
	black.BackgroundTransparency = 1 - clamp(camera:GetAttribute("VHSBlack") or 0, 0, 1)

	grade.Saturation = -0.08 - interference * 0.5
	grade.Contrast = 0.04 + interference * 0.18
	grade.Brightness = (rng:NextNumber() - 0.5) * 0.012 - interference * 0.04
	grade.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(255, 226, 226), interference)
	if hiss then
		hiss.Volume = 0.012 + 0.32 * interference ^ 1.5
	end

	if not glitch and now >= nextGlitch then
		glitch = { start = now, duration = rng:NextNumber(0.35, 0.9), height = rng:NextNumber(0.03, 0.09) }
		nextGlitch = now + (if interference > 0.3 then rng:NextNumber(0.5, 2.2) else rng:NextNumber(10, 24))
	end
	local glitchStamp = camera:GetAttribute("VHSGlitch")
	if glitchStamp ~= lastGlitchStamp then
		lastGlitchStamp = glitchStamp
		if glitchStamp then
			glitch = { start = now, duration = 0.45, height = 0.14 }
			burstUntil = now + 0.45
		end
	end
	local shift = 0
	if glitch then
		local k = (now - glitch.start) / glitch.duration
		if k >= 1 then
			glitch = nil
			band.Visible = false
		else
			band.Visible = true
			band.Size = UDim2.new(1, 256, glitch.height, 0)
			band.Position = UDim2.new(0, -rng:NextInteger(0, 255), 1 - k * (1 + glitch.height), 0)
			band.ImageTransparency = 0.35 + rng:NextNumber() * 0.3
			shift = rng:NextInteger(-4, 4)
		end
	end
	for _, item in readouts do
		item.holder.Position = item.base + UDim2.fromOffset(shift, 0)
	end
	local tearChance = 0.004 + interference * 0.22 + (if now < burstUntil then 0.5 else 0)
	for _, tear in tears do
		if rng:NextNumber() < tearChance then
			tear.Visible = true
			tear.BackgroundTransparency = 0.45 + rng:NextNumber() * 0.4
			tear.Size = UDim2.new(rng:NextNumber(0.15, 0.8), 0, 0, rng:NextInteger(1, 3))
			tear.Position = UDim2.new(rng:NextNumber(0, 0.4), 0, rng:NextNumber(), 0)
		else
			tear.Visible = false
		end
	end

	setText(recLabel, "REC")
	recDot.Visible = (now % 1) < 0.6
	if now >= nextClock then
		nextClock = now + 0.25
		local stamp = DateTime.now()
		setText(clockLabel, stamp:FormatLocalTime("A h:mm", "en-us"))
		setText(dateLabel, string.upper(stamp:FormatLocalTime("MMM. D YYYY", "en-us")))
		local elapsed = math.floor(now - startTime)
		setText(timecodeLabel, string.format("%d:%02d:%02d", elapsed // 3600, (elapsed // 60) % 60, elapsed % 60))
	end
end)
