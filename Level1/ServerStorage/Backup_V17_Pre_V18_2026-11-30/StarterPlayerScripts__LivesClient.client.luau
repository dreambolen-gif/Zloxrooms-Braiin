-- Lives (client), Level 1. LivesService on the server owns the numbers; this only shows them,
-- the same way Level 0's Level0Client does: the LIVES meter (top right), "N LIVES LEFT" after a
-- respawn, spectating teammates when you're out (Q / E or the on-screen arrows), and the
-- "TAPE ENDED" screen when everyone is out.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local story = ReplicatedStorage:WaitForChild("Story")

local FONT = Font.new("rbxasset://fonts/families/Inconsolata.json", Enum.FontWeight.Bold)
local OSD = Color3.fromRGB(242, 242, 232)
local AMBER = Color3.fromRGB(255, 176, 64)
local RED = Color3.fromRGB(235, 44, 40)
local GAME_OVER_DELAY = 12 -- matches LivesService

local function serverNow()
	return workspace:GetServerTimeNow()
end

local humanoid = nil
player.CharacterAdded:Connect(function(character)
	humanoid = character:WaitForChild("Humanoid", 10)
end)
if player.Character then
	humanoid = player.Character:FindFirstChildOfClass("Humanoid")
end
local function alive()
	return humanoid ~= nil and humanoid.Parent ~= nil and humanoid.Health > 0
end

----------------------------------------------------------------------
-- Camcorder-style text (red/cyan colour bleed, as on Level 0)
----------------------------------------------------------------------

local OSD_LAYERS = {
	{ color = Color3.fromRGB(255, 50, 50), offset = 2, transparency = 0.55, z = 5 },
	{ color = Color3.fromRGB(50, 255, 255), offset = -2, transparency = 0.62, z = 5 },
	{ color = OSD, offset = 0, transparency = 0.05, z = 6 },
}

local function osdText(parent, anchor, position, size, alignment)
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = anchor
	holder.Position = position
	holder.Size = size
	holder.ZIndex = 5
	holder.Parent = parent
	local item = { holder = holder, layers = {}, main = nil, text = "" }
	for _, spec in OSD_LAYERS do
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
		table.insert(item.layers, { label = label, base = spec.transparency, main = spec.offset == 0 })
		if spec.offset == 0 then
			item.main = label
		end
	end
	return item
end

local function setOsd(item, text, color)
	if item.text ~= text then
		item.text = text
		for _, layer in item.layers do
			layer.label.Text = text
		end
	end
	if color and item.main.TextColor3 ~= color then
		item.main.TextColor3 = color
	end
end

local function osdAlpha(item, alpha)
	for _, layer in item.layers do
		layer.label.TextTransparency = 1 - (1 - layer.base) * alpha
		layer.label.TextStrokeTransparency = if layer.main then 1 - 0.2 * alpha else 1
	end
end

local function screen(name, order, enabled)
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = order
	gui.Enabled = enabled
	gui.Parent = playerGui
	return gui
end

----------------------------------------------------------------------
-- The LIVES meter
----------------------------------------------------------------------

local hud = screen("LivesHUD", 4, true)
local livesMeter = Instance.new("Frame")
livesMeter.Name = "LivesMeter"
livesMeter.BackgroundTransparency = 1
livesMeter.AnchorPoint = Vector2.new(1, 0)
livesMeter.Position = UDim2.new(1, -24, 0, 64)
livesMeter.Size = UDim2.fromOffset(250, 24)
livesMeter.Visible = false
livesMeter.Parent = hud
local livesLabel = osdText(livesMeter, Vector2.zero, UDim2.fromScale(0, 0), UDim2.fromScale(0.3, 1), Enum.TextXAlignment.Left)
setOsd(livesLabel, "LIVES")
local cellRow = Instance.new("Frame")
cellRow.BackgroundTransparency = 1
cellRow.Position = UDim2.fromScale(0.32, 0.22)
cellRow.Size = UDim2.fromScale(0.48, 0.56)
cellRow.ZIndex = 5
cellRow.Parent = livesMeter
local livesCount = osdText(livesMeter, Vector2.new(1, 0), UDim2.fromScale(1, 0), UDim2.fromScale(0.18, 1), Enum.TextXAlignment.Right)
local livesPopup = osdText(hud, Vector2.new(1, 0), UDim2.new(1, -24, 0, 92), UDim2.fromOffset(60, 24), Enum.TextXAlignment.Right)
osdAlpha(livesPopup, 0)

local cells = {}
local function buildCells(count)
	for _, cell in cells do
		cell.frame:Destroy()
	end
	table.clear(cells)
	for i = 1, count do
		local frame = Instance.new("Frame")
		frame.BorderSizePixel = 0
		frame.BackgroundColor3 = OSD
		frame.Position = UDim2.fromScale((i - 1) / count, 0)
		frame.Size = UDim2.new(1 / count, -3, 1, 0)
		frame.ZIndex = 6
		frame.Parent = cellRow
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 1
		stroke.Color = OSD
		stroke.Transparency = 0.45
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Parent = frame
		cells[i] = { frame = frame, stroke = stroke }
	end
end

local shownLives = nil
local livesPopupStart = nil
local livesFlashUntil = 0

local function updateLives(now)
	local maxLives = player:GetAttribute("MaxLives") or 8
	local lives = player:GetAttribute("Lives")
	if typeof(lives) ~= "number" then
		livesMeter.Visible = false
		return
	end
	livesMeter.Visible = true
	if #cells ~= maxLives then
		buildCells(maxLives)
	end
	if shownLives and lives ~= shownLives then
		livesPopupStart = now
		if lives < shownLives then
			livesFlashUntil = now + 1.4
			setOsd(livesPopup, tostring(lives - shownLives), RED)
		else
			setOsd(livesPopup, "+" .. tostring(lives - shownLives), Color3.fromRGB(190, 255, 200))
		end
	end
	shownLives = lives
	local color = if lives > 4 then OSD elseif lives > 2 then AMBER else RED
	local flashing = now < livesFlashUntil and (now * 8) % 1 < 0.5
	local blink = lives == 1 and (now % 1) > 0.6
	for i, cell in cells do
		local filled = i <= lives
		cell.frame.BackgroundColor3 = color
		cell.stroke.Color = color
		cell.frame.BackgroundTransparency = if filled and not blink then (if flashing then 0.6 else 0.08) else 1
	end
	setOsd(livesCount, "x" .. tostring(lives), color)
	setOsd(livesLabel, "LIVES", color)
	if livesPopupStart then
		local k = (now - livesPopupStart) / 1.8
		if k >= 1 then
			livesPopupStart = nil
			osdAlpha(livesPopup, 0)
		else
			osdAlpha(livesPopup, 1 - k * k)
			livesPopup.holder.Position = UDim2.new(1, -24, 0, 92 - 20 * k)
		end
	end
end

-- "N LIVES LEFT" when you come back.
local noticeTitle = osdText(hud, Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.3), UDim2.fromScale(0.5, 0.055), Enum.TextXAlignment.Center)
local noticeSub = osdText(hud, Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.36), UDim2.fromScale(0.6, 0.028), Enum.TextXAlignment.Center)
osdAlpha(noticeTitle, 0)
osdAlpha(noticeSub, 0)
local noticeToken = nil
local function notice(title, sub, hold)
	local token = {}
	noticeToken = token
	setOsd(noticeTitle, title)
	setOsd(noticeSub, sub or "")
	task.spawn(function()
		for k = 1, 10 do
			if noticeToken ~= token then
				return
			end
			osdAlpha(noticeTitle, k / 10)
			osdAlpha(noticeSub, k / 10)
			task.wait(0.03)
		end
		task.wait(hold or 3)
		for k = 1, 25 do
			if noticeToken ~= token then
				return
			end
			osdAlpha(noticeTitle, 1 - k / 25)
			osdAlpha(noticeSub, 1 - k / 25)
			task.wait(0.04)
		end
	end)
end

local spawnCount = 0
player.CharacterAdded:Connect(function()
	spawnCount += 1
	if spawnCount <= 1 then
		return
	end
	task.delay(1.6, function()
		local lives = player:GetAttribute("Lives")
		if typeof(lives) ~= "number" or lives <= 0 then
			return
		end
		if lives >= (player:GetAttribute("MaxLives") or 8) then
			return
		end
		if lives == 1 then
			notice("LAST LIFE", "don't let it catch you", 3)
		else
			notice(string.format("%d LIVES LEFT", lives), "the tape rewinds. it is still out there.", 3)
		end
	end)
end)

----------------------------------------------------------------------
-- Spectating (no lives left)
----------------------------------------------------------------------

local spectateGui = screen("LivesSpectate", 45, false)
local specTitle = osdText(spectateGui, Vector2.new(0.5, 0), UDim2.fromScale(0.5, 0.16), UDim2.fromScale(0.5, 0.05), Enum.TextXAlignment.Center)
setOsd(specTitle, "NO LIVES LEFT", RED)
local specName = osdText(spectateGui, Vector2.new(0.5, 1), UDim2.fromScale(0.5, 0.86), UDim2.fromScale(0.5, 0.04), Enum.TextXAlignment.Center)
local specHint = osdText(spectateGui, Vector2.new(0.5, 1), UDim2.fromScale(0.5, 0.9), UDim2.fromScale(0.5, 0.026), Enum.TextXAlignment.Center)
setOsd(specHint, "Q / E  switch tape")
local function arrowButton(text, x)
	local b = Instance.new("TextButton")
	b.AnchorPoint = Vector2.new(0.5, 1)
	b.Position = UDim2.fromScale(x, 0.865)
	b.Size = UDim2.fromOffset(56, 56)
	b.BackgroundColor3 = Color3.new(0, 0, 0)
	b.BackgroundTransparency = 0.45
	b.FontFace = FONT
	b.Text = text
	b.TextScaled = true
	b.TextColor3 = OSD
	b.ZIndex = 7
	b.Parent = spectateGui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = b
	local stroke = Instance.new("UIStroke")
	stroke.Color = OSD
	stroke.Transparency = 0.4
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = b
	return b
end
local prevButton = arrowButton("<", 0.22)
local nextButton = arrowButton(">", 0.78)

local spectateIndex = 1
local spectating = false
local savedCamera = nil

local function spectateTargets()
	local list = {}
	for _, p in Players:GetPlayers() do
		if p ~= player then
			local c = p.Character
			local h = c and c:FindFirstChildOfClass("Humanoid")
			if h and h.Health > 0 and c:FindFirstChild("HumanoidRootPart") then
				table.insert(list, { player = p, humanoid = h })
			end
		end
	end
	table.sort(list, function(a, b)
		return a.player.UserId < b.player.UserId
	end)
	return list
end

prevButton.Activated:Connect(function()
	spectateIndex -= 1
end)
nextButton.Activated:Connect(function()
	spectateIndex += 1
end)
UserInputService.InputBegan:Connect(function(input, processed)
	if processed or not spectating then
		return
	end
	if input.KeyCode == Enum.KeyCode.Q or input.KeyCode == Enum.KeyCode.ButtonL1 then
		spectateIndex -= 1
	elseif input.KeyCode == Enum.KeyCode.E or input.KeyCode == Enum.KeyCode.ButtonR1 then
		spectateIndex += 1
	end
end)

local function stopSpectating()
	if not spectating then
		return
	end
	spectating = false
	spectateGui.Enabled = false
	if savedCamera then
		player.CameraMode = savedCamera.mode
		player.CameraMinZoomDistance = savedCamera.min
		player.CameraMaxZoomDistance = savedCamera.max
		savedCamera = nil
	end
end

local function updateSpectate(camera)
	if not (player:GetAttribute("Spectating") == true and not alive()) then
		stopSpectating()
		return
	end
	if not spectating then
		spectating = true
		spectateGui.Enabled = true
		savedCamera = { mode = player.CameraMode, min = player.CameraMinZoomDistance, max = player.CameraMaxZoomDistance }
		player.CameraMode = Enum.CameraMode.Classic
		player.CameraMaxZoomDistance = 16
		player.CameraMinZoomDistance = 9
		if camera.CameraType == Enum.CameraType.Scriptable then
			camera.CameraType = Enum.CameraType.Custom
		end
	end
	local targets = spectateTargets()
	prevButton.Visible = #targets > 1
	nextButton.Visible = #targets > 1
	specHint.holder.Visible = #targets > 1 and not UserInputService.TouchEnabled
	if #targets == 0 then
		setOsd(specName, "NO SIGNAL")
		return
	end
	spectateIndex = ((spectateIndex - 1) % #targets) + 1
	local target = targets[spectateIndex]
	setOsd(specName, "WATCHING " .. string.upper(target.player.DisplayName))
	if camera.CameraSubject ~= target.humanoid then
		camera.CameraType = Enum.CameraType.Custom
		camera.CameraSubject = target.humanoid
	end
end

----------------------------------------------------------------------
-- The end of the tape (everyone out of lives)
----------------------------------------------------------------------

local overGui = screen("LivesGameOver", 58, false)
local overBlack = Instance.new("Frame")
overBlack.BorderSizePixel = 0
overBlack.BackgroundColor3 = Color3.new(0, 0, 0)
overBlack.BackgroundTransparency = 0.15
overBlack.Size = UDim2.fromScale(1, 1)
overBlack.Parent = overGui
local overTitle = osdText(overGui, Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.44), UDim2.fromScale(0.6, 0.075), Enum.TextXAlignment.Center)
setOsd(overTitle, "\u{25A0} TAPE ENDED", RED)
local overSub = osdText(overGui, Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.52), UDim2.fromScale(0.7, 0.032), Enum.TextXAlignment.Center)
setOsd(overSub, "EVERYONE WAS CAUGHT")
local overCount = osdText(overGui, Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.58), UDim2.fromScale(0.6, 0.028), Enum.TextXAlignment.Center)

local function updateGameOver()
	local at = story:GetAttribute("LivesGameOverAt")
	local active = typeof(at) == "number" and serverNow() - at < GAME_OVER_DELAY + 5
	overGui.Enabled = active
	if active then
		local left = math.max(0, math.ceil(GAME_OVER_DELAY - (serverNow() - at)))
		setOsd(overCount, "REWINDING THE TAPE  " .. tostring(left))
	end
end

story:GetAttributeChangedSignal("LivesRestartAt"):Connect(function()
	local at = story:GetAttribute("LivesRestartAt")
	if typeof(at) == "number" and serverNow() - at < 6 then
		task.delay(2, function()
			notice("TAPE REWOUND", "everyone has their lives back.", 3.5)
		end)
	end
end)

RunService.RenderStepped:Connect(function()
	local now = os.clock()
	updateLives(now)
	updateSpectate(workspace.CurrentCamera)
	updateGameOver()
end)
