-- Story director (server): the MustacheSheepp0 storyline in Level 1.
--
-- Tasks (StoryClient shows them on screen):
--   1. Talk to MustacheSheepp0         Phase "Start"
--   2. Talk to the sad noob            Phase "MetHost"
--   3. Talk to MustacheSheepp0 again   Phase "Warned"   (after the noob: dimmer, the camcorder look returns)
--                                      Phase "Confronting" while he talks: the lights flicker, a dark aura
--   4. Follow his clues to the letter   Phase "Confronted" (a receipt at the registers, the
--                                      recalled item in aisle 6, the staff key, locker 3)
--   5. Go to the vending machine       Phase "NoteRead"
-- Then Phase "Cutscene" (he transforms, eats the noob, the vending machine swallows you) and
-- Phase "Chase" (the plumbing tunnel, about a minute; the door at the end leads to the next level).
-- Everything you see and hear is done by StoryClient from these attributes on ReplicatedStorage.Story.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local TeleportService = game:GetService("TeleportService")

local story = ReplicatedStorage:WaitForChild("Story")
local remotes = story:WaitForChild("Remotes")
local dialogRemote = remotes:WaitForChild("Dialog")
local noteRemote = remotes:WaitForChild("Note")
local caughtRemote = remotes:WaitForChild("Caught")

local NEXT_LEVEL = 15940098142
local CUTSCENE_LENGTH = 21 -- seconds; StoryClient's cutscene is timed to this
local CHASE_SPEED = 22
local VENDING_POINT = Vector3.new(152.9, 6, -103.5) -- in front of the vending machine
local TYPE_SPEED, LINE_HOLD = 0.035, 1.7 -- must match StoryClient

local HOST, NOOB, BACON = "MustacheSheepp0", "Sad noob", "Sad Bacon"

local function storyAnchor(name, fallback)
	local shell = workspace:FindFirstChild("KostcoEnvironment")
	local market = shell and shell:FindFirstChild("Market")
	local links = market and market:FindFirstChild("GameplayAnchors")
	local anchor = links and links:FindFirstChild(name)
	if anchor and anchor:IsA("BasePart") then
		return anchor.CFrame
	end
	return fallback
end

local function serverNow()
	return workspace:GetServerTimeNow()
end

local function setPhase(phase)
	story:SetAttribute("Phase", phase)
	story:SetAttribute("PhaseAt", serverNow())
end
setPhase("Start")
story:SetAttribute("VHS", false)
story:SetAttribute("BlackoutAt", nil)

-- The NPCs. (A player can be called MustacheSheepp0 too, so never look them up by name later.)
local function findNpc(name)
	for _, child in workspace:GetChildren() do
		if child.Name == name and child:IsA("Model") and not Players:GetPlayerFromCharacter(child) then
			return child
		end
	end
	return nil
end
local npcs = { [HOST] = findNpc(HOST), [NOOB] = findNpc(NOOB), [BACON] = findNpc(BACON) }

local costume = require(story:WaitForChild("MustacheCostume"))
story:GetAttributeChangedSignal("Phase"):Connect(function()
	local phase = story:GetAttribute("Phase")
	local actor = npcs[HOST]
	if actor then
		local agitated = phase == "Confronting" or phase == "Confronted" or phase == "NoteRead"
		costume.setStage(actor, if agitated then 2 else 1)
	end
end)

do
	-- references for the clients
	local refs = story:FindFirstChild("Refs") or Instance.new("Folder")
	refs.Name = "Refs"
	refs:ClearAllChildren()
	for key, name in { Host = HOST, Noob = NOOB, Bacon = BACON } do
		local ref = Instance.new("ObjectValue")
		ref.Name = key
		ref.Value = npcs[name]
		ref.Parent = refs
	end
	refs.Parent = story
	-- clean copies of the two actors for the cutscene and the tunnel, so even people who join late
	-- have them after the real NPCs step aside
	local actors = story:FindFirstChild("Actors") or Instance.new("Folder")
	actors.Name = "Actors"
	actors:ClearAllChildren()
	for _, name in { HOST, NOOB } do
		local npc = npcs[name]
		if npc then
			local copy = npc:Clone()
			for _, d in copy:GetDescendants() do
				if d:IsA("BaseScript") or d:IsA("ProximityPrompt") or d:IsA("ScreenGui") or d:IsA("RemoteEvent") then
					d:Destroy()
				end
			end
			copy.Parent = actors
		end
	end
	actors.Parent = story
end

----------------------------------------------------------------------
-- Dialog
----------------------------------------------------------------------

local LINES = {
	HostWelcome = {
		"Oh! A visitor! Hi there, I'm MustacheSheepp0.",
		"Welcome to my market. Everything here is free... for you.",
		"You're safe here. For a certain amount of time, anyway.",
		"Go on, look around! Say hello to my friends. They don't get many visitors.",
	},
	HostIdle = {
		"Have you met my friends yet? The little one in yellow is very shy.",
		"Go say hello. I'll be right here. I'm always right here.",
	},
	NoobBefore = {
		"...",
		"Have you talked to him yet? MustacheSheepp0?",
		"Talk to him first. Then come back to me. ...If he lets you.",
	},
	NoobWarning = {
		"You talked to him. I saw.",
		"Don't trust MustacheSheepp0. He's evil.",
		"I've been stuck in here for fifteen years. This is his world... the lights, the doors, us.",
		"He told you it's safe here, didn't he? For a certain amount of time?",
		"Ask him how long. Go on... ask him. Watch the lights when you do.",
		"And if you find a way out... please. Take me with you.",
	},
	NoobAfter = {
		"Go on. Ask him how long.",
		"I'll be right here.",
	},
	HostConfront = {
		"...You've been talking to the noob.",
		"He tells everyone the same story. Fifteen years, the same story.",
		"You want to know how long you're safe?",
		"Not long. Not long at all.",
		"I left you a letter. Go on... read it.",
		"I'll be waiting.",
	},
	HostWaiting = {
		"Read the letter.",
		"Tick... tock.",
	},
	NoobScared = {
		"The lights... he's angry. What did you say to him?",
		"Whatever that letter says... be ready to run.",
	},
	Bacon = {
		"...",
		"He lets us shop here.",
		"Forever.",
	},
	BaconLate = {
		"...",
		"Do you hear it humming? The vending machine.",
		"It only hums when it's hungry.",
	},
}

local function lineLength(line)
	return #line * TYPE_SPEED + LINE_HOLD
end
local function dialogLength(lines)
	local total = 0
	for _, line in lines do
		total += lineLength(line)
	end
	return total
end

local talking = {}
-- `mood` changes how StoryClient shows it ("confront", "eerie"). onDone runs even if the player
-- leaves, so the story never gets stuck.
local function talk(player, speaker, lines, mood, onDone)
	if talking[player] then
		return false
	end
	talking[player] = true
	dialogRemote:FireClient(player, speaker, lines, mood)
	task.delay(dialogLength(lines), function()
		talking[player] = nil
		if onDone then
			onDone()
		end
	end)
	return true
end
Players.PlayerRemoving:Connect(function(player)
	talking[player] = nil
end)

----------------------------------------------------------------------
-- The note
----------------------------------------------------------------------

-- Once the note is read, a cold light comes on over the vending machine, drawing you to it.
local vendLight
local function lightVending()
	if vendLight then
		return
	end
	vendLight = Instance.new("Part")
	vendLight.Name = "VendingSpotlight"
	vendLight.Anchored = true
	vendLight.CanCollide = false
	vendLight.CanQuery = false
	vendLight.CanTouch = false
	vendLight.Transparency = 1
	vendLight.Size = Vector3.one * 0.5
	vendLight.CFrame = CFrame.lookAt(Vector3.new(152.9, 24, -100), Vector3.new(152.9, 6, -108.5))
	local spot = Instance.new("SpotLight")
	spot.Face = Enum.NormalId.Front
	spot.Angle = 45
	spot.Range = 34
	spot.Brightness = 0
	spot.Color = Color3.fromRGB(200, 220, 255)
	spot.Shadows = true
	spot.Parent = vendLight
	local glow = Instance.new("PointLight")
	glow.Range = 12
	glow.Brightness = 0
	glow.Color = Color3.fromRGB(200, 220, 255)
	glow.Parent = vendLight
	vendLight.Parent = workspace
	local TweenService = game:GetService("TweenService")
	TweenService:Create(spot, TweenInfo.new(2.5, Enum.EasingStyle.Sine), { Brightness = 3 }):Play()
	TweenService:Create(glow, TweenInfo.new(2.5, Enum.EasingStyle.Sine), { Brightness = 0.6 }):Play()
end

-- The clue trail: his letter waits in locker 3 of the staff room, behind the key-locked door.
-- A receipt at the registers (Stage A) says where the staff key was lost (randomized every
-- run); the recalled item in aisle 6 (Stage B) spells the rest out. The keys are picked up
-- per player, like the staff keycard.
local extras = workspace:WaitForChild("MarketExtras")
local rng = Random.new()

local receipt, aisleItem, lockerKey, maintenanceKey
local note

local function warmGlow(part, range)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 236, 200)
	light.Brightness = 0.8
	light.Range = range or 7
	light.Parent = part
end

local function docPrompt(part, docId, objectText)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Read"
	prompt.ObjectText = objectText
	prompt.HoldDuration = 0.3
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("MarketDoc", docId)
	prompt.Parent = part
	return prompt
end

-- a small key that lives at a spot; picking it up is per player
local function spawnKey(name, objectText, position, attribute, label, hint)
	local key = Instance.new("Part")
	key.Name = name
	key.Anchored = true
	key.CanCollide = false
	key.CastShadow = false
	key.Size = Vector3.new(0.7, 0.08, 0.25)
	key.Color = Color3.fromRGB(212, 168, 60)
	key.Material = Enum.Material.Metal
	key.CFrame = CFrame.new(position) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	warmGlow(key, 5)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Pick up"
	prompt.ObjectText = objectText
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0.3
	prompt:SetAttribute("MarketAction", "KeyPickup")
	prompt:SetAttribute("KeyLabel", label)
	prompt:SetAttribute("KeyHint", hint)
	prompt.Parent = key
	prompt.Triggered:Connect(function(player)
		player:SetAttribute(attribute, true)
	end)
	key.Parent = extras
	return key
end

-- Stage A: the receipt, left on one of the register counters
local spawnAisleClue -- (forward declaration: the receipt's prompt reveals the aisle item)
local function spawnReceipt()
	if receipt then
		return
	end
	local registers = { -30.99, -16.4, -2.52 }
	local x = registers[rng:NextInteger(1, #registers)]
	receipt = Instance.new("Part")
	receipt.Name = "UnusualReceipt"
	receipt.Anchored = true
	receipt.CanCollide = false
	receipt.CastShadow = false
	receipt.Size = Vector3.new(0.7, 0.02, 0.9)
	receipt.Color = Color3.fromRGB(240, 240, 232)
	receipt.Material = Enum.Material.SmoothPlastic
	receipt.CFrame = storyAnchor("UnusualReceipt", CFrame.new(x + 0.4, 6.17, -10.9) * CFrame.Angles(0, math.rad(-12), 0))
	warmGlow(receipt, 6)
	local prompt = docPrompt(receipt, "UnusualReceipt", "Receipt")
	prompt.Triggered:Connect(function()
		spawnAisleClue() -- Stage B: the trail continues in aisle 6
	end)
	receipt.Parent = extras
end

-- Stage B: the recalled item from the receipt, shelved with the stock in aisle 6
function spawnAisleClue()
	if aisleItem then
		return
	end
	aisleItem = Instance.new("Part")
	aisleItem.Name = "RecalledItem"
	aisleItem.Anchored = true
	aisleItem.CanCollide = false
	aisleItem.CastShadow = false
	aisleItem.Size = Vector3.new(2, 1.5, 1.5)
	aisleItem.Color = Color3.fromRGB(236, 230, 200)
	aisleItem.Material = Enum.Material.SmoothPlastic
	aisleItem.CFrame = storyAnchor("RecalledItem", CFrame.new(-27.9, 11.2, -99.5) * CFrame.Angles(0, math.rad(14), 0))
	do
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Front
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 100
		gui.Parent = aisleItem
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Text = "RECALLED\nITEM 0-6-13"
		label.TextScaled = true
		label.FontFace = Font.new("rbxasset://fonts/families/IndieFlower.json")
		label.TextColor3 = Color3.fromRGB(60, 40, 40)
		label.Parent = gui
	end
	warmGlow(aisleItem, 5)
	docPrompt(aisleItem, "AisleClue", "Recalled item")
	aisleItem.Parent = extras
end

-- the staff key, lost somewhere in the store (the receipt says where)
local function spawnLockerKey()
	if lockerKey then
		return
	end
	local spots = extras:WaitForChild("LockerKeySpots"):GetChildren()
	local spot = spots[rng:NextInteger(1, #spots)]
	story:SetAttribute("LockerKeySpot", spot:GetAttribute("Label"))
	lockerKey = spawnKey("LockerKey", "Staff locker key", spot.Position + Vector3.new(0, 0.06, 0),
		"LockerKey", "STAFF LOCKER KEY", "it opens the staff room")
end

-- the maintenance key, kept in locker 3 (the recalled item says so)
local function spawnMaintenanceKey()
	if maintenanceKey then
		return
	end
	maintenanceKey = spawnKey("MaintenanceKey", "Maintenance key", storyAnchor("MaintenanceKey", CFrame.new(-83.7, 3.28, 54.5)).Position,
		"MaintenanceKey", "MAINTENANCE KEY", "it opens the maintenance room")
end

-- his letter, waiting on the workbench in the maintenance room (behind the key-locked door)
local function spawnNote()
	if note then
		return
	end
	note = Instance.new("Part")
	note.Name = "Note"
	note.Anchored = true
	note.CanCollide = false
	note.CastShadow = false
	note.Size = Vector3.new(0.9, 0.02, 1.2)
	note.Color = Color3.fromRGB(236, 230, 212)
	note.Material = Enum.Material.SmoothPlastic
	note.CFrame = storyAnchor("MaintenanceNote", CFrame.new(-27.2, 6.34, 67.2) * CFrame.Angles(0, math.rad(23), 0))
	local scribble = Instance.new("SurfaceGui")
	scribble.Face = Enum.NormalId.Top
	scribble.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	scribble.PixelsPerStud = 120
	scribble.Parent = note
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Size = UDim2.fromScale(0.86, 0.8)
	text.Position = UDim2.fromScale(0.07, 0.1)
	text.Text = "walk to the\nvending machine"
	text.TextScaled = true
	text.FontFace = Font.new("rbxasset://fonts/families/IndieFlower.json")
	text.TextColor3 = Color3.fromRGB(60, 40, 40)
	text.Parent = scribble
	warmGlow(note, 7)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Read"
	prompt.ObjectText = "Note"
	prompt.HoldDuration = 0.3
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = note
	prompt.Triggered:Connect(function(player)
		noteRemote:FireClient(player, "walk to the vending machine")
		if story:GetAttribute("Phase") == "Confronted" then
			setPhase("NoteRead")
			lightVending()
		end
	end)
	note.Parent = extras
end

local function startClueTrail()
	spawnReceipt()
	spawnLockerKey()
	spawnMaintenanceKey()
	spawnNote()
end

----------------------------------------------------------------------
-- Talking to the NPCs
----------------------------------------------------------------------

local function hookPrompt(npc, partName, objectText, handler)
	if not npc then
		warn("[Story] missing NPC " .. objectText)
		return
	end
	local host = npc:FindFirstChild(partName) or npc:FindFirstChild("Head")
	local prompt = host and host:FindFirstChildOfClass("ProximityPrompt")
	if not prompt then
		prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Talk"
		prompt.RequiresLineOfSight = false
		prompt.Parent = host
	end
	-- the old free-model talk scripts are replaced by this
	for _, d in prompt:GetDescendants() do
		if d:IsA("BaseScript") then
			d.Enabled = false
		end
	end
	prompt.ObjectText = objectText
	prompt.Triggered:Connect(handler)
end

local confronting = false
local function confront(player)
	if confronting or talking[player] then
		return
	end
	confronting = true
	local lines = LINES.HostConfront
	setPhase("Confronting")
	-- everyone's lights die together when he says the last line
	story:SetAttribute("BlackoutAt", serverNow() + dialogLength(lines) - lineLength(lines[#lines]) + 0.15)
	talk(player, HOST, lines, "confront", function()
		setPhase("Confronted")
		startClueTrail()
	end)
end

hookPrompt(npcs[HOST], "UpperTorso", HOST, function(player)
	local phase = story:GetAttribute("Phase")
	if phase == "Start" then
		talk(player, HOST, LINES.HostWelcome, nil, function()
			if story:GetAttribute("Phase") == "Start" then
				setPhase("MetHost")
			end
		end)
	elseif phase == "MetHost" then
		talk(player, HOST, LINES.HostIdle)
	elseif phase == "Warned" then
		confront(player)
	elseif phase == "Confronted" or phase == "NoteRead" then
		talk(player, HOST, LINES.HostWaiting, "eerie")
	end
end)

hookPrompt(npcs[NOOB], "Torso", NOOB, function(player)
	local phase = story:GetAttribute("Phase")
	if phase == "Start" then
		talk(player, NOOB, LINES.NoobBefore)
	elseif phase == "MetHost" then
		talk(player, NOOB, LINES.NoobWarning, nil, function()
			if story:GetAttribute("Phase") == "MetHost" then
				setPhase("Warned")
				story:SetAttribute("VHS", true)
			end
		end)
	elseif phase == "Warned" then
		talk(player, NOOB, LINES.NoobAfter)
	elseif phase == "Confronting" or phase == "Confronted" or phase == "NoteRead" then
		talk(player, NOOB, LINES.NoobScared)
	end
end)

hookPrompt(npcs[BACON], "UpperTorso", BACON, function(player)
	local phase = story:GetAttribute("Phase")
	if phase == "Confronted" or phase == "NoteRead" then
		talk(player, BACON, LINES.BaconLate, "eerie")
	elseif phase ~= "Cutscene" and phase ~= "Chase" then
		talk(player, BACON, LINES.Bacon)
	end
end)

----------------------------------------------------------------------
-- Players during the cutscene and the chase
----------------------------------------------------------------------

local tunnel = workspace:WaitForChild("PlumbingTunnel")
local startPoint = tunnel:WaitForChild("StartPoint")
local exitTrigger = tunnel:WaitForChild("ExitTrigger")

local function rootOf(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and root and humanoid.Health > 0 then
		return root, humanoid
	end
	return nil
end

local function freeze(player, frozen)
	local root, humanoid = rootOf(player)
	if not root then
		return
	end
	root.Anchored = frozen
	humanoid.WalkSpeed = if frozen then 0 else 16
	humanoid.JumpHeight = if frozen then 0 else 7.2
end

local function sendToTunnel(player, index)
	local root, humanoid = rootOf(player)
	if not root then
		return
	end
	local i = index or 1
	local offset = Vector3.new(-((i - 1) // 3) * 4, 0, ((i - 1) % 3 - 1) * 4)
	root.Anchored = false
	if tunnel:GetAttribute("KostcoRouteOrigin") then
		offset = startPoint.CFrame:VectorToWorldSpace(Vector3.new(offset.Z, 0, -offset.X))
	end
	player.Character:PivotTo(startPoint.CFrame + offset)
	root.AssemblyLinearVelocity = Vector3.zero
	humanoid.WalkSpeed = CHASE_SPEED
	humanoid.JumpHeight = 7.2
	player.CameraMode = Enum.CameraMode.LockFirstPerson
end

local function stepAside()
	-- the real NPCs leave; every client plays its own copies of them from here on
	for _, name in { HOST, NOOB } do
		local npc = npcs[name]
		if npc and npc.Parent == workspace then
			npc.Parent = ServerStorage
		end
	end
	for _, thing in { note, receipt, aisleItem, lockerKey, maintenanceKey } do
		if thing then
			thing:Destroy()
		end
	end
	if vendLight then
		vendLight:Destroy() -- the cutscene lights the machine itself
	end
end

local cutsceneRunning = false
local function beginChase()
	Players.RespawnTime = 3
	for i, player in Players:GetPlayers() do
		sendToTunnel(player, i)
	end
	story:SetAttribute("ChaseAt", serverNow())
	setPhase("Chase")
end

local function startCutscene()
	if cutsceneRunning then
		return
	end
	cutsceneRunning = true
	story:SetAttribute("VHS", true)
	story:SetAttribute("CutsceneAt", serverNow() + 0.4)
	setPhase("Cutscene")
	-- gather everyone in front of the vending machine, facing it
	for i, player in Players:GetPlayers() do
		local root = rootOf(player)
		if root then
			local spot = Vector3.new(152.9 + ((i - 1) % 4 - 1.5) * 3, 3.17 + 3, -100.5 + ((i - 1) // 4) * 3)
			player.Character:PivotTo(CFrame.lookAt(spot, Vector3.new(152.9, spot.Y, -110)))
			freeze(player, true)
		end
	end
	task.delay(0.5, stepAside)
	task.delay(CUTSCENE_LENGTH, beginChase)
end

-- Walking up to the vending machine once the note has been read starts it all.
task.spawn(function()
	while true do
		task.wait(0.2)
		if story:GetAttribute("Phase") == "NoteRead" then
			for _, player in Players:GetPlayers() do
				local root = rootOf(player)
				if root and (root.Position - VENDING_POINT).Magnitude < 11 then
					startCutscene()
					break
				end
			end
		end
	end
end)

-- New characters: frozen during the cutscene, straight back into the tunnel during the chase.
local function onCharacter(player, character)
	local humanoid = character:WaitForChild("Humanoid", 10)
	character:WaitForChild("HumanoidRootPart", 10)
	if not humanoid then
		return
	end
	task.wait(0.1)
	local phase = story:GetAttribute("Phase")
	if phase == "Chase" and not player:GetAttribute("Escaped") then
		sendToTunnel(player, 1)
	elseif phase == "Cutscene" then
		freeze(player, true)
	end
end
local function watchPlayer(player)
	player.CharacterAdded:Connect(function(character)
		onCharacter(player, character)
	end)
end
Players.PlayerAdded:Connect(watchPlayer)
for _, player in Players:GetPlayers() do
	watchPlayer(player)
end

-- The monster in the tunnel runs on each player's own screen; it reports when it catches you.
caughtRemote.OnServerEvent:Connect(function(player)
	if story:GetAttribute("Phase") ~= "Chase" or player:GetAttribute("Escaped") then
		return
	end
	local _, humanoid = rootOf(player)
	if humanoid then
		humanoid.Health = 0
	end
end)

----------------------------------------------------------------------
-- The door at the end of the tunnel
----------------------------------------------------------------------

-- Parties arrive from the Level 0 lobby, which passes a partyId in every member's
-- TeleportData. Everyone in the same party escapes into the same reserved server;
-- different parties never share one, and solo players get their own instance.
local partyOf = {} -- [Player] = partyId (string or number), or nil when they came alone
local accessCodes = {} -- [partyId] = reserved server access code, so the whole party reunites

local function readPartyId(player)
	local ok, join = pcall(function()
		return player:GetJoinData()
	end)
	if not ok or typeof(join) ~= "table" then
		return nil
	end
	-- only trust teleport data that came from inside this game
	if join.SourceGameId ~= nil and join.SourceGameId ~= game.GameId then
		return nil
	end
	local data = join.TeleportData
	if typeof(data) == "table" then
		local id = data.partyId
		if (typeof(id) == "string" and #id > 0) or typeof(id) == "number" then
			return id
		end
	end
	return nil
end

Players.PlayerAdded:Connect(function(player)
	partyOf[player] = readPartyId(player)
end)
for _, player in Players:GetPlayers() do
	partyOf[player] = readPartyId(player)
end
Players.PlayerRemoving:Connect(function(player)
	partyOf[player] = nil
end)

local function sendOnward(player)
	player:SetAttribute("Escaped", true)
	freeze(player, true)
	task.wait(2.4) -- the client's "tape stop" plays first
	local partyId = partyOf[player]
	local accessCode = nil
	if not RunService:IsStudio() then
		-- one reserved server per party; a solo player gets a private instance of their own
		if partyId ~= nil then
			accessCode = accessCodes[partyId]
		end
		if not accessCode then
			local ok, code = pcall(function()
				return TeleportService:ReserveServer(NEXT_LEVEL)
			end)
			if ok then
				accessCode = code
				if partyId ~= nil then
					accessCodes[partyId] = code
				end
			end
		end
	end
	local ok, err = pcall(function()
		-- the next level can read this player's remaining lives from the join data (TeleportData.lives)
		local options = Instance.new("TeleportOptions")
		local data = { fromLevel = 1, lives = { [tostring(player.UserId)] = player:GetAttribute("Lives") } }
		if partyId ~= nil then
			data.partyId = partyId -- keeps the party together on the next level too
		end
		options:SetTeleportData(data)
		if accessCode then
			options.ReservedServerAccessCode = accessCode
		end
		TeleportService:TeleportAsync(NEXT_LEVEL, { player }, options)
	end)
	if not ok then
		warn("[Story] Teleport to the next level failed: " .. tostring(err))
		player:SetAttribute("Escaped", nil)
		freeze(player, false)
		local _, humanoid = rootOf(player)
		if humanoid then
			humanoid.WalkSpeed = CHASE_SPEED
		end
	end
end

local exitParams = OverlapParams.new()
exitParams.FilterType = Enum.RaycastFilterType.Include
task.spawn(function()
	while true do
		task.wait(0.1)
		if story:GetAttribute("Phase") == "Chase" then
			local characters, owners = {}, {}
			for _, player in Players:GetPlayers() do
				if player.Character and not player:GetAttribute("Escaped") then
					table.insert(characters, player.Character)
					owners[player.Character] = player
				end
			end
			if #characters > 0 then
				exitParams.FilterDescendantsInstances = characters
				local reached = {}
				for _, hit in workspace:GetPartBoundsInBox(exitTrigger.CFrame, exitTrigger.Size, exitParams) do
					local model = hit:FindFirstAncestorOfClass("Model")
					while model and not owners[model] do
						model = model:FindFirstAncestorOfClass("Model")
					end
					local player = model and owners[model]
					if player and not reached[player] then
						reached[player] = true
						task.spawn(sendOnward, player)
					end
				end
			end
		end
	end
end)

----------------------------------------------------------------------
-- Testing: during a playtest, from the server, set ReplicatedStorage.Story's attribute
--   DebugPhase = "MetHost" | "Warned" | "Confronting" | "Confronted" | "NoteRead" | "Cutscene" | "Chase"
----------------------------------------------------------------------

story:GetAttributeChangedSignal("DebugPhase"):Connect(function()
	local phase = story:GetAttribute("DebugPhase")
	if not phase then
		return
	end
	story:SetAttribute("DebugPhase", nil)
	if phase == "Cutscene" then
		startCutscene()
	elseif phase == "Chase" then
		story:SetAttribute("VHS", true)
		cutsceneRunning = true
		stepAside()
		beginChase()
	elseif phase == "Confronting" then
		setPhase("Warned")
		story:SetAttribute("VHS", true)
		local first = Players:GetPlayers()[1]
		if first then
			confront(first)
		end
	else
		story:SetAttribute("VHS", phase ~= "MetHost")
		setPhase(phase)
		if phase == "Confronted" or phase == "NoteRead" then
			startClueTrail()
		end
		if phase == "NoteRead" then
			lightVending()
		end
	end
end)
