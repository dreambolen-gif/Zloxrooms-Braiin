-- Level 0 episodes (client): at low sanity, now and then your own head turns on you.
--
-- An episode lasts 20 to 40 seconds and has a shape: the hum drops away, an old melody starts up
-- somewhere behind the wall, the picture slowly goes wrong, one big thing happens, and then it
-- all cuts off dead. One small thing in the room stays different.
--
-- It only ever happens on this client. Nothing here talks to the server, so the code, the real
-- door, objectives, items and the monster can't be touched by it. Teammates see nothing.
-- It won't start during a chase, a blackout, the exit finale, while hiding or while reading,
-- and a real threat getting close ends it at once.
--
-- Accessibility: the ReducedEffects attribute on the local player (or Roblox's Reduced Motion
-- setting) keeps colour and blur gentle and skips the tracking bursts.
-- Testing: during a playtest set the ForceEpisode attribute on the local player to true.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local level0 = ReplicatedStorage:WaitForChild("Level0")
local Config = require(level0:WaitForChild("Config"))
local soundTemplates = level0:WaitForChild("Sounds")

local SANITY_THRESHOLD = 35
local FIXED_GROUPS = { Boxes = true, ChairTower = true, Barricade = true }
local FONT = Font.new("rbxasset://fonts/families/Inconsolata.json", Enum.FontWeight.Bold)
local rng = Random.new()

local function serverNow()
	return workspace:GetServerTimeNow()
end

local function reducedEffects()
	local preference = player:GetAttribute("ReducedEffects")
	if typeof(preference) == "boolean" then
		return preference
	end
	return game:GetService("GuiService").ReducedMotionEnabled
end

local function alive()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0 and character:FindFirstChild("HumanoidRootPart") ~= nil
end

local function finaleOrTransition()
	local state = level0:GetAttribute("ExitState")
	return state == "OPENING" or state == "OPEN" or playerGui:FindFirstChild("Level0Exit") ~= nil or playerGui:FindFirstChild("ScrapMonsterDeath") ~= nil
end

local function blackoutNear()
	local start, length = level0:GetAttribute("BlackoutStart"), level0:GetAttribute("BlackoutLength")
	if typeof(start) ~= "number" or typeof(length) ~= "number" then
		return false
	end
	local t = serverNow() - start
	return t > -1 and t < length + 2
end

local function calm()
	if not alive() or finaleOrTransition() or blackoutNear() then
		return false
	end
	if (level0:GetAttribute("DirectorQuietUntil") or 0) > serverNow() then
		return false -- something else just happened; leave a gap (Level0Atmosphere)
	end
	if player.Character:GetAttribute("Hidden") or player:GetAttribute("ViewingSecurity") or player:GetAttribute("ReadingTerminal") then
		return false
	end
	local camera = workspace.CurrentCamera
	if camera:GetAttribute("PhantomActive") or (camera:GetAttribute("VHSInterference") or 0) >= 0.4 then
		return false -- somewhere else entirely, or the real thing is close
	end
	local journal = playerGui:FindFirstChild("Level0Journal")
	if journal then
		for _, panel in journal:GetChildren() do
			if panel:IsA("Frame") and panel.Visible then
				return false -- reading something
			end
		end
	end
	return true
end

----------------------------------------------------------------------
-- A caption for the melody, for anyone playing without sound
----------------------------------------------------------------------

local captionGui = Instance.new("ScreenGui")
captionGui.Name = "Level0EpisodeCaption"
captionGui.IgnoreGuiInset = true
captionGui.ResetOnSpawn = false
captionGui.DisplayOrder = 4
captionGui.Parent = playerGui
local caption = Instance.new("TextLabel")
caption.BackgroundTransparency = 1
caption.AnchorPoint = Vector2.new(0.5, 1)
caption.Position = UDim2.fromScale(0.5, 0.86)
caption.Size = UDim2.fromScale(0.56, 0.028)
caption.FontFace = FONT
caption.TextScaled = true
caption.TextColor3 = Color3.fromRGB(216, 210, 190)
caption.TextTransparency = 1
caption.TextStrokeTransparency = 1
caption.Text = ""
caption.Parent = captionGui

----------------------------------------------------------------------
-- Chairs (this client only; the server's chairs don't move)
----------------------------------------------------------------------

local function chairsNear(origin, radius)
	local out = {}
	local world = workspace:FindFirstChild("Level0World")
	local props = world and world:FindFirstChild("Props")
	if not props then
		return out
	end
	for _, m in props:GetDescendants() do
		if m:IsA("Model") and (m.Name == "Chair" or m.Name == "PlainChair" or m.Name == "TheChair") and not FIXED_GROUPS[m.Parent.Name] then
			local pivot = m:GetPivot()
			if (pivot.Position - origin).Magnitude < radius then
				local top, upright = nil, m.Name ~= "Chair"
				for _, d in m:GetDescendants() do
					if d:IsA("BasePart") then
						if not top or d.Position.Y > top.Position.Y then
							top = d
						end
						if d.CanCollide then
							upright = true -- (a knocked-over office chair doesn't collide)
						end
					end
				end
				if top and upright then
					table.insert(out, { model = m, pivot = pivot, back = top.Position - pivot.Position })
				end
			end
		end
	end
	return out
end

local function turnToFace(chair, target)
	local center = chair.pivot.Position
	local a = -Vector3.new(chair.back.X, 0, chair.back.Z)
	local b = Vector3.new(target.X - center.X, 0, target.Z - center.Z)
	if a.Magnitude < 0.05 or b.Magnitude < 0.05 then
		return
	end
	a, b = a.Unit, b.Unit
	local yaw = math.atan2(a.Z * b.X - a.X * b.Z, a.X * b.X + a.Z * b.Z)
	chair.model:PivotTo(CFrame.new(center) * CFrame.Angles(0, yaw, 0) * CFrame.new(-center) * chair.pivot)
end

----------------------------------------------------------------------
-- The episode
----------------------------------------------------------------------

local current = nil
local requestNumber = 0
local lastEnded = -math.huge
local spawnedAt = os.clock()
player.CharacterAdded:Connect(function()
	spawnedAt = os.clock()
end)

local function startIllusion(turned, token)
	local root = player.Character.HumanoidRootPart
	local chairs = chairsNear(root.Position, 62)
	-- PhantomDoor is a door in the wall only this player can see: it can't be opened or walked into
	local kinds = { "FalseTeammate", "FakeExit", "DoorwayCrosser", "Watcher", "Follower", "PhantomDoor", "OwnDouble", "FalseBlackout", "MissingTeammate" }
	for i = #kinds, 2, -1 do
		local j = rng:NextInteger(1, i)
		kinds[i], kinds[j] = kinds[j], kinds[i]
	end
	if #chairs >= 2 and rng:NextNumber() < 0.45 then
		for _, chair in chairs do
			turnToFace(chair, root.Position)
			table.insert(turned, chair)
		end
		return "ChairsFacing"
	end
	for _, kind in kinds do
		if not token.alive then return nil end
		requestNumber += 1
		level0:SetAttribute("DebugHallucination", kind .. "#" .. requestNumber)
		task.wait()
		local folder = workspace:FindFirstChild("Hallucinations")
		if folder and folder:GetAttribute("LastDebug") == kind .. "=true" then
			return kind
		end
	end
	return nil
end

local function runEpisode()
	if current or not alive() then
		return
	end
	local token = { alive = true }
	current = token
	local camera = workspace.CurrentCamera
	local reduced = reducedEffects()
	local strength = if reduced then 0.35 else 1
	local length = rng:NextNumber(20, 40)
	local started = os.clock()
	camera:SetAttribute("EpisodeActive", true) -- (the ordinary hallucinations wait)

	-- the hum and the music drop away, for this player only
	local previousSilence = level0:GetAttribute("EventSilence")
	local mySilence = serverNow() + length
	if typeof(previousSilence) ~= "number" or previousSilence < mySilence then
		level0:SetAttribute("EventSilence", mySilence)
	end

	-- a damaged recording, somewhere behind the wall
	local melody = nil
	local template = soundTemplates:FindFirstChild("Lullaby")
	if template then
		melody = template:Clone()
		melody.Name = "EpisodeMelody"
		melody.Looped = true
		melody.Volume = 0
		melody.PlaybackSpeed = rng:NextNumber(0.68, 0.8)
		local eq = Instance.new("EqualizerSoundEffect")
		eq.LowGain = -16
		eq.MidGain = 3
		eq.HighGain = -18
		eq.Parent = melody
		local crackle = Instance.new("DistortionSoundEffect")
		crackle.Level = 0.32
		crackle.Parent = melody
		local room = Instance.new("ReverbSoundEffect")
		room.DecayTime = 3.4
		room.WetLevel = -2
		room.Parent = melody
		melody.Parent = SoundService
		require(level0.ServiceChime)(melody)
	end

	local color = Instance.new("ColorCorrectionEffect")
	color.Name = "EpisodeColor"
	color.Parent = camera
	local blur = Instance.new("BlurEffect")
	blur.Name = "EpisodeBlur"
	blur.Size = 0
	blur.Parent = camera

	caption.Text = "[a warped melody, somewhere behind the wall]"

	local turned = {}
	local illusionAt = length * rng:NextNumber(0.42, 0.62)
	local illusionStarted = false
	local nextGlitch = rng:NextNumber(6, 9)
	local connection

	local function finish(hardCut)
		if not token.alive then
			return
		end
		token.alive = false
		connection:Disconnect()
		current = nil
		lastEnded = os.clock()
		if melody then
			melody:Stop()
			melody:Destroy()
		end
		color:Destroy()
		blur:Destroy()
		caption.TextTransparency = 1
		caption.Text = ""
		camera:SetAttribute("EpisodeActive", nil)
		if level0:GetAttribute("EventSilence") == mySilence then
			level0:SetAttribute("EventSilence", previousSilence)
		end
		level0:SetAttribute("DebugHallucination", nil)
		level0:SetAttribute("ClearEpisodeIllusions", os.clock())
		-- everything goes back, except one chair that stays turned toward where you stood
		local keep = nil
		if hardCut and alive() then
			local root = player.Character.HumanoidRootPart.Position
			local best = math.huge
			for _, chair in turned do
				local d = (chair.pivot.Position - root).Magnitude
				if d > 8 and d < best then
					best, keep = d, chair
				end
			end
			if not keep then
				for _, chair in chairsNear(root, 60) do
					local d = (chair.pivot.Position - root).Magnitude
					if d > 12 and d < best then
						best, keep = d, chair
					end
				end
				if keep then
					turnToFace(keep, root)
				end
			end
		end
		for _, chair in turned do
			if chair ~= keep and chair.model.Parent then
				chair.model:PivotTo(chair.pivot)
			end
		end
		if hardCut and not reduced then
			camera:SetAttribute("VHSGlitch", os.clock())
		end
		player:SetAttribute("LastEpisode", string.format("%.0fs %s %s", os.clock() - started, tostring(token.illusion), if hardCut then "finished" else "interrupted"))
	end

	connection = RunService.RenderStepped:Connect(function()
		local t = os.clock() - started
		if t >= length then
			finish(true)
			return
		end
		if not calm() or workspace.CurrentCamera ~= camera then
			finish(false) -- the real thing comes first
			return
		end
		reduced = reducedEffects()
		strength = if reduced then 0.35 else 1
		local build = math.clamp((t - 2) / (length * 0.55), 0, 1)
		build = build * build * (3 - 2 * build)
		color.Saturation = -0.46 * build * strength
		color.Contrast = 0.15 * build * strength
		color.Brightness = -0.035 * build * strength
		color.TintColor = Color3.new(1, 1 - 0.07 * build * strength, 1 - 0.2 * build * strength)
		blur.Size = (2.6 + 1.5 * math.sin(t * 1.6)) * build * strength
		if melody then
			melody.Volume = 0.42 * math.clamp((t - 1.5) / 4, 0, 1)
		end
		caption.TextTransparency = 1 - 0.75 * math.clamp((t - 2) / 1.5, 0, 1)
		if not reduced and t >= nextGlitch then
			nextGlitch = t + rng:NextNumber(4.5, 8)
			camera:SetAttribute("VHSGlitch", os.clock())
		end
		if not illusionStarted and t >= illusionAt then
			illusionStarted = true
			task.spawn(function()
				local ok, kind = pcall(startIllusion, turned, token)
				token.illusion = if ok then kind else "failed"
			end)
		end
	end)
	token.finish = finish
end

local function stopCurrent()
	if current and current.finish then current.finish(false) end
end
level0:GetAttributeChangedSignal("LevelStart"):Connect(stopCurrent)
player.CharacterRemoving:Connect(function()
	if current and current.finish then
		current.finish(false)
	end
end)

player:GetAttributeChangedSignal("ForceEpisode"):Connect(function()
	if player:GetAttribute("ForceEpisode") then
		player:SetAttribute("ForceEpisode", nil)
		runEpisode()
	end
end)

local nextEpisode = os.clock() + 40
while true do
	task.wait(5)
	local now = os.clock()
	if not current and now >= nextEpisode and now - lastEnded >= 150 and now - spawnedAt >= 12 then
		local sanity = level0:GetAttribute("Sanity") or 100
		local start = level0:GetAttribute("LevelStart")
		if sanity <= SANITY_THRESHOLD and typeof(start) == "number" and serverNow() - start >= Config.HallucinationDelay and calm() and rng:NextNumber() < 0.22 then
			runEpisode()
			nextEpisode = os.clock() + rng:NextNumber(150, 260)
		end
	end
end
