-- Sprinting with stamina, for every device.
--   Keyboard: hold Left Shift.   Gamepad: click the left stick to toggle.
--   Touch screens: hold the RUN button above the jump button to sprint while held, or tap it
--   to toggle running on/off (the LIGHT button beside it is FlashlightController's).
-- Sprinting drains a stamina bar; run it dry and you have to catch your breath before you can
-- sprint again. Replaces the old SprintPC / MobileSprint scripts (they're disabled).
-- Speeds and stamina: ReplicatedStorage.Level0.Config.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local level0 = ReplicatedStorage:WaitForChild("Level0")
local Config = require(level0:WaitForChild("Config"))
local TouchLayout = require(level0:WaitForChild("TouchLayout"))

local FONT = Font.new("rbxasset://fonts/families/Inconsolata.json", Enum.FontWeight.Bold)
local OSD = Color3.fromRGB(242, 242, 232)
local TIRED = Color3.fromRGB(235, 64, 52)
local ACTIVE = Color3.fromRGB(255, 206, 120)

local stamina = 1
local exhausted = false
local holding = false -- keyboard
local toggled = false -- touch button tap / gamepad
local touchHeld = false -- touch button held down
local sprinting = false
local humanoid = nil
local barAlpha = 0

local breath = level0:WaitForChild("Sounds"):WaitForChild("OutOfBreath"):Clone()
breath.Parent = SoundService

local function onCharacter(character)
	humanoid = character:WaitForChild("Humanoid", 10)
	stamina, exhausted, toggled, sprinting, touchHeld = 1, false, false, false, false
	if humanoid then
		humanoid.WalkSpeed = Config.WalkSpeed
	end
end
player.CharacterAdded:Connect(onCharacter)
if player.Character then
	task.spawn(onCharacter, player.Character)
end

----------------------------------------------------------------------
-- Input
----------------------------------------------------------------------

ContextActionService:BindAction("Level0Sprint", function(_, state)
	if state == Enum.UserInputState.Begin then
		holding = true
	elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
		holding = false
	end
	return Enum.ContextActionResult.Pass
end, false, Enum.KeyCode.LeftShift, Enum.KeyCode.RightShift)

UserInputService.InputBegan:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.ButtonL3 and not exhausted then
		toggled = not toggled
	end
end)

----------------------------------------------------------------------
-- HUD: a thin stamina bar for everyone, plus the RUN button on touch screens
----------------------------------------------------------------------

local gui = Instance.new("ScreenGui")
gui.Name = "SprintHUD"
gui.ResetOnSpawn = false
gui.DisplayOrder = 4
gui.Parent = playerGui

local function rounded(parent, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = radius or UDim.new(0.5, 0)
	c.Parent = parent
end

local bar = Instance.new("Frame")
bar.Name = "Stamina"
bar.AnchorPoint = Vector2.new(0.5, 1)
bar.Position = UDim2.new(0.5, 0, 1, -26)
bar.Size = UDim2.fromOffset(180, 4)
bar.BackgroundColor3 = Color3.new(0, 0, 0)
bar.BorderSizePixel = 0
bar.Parent = gui
rounded(bar)
local barFill = Instance.new("Frame")
barFill.BorderSizePixel = 0
barFill.BackgroundColor3 = OSD
barFill.Size = UDim2.fromScale(1, 1)
barFill.Parent = bar
rounded(barFill)

local recovery = Instance.new("TextLabel")
recovery.Name = "Recovery"
recovery.AnchorPoint = Vector2.new(0.5, 1)
recovery.Position = UDim2.fromScale(0.5, 0) - UDim2.fromOffset(0, 3)
recovery.Size = UDim2.fromOffset(160, 18)
recovery.BackgroundTransparency = 1
recovery.FontFace = FONT
recovery.TextSize = 15
recovery.TextColor3 = OSD
recovery.TextStrokeTransparency = 0.35
recovery.Text = "CATCH YOUR BREATH"
recovery.Visible = false
recovery.Parent = bar

local button = Instance.new("TextButton")
button.Name = "RunButton"
button.AnchorPoint = Vector2.new(0.5, 0.5)
button.AutoButtonColor = false
button.BackgroundColor3 = Color3.new(0, 0, 0)
button.BackgroundTransparency = 0.45
button.Text = ""
button.Visible = false
button.Parent = gui
rounded(button)
local ring = Instance.new("UIStroke")
ring.Thickness = 2
ring.Color = OSD
ring.Transparency = 0.35
ring.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
ring.Parent = button
local label = Instance.new("TextLabel")
label.BackgroundTransparency = 1
label.FontFace = FONT
label.Text = "RUN"
label.TextScaled = true
label.TextColor3 = OSD
label.AnchorPoint = Vector2.new(0.5, 0.5)
label.Position = UDim2.fromScale(0.5, 0.42)
label.Size = UDim2.fromScale(0.66, 0.3)
label.Parent = button
local buttonBar = Instance.new("Frame")
buttonBar.AnchorPoint = Vector2.new(0.5, 0.5)
buttonBar.Position = UDim2.fromScale(0.5, 0.7)
buttonBar.Size = UDim2.fromScale(0.56, 0.07)
buttonBar.BackgroundColor3 = OSD
buttonBar.BackgroundTransparency = 0.75
buttonBar.BorderSizePixel = 0
buttonBar.Parent = button
rounded(buttonBar)
local buttonFill = Instance.new("Frame")
buttonFill.BorderSizePixel = 0
buttonFill.BackgroundColor3 = OSD
buttonFill.Size = UDim2.fromScale(1, 1)
buttonFill.Parent = buttonBar
rounded(buttonFill)

-- Hold to run while held; a quick tap toggles running on/off instead.
button.InputBegan:Connect(function(input)
	if input.UserInputType ~= Enum.UserInputType.Touch and input.UserInputType ~= Enum.UserInputType.MouseButton1 then
		return
	end
	local pressedAt = os.clock()
	touchHeld = true
	local connection
	connection = input:GetPropertyChangedSignal("UserInputState"):Connect(function()
		local state = input.UserInputState
		if state ~= Enum.UserInputState.End and state ~= Enum.UserInputState.Cancel then
			return
		end
		connection:Disconnect()
		touchHeld = false
		if os.clock() - pressedAt < 0.25 then
			if not exhausted then
				toggled = not toggled
			end
		else
			toggled = false -- it was a hold: stop when you let go
		end
	end)
end)

-- Sits right above the default jump button (see ReplicatedStorage.Level0.TouchLayout).
local lastViewport = Vector2.zero
local function layout()
	local viewport = workspace.CurrentCamera.ViewportSize
	if viewport == lastViewport then
		return
	end
	lastViewport = viewport
	local position, size = TouchLayout.slot(1)
	button.Position = position
	button.Size = size
end

----------------------------------------------------------------------
-- Every frame
----------------------------------------------------------------------

RunService.RenderStepped:Connect(function(dt)
	local hum = humanoid
	if not hum or not hum.Parent or hum.Health <= 0 then
		button.Visible = false
		bar.Visible = false
		return
	end

	local moving = hum.MoveDirection.Magnitude > 0.1
	sprinting = (holding or toggled or touchHeld) and moving and not exhausted
	if sprinting then
		stamina -= dt / Config.StaminaSeconds
		if stamina <= 0 then
			stamina = 0
			exhausted = true
			toggled = false
			sprinting = false
			breath:Play()
		end
	else
		local rate = (if moving then 1 else 2) / Config.StaminaRefill
		stamina = math.min(1, stamina + dt * rate)
		if exhausted and stamina >= Config.StaminaResume then
			exhausted = false
		end
	end
	local speed = if sprinting then Config.SprintSpeed else Config.WalkSpeed
	if hum.WalkSpeed ~= speed then
		hum.WalkSpeed = speed
	end

	-- stamina bar: shows while it isn't full
	local show = stamina < 0.995 or sprinting
	barAlpha += ((if show then 1 else 0) - barAlpha) * math.min(1, dt * (if show then 8 else 2))
	bar.Visible = barAlpha > 0.02
	bar.BackgroundTransparency = 1 - 0.5 * barAlpha
	barFill.BackgroundTransparency = 1 - 0.85 * barAlpha
	barFill.Size = UDim2.fromScale(stamina, 1)
	local meterColor = if exhausted then TIRED else ACTIVE:Lerp(OSD, math.clamp(stamina / 0.3, 0, 1))
	barFill.BackgroundColor3 = meterColor
	recovery.Visible = exhausted

	button.Visible = UserInputService.TouchEnabled
	if button.Visible then
		layout()
		buttonFill.Size = UDim2.fromScale(stamina, 1)
		buttonFill.BackgroundColor3 = meterColor
		local engaged = toggled or touchHeld
		label.Text = if exhausted then "- -" elseif engaged then "RUN >>" else "RUN"
		label.TextColor3 = if exhausted then TIRED elseif engaged then ACTIVE else OSD
		ring.Color = if engaged then ACTIVE else OSD
		button.BackgroundTransparency = if engaged then 0.25 else 0.45
	end
end)
