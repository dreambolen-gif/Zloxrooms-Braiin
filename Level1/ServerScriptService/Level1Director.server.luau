-- Level1Director (server), V18: the layer of Level 1 around the story.
--
-- * Staff block doors (tag L1Door): slide open on their prompt, can need a key (KeyAttribute), never
--   shut on someone. The employee exit only "opens" during a blackout - into a dream.
-- * The store-wide BLACKOUT (ReplicatedStorage.Market.StoreBlackout): PA notice, emergency lamps,
--   flashlights for everyone. A MAJOR blackout is an objective: the generator key is in the pharmacy,
--   three fuses are hidden in three departments, the generator room panel takes them, the restart
--   lever brings the store back - and raises the receiving shutter for good (a new route) and files
--   the observation log. MINOR blackouts come back later on their own and open dock 3.
-- * LISTENING events (Market.ListeningUntil): the hum swells, the PA goes quiet, the shoppers freeze.
-- * DREAMS / mini-dimensions (workspace.Level1.Dimensions): locker 13's false back, the employee
--   exit and dock 3 during an outage, and rare random "you feel very tired" moments. Player attributes
--   DreamFadeAt / InDimension tell Level1Client what to show.
-- * Flashlights: Level1Remotes.Flashlight (on/off) -> character attribute FlashlightOn.
-- Nothing here runs during the confrontation, the cutscene or the chase; a blackout ends if they start.
--
-- Testing, from the server during a playtest:
--   game.ReplicatedStorage.Market:SetAttribute("DebugBlackout", "major")  -- or "minor" / "end" / "restore" (as if fixed)
--   game.ReplicatedStorage.Market:SetAttribute("DebugListening", true)
--   game.ReplicatedStorage.Market:SetAttribute("DebugDream", "GridHall")  -- FakeLevel0 / Poolrooms / GridHall / Level4 / wake

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local story = ReplicatedStorage:WaitForChild("Story")
local market = ReplicatedStorage:WaitForChild("Market")
local Data = require(market:WaitForChild("Data"))
local root = workspace:WaitForChild("Level1")
local block = root:WaitForChild("StaffBlock")
local dimensions = root:WaitForChild("Dimensions")
local spotsFolder = root:WaitForChild("Spots")

local remotes = ReplicatedStorage:FindFirstChild("Level1Remotes") or Instance.new("Folder")
remotes.Name = "Level1Remotes"
remotes.Parent = ReplicatedStorage
local function remote(name)
	local r = remotes:FindFirstChild(name) or Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = remotes
	return r
end
local flashRemote = remote("Flashlight")

local rng = Random.new()
local F = 3.17
local QUIET = { Confronting = true, Cutscene = true, Chase = true }
local startedAt = os.clock()

local function serverNow()
	return workspace:GetServerTimeNow()
end
local function phase()
	return story:GetAttribute("Phase") or "Start"
end
local function characters()
	local list = {}
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(list, p.Character)
		end
	end
	return list
end
local function rootOf(player)
	local c = player.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	local r = c and c:FindFirstChild("HumanoidRootPart")
	if h and r and h.Health > 0 then
		return r, h
	end
	return nil
end
local function attachSound(part, name, props)
	local sounds = story:FindFirstChild("Sounds")
	local template = sounds and sounds:FindFirstChild(name)
	if not template then
		return nil
	end
	local s = template:Clone()
	s.Looped = false
	for k, v in props or {} do
		s[k] = v
	end
	s.Parent = part
	return s
end
local function announce(text, style)
	market:SetAttribute("AnnounceText", text)
	market:SetAttribute("AnnounceStyle", style or "normal")
	market:SetAttribute("AnnounceAt", serverNow())
end
local function pick(list)
	return list[rng:NextInteger(1, #list)]
end

----------------------------------------------------------------------
-- Doors
----------------------------------------------------------------------

local sendToDream -- (defined below)

local function setupDoor(door)
	local prompt = door:FindFirstChildOfClass("ProximityPrompt")
	local offset = door:GetAttribute("SlideOffset")
	if not prompt or typeof(offset) ~= "Vector3" then
		return
	end
	local window = door.Parent:FindFirstChild(door.Name .. "_Window")
	local winOffset = if window then door.CFrame:ToObjectSpace(window.CFrame) else nil
	local closed = door.CFrame
	local opened = closed + offset
	local keyAttr = door:GetAttribute("KeyAttribute")
	local creak = attachSound(door, "Creak", { Volume = 0.45, PlaybackSpeed = if door:GetAttribute("Heavy") then 0.8 else 1.3, RollOffMaxDistance = 50 })
	local buzz = attachSound(door, "Buzz", { Volume = 0.5, PlaybackSpeed = 1.4, RollOffMaxDistance = 40 })
	if keyAttr then
		prompt:SetAttribute("MarketAction", "SlideDoor") -- MarketClient explains why it won't open
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	local isOpen, busy, closeAt = false, false, 0
	local function blocked()
		params.FilterDescendantsInstances = characters()
		return #workspace:GetPartBoundsInBox(closed, door.Size + Vector3.new(1.5, 0, 1.5), params) > 0
	end
	local function move(to, seconds)
		if creak then
			creak:Play()
		end
		local info = TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
		local tween = TweenService:Create(door, info, { CFrame = to })
		tween:Play()
		if window and winOffset then
			TweenService:Create(window, info, { CFrame = to * winOffset }):Play()
		end
		tween.Completed:Wait()
	end
	prompt.Triggered:Connect(function(player)
		if busy then
			return
		end
		if door:GetAttribute("BlackoutOnly") then
			-- the employee exit: locked, except when the power is out. Then it isn't an exit at all.
			if market:GetAttribute("StoreBlackout") and not QUIET[phase()] then
				sendToDream(player, "GridHall")
			elseif buzz then
				buzz:Play()
			end
			return
		end
		if keyAttr and not door:GetAttribute("Unlocked") then
			if player:GetAttribute(keyAttr) then
				door:SetAttribute("Unlocked", true)
			else
				if buzz then
					buzz:Play()
				end
				return
			end
		end
		if isOpen then
			closeAt = 0
			return
		end
		busy, isOpen = true, true
		closeAt = os.clock() + 9
		prompt.ActionText = "Close"
		move(opened, 0.6)
		busy = false
		task.spawn(function()
			while isOpen do
				task.wait(0.3)
				if os.clock() >= closeAt and not busy and not blocked() then
					busy = true
					move(closed, 0.8)
					isOpen, busy = false, false
					prompt.ActionText = "Open"
				end
			end
		end)
	end)
end
for _, d in CollectionService:GetTagged("L1Door") do
	if d:IsDescendantOf(root) then
		setupDoor(d)
	end
end

-- the receiving shutter: down until someone restores the power
local shutter = block:FindFirstChild("Shutter_Receiving", true)
local shutterDown = shutter and shutter.CFrame
local function raiseShutter()
	if not shutter or shutter:GetAttribute("Up") then
		return
	end
	shutter:SetAttribute("Up", true)
	local s = attachSound(shutter, "Rumble", { Volume = 0.8, PlaybackSpeed = 1.2, RollOffMaxDistance = 90 })
	if s then
		s:Play()
	end
	TweenService:Create(shutter, TweenInfo.new(3.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { CFrame = shutterDown + Vector3.new(0, 6.2, 0) }):Play()
end

-- dock 3: rolls up during an outage once receiving is open. Beyond it there should be a loading bay.
local dock = block:FindFirstChild("DockDoor", true)
local dockDown = dock and dock.CFrame
local dockBreach
if dock then
	dockBreach = Instance.new("Part")
	dockBreach.Name = "DockBreach"
	dockBreach.Anchored = true
	dockBreach.CanCollide = false
	dockBreach.CanQuery = false
	dockBreach.Transparency = 1
	dockBreach.Size = Vector3.new(16, 9, 4)
	dockBreach.CFrame = dockDown * CFrame.new(0, -0.8, 2)
	dockBreach.CanTouch = false
	dockBreach.Parent = dock.Parent
end
local function setDock(open)
	if not dock or (dock:GetAttribute("Open") == true) == open then
		return
	end
	dock:SetAttribute("Open", open)
	local s = attachSound(dock, "Rumble", { Volume = 0.7, PlaybackSpeed = 0.9, RollOffMaxDistance = 80 })
	if s then
		s:Play()
	end
	TweenService:Create(dock, TweenInfo.new(2.6, Enum.EasingStyle.Sine), { CFrame = if open then dockDown + Vector3.new(0, 8.6, 0) else dockDown }):Play()
	dock.CanCollide = not open
end

----------------------------------------------------------------------
-- Dreams / mini-dimensions
----------------------------------------------------------------------

local DIMENSIONS = {}
for _, m in dimensions:GetChildren() do
	local name = m:GetAttribute("Dimension")
	if name then
		local spawn
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") and d:GetAttribute("DreamSpawn") then
				spawn = d
			end
		end
		DIMENSIONS[name] = { model = m, spawn = spawn }
	end
end
local dreaming = {} -- [player] = { returnCF, endsAt }
local lastDream = {} -- [player] = os.clock()

local function safeSpot()
	local list = spotsFolder:GetChildren()
	local s = list[rng:NextInteger(1, #list)]
	return CFrame.new(s.Position + Vector3.new(0, 3, 0))
end

local function wake(player)
	local d = dreaming[player]
	if not d or d.waking then
		return
	end
	d.waking = true
	player:SetAttribute("DreamFadeAt", serverNow())
	task.wait(1.6)
	local r = rootOf(player)
	local back = d.returnCF or safeSpot()
	pcall(function()
		player:RequestStreamAroundAsync(back.Position, 3)
	end)
	if r then
		r.Parent:PivotTo(back)
		r.AssemblyLinearVelocity = Vector3.zero
	end
	dreaming[player] = nil
	player:SetAttribute("InDimension", nil)
	player:SetAttribute("DreamWokeAt", serverNow())
end

sendToDream = function(player, name, returnCF)
	local dim = DIMENSIONS[name]
	local r = rootOf(player)
	if not dim or not dim.spawn or not r or dreaming[player] or QUIET[phase()] then
		return false
	end
	dreaming[player] = { returnCF = returnCF or (r.CFrame + Vector3.new(0, 0.5, 0)), endsAt = os.clock() + 240 }
	lastDream[player] = os.clock()
	player:SetAttribute("DreamTarget", name)
	player:SetAttribute("DreamFadeAt", serverNow())
	task.wait(1.8)
	r = rootOf(player)
	if not r or not dreaming[player] then
		dreaming[player] = nil
		return false
	end
	pcall(function()
		player:RequestStreamAroundAsync(dim.spawn.Position, 4)
	end)
	r.Parent:PivotTo(dim.spawn.CFrame + Vector3.new(0, 3, 0))
	r.AssemblyLinearVelocity = Vector3.zero
	player:SetAttribute("InDimension", name)
	player:SetAttribute("DreamsVisited", (player:GetAttribute("DreamsVisited") or 0) + 1)
	return true
end

for _, d in dimensions:GetDescendants() do
	if d:IsA("BasePart") and d:GetAttribute("DreamExit") then
		local prompt = d:FindFirstChildOfClass("ProximityPrompt")
		if prompt then
			prompt.Triggered:Connect(function(player)
				wake(player)
			end)
		end
	end
end
Players.PlayerRemoving:Connect(function(player)
	dreaming[player] = nil
	lastDream[player] = nil
end)
-- everyone wakes up when the story needs them
story:GetAttributeChangedSignal("Phase"):Connect(function()
	if QUIET[phase()] then
		for p in dreaming do
			task.spawn(wake, p)
		end
	end
end)

-- locker 13's false back
for _, d in block:GetDescendants() do
	if d:IsA("ProximityPrompt") and d:GetAttribute("L1Locker") then
		local n = d:GetAttribute("L1Locker")
		d.Triggered:Connect(function(player)
			if n == 13 then
				if player:GetAttribute("Locker13Opened") then
					sendToDream(player, "FakeLevel0")
				else
					player:SetAttribute("Locker13Opened", true)
				end
			elseif n == 7 then
				player:SetAttribute("HasFlashlight", true) -- someone left a flashlight in here
			end
			player:SetAttribute("LockerOpenedAt", serverNow())
			player:SetAttribute("LockerOpened", n)
		end)
	end
end

----------------------------------------------------------------------
-- The blackout
----------------------------------------------------------------------

local staffAnchors = {}
for _, d in block:GetDescendants() do
	if d:IsA("BasePart") and d:GetAttribute("L1Anchor") == "Fuse" then
		table.insert(staffAnchors, d)
	end
end
local FLOOR_FUSE_REGIONS = { "BULK WAREHOUSE", "FOOD COURT", "FROZEN FOODS", "BACK STORAGE", "SEASONAL & BULK", "HOUSEHOLD" }
local keyAnchor
for _, d in block:GetDescendants() do
	if d:IsA("BasePart") and d:GetAttribute("L1Anchor") == "GeneratorKey" then
		keyAnchor = d
	end
end
local panel = block:FindFirstChild("FusePanel", true)
local lever = block:FindFirstChild("RestartLever", true)
local slots = {}
for _, d in block:GetDescendants() do
	if d:IsA("BasePart") and d:GetAttribute("FuseSlot") then
		slots[d:GetAttribute("FuseSlot")] = d
	end
end
local spawnedFolder = Instance.new("Folder")
spawnedFolder.Name = "Spawned"
spawnedFolder.Parent = root

local blackout = { active = false, kind = nil, endsAt = 0, majors = 0 }
local nextBlackoutAt = os.clock() + rng:NextNumber(300, 460)
local NEEDED = 3
market:SetAttribute("FusesNeeded", NEEDED)
market:SetAttribute("FusesInserted", 0)

local function setSlots()
	local n = market:GetAttribute("FusesInserted") or 0
	for i, s in slots do
		s.Color = if i <= n then Color3.fromRGB(255, 196, 60) else Color3.fromRGB(30, 30, 30)
		s.Material = if i <= n then Enum.Material.Neon else Enum.Material.SmoothPlastic
	end
	if lever then
		lever.Color = if n >= NEEDED then Color3.fromRGB(80, 230, 110) else Color3.fromRGB(200, 40, 40)
	end
end

local function makePickup(name, at, objectText, attrs, color, onTaken)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = Vector3.new(0.7, 1.1, 0.7)
	p.Shape = Enum.PartType.Cylinder
	p.Color = color or Color3.fromRGB(255, 196, 60)
	p.Material = Enum.Material.Neon
	p.Anchored = true
	p.CanCollide = false
	p.CFrame = CFrame.new(at + Vector3.new(0, 0.4, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	for k, v in attrs or {} do
		p:SetAttribute(k, v)
	end
	local glow = Instance.new("PointLight")
	glow.Range = 7
	glow.Brightness = 0.9
	glow.Color = p.Color
	glow.Parent = p
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Pick up"
	prompt.ObjectText = objectText
	prompt.HoldDuration = 0.35
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = p
	p.Parent = spawnedFolder
	local taken = false
	prompt.Triggered:Connect(function(player)
		if taken then
			return
		end
		if onTaken(player) ~= false then
			taken = true
			p:Destroy()
		end
	end)
	return p
end

local fuseLabels = {}
local function spawnFuses()
	for _, c in spawnedFolder:GetChildren() do
		if c.Name == "Fuse" then
			c:Destroy()
		end
	end
	local need = NEEDED - (market:GetAttribute("FusesInserted") or 0)
	for _, p in Players:GetPlayers() do
		need -= (p:GetAttribute("FusesHeld") or 0)
	end
	fuseLabels = {}
	if need <= 0 then
		return
	end
	-- candidates: rooms in the staff block (receiving only once its shutter is up) and spots on the shop floor
	local cands = {}
	for _, a in staffAnchors do
		local label = a:GetAttribute("Label")
		if label ~= "RECEIVING" or (shutter and shutter:GetAttribute("Up")) then
			table.insert(cands, { pos = a.Position, label = label, staff = true })
		end
	end
	for _, region in FLOOR_FUSE_REGIONS do
		local list = {}
		for _, s in spotsFolder:GetChildren() do
			if s:GetAttribute("Region") == region then
				table.insert(list, s)
			end
		end
		if #list > 0 then
			table.insert(cands, { pos = pick(list).Position, label = region, staff = false })
		end
	end
	-- always at least one in the staff block and one out on the floor, all in different places
	local chosen, used = {}, {}
	local function take(filter)
		local pool = {}
		for i, c in cands do
			if not used[i] and filter(c) then
				table.insert(pool, i)
			end
		end
		if #pool > 0 then
			local i = pick(pool)
			used[i] = true
			table.insert(chosen, cands[i])
		end
	end
	take(function(c) return c.staff end)
	take(function(c) return not c.staff end)
	while #chosen < need and #chosen < #cands do
		take(function() return true end)
	end
	for i = 1, math.min(need, #chosen) do
		local c = chosen[i]
		table.insert(fuseLabels, c.label)
		makePickup("Fuse", c.pos, "60A fuse", { FuseLabel = c.label }, nil, function(player)
			player:SetAttribute("FusesHeld", (player:GetAttribute("FusesHeld") or 0) + 1)
			player:SetAttribute("FuseTakenAt", serverNow())
			-- remove its label from the list the stock terminal shows
			for k, l in fuseLabels do
				if l == c.label then
					table.remove(fuseLabels, k)
					break
				end
			end
			market:SetAttribute("FuseLabels", table.concat(fuseLabels, "|"))
			return true
		end)
	end
	market:SetAttribute("FuseLabels", table.concat(fuseLabels, "|"))
	-- the PA will lie about one place
	local liars = {}
	for _, r in FLOOR_FUSE_REGIONS do
		if not table.find(fuseLabels, r) then
			table.insert(liars, r)
		end
	end
	market:SetAttribute("FakeFuseLabel", if #liars > 0 then pick(liars) else "AISLE 13")
end

local function spawnKey()
	if not keyAnchor or spawnedFolder:FindFirstChild("GeneratorKey") then
		return
	end
	for _, d in block:GetDescendants() do
		if d:GetAttribute("KeyAttribute") == "GeneratorKey" and d:GetAttribute("Unlocked") then
			return -- the door already has the key in it
		end
	end
	local key = makePickup("GeneratorKey", keyAnchor.Position - Vector3.new(0, 0.35, 0), "Generator key", nil, Color3.fromRGB(230, 220, 160), function(player)
		player:SetAttribute("GeneratorKey", true)
		return true
	end)
	key.Size = Vector3.new(0.25, 0.9, 0.5)
	key.Shape = Enum.PartType.Block
	local prompt = key:FindFirstChildOfClass("ProximityPrompt")
	prompt:SetAttribute("MarketAction", "KeyPickup")
	prompt:SetAttribute("KeyLabel", "GENERATOR KEY")
	prompt:SetAttribute("KeyHint", "staff only - the generator room, down the staff hallway")
end

local function setEmergency(on)
	for _, e in CollectionService:GetTagged("EmergencyLight") do
		local l = e:FindFirstChildWhichIsA("Light")
		if l then
			l.Enabled = on
			l.Brightness = if on then 2.2 else 0
		end
		e.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
		e.Color = if on then Color3.fromRGB(255, 60, 40) else Color3.fromRGB(60, 20, 18)
	end
end

local function startBlackout(kind)
	if blackout.active or QUIET[phase()] then
		return false
	end
	blackout.active, blackout.kind = true, kind
	blackout.endsAt = if kind == "major" then os.clock() + 600 else os.clock() + rng:NextNumber(55, 85)
	if kind == "major" then
		blackout.majors += 1
	end
	market:SetAttribute("StoreBlackout", true)
	market:SetAttribute("BlackoutKind", kind)
	market:SetAttribute("BlackoutAt", serverNow())
	market:SetAttribute("BlackoutObjective", kind == "major")
	setEmergency(true)
	for _, p in Players:GetPlayers() do
		p:SetAttribute("HasFlashlight", true)
	end
	if kind == "major" then
		spawnKey()
		spawnFuses()
	end
	if shutter and shutter:GetAttribute("Up") then
		setDock(true)
	end
	task.delay(2.2, function()
		if blackout.active then
			announce(pick(Data.BlackoutAnnouncements.start), "normal")
		end
	end)
	return true
end

local function endBlackout(reason)
	if not blackout.active then
		return
	end
	local wasMajor = blackout.kind == "major"
	blackout.active, blackout.kind = false, nil
	market:SetAttribute("StoreBlackout", nil)
	market:SetAttribute("BlackoutKind", nil)
	market:SetAttribute("BlackoutObjective", nil)
	market:SetAttribute("PowerBackAt", serverNow())
	setEmergency(false)
	setDock(false)
	for _, c in spawnedFolder:GetChildren() do
		if c.Name == "Fuse" then
			c:Destroy() -- fuses nobody found go back to wherever fuses go
		end
	end
	market:SetAttribute("FuseLabels", nil)
	if reason == "restored" then
		market:SetAttribute("PowerRestored", (market:GetAttribute("PowerRestored") or 0) + 1)
		market:SetAttribute("FusesInserted", 0)
		setSlots()
		raiseShutter()
		-- the observation log turns up on the generator room's workbench
		if not block:FindFirstChild("Doc_ObservationLog", true) and panel then
			local doc = Instance.new("Part")
			doc.Name = "Doc_ObservationLog"
			doc.Size = Vector3.new(1.6, 1.1, 0.15)
			doc.Color = Color3.fromRGB(20, 40, 28)
			doc.Material = Enum.Material.Neon
			doc.Anchored = true
			doc.CanCollide = false
			doc.CFrame = CFrame.lookAt(Vector3.new(405, F + 3.9, -114), Vector3.new(405, F + 3.9, -100))
			local prompt = Instance.new("ProximityPrompt")
			prompt.ActionText = "Read"
			prompt.ObjectText = "Terminal (new)"
			prompt.MaxActivationDistance = 7
			prompt.HoldDuration = 0.15
			prompt.RequiresLineOfSight = false
			prompt:SetAttribute("MarketDoc", "ObservationLog")
			prompt.Parent = doc
			doc.Parent = panel.Parent
		end
		announce(pick(Data.BlackoutAnnouncements.restored), "normal")
	elseif reason == "timeout" then
		announce(pick(Data.BlackoutAnnouncements.restored), "normal")
	end
	-- the next one
	if wasMajor and reason ~= "restored" then
		nextBlackoutAt = os.clock() + rng:NextNumber(150, 240) -- it will try again until someone fixes it
	else
		nextBlackoutAt = os.clock() + rng:NextNumber(260, 420)
	end
end

if panel then
	local prompt = panel:FindFirstChildOfClass("ProximityPrompt")
	local clunk = attachSound(panel, "Clang", { Volume = 0.5, PlaybackSpeed = 1.5, RollOffMaxDistance = 40 })
	prompt.Triggered:Connect(function(player)
		local held = player:GetAttribute("FusesHeld") or 0
		if held <= 0 then
			return
		end
		local n = math.min(NEEDED, (market:GetAttribute("FusesInserted") or 0) + held)
		market:SetAttribute("FusesInserted", n)
		player:SetAttribute("FusesHeld", 0)
		if clunk then
			clunk:Play()
		end
		setSlots()
	end)
end
if lever then
	local prompt = lever:FindFirstChildOfClass("ProximityPrompt")
	local up = lever.CFrame
	local hum = attachSound(lever, "Rumble", { Volume = 1, PlaybackSpeed = 0.6, RollOffMaxDistance = 200 })
	prompt.Triggered:Connect(function(player)
		if (market:GetAttribute("FusesInserted") or 0) < NEEDED or not blackout.active then
			return
		end
		if (market:GetAttribute("ListeningUntil") or 0) > serverNow() then
			player:SetAttribute("LeverFailedAt", serverNow()) -- "the generator is louder than you"
			return
		end
		lever.CFrame = up * CFrame.Angles(math.rad(-60), 0, 0)
		if hum then
			hum:Play()
		end
		player:SetAttribute("RestoredPower", (player:GetAttribute("RestoredPower") or 0) + 1)
		task.delay(1.5, function()
			endBlackout("restored")
			lever.CFrame = up
		end)
	end)
end
setSlots()

-- the employee exit and dock 3 during an outage
-- (polled rather than Touched, so it also catches someone who is standing in the doorway when it opens)
local breachParams = OverlapParams.new()
breachParams.FilterType = Enum.RaycastFilterType.Include
local function checkDockBreach()
	if not dockBreach or not dock:GetAttribute("Open") then
		return
	end
	breachParams.FilterDescendantsInstances = characters()
	for _, hit in workspace:GetPartBoundsInBox(dockBreach.CFrame, dockBreach.Size, breachParams) do
		if hit.Name == "HumanoidRootPart" then
			local player = Players:GetPlayerFromCharacter(hit.Parent)
			if player and not dreaming[player] then
				task.spawn(sendToDream, player, "Poolrooms", CFrame.new(491, F + 3, -100))
			end
		end
	end
end

----------------------------------------------------------------------
-- Listening events
----------------------------------------------------------------------

local nextListening = os.clock() + rng:NextNumber(200, 320)
local function startListening()
	if QUIET[phase()] then
		return
	end
	market:SetAttribute("ListeningAt", serverNow())
	market:SetAttribute("ListeningUntil", serverNow() + rng:NextNumber(10, 15))
end

----------------------------------------------------------------------
-- Flashlights
----------------------------------------------------------------------

flashRemote.OnServerEvent:Connect(function(player, on)
	if typeof(on) ~= "boolean" then
		return
	end
	local c = player.Character
	if c and player:GetAttribute("HasFlashlight") then
		c:SetAttribute("FlashlightOn", on)
	end
end)

----------------------------------------------------------------------
-- Debug hooks
----------------------------------------------------------------------

market:GetAttributeChangedSignal("DebugBlackout"):Connect(function()
	local v = market:GetAttribute("DebugBlackout")
	if not v then
		return
	end
	market:SetAttribute("DebugBlackout", nil)
	if v == "end" then
		endBlackout("timeout")
	elseif v == "restore" then
		market:SetAttribute("FusesInserted", NEEDED)
		setSlots()
		endBlackout("restored")
	elseif not startBlackout(v) then
		warn("[Level1] couldn't start a blackout now")
	end
end)
market:GetAttributeChangedSignal("DebugListening"):Connect(function()
	if market:GetAttribute("DebugListening") then
		market:SetAttribute("DebugListening", nil)
		startListening()
	end
end)
market:GetAttributeChangedSignal("DebugDream"):Connect(function()
	local v = market:GetAttribute("DebugDream")
	if not v then
		return
	end
	market:SetAttribute("DebugDream", nil)
	for _, p in Players:GetPlayers() do
		if v == "wake" then
			task.spawn(wake, p)
		else
			task.spawn(sendToDream, p, v)
		end
	end
end)

----------------------------------------------------------------------
-- The loop
----------------------------------------------------------------------

story:GetAttributeChangedSignal("Phase"):Connect(function()
	if QUIET[phase()] then
		endBlackout("story")
		market:SetAttribute("ListeningUntil", nil)
	end
end)

local DREAM_POOL = { "FakeLevel0", "Poolrooms", "GridHall", "Level4" }
local nextDreamRoll = os.clock() + 360
local nextBlackoutPA = 0

task.spawn(function()
	while true do
		task.wait(1)
		local now = os.clock()
		local ph = phase()
		-- blackouts
		if blackout.active then
			if now >= blackout.endsAt then
				endBlackout("timeout")
			elseif now >= nextBlackoutPA then
				nextBlackoutPA = now + rng:NextNumber(35, 60)
				local line = pick(Data.BlackoutAnnouncements.during)
				line = line:gsub("{lastZone}", pick(Data.FakeAisles))
				line = line:gsub("{fakeZone}", market:GetAttribute("FakeFuseLabel") or "AISLE 13")
				announce(line, if rng:NextNumber() < 0.3 then "distorted" else "normal")
			end
		elseif not QUIET[ph] and now >= nextBlackoutAt and #Players:GetPlayers() > 0 then
			-- the first outage is always the big one; after that the generator is fragile
			local restored = (market:GetAttribute("PowerRestored") or 0) > 0
			local kind = if not restored then "major" elseif rng:NextNumber() < 0.2 then "major" else "minor"
			if startBlackout(kind) then
				nextBlackoutPA = now + rng:NextNumber(25, 40)
			else
				nextBlackoutAt = now + 30
			end
		end
		checkDockBreach()
		-- listening events (more likely in the dark)
		if now >= nextListening then
			nextListening = now + (if blackout.active then rng:NextNumber(70, 120) else rng:NextNumber(180, 300))
			if not QUIET[ph] and now - startedAt > 120 then
				startListening()
			end
		end
		-- dreams: overstaying, falling out of the world, and the rare random "you feel very tired"
		for p, d in dreaming do
			local r = rootOf(p)
			if not d.waking and (now >= d.endsAt or (r and r.Position.Y < -40) or not p.Parent) then
				task.spawn(wake, p)
			end
		end
		if now >= nextDreamRoll then
			nextDreamRoll = now + 60
			if not QUIET[ph] and now - startedAt > 420 then
				for _, p in Players:GetPlayers() do
					local chance = if blackout.active then 0.08 else 0.03
					if not dreaming[p] and now - (lastDream[p] or -1e9) > 480 and rng:NextNumber() < chance then
						p:SetAttribute("DrowsyAt", serverNow()) -- Level1Client: yawning, heavy eyes
						task.delay(7, function()
							if p.Parent and not QUIET[phase()] then
								sendToDream(p, pick(DREAM_POOL))
							end
						end)
					end
				end
			end
		end
	end
end)

-- people who join during an outage get a flashlight too
Players.PlayerAdded:Connect(function(p)
	if blackout.active then
		p:SetAttribute("HasFlashlight", true)
	end
end)
