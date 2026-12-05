-- Free the mouse from the first-person lock: press M, then press M or click the button to lock it again.
-- The button uses Modal, Roblox's own way of releasing the first-person cursor. The render step
-- runs after the camera so nothing grabs the mouse back while it's free.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local STEP = "Level0MouseUnlock"
local PAPER = Color3.fromRGB(232, 222, 170)
local INK = Color3.fromRGB(16, 15, 11)

local gui = Instance.new("ScreenGui")
gui.Name = "Level0MouseUnlock"
gui.ResetOnSpawn = false
gui.DisplayOrder = 60
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local button = Instance.new("TextButton")
button.Name = "LockButton"
button.AnchorPoint = Vector2.new(0.5, 0)
button.Position = UDim2.new(0.5, 0, 0, 8)
button.Size = UDim2.fromOffset(344, 34)
button.BackgroundColor3 = INK
button.BackgroundTransparency = 0.12
button.BorderSizePixel = 0
button.AutoButtonColor = true
button.Font = Enum.Font.Code
button.TextSize = 15
button.TextColor3 = PAPER
button.Text = "MOUSE FREE - click or press M to lock"
button.Visible = false
button.Modal = true
button.Parent = gui

local stroke = Instance.new("UIStroke")
stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
stroke.Color = PAPER
stroke.Transparency = 0.45
stroke.Parent = button

local hint = Instance.new("TextLabel")
hint.Name = "Hint"
hint.AnchorPoint = Vector2.new(0.5, 0)
hint.Position = UDim2.new(0.5, 0, 0, 8)
hint.Size = UDim2.fromOffset(150, 24)
hint.BackgroundColor3 = INK
hint.BackgroundTransparency = 0.35
hint.BorderSizePixel = 0
hint.Font = Enum.Font.Code
hint.TextSize = 14
hint.TextColor3 = PAPER
hint.Text = "[M] free mouse"
hint.Visible = UserInputService.MouseEnabled
hint.Parent = gui

gui.Parent = player:WaitForChild("PlayerGui")

local free = false
local iconBefore = UserInputService.MouseIconEnabled

local function hideHint()
	if hint.Visible then
		hint.Visible = false
	end
end

local function setFree(wanted)
	if wanted == free then
		return
	end
	free = wanted
	hideHint()
	button.Visible = free
	if free then
		iconBefore = UserInputService.MouseIconEnabled
		RunService:BindToRenderStep(STEP, Enum.RenderPriority.Camera.Value + 20, function()
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
			UserInputService.MouseIconEnabled = true
		end)
	else
		RunService:UnbindFromRenderStep(STEP)
		UserInputService.MouseIconEnabled = iconBefore
		local camera = workspace.CurrentCamera
		if camera and camera.CameraType == Enum.CameraType.Custom then
			UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		end
	end
end

button.Activated:Connect(function()
	setFree(false)
end)

UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and input.KeyCode == Enum.KeyCode.M then
		setFree(not free)
	end
end)

-- the hint shows briefly, then gets out of the way
task.delay(9, function()
	if hint.Visible then
		local fade = TweenService:Create(hint, TweenInfo.new(1.2), { TextTransparency = 1, BackgroundTransparency = 1 })
		fade.Completed:Once(hideHint)
		fade:Play()
	end
end)
