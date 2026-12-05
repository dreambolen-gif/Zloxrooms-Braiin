-- Level 0 director (server)
--
-- Runs the parts of the level that have to be the same for everyone:
-- * Sanity: one meter shared by the whole server. It drains the longer the group stays in
--   Level 0 (faster during chases, after deaths and in blackouts); Almond Water brings it back.
--   Each client turns low sanity into hallucinations once the group has been here 3 minutes.
-- * Blackouts: every few minutes the power dies for everyone at the same moment.
-- * Almond Water bottles scattered around the level.
-- * The exit: SEALED until the main breaker (maintenance room) is thrown, then POWERED (the doors
--   answer a knock and the release box works), OPENING for 30 loud seconds once someone starts
--   the release motor, then OPEN: stepping into the dark doorway sends the whole server to
--   Level 1. See "The exit" below.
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
local POWER_WARNING = 6 -- seconds of straining lights before the power goes (clients play it)
local warnedFor = nil

local function blackoutNow()
	local t = serverNow()
	if (level0:GetAttribute("LongBlackoutUntil") or 0) > t then return end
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
	for _, key in {"BlackoutStart","BlackoutLength","PowerWarning","ShiftCut","ShiftClear","ExitAt","ExitBy","ExitError","ExitFailed","LastRestore","LastRestoreAmount","DirectorQuietUntil","EventSilence","Distortion"} do
		level0:SetAttribute(key, nil)
	end
	setSanity(100)
	-- Leave room for the half-second scheduler tick and the replicated 0.3s lead.
	nextBlackout = levelStart + Config.FirstBlackout + rng:NextNumber(0, math.max(0, (Config.FirstBlackoutJitter or 15) - 1))
end

-- Everyone ran out of lives: LivesService rewinds the tape and the level starts over.
local levelEvents = game:GetService("ServerStorage"):WaitForChild("Level0Events", 10)
if levelEvents and levelEvents:FindFirstChild("LevelRestart") then
	levelEvents.LevelRestart.Event:Connect(function()
		startLevel()
	end)
end

-- Other server scripts give or take sanity with Level0Events.SanityDelta:Fire(amount): objective
-- rewards (Level0Discovery) and the almond water in the maintenance room (Anomalies). Each of
-- them fires once per reward, so applying it once here is the whole transaction.
if levelEvents and levelEvents:FindFirstChild("SanityDelta") then
	levelEvents.SanityDelta.Event:Connect(function(amount)
		if typeof(amount) ~= "number" or amount ~= amount or amount == 0 then
			return
		end
		local before = sanity
		setSanity(sanity + math.clamp(amount, -100, 100))
		local gained = math.floor(sanity - before + 0.5)
		if gained > 0 then
			level0:SetAttribute("LastRestoreAmount", gained)
			level0:SetAttribute("LastRestore", serverNow())
		end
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
			if (level0:GetAttribute("LongBlackoutUntil") or 0) > serverNow() then
				nextBlackout = math.max(nextBlackout, level0:GetAttribute("LongBlackoutUntil") + 18)
			elseif serverNow() >= nextBlackout then
				blackoutNow()
			elseif serverNow() >= nextBlackout - POWER_WARNING and warnedFor ~= nextBlackout then
				warnedFor = nextBlackout
				level0:SetAttribute("PowerWarning", nextBlackout)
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

-- Bottles turn up on the floor near the ceiling lights. Some lit rooms are sealed off, so they
-- also have to be on floor a player can reach (Level0World's walkable-floor map).
local worldScript = script.Parent:FindFirstChild("Level0World")
local placementModule = worldScript and worldScript:FindFirstChild("Placement")
local Placement = placementModule and require(placementModule)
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
				and (not Placement or (Placement.walkable(spot.X, spot.Z) and not Placement.promptNear(spot + Vector3.new(0, 1, 0), 9)))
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
	if levelEvents and levelEvents:FindFirstChild("Objective") then
		levelEvents.Objective:Fire("water", player) -- (the "drink almond water" objective)
	end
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
	-- the floor map is finished by the time the world's walls and lights are
	local waited = os.clock()
	while not level0:GetAttribute("WorldReady") and os.clock() - waited < 45 do
		task.wait(0.25)
	end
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

-- One state for the whole server, published as ReplicatedStorage.Level0's "ExitState":
--   SEALED   no power. The exit doors are dead: dark sign, nothing knocks back, no way through.
--   POWERED  the main breaker has been thrown (Level0Events.RestorePower, fired by the breaker in
--            the maintenance room). Doors answer a knock and the release box beside a door works.
--   OPENING  someone started the release motor on the real door. It takes
--            Config.ExitMotorSeconds, it can't be started twice, and the monster can hear it.
--   OPEN     the door stands open for the rest of the run. Stepping into the doorway sends the
--            whole server to Level 1 with everyone's lives.
-- A rewound tape (Level0Events.LevelRestart) seals everything again.
-- Also published on ReplicatedStorage.Level0: PowerAt (server time the power came back),
-- ExitMotorStart / ExitMotorLength / ExitMotorAt (from OPENING on).
-- Every door model is tagged "Level0Exit" and carries ExitId, DoorOpen, MotorStart, MotorLength
-- and SignPulse; clients pose the leaf and light the sign from those (Level0Client).
-- Testing (server side, during a playtest): set ReplicatedStorage.Level0's ForcePower attribute
-- to true to throw the breaker, or ForceMotor to true to also start the release motor.
-- ForceExit = "A", "B" or "C" makes that door the real one from the next restart on.

if exitModel and trigger and levelEvents then
	exitPoint = trigger.Position
	local Lore = require(level0:WaitForChild("Lore"))
	local noticeRemote = level0:WaitForChild("Remotes"):WaitForChild("Notice")
	local MOTOR_SECONDS = Config.ExitMotorSeconds or 30
	local LAMP_OFF = Color3.fromRGB(30, 28, 24)
	local LAMP_AMBER = Color3.fromRGB(255, 170, 40)
	local LAMP_GREEN = Color3.fromRGB(70, 255, 110)

	local exitState = "SEALED"
	local exitRun = 0 -- bumped by every restart, so anything left over from the last tape gives up
	local doors = {} -- every exit door in the level
	local genuine = nil -- the one that really leads out this run (only the server knows)
	local motorStart = 0
	local openedAt = 0
	local exiting = false
	local trail = nil -- the painted arrows; only put on the walls once the power is back

	------------------------------------------------------------------
	-- Small helpers
	------------------------------------------------------------------

	local function makeSound(parent, name, props)
		local template = soundTemplates:FindFirstChild(name)
		if not template then
			return nil
		end
		local s = template:Clone()
		s.Looped = false
		s.RollOffMode = Enum.RollOffMode.InverseTapered
		s.RollOffMinDistance = 10
		s.RollOffMaxDistance = 160
		for key, value in props or {} do
			s[key] = value
		end
		s.Parent = parent
		return s
	end

	local function oneShot(parent, name, props)
		local s = makeSound(parent, name, props)
		if s then
			s:Play()
			Debris:AddItem(s, 10)
		end
	end

	local function block(parent, name, size, cframe, color, material)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.CastShadow = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Size = size
		p.CFrame = cframe
		p.Color = color
		p.Material = material
		p.Parent = parent
		return p
	end

	local function nearEnough(player, position, distance)
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		return humanoid ~= nil and root ~= nil and humanoid.Health > 0 and (root.Position - position).Magnitude <= distance
	end

	local function tell(player, title, sub, hold)
		if player and player.Parent then
			noticeRemote:FireClient(player, "Exit", title, sub, hold)
		end
	end

	local function tellNear(position, distance, title, sub, hold)
		for _, living in livingRoots() do
			if (living.root.Position - position).Magnitude <= distance then
				noticeRemote:FireClient(living.player, "Exit", title, sub, hold)
			end
		end
	end

	------------------------------------------------------------------
	-- State
	------------------------------------------------------------------

	local function refreshDoor(door)
		local powered = exitState ~= "SEALED"
		local running = exitState == "OPENING" and door == genuine
		local open = exitState == "OPEN" and door == genuine
		local color = if open then LAMP_GREEN elseif powered then LAMP_AMBER else LAMP_OFF
		door.status.Color = color
		door.status.Material = if powered then Enum.Material.Neon else Enum.Material.SmoothPlastic
		door.statusLight.Color = color
		door.statusLight.Enabled = powered
		for _, lamp in door.lamps do
			lamp.Color = if open then LAMP_GREEN else LAMP_OFF
			lamp.Material = if open then Enum.Material.Neon else Enum.Material.SmoothPlastic
		end
		door.lever.CFrame = if running or open then door.leverDown else door.leverUp
		door.releasePrompt.Enabled = not open
		door.releasePrompt.ActionText = if not powered then "Try the release" elseif running then "Check the release" else "Start the release motor"
		door.knockPrompt.Enabled = not (running or open)
		if door.motor and not running then
			door.motor:Stop()
		end
	end

	local function setExitState(state)
		exitState = state
		level0:SetAttribute("ExitState", state)
		for _, door in doors do
			refreshDoor(door)
		end
	end

	------------------------------------------------------------------
	-- Doors
	------------------------------------------------------------------

	local knock, useRelease -- (defined further down)
	local wallParams = RaycastParams.new()
	wallParams.FilterType = Enum.RaycastFilterType.Exclude
	wallParams.RespectCanCollide = true

	-- Registers an exit door model (DoorLeaf.Panel, Void, a sign) and bolts a release box to the
	-- wall beside it. triggerCFrame / triggerSize: the doorway volume that counts as "stepping through".
	local function addDoor(id, model, triggerCFrame, triggerSize)
		local leaf = model:FindFirstChild("DoorLeaf")
		local panel = leaf and leaf:FindFirstChild("Panel")
		local void = model:FindFirstChild("Void")
		if not panel or not void then
			warn("[Level0] Exit door " .. id .. " has no DoorLeaf.Panel or Void; skipped")
			return nil
		end
		local pivot = model:GetPivot() -- its LookVector points out of the wall, into the hallway
		local out = (pivot.LookVector * Vector3.new(1, 0, 1)).Unit
		local side = out:Cross(Vector3.yAxis) -- toward the handle side of the frame
		wallParams.FilterDescendantsInstances = { itemsFolder, model }
		local down = workspace:Raycast(pivot.Position + out * 4, Vector3.new(0, -16, 0), wallParams)
		local floorY = if down then down.Position.Y else pivot.Position.Y - 5.7
		local boxAt = Vector3.new(pivot.Position.X, floorY + 4.3, pivot.Position.Z) + side * 4.4
		local wall = workspace:Raycast(boxAt + out * 3, -out * 6, wallParams)
		local onWall = if wall then wall.Position else boxAt
		local face = CFrame.lookAt(onWall, onWall + out) -- on the wall, looking into the hallway

		local box = Instance.new("Model")
		box.Name = "ReleaseBox"
		local body = block(box, "Body", Vector3.new(1.3, 2, 0.4), face * CFrame.new(0, 0, -0.2), Color3.fromRGB(70, 74, 70), Enum.Material.Metal)
		body.CanQuery = true
		block(box, "Conduit", Vector3.new(0.16, 3.3, 0.16), face * CFrame.new(-0.35, -2.65, -0.1), Color3.fromRGB(96, 98, 94), Enum.Material.Metal)
		local plate = block(box, "Plate", Vector3.new(1.1, 0.42, 0.04), face * CFrame.new(0, 0.68, -0.42), Color3.fromRGB(38, 40, 38), Enum.Material.SmoothPlastic)
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Front
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 80
		gui.LightInfluence = 1
		gui.Parent = plate
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.TextScaled = true
		label.Text = "EXIT RELEASE"
		label.FontFace = Font.fromEnum(Enum.Font.Michroma)
		label.TextColor3 = Color3.fromRGB(214, 206, 180)
		label.Parent = gui
		local status = block(box, "Status", Vector3.new(0.26, 0.26, 0.08), face * CFrame.new(-0.42, 0.18, -0.43), LAMP_OFF, Enum.Material.SmoothPlastic)
		local statusLight = Instance.new("PointLight")
		statusLight.Range = 7
		statusLight.Brightness = 0.7
		statusLight.Shadows = false
		statusLight.Enabled = false
		statusLight.Parent = status
		local lamps = {}
		for i = 1, 6 do
			lamps[i] = block(box, "Lamp" .. i, Vector3.new(0.1, 0.2, 0.06), face * CFrame.new(-0.2 + i * 0.13, 0.18, -0.42), LAMP_OFF, Enum.Material.SmoothPlastic)
		end
		block(box, "Slot", Vector3.new(0.18, 0.9, 0.04), face * CFrame.new(0.3, -0.45, -0.41), Color3.fromRGB(20, 20, 20), Enum.Material.SmoothPlastic)
		local leverUp = face * CFrame.new(0.3, -0.15, -0.56)
		local leverDown = face * CFrame.new(0.3, -0.75, -0.56)
		local lever = block(box, "Lever", Vector3.new(0.46, 0.16, 0.3), leverUp, Color3.fromRGB(170, 36, 28), Enum.Material.SmoothPlastic)
		box.Parent = model

		local release = Instance.new("ProximityPrompt")
		release.Name = "ReleasePrompt"
		release.ObjectText = "Exit release"
		release.ActionText = "Try the release"
		release.HoldDuration = 0.9
		release.MaxActivationDistance = 7
		release.RequiresLineOfSight = false
		release.KeyboardKeyCode = Enum.KeyCode.F
		release.GamepadKeyCode = Enum.KeyCode.ButtonY
		release.Parent = body
		local knockPrompt = Instance.new("ProximityPrompt")
		knockPrompt.Name = "KnockPrompt"
		knockPrompt.ObjectText = "Exit door"
		knockPrompt.ActionText = "Knock"
		knockPrompt.HoldDuration = 0
		knockPrompt.MaxActivationDistance = 7
		knockPrompt.RequiresLineOfSight = false
		knockPrompt.Parent = panel

		local door = {
			id = id,
			model = model,
			panel = panel,
			void = void,
			body = body,
			status = status,
			statusLight = statusLight,
			lamps = lamps,
			lever = lever,
			leverUp = leverUp,
			leverDown = leverDown,
			releasePrompt = release,
			knockPrompt = knockPrompt,
			motor = makeSound(body, "Machine", { Looped = true, Volume = 1.4, PlaybackSpeed = 0.85, RollOffMaxDistance = 260 }),
			triggerCFrame = triggerCFrame,
			triggerSize = triggerSize,
			point = Vector3.new(pivot.Position.X, floorY + 3.4, pivot.Position.Z) + out * 9, -- standing in front of it
			sector = Lore.sector(pivot.Position),
			role = nil, -- for a door that leads nowhere: "liar" (knocks back wrong) or "mute"
			knocks = 0,
			knockToken = 0,
			answering = false,
			faultUntil = 0,
		}
		model:SetAttribute("ExitId", id)
		model:SetAttribute("DoorOpen", false)
		CollectionService:AddTag(model, "Level0Exit")
		release.Triggered:Connect(function(player)
			useRelease(door, player)
		end)
		knockPrompt.Triggered:Connect(function(player)
			knock(door, player)
		end)
		table.insert(doors, door)
		refreshDoor(door)
		return door
	end

	------------------------------------------------------------------
	-- Knocking
	------------------------------------------------------------------

	-- How a door answers `count` knocks: the pauses (seconds) before each knock back and how it
	-- feels, or nil for silence. The real door gives back exactly what it was given, evenly.
	local function answerFor(door, count)
		if door == genuine then
			local gaps = {}
			for i = 1, count do
				gaps[i] = if i == 1 then 0.9 else 0.5
			end
			return gaps, "evenly spaced"
		elseif door.role == "liar" then
			-- one too many or one too few, and it can't keep time
			local n = math.max(1, count + (if count > 1 and rng:NextNumber() < 0.5 then -1 else 1))
			local gaps = {}
			for i = 1, n do
				gaps[i] = if i == 1 then 0.9 elseif i % 2 == 0 then rng:NextNumber(0.16, 0.3) else rng:NextNumber(0.85, 1.2)
			end
			return gaps, "out of step"
		end
		return nil
	end

	local function respond(door, count, player)
		if exitState == "SEALED" then
			tell(player, "NO ANSWER", "the door is dead. nothing behind it has power.", 2.5)
			return
		end
		local gaps, feel = answerFor(door, count)
		if not gaps then
			tell(player, "NO ANSWER", count .. " in. nothing knocks back.", 2.5)
			return
		end
		door.answering = true
		local run = exitRun
		for _, gap in gaps do
			task.wait(gap)
			if exitRun ~= run then
				break
			end
			oneShot(door.void, "Knock", { Volume = 1.5, PlaybackSpeed = 0.74, RollOffMaxDistance = 150 })
		end
		door.answering = false
		if exitRun == run then
			-- (the same answer in writing, for anyone who can't hear it)
			tellNear(door.panel.Position, 45, string.rep("\u{25A0} ", #gaps), count .. " in. " .. #gaps .. " back, " .. feel .. ".", 3)
		end
	end

	local lastKnock = {} -- [Player] = os.clock()
	knock = function(door, player)
		local now = os.clock()
		if now - (lastKnock[player] or 0) < 0.3 or not nearEnough(player, door.panel.Position, 11) then
			return
		end
		lastKnock[player] = now
		if door.answering or not door.knockPrompt.Enabled then
			return
		end
		oneShot(door.panel, "Knock", { Volume = 1, PlaybackSpeed = rng:NextNumber(0.96, 1.06), RollOffMaxDistance = 110 })
		levelEvents.Noise:Fire(door.panel.Position, Config.ExitKnockNoise or 46, player)
		door.knocks = math.min(door.knocks + 1, 8)
		door.knockToken += 1
		local token = door.knockToken
		task.delay(1.3, function()
			if door.knockToken ~= token then
				return -- they knocked again, or the tape was rewound
			end
			local count = door.knocks
			door.knocks = 0
			respond(door, count, player)
		end)
	end

	------------------------------------------------------------------
	-- The release motor
	------------------------------------------------------------------

	local function startMotor(door)
		if exitState ~= "POWERED" or door ~= genuine then
			return
		end
		local run = exitRun
		motorStart = serverNow()
		level0:SetAttribute("ExitMotorStart", motorStart)
		level0:SetAttribute("ExitMotorLength", MOTOR_SECONDS)
		level0:SetAttribute("ExitMotorAt", door.point)
		door.model:SetAttribute("MotorStart", motorStart)
		door.model:SetAttribute("MotorLength", MOTOR_SECONDS)
		setExitState("OPENING")
		oneShot(door.body, "MetalBoom", { Volume = 1.2, PlaybackSpeed = 0.9, RollOffMaxDistance = 300 })
		if door.motor then
			door.motor:Play()
		end
		noticeRemote:FireAllClients("Exit", "RELEASE MOTOR RUNNING", MOTOR_SECONDS .. " seconds. it is loud. something will hear it.", 4)
		task.spawn(function()
			local nextNoise, lit, blink = 0, 0, false
			while exitRun == run and exitState == "OPENING" do
				local t = serverNow() - motorStart
				if t >= MOTOR_SECONDS then
					break
				end
				if t >= nextNoise then
					nextNoise = t + (Config.ExitMotorNoiseEvery or 3)
					levelEvents.Noise:Fire(door.point, Config.ExitMotorNoise or 520, nil)
				end
				local want = math.floor(t / MOTOR_SECONDS * #door.lamps)
				while lit < want do
					lit += 1
					door.lamps[lit].Color = LAMP_AMBER
					door.lamps[lit].Material = Enum.Material.Neon
				end
				blink = not blink
				door.status.Color = if blink then LAMP_AMBER else LAMP_OFF
				if t > 6 and rng:NextNumber() < 0.045 then
					-- the mechanism strains
					oneShot(door.body, if rng:NextNumber() < 0.5 then "MetalHit" else "PipeBang", { Volume = 0.9, PlaybackSpeed = rng:NextNumber(0.7, 1), RollOffMaxDistance = 220 })
				end
				task.wait(0.25)
			end
			if exitRun ~= run or exitState ~= "OPENING" then
				return -- the tape was rewound while it ran
			end
			door.model:SetAttribute("DoorOpen", true)
			openedAt = os.clock()
			setExitState("OPEN")
			oneShot(door.body, "MetalBoom", { Volume = 1.4, PlaybackSpeed = 0.7, RollOffMaxDistance = 300 })
			noticeRemote:FireAllClients("Exit", "DOOR RELEASED", "it is open. go.", 3)
		end)
	end

	local lastUse = {} -- [Player] = os.clock()
	useRelease = function(door, player)
		local now = os.clock()
		if now - (lastUse[player] or 0) < 0.7 or not nearEnough(player, door.body.Position, 11) then
			return
		end
		lastUse[player] = now
		if exitState == "SEALED" then
			oneShot(door.body, "LightSwitch", { Volume = 0.7, PlaybackSpeed = 0.7, RollOffMaxDistance = 40 })
			tell(player, "NO POWER", "the release is dead. the main breaker is in the maintenance room.", 3)
		elseif exitState == "POWERED" then
			if door == genuine then
				startMotor(door)
			elseif now < door.faultUntil then
				tell(player, "RELEASE FAULT", "it won't take another try yet.", 1.5)
			else
				-- a door that leads nowhere: the motor catches, grinds and dies. Loud, and nothing opens.
				door.faultUntil = now + 15
				door.lever.CFrame = door.leverDown
				oneShot(door.body, "MetalHit", { Volume = 1.1, PlaybackSpeed = 0.8, RollOffMaxDistance = 200 })
				oneShot(door.body, "Buzz", { Volume = 0.9, PlaybackSpeed = 0.6, RollOffMaxDistance = 120 })
				levelEvents.Noise:Fire(door.point, (Config.ExitMotorNoise or 520) * 0.45, player)
				tell(player, "RELEASE FAULT", "the motor catches, grinds and dies. nothing behind this door.", 3.5)
				local run = exitRun
				task.delay(1.6, function()
					if exitRun == run and exitState == "POWERED" then
						door.lever.CFrame = door.leverUp
					end
				end)
			end
		elseif exitState == "OPENING" then
			tell(player, "RELEASE RUNNING", math.max(0, math.ceil(MOTOR_SECONDS - (serverNow() - motorStart))) .. " seconds", 1.5)
		elseif exitState == "OPEN" and door ~= genuine then
			tell(player, "RELEASE DEAD", "nothing behind this door. another one is open.", 2.5)
		end
	end

	Players.PlayerRemoving:Connect(function(player)
		lastKnock[player] = nil
		lastUse[player] = nil
	end)

	------------------------------------------------------------------
	-- Stepping through
	------------------------------------------------------------------

	local StoryTransfer = require(script.Parent:WaitForChild("StoryTransfer"))
	local function newTransfer(run)
		return StoryTransfer.new(TeleportService, function()
			return Instance.new("TeleportOptions")
		end, game.GameId, Config.DispatchPlaceId, Config.NextLevelPlaceId, function() return run == exitRun end)
	end
	local transfer = newTransfer(exitRun)

	local function teleportEveryone(run)
		if RunService:IsStudio() then return false, "Studio" end
		local sent = {}
		local ok, err
		for attempt = 1, 3 do
			if run ~= exitRun then return false, "round restarted" end
			local targets = Players:GetPlayers()
			if #targets == 0 then return true end
			ok, err = pcall(transfer.advance, targets, sent)
			if ok then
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
		local run = exitRun
		level0:SetAttribute("ExitBy", finder.DisplayName)
		level0:SetAttribute("ExitAt", serverNow())
		task.wait(Config.ExitTransition)
		if exitRun ~= run then
			return
		end
		local ok, err = teleportEveryone(run)
		if exitRun ~= run then return end
		if ok then
			-- everyone is on their way; stay "exiting" so it can't fire twice. If people are
			-- somehow still here much later (Level 1 unreachable), give them their screen back.
			task.wait(30)
			if exitRun ~= run or #Players:GetPlayers() == 0 then
				return
			end
			err = "players were still here 30 seconds after the teleport"
		end
		warn("[Level0] Teleport to Level 1 failed: " .. tostring(err))
		level0:SetAttribute("ExitError", if RunService:IsStudio() then "Studio" else tostring(err))
		level0:SetAttribute("ExitFailed", serverNow())
		-- the door stays open: walking back into the doorway tries again
		task.wait(5)
		if exitRun == run then exiting = false end
	end

	-- A teleport that fails after it started (full server, network) gets retried for that player.
	local retries = {}
	Players.PlayerRemoving:Connect(function(player) retries[player] = nil end)
	levelEvents.LevelRestart.Event:Connect(function() table.clear(retries) end)
	TeleportService.TeleportInitFailed:Connect(function(player, result, message, placeId, options)
		if RunService:IsStudio() or placeId ~= Config.NextLevelPlaceId or exitState ~= "OPEN" or player.Parent ~= Players then return end
		if not transfer.matches(player, options) then return end
		local round = exitRun
		warn(("[Level0] Teleport failed for %s: %s %s"):format(player.Name, tostring(result), tostring(message)))
		retries[player] = (retries[player] or 0) + 1
		if retries[player] > 3 then return end
		task.wait(2)
		if round ~= exitRun or player.Parent ~= Players or exitState ~= "OPEN" then return end
		local ok, err = pcall(transfer.advance, { player }, {})
		if not ok then warn("[Level0] Retry failed: " .. tostring(err)) end
	end)

	local triggerParams = OverlapParams.new()
	triggerParams.FilterType = Enum.RaycastFilterType.Include
	task.spawn(function()
		while true do
			task.wait(0.1)
			if exitState == "OPEN" and genuine and not exiting and os.clock() - openedAt > 0.6 then
				local characters, byCharacter = {}, {}
				for _, living in livingRoots() do
					table.insert(characters, living.character)
					byCharacter[living.character] = living.player
				end
				if #characters > 0 then
					triggerParams.FilterDescendantsInstances = characters
					for _, partHit in workspace:GetPartBoundsInBox(genuine.triggerCFrame, genuine.triggerSize, triggerParams) do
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

	------------------------------------------------------------------
	-- The painted arrows
	------------------------------------------------------------------

	local MARKER = Font.new("rbxasset://fonts/families/PermanentMarker.json")
	local trailParams = RaycastParams.new()
	trailParams.FilterType = Enum.RaycastFilterType.Exclude
	trailParams.RespectCanCollide = true

	-- Someone has been here before: scrawled "EXIT" arrows on the walls along the middle of the way
	-- to EVERY exit door (from every spawn), so they help you find the doors without saying which
	-- one is real. They stop well short of each door and only go up once the power is back.
	local function buildTrail()
		local folder = Instance.new("Folder")
		folder.Name = "ExitTrail"
		-- (one walking route per spawn, per door)
		local path = PathfindingService:CreatePath({ AgentRadius = 2, AgentHeight = 5.5, AgentCanJump = false, WaypointSpacing = 4 })
		local placed = {}
		local ignore = { itemsFolder }
		for _, other in doors do
			table.insert(ignore, other.model)
		end
		trailParams.FilterDescendantsInstances = ignore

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
				local hit = workspace:Raycast(eye, dir * 24, trailParams)
				if hit and math.abs(hit.Normal.Y) < 0.1 and (not best or hit.Distance < best.Distance) then
					-- the wall has to be flat and wide enough for the writing
					local n = Vector3.new(hit.Normal.X, 0, hit.Normal.Z).Unit
					local along = Vector3.new(-n.Z, 0, n.X)
					local flat = true
					for _, s in { -2.3, 2.3 } do
						local probe = workspace:Raycast(hit.Position + n + along * s, -n * 2, trailParams)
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
			local carrier = block(folder, "ExitArrow", Vector3.new(4.2, 2.2, 0.05), frame, Color3.new(1, 1, 1), Enum.Material.SmoothPlastic)
			carrier.Transparency = 1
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
			table.insert(placed, at)
		end

		for _, door in doors do
			local approach = door.point
			for _, spawnPoint in workspace:GetChildren() do
				if spawnPoint:IsA("SpawnLocation") and spawnPoint.Enabled then
					local ok = pcall(function()
						path:ComputeAsync(spawnPoint.Position + Vector3.new(0, 3, 0), approach)
					end)
					if ok and path.Status == Enum.PathStatus.Success then
						local waypoints = path:GetWaypoints()
						-- Mark the middle of the approach. The last stretch is for the knock test.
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
						warn("[Level0] No walking route from " .. spawnPoint:GetFullName() .. " to exit " .. door.id)
					end
					task.wait()
				end
			end
		end
		folder:SetAttribute("Arrows", #placed)
		return folder
	end

	-- The start of a run: secretly pick the door that really leads out. Of the others, one knocks
	-- back wrong ("liar") and one stays silent ("mute"). The paperwork rules them out separately:
	-- the maintenance board names one wrong door and a terminal names the other.
	local clues = { board = nil, terminal = nil }
	local function prepareRun()
		genuine = nil
		clues.board, clues.terminal = nil, nil
		if #doors == 0 then
			return
		end
		local forced = level0:GetAttribute("ForceExit")
		for _, door in doors do
			door.role = nil
			if door.id == forced then
				genuine = door
			end
		end
		genuine = genuine or doors[rng:NextInteger(1, #doors)]
		local others = {}
		for _, door in doors do
			if door ~= genuine then
				table.insert(others, door)
			end
		end
		if #others == 2 and rng:NextNumber() < 0.5 then
			others[1], others[2] = others[2], others[1]
		end
		for i, door in others do
			door.role = if i == 1 then "liar" else "mute"
		end
		if #others == 2 then
			local first = rng:NextInteger(1, 2)
			clues.board = others[first].sector
			clues.terminal = others[3 - first].sector
		elseif others[1] then
			clues.board, clues.terminal = others[1].sector, others[1].sector
		end
	end

	local exitClues = levelEvents:FindFirstChild("ExitClues")
	if exitClues then
		exitClues.OnInvoke = function()
			local sectors = {}
			for _, door in doors do
				table.insert(sectors, door.sector)
			end
			local survey = {}
			for _, door in doors do
				table.insert(survey, { sector = door.sector, position = door.point, authorized = door == genuine })
			end
			return { sectors = sectors, boardFault = clues.board, terminalFault = clues.terminal, survey = survey }
		end
	end

	------------------------------------------------------------------
	-- Power and restarts
	------------------------------------------------------------------

	local function restorePower()
		if exitState ~= "SEALED" then
			return -- once per run
		end
		level0:SetAttribute("PowerAt", serverNow())
		setExitState("POWERED")
		if trail then
			trail.Parent = itemsFolder
		end
		for _, door in doors do
			oneShot(door.body, "LightSwitch", { Volume = 1, PlaybackSpeed = 0.6, RollOffMaxDistance = 120 })
		end
		noticeRemote:FireAllClients("Power", "POWER RESTORED", "exit control network active. manual release required.", 4.5)
	end
	levelEvents.RestorePower.Event:Connect(function()
		restorePower()
	end)

	levelEvents.LevelRestart.Event:Connect(function()
		exitRun += 1
		transfer = newTransfer(exitRun)
		exiting = false
		for _, door in doors do
			door.model:SetAttribute("DoorOpen", false)
			door.model:SetAttribute("MotorStart", nil)
			door.model:SetAttribute("MotorLength", nil)
			door.model:SetAttribute("SignPulse", nil)
			door.knocks, door.answering, door.faultUntil = 0, false, 0
			door.knockToken += 1
		end
		for _, name in { "PowerAt", "ExitMotorStart", "ExitMotorLength", "ExitMotorAt" } do
			level0:SetAttribute(name, nil)
		end
		if trail then
			trail.Parent = nil -- back off the walls until the power returns
		end
		prepareRun()
		setExitState("SEALED")
		if level0:GetAttribute("AutoPower") == true then
			restorePower()
		end
	end)

	local relativeTrigger = exitModel:GetPivot():ToObjectSpace(trigger.CFrame)
	addDoor("A", exitModel, trigger.CFrame, trigger.Size)
	local candidates = workspace:FindFirstChild("ExitCandidates")
	if candidates then
		for _, model in candidates:GetChildren() do
			if model:IsA("Model") then
				addDoor(model:GetAttribute("ExitId") or model.Name, model, model:GetPivot() * relativeTrigger, trigger.Size)
			end
		end
		table.sort(doors, function(a, b)
			return a.id < b.id
		end)
	end
	prepareRun()
	setExitState("SEALED")
	task.spawn(function()
		local folder = buildTrail()
		trail = folder
		if exitState ~= "SEALED" then
			folder.Parent = itemsFolder
		end
	end)

	-- No breaker anyone can reach in this world (Level0World sets AutoPower): the exits start
	-- powered, so the level can still be finished.
	local function checkAutoPower()
		if level0:GetAttribute("AutoPower") == true then
			restorePower()
		end
	end
	level0:GetAttributeChangedSignal("AutoPower"):Connect(checkAutoPower)
	checkAutoPower()

	-- For testing (see the notes at the top of this section).
	level0:GetAttributeChangedSignal("ForcePower"):Connect(function()
		if level0:GetAttribute("ForcePower") then
			level0:SetAttribute("ForcePower", nil)
			restorePower()
		end
	end)
	level0:GetAttributeChangedSignal("ForceMotor"):Connect(function()
		if level0:GetAttribute("ForceMotor") then
			level0:SetAttribute("ForceMotor", nil)
			restorePower()
			if genuine then
				startMotor(genuine)
			end
		end
	end)

	-- In a blackout, with the power on, only the real exit's sign comes back for a moment.
	level0:GetAttributeChangedSignal("BlackoutStart"):Connect(function()
		local start, length = level0:GetAttribute("BlackoutStart"), level0:GetAttribute("BlackoutLength")
		if typeof(start) ~= "number" or typeof(length) ~= "number" or exitState ~= "POWERED" or not genuine then
			return
		end
		local run, door = exitRun, genuine
		task.delay(math.max(0, start + rng:NextNumber(0.35, 0.6) * length - serverNow()), function()
			if exitRun == run and exitState == "POWERED" and genuine == door then
				door.model:SetAttribute("SignPulse", serverNow())
			end
		end)
	end)

	-- With the power on, an exit door creaks and knocks now and then somewhere far away; you can
	-- follow it by ear. (Any of the doors: the sound alone doesn't say which one is real.)
	task.spawn(function()
		task.wait(60)
		while true do
			if exitState == "POWERED" and not exiting and #doors > 0 and #Players:GetPlayers() > 0 then
				local door = doors[rng:NextInteger(1, #doors)]
				oneShot(door.void, "DoorCreak", { Volume = 1.6, PlaybackSpeed = rng:NextNumber(0.7, 0.85), RollOffMode = Enum.RollOffMode.Linear, RollOffMinDistance = 20, RollOffMaxDistance = 550 })
				task.wait(rng:NextNumber(0.8, 1.6))
				for _ = 1, rng:NextInteger(2, 3) do
					oneShot(door.void, "Knock", { Volume = 1.4, PlaybackSpeed = rng:NextNumber(0.75, 0.9), RollOffMode = Enum.RollOffMode.Linear, RollOffMinDistance = 20, RollOffMaxDistance = 550 })
					task.wait(rng:NextNumber(0.4, 0.7))
				end
			end
			task.wait(rng:NextNumber(40, 75))
		end
	end)
else
	warn("[Level0] Exit Door, Next Level Teleporter or Level0Events is missing; the exit is disabled")
end
