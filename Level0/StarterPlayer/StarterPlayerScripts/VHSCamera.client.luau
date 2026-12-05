-- VHS camcorder look
--
-- Film grain, scanlines, a slowly rolling hum bar, a soft vignette and a camcorder readout
-- (blinking REC, tape speed, date, clock and a running timecode), plus a faint handheld drift.
-- Every so often the tape tracking slips. When the Scrap Monster is close the picture breaks
-- up: heavier grain, tracking tears, colour drains out, a static hiss and camera shake.
-- ScrapMonsterClient drives that through the VHSInterference / VHSShake / VHSRewind
-- attributes on the camera. Level 0 adds VHSAmbient (low sanity, the exit), VHSFake (a
-- hallucinated chase), VHSGlitch (a one-off tracking burst) and VHSSanity (0 = calm, 1 = gone),
-- which makes the readout lie now and then.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local GRAIN_IMAGE = "rbxassetid://133071901810248"
local STATIC_IMAGE = "rbxassetid://111170376588693"
local FONT = Font.new("rbxasset://fonts/families/Inconsolata.json", Enum.FontWeight.Bold)

local rng = Random.new()
local clamp, noise, max, min = math.clamp, math.noise, math.max, math.min
local startTime = os.clock()

local gui = Instance.new("ScreenGui")
gui.Name = "VHSOverlay"
gui.ScreenInsets = Enum.ScreenInsets.None
gui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
gui.ResetOnSpawn = false
gui.DisplayOrder = 2
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

-- The picture area sits between the game's existing black side borders (if there are any).
local area = Instance.new("Frame")
area.Name = "Picture"
area.BackgroundTransparency = 1
area.ClipsDescendants = true
area.Size = UDim2.fromScale(1, 1)
area.Parent = gui

local grain = Instance.new("ImageLabel")
grain.Name = "Grain"
grain.Image = GRAIN_IMAGE
grain.ScaleType = Enum.ScaleType.Tile
grain.TileSize = UDim2.fromOffset(180, 180)
grain.Size = UDim2.new(1, 180, 1, 180)
grain.BackgroundTransparency = 1
grain.ImageTransparency = 0.93
grain.ZIndex = 1
grain.Parent = area

local scanlines = Instance.new("Frame")
scanlines.Name = "Scanlines"
scanlines.BackgroundTransparency = 1
scanlines.Size = UDim2.fromScale(1, 1)
scanlines.ZIndex = 2
scanlines.Parent = area

local humBar = Instance.new("Frame")
humBar.Name = "HumBar"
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

-- Tracking band that sweeps up the picture when the tape slips.
local band = Instance.new("ImageLabel")
band.Name = "TrackingBand"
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

-- Camcorder readout with a little red/cyan colour bleed.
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

-- Tape rewind shown when you respawn after being caught.
local rewind = Instance.new("ImageLabel")
rewind.Name = "Rewind"
rewind.Image = STATIC_IMAGE
rewind.ScaleType = Enum.ScaleType.Tile
rewind.TileSize = UDim2.fromOffset(256, 96)
rewind.Size = UDim2.new(1, 256, 1, 96)
rewind.BackgroundColor3 = Color3.new(0, 0, 0)
rewind.BackgroundTransparency = 0.3
rewind.Visible = false
rewind.ZIndex = 8
rewind.Parent = area
local rewindText = Instance.new("TextLabel")
rewindText.BackgroundTransparency = 1
rewindText.FontFace = FONT
rewindText.TextScaled = true
rewindText.Text = "\u{25C0}\u{25C0} REW"
rewindText.TextColor3 = Color3.new(1, 1, 1)
rewindText.AnchorPoint = Vector2.new(0.5, 0.5)
rewindText.Position = UDim2.fromScale(0.5, 0.5)
rewindText.Size = UDim2.fromScale(0.4, 0.09)
rewindText.Visible = false
rewindText.ZIndex = 9
rewindText.Parent = area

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

local lastFit
local timecodePortrait = false
local function fitArea()
	local viewport = gui.AbsoluteSize
	-- Keep the portrait timecode above the touch controls.
	local portrait = viewport.Y > viewport.X
	if portrait ~= timecodePortrait then
		timecodePortrait = portrait
		timecodeLabel.holder.AnchorPoint = Vector2.new(1, if portrait then 0 else 1)
		timecodeLabel.base = if portrait then UDim2.fromScale(0.915, 0.112) else UDim2.fromScale(0.915, 0.935)
		timecodeLabel.holder.Position = timecodeLabel.base
	end

	local inset = 0
	local border = playerGui:FindFirstChild("BlackBorder")
	if border and border:IsA("ScreenGui") and border.Enabled then
		local left = border:FindFirstChild("LeftBar")
		local right = border:FindFirstChild("RightBar")
		if left and right and left.Visible and right.Visible then
			inset = left.Size.X.Scale
		end
	end
	if inset ~= lastFit then
		lastFit = inset
		area.Position = UDim2.fromScale(inset, 0)
		area.Size = UDim2.fromScale(1 - 2 * inset, 1)
	end
end

area:GetPropertyChangedSignal("AbsoluteSize"):Connect(buildScanlines)
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitArea)
fitArea()
buildScanlines()

local grade = Instance.new("ColorCorrectionEffect")
grade.Name = "VHSGrade"

local hiss
do
	local template = ReplicatedStorage:FindFirstChild("ScrapMonster")
	template = template and template:FindFirstChild("Sounds")
	template = template and template:FindFirstChild("Static")
	if template then
		hiss = template:Clone()
		hiss.Looped = true
		hiss.Volume = 0
		hiss.Parent = gui
		hiss:Play()
	end
end

-- Add handheld movement after the default camera, then remove it before the next camera update.
local seed = rng:NextNumber(0, 1000)
local blur = Instance.new("BlurEffect")
blur.Name = "VHSTurnBlur"
blur.Size = 0
blur.Enabled = false

local modifiedCamera, cleanCFrame, posedCFrame
local previousCamera, previousLook
local stepPhase, stride, turnRoll, turnBlur = 0, 0, 0, 0

RunService:BindToRenderStep("VHSHandheldUndo", Enum.RenderPriority.First.Value, function()
	local camera = workspace.CurrentCamera
	if cleanCFrame and camera == modifiedCamera and camera.CameraType ~= Enum.CameraType.Scriptable then
		local current = camera.CFrame
		if (current.Position - posedCFrame.Position).Magnitude < 0.0001
			and current.LookVector:Dot(posedCFrame.LookVector) > 0.999999 then
			camera.CFrame = cleanCFrame
		end
	end
	modifiedCamera, cleanCFrame, posedCFrame = nil, nil, nil
end)

RunService:BindToRenderStep("VHSHandheld", Enum.RenderPriority.Camera.Value + 5, function(dt)
	local camera = workspace.CurrentCamera
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not camera or not humanoid or camera.CameraSubject ~= humanoid
		or camera.CameraType == Enum.CameraType.Scriptable or player:GetAttribute("ReducedEffects") then
		previousCamera, previousLook = nil, nil
		stepPhase, stride, turnRoll, turnBlur = 0, 0, 0, 0
		blur.Size = 0
		blur.Enabled = false
		return
	end

	if blur.Parent ~= camera then
		blur.Parent = camera
	end

	local base = camera.CFrame
	local look = base.LookVector
	local turnRate, yawRate = 0, 0
	if previousCamera == camera and previousLook and dt > 0 and dt < 0.15 then
		local angle = math.acos(clamp(previousLook:Dot(look), -1, 1))
		if angle < math.rad(40) then
			turnRate = math.deg(angle) / dt
			yawRate = math.deg(previousLook:Cross(look).Y) / dt
		end
	end
	previousCamera, previousLook = camera, look

	local smoothing = 1 - math.exp(-12 * dt)
	local targetRoll = clamp(-yawRate * 0.011, -1.65, 1.65)
	turnRoll += (targetRoll - turnRoll) * smoothing
	local targetBlur = clamp((turnRate - 48) / 42, 0, 5)
	turnBlur += (targetBlur - turnBlur) * smoothing
	blur.Size = turnBlur
	blur.Enabled = turnBlur > 0.1

	local root = humanoid.RootPart
	local speed = 0
	if root and humanoid.FloorMaterial ~= Enum.Material.Air and humanoid.MoveDirection.Magnitude > 0.05 then
		local velocity = root.AssemblyLinearVelocity
		speed = Vector2.new(velocity.X, velocity.Z).Magnitude
	end
	stride += (clamp(speed / 15, 0, 1) - stride) * smoothing
	stepPhase = (stepPhase + dt * math.pi * (1.45 + clamp(speed, 0, 24) * 0.065)) % (2 * math.pi)

	local t = os.clock()
	local interference = camera:GetAttribute("VHSInterference") or 0
	local shake = camera:GetAttribute("VHSShake") or 0
	local amplitude = 0.26 + interference * 0.3
	local jitter = shake * 0.9 + interference * interference * 0.2
	local step = math.sin(stepPhase * 2) * stride
	local sway = math.sin(stepPhase) * stride
	local pitch = noise(t * 0.32, seed) * amplitude + step * 0.42 + (rng:NextNumber() - 0.5) * jitter
	local yaw = noise(t * 0.27, seed + 10) * amplitude + (rng:NextNumber() - 0.5) * jitter
	local roll = noise(t * 0.21, seed + 20) * amplitude + sway * 0.38 + turnRoll

	modifiedCamera, cleanCFrame = camera, base
	posedCFrame = base * CFrame.new(sway * 0.027, step * 0.038, 0)
		* CFrame.Angles(math.rad(pitch), math.rad(yaw), math.rad(roll))
	camera.CFrame = posedCFrame
end)

local nextGrain = 0
local nextClock = 0
local nextFit = 0
local glitch = nil
local nextGlitch = os.clock() + rng:NextNumber(8, 18)
local lastRewind = workspace.CurrentCamera:GetAttribute("VHSRewind")
local rewindUntil, playUntil = 0, 0
local lastGlitchStamp = workspace.CurrentCamera:GetAttribute("VHSGlitch")
local burstUntil = 0
local recWrongUntil = 0
local lastSkip = workspace.CurrentCamera:GetAttribute("VHSTimeSkip")

RunService.RenderStepped:Connect(function()
	local camera = workspace.CurrentCamera
	local now = os.clock()
	local interference = camera:GetAttribute("VHSInterference") or 0

	if now >= nextFit then
		nextFit = now + 0.15
		fitArea()
	end
	if grade.Parent ~= camera then
		grade.Parent = camera
	end

	local reduced = player:GetAttribute("ReducedEffects") == true
	grain.Visible = not reduced
	humBar.Visible = not reduced
	if reduced then
		glitch = nil
		band.Visible = false
	end
	-- grain runs at a film-like 24 fps
	if now >= nextGrain then
		nextGrain = now + 1 / 24
		grain.Position = UDim2.fromOffset(-rng:NextInteger(0, 179), -rng:NextInteger(0, 179))
	end
	local secretRoom = player:GetAttribute("SecretRoom")
	local roomGrain = if secretRoom == "EmptyOffice" then 0.055 elseif secretRoom == "SkylightCourt" then 0.035 else 0
	grain.ImageTransparency = 0.93 - roomGrain - interference * 0.3
	humBar.Position = UDim2.fromScale(0, -0.16 + ((now / 9) % 1) * 1.16)

	grade.Saturation = -0.05 - interference * 0.5
	grade.Contrast = 0.04 + interference * 0.18
	grade.Brightness = if reduced then 0 else (rng:NextNumber() - 0.5) * 0.012 - interference * 0.04
	grade.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(255, 226, 226), interference)
	if hiss then
		hiss.Volume = 0.012 + 0.32 * interference ^ 1.5
	end

	-- tracking slips: rare when calm, constant when it's close
	if not reduced and not glitch and now >= nextGlitch then
		glitch = { start = now, duration = rng:NextNumber(0.35, 0.9), height = rng:NextNumber(0.03, 0.09) }
		nextGlitch = now + (if interference > 0.3 then rng:NextNumber(0.5, 2.2) else rng:NextNumber(10, 24))
	end
	-- a one-off burst on request (hallucinations vanishing, the exit)
	local glitchStamp = camera:GetAttribute("VHSGlitch")
	if glitchStamp ~= lastGlitchStamp then
		lastGlitchStamp = glitchStamp
		if glitchStamp and not reduced then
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
			band.ImageTransparency = (if interference > .3 or now < burstUntil then .46 else .77) + rng:NextNumber() * .15
			shift = rng:NextInteger(-4, 4)
		end
	end
	for _, item in readouts do
		item.holder.Position = item.base + UDim2.fromOffset(shift, 0)
	end

	-- thin white tears across the picture when it's close
	local tearChance = 0.004 + interference * 0.22 + (if now < burstUntil then 0.5 else 0)
	for _, tear in tears do
		if not reduced and rng:NextNumber() < tearChance then
			tear.Visible = true
			tear.BackgroundTransparency = 0.45 + rng:NextNumber() * 0.4
			tear.Size = UDim2.new(rng:NextNumber(0.15, 0.8), 0, 0, rng:NextInteger(1, 3))
			tear.Position = UDim2.new(rng:NextNumber(0, 0.4), 0, rng:NextNumber(), 0)
		else
			tear.Visible = false
		end
	end

	-- rewind after a respawn
	local rewindStamp = camera:GetAttribute("VHSRewind")
	if rewindStamp ~= lastRewind then
		lastRewind = rewindStamp
		rewindUntil = now + 0.8
		playUntil = now + 2.6
	end
	local rewinding = now < rewindUntil
	rewind.Visible = rewinding and not reduced
	rewindText.Visible = rewinding
	if rewinding then
		rewind.Position = UDim2.fromOffset(-rng:NextInteger(0, 255), -rng:NextInteger(0, 95))
		rewind.ImageTransparency = 0.1 + rng:NextNumber() * 0.25
	end

	-- readout
	if now < playUntil then
		setText(recLabel, "PLAY \u{25B6}")
		recDot.Visible = false
	else
		setText(recLabel, if now < recWrongUntil then "HELP" else "REC")
		recDot.Visible = reduced or (now % 1) < 0.6
	end
	if now >= nextClock then
		nextClock = now + 0.25
		local stamp = DateTime.now()
		-- the lower the sanity, the more often the camcorder shows things that aren't true
		local insanity = camera:GetAttribute("VHSSanity") or 0
		if insanity > 0.6 and rng:NextNumber() < (insanity - 0.6) * 0.05 then
			recWrongUntil = now + 0.35
		end
		if insanity > 0.45 and rng:NextNumber() < (insanity - 0.45) * 0.08 then
			setText(clockLabel, if rng:NextNumber() < 0.5 then "A 3:33" else "-- --:--")
			setText(dateLabel, if rng:NextNumber() < 0.5 then "JAN. 1 1970" else "??? ?? ????")
		else
			setText(clockLabel, stamp:FormatLocalTime("A h:mm", "en-us"))
			setText(dateLabel, string.upper(stamp:FormatLocalTime("MMM. D YYYY", "en-us")))
		end
		local skip = camera:GetAttribute("VHSTimeSkip")
		if skip and skip ~= lastSkip then
			lastSkip = skip
			startTime -= rng:NextNumber(1500, 4000) -- time skips: the tape lost minutes
		end
		local elapsed = math.floor(now - startTime)
		setText(timecodeLabel, string.format("%d:%02d:%02d", elapsed // 3600, (elapsed // 60) % 60, elapsed % 60))
	end
end)
