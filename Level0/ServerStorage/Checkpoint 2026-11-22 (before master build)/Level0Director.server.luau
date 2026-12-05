-- Level 0 director (server)
--
-- Runs the parts of the level that have to be the same for everyone:
-- * Sanity: one meter shared by the whole server. It drains the longer the group stays in
--   Level 0 (faster during chases, after deaths and in blackouts); Almond Water brings it back.
--   Each client turns low sanity into hallucinations once the group has been here 3 minutes.
-- * Blackouts: every few minutes the power dies for everyone at the same moment.
-- * Almond Water bottles scattered around the level.
-- * The exit: the door creaks open when someone comes close, and stepping into the dark doorway
--   sends the whole server to Level 1 (the same place the old Next Level Teleporter used).
--
-- Clients read all of it from attributes on ReplicatedStorage.Level0.
-- Tuning: ReplicatedStorage.Level0.Config.

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local level0 = ReplicatedStorage:WaitForChild("Level0")
local Config = require(level0:WaitForChild("Config"))
local soundTemplates = level0:WaitForChild("Sounds")

local rng = Random.new()

local function serverNow()
	return workspace:GetServerTimeNow()
end

local function livingRoots()
	local list = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if humanoid and root and humanoid.Health > 0 then
			table.insert(list, { player = player, character = character, root = root })
		end
	end
	return list
end

----------------------------------------------------------------------
-- Sanity
----------------------------------------------------------------------

local sanity = 100
local levelStart = nil

local function setSanity(value)
	sanity = math.clamp(value, 0, 100)
	level0:SetAttribute("Sanity", math.floor(sanity * 10 + 0.5) / 10)
end

local function anyChase()
	for _, monster in CollectionService:GetTagged("ScrapMonster") do
		local state = monster:GetAttribute("State")
		if state == "Chase" or state == "Spot" then
			return true
		end
	end
	return false
end

local function watchCharacter(character)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid then
		humanoid.Died:Connect(function()
			setSanity(sanity - Config.SanityLossDeath)
		end)
	end
end

local function onPlayer(player)
	player.CharacterAdded:Connect(watchCharacter)
	if player.Character then
		task.spawn(watchCharacter, player.Character)
	end
end
Players.PlayerAdded:Connect(onPlayer)
for _, player in Players:GetPlayers() do
	onPlayer(player)
end

----------------------------------------------------------------------
-- Blackouts
----------------------------------------------------------------------

local nextBlackout = math.huge

local function blackoutNow()
	local t = serverNow()
	local length = rng:NextNumber(Config.BlackoutLengthMin, Config.BlackoutLengthMax)
	level0:SetAttribute("BlackoutLength", length)
	level0:SetAttribute("BlackoutStart", t + 0.3) -- a small lead so every client starts in sync
	setSanity(sanity - Config.SanityLossBlackout)
	local calm = 0.45 + 0.55 * sanity / 100 -- the lower the sanity, the sooner the next one
	nextBlackout = t + length + rng:NextNumber(Config.BlackoutGapMin, Config.BlackoutGapMax) * calm
end

-- For testing: set the ForceBlackout attribute on ReplicatedStorage.Level0 during a playtest.
level0:GetAttributeChangedSignal("ForceBlackout"):Connect(function()
	if level0:GetAttribute("ForceBlackout") then
		level0:SetAttribute("ForceBlackout", nil)
		blackoutNow()
	end
end)

----------------------------------------------------------------------
-- Level clock
----------------------------------------------------------------------

local function startLevel()
	levelStart = serverNow()
	level0:SetAttribute("LevelStart", levelStart)
	level0:SetAttribute("BlackoutStart", nil)
	setSanity(100)
	nextBlackout = levelStart + Config.FirstBlackout + rng:NextNumber(0, 60)
end

-- Everyone ran out of lives: LivesService rewinds the tape and the level starts over.
local levelEvents = game:GetService("ServerStorage"):WaitForChild("Level0Events", 10)
if levelEvents and levelEvents:FindFirstChild("LevelRestart") then
	levelEvents.LevelRestart.Event:Connect(function()
		startLevel()
	end)
end

task.spawn(function()
	local emptySince = nil
	local last = os.clock()
	while true do
		task.wait(0.5)
		local dt = os.clock() - last
		last = os.clock()
		if #Players:GetPlayers() == 0 then
			-- everybody left: the next group starts fresh
			emptySince = emptySince or os.clock()
			if levelStart and os.clock() - emptySince > 30 then
				levelStart = nil
			end
		else
			emptySince = nil
			if not levelStart then
				startLevel()
			end
			local elapsed = serverNow() - levelStart
			local perMinute = if elapsed < Config.HallucinationDelay
				then Config.SanityLossPerMinute
				else Config.SanityLossPerMinuteLate
			local loss = perMinute / 60 * dt
			if anyChase() then
				loss += Config.SanityLossChase * dt
			end
			setSanity(sanity - loss)
			if serverNow() >= nextBlackout then
				blackoutNow()
			end
		end
	end
end)

-- For testing: set SetSanity / SetElapsed attributes on ReplicatedStorage.Level0 during a playtest.
level0:GetAttributeChangedSignal("SetSanity"):Connect(function()
	local value = level0:GetAttribute("SetSanity")
	if typeof(value) == "number" then
		level0:SetAttribute("SetSanity", nil)
		setSanity(value)
	end
end)
level0:GetAttributeChangedSignal("SetElapsed"):Connect(function()
	local value = level0:GetAttribute("SetElapsed")
	if typeof(value) == "number" then
		level0:SetAttribute("SetElapsed", nil)
		levelStart = serverNow() - value
		level0:SetAttribute("LevelStart", levelStart)
	end
end)

----------------------------------------------------------------------
-- Almond Water
----------------------------------------------------------------------

local itemsFolder = Instance.new("Folder")
itemsFolder.Name = "Level0Items"
itemsFolder.Parent = workspace

local floorParams = RaycastParams.new()
floorParams.FilterType = Enum.RaycastFilterType.Exclude
floorParams.RespectCanCollide = true
floorParams.FilterDescendantsInstances = { itemsFolder }

local roomParams = OverlapParams.new()
roomParams.FilterType = Enum.RaycastFilterType.Exclude
roomParams.RespectCanCollide = true
roomParams.FilterDescendantsInstances = { itemsFolder }

-- Bottles turn up on the floor near the ceiling lights, so they're always somewhere walkable.
local lightSpots = {}
do
	local map = workspace:FindFirstChild("Map")
	if map then
		for _, d in map:GetDescendants() do
			if d:IsA("PointLight") and d.Parent:IsA("BasePart") then
				table.insert(lightSpots, d.Parent.Position)
			end
		end
	end
end

local bottles = {} -- [Model] = floor position
local exitPoint = Vector3.new(164, 1, 297)

local function findBottleSpot()
	if #lightSpots == 0 then
		return nil
	end
	for _ = 1, 40 do
		local base = lightSpots[rng:NextInteger(1, #lightSpots)]
		local angle = rng:NextNumber(0, math.pi * 2)
		local r = rng:NextNumber(2, 9)
		local origin = Vector3.new(base.X + math.cos(angle) * r, base.Y - 2, base.Z + math.sin(angle) * r)
		local hit = workspace:Raycast(origin, Vector3.new(0, -30, 0), floorParams)
		if hit and hit.Normal.Y > 0.9 and hit.Position.Y > -10 and hit.Position.Y < 8 then
			local spot = hit.Position
			local blockers = workspace:GetPartBoundsInBox(
				CFrame.new(spot + Vector3.new(0, 1.3, 0)),
				Vector3.new(1.8, 2.2, 1.8),
				roomParams
			)
			local ok = #blockers == 0 and (spot - exitPoint).Magnitude > 60
			if ok then
				for _, other in bottles do
					if (other - spot).Magnitude < 70 then
						ok = false
						break
					end
				end
			end
			if ok then
				return spot
			end
		end
	end
	return nil
end

local function bottlePart(model, name, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		p[k] = v
	end
	p.Parent = model
	return p
end

local spawnBottle -- forward declaration

local function drink(model, body, player)
	if not model.Parent then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not root or (root.Position - body.Position).Magnitude > 14 then
		return
	end
	bottles[model] = nil
	model:Destroy()
	setSanity(sanity + Config.AlmondWaterRestore)
	level0:SetAttribute("LastRestoreAmount", Config.AlmondWaterRestore)
	level0:SetAttribute("LastRestore", serverNow())
	local gulp = soundTemplates.Drink:Clone()
	gulp.RollOffMaxDistance = 40
	gulp.Parent = root
	gulp:Play()
	Debris:AddItem(gulp, 4)
	task.delay(Config.AlmondWaterRespawn, spawnBottle)
end

function spawnBottle()
	local spot = findBottleSpot()
	if not spot then
		task.delay(10, spawnBottle)
		return
	end
	local model = Instance.new("Model")
	model.Name = "AlmondWater"
	local base = CFrame.new(spot) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	local upright = CFrame.Angles(0, 0, math.rad(90)) -- cylinders run along X; stand them up
	local body = bottlePart(model, "Body", {
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1.15, 0.6, 0.6),
		CFrame = base * CFrame.new(0, 0.58, 0) * upright,
		Material = Enum.Material.Glass,
		Transparency = 0.25,
		Color = Color3.fromRGB(238, 230, 210),
	})
	bottlePart(model, "Neck", {
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.24, 0.34, 0.34),
		CFrame = base * CFrame.new(0, 1.27, 0) * upright,
		Material = Enum.Material.Glass,
		Transparency = 0.25,
		Color = Color3.fromRGB(238, 230, 210),
	})
	bottlePart(model, "Cap", {
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.16, 0.37, 0.37),
		CFrame = base * CFrame.new(0, 1.46, 0) * upright,
		Material = Enum.Material.SmoothPlastic,
		Color = Color3.fromRGB(70, 110, 190),
	})
	local label = bottlePart(model, "Label", {
		Size = Vector3.new(0.5, 0.46, 0.03),
		CFrame = base * CFrame.new(0, 0.6, -0.3),
		Material = Enum.Material.SmoothPlastic,
		Color = Color3.fromRGB(245, 243, 236),
	})
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 200
	gui.Parent = label
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Size = UDim2.fromScale(1, 1)
	text.Text = "ALMOND\nWATER"
	text.TextScaled = true
	text.FontFace = Font.fromEnum(Enum.Font.GothamBold)
	text.TextColor3 = Color3.fromRGB(46, 84, 170)
	text.Parent = gui
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 240, 210)
	glow.Brightness = 0.35
	glow.Range = 4.5
	glow.Shadows = false
	glow.Parent = body
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Drink"
	prompt.ObjectText = "Almond Water"
	prompt.HoldDuration = 0.4
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = body
	prompt.Triggered:Connect(function(player)
		drink(model, body, player)
	end)
	model.PrimaryPart = body
	model.Parent = itemsFolder
	bottles[model] = spot
end

task.spawn(function()
	for _ = 1, Config.AlmondWaterBottles do
		spawnBottle()
		task.wait()
	end
end)

----------------------------------------------------------------------
-- The exit
----------------------------------------------------------------------

local exitModel = workspace:WaitForChild("Exit Door", 20)
local trigger = workspace:WaitForChild("Next Level Teleporter", 20)

if exitModel and trigger then
	exitPoint = trigger.Position
	local doorOpen = false
	local openedAt = 0
	local lastNear = 0
	local exiting = false

	local function setDoor(open)
		if doorOpen == open then
			return
		end
		doorOpen = open
		if open then
			openedAt = os.clock()
		end
		exitModel:SetAttribute("DoorOpen", open)
	end

	local triggerParams = OverlapParams.new()
	triggerParams.FilterType = Enum.RaycastFilterType.Include

	local function teleportEveryone()
		local targets = Players:GetPlayers()
		if #targets == 0 then
			return true
		end
		-- Level 1 can read everyone's remaining lives from the join data (TeleportData.lives)
		local options = Instance.new("TeleportOptions")
		local lives = {}
		for _, p in targets do
			lives[tostring(p.UserId)] = p:GetAttribute("Lives")
		end
		pcall(function()
			options:SetTeleportData({ fromLevel = 0, lives = lives })
		end)
		local ok, err
		for attempt = 1, 3 do
			ok, err = pcall(function()
				TeleportService:TeleportAsync(Config.NextLevelPlaceId, targets, options)
			end)
			if ok or RunService:IsStudio() then
				break
			end
			task.wait(attempt * 1.5)
		end
		return ok, err
	end

	local function exitLevel(finder)
		if exiting then
			return
		end
		exiting = true
		level0:SetAttribute("ExitBy", finder.DisplayName)
		level0:SetAttribute("ExitAt", serverNow())
		task.wait(Config.ExitTransition)
		local ok, err = teleportEveryone()
		if ok then
			-- everyone is on their way; stay "exiting" so it can't fire twice. If people are
			-- somehow still here much later (Level 1 unreachable), give them their screen back.
			task.wait(30)
			if #Players:GetPlayers() == 0 then
				return
			end
			err = "players were still here 30 seconds after the teleport"
		end
		warn("[Level0] Teleport to Level 1 failed: " .. tostring(err))
		level0:SetAttribute("ExitError", if RunService:IsStudio() then "Studio" else tostring(err))
		level0:SetAttribute("ExitFailed", serverNow())
		setDoor(false)
		task.wait(5)
		exiting = false
	end

	-- A teleport that fails after it started (full server, network) gets retried for that player.
	local retries = {}
	TeleportService.TeleportInitFailed:Connect(function(player, result, message)
		warn(("[Level0] Teleport failed for %s: %s %s"):format(player.Name, tostring(result), tostring(message)))
		retries[player] = (retries[player] or 0) + 1
		if retries[player] <= 3 and player.Parent then
			task.wait(2)
			pcall(function()
				TeleportService:TeleportAsync(Config.NextLevelPlaceId, { player })
			end)
		end
	end)

	task.spawn(function()
		while true do
			task.wait(0.1)
			if not exiting then
				local near = math.huge
				local characters = {}
				local byCharacter = {}
				for _, living in livingRoots() do
					near = math.min(near, (living.root.Position - exitPoint).Magnitude)
					table.insert(characters, living.character)
					byCharacter[living.character] = living.player
				end
				if near <= Config.ExitOpenDistance then
					lastNear = os.clock()
					setDoor(true)
				elseif doorOpen and os.clock() - lastNear > 6 then
					setDoor(false)
				end
				-- Step into the dark once the door has swung open.
				if doorOpen and os.clock() - openedAt > 1.6 and #characters > 0 then
					triggerParams.FilterDescendantsInstances = characters
					for _, partHit in workspace:GetPartBoundsInBox(trigger.CFrame, trigger.Size, triggerParams) do
						-- gear sits in sub-models of the character, so climb until we reach it
						local character = partHit:FindFirstAncestorOfClass("Model")
						while character and not byCharacter[character] do
							character = character:FindFirstAncestorOfClass("Model")
						end
						local finder = character and byCharacter[character]
						if finder then
							task.spawn(exitLevel, finder)
							break
						end
					end
				end
			end
		end
	end)

	-- Someone made it out before: scrawled "EXIT" arrows on the walls along the last stretch of
	-- the way to the door (from every spawn), so people who wander close enough can follow them.
	task.spawn(function()
		local trail = Instance.new("Folder")
		trail.Name = "ExitTrail"
		trail.Parent = itemsFolder
		local MARKER = Font.new("rbxasset://fonts/families/PermanentMarker.json")
		local approach = exitPoint + Vector3.new(9, -0.8, 0) -- standing in front of the door
		local path = PathfindingService:CreatePath({ AgentRadius = 2, AgentHeight = 5.5, AgentCanJump = false, WaypointSpacing = 4 })
		local placed = {}
		local wallParams = RaycastParams.new()
		wallParams.FilterType = Enum.RaycastFilterType.Exclude
		wallParams.RespectCanCollide = true
		wallParams.FilterDescendantsInstances = { itemsFolder, exitModel }

		local function mark(at, heading)
			for _, other in placed do
				if (other - at).Magnitude < 35 then
					return
				end
			end
			local eye = Vector3.new(at.X, at.Y + 4.4, at.Z) -- about eye level
			local side = Vector3.new(-heading.Z, 0, heading.X)
			local best
			for _, dir in { side, -side } do
				local hit = workspace:Raycast(eye, dir * 24, wallParams)
				if hit and math.abs(hit.Normal.Y) < 0.1 and (not best or hit.Distance < best.Distance) then
					-- the wall has to be flat and wide enough for the writing
					local n = Vector3.new(hit.Normal.X, 0, hit.Normal.Z).Unit
					local along = Vector3.new(-n.Z, 0, n.X)
					local flat = true
					for _, s in { -2.3, 2.3 } do
						local probe = workspace:Raycast(hit.Position + n + along * s, -n * 2, wallParams)
						if not probe or math.abs(probe.Distance - 1) > 0.25 then
							flat = false
						end
					end
					if flat then
						best = hit
					end
				end
			end
			if not best then
				return
			end
			local normal = Vector3.new(best.Normal.X, 0, best.Normal.Z).Unit
			local center = best.Position + normal * 0.05
			local frame = CFrame.lookAt(center, center + normal) * CFrame.Angles(0, 0, math.rad(rng:NextNumber(-5, 5)))
			local carrier = Instance.new("Part")
			carrier.Name = "ExitArrow"
			carrier.Anchored = true
			carrier.CanCollide = false
			carrier.CanQuery = false
			carrier.CanTouch = false
			carrier.CastShadow = false
			carrier.Transparency = 1
			carrier.Size = Vector3.new(4.2, 2.2, 0.05)
			carrier.CFrame = frame
			local gui = Instance.new("SurfaceGui")
			gui.Face = Enum.NormalId.Front
			gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			gui.PixelsPerStud = 50
			gui.LightInfluence = 1
			gui.Parent = carrier
			local label = Instance.new("TextLabel")
			label.BackgroundTransparency = 1
			label.Size = UDim2.fromScale(1, 1)
			label.FontFace = MARKER
			label.TextScaled = true
			label.TextColor3 = Color3.fromRGB(140, 28, 18)
			label.TextTransparency = 0.08
			-- seen from the front, text runs along -RightVector of the carrier
			local pointsRight = heading:Dot(-frame.RightVector) >= 0
			label.Text = if pointsRight then "EXIT -->" else "<-- EXIT"
			label.Parent = gui
			carrier.Parent = trail
			table.insert(placed, at)
		end

		for _, spawnPoint in workspace:GetChildren() do
			if spawnPoint:IsA("SpawnLocation") and spawnPoint.Enabled then
				local ok = pcall(function()
					path:ComputeAsync(spawnPoint.Position + Vector3.new(0, 3, 0), approach)
				end)
				if ok and path.Status == Enum.PathStatus.Success then
					local waypoints = path:GetWaypoints()
					-- Mark the middle of the approach. Leave the final junctions to the
					-- player's memory and the existing knock at the transfer door.
					local travelled, nextMark = 0, 320
					for i = #waypoints, 2, -1 do
						local a, b = waypoints[i - 1].Position, waypoints[i].Position
						travelled += (b - a).Magnitude
						if travelled >= nextMark and (a - approach).Magnitude > 175 then
							local heading = (b - a) * Vector3.new(1, 0, 1)
							if heading.Magnitude > 0.1 then
								mark(a, heading.Unit)
							end
							nextMark += 145
						end
					end
				else
					warn("[Level0] No walking route from " .. spawnPoint:GetFullName() .. " to the exit")
				end
				task.wait()
			end
		end
		trail:SetAttribute("Arrows", #placed)
	end)

	-- Every so often the exit door creaks and knocks somewhere far away; you can follow it by ear.
	task.spawn(function()
		local caller = Instance.new("Part")
		caller.Name = "ExitCall"
		caller.Anchored = true
		caller.CanCollide = false
		caller.CanQuery = false
		caller.CanTouch = false
		caller.Transparency = 1
		caller.Size = Vector3.one
		caller.Position = exitPoint + Vector3.new(0, 4, 0)
		caller.Parent = itemsFolder
		local function call(name, volume, speed)
			local s = soundTemplates[name]:Clone()
			s.Volume = volume
			s.PlaybackSpeed = speed
			s.RollOffMode = Enum.RollOffMode.Linear
			s.RollOffMinDistance = 20
			s.RollOffMaxDistance = 550
			s.Parent = caller
			s:Play()
			Debris:AddItem(s, 6)
		end
		task.wait(60)
		while true do
			if not exiting and #Players:GetPlayers() > 0 then
				call("DoorCreak", 1.6, rng:NextNumber(0.7, 0.85))
				task.wait(rng:NextNumber(0.8, 1.6))
				for _ = 1, rng:NextInteger(2, 3) do
					call("Knock", 1.4, rng:NextNumber(0.75, 0.9))
					task.wait(rng:NextNumber(0.4, 0.7))
				end
			end
			task.wait(rng:NextNumber(40, 75))
		end
	end)
else
	warn("[Level0] Exit Door or Next Level Teleporter is missing; the exit is disabled")
end
