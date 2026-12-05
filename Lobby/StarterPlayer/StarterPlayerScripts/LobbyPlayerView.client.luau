-- How the facility feels to walk through: a first-person body camera with weight, a quiet instrument
-- HUD, and interaction prompts in the facility's own style. Visual only; no gameplay lives here.
-- M frees the cursor for on-screen buttons.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Lobby = ReplicatedStorage:WaitForChild("Lobby")
local UI = require(Lobby:WaitForChild("UI"))
local C = UI.C
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local camera = workspace.CurrentCamera
local BASE_FOV = 76

player.CameraMode = Enum.CameraMode.LockFirstPerson

----------------------------------------------------------------------
-- Instrument HUD
----------------------------------------------------------------------

local hud = Instance.new("ScreenGui")
hud.Name = "LobbyInstrument"
hud.IgnoreGuiInset = true
hud.ResetOnSpawn = false
hud.DisplayOrder = 4
hud.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
local scale = Instance.new("UIScale")
scale.Parent = hud

local function line(parent, size, position, anchor)
	return UI.frame(parent, { Size = size, Position = position, AnchorPoint = anchor or Vector2.zero, BackgroundColor3 = C.text, BackgroundTransparency = 0.62, Active = false })
end

local frame = Instance.new("Frame")
frame.BackgroundTransparency = 1
frame.Size = UDim2.new(1, -44, 1, -44)
frame.Position = UDim2.fromOffset(22, 22)
frame.Active = false
frame.Parent = hud
for _, c in { { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 } } do
	local at = UDim2.fromScale(c[1], c[2])
	line(frame, UDim2.fromOffset(30, 1), at, Vector2.new(c[1], c[2]))
	line(frame, UDim2.fromOffset(1, 30), at, Vector2.new(c[1], c[2]))
end
local dot = UI.frame(hud, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(3, 3), BackgroundColor3 = C.white, BackgroundTransparency = 0.35, Active = false })
UI.corner(dot, 2)

local function readout(text, position, anchor, align, color, size, font)
	return UI.label(frame, text, { Position = position, AnchorPoint = anchor, Size = UDim2.fromOffset(340, 18), TextSize = size or 14, TextXAlignment = align, TextColor3 = color or C.dim, FontFace = font or UI.Mono, TextTransparency = 0.08 })
end
local LEFT, RIGHT = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right
local zoneLabel = readout("", UDim2.new(0, 14, 1, -62), Vector2.zero, LEFT, C.white, 16, UI.MonoBold)
readout("SITE-0  /  SUBLEVEL 4", UDim2.new(0, 14, 1, -43), Vector2.zero, LEFT)
readout(string.upper(player.DisplayName) .. "  /  FIELD RESEARCHER", UDim2.new(0, 14, 1, -26), Vector2.zero, LEFT)
local clockLabel = readout("", UDim2.new(1, -14, 1, -45), Vector2.new(1, 0), RIGHT, C.white, 16, UI.MonoBold)
local cursorLabel = readout("[M] CURSOR", UDim2.new(1, -14, 1, -26), Vector2.new(1, 0), RIGHT)
cursorLabel.Visible = UserInputService.MouseEnabled
hud.Parent = playerGui

local function rescale()
	scale.Scale = math.clamp(camera.ViewportSize.Y / 760, 0.72, 1.25)
end
rescale()
camera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)

local function zoneAt(p)
	if not workspace:FindFirstChild("Site0Lobby") then
		return "OBSERVATION ROOM"
	elseif p.X < -33 then
		return "RECORDS ARCHIVE"
	elseif p.Z > 27 then
		return "ARRIVALS"
	end
	return "DISPATCH HALL"
end

----------------------------------------------------------------------
-- Free cursor
----------------------------------------------------------------------

local cursorFree = false
local modal = Instance.new("TextButton")
modal.Name = "CursorRelease"
modal.BackgroundTransparency = 1
modal.Text = ""
modal.Size = UDim2.fromOffset(1, 1)
modal.Modal = true
modal.Visible = false
modal.Parent = hud

local function setCursor(free)
	cursorFree = free
	modal.Visible = free
	cursorLabel.Text = if free then "[M] LOCK VIEW" else "[M] CURSOR"
	cursorLabel.TextColor3 = if free then C.amber else C.dim
	if free then
		RunService:BindToRenderStep("LobbyCursor", Enum.RenderPriority.Camera.Value + 20, function()
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
			UserInputService.MouseIconEnabled = true
		end)
	else
		RunService:UnbindFromRenderStep("LobbyCursor")
		if camera.CameraType == Enum.CameraType.Custom then
			UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		end
	end
end
UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and input.KeyCode == Enum.KeyCode.M then
		setCursor(not cursorFree)
	end
end)

----------------------------------------------------------------------
-- Camera with weight
----------------------------------------------------------------------

local clean, phase, stride, lean = nil, 0, 0, 0
local lastLook = nil
RunService:BindToRenderStep("LobbyViewUndo", Enum.RenderPriority.First.Value, function()
	if clean and camera.CameraType == Enum.CameraType.Custom then
		camera.CFrame = clean
	end
	clean = nil
end)
RunService:BindToRenderStep("LobbyViewMotion", Enum.RenderPriority.Camera.Value + 6, function(dt)
	local custom = camera.CameraType == Enum.CameraType.Custom and not playerGui:FindFirstChild("SiteIntro")
	hud.Enabled = custom
	if not custom then
		lastLook = nil
		return
	end
	camera.FieldOfView += (BASE_FOV - camera.FieldOfView) * math.min(1, dt * 5)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or player:GetAttribute("LobbyReducedFX") then
		return
	end
	local speed = (root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude
	local grounded = humanoid.FloorMaterial ~= Enum.Material.Air
	stride += ((if grounded then math.clamp(speed / 16, 0, 1.2) else 0) - stride) * math.min(1, dt * 7)
	phase += dt * 8.6 * math.max(stride, 0.05)
	local look = camera.CFrame.LookVector
	local turn = 0
	if lastLook and dt > 0 then
		turn = lastLook:Cross(look).Y / dt
	end
	lastLook = look
	lean += (math.clamp(-turn * 0.42, -1.1, 1.1) - lean) * math.min(1, dt * 6)
	local t = os.clock()
	local bob = math.sin(phase * 2) * 0.045 * stride + math.sin(t * 1.15) * 0.012
	local sway = math.cos(phase) * 0.03 * stride
	local roll = math.cos(phase) * 0.16 * stride + lean
	local pitch = math.sin(phase * 2) * 0.1 * stride + math.sin(t * 0.8) * 0.04
	clean = camera.CFrame
	camera.CFrame = clean * CFrame.new(sway, bob, 0) * CFrame.Angles(math.rad(pitch), 0, math.rad(roll))
end)

local lastText = 0
RunService.Heartbeat:Connect(function()
	local now = os.clock()
	if now - lastText > 0.25 then
		lastText = now
		clockLabel.Text = UI.clock()
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root then
			zoneLabel.Text = zoneAt(root.Position)
		end
	end
end)

----------------------------------------------------------------------
-- Facility-style interaction prompts
----------------------------------------------------------------------

local function restyle(prompt)
	if prompt:IsA("ProximityPrompt") then
		prompt.Style = Enum.ProximityPromptStyle.Custom
	end
end
for _, d in workspace:GetDescendants() do
	restyle(d)
end
workspace.DescendantAdded:Connect(restyle)

local function keyText(prompt, inputType)
	if inputType == Enum.ProximityPromptInputType.Touch then
		return "TAP"
	elseif inputType == Enum.ProximityPromptInputType.Gamepad then
		return (prompt.GamepadKeyCode.Name:gsub("Button", ""))
	end
	return prompt.KeyboardKeyCode.Name
end

ProximityPromptService.PromptShown:Connect(function(prompt, inputType)
	if prompt.Style ~= Enum.ProximityPromptStyle.Custom then
		return
	end
	local old = hud:FindFirstChild("FacilityPrompt")
	if old then
		old:Destroy()
	end
	-- a steady readout just under the view centre, like an instrument, not a label floating in the room
	local board = UI.frame(hud, { Name = "FacilityPrompt", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.6, 0), Size = UDim2.fromOffset(290, 58), BackgroundColor3 = C.bg, BackgroundTransparency = 0.12 })
	local panel = board
	UI.stroke(panel, C.line, 1)
	local key = UI.label(panel, keyText(prompt, inputType), { Position = UDim2.fromOffset(8, 9), Size = UDim2.fromOffset(40, 36), FontFace = UI.MonoBold, TextSize = 19, TextColor3 = C.bg, TextXAlignment = Enum.TextXAlignment.Center, BackgroundTransparency = 0, BackgroundColor3 = C.text })
	key.TextScaled = #key.Text > 3
	UI.label(panel, string.upper(prompt.ObjectText), { Position = UDim2.fromOffset(58, 7), Size = UDim2.new(1, -66, 0, 16), TextSize = 13, TextColor3 = C.dim, TextTruncate = Enum.TextTruncate.AtEnd })
	UI.label(panel, string.upper(prompt.ActionText), { Position = UDim2.fromOffset(58, 23), Size = UDim2.new(1, -66, 0, 24), FontFace = UI.MonoBold, TextSize = 19, TextColor3 = C.white, TextTruncate = Enum.TextTruncate.AtEnd })
	local track = UI.frame(panel, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 3), BackgroundColor3 = C.bg3 })
	local fill = UI.frame(track, { Size = UDim2.fromScale(0, 1), BackgroundColor3 = C.amber })
	local connections = {}
	if prompt.ClickablePrompt then
		local hit = Instance.new("TextButton")
		hit.BackgroundTransparency = 1
		hit.Text = ""
		hit.Size = UDim2.fromScale(1, 1)
		hit.Parent = panel
		table.insert(connections, hit.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
				prompt:InputHoldBegin()
			end
		end))
		table.insert(connections, hit.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
				prompt:InputHoldEnd()
			end
		end))
	end
	table.insert(connections, prompt.PromptButtonHoldBegan:Connect(function()
		TweenService:Create(fill, TweenInfo.new(prompt.HoldDuration, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(1, 1) }):Play()
	end))
	table.insert(connections, prompt.PromptButtonHoldEnded:Connect(function()
		TweenService:Create(fill, TweenInfo.new(0.12), { Size = UDim2.fromScale(0, 1) }):Play()
	end))
	prompt.PromptHidden:Once(function()
		for _, c in connections do
			c:Disconnect()
		end
		board:Destroy()
	end)
end)
