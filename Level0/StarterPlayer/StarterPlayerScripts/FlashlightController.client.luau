-- Flashlight (client)
--   Keyboard: F.   Gamepad: Y.   Touch screens: the LIGHT button beside RUN.
-- Your own beam follows the camera, so it points wherever you look (up and down too); everyone
-- else sees the light in your character's head (ServerScriptService.FlashlightService).
-- The beam stutters when the monster is close, or when something wants it to
-- (camera attribute "FlashlightFlicker" = os.clock() time to flicker until).
-- Replaces the old MainPcFlashlight script and Flashlight button (both disabled, kept).

local ContextActionService = game:GetService("ContextActionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local level0 = ReplicatedStorage:WaitForChild("Level0")
local remote = level0:WaitForChild("Remotes"):WaitForChild("Flashlight")
local TouchLayout = require(level0:WaitForChild("TouchLayout"))
local clickTemplate = level0:WaitForChild("Sounds"):FindFirstChild("FlashlightClick")

local FONT = Font.new("rbxasset://fonts/families/Inconsolata.json", Enum.FontWeight.Bold)
local OSD = Color3.fromRGB(242, 242, 232)
local ACTIVE = Color3.fromRGB(255, 206, 120)
local BRIGHTNESS = 1.9

local rng = Random.new()
local on = false
local humanoid = nil
local headLight = nil

----------------------------------------------------------------------
-- The beam you see (aimed by the camera)
----------------------------------------------------------------------

local folder = Instance.new("Folder")
folder.Name = "LocalFlashlight"
folder.Parent = workspace
local carrier = Instance.new("Part")
carrier.Name = "Beam"
carrier.Anchored = true
carrier.CanCollide = false
carrier.CanQuery = false
carrier.CanTouch = false
carrier.CastShadow = false
carrier.Transparency = 1
carrier.Size = Vector3.new(0.2, 0.2, 0.2)
carrier.Parent = folder
local beam = Instance.new("SpotLight")
beam.Face = Enum.NormalId.Front
beam.Range = 40
beam.Angle = 50
beam.Brightness = BRIGHTNESS
beam.Shadows = true
beam.Color = Color3.fromRGB(255, 244, 222)
beam.Enabled = false
beam.Parent = carrier

-- The beam starts a little in front of your face: any closer and your own head blocks it as soon
-- as shadows are on. Right up against a wall it pulls back so it can't shine through, and if that
-- leaves it inside your body it drops its shadows rather than going dark.
local BEAM_REACH = 1.7
local aimParams = RaycastParams.new()
aimParams.FilterType = Enum.RaycastFilterType.Exclude
aimParams.RespectCanCollide = true
aimParams.FilterDescendantsInstances = { folder }

local bodyParams = OverlapParams.new()
bodyParams.FilterType = Enum.RaycastFilterType.Include
bodyParams.RespectCanCollide = false

local function insideBody(point)
	return #workspace:GetPartBoundsInRadius(point, 0.15, bodyParams) > 0
end

----------------------------------------------------------------------
-- Touch button
----------------------------------------------------------------------

local gui = Instance.new("ScreenGui")
gui.Name = "FlashlightHUD"
gui.ResetOnSpawn = false
gui.DisplayOrder = 4
gui.Parent = playerGui

local button = Instance.new("TextButton")
button.Name = "LightButton"
button.AnchorPoint = Vector2.new(0.5, 0.5)
button.AutoButtonColor = false
button.BackgroundColor3 = Color3.new(0, 0, 0)
button.BackgroundTransparency = 0.45
button.Text = ""
button.Visible = false
button.Parent = gui
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0.5, 0)
corner.Parent = button
local ring = Instance.new("UIStroke")
ring.Thickness = 2
ring.Color = OSD
ring.Transparency = 0.35
ring.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
ring.Parent = button
local label = Instance.new("TextLabel")
label.BackgroundTransparency = 1
label.FontFace = FONT
label.Text = "LIGHT"
label.TextScaled = true
label.TextColor3 = OSD
label.AnchorPoint = Vector2.new(0.5, 0.5)
label.Position = UDim2.fromScale(0.5, 0.42)
label.Size = UDim2.fromScale(0.7, 0.28)
label.Parent = button
local stateLabel = Instance.new("TextLabel")
stateLabel.BackgroundTransparency = 1
stateLabel.FontFace = FONT
stateLabel.Text = "OFF"
stateLabel.TextScaled = true
stateLabel.TextColor3 = OSD
stateLabel.TextTransparency = 0.35
stateLabel.AnchorPoint = Vector2.new(0.5, 0.5)
stateLabel.Position = UDim2.fromScale(0.5, 0.7)
stateLabel.Size = UDim2.fromScale(0.42, 0.2)
stateLabel.Parent = button

local function updateButton()
	label.TextColor3 = if on then ACTIVE else OSD
	ring.Color = if on then ACTIVE else OSD
	stateLabel.Text = if on then "ON" else "OFF"
	stateLabel.TextColor3 = if on then ACTIVE else OSD
	button.BackgroundTransparency = if on then 0.25 else 0.45
end

----------------------------------------------------------------------
-- Switching
----------------------------------------------------------------------

local function click()
	if clickTemplate then
		local s = clickTemplate:Clone()
		s.Parent = SoundService
		s:Play()
		Debris:AddItem(s, 2)
	end
end

local function alive()
	return humanoid ~= nil and humanoid.Parent ~= nil and humanoid.Health > 0
end

local function setOn(value)
	if value and (not alive() or (player.Character:GetAttribute("FlashlightCutUntil") or 0) > workspace:GetServerTimeNow()) then
		value = false
	end
	if on == value then
		return
	end
	on = value
	beam.Enabled = on
	click()
	remote:FireServer(on)
	updateButton()
end

local function hideHeadLight()
	-- everyone else sees the head light; you see the camera beam instead
	if headLight and headLight.Enabled then
		headLight.Enabled = false
	end
end

local cutSignal
local function onCharacter(character)
	if cutSignal then cutSignal:Disconnect() end
	cutSignal = character:GetAttributeChangedSignal("FlashlightCutUntil"):Connect(function()
		if (character:GetAttribute("FlashlightCutUntil") or 0) > workspace:GetServerTimeNow() then
			setOn(false)
		end
	end)
	aimParams.FilterDescendantsInstances = { folder, character }
	bodyParams.FilterDescendantsInstances = { character }
	on = false
	beam.Enabled = false
	updateButton()
	humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid then
		humanoid.Died:Connect(function()
			on = false
			beam.Enabled = false
			updateButton()
		end)
	end
	local head = character:WaitForChild("Head", 10)
	headLight = head and head:WaitForChild("Flashlight", 10)
	if headLight then
		hideHeadLight()
		headLight:GetPropertyChangedSignal("Enabled"):Connect(hideHeadLight)
	end
end
player.CharacterAdded:Connect(onCharacter)
if player.Character then
	task.spawn(onCharacter, player.Character)
end

ContextActionService:BindAction("Level0Flashlight", function(_, state)
	if state == Enum.UserInputState.Begin then
		setOn(not on)
	end
	return Enum.ContextActionResult.Sink
end, false, Enum.KeyCode.F, Enum.KeyCode.ButtonY)

button.Activated:Connect(function()
	setOn(not on)
end)

----------------------------------------------------------------------
-- Every frame
----------------------------------------------------------------------

local lastViewport = Vector2.zero
RunService:BindToRenderStep("Level0Flashlight", Enum.RenderPriority.Camera.Value + 6, function()
	local camera = workspace.CurrentCamera
	local aim = camera.CFrame
	local reach = BEAM_REACH
	if on then
		local hit = workspace:Raycast(aim.Position, aim.LookVector * (BEAM_REACH + 0.3), aimParams)
		if hit then
			reach = math.max(hit.Distance - 0.3, 0.1)
		end
	end
	carrier.CFrame = aim * CFrame.new(0.35, -0.45, -reach)
	if on then
		local shadows = not insideBody(carrier.Position)
		if beam.Shadows ~= shadows then
			beam.Shadows = shadows
		end
	end

	-- stutters when the monster is near (or a hallucination wants it to)
	local interference = camera:GetAttribute("VHSInterference") or 0
	local forced = (camera:GetAttribute("FlashlightFlicker") or 0) > os.clock()
	local level = 1
	if forced or interference > 0.45 then
		if player:GetAttribute("ReducedEffects") then
			level = 0.7 -- Reduced Effects: a steady dip instead of a strobe
		else
			local chance = if forced then 0.45 else (interference - 0.45) * 0.6
			if rng:NextNumber() < chance then
				level = rng:NextNumber(0, 0.25)
			end
		end
	end
	beam.Brightness = BRIGHTNESS * level

	local touch = UserInputService.TouchEnabled
	button.Visible = touch and alive()
	if button.Visible and camera.ViewportSize ~= lastViewport then
		lastViewport = camera.ViewportSize
		local position, size = TouchLayout.slot(2)
		button.Position = position
		button.Size = size
	end
end)
