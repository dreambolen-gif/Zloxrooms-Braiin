-- Keeps the lobby's cinematic effects affordable. Light shafts and dust scale with the device's
-- graphics level and switch off with distance. FX: LOW on the Facility Archive turns them off.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local SHAFT_RANGE, DUST_RANGE = 95, 55

local gameSettings = UserSettings():GetService("UserGameSettings")
local bloom = Lighting:FindFirstChild("Bloom")
local baseBloom = bloom and bloom.Intensity

local function tier()
	if player:GetAttribute("LobbyReducedFX") then
		return "off"
	end
	local level = gameSettings.SavedQualityLevel.Value -- 0 means Automatic
	local touchOnly = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	if (level > 0 and level <= 3) then
		return "off"
	elseif touchOnly or (level > 0 and level <= 6) then
		return "medium"
	end
	return "full"
end

local shadowLights = {}
local function collectShadows()
	table.clear(shadowLights)
	for _, name in { "Site0Lobby", "ObservationRoom" } do
		local area = workspace:FindFirstChild(name)
		if area then
			for _, d in area:GetDescendants() do
				if d:IsA("SpotLight") and d.Shadows and d.Name == "FixtureLight" then
					table.insert(shadowLights, d)
				end
			end
		end
	end
end

local applied = nil
local function applyTier(now)
	if now == applied then
		return
	end
	applied = now
	-- on low settings only the main window and vent lights keep their shadows
	for _, light in shadowLights do
		if light.Parent then
			light.Shadows = now == "full"
		end
	end
	if bloom then
		bloom.Intensity = if now == "off" then baseBloom * 0.5 else baseBloom
	end
	for _, gui in player:WaitForChild("PlayerGui"):GetChildren() do
		if gui:IsA("SurfaceGui") and string.sub(gui.Name, 1, 9) == "Terminal_" then
			local crt = gui:FindFirstChild("Root") and gui.Root:FindFirstChild("CRT")
			if crt then
				crt.Visible = now ~= "off"
			end
		end
	end
end

-- A soft screen-edge vignette. It scales with any screen and hides while using a computer.
local vignette = Instance.new("ScreenGui")
vignette.Name = "LobbyVignette"
vignette.IgnoreGuiInset = true
vignette.ResetOnSpawn = false
vignette.DisplayOrder = -5
for _, spec in {
	{ 90, UDim2.fromScale(1, 0.3), UDim2.fromScale(0, 0) },
	{ 270, UDim2.fromScale(1, 0.3), UDim2.fromScale(0, 0.7) },
	{ 0, UDim2.fromScale(0.24, 1), UDim2.fromScale(0, 0) },
	{ 180, UDim2.fromScale(0.24, 1), UDim2.fromScale(0.76, 0) },
} do
	local edge = Instance.new("Frame")
	edge.BorderSizePixel = 0
	edge.BackgroundColor3 = Color3.new(0, 0, 0)
	edge.Size, edge.Position = spec[2], spec[3]
	edge.Active = false
	edge.Parent = vignette
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = spec[1]
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.66),
		NumberSequenceKeypoint.new(0.35, 0.84),
		NumberSequenceKeypoint.new(0.7, 0.96),
		NumberSequenceKeypoint.new(1, 1),
	})
	gradient.Parent = edge
end
vignette.Parent = player:WaitForChild("PlayerGui")

local function update()
	local now = tier()
	applyTier(now)
	local controls = player.PlayerGui:FindFirstChild("TerminalControls")
	vignette.Enabled = not (controls and controls.Enabled)
	local eye = workspace.CurrentCamera.CFrame.Position
	for _, shaft in CollectionService:GetTagged("LobbyShaft") do
		local on = now ~= "off" and (shaft.Position - eye).Magnitude < SHAFT_RANGE
		if shaft:GetAttribute("On") ~= on then
			shaft:SetAttribute("On", on)
			local index = 0
			for _, beam in shaft:GetChildren() do
				if beam:IsA("Beam") then
					index += 1
					-- medium keeps every other layer, so the shaft stays but costs half
					beam.Enabled = on and (now == "full" or index % 2 == 1)
				end
			end
		end
	end
	for _, box in CollectionService:GetTagged("LobbyDust") do
		local emitter = box:FindFirstChildOfClass("ParticleEmitter")
		if emitter then
			emitter.Enabled = now == "full" and (box.Position - eye).Magnitude < DUST_RANGE
		end
	end
end

task.wait(2) -- the place has finished choosing hall or room mode
collectShadows()
-- haze starts already settled in the air instead of slowly building up
if tier() == "full" then
	for _, box in CollectionService:GetTagged("LobbyDust") do
		local emitter = box:FindFirstChildOfClass("ParticleEmitter")
		local count = emitter and emitter:GetAttribute("PreWarm")
		if count then
			emitter:Emit(count)
		end
	end
end
player:GetAttributeChangedSignal("LobbyReducedFX"):Connect(function()
	for _, shaft in CollectionService:GetTagged("LobbyShaft") do
		shaft:SetAttribute("On", nil)
	end
	update()
end)
while true do
	update()
	task.wait(0.6)
end
