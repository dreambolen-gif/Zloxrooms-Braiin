-- Interactables (server): the parts of Level 0 you can use.
--   * Terminals: abandoned computers. Each holds a few files (Lore.Files); one per server holds
--     the maintenance code, others point at rare rooms, the camp or the exit. Using one makes a
--     little noise (typing) and sends the files to that player's screen (Remotes.Terminal).
--   * Collectibles: notes, documents, photographs, cassettes and odd objects (Lore.Entries).
--     Picking one up goes through Level0Events.Discovered -> Level0Discovery (journal).
--   * Lockers: hide inside. The monster can't see or hear you in there unless it watched you
--     get in. Remotes.Hide:FireServer("leave") (or the prompt) gets you out.
--   * Phones: now and then one rings, loudly, for ~25 s. Whoever answers hears something
--     (Lore.Phone). The monster can hear the ringing too.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Kit = require(script.Parent.PropKit)
local Placement = require(script.Parent.Placement)
local RouteSurvey = require(script.Parent.RouteSurvey)
local level0 = ReplicatedStorage:WaitForChild("Level0")
local Lore = require(level0:WaitForChild("Lore"))
local remotes = level0:WaitForChild("Remotes")
local events = ServerStorage:WaitForChild("Level0Events")

local A = Kit.A
local I = {}

local function noise(position, radius, player)
	events.Noise:Fire(position, radius, player)
end

local function objective(kind, player)
	events.Objective:Fire(kind, player)
end

local function livingCharacter(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and root and humanoid.Health > 0 then
		return character, humanoid, root
	end
	return nil
end

local function within(player, part, distance)
	local _, _, root = livingCharacter(player)
	return root ~= nil and (root.Position - part.Position).Magnitude <= distance
end

local function prompt(parent, action, object, hold, distance)
	local p = Instance.new("ProximityPrompt")
	p.ActionText = action
	p.ObjectText = object or ""
	p.HoldDuration = hold or 0
	p.MaxActivationDistance = distance or 8
	p.RequiresLineOfSight = false
	p.Style = Enum.ProximityPromptStyle.Default
	p.Parent = parent
	return p
end

local lastUse = {} -- [Player] = os.clock()
local function throttle(player, seconds)
	local now = os.clock()
	if now - (lastUse[player] or 0) < (seconds or 0.6) then
		return false
	end
	lastUse[player] = now
	return true
end
Players.PlayerRemoving:Connect(function(player)
	lastUse[player] = nil
end)

----------------------------------------------------------------------
-- Terminals
----------------------------------------------------------------------

local IDLE_SCREENS = {
	"ASYNC OS v0.3\n(c) ASYNC HOLDINGS\n\nC:\\> _",
	"SESSION LOCKED\n\nPRESS ANY KEY\n_",
	"C:\\> dir\n 4 FILE(S)\nC:\\> _",
	"!! 1 UNREAD MESSAGE !!\n\nC:\\> _",
	"C:\\> ping exit\nRequest timed out.\nRequest timed out.\nC:\\> _",
}

function I.terminals(ctx)
	local rng = ctx.rng
	local terminals = ctx.terminals
	if #terminals == 0 then
		return 0
	end
	-- split the files: the useful hints go to different terminals, the rest is shuffled flavour
	local hints, flavour, odd = {}, {}, {}
	for _, file in Lore.Files do
		if file.kind == "hint" then
			table.insert(hints, file)
		elseif file.kind == "odd" then
			table.insert(odd, file)
		else
			table.insert(flavour, file)
		end
	end
	local function shuffle(list)
		for i = #list, 2, -1 do
			local j = rng:NextInteger(1, i)
			list[i], list[j] = list[j], list[i]
		end
	end
	shuffle(flavour)
	shuffle(terminals)
	local contents = {}
	for i = 1, #terminals do
		contents[i] = {}
	end
	-- Hints only go on terminals someone can walk up to (not the ones inside locked or rare rooms,
	-- which sit far above the level). The maintenance code goes on two of them, so it's findable
	-- before the keypad is open; every other hint goes on one.
	local reachable, everything = {}, {}
	for i, terminal in terminals do
		everything[i] = i
		if terminal.screen.Position.Y < 300 then
			table.insert(reachable, i)
		end
	end
	local pool = if #reachable > 0 then reachable else everything
	ctx.codeSources = ctx.codeSources or 0
	for k, hint in hints do
		table.insert(contents[pool[((k - 1) % #pool) + 1]], hint)
		if hint.id == "hint_code" then
			if #pool > 1 then
				table.insert(contents[pool[(k % #pool) + 1]], hint)
			end
			ctx.codeSources += math.min(2, #reachable)
		end
	end
	local f = 1
	for i = 1, #terminals do
		for _ = 1, rng:NextInteger(2, 3) do
			if flavour[f] then
				table.insert(contents[i], flavour[f])
				f += 1
			end
		end
		if rng:NextNumber() < 0.18 and #odd > 0 then
			table.insert(contents[i], odd[rng:NextInteger(1, #odd)])
		end
		shuffle(contents[i])
	end

	local surveyRng = Random.new(ctx.seed + 5901)
	local firstCopy = surveyRng:NextInteger(1, #terminals)
	for i, terminal in terminals do
		local screen = terminal.screen
		local id = i
		-- Only desks holding flavour files may trade terminals during a blackout.
		local optional = screen.Position.Y < 100
		for _, file in contents[id] do
			if string.sub(file.id or "", 1, 5) == "hint_" then optional = false break end
		end
		terminal.model:SetAttribute("OptionalShift", optional)
		terminal.model:SetAttribute("TerminalId", id)
		CollectionService:AddTag(terminal.model, "Level0Terminal")
		local label = screen:FindFirstChild("Text", true)
		if label then
			label.Text = IDLE_SCREENS[rng:NextInteger(1, #IDLE_SCREENS)]
		end
		if i == firstCopy or surveyRng:NextNumber() < .22 then
			RouteSurvey.addPrompt(ctx, screen, "Terminal", "Open cached map", "terminal", true)
		end
		local p = prompt(screen, "Use", "Terminal", 0, 8)
		p.Triggered:Connect(function(player)
			if not throttle(player, 0.8) or not within(player, screen, 12) then
				return
			end
			local files = {}
			-- the exit route is only on the network once the exit circuit has power
			local state = level0:GetAttribute("ExitState")
			local powered = state ~= nil and state ~= "SEALED"
			if powered and events:FindFirstChild("ExitClues") then
				local ok, clues = pcall(function()
					return events.ExitClues:Invoke()
				end)
				if ok and clues then
					ctx.vars.XDOORS = table.concat(clues.sectors, ", ")
					ctx.vars.XFAULT = clues.terminalFault or "(none)"
				end
			end
			for _, file in contents[id] do
				local text = file.text
				if file.id == "hint_exit" and not powered then
					text = Lore.ExitOffline or "EXIT CONTROL\nRelease network: OFFLINE"
				end
				table.insert(files, { name = file.name, kind = file.kind, critical = string.sub(file.id or "", 1, 5) == "hint_", text = Lore.fill(text, ctx.vars) })
			end
			noise(screen.Position, 20, player)
			remotes.Terminal:FireClient(player, { terminal = id, screen = screen, sector = Lore.sector(screen.Position), files = files })
			objective("terminal", player)
		end)
	end
	return #terminals
end

----------------------------------------------------------------------
-- Collectibles
----------------------------------------------------------------------

local ACTIONS = { NOTE = "Read", DOCUMENT = "Read", PHOTO = "Look", RECORDING = "Listen", OBJECT = "Take" }
local NOUNS = { NOTE = "Note", DOCUMENT = "Document", PHOTO = "Photograph", RECORDING = "Cassette", OBJECT = "Something" }

local function collectibleModel(entry, cf, parent, rng)
	local m = Kit.model("Collectible", parent)
	local kind = entry.kind
	local main
	local yaw = A(0, rng:NextNumber(0, 360), 0)
	local base = cf * yaw
	if kind == "NOTE" then
		main = Kit.part(m, Vector3.new(0.9, 0.03, 1.2), base * CFrame.new(0, 0.04, 0) * A(rng:NextNumber(-3, 3), 0, rng:NextNumber(-3, 3)), Color3.fromRGB(204, 196, 168), Enum.Material.SmoothPlastic, { query = true, shadow = false })
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Top
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 50
		gui.Parent = main
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Size = UDim2.fromScale(0.9, 0.9)
		t.Position = UDim2.fromScale(0.05, 0.05)
		t.TextScaled = true
		t.Text = "~~~ ~~ ~~~~\n~~ ~~~~ ~\n~~~~ ~~"
		t.FontFace = Font.fromEnum(Enum.Font.IndieFlower)
		t.TextColor3 = Color3.fromRGB(40, 40, 70)
		t.Parent = gui
	elseif kind == "DOCUMENT" then
		for k = 0, 2 do
			local p = Kit.part(m, Vector3.new(0.95, 0.02, 1.25), base * CFrame.new(k * 0.05, 0.03 + k * 0.02, k * 0.04) * A(0, k * 4, 0), Color3.fromRGB(206, 206, 198), Enum.Material.SmoothPlastic, { query = true, shadow = false })
			main = main or p
		end
		Kit.part(m, Vector3.new(0.05, 0.04, 0.25), base * CFrame.new(-0.38, 0.1, -0.5), Color3.fromRGB(160, 160, 165), Enum.Material.Metal, { shadow = false })
	elseif kind == "PHOTO" then
		main = Kit.part(m, Vector3.new(0.75, 0.025, 0.9), base * CFrame.new(0, 0.03, 0), Color3.fromRGB(212, 212, 206), Enum.Material.SmoothPlastic, { query = true, shadow = false })
		Kit.part(m, Vector3.new(0.62, 0.03, 0.62), base * CFrame.new(0, 0.035, -0.08), Color3.fromRGB(70, 62, 40), Enum.Material.SmoothPlastic, { shadow = false })
	elseif kind == "RECORDING" then
		main = Kit.part(m, Vector3.new(0.9, 0.16, 0.58), base * CFrame.new(0, 0.08, 0), Color3.fromRGB(26, 26, 28), Enum.Material.SmoothPlastic, { query = true, shadow = false })
		Kit.part(m, Vector3.new(0.7, 0.17, 0.3), base * CFrame.new(0, 0.085, 0.05), Color3.fromRGB(230, 222, 196), Enum.Material.SmoothPlastic, { shadow = false })
	else
		local gold = Color3.fromRGB(196, 160, 80)
		main = Kit.part(m, Vector3.new(0.5, 0.18, 0.5), base * CFrame.new(0, 0.09, 0), if entry.title == "Child's drawing" then Color3.fromRGB(240, 236, 220) else gold, Enum.Material.Metal, { query = true, shadow = false })
		if entry.title == "Wristwatch" then
			Kit.part(m, Vector3.new(1.3, 0.05, 0.25), base * CFrame.new(0, 0.03, 0), Color3.fromRGB(30, 30, 30), Enum.Material.Rubber, { shadow = false })
		end
	end
	m.PrimaryPart = main
	CollectionService:AddTag(m, "Level0Collectible")
	return m, main
end

function I.collectibles(ctx)
	local rng = ctx.rng
	local ids = {}
	for _, id in Lore.Order do
		local entry = Lore.Entries[id]
		if not ctx.reservedEntries[id] and not entry.roomOnly and (not entry.rare or rng:NextNumber() < 0.3) then
			table.insert(ids, id)
		end
	end
	for i = #ids, 2, -1 do
		local j = rng:NextInteger(1, i)
		ids[i], ids[j] = ids[j], ids[i]
	end
	local wanted = math.min(#ids, rng:NextInteger(13, 16))
	local placed = 0
	local spots = table.clone(ctx.spots)
	for i = 1, wanted do
		local id = ids[i]
		local cf
		if #spots > 0 and rng:NextNumber() < 0.6 then
			cf = table.remove(spots, rng:NextInteger(1, #spots)).cf
		else
			local base = Placement.wallSpot({ width = 2, depth = 1.2, height = 2, front = 5, clear = 6, tries = 30 })
			if base then
				cf = base * CFrame.new(0, 0, -0.4)
			end
		end
		if cf then
			I.placeCollectible(ctx, id, cf)
			placed += 1
		end
	end
	return placed
end

function I.placeCollectible(ctx, id, cf)
	local entry = Lore.Entries[id]
	if not entry then
		return
	end
	local model, main = collectibleModel(entry, cf, ctx.interact, ctx.rng)
	model:SetAttribute("EntryId", id)
	local p = prompt(main, ACTIONS[entry.kind] or "Pick up", NOUNS[entry.kind] or "Item", 0.3, 7)
	p.Triggered:Connect(function(player)
		if not throttle(player, 0.4) or not within(player, main, 11) then
			return
		end
		noise(main.Position, 14, player)
		events.Discovered:Fire(player, id, main.Position)
	end)
	return model
end

----------------------------------------------------------------------
-- Lockers
----------------------------------------------------------------------

local occupants = {} -- [locker model] = Player
local hiddenIn = {} -- [Player] = locker record
local lockerCooldown = {} -- [Player] = os.clock()
local lockerDeath = {}

local function release(player, eject)
	local record = hiddenIn[player]
	if not record then
		return
	end
	hiddenIn[player] = nil
	if lockerDeath[player] then
		lockerDeath[player]:Disconnect()
		lockerDeath[player] = nil
	end
	occupants[record.model] = nil
	record.model:SetAttribute("Occupant", nil)
	record.prompt.Enabled = true
	lockerCooldown[player] = os.clock()
	local character, _, root = livingCharacter(player)
	if character then
		character:SetAttribute("Hidden", nil)
	end
	local anyCharacter = player.Character
	local anyRoot = anyCharacter and anyCharacter:FindFirstChild("HumanoidRootPart")
	if anyRoot then
		anyRoot.Anchored = false
		if eject and root then
			anyCharacter:PivotTo(record.front)
		end
	end
	noise(record.door.Position, 16, player)
end

local function hide(player, record)
	if occupants[record.model] or hiddenIn[player] then
		return
	end
	if os.clock() - (lockerCooldown[player] or 0) < 1.2 then
		return
	end
	local character, humanoid, root = livingCharacter(player)
	if not character or (root.Position - record.door.Position).Magnitude > 9 then
		return
	end
	occupants[record.model] = player
	hiddenIn[player] = record
	record.model:SetAttribute("Occupant", player.UserId)
	record.prompt.Enabled = false
	noise(record.door.Position, 16, player)
	character:PivotTo(CFrame.lookAt(record.hide.Position, record.hide.Position + (record.front.Position - record.hide.Position) * Vector3.new(1, 0, 1)))
	root.Anchored = true
	character:SetAttribute("Hidden", true)
	events.Objective:Fire("hide", player)
	lockerDeath[player] = humanoid.Died:Connect(function() release(player, false) end)
end

function I.lockers(ctx)
	for _, record in ctx.lockers do
		record.prompt = prompt(record.door, "Hide", "Locker", 0.35, 6)
		CollectionService:AddTag(record.model, "Level0Locker")
		record.prompt.Triggered:Connect(function(player)
			if throttle(player, 0.5) then
				hide(player, record)
			end
		end)
	end
	remotes.Hide.OnServerEvent:Connect(function(player, action)
		if action == "leave" then
			release(player, true)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		release(player, false)
		lockerCooldown[player] = nil
	end)
	events.LevelRestart.Event:Connect(function()
		for player in hiddenIn do release(player, true) end
		table.clear(lockerCooldown)
	end)
	-- a respawned / removed character is never left "inside" a locker
	task.spawn(function()
		while true do
			task.wait(1)
			for player, record in hiddenIn do
				local character, _, root = livingCharacter(player)
				if not character or not character:GetAttribute("Hidden") or (root.Position - record.hide.Position).Magnitude > 6 then
					release(player, false)
				end
			end
		end
	end)
	return #ctx.lockers
end

----------------------------------------------------------------------
-- Phones
----------------------------------------------------------------------

function I.phones(ctx)
	local rng = ctx.rng
	if #ctx.phones == 0 then
		return 0
	end
	local lines = table.clone(Lore.Phone)
	local nextLine = rng:NextInteger(1, #lines)
	for _, phone in ctx.phones do
		local ring = Instance.new("Sound")
		ring.Name = "Ring"
		ring.SoundId = "rbxassetid://9117304268"
		ring.Volume = 0.9
		ring.Looped = true
		ring.RollOffMode = Enum.RollOffMode.InverseTapered
		ring.RollOffMinDistance = 10
		ring.RollOffMaxDistance = 170
		ring.Parent = phone.base
		phone.ring = ring
		phone.prompt = prompt(phone.base, "Answer", "Ringing phone", 0.2, 7)
		phone.prompt.Enabled = false
		CollectionService:AddTag(phone.model, "Level0Phone")
		phone.prompt.Triggered:Connect(function(player)
			if not phone.ringing or not within(player, phone.base, 11) then
				return
			end
			phone.ringing = false
			phone.model:SetAttribute("Ringing", false)
			ring:Stop()
			phone.prompt.Enabled = false
			local line = lines[nextLine]
			nextLine = (nextLine % #lines) + 1
			noise(phone.base.Position, 18, player)
			-- now and then the line knows which room you just walked out of (never in place of a clue)
			local vars = ctx.vars
			local lastRoom = ctx.lastRoom and ctx.lastRoom(player)
			if lastRoom and Lore.PhoneEcho and rng:NextNumber() < 0.4 and not string.find(line, "{CODE}", 1, true) and not string.find(line, "knock", 1, true) then
				line = Lore.PhoneEcho[rng:NextInteger(1, #Lore.PhoneEcho)]
				vars = table.clone(ctx.vars)
				vars.ROOM = lastRoom
			end
			remotes.Terminal:FireClient(player, { phone = Lore.fill(line, vars) })
			objective("phone", player)
		end)
	end
	task.spawn(function()
		task.wait(rng:NextNumber(70, 150))
		while true do
			if #Players:GetPlayers() > 0 then
				local phone = ctx.phones[rng:NextInteger(1, #ctx.phones)]
				phone.ringing = true
				phone.model:SetAttribute("Ringing", true)
				phone.prompt.Enabled = true
				phone.ring:Play()
				local started = os.clock()
				while phone.ringing and os.clock() - started < 26 do
					noise(phone.base.Position, 75, nil) -- the monster hears it too
					task.wait(4)
				end
				if phone.ringing then
					phone.ringing = false
					phone.model:SetAttribute("Ringing", false)
					phone.prompt.Enabled = false
					phone.ring:Stop()
				end
			end
			task.wait(rng:NextNumber(150, 300))
		end
	end)
	return #ctx.phones
end

----------------------------------------------------------------------
-- Code memos
----------------------------------------------------------------------

-- A third way to learn the maintenance code (besides a terminal and the phone): somebody wrote
-- it on a sheet of paper and taped it to a wall. The writing follows ctx.vars.CODE, so it
-- changes with the code when the tape is rewound (ctx.codeChanged).
function I.codeMemos(ctx, count)
	local labels = {}
	local function write()
		for _, label in labels do
			label.Text = "maint. door\n" .. tostring(ctx.vars.CODE) .. "\n(they changed it again)"
		end
	end
	local placed = 0
	for _ = 1, count do
		local base = Placement.wallSpot({ width = 3, depth = 0.6, height = 7, front = 6, clear = 10, tries = 40 })
		if base then
			local cf = base * CFrame.new(0, 4.6, 0.26) * A(0, 0, ctx.rng:NextNumber(-6, 6))
			local m = Kit.model("CodeMemo", ctx.interact)
			local sheet = Kit.part(m, Vector3.new(1.5, 1.9, 0.03), cf, Color3.fromRGB(204, 196, 168), Enum.Material.SmoothPlastic, { query = true, shadow = false })
			Kit.part(m, Vector3.new(0.5, 0.16, 0.035), cf * CFrame.new(0, 0.9, -0.005), Color3.fromRGB(150, 140, 110), Enum.Material.SmoothPlastic, { shadow = false })
			local gui = Instance.new("SurfaceGui")
			gui.Face = Enum.NormalId.Front
			gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			gui.PixelsPerStud = 60
			gui.LightInfluence = 1
			gui.Parent = sheet
			local label = Instance.new("TextLabel")
			label.Name = "MemoText"
			label.BackgroundTransparency = 1
			label.Size = UDim2.fromScale(0.86, 0.76)
			label.Position = UDim2.fromScale(0.07, 0.16)
			label.TextScaled = true
			label.FontFace = Font.fromEnum(Enum.Font.IndieFlower)
			label.TextColor3 = Color3.fromRGB(40, 40, 70)
			label.Parent = gui
			table.insert(labels, label)
			CollectionService:AddTag(m, "Level0CodeMemo")
			Placement.reserve(base.Position, 10)
			placed += 1
		end
	end
	write()
	ctx.codeChanged = write
	ctx.codeSources = (ctx.codeSources or 0) + placed
	return placed
end

return I
