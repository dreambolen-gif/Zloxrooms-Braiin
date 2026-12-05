-- Story (client), Level 1
--
-- * Tasks, top right in the camcorder's on-screen style: talk to MustacheSheepp0, talk to the sad
--   noob, talk to MustacheSheepp0 again, find the note, go to the vending machine.
-- * Dialog typed out in a camcorder-style box (StoryDirector picks the lines). When MustacheSheepp0
--   drops the act the box glitches and the market's lights fail around you.
-- * The market's mood: liminal and calm at first (muffled muzak, humming lights), uneasy after the
--   sad noob's warning, dark and wrong once MustacheSheepp0 has shown what he is: a dark aura, red
--   pin-prick eyes, his head always turned towards you.
-- * The cutscene at the vending machine: he transforms into a long-limbed monster, eats the sad noob
--   and charges you, then the vending machine swallows you.
-- * The chase down the plumbing tunnel lives in the Chase module.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local story = ReplicatedStorage:WaitForChild("Story")
local sounds = story:WaitForChild("Sounds")
local remotes = story:WaitForChild("Remotes")
local refs = story:WaitForChild("Refs", 30)
local Creature = require(story:WaitForChild("Creature"))
local poses = Creature.poses
local lerp, smooth, between = Creature.lerp, Creature.smooth, Creature.between

local FONT = Font.new("rbxasset://fonts/families/Inconsolata.json", Enum.FontWeight.Bold)
local HAND = Font.new("rbxasset://fonts/families/IndieFlower.json")
local STATIC_IMAGE = "rbxassetid://111170376588693"
local TYPE_SPEED, LINE_HOLD = 0.035, 1.7 -- must match StoryDirector
local OSD = Color3.fromRGB(242, 242, 232)

local rng = Random.new()
local sin, abs, clamp, max, min = math.sin, math.abs, math.clamp, math.max, math.min

local function serverNow()
	return workspace:GetServerTimeNow()
end
local function camera()
	return workspace.CurrentCamera
end
local function phaseNow()
	return story:GetAttribute("Phase") or "Start"
end
local function phaseTime()
	return serverNow() - (story:GetAttribute("PhaseAt") or serverNow())
end

----------------------------------------------------------------------
-- Sound
----------------------------------------------------------------------

local soundFolder = Instance.new("Folder")
soundFolder.Name = "StorySounds"
soundFolder.Parent = workspace

-- Plays a sound on its own (2D), or from a point in the world when `at` is given.
local function play(name, props, at)
	local template = sounds:FindFirstChild(name)
	if not template then
		return nil
	end
	local s = template:Clone()
	if props then
		for k, v in props do
			s[k] = v
		end
	end
	local holder
	if at then
		holder = Instance.new("Part")
		holder.Name = name
		holder.Anchored = true
		holder.CanCollide = false
		holder.CanQuery = false
		holder.CanTouch = false
		holder.Transparency = 1
		holder.Size = Vector3.one * 0.2
		holder.CFrame = CFrame.new(at)
		holder.Parent = soundFolder
		s.RollOffMode = Enum.RollOffMode.InverseTapered
		if not (props and props.RollOffMinDistance) then
			s.RollOffMinDistance = 12
		end
		if not (props and props.RollOffMaxDistance) then
			s.RollOffMaxDistance = 220
		end
		s.Parent = holder
	else
		s.Parent = SoundService
	end
	s:Play()
	if not s.Looped then
		local life = if s.TimeLength > 0 then s.TimeLength / max(s.PlaybackSpeed, 0.05) + 1 else 12
		local target = holder or s
		task.delay(min(life, 45), function()
			target:Destroy()
		end)
	end
	return s
end

local function stopSound(s)
	if s then
		if s.Parent and s.Parent:IsA("BasePart") and s.Parent.Parent == soundFolder then
			s.Parent:Destroy()
		else
			s:Destroy()
		end
	end
end

-- Far-away ceiling speakers: muffled, with a big empty room around them.
local function muffle(s, highGain, wet)
	local eq = Instance.new("EqualizerSoundEffect")
	eq.LowGain = 2
	eq.MidGain = -5
	eq.HighGain = highGain or -16
	eq.Parent = s
	local verb = Instance.new("ReverbSoundEffect")
	verb.DecayTime = 3.4
	verb.Density = 0.85
	verb.Diffusion = 1
	verb.DryLevel = -4
	verb.WetLevel = wet or -2
	verb.Parent = s
	return eq, verb
end

-- Looping ambience that fades towards a target volume.
local loops = {}
local function loop(key, name, volume, props)
	local entry = loops[key]
	if not entry then
		if volume <= 0 then
			return nil
		end
		local p = { Looped = true, Volume = 0 }
		if props then
			for k, v in props do
				p[k] = v
			end
		end
		local s = play(name, p)
		if not s then
			return nil
		end
		entry = { sound = s, target = volume, rate = 1.2 }
		loops[key] = entry
	end
	entry.target = volume
	return entry
end
local function updateLoops(dt)
	for key, entry in loops do
		local s = entry.sound
		s.Volume += (entry.target - s.Volume) * min(1, dt * entry.rate)
		if entry.target <= 0 and s.Volume < 0.004 then
			s:Destroy()
			loops[key] = nil
		end
	end
end

----------------------------------------------------------------------
-- Screen: tasks, dialog box, note, letterbox, subtitles, flashes
----------------------------------------------------------------------

local ui = Instance.new("ScreenGui")
ui.Name = "StoryUI"
ui.IgnoreGuiInset = true
ui.ResetOnSpawn = false
ui.DisplayOrder = 20
ui.Parent = playerGui

local function corner(parent, scale)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(scale or 0.06, 0)
	c.Parent = parent
end

local function label(parent, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.FontFace = FONT
	l.TextColor3 = OSD
	l.TextScaled = true
	l.Text = ""
	for k, v in props do
		l[k] = v
	end
	l.Parent = parent
	return l
end

local function maxText(l, size)
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = size
	limit.Parent = l
end

local GLITCH = { "#", "%", "&", "?", "/", "\u{2588}", "\u{2593}", "\u{2591}" }
local function corrupt(text, amount)
	if amount <= 0 then
		return text
	end
	local chars = table.create(#text)
	for i = 1, #text do
		local c = string.sub(text, i, i)
		if c ~= " " and rng:NextNumber() < amount then
			c = GLITCH[rng:NextInteger(1, #GLITCH)]
		end
		chars[i] = c
	end
	return table.concat(chars)
end

-- Tasks
local TASKS = { "Talk to MustacheSheepp0", "Talk to the sad noob", "Talk to MustacheSheepp0 again", "Follow his clues to the letter", "Go to the vending machine" }
local TASK_INDEX = { Start = 1, MetHost = 2, Warned = 3, Confronting = 3, Confronted = 4, NoteRead = 5 }
local taskPanel = Instance.new("Frame")
taskPanel.Name = "Tasks"
taskPanel.BackgroundTransparency = 1
taskPanel.AnchorPoint = Vector2.new(1, 0)
taskPanel.Position = UDim2.fromScale(0.915, 0.125)
taskPanel.Size = UDim2.fromScale(0.34, 0.24)
taskPanel.Parent = ui
local taskTitle = label(taskPanel, { Text = "TASKS", Size = UDim2.fromScale(1, 0.13), TextXAlignment = Enum.TextXAlignment.Right, TextTransparency = 0.3, TextStrokeTransparency = 0.75 })
maxText(taskTitle, 18)
local taskRows = {}
for i = 1, #TASKS do
	local row = label(taskPanel, { RichText = true, Position = UDim2.fromScale(0, 0.16 + (i - 1) * 0.15), Size = UDim2.fromScale(1, 0.13), TextXAlignment = Enum.TextXAlignment.Right, TextStrokeTransparency = 0.7, TextTransparency = 1 })
	maxText(row, 20)
	taskRows[i] = row
end

-- Dialog box
local box = Instance.new("Frame")
box.Name = "Dialog"
box.AnchorPoint = Vector2.new(0.5, 1)
box.Position = UDim2.fromScale(0.5, 0.95)
box.Size = UDim2.fromScale(0.6, 0.16)
box.BackgroundColor3 = Color3.fromRGB(8, 8, 8)
box.BackgroundTransparency = 0.25
box.Visible = false
box.Parent = ui
corner(box, 0.08)
local boxStroke = Instance.new("UIStroke")
boxStroke.Color = OSD
boxStroke.Transparency = 0.75
boxStroke.Thickness = 1.5
boxStroke.Parent = box
local boxBase = box.Position
local speakerLabel = label(box, { Position = UDim2.fromScale(0.03, 0.08), Size = UDim2.fromScale(0.6, 0.24), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(255, 196, 110) })
local lineLabel = label(box, { Position = UDim2.fromScale(0.03, 0.38), Size = UDim2.fromScale(0.94, 0.54), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true })
maxText(lineLabel, 30)

local VOICE = { ["MustacheSheepp0"] = 0.7, ["Sad noob"] = 1.25, ["Sad Bacon"] = 0.95 }
local NAME_COLOR = Color3.fromRGB(255, 196, 110)
local dialogToken = nil
local cutsceneRunning = false

-- Player choices: shown above the dialog box for branching conversations (Costco Enthusiast).
local choiceRemote = remotes:WaitForChild("DialogChoice")
local choiceHolder = Instance.new("Frame")
choiceHolder.Name = "Choices"
choiceHolder.AnchorPoint = Vector2.new(0.5, 1)
choiceHolder.Position = UDim2.fromScale(0.5, 0.775)
choiceHolder.Size = UDim2.fromScale(0.5, 0.24)
choiceHolder.BackgroundTransparency = 1
choiceHolder.Visible = false
choiceHolder.Parent = ui
do
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0.06, 0)
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = choiceHolder
end

local function hideChoices()
	for _, child in choiceHolder:GetChildren() do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	choiceHolder.Visible = false
end

local function showChoices(options)
	hideChoices()
	for index, text in options do
		local button = Instance.new("TextButton")
		button.Name = "Choice" .. index
		button.AutoButtonColor = false
		button.Modal = true -- frees the mouse in first person so the choice can be clicked
		button.BackgroundColor3 = Color3.fromRGB(8, 8, 8)
		button.BackgroundTransparency = 0.35
		button.Size = UDim2.fromScale(0.92, 0.26)
		button.FontFace = FONT
		button.TextColor3 = OSD
		button.Text = "> " .. text
		button.TextScaled = true
		button.TextXAlignment = Enum.TextXAlignment.Left
		corner(button, 0.2)
		local stroke = Instance.new("UIStroke")
		stroke.Color = OSD
		stroke.Transparency = 0.75
		stroke.Thickness = 1.5
		stroke.Parent = button
		local limit = Instance.new("UITextSizeConstraint")
		limit.MaxTextSize = 22
		limit.Parent = button
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0.03, 0)
		pad.Parent = button
		button.Activated:Connect(function()
			play("Blip", { Volume = 0.3, PlaybackSpeed = 1.1 })
			hideChoices()
			choiceRemote:FireServer(index)
		end)
		button.LayoutOrder = index
		button.Parent = choiceHolder
	end
	choiceHolder.Visible = true
	-- if the player never picks, quietly put the box away (the server gives up on its own)
	task.delay(22, function()
		if choiceHolder.Visible then
			hideChoices()
			box.Visible = false
			box.Position = boxBase
			if not cutsceneRunning then
				ProximityPromptService.Enabled = true
			end
		end
	end)
end

-- Types the lines out on the same clock the server uses, so the story stays in step.
local function runDialog(speaker, lines, mood, options)
	local token = {}
	dialogToken = token
	hideChoices()
	local confront = mood == "confront"
	local eerie = confront or mood == "eerie"
	box.Visible = true
	box.BackgroundTransparency = 0.25
	box.Position = boxBase
	speakerLabel.Text = string.upper(speaker)
	speakerLabel.TextColor3 = if eerie then Color3.fromRGB(200, 40, 34) else NAME_COLOR
	boxStroke.Color = if eerie then Color3.fromRGB(150, 20, 16) else OSD
	boxStroke.Transparency = if eerie then 0.4 else 0.75
	lineLabel.TextColor3 = OSD
	ProximityPromptService.Enabled = false
	local lineStart = os.clock()
	for index, line in lines do
		local menace = if confront then (index - 1) / max(#lines - 1, 1) elseif eerie then 0.3 else 0
		local last = index == #lines
		if confront and index >= 4 then
			lineLabel.TextColor3 = Color3.fromRGB(240, 70, 60)
		end
		if confront and last then
			box.BackgroundTransparency = 0
			speakerLabel.Text = "M\u{2588}STACHES\u{2593}EEPP0"
		end
		local typedBefore = 0
		local lineEnd = lineStart + #line * TYPE_SPEED + LINE_HOLD
		while true do
			if dialogToken ~= token then
				return
			end
			local now = os.clock()
			local typed = clamp(math.floor((now - lineStart) / TYPE_SPEED), 0, #line)
			local shown = string.sub(line, 1, typed)
			if menace > 0.15 and rng:NextNumber() < menace * 0.35 then
				shown = corrupt(shown, 0.06 * menace)
			end
			lineLabel.Text = shown
			for i = typedBefore + 1, typed do
				if i % 2 == 0 and string.sub(line, i, i) ~= " " then
					local pitch = (VOICE[speaker] or 1) * (if confront then lerp(1, 0.6, menace) elseif eerie then 0.8 else 1)
					play("Blip", { Volume = 0.22, PlaybackSpeed = pitch * rng:NextNumber(0.95, 1.05) })
				end
			end
			typedBefore = typed
			if menace > 0.2 then
				box.Position = boxBase + UDim2.fromOffset(rng:NextInteger(-2, 2) * menace, rng:NextInteger(-1, 1) * menace)
			end
			if now >= lineEnd then
				break
			end
			task.wait()
		end
		lineStart = lineEnd
	end
	if dialogToken == token then
		if options and #options > 0 then
			showChoices(options)
		else
			box.Visible = false
			box.Position = boxBase
			if not cutsceneRunning then
				ProximityPromptService.Enabled = true
			end
		end
	end
end
remotes:WaitForChild("Dialog").OnClientEvent:Connect(function(speaker, lines, mood, options)
	task.spawn(runDialog, speaker, lines, mood, options)
end)

-- The note
local paper = Instance.new("TextButton")
paper.Modal = true -- frees the mouse in first person so the note can be clicked away
paper.Name = "Note"
paper.AutoButtonColor = false
paper.Text = ""
paper.AnchorPoint = Vector2.new(0.5, 0.5)
paper.Position = UDim2.fromScale(0.5, 0.47)
paper.Size = UDim2.fromScale(0.3, 0.56)
paper.BackgroundColor3 = Color3.fromRGB(234, 228, 208)
paper.Rotation = -3
paper.Visible = false
paper.ZIndex = 30
paper.Parent = ui
do
	local ratio = Instance.new("UIAspectRatioConstraint")
	ratio.AspectRatio = 0.78
	ratio.Parent = paper
	for i = 1, 11 do
		local rule = Instance.new("Frame")
		rule.BorderSizePixel = 0
		rule.BackgroundColor3 = Color3.fromRGB(150, 170, 200)
		rule.BackgroundTransparency = 0.6
		rule.Size = UDim2.new(0.9, 0, 0, 1)
		rule.Position = UDim2.fromScale(0.05, 0.1 + i * 0.075)
		rule.ZIndex = 31
		rule.Parent = paper
	end
	for _ = 1, 4 do
		local smudge = Instance.new("Frame")
		smudge.BorderSizePixel = 0
		smudge.BackgroundColor3 = Color3.fromRGB(110, 90, 60)
		smudge.BackgroundTransparency = rng:NextNumber(0.8, 0.9)
		local s = rng:NextNumber(0.08, 0.2)
		smudge.Size = UDim2.fromScale(s, s * 0.7)
		smudge.Position = UDim2.fromScale(rng:NextNumber(0, 0.8), rng:NextNumber(0, 0.85))
		smudge.ZIndex = 31
		corner(smudge, 0.5)
		smudge.Parent = paper
	end
end
local noteText = label(paper, { FontFace = HAND, TextColor3 = Color3.fromRGB(60, 34, 34), Position = UDim2.fromScale(0.1, 0.2), Size = UDim2.fromScale(0.8, 0.5), TextWrapped = true, ZIndex = 32, Rotation = 2 })
label(paper, { Text = "click to put it down", TextColor3 = Color3.fromRGB(120, 110, 96), Position = UDim2.fromScale(0.2, 0.9), Size = UDim2.fromScale(0.6, 0.05), ZIndex = 32 })
local noteToken
local function showNote(text)
	local token = {}
	noteToken = token
	noteText.Text = text
	paper.Visible = true
	play("Paper", { Volume = 1 })
	task.delay(7, function()
		if noteToken == token then
			paper.Visible = false
		end
	end)
end
paper.Activated:Connect(function()
	paper.Visible = false
	play("Paper", { Volume = 0.7, PlaybackSpeed = 1.2 })
end)
remotes:WaitForChild("Note").OnClientEvent:Connect(showNote)

-- Cinema bars, subtitles, flashes
local barTop = Instance.new("Frame")
barTop.BorderSizePixel = 0
barTop.BackgroundColor3 = Color3.new(0, 0, 0)
barTop.Size = UDim2.fromScale(1, 0.12)
barTop.Position = UDim2.fromScale(0, -0.12)
barTop.ZIndex = 40
barTop.Parent = ui
local barBottom = barTop:Clone()
barBottom.Position = UDim2.fromScale(0, 1)
barBottom.Parent = ui
local subtitle = label(barBottom, { Position = UDim2.fromScale(0.15, 0.18), Size = UDim2.fromScale(0.7, 0.42), ZIndex = 41, TextColor3 = Color3.fromRGB(235, 225, 210) })
local subtitleName = label(barBottom, { Position = UDim2.fromScale(0.15, 0.62), Size = UDim2.fromScale(0.7, 0.22), ZIndex = 41, TextColor3 = Color3.fromRGB(220, 60, 50) })

local flash = Instance.new("Frame")
flash.BorderSizePixel = 0
flash.BackgroundColor3 = Color3.fromRGB(170, 0, 0)
flash.BackgroundTransparency = 1
flash.Size = UDim2.fromScale(1, 1)
flash.ZIndex = 35
flash.Parent = ui
local static = Instance.new("ImageLabel")
static.Image = STATIC_IMAGE
static.ScaleType = Enum.ScaleType.Tile
static.TileSize = UDim2.fromOffset(256, 96)
static.Size = UDim2.new(1, 256, 1, 96)
static.BackgroundTransparency = 1
static.ImageTransparency = 1
static.ZIndex = 36
static.Parent = ui
local blackout = Instance.new("Frame")
blackout.BorderSizePixel = 0
blackout.BackgroundColor3 = Color3.new(0, 0, 0)
blackout.BackgroundTransparency = 1
blackout.Size = UDim2.fromScale(1, 1)
blackout.ZIndex = 37
blackout.Parent = ui
local centerText = label(ui, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.46), Size = UDim2.fromScale(0.5, 0.07), ZIndex = 38, TextTransparency = 1 })
local centerSub = label(ui, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.54), Size = UDim2.fromScale(0.6, 0.032), ZIndex = 38, TextTransparency = 1 })

local subtitleToken
local function say(name, text)
	local token = {}
	subtitleToken = token
	subtitleName.Text = name
	task.spawn(function()
		for i = 1, #text do
			if subtitleToken ~= token then
				return
			end
			subtitle.Text = string.sub(text, 1, i)
			if i % 3 == 0 then
				play("Blip", { Volume = 0.2, PlaybackSpeed = 0.55 })
			end
			task.wait(0.04)
		end
		if #text == 0 then
			subtitle.Text = ""
		end
	end)
end

----------------------------------------------------------------------
-- The market's ceiling lights
----------------------------------------------------------------------

local tunnelModel = workspace:FindFirstChild("PlumbingTunnel")
local storeLights = {}
local knownLights = {}
local function addStoreLight(d)
	if d:IsA("PointLight") and not knownLights[d] then
		local part = d.Parent
		if part and part:IsA("BasePart") and not (tunnelModel and d:IsDescendantOf(tunnelModel))
			and (part:GetAttribute("KostcoStoreLight") == true or (part.Material == Enum.Material.Neon and d.Range >= 40)) then
			knownLights[d] = true
			table.insert(storeLights, { part = part, light = d, brightness = d.Brightness, color = part.Color, dead = false, stutterUntil = 0, nextToggle = 0, on = true, level = -1, popUntil = 0 })
		end
	end
end
local function scanStoreLights()
	for i = #storeLights, 1, -1 do
		if not storeLights[i].part.Parent then
			knownLights[storeLights[i].light] = nil
			table.remove(storeLights, i)
		end
	end
	for _, d in workspace:GetDescendants() do
		addStoreLight(d)
	end
end
-- the market streams in around you, so lights that arrive later join in too
workspace.DescendantAdded:Connect(function(d)
	if d:IsA("PointLight") then
		task.defer(addStoreLight, d)
	end
end)

local lightDim = 1
local blackoutUntil = 0
-- MarketDirector's power failures (a rare market event) cut the lights in one part of the store
local market = ReplicatedStorage:WaitForChild("Market", 5)
-- V18: scripted cutscene shots must not end up inside a wall or shelf. Pull the camera back along
-- its own view line until it is in the open (actors are CanQuery = false, so they never block it).
local camGuardParams = RaycastParams.new()
camGuardParams.FilterType = Enum.RaycastFilterType.Exclude
camGuardParams.IgnoreWater = true
local function guardCamera(cf)
	local focus = cf.Position + cf.LookVector * 5
	camGuardParams.FilterDescendantsInstances = { player.Character, workspace:FindFirstChild("Level1ClientFX") }
	local hit = workspace:Raycast(focus, cf.Position - focus, camGuardParams)
	if hit and hit.Instance.CanCollide and hit.Instance.Transparency < 0.95 then
		return cf + (hit.Position + hit.Normal * 0.6 - cf.Position)
	end
	return cf
end

local function storeBlackout()
	-- V18: Level1Director's store-wide blackout (every ceiling light out, emergency lighting only)
	return market ~= nil and market:GetAttribute("StoreBlackout") == true
end
local function powerCut()
	if storeBlackout() then
		return Vector3.new(54, 20, -6), 5000
	end
	local untilAt = market and market:GetAttribute("PowerCutUntil")
	local center = market and market:GetAttribute("PowerCutCenter")
	if typeof(untilAt) == "number" and typeof(center) == "Vector3" and serverNow() < untilAt then
		return center, market:GetAttribute("PowerCutRadius") or 40
	end
	return nil, 0
end
local function applyLights(now)
	local cutCenter, cutRadius = powerCut()
	for _, e in storeLights do
		local level = 1
		local cut = false
		if cutCenter then
			local d = e.part.Position - cutCenter
			cut = d.X * d.X + d.Z * d.Z < cutRadius * cutRadius
		end
		if e.dead or cut or now < blackoutUntil then
			level = 0
		elseif now < e.stutterUntil then
			if now >= e.nextToggle then
				e.on = not e.on
				e.nextToggle = now + (if e.on then rng:NextNumber(0.04, 0.22) else rng:NextNumber(0.03, 0.15))
			end
			level = if e.on then 1 else 0
		end
		level *= lightDim
		if now < e.popUntil then
			level = 3
		end
		if abs(level - e.level) > 0.01 and e.part.Parent then
			e.level = level
			e.light.Enabled = level > 0.02
			e.light.Brightness = e.brightness * level
			local lit = level > 0.3
			e.part.Material = if lit then Enum.Material.Neon else Enum.Material.SmoothPlastic
			e.part.Color = if lit then e.color else e.color:Lerp(Color3.fromRGB(36, 36, 36), 0.8)
		end
	end
end

local function stutter(e, duration)
	if e and not e.dead then
		e.stutterUntil = max(e.stutterUntil, os.clock() + duration)
	end
end

local function randomLight()
	local alive = {}
	for _, e in storeLights do
		if not e.dead then
			table.insert(alive, e)
		end
	end
	return if #alive > 0 then alive[rng:NextInteger(1, #alive)] else nil
end

-- A shower of sparks from a point (a bulb bursting, wires arcing).
local function sparks(at, count)
	local holder = Instance.new("Part")
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.one * 0.3
	holder.CFrame = CFrame.new(at)
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	pe.Color = ColorSequence.new(Color3.fromRGB(255, 226, 150), Color3.fromRGB(255, 110, 30))
	pe.LightEmission = 1
	pe.LightInfluence = 0
	pe.Size = NumberSequence.new(0.28, 0.04)
	pe.Lifetime = NumberRange.new(0.5, 1.4)
	pe.Speed = NumberRange.new(5, 16)
	pe.SpreadAngle = Vector2.new(75, 75)
	pe.Acceleration = Vector3.new(0, -45, 0)
	pe.EmissionDirection = Enum.NormalId.Bottom
	pe.Rate = 0
	pe.Parent = holder
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 190, 110)
	glow.Brightness = 5
	glow.Range = 16
	glow.Parent = holder
	holder.Parent = soundFolder
	pe:Emit(count or 40)
	task.spawn(function()
		for k = 1, 8 do
			glow.Brightness = 5 * (1 - k / 8) * (if k % 2 == 0 then 0.3 else 1)
			task.wait(0.04)
		end
		glow.Enabled = false
		task.wait(1.6)
		holder:Destroy()
	end)
end

local function pop(e)
	if not e or e.dead then
		return
	end
	e.dead = true
	e.popUntil = os.clock() + 0.07
	sparks(e.part.Position - Vector3.new(0, 0.5, 0), 45)
	play("Arc", { Volume = 1.3, PlaybackSpeed = rng:NextNumber(0.9, 1.15), RollOffMaxDistance = 300 }, e.part.Position)
end

----------------------------------------------------------------------
-- The market's mood (lighting)
----------------------------------------------------------------------

local cc = Lighting:FindFirstChild("ColorCorrection")
if not (cc and cc:IsA("ColorCorrectionEffect")) then
	cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
end
local MOOD_BASE = {
	B = Lighting.Brightness,
	Amb = Lighting.Ambient,
	OAmb = Lighting.OutdoorAmbient,
	Exp = Lighting.ExposureCompensation,
	Clock = Lighting.ClockTime,
	ccC = if cc then cc.Contrast else 0,
	ccB = if cc then cc.Brightness else 0,
	ccS = if cc then cc.Saturation else 0,
	ccT = if cc then cc.TintColor else Color3.new(1, 1, 1),
}
local function moodFrom(changes)
	local m = table.clone(MOOD_BASE)
	for k, v in changes do
		m[k] = v
	end
	return m
end
local BLACK = Color3.new(0, 0, 0)
local MOOD = {
	liminal = MOOD_BASE,
	warned = moodFrom({
		B = MOOD_BASE.B * 0.75,
		Amb = MOOD_BASE.Amb:Lerp(BLACK, 0.2),
		OAmb = MOOD_BASE.OAmb:Lerp(BLACK, 0.2),
		Exp = MOOD_BASE.Exp - 0.14,
		ccB = MOOD_BASE.ccB - 0.06,
		ccS = MOOD_BASE.ccS - 0.15,
	}),
	-- the cutscene: the sun all but gone, so his red glow and the vending machine carry the scene
	cutscene = moodFrom({
		B = 0.35,
		Amb = Color3.fromRGB(30, 28, 26),
		OAmb = Color3.fromRGB(20, 19, 18),
		Exp = MOOD_BASE.Exp - 0.45,
		Clock = 18.4,
		ccC = 0.45,
		ccB = 0.03,
		ccS = -0.35,
		ccT = Color3.fromRGB(220, 214, 196),
	}),
	dark = moodFrom({
		B = 1.1,
		Amb = Color3.fromRGB(34, 32, 30),
		OAmb = Color3.fromRGB(30, 28, 26),
		Exp = MOOD_BASE.Exp - 0.5,
		Clock = 17.7,
		ccC = 0.5,
		ccB = 0.04,
		ccS = -0.45,
		ccT = Color3.fromRGB(214, 212, 188),
	}),
}
-- V18: the store-wide blackout. Almost nothing but emergency lamps and flashlights.
MOOD.blackout = moodFrom({
	B = 0.15,
	Amb = Color3.fromRGB(9, 8, 9),
	OAmb = Color3.fromRGB(7, 7, 9),
	Exp = MOOD_BASE.Exp - 0.9,
	Clock = 0.5,
	ccC = 0.32,
	ccB = 0.02,
	ccS = -0.5,
	ccT = Color3.fromRGB(232, 214, 206),
})
local function blendMood(a, b, k)
	local m = {}
	for key, v in a do
		local w = b[key]
		if typeof(v) == "Color3" then
			m[key] = v:Lerp(w, k)
		else
			m[key] = lerp(v, w, k)
		end
	end
	return m
end
local moodNow = table.clone(MOOD_BASE)
local extraExposure = 0 -- the cutscene's own flashes and dips
local flickerExposure = 0
local function applyMood()
	Lighting.Brightness = moodNow.B
	Lighting.Ambient = moodNow.Amb
	Lighting.OutdoorAmbient = moodNow.OAmb
	Lighting.ClockTime = moodNow.Clock
	Lighting.ExposureCompensation = moodNow.Exp + extraExposure + flickerExposure
	if cc then
		cc.Contrast = moodNow.ccC
		cc.Brightness = moodNow.ccB
		cc.Saturation = moodNow.ccS
		cc.TintColor = moodNow.ccT
	end
end

----------------------------------------------------------------------
-- MustacheSheepp0 himself: the aura, and his head following you
----------------------------------------------------------------------

local function realNpc(key)
	local ref = refs and refs:FindFirstChild(key)
	local npc = ref and ref.Value
	if npc and npc.Parent == workspace then
		return npc
	end
	return nil
end

local hostAura, auraNpc = nil, nil
local neckState = { yaw = 0, pitch = 0, roll = 0 }
local snapHeadAt = -100

local function updateHost(phase, t, now, dt, blackoutActive)
	local npc = realNpc("Host")
	if not npc then
		return
	end
	local menacing = phase == "Confronting" or phase == "Confronted" or phase == "NoteRead"
	local auraK = 0
	if phase == "Confronting" then
		auraK = smooth(between(t, 0.5, 5)) * (if blackoutActive then 1.9 else 1 + 0.3 * between(t, 8, 15))
	elseif phase == "Confronted" or phase == "NoteRead" then
		auraK = 0.85
	end
	if auraK > 0 and auraNpc ~= npc then
		local aura = Creature.buildAura(npc) -- nil if he hasn't fully streamed in yet; try again
		if aura then
			auraNpc = npc
			hostAura = aura
		end
	end
	if hostAura then
		Creature.setAura(hostAura, auraK, now)
	end
	-- his head turns to follow you (once he drops the act, wherever you are)
	local head = npc:FindFirstChild("Head")
	local torso = npc:FindFirstChild("UpperTorso")
	local neck = head and head:FindFirstChild("Neck")
	if not (head and torso and neck and neck:IsA("Motor6D")) then
		return
	end
	local target = camera().CFrame.Position
	local yaw, pitch, roll = 0, 0, 0
	if menacing or (target - head.Position).Magnitude < 22 then
		local d = (torso.CFrame * neck.C0):VectorToObjectSpace(target - head.Position)
		yaw = clamp(math.atan2(-d.X, -d.Z), math.rad(-80), math.rad(80))
		pitch = clamp(math.atan2(d.Y, Vector2.new(d.X, d.Z).Magnitude), math.rad(-35), math.rad(35))
	end
	if menacing then
		roll = math.rad(if phase == "Confronting" then 10 + 22 * between(t, 5, 14) else 26)
		if now - snapHeadAt < 2.5 then
			roll = math.rad(48)
		end
	end
	local snap = now - snapHeadAt < 0.12
	local rate = if snap then 1 else 1 - math.exp(-dt * (if menacing then 2.4 else 3.5))
	neckState.yaw = lerp(neckState.yaw, yaw, rate)
	neckState.pitch = lerp(neckState.pitch, pitch, rate)
	neckState.roll = lerp(neckState.roll, roll, if snap then 1 else rate * 0.6)
	neck.Transform = CFrame.Angles(0, neckState.yaw, 0) * CFrame.Angles(neckState.pitch, 0, neckState.roll)
end

----------------------------------------------------------------------
-- The market: lights, mood and sound for each part of the story
----------------------------------------------------------------------

local nextFlick, nextMicro, nextSpooky = 0, os.clock() + 20, os.clock() + 15
local nearPopDone = false
local blackoutState = "none" -- none | dark | done

local function killSome(count)
	for _ = 1, count do
		local e = randomLight()
		if e then
			e.dead = true
		end
	end
end

local function nearestLightTo(point)
	local best, bestD = nil, math.huge
	for _, e in storeLights do
		if not e.dead then
			local d = (e.part.Position - point).Magnitude
			if d < bestD then
				best, bestD = e, d
			end
		end
	end
	return best
end

local function updateBlackout(phase, now)
	local at = story:GetAttribute("BlackoutAt")
	if not at or blackoutState == "done" then
		return
	end
	if phase ~= "Confronting" and phase ~= "Confronted" and phase ~= "NoteRead" then
		return
	end
	local since = serverNow() - at
	if blackoutState == "none" and since >= 0 then
		if since > 3 then
			blackoutState = "done" -- joined late: just the aftermath
			killSome(5)
			return
		end
		blackoutState = "dark"
		blackoutUntil = now + 1.8 - since
		play("PowerDown", { Volume = 1.3, PlaybackSpeed = 0.8 })
		camera():SetAttribute("VHSGlitch", now)
	elseif blackoutState == "dark" and now >= blackoutUntil then
		blackoutState = "done"
		killSome(5)
		for _, e in storeLights do
			stutter(e, rng:NextNumber(0.3, 1.3))
		end
		play("Flicker", { Volume = 0.9 })
		play("Buzz", { Volume = 0.3, PlaybackSpeed = 0.8 })
		snapHeadAt = now
		camera():SetAttribute("VHSGlitch", now)
	end
end

local function updateMarket(phase, t, now, dt)
	local blackoutActive = now < blackoutUntil
	-- lights
	if phase == "Start" or phase == "MetHost" or phase == "Warned" then
		lightDim = if phase == "Warned" then 0.88 else 1
		-- the odd tired tube, nothing more
		if now >= nextMicro then
			nextMicro = now + rng:NextNumber(22, 40)
			local e = randomLight()
			if e then
				stutter(e, rng:NextNumber(0.12, 0.35))
				play("Flicker", { Volume = 0.25, RollOffMaxDistance = 160 }, e.part.Position)
			end
		end
	elseif phase == "Confronting" then
		local intensity = between(t, 2, 14)
		lightDim = lerp(0.88, 0.62, intensity)
		if now >= nextFlick and not blackoutActive and t > 1 then
			nextFlick = now + lerp(2.2, 0.35, intensity) * rng:NextNumber(0.6, 1.3)
			for _ = 1, 1 + math.floor(intensity * 3 * rng:NextNumber()) do
				local e = randomLight()
				if e then
					stutter(e, rng:NextNumber(0.2, 0.5 + intensity))
					if rng:NextNumber() < 0.6 then
						play("Flicker", { Volume = 0.5, RollOffMaxDistance = 200 }, e.part.Position)
					end
				end
			end
			flickerExposure = min(flickerExposure, -0.12 - 0.35 * intensity)
		end
		if not nearPopDone and t > 8.2 then
			nearPopDone = true
			local npc = realNpc("Host")
			pop(nearestLightTo(if npc then npc:GetPivot().Position else camera().CFrame.Position))
		end
	elseif phase == "Confronted" or phase == "NoteRead" or phase == "Cutscene" then
		lightDim = 0.62
		if phase ~= "Cutscene" and now >= nextFlick then
			nextFlick = now + rng:NextNumber(1.5, 5)
			local e = randomLight()
			if e then
				stutter(e, rng:NextNumber(0.2, 1.1))
				if rng:NextNumber() < 0.4 then
					play("Flicker", { Volume = 0.4, RollOffMaxDistance = 180 }, e.part.Position)
				end
			end
		end
	end
	updateBlackout(phase, now)
	blackoutActive = now < blackoutUntil
	if blackoutActive then
		flickerExposure = -1.9
	end
	applyLights(now)
	-- mood
	local target
	if phase == "Start" or phase == "MetHost" then
		target = MOOD.liminal
	elseif phase == "Warned" then
		target = MOOD.warned
	elseif phase == "Confronting" then
		target = blendMood(MOOD.warned, MOOD.dark, smooth(between(t, 1.5, 16)))
	elseif phase == "Cutscene" then
		target = MOOD.cutscene
	else
		target = MOOD.dark
	end
	if storeBlackout() and phase ~= "Cutscene" and phase ~= "Chase" then
		target = MOOD.blackout
	end
	moodNow = blendMood(moodNow, target, 1 - math.exp(-dt * (if storeBlackout() then 3 else 0.8)))
	flickerExposure *= math.exp(-dt * (if blackoutActive then 0 else 5))
	if player:GetAttribute("InDimension") then
		return blackoutActive -- V18: Level1Client lights the dream spaces itself
	end
	applyMood()
	return blackoutActive
end

local function updateAmbience(phase, t, now, blackoutActive)
	local muzak, buzz, rumble, drone, heart, hell = 0, 0, 0, 0, 0, 0
	local speed, high = 0.97, -16
	if phase == "Start" or phase == "MetHost" then
		muzak, buzz, rumble = 0.16, 0.045, 0.07
	elseif phase == "Warned" then
		muzak, buzz, rumble, drone = 0.12, 0.06, 0.09, 0.035
		speed = 0.935 + 0.022 * sin(now * 0.8) + 0.008 * sin(now * 2.9)
		high = -24
	elseif phase == "Confronting" then
		local k = between(t, 1, 10)
		speed = lerp(0.92, 0.58, k) + lerp(0.02, 0.07, k) * sin(now * 1.3)
		speed *= 1 - 0.88 * smooth(between(t, 10.5, 12.2)) -- the tape winds down
		muzak = if t < 12.2 then lerp(0.12, 0.09, k) else 0
		high = lerp(-24, -36, k)
		buzz = if blackoutActive then 0 else 0.075
		rumble = 0.11
		drone = lerp(0.04, 0.2, between(t, 4, 15))
	elseif phase == "Confronted" or phase == "NoteRead" then
		buzz, rumble, drone, heart, hell = 0.05, 0.1, 0.22, 0.09, 0.05
	end
	if storeBlackout() and phase ~= "Cutscene" and phase ~= "Chase" then
		-- the muzak and the hum die with the power; the building creaks instead
		muzak, buzz = 0, 0
		rumble, drone, heart = math.max(rumble, 0.12), math.max(drone, 0.16), math.max(heart, 0.05)
	end
	if player:GetAttribute("InDimension") then
		muzak, buzz, rumble, drone, heart, hell = 0, 0, 0.03, 0.08, 0, 0 -- the dream has its own sound
	end
	local m = loop("muzak", "Muzak", muzak, { PlaybackSpeed = speed })
	if m then
		if not m.fx then
			m.fx = { muffle(m.sound, high, -2) }
		end
		m.sound.PlaybackSpeed = max(speed, 0.05)
		m.fx[1].HighGain = high
	end
	loop("buzz", "Buzz", buzz)
	loop("rumble", "Rumble", rumble)
	loop("drone", "Drone", drone)
	loop("heart", "Heartbeat", heart, { PlaybackSpeed = 0.85 })
	local h = loop("hell", "MuzakAlt", hell, { PlaybackSpeed = 0.55 })
	if h and not h.fx then
		h.fx = { muffle(h.sound, -30, 0) }
	end
	-- now and then, something in the dark
	if (phase == "Confronted" or phase == "NoteRead") and now >= nextSpooky then
		nextSpooky = now + rng:NextNumber(13, 26)
		local cam = camera().CFrame
		local pick = rng:NextInteger(1, 5)
		if pick == 1 then
			play("Whisper", { Volume = 0.7, PlaybackSpeed = rng:NextNumber(0.7, 0.9) }, (cam * CFrame.new(rng:NextNumber(-3, 3), 0, rng:NextNumber(6, 9))).Position)
		elseif pick == 2 then
			play("Knock", { Volume = 1, PlaybackSpeed = rng:NextNumber(0.6, 0.8) }, cam.Position + Vector3.new(rng:NextNumber(-60, 60), 0, rng:NextNumber(-60, 60)))
		elseif pick == 3 then
			play("Creak", { Volume = 0.8, PlaybackSpeed = rng:NextNumber(0.6, 0.9) }, cam.Position + Vector3.new(rng:NextNumber(-50, 50), 10, rng:NextNumber(-50, 50)))
		elseif pick == 4 then
			play("Growl2", { Volume = 0.6, PlaybackSpeed = 0.6 }, cam.Position + Vector3.new(rng:NextNumber(-90, 90), 0, rng:NextNumber(-90, 90)))
		else
			play("Footstep", { Volume = 1.2, PlaybackSpeed = 0.7 }, (cam * CFrame.new(0, -4, 14)).Position)
		end
	end
end

----------------------------------------------------------------------
-- Tasks
----------------------------------------------------------------------

local currentTask, taskShownAt = 0, 0
local function updateTasks(phase, now)
	local index = TASK_INDEX[phase]
	taskPanel.Visible = index ~= nil and not cutsceneRunning
	if not index then
		return
	end
	if index ~= currentTask then
		local advanced = currentTask > 0 and index > currentTask
		currentTask = index
		taskShownAt = if advanced then now + 0.7 else now - 10
		if advanced then
			play("Blip", { Volume = 0.45, PlaybackSpeed = 1.6 })
			task.delay(0.09, function()
				play("Blip", { Volume = 0.45, PlaybackSpeed = 2.2 })
			end)
		end
	end
	for i, row in taskRows do
		if i < index then
			row.Text = "<s>" .. TASKS[i] .. "</s>"
			row.TextTransparency = 0.55
			row.TextColor3 = OSD
		elseif i == index then
			local text = TASKS[i]
			local typed = clamp(math.floor((now - taskShownAt) / 0.03), 0, #text)
			local shown = string.sub(text, 1, typed)
			if phase == "Confronting" and rng:NextNumber() < 0.3 then
				shown = corrupt(shown, 0.12)
			end
			local cursor = if typed < #text or (now % 1) < 0.55 then " \u{25C0}" else "  "
			row.Text = shown .. cursor
			row.TextTransparency = if typed == 0 then 1 else 0
			row.TextColor3 = if phase == "Confronting" then Color3.fromRGB(240, 110, 100) else OSD
		else
			row.Text = ""
			row.TextTransparency = 1
		end
	end
end

----------------------------------------------------------------------
-- The cutscene at the vending machine
----------------------------------------------------------------------

local FLOOR = 3.17
local VEND = Vector3.new(152.9, FLOOR, -108.2)
local EYE = Vector3.new(152.9, FLOOR + 5.1, -100.5)
local MS0 = Vector3.new(152.9, FLOOR, -82)
local NOOB0 = Vector3.new(144.5, FLOOR, -86.5)
local CUT_END = 21.4

-- When the transformation lurches forward, and how far.
local SNAPS = { { 8.4, 0.1 }, { 8.9, 0.22 }, { 9.4, 0.34 }, { 9.9, 0.47 }, { 10.4, 0.6 }, { 10.9, 0.73 }, { 11.4, 0.86 }, { 11.85, 1 } }
local function morphAt(t)
	local p = 0
	for _, snap in SNAPS do
		if t >= snap[1] then
			p = lerp(p, snap[2], 1 - (1 - between(t, snap[1], snap[1] + 0.22)) ^ 3)
		end
	end
	return p
end

local shake = 0
local chaseActive = false

local function hideLocalCharacter(hidden)
	local character = player.Character
	if character then
		for _, d in character:GetDescendants() do
			if d:IsA("BasePart") or d:IsA("Decal") then
				d.LocalTransparencyModifier = if hidden then 1 else 0
			end
		end
	end
end

local function runCutscene()
	if cutsceneRunning then
		return
	end
	cutsceneRunning = true
	dialogToken = nil
	box.Visible = false
	paper.Visible = false
	ProximityPromptService.Enabled = false
	local startAt = story:GetAttribute("CutsceneAt") or serverNow()
	local host = Creature.new("MustacheSheepp0")
	local noob = Creature.new("Sad noob")
	local cam = camera()
	local baseFov = cam.FieldOfView
	scanStoreLights()
	for _, effect in Lighting:GetChildren() do
		if effect:IsA("BlurEffect") then
			effect.Size = 0 -- the menu's blur, in case nobody pressed play
		elseif effect:IsA("DepthOfFieldEffect") then
			effect.Enabled = false -- it softens every close-up
		elseif effect:IsA("BloomEffect") then
			effect.Intensity = math.min(effect.Intensity, 0.6) -- or his face just glows white
			effect.Threshold = math.max(effect.Threshold, 1.4)
		end
	end
	for _, entry in loops do
		entry.target = 0
		entry.rate = 3
	end

	local cloneAura
	if host then
		host.size = 0.8
		host:place(CFrame.lookAt(MS0 + Vector3.new(0, 4.4, 0), Vector3.new(EYE.X, MS0.Y + 4.4, EYE.Z)))
		cloneAura = Creature.buildAura(host.model)
	end
	local flat = Vector3.new(1, 0, 1)
	local noobCF = CFrame.lookAt(NOOB0 + Vector3.new(0, 3, 0), Vector3.new(MS0.X, NOOB0.Y + 3, MS0.Z)) * CFrame.Angles(0, math.rad(-35), 0)
	if noob then
		noob:place(noobCF)
	end

	-- the vending machine's front, which will burst open, and its cold light
	local hinge = Vector3.new(VEND.X - 3.9, VEND.Y + 5.1, VEND.Z + 0.9)
	local door = Instance.new("Part")
	door.Name = "VendingDoor"
	door.Anchored = true
	door.CanCollide = false
	door.CanQuery = false
	door.Size = Vector3.new(7.8, 9.6, 0.3)
	door.Color = Color3.fromRGB(232, 232, 226)
	door.Material = Enum.Material.SmoothPlastic
	door.Transparency = 1
	local doorOffset = CFrame.new(3.9, 0, 0)
	door.CFrame = CFrame.new(hinge) * doorOffset
	door.Parent = workspace
	local void = Instance.new("Part")
	void.Name = "VendingVoid"
	void.Anchored = true
	void.CanCollide = false
	void.CanQuery = false
	void.Size = Vector3.new(7.2, 9, 0.1)
	void.Color = Color3.new(0, 0, 0)
	void.Material = Enum.Material.Neon
	void.Transparency = 1
	void.CFrame = CFrame.new(VEND.X, VEND.Y + 5.1, VEND.Z + 0.65)
	void.Parent = workspace
	local vendLamp = Instance.new("Part")
	vendLamp.Anchored = true
	vendLamp.CanCollide = false
	vendLamp.CanQuery = false
	vendLamp.Transparency = 1
	vendLamp.Size = Vector3.one * 0.2
	vendLamp.CFrame = CFrame.new(VEND + Vector3.new(0, 6.5, 2.4))
	vendLamp.Parent = workspace
	local vendLight = Instance.new("PointLight")
	vendLight.Color = Color3.fromRGB(190, 215, 255)
	vendLight.Range = 28
	vendLight.Brightness = 1.4
	vendLight.Shadows = true
	vendLight.Parent = vendLamp
	local vendBroken = false

	-- the market's lights die in waves behind him, far to near; the nearest last
	local order = table.clone(storeLights)
	table.sort(order, function(a, b)
		return (a.part.Position - MS0).Magnitude > (b.part.Position - MS0).Magnitude
	end)
	local nearest = {}
	local waves = { {}, {}, {}, {} }
	local per = max(1, math.ceil((#order - 3) / 4))
	for i, e in order do
		if i > #order - 3 then
			table.insert(nearest, e)
		else
			table.insert(waves[min(4, (i - 1) // per + 1)], e)
		end
	end
	local function killWave(w)
		for _, e in waves[w] do
			e.dead = true
		end
		play("Knock", { Volume = 0.9, PlaybackSpeed = 0.55 })
		play("Flicker", { Volume = 0.6 })
	end

	local function hostHead()
		local head = host and host:part("Head")
		return if head then head.Position else MS0 + Vector3.new(0, 6.6, 0)
	end

	local buzz
	local events = {
		{ 0.05, function()
			buzz = play("Buzz", { Volume = 0.5, Looped = true, PlaybackSpeed = 1.05 }, VEND + Vector3.new(0, 6, 1))
			play("Static", { Volume = 0.15, Looped = false })
		end },
		{ 1.3, function()
			stopSound(buzz)
			buzz = nil
			play("PowerDown", { Volume = 0.5, PlaybackSpeed = 1.6 }, VEND + Vector3.new(0, 6, 1))
		end },
		{ 1.7, function() play("Whisper", { Volume = 1, PlaybackSpeed = 0.75 }, MS0 + Vector3.new(0, 7, 0)) end },
		{ 2.5, function() say("MUSTACHESHEEPP0", "You read my letter.") end },
		{ 3.15, function()
			play("Heartbeat", { Volume = 0.9, Looped = false })
			cam:SetAttribute("VHSGlitch", os.clock())
			shake = max(shake, 0.5)
		end },
		{ 3.9, function() say("MUSTACHESHEEPP0", "I told you this place was safe... for a certain amount of time.") end },
		{ 4.3, function() killWave(1) end },
		{ 4.9, function() killWave(2) end },
		{ 5.5, function() killWave(3) end },
		{ 6.1, function() killWave(4) end },
		{ 6.6, function()
			say("MUSTACHESHEEPP0", "Time's up.")
			play("Growl", { Volume = 1.6, PlaybackSpeed = 0.7 }, hostHead())
			play("Heartbeat", { Volume = 1.2, Looped = false, PlaybackSpeed = 0.8 })
		end },
		{ 7.1, function()
			play("Static", { Volume = 0.6, Looped = false, PlaybackSpeed = 0.7 })
			play("Arc", { Volume = 0.7 }, hostHead())
			cam:SetAttribute("VHSGlitch", os.clock())
		end },
		{ 7.9, function() say("", "") end },
		{ 9.0, function() play("Scream", { Volume = 1.2, PlaybackSpeed = 0.6 }, MS0 + Vector3.new(0, 7, 0)) end },
		{ 12.0, function()
			play("Roar", { Volume = 2.4, PlaybackSpeed = 0.82 }, MS0 + Vector3.new(0, 12, 0))
			play("RoarAlt", { Volume = 1.6, PlaybackSpeed = 0.7 }, MS0 + Vector3.new(0, 12, 0))
			cam:SetAttribute("VHSGlitch", os.clock())
			for _, e in nearest do
				pop(e)
			end
			vendBroken = true
			sparks(VEND + Vector3.new(0, 9.6, 1.2), 30)
			play("Arc", { Volume = 1 }, VEND + Vector3.new(0, 9, 1))
		end },
		{ 13.6, function()
			play("NoobScream", { Volume = 1.4, PlaybackSpeed = 1.1 }, NOOB0 + Vector3.new(0, 4, 0))
			say("SAD NOOB", "No... NO!")
		end },
		{ 14.05, function() play("Whoosh", { Volume = 1.3, PlaybackSpeed = 0.9 }, NOOB0 + Vector3.new(0, 4, 0)) end },
		{ 14.5, function() play("BoneCrack2", { Volume = 1.2 }, NOOB0 + Vector3.new(0, 4, 0)) end },
		{ 15.2, function()
			play("Chomp", { Volume = 2 })
			play("Bite", { Volume = 2 })
			play("BoneBreak", { Volume = 1.6 })
			say("", "")
			if noob then
				noob:destroy()
				noob = nil
			end
		end },
		{ 15.6, function() play("Growl2", { Volume = 1.4, PlaybackSpeed = 0.7 }, hostHead()) end },
		{ 16.2, function()
			play("RoarAlt", { Volume = 2, PlaybackSpeed = 0.9 }, hostHead())
			cam:SetAttribute("VHSGlitch", os.clock())
			shake = max(shake, 1)
		end },
		{ 18.4, function()
			door.Transparency = 0
			void.Transparency = 0
			play("MetalBoom", { Volume = 1.8 }, VEND + Vector3.new(0, 5, 0))
			play("Creak", { Volume = 1.4, PlaybackSpeed = 1.5 }, VEND + Vector3.new(0, 5, 0))
			shake = max(shake, 1.4)
		end },
		{ 18.6, function() play("Whoosh", { Volume = 1.6, PlaybackSpeed = 0.7 }) end },
		{ 19.0, function() play("Roar", { Volume = 1.5, PlaybackSpeed = 0.75 }) end },
	}
	local nextEvent = 1
	local nextStep = 0
	local runPhase = 0
	local chargeFrom = nil
	local prevT = nil
	local lastCf = CFrame.lookAt(EYE, VEND + Vector3.new(0, 4.8, 0))

	cam.CameraType = Enum.CameraType.Scriptable
	hideLocalCharacter(true)

	RunService:BindToRenderStep("StoryCutscene", Enum.RenderPriority.Camera.Value + 20, function(dt)
		-- (for reviewing shots in Studio: set Story's DebugCutsceneT to hold the cutscene at that second)
		local t = story:GetAttribute("DebugCutsceneT") or (serverNow() - startAt)
		local now = os.clock()
		-- one-off moments (skip any that are long gone, e.g. joining late)
		while events[nextEvent] and events[nextEvent][1] <= t do
			if t - events[nextEvent][1] < 0.6 then
				events[nextEvent][2]()
			end
			nextEvent += 1
		end
		local cbar = smooth(between(t, 0, 0.6))
		barTop.Position = UDim2.fromScale(0, -0.12 + 0.12 * cbar)
		barBottom.Position = UDim2.fromScale(0, 1 - 0.12 * cbar)

		----------------------------------------------------------------- actors
		local p = morphAt(t)
		if host then
			host:transform(p)
			local f = host.features
			local eyeGlow = smooth(between(t, 7.05, 7.4))
			local beams = smooth(between(t, 7.1, 8.0)) * (if t > 12 and t < 13.2 then 1.7 else 1)
			host:updateFeatures(eyeGlow, beams, 1.6 * smooth(between(p, 0.5, 1)))
			if f then
				f.red.Brightness = 1.8 * max(p, eyeGlow * 0.35) * (0.7 + 0.3 * sin(now * 13))
				f.smoke.Rate = if t > 8.4 and t < 12 then 55 else 0
			end
			Creature.setAura(cloneAura, (1 + 0.7 * smooth(between(t, 6.4, 7.2))) * (1 - smooth(between(t, 8.4, 9.6))), now)
			local onAllFours = false
			if t < 7.9 then
				local tilt = 22 + 14 * smooth(between(t, 2.6, 4.4)) + (if t > 5.6 then sin(now * 31) * 3 else 0)
				poses.stand(host, t, tilt)
			elseif t < 8.4 then
				poses.stand(host, t, 36 + sin(now * 47) * 7) -- he shudders
			elseif t < 11.7 then
				poses.convulse(host, now, 0.55 + 0.45 * smooth(between(t, 8.4, 9.2)), smooth(between(t, 10.6, 11.6)))
			elseif t < 13.4 then
				poses.roar(host, now, smooth(between(t, 11.7, 12.05)))
			elseif t < 15.2 then
				-- it turns on the noob, lunges, grabs him and lifts him to its mouth
				local turn = smooth(between(t, 13.4, 13.8))
				local lunge = smooth(between(t, 14.0, 14.45))
				local lift = smooth(between(t, 14.5, 15.15))
				local away = ((MS0 - NOOB0) * flat).Unit
				local from = Vector3.new(MS0.X, host.root.Position.Y, MS0.Z)
				local target = Vector3.new(NOOB0.X, host.root.Position.Y, NOOB0.Z) + away * 4.2
				local pos = from:Lerp(target, lunge)
				local faceNoob = Vector3.new(NOOB0.X, pos.Y, NOOB0.Z)
				local facePlayer = Vector3.new(EYE.X, pos.Y, EYE.Z)
				host.root.CFrame = CFrame.lookAt(pos, facePlayer:Lerp(faceNoob, turn))
				poses.grab(host, lunge, lift)
				if noob then
					if t >= 14.5 then
						-- in its claw, then up to its mouth
						local hand = host:part("RightHand")
						local head = host:part("Head")
						if hand and head then
							local held = (hand.CFrame * CFrame.new(0, -1.6, -0.6)).Position
							local mouth = (head.CFrame * CFrame.new(0, -head.Size.Y * 0.35, -head.Size.Z * 0.5 - 1.5)).Position
							local pos = held:Lerp(mouth, smooth(between(t, 14.7, 15.15)))
							noob.root.CFrame = CFrame.new(pos) * head.CFrame.Rotation * CFrame.Angles(math.rad(-70), 0, math.rad(20 * sin(now * 11)))
						end
						poses.noob(noob, now, 1)
					else
						local back = smooth(between(t, 13.5, 14.3))
						noob.root.CFrame = noobCF + ((NOOB0 - MS0) * flat).Unit * 1.6 * back
						poses.noob(noob, now, back)
					end
				end
			elseif t < 16.6 then
				-- hunched over what's left of him... then it turns to you
				local pos = host.root.Position
				local turnBack = smooth(between(t, 15.9, 16.35))
				local look = Vector3.new(NOOB0.X, pos.Y, NOOB0.Z):Lerp(Vector3.new(EYE.X, pos.Y, EYE.Z), turnBack)
				if (look - pos).Magnitude > 0.1 then
					host.root.CFrame = CFrame.lookAt(pos, look)
				end
				if t < 16.2 then
					poses.hunch(host, now)
					host.jaw = 0.3 + 0.4 * abs(sin(now * 9))
				else
					poses.roar(host, now, 0.65 * smooth(between(t, 16.2, 16.4)))
				end
			else
				-- the charge, on all fours
				if not chargeFrom then
					chargeFrom = host.root.Position
				end
				local charge = between(t, 16.6, 18.5)
				local goal = Vector3.new(EYE.X, chargeFrom.Y, EYE.Z + 6.5)
				local pos = chargeFrom:Lerp(goal, charge ^ 1.25)
				local y = host.root.Position.Y
				host.root.CFrame = CFrame.lookAt(Vector3.new(pos.X, y, pos.Z), Vector3.new(EYE.X, y, EYE.Z))
				runPhase = (runPhase + dt * 2.1) % 1
				poses.gallop(host, runPhase)
				onAllFours = true
				if now >= nextStep and t < 18.5 then
					nextStep = now + 0.24
					play("Footstep", { Volume = 2.2, PlaybackSpeed = rng:NextNumber(0.68, 0.78) }, host.root.Position - Vector3.new(0, 4, 0))
					shake = max(shake, 0.55)
				end
			end
			host:ground(FLOOR, 0.5, onAllFours)
		end
		if noob and t < 13.4 then
			poses.noob(noob, now, 0)
		end

		-- the transformation lurches: crack, shake, glitch
		for i, snap in SNAPS do
			if prevT and prevT < snap[1] and t >= snap[1] then
				play(if i % 3 == 0 then "BoneBreak" elseif i % 2 == 0 then "BoneCrack2" else "BoneCrack", { Volume = 1.6, PlaybackSpeed = rng:NextNumber(0.8, 1.1) }, MS0 + Vector3.new(0, 6, 0))
				shake = max(shake, 0.9)
				cam:SetAttribute("VHSGlitch", now)
				vendLight.Brightness = 3
			end
		end
		if prevT and prevT < 12 and t >= 12 then
			shake = 1.7
		end
		prevT = t

		----------------------------------------------------------------- lights
		local dip = 0
		if t > 3.4 and t < 11.7 and rng:NextNumber() < 0.05 then
			dip = -rng:NextNumber(0.6, 1.6)
		end
		local lift = 0
		if t >= 12 and t < 12.2 then
			lift = 0.9
		elseif t >= 12.2 then
			lift = 0.12
		end
		extraExposure = lerp(extraExposure, lift + dip, 0.5)
		if vendBroken then
			vendLight.Brightness = if rng:NextNumber() < 0.12 then 0 else 0.55
		else
			vendLight.Brightness = lerp(vendLight.Brightness, 1.4 + (if rng:NextNumber() < 0.04 then -1.2 else 0), 0.3)
		end
		cam:SetAttribute("VHSInterference", clamp(0.08 + 0.3 * p + (if t > 16.6 then 0.15 else 0), 0, 0.55))

		----------------------------------------------------------------- screen
		local red = 0
		if t >= 12 and t < 12.4 then
			red = 0.35 * (1 - between(t, 12, 12.4))
		elseif t >= 15.45 and t < 15.95 then
			red = 0.6 * (1 - between(t, 15.45, 15.95))
		end
		flash.BackgroundTransparency = 1 - red
		local staticAlpha = 0
		if t >= 15.2 and t < 15.45 then
			staticAlpha = 0.85
		elseif t >= 18.4 and t < 18.55 then
			staticAlpha = 0.5
		elseif t >= 18.9 then
			staticAlpha = 0.35 + 0.55 * between(t, 18.9, 19.6)
		end
		static.ImageTransparency = 1 - staticAlpha
		local black = smooth(between(t, 19.15, 19.6))
		if t >= 15.2 and t < 15.45 then
			black = 1 -- the bite
		end
		blackout.BackgroundTransparency = 1 - black

		----------------------------------------------------------------- camera
		local cf
		local fov = 70
		if t < 1.5 then
			-- at the vending machine, humming
			local k = smooth(between(t, 0, 1.5))
			cf = CFrame.lookAt(EYE + Vector3.new(0, 0, -0.6 * k), VEND + Vector3.new(0, 4.8, 0))
			fov = 70 - 4 * k
		elseif t < 3.6 then
			-- turning round. he's right there
			local k = smooth(between(t, 1.5, 3.4))
			cf = CFrame.new(EYE + Vector3.new(0, 0, -0.6)) * CFrame.Angles(0, math.pi * (k ^ 1.25), 0) * CFrame.Angles(lerp(-0.02, 0.1, k), 0, 0)
			fov = 66
		elseif t < 6.4 then
			-- closer; the lights go out behind him
			local k = smooth(between(t, 3.6, 6.4))
			local from = (MS0 + Vector3.new(2.6, 6.2, -10)):Lerp(MS0 + Vector3.new(1.3, 6.4, -6.6), k)
			cf = CFrame.lookAt(from, hostHead() - Vector3.new(0, 0.6, 0))
			fov = 55
		elseif t < 8.2 then
			-- "Time's up." the room stretches away behind his face
			local k = smooth(between(t, 6.4, 8.1))
			local head = hostHead()
			local dist = lerp(3.2, 11, k)
			fov = math.deg(2 * math.atan(math.tan(math.rad(36)) * 3.2 / dist))
			cf = CFrame.lookAt(head + Vector3.new(0.15, 0.05, -dist), head)
		elseif t < 9.45 then
			-- low and wide as he folds over and starts to break
			local k = smooth(between(t, 8.2, 9.45))
			local a = math.rad(lerp(-35, -15, k))
			cf = CFrame.lookAt(Vector3.new(MS0.X + math.sin(a) * 15, FLOOR + 1.4, MS0.Z - math.cos(a) * 15), Vector3.new(MS0.X, FLOOR + lerp(5, 6, k), MS0.Z))
			fov = 62
		elseif t < 10.5 then
			-- close on his face: the grinning mask comes away and there's nothing kind underneath
			local head = hostHead()
			local k = between(t, 9.45, 10.5)
			cf = CFrame.lookAt(head + Vector3.new(lerp(0.9, 0.6, k), lerp(-0.6, -0.2, k), lerp(-4.2, -3.4, k)), head)
			fov = 52
		elseif t < 12.0 then
			-- from where you stand, looking up as he rises
			local k = smooth(between(t, 10.5, 12.0))
			cf = CFrame.lookAt(EYE + Vector3.new(1.5, -1.0, 0.5), Vector3.new(MS0.X, lerp(FLOOR + 7, hostHead().Y - 1, k), MS0.Z))
			fov = 68
		elseif t < 13.4 then
			-- the roar, from the floor at its feet
			local k = smooth(between(t, 12.0, 13.4))
			cf = CFrame.lookAt(Vector3.new(MS0.X - 2.2, FLOOR + 1.4, MS0.Z - lerp(7.5, 6.5, k)), hostHead() - Vector3.new(0, 2, 0))
			fov = 80
		elseif t < 15.2 then
			-- the noob
			local mid = (MS0 + NOOB0) * 0.5
			local k = smooth(between(t, 13.4, 15.2))
			cf = CFrame.lookAt(mid + Vector3.new(lerp(-21, -18, k), lerp(8.5, 10, k), lerp(-7, -4, k)), mid + Vector3.new(0, lerp(5.5, 10.5, k), 0))
			fov = 62
		elseif t < 15.45 then
			cf = lastCf -- the bite: black
		elseif t < 16.6 then
			-- what's left; then it turns to you
			local k = smooth(between(t, 15.45, 16.6))
			cf = CFrame.lookAt(EYE + Vector3.new(1.2, -0.4, 0), hostHead():Lerp(host and host.root.Position or MS0, 0.3))
			fov = lerp(58, 52, k)
		elseif t < 18.4 then
			-- it comes for you
			local back = smooth(between(t, 17.4, 18.4))
			cf = CFrame.lookAt(EYE - Vector3.new(0, 0, 2.6 * back), hostHead():Lerp(EYE + Vector3.new(0, -1, 10), 0.25))
			fov = lerp(66, 58, between(t, 16.6, 18.4))
		elseif t < 18.65 then
			-- whip round: the vending machine has burst open behind you
			local k = smooth(between(t, 18.4, 18.65))
			cf = CFrame.new(EYE - Vector3.new(0, 0, 2.6)) * CFrame.Angles(0, math.pi * (1 - k), 0) * CFrame.Angles(-0.05, 0, 0)
			fov = 76
		else
			-- pulled in
			local k = between(t, 18.65, 19.6)
			local pos = (EYE - Vector3.new(0, 0, 2.6)):Lerp(VEND + Vector3.new(0, 4.8, 0.78), smooth(k))
			cf = CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(25) * k * k)
			fov = lerp(76, 105, k)
		end
		lastCf = cf
		-- the door swings open
		local open = smooth(between(t, 18.45, 18.7))
		door.CFrame = CFrame.new(hinge) * CFrame.Angles(0, -math.rad(105) * open, 0) * doorOffset

		shake *= math.exp(-5 * dt)
		local jolt = shake * 0.03
		cf *= CFrame.Angles((rng:NextNumber() - 0.5) * jolt * 2, (rng:NextNumber() - 0.5) * jolt * 2, (rng:NextNumber() - 0.5) * jolt)
		-- (from the whip-round on, the shot is meant to go into the vending machine)
		cam.CFrame = if t < 18.4 then guardCamera(cf) else cf
		cam.FieldOfView = fov

		if t >= CUT_END then
			RunService:UnbindFromRenderStep("StoryCutscene")
			if host then
				host:destroy()
			end
			if noob then
				noob:destroy()
			end
			door:Destroy()
			void:Destroy()
			vendLamp:Destroy()
			say("", "")
			extraExposure = 0
			flash.BackgroundTransparency = 1
			cam.FieldOfView = baseFov
			cam.CameraType = Enum.CameraType.Custom
			hideLocalCharacter(false)
			barTop.Position = UDim2.fromScale(0, -0.12)
			barBottom.Position = UDim2.fromScale(0, 1)
			blackout.BackgroundTransparency = 0 -- the tunnel (Chase) fades back in
			cutsceneRunning = false
			ProximityPromptService.Enabled = true
			task.delay(8, function()
				if not chaseActive and not cutsceneRunning then
					blackout.BackgroundTransparency = 1
					static.ImageTransparency = 1
				end
			end)
		end
	end)
end

----------------------------------------------------------------------
-- The chase (its own module), sharing this screen
----------------------------------------------------------------------

local chaseCtx = {
	ui = ui,
	play = play,
	stopSound = stopSound,
	sparks = sparks,
	flash = flash,
	static = static,
	blackout = blackout,
	centerText = centerText,
	centerSub = centerSub,
	say = say,
	label = label,
	setActive = function(active)
		chaseActive = active
	end,
	isCutscene = function()
		return cutsceneRunning
	end,
}
task.spawn(function()
	local ok, Chase = pcall(require, story:WaitForChild("Chase"))
	if ok and Chase then
		Chase.init(chaseCtx)
	else
		warn("[Story] chase failed to load: " .. tostring(Chase))
	end
end)

----------------------------------------------------------------------
-- Follow the story
----------------------------------------------------------------------

local lastPhase = nil
local function onPhase()
	local phase = phaseNow()
	if phase == lastPhase then
		return
	end
	local previous = lastPhase
	lastPhase = phase
	scanStoreLights()
	if phase == "Warned" and previous == "MetHost" then
		-- after the noob's warning: a dull thud and the camcorder look comes back
		play("PowerDown", { Volume = 0.8, PlaybackSpeed = 0.7 })
		camera():SetAttribute("VHSGlitch", os.clock())
	elseif phase == "Confronting" then
		nearPopDone = false
		play("Whisper", { Volume = 0.5, PlaybackSpeed = 0.6 })
	elseif phase == "Cutscene" then
		task.spawn(runCutscene)
	elseif phase == "Chase" then
		for _, entry in loops do
			entry.target = 0
			entry.rate = 6
		end
	end
end
story:GetAttributeChangedSignal("Phase"):Connect(onPhase)
task.defer(onPhase)

RunService.RenderStepped:Connect(function(dt)
	local now = os.clock()
	local phase = phaseNow()
	local t = phaseTime()
	if static.ImageTransparency < 1 then
		static.Position = UDim2.fromOffset(-rng:NextInteger(0, 255), -rng:NextInteger(0, 95))
	end
	updateTasks(phase, now)
	local blackoutActive = false
	if phase ~= "Chase" then
		blackoutActive = updateMarket(phase, t, now, dt)
	end
	updateAmbience(phase, t, now, blackoutActive)
	updateLoops(dt)
	updateHost(phase, t, now, dt, blackoutActive)
end)
