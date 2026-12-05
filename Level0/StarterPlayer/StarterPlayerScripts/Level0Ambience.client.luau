-- Level 0 ambience (client): small things that make the place feel wrong. All local, nothing
-- here affects gameplay or other players.
--   * Faulty tubes (attribute "Faulty" set by the server's Level0World) stutter, pulse or barely
--     cling to life, and buzz at their own pitch when you're near.
--   * Clocks don't agree: stopped, running backwards, racing, or changing while you look away.
--   * TVs hiss static, a forgotten camera's REC light blinks.
--   * The B-1 corridor loops: a few times you come round the corner into the same stretch again.
--   * Rooms sound like their size (reverb), and now and then something knocks, clanks, drips
--     or walks somewhere you can't see. Sometimes a sound repeats exactly.
--   * Announcements over speakers that aren't there (Remotes.PA) and the level-wide events
--     (EventSilence / EventWave / EventTimeSkip attributes on ReplicatedStorage.Level0).
--   * Name tags over teammates (and over anything else wearing a teammate's name).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local level0 = ReplicatedStorage:WaitForChild("Level0")
local Lights = require(level0:WaitForChild("Lights"))
local sounds = level0:WaitForChild("Sounds")
local remotes = level0:WaitForChild("Remotes")

local OSD_FONT = Font.new("rbxasset://fonts/families/Inconsolata.json", Enum.FontWeight.Bold)
local OSD = Color3.fromRGB(242, 242, 232)
local rng = Random.new()

local function serverNow()
	return workspace:GetServerTimeNow()
end

local function rootPosition()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root then root.Position else workspace.CurrentCamera.CFrame.Position
end

local holderFolder = Instance.new("Folder")
holderFolder.Name = "AmbienceSounds"
holderFolder.Parent = workspace

local function soundAt(name, position, volume, speed, rolloff, duration)
	local t = sounds:FindFirstChild(name) or ReplicatedStorage.ScrapMonster.Sounds:FindFirstChild(name)
	if not t then
		return nil
	end
	local holder = Instance.new("Part")
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.new(0.2, 0.2, 0.2)
	holder.Position = position
	holder.Parent = holderFolder
	local s = t:Clone()
	s.Volume = volume
	s.PlaybackSpeed = speed or 1
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = 6
	s.RollOffMaxDistance = rolloff or 140
	s.Parent = holder
	s:Play()
	task.delay(duration or 10, function()
		holder:Destroy()
	end)
	return s
end

----------------------------------------------------------------------
-- Faulty tubes
----------------------------------------------------------------------

local faulty = {} -- list of { entry, mode, nextChange, on, phase, buzz }
local UserInputService = game:GetService("UserInputService")
task.spawn(function()
	while not Lights.ready do
		task.wait(0.5)
	end
	-- Phones and tablets: a thousand shadow-casting ceiling lights is a lot for a mobile GPU.
	-- They keep their light, just not their shadows (your flashlight still casts them).
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		for i, entry in Lights.entries do
			if entry.light then
				entry.light.Shadows = false
			end
			if i % 400 == 0 then
				task.wait()
			end
		end
	end
	for _, entry in Lights.entries do
		local host = entry.part or (entry.light and entry.light.Parent)
		local mode = host and host:GetAttribute("Faulty")
		if mode then
			entry.pinned = true -- the ambient flicker and hallucinations leave it alone
			table.insert(faulty, { entry = entry, mode = mode, nextChange = 0, on = true, phase = rng:NextNumber(0, 6), pitch = rng:NextNumber(0.75, 1.3) })
		end
	end
end)

local buzzes = {}
local REDUCED_TUBE_LEVEL = 0.45 -- Below the Lights module’s dim threshold for neon faces.
local function updateFaulty(now, me)
	local reduced = player:GetAttribute("ReducedEffects") == true
	local nearest = {}
	for _, f in faulty do
		local p = f.entry.position
		local d = Vector2.new(p.X - me.X, p.Z - me.Z).Magnitude
		if reduced and not f.reduced then
			f.previousOverride = f.entry.override
			f.reduced = true
			Lights.setOverride(f.entry, REDUCED_TUBE_LEVEL)
		elseif not reduced and f.reduced then
			f.reduced = false
			Lights.setOverride(f.entry, f.previousOverride)
		end
		if d < 90 then
			local level = 1
			if reduced then
				level = REDUCED_TUBE_LEVEL
			elseif f.mode == 2 then
				level = 0.35 + 0.65 * (math.sin(now * 1.7 + f.phase) * 0.5 + 0.5) ^ 2
			else
				if now >= f.nextChange then
					if f.mode == 1 then
						f.on = not f.on or rng:NextNumber() < 0.3
						f.nextChange = now + (if f.on then rng:NextNumber(0.3, 3.5) else rng:NextNumber(0.04, 0.22))
					else
						f.on = not f.on and rng:NextNumber() < 0.7
						f.nextChange = now + (if f.on then rng:NextNumber(0.06, 0.5) else rng:NextNumber(1, 6))
					end
				end
				level = if f.on then 1 else 0.05
			end
			f.level = level
			Lights.setOverride(f.entry, level)
			if d < 40 then
				table.insert(nearest, { f = f, d = d })
			end
		end
	end
	table.sort(nearest, function(a, b)
		return a.d < b.d
	end)
	-- the two closest buzz, each at its own pitch
	local want = {}
	for i = 1, math.min(2, #nearest) do
		want[nearest[i].f] = true
	end
	for f, s in buzzes do
		if not want[f] then
			s.Parent:Destroy()
			buzzes[f] = nil
		end
	end
	for f in want do
		if not buzzes[f] then
			buzzes[f] = soundAt("Buzz", f.entry.position, 0, f.pitch, 45, 100000)
		end
		local s = buzzes[f]
		if s then
			s.Volume = 0.45 * (f.level or 1) * Lights.power
		end
	end
end

----------------------------------------------------------------------
-- Clocks, televisions, the camera's REC light
----------------------------------------------------------------------

local clockSkip = 0
local jumpy = {} -- [clock] = shown seconds

local function secondsNow()
	local t = DateTime.now():ToLocalTime()
	return t.Hour * 3600 + t.Minute * 60 + t.Second + (os.clock() % 1)
end

local function setHands(clock, seconds)
	local pivot = clock:GetAttribute("Pivot")
	if typeof(pivot) ~= "CFrame" then
		return
	end
	local hands = { HourHand = (seconds / 43200) % 1, MinuteHand = (seconds / 3600) % 1, SecondHand = (math.floor(seconds) / 60) % 1 }
	for name, fraction in hands do
		local hand = clock:FindFirstChild(name)
		if hand then
			local length = hand:GetAttribute("Length") or 0.8
			local z = if name == "HourHand" then 0 elseif name == "MinuteHand" then -0.02 else -0.04
			hand.CFrame = pivot * CFrame.Angles(0, 0, fraction * math.pi * 2) * CFrame.new(0, length / 2, z)
		end
	end
end

local function onScreen(position)
	local _, visible = workspace.CurrentCamera:WorldToViewportPoint(position)
	return visible
end

local function updateClocks(me)
	local base = secondsNow()
	local elapsed = os.clock()
	for _, clock in CollectionService:GetTagged("Level0Clock") do
		local face = clock.PrimaryPart
		if face and (face.Position - me).Magnitude < 70 then
			local mode = clock:GetAttribute("Mode")
			local offset = clock:GetAttribute("Offset") or 0
			local shown
			if mode == "stopped" then
				shown = offset
			elseif mode == "backward" then
				shown = offset - elapsed
			elseif mode == "fast" then
				shown = offset + elapsed * 45
			elseif mode == "wrong" then
				shown = base + offset
			elseif mode == "jumpy" then
				if not jumpy[clock] or not onScreen(face.Position) then
					if not jumpy[clock] or rng:NextNumber() < 0.02 then
						jumpy[clock] = rng:NextNumber(0, 43200)
					end
				end
				shown = jumpy[clock] + (elapsed % 60)
			else
				shown = base
			end
			setHands(clock, shown + clockSkip)
		end
	end
end

local blinkOn = true
local function updateScreens(now, me)
	local reduced = player:GetAttribute("ReducedEffects") == true
	for _, screen in CollectionService:GetTagged("StaticScreen") do
		if (screen.Position - me).Magnitude < 60 then
			local static = screen:FindFirstChild("Static", true)
			if static and not reduced then
				static.Position = UDim2.fromOffset(-rng:NextInteger(0, 127), -rng:NextInteger(0, 63))
			end
			local glow = screen:FindFirstChildOfClass("SurfaceLight")
			if glow then
				glow.Brightness = if reduced then 0.8 else 0.5 + rng:NextNumber() * 0.6
			end
		end
	end
	local on = (now % 1.2) < 0.7
	if on ~= blinkOn then
		blinkOn = on
		for _, light in CollectionService:GetTagged("BlinkLight") do
			light.Transparency = if on then 0 else 0.9
		end
	end
end

----------------------------------------------------------------------
-- The corridor that loops (B-1)
----------------------------------------------------------------------

local loopsLeft = rng:NextInteger(3, 5)
local loopsDone = 0
local inLoop = false
local loopNote = nil

local function updateLoop()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local here = false
	for _, loop in CollectionService:GetTagged("Level0Loop") do
		local origin = loop:GetAttribute("LoopOrigin")
		local cell = loop:GetAttribute("LoopCell")
		local shift = loop:GetAttribute("LoopShift")
		if typeof(origin) == "Vector3" and typeof(shift) == "Vector3" then
			local rel = root.Position - origin
			local i = math.floor((rel.X + cell / 2) / cell)
			local j = math.floor((rel.Z + cell / 2) / cell)
			if rel.Y > -6 and rel.Y < 20 and i >= -1 and i <= 13 and j >= -1 and j <= 12 then
				here = true
				-- third leg: back you go, a stretch earlier, seamlessly
				if loopsLeft > 0 and i >= 8 and j >= 9 then
					character:PivotTo(character:GetPivot() - shift)
					loopsLeft -= 1
					loopsDone += 1
					for _, d in loop:GetDescendants() do
						if d:IsA("PointLight") then
							d.Brightness = 1.4 * (0.8 ^ loopsDone)
						end
					end
					if loopsDone == 2 then
						soundAt("Whisper" .. rng:NextInteger(2, 5), root.Position + root.CFrame.LookVector * -3, 0.6, 1, 30, 8)
					elseif loopsDone == 3 and not loopNote then
						-- writing that wasn't there the first time round
						loopNote = Instance.new("Part")
						loopNote.Anchored = true
						loopNote.CanCollide = false
						loopNote.CanQuery = false
						loopNote.CanTouch = false
						loopNote.Transparency = 1
						loopNote.Size = Vector3.new(8, 2, 0.05)
						loopNote.CFrame = CFrame.new(origin + Vector3.new(4 * cell + cell / 2 - 0.05, 6, 5 * cell)) * CFrame.Angles(0, math.rad(-90), 0)
						loopNote.Parent = holderFolder
						local gui = Instance.new("SurfaceGui")
						gui.Face = Enum.NormalId.Front
						gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
						gui.PixelsPerStud = 40
						gui.Parent = loopNote
						local t = Instance.new("TextLabel")
						t.BackgroundTransparency = 1
						t.Size = UDim2.fromScale(1, 1)
						t.TextScaled = true
						t.Text = "YOU'VE BEEN HERE BEFORE"
						t.FontFace = Font.fromEnum(Enum.Font.PermanentMarker)
						t.TextColor3 = Color3.fromRGB(70, 24, 18)
						t.Parent = gui
					end
					if loopsLeft == 0 then
						workspace.CurrentCamera:SetAttribute("VHSGlitch", os.clock())
					end
				end
			end
		end
	end
	if inLoop and not here then
		-- left the corridor: next time it loops again (a different number of times)
		loopsLeft = rng:NextInteger(3, 5)
		loopsDone = 0
		if loopNote then
			loopNote:Destroy()
			loopNote = nil
		end
		for _, loop in CollectionService:GetTagged("Level0Loop") do
			for _, d in loop:GetDescendants() do
				if d:IsA("PointLight") then
					d.Brightness = 1.4
				end
			end
		end
	end
	inLoop = here
end

----------------------------------------------------------------------
-- Reverb that matches the room
----------------------------------------------------------------------

local reverbParams = RaycastParams.new()
reverbParams.FilterType = Enum.RaycastFilterType.Include
reverbParams.RespectCanCollide = true
local reverbTargets = {}
local currentReverb = nil

local function updateReverb()
	table.clear(reverbTargets)
	for _, name in { "Map", "Level0World" } do
		local f = workspace:FindFirstChild(name)
		if f then
			table.insert(reverbTargets, f)
		end
	end
	reverbParams.FilterDescendantsInstances = reverbTargets
	local origin = workspace.CurrentCamera.CFrame.Position
	local total, count = 0, 0
	for k = 0, 5 do
		local a = k / 6 * math.pi * 2
		local hit = workspace:Raycast(origin, Vector3.new(math.cos(a), 0, math.sin(a)) * 260, reverbParams)
		total += if hit then hit.Distance else 260
		count += 1
	end
	local up = workspace:Raycast(origin, Vector3.new(0, 300, 0), reverbParams)
	local height = if up then up.Distance else 300
	local avg = total / count
	local reverb
	if height > 60 then
		reverb = Enum.ReverbType.Arena
	elseif avg < 14 then
		reverb = Enum.ReverbType.Bathroom
	elseif avg < 30 then
		reverb = Enum.ReverbType.Room
	elseif avg < 70 then
		reverb = Enum.ReverbType.Hallway
	elseif avg < 150 then
		reverb = Enum.ReverbType.Auditorium
	else
		reverb = Enum.ReverbType.Hangar
	end
	if reverb ~= currentReverb then
		currentReverb = reverb
		SoundService.AmbientReverb = reverb
	end
end

----------------------------------------------------------------------
-- Sounds from somewhere you can't see
----------------------------------------------------------------------

local ONE_SHOTS = {
	{ name = "Footsteps", volume = 0.35, speed = { 0.85, 1 }, duration = 2.2, weight = 1.2 },
	{ name = "PipeBang", volume = 0.4, speed = { 0.55, 0.8 }, duration = 3, weight = 1 },
	{ name = "MetalHit", volume = 0.3, speed = { 0.5, 0.7 }, duration = 4, weight = 0.8 },
	{ name = "Machine", volume = 0.25, speed = { 0.7, 0.9 }, duration = 6, weight = 0.6 },
	{ name = "Drip", volume = 0.35, speed = { 0.9, 1.1 }, duration = 6, weight = 0.8 },
	{ name = "DoorCreak", volume = 0.35, speed = { 0.6, 0.8 }, duration = 4, weight = 0.7 },
	{ name = "Knock", volume = 0.35, speed = { 0.7, 0.85 }, duration = 3, weight = 0.6 },
}
local occludeParams = RaycastParams.new()
occludeParams.FilterType = Enum.RaycastFilterType.Include
occludeParams.RespectCanCollide = true
local nextOneShot = os.clock() + rng:NextNumber(20, 40)

local function playOneShot(now)
	local sanity = level0:GetAttribute("Sanity") or 100
	nextOneShot = now + rng:NextNumber(22, 55) * (0.45 + 0.55 * sanity / 100)
	local map = workspace:FindFirstChild("Map")
	if not map then
		return
	end
	occludeParams.FilterDescendantsInstances = { map }
	local me = rootPosition()
	local total = 0
	for _, s in ONE_SHOTS do
		total += s.weight
	end
	local roll = rng:NextNumber(0, total)
	local pick = ONE_SHOTS[1]
	for _, s in ONE_SHOTS do
		roll -= s.weight
		if roll <= 0 then
			pick = s
			break
		end
	end
	for _ = 1, 8 do
		local a = rng:NextNumber(0, math.pi * 2)
		local d = rng:NextNumber(30, 85)
		local point = me + Vector3.new(math.cos(a) * d, rng:NextNumber(0, 4), math.sin(a) * d)
		-- somewhere you can't see it: behind a wall
		if workspace:Raycast(me + Vector3.new(0, 2, 0), point - me, occludeParams) then
			local speed = rng:NextNumber(pick.speed[1], pick.speed[2])
			soundAt(pick.name, point, pick.volume, speed, 160, pick.duration + 2)
			-- ...and sometimes, exactly the same sound again
			if rng:NextNumber() < 0.15 then
				task.delay(rng:NextNumber(2, 4), function()
					soundAt(pick.name, point, pick.volume, speed, 160, pick.duration + 2)
				end)
			end
			return
		end
	end
end

----------------------------------------------------------------------
-- Announcements and level-wide events
----------------------------------------------------------------------

local paGui = Instance.new("ScreenGui")
paGui.Name = "Level0PA"
paGui.IgnoreGuiInset = true
paGui.ResetOnSpawn = false
paGui.DisplayOrder = 6
paGui.Parent = playerGui
local paLabel = Instance.new("TextLabel")
paLabel.BackgroundColor3 = Color3.new(0, 0, 0)
paLabel.BackgroundTransparency = 1
paLabel.AnchorPoint = Vector2.new(0.5, 1)
paLabel.Position = UDim2.fromScale(0.5, 0.8)
paLabel.Size = UDim2.fromScale(0.62, 0.07)
paLabel.FontFace = OSD_FONT
paLabel.TextScaled = true
paLabel.TextWrapped = true
paLabel.TextColor3 = Color3.fromRGB(255, 224, 150)
paLabel.TextStrokeTransparency = 0.5
paLabel.TextTransparency = 1
paLabel.Text = ""
paLabel.Parent = paGui
local paToken
local currentSounds = {}
local function stopPA()
	paToken = nil
	paLabel.TextTransparency = 1
	for _, sound in currentSounds do sound:Destroy() end
	table.clear(currentSounds)
end
player.CharacterRemoving:Connect(stopPA)
local function danger()
	local state = level0:GetAttribute("ExitState")
	if state == "OPENING" or state == "OPEN" then return true end
	for _, m in CollectionService:GetTagged("ScrapMonster") do
		local mood = m:GetAttribute("State")
		if mood == "Chase" or mood == "Spot" then return true end
	end
	return false
end
remotes.PA.OnClientEvent:Connect(function(text)
	if typeof(text) ~= "string" or danger() then return end
	stopPA()
	local token = {}
	paToken = token
	local nearest, distance = nil, 180
	local pos = rootPosition()
	for _, face in CollectionService:GetTagged("Level0PASpeaker") do
		local d = (face.Position - pos).Magnitude
		if d < distance then nearest, distance = face, d end
	end
	if nearest then
		for _, name in {"Chime","Static"} do
			local template = sounds:FindFirstChild(name) or ReplicatedStorage.ScrapMonster.Sounds:FindFirstChild(name)
			if template then
				local sound = template:Clone()
				sound.Volume = if name == "Static" then .09 else .22
				sound.PlaybackSpeed = .88
				sound.Looped = name == "Static"
				sound.RollOffMinDistance = 8
				sound.RollOffMaxDistance = 180
				sound.Parent = nearest
				table.insert(currentSounds,sound)
				sound:Play()
			end
		end
	end
	paLabel.Text = "◄ " .. text .. " ►"
	paLabel.TextTransparency = .05
	local untilTime = os.clock() + 4 + utf8.len(text) * .035
	while paToken == token and os.clock() < untilTime and not danger() do task.wait(.2) end
	if paToken == token then stopPA() end
end)

-- a wave of lights dying, sweeping out from somewhere
local waveTouched = {}
local wavePassed = nil
local function updateWave(me)
	local raw = level0:GetAttribute("EventWave")
	if typeof(raw) ~= "string" then
		return
	end
	local parts = string.split(raw, ",")
	local start, x, z = tonumber(parts[1]), tonumber(parts[2]), tonumber(parts[3])
	if not (start and x and z) then
		return
	end
	local t = serverNow() - start
	local speed, band = 85, 40
	local radius = t * speed
	if t < 0 or t > 24 then
		if next(waveTouched) then
			for entry in waveTouched do
				Lights.setOverride(entry, 1)
			end
			table.clear(waveTouched)
		end
		return
	end
	local myD = Vector2.new(me.X - x, me.Z - z).Magnitude
	if wavePassed ~= raw and radius >= myD then
		wavePassed = raw
		soundAt("PowerDown", me + Vector3.new(0, 8, 0), 0.8, 0.8, 60, 4)
	end
	for _, entry in Lights.near(me, 110) do
		if not entry.pinned then
			local d = Vector2.new(entry.position.X - x, entry.position.Z - z).Magnitude
			local dark = d < radius and d > radius - band
			if dark then
				waveTouched[entry] = true
				Lights.setOverride(entry, 0.04)
			elseif waveTouched[entry] then
				waveTouched[entry] = nil
				Lights.setOverride(entry, 1)
			end
		end
	end
end

local lastSkip = level0:GetAttribute("EventTimeSkip")
level0:GetAttributeChangedSignal("EventTimeSkip"):Connect(function()
	local at = level0:GetAttribute("EventTimeSkip")
	if at ~= lastSkip and typeof(at) == "number" and serverNow() - at < 5 then
		lastSkip = at
		clockSkip += rng:NextNumber(1800, 5400)
		table.clear(jumpy)
		workspace.CurrentCamera:SetAttribute("VHSTimeSkip", os.clock())
		workspace.CurrentCamera:SetAttribute("VHSGlitch", os.clock())
	end
end)

----------------------------------------------------------------------
-- Name tags (teammates, and anything wearing a teammate's name)
----------------------------------------------------------------------

local tags = {} -- [Model] = BillboardGui
local tagParams = RaycastParams.new()
tagParams.FilterType = Enum.RaycastFilterType.Include
tagParams.RespectCanCollide = true

local function makeTag(model, name)
	local head = model:FindFirstChild("Head")
	if not head then
		return nil
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "Level0NameTag"
	gui.Adornee = head
	gui.Size = UDim2.fromOffset(160, 22)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 2.1, 0)
	gui.AlwaysOnTop = false
	gui.MaxDistance = 48
	gui.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.FontFace = OSD_FONT
	label.TextScaled = true
	label.TextColor3 = OSD
	label.TextStrokeTransparency = 0.6
	label.TextTransparency = 0.25
	label.Text = name
	label.Parent = gui
	gui.Parent = head
	return gui
end

local function updateTags()
	local wanted = {}
	for _, p in Players:GetPlayers() do
		if p ~= player and p.Character then
			wanted[p.Character] = p.DisplayName
		end
	end
	for _, mimic in CollectionService:GetTagged("Mimic") do
		local name = mimic:GetAttribute("DisplayName")
		if typeof(name) == "string" then
			wanted[mimic] = name
		end
	end
	for model, gui in tags do
		if not wanted[model] or not gui.Parent then
			gui:Destroy()
			tags[model] = nil
		end
	end
	local map = workspace:FindFirstChild("Map")
	tagParams.FilterDescendantsInstances = if map then { map } else {}
	local eye = workspace.CurrentCamera.CFrame.Position
	for model, name in wanted do
		local gui = tags[model]
		if not gui then
			gui = makeTag(model, name)
			tags[model] = gui
		end
		if gui and gui.Adornee then
			local head = gui.Adornee.Position
			-- only with a clear view (no tags through walls)
			gui.Enabled = (head - eye).Magnitude < 48 and workspace:Raycast(eye, head - eye, tagParams) == nil
		end
	end
end

----------------------------------------------------------------------
-- Loops
----------------------------------------------------------------------

local nextSlow, nextReverb, nextTags = 0, 0, 0
RunService.Heartbeat:Connect(function()
	local now = os.clock()
	local me = rootPosition()
	updateFaulty(now, me)
	updateLoop()
	updateWave(me)
	if now >= nextSlow then
		nextSlow = now + 0.15
		updateClocks(me)
		updateScreens(now, me)
	end
	if now >= nextReverb then
		nextReverb = now + 0.6
		updateReverb()
	end
	if now >= nextTags then
		nextTags = now + 0.3
		updateTags()
	end
	if now >= nextOneShot then
		playOneShot(now)
	end
end)
