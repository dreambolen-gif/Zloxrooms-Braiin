-- Market director (server), Level 1: the market around MustacheSheepp0's story.
--
-- * The PA: store announcements, friendly at first and stranger as the story goes on
--   (ReplicatedStorage.Market's AnnounceText / AnnounceStyle / AnnounceAt; MarketClient shows them).
-- * Rare market events: one shared event at a time, picked from Market.Data.Events for the current
--   story phase (weights, cooldowns, never the same one twice in a row, more often as the market
--   turns on you). Every MarketClient shows it from Market's EventId / EventAt / EventEnds /
--   EventSeed / EventSpot, so people who join late see it too. The next one is rolled in advance
--   (NextEvent / NextEventAt) so the security room's night log can hint at it. Nothing happens
--   during the confrontation, the cutscene or the chase.
-- * The staff keycard: a different hiding place every server (Market's KeycardSpot - receipts print
--   it under LOST & FOUND). With it, the card reader opens the security room door for a few
--   seconds; from the inside the door always opens.
-- * The staff room and maintenance doors (any part with the attribute MarketSlideDoor): they slide
--   open on their prompt and shut by themselves, never on someone standing in the doorway.
-- * Breaker C in maintenance: flipping it cuts the lights somewhere in the store for everyone (a
--   PowerFailure event), at most every 90 seconds and never during the confrontation onwards.
-- * Shopping baskets: the stand by the entrance hands you one (a Tool, one each).
-- * The EXIT past the self checkouts: its doors slide open when someone comes near. Walk through
--   and you're back in aisle 1 (the player attributes ExitLoops / ExitLoopAt tell MarketClient).
--   Shut during the cutscene and the chase.
-- Testing, from the server during a playtest:
--   ReplicatedStorage.Market:SetAttribute("DebugEvent", "PowerFailure")   -- any id in Data.Events
--   ReplicatedStorage.Market:SetAttribute("DebugAnnounce", true)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local story = ReplicatedStorage:WaitForChild("Story")
local market = ReplicatedStorage:WaitForChild("Market")
local Data = require(market:WaitForChild("Data"))
local extras = workspace:WaitForChild("MarketExtras")

local rng = Random.new()
local QUIET = { Confronting = true, Cutscene = true, Chase = true } -- no market events then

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

----------------------------------------------------------------------
-- The staff keycard
----------------------------------------------------------------------

local spots = extras:WaitForChild("KeycardSpots"):GetChildren()
local spot = spots[rng:NextInteger(1, #spots)]
market:SetAttribute("KeycardSpot", spot:GetAttribute("Label"))

local card = Instance.new("Part")
card.Name = "StaffKeycard"
card.Size = Vector3.new(0.55, 0.05, 0.85)
card.Color = Color3.fromRGB(236, 236, 228)
card.Material = Enum.Material.SmoothPlastic
card.Anchored = true
card.CanCollide = false
card.CastShadow = false
card.CFrame = CFrame.new(spot.Position + Vector3.new(0, 0.02, 0)) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
do
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 120
	gui.Parent = card
	local band = Instance.new("TextLabel")
	band.BackgroundColor3 = Color3.fromRGB(196, 30, 36)
	band.BorderSizePixel = 0
	band.Size = UDim2.fromScale(1, 0.34)
	band.Text = "STAFF"
	band.TextScaled = true
	band.TextColor3 = Color3.new(1, 1, 1)
	band.FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
	band.Parent = gui
	local glint = Instance.new("PointLight")
	glint.Range = 4
	glint.Brightness = 0.6
	glint.Color = Color3.fromRGB(255, 240, 220)
	glint.Parent = card
end
local cardPrompt = Instance.new("ProximityPrompt")
cardPrompt.ActionText = "Pick up"
cardPrompt.ObjectText = "Staff keycard"
cardPrompt.MaxActivationDistance = 8
cardPrompt.RequiresLineOfSight = false
cardPrompt.HoldDuration = 0.3
cardPrompt:SetAttribute("MarketAction", "Keycard")
cardPrompt.Parent = card
card.Parent = extras
cardPrompt.Triggered:Connect(function(player)
	player:SetAttribute("Keycard", true)
end)

----------------------------------------------------------------------
-- The security room door
----------------------------------------------------------------------

local room = extras:WaitForChild("SecurityRoom")
local door = room:WaitForChild("SecurityDoor")
local readerLight = room:WaitForChild("ReaderLight")
local closedCF = door.CFrame
local openCF = closedCF + Vector3.new(0, 0, -4.8) -- slides into the wall
local RED, GREEN = Color3.fromRGB(255, 40, 40), Color3.fromRGB(60, 255, 110)
local function attachSound(part, name, props)
	local sounds = story:FindFirstChild("Sounds")
	local template = sounds and sounds:FindFirstChild(name)
	if not template then
		return nil
	end
	local s = template:Clone()
	s.Looped = false
	for k, v in props do
		s[k] = v
	end
	s.Parent = part
	return s
end
local doorSound = attachSound(door, "Creak", { Volume = 0.5, PlaybackSpeed = 1.6, RollOffMaxDistance = 60 })
local openUntil = 0
local doorBusy = false
local doorParams = OverlapParams.new()
doorParams.FilterType = Enum.RaycastFilterType.Include

local function doorwayBlocked()
	doorParams.FilterDescendantsInstances = characters()
	return #workspace:GetPartBoundsInBox(closedCF, door.Size + Vector3.new(2, 0, 0), doorParams) > 0
end

local function openDoor()
	openUntil = os.clock() + 6
	if doorBusy then
		return
	end
	doorBusy = true
	door:SetAttribute("Open", true)
	readerLight.Color = GREEN
	if doorSound then
		doorSound:Play()
	end
	TweenService:Create(door, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = openCF }):Play()
	task.spawn(function()
		while os.clock() < openUntil or doorwayBlocked() do
			task.wait(0.5)
		end
		local close = TweenService:Create(door, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { CFrame = closedCF })
		close:Play()
		if doorSound then
			doorSound:Play()
		end
		close.Completed:Wait()
		door:SetAttribute("Open", false)
		readerLight.Color = RED
		doorBusy = false
		if os.clock() < openUntil then
			openDoor() -- someone asked again while it was closing
		end
	end)
end

room:WaitForChild("CardReader"):WaitForChild("ProximityPrompt").Triggered:Connect(function(player)
	if player:GetAttribute("Keycard") then
		openDoor()
	end
end)

do
	-- from the inside it always opens
	local inside = Instance.new("Part")
	inside.Name = "DoorInside"
	inside.Size = Vector3.new(0.4, 1, 1)
	inside.CFrame = closedCF + Vector3.new(-1.4, 0.5, 2)
	inside.Anchored = true
	inside.CanCollide = false
	inside.CanQuery = false
	inside.CanTouch = false
	inside.Transparency = 1
	inside.Parent = room
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Open"
	prompt.ObjectText = "Door"
	prompt.MaxActivationDistance = 5
	prompt.RequiresLineOfSight = true -- the closed door is in the way from outside
	prompt.HoldDuration = 0.2
	prompt:SetAttribute("MarketAction", "SecurityExit")
	prompt.Parent = inside
	prompt.Triggered:Connect(function(player)
		-- only for someone inside the room (the door's -X side), so it can't be used to get in
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root and closedCF:PointToObjectSpace(root.Position).X < 0 then
			openDoor()
		end
	end)
end

----------------------------------------------------------------------
-- Sliding doors (the staff room, maintenance)
----------------------------------------------------------------------

local function setupSlideDoor(slider)
	local prompt = slider:FindFirstChildOfClass("ProximityPrompt")
	local offset = slider:GetAttribute("SlideOffset")
	if not prompt or typeof(offset) ~= "Vector3" then
		return
	end
	local closed = slider.CFrame
	local opened = closed + offset
	local sound = attachSound(slider, "Creak", { Volume = 0.45, PlaybackSpeed = 1.3, RollOffMaxDistance = 50 })
	-- a door with a KeyAttribute stays shut until someone with that key opens it once
	local keyAttr = slider:GetAttribute("KeyAttribute")
	local buzz = attachSound(slider, "Buzz", { Volume = 0.5, PlaybackSpeed = 1.4, RollOffMaxDistance = 40 })
	if keyAttr then
		prompt:SetAttribute("MarketAction", "SlideDoor") -- the client explains why it won't open
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	local isOpen, busy, closeAt = false, false, 0
	local function blocked()
		params.FilterDescendantsInstances = characters()
		return #workspace:GetPartBoundsInBox(closed, slider.Size + Vector3.new(1.5, 0, 1.5), params) > 0
	end
	local function move(to, seconds)
		if sound then
			sound:Play()
		end
		local tween = TweenService:Create(slider, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { CFrame = to })
		tween:Play()
		tween.Completed:Wait()
	end
	prompt.Triggered:Connect(function(player)
		if busy then
			return
		end
		if keyAttr and not slider:GetAttribute("Unlocked") then
			if player:GetAttribute(keyAttr) then
				slider:SetAttribute("Unlocked", true) -- the key stays in the lock; it opens freely after
			else
				if buzz then
					buzz:Play()
				end
				return
			end
		end
		if isOpen then
			closeAt = 0 -- shut it now (as soon as the doorway is clear)
			return
		end
		busy, isOpen = true, true
		closeAt = os.clock() + 8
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
for _, d in extras:GetDescendants() do
	if d:IsA("BasePart") and d:GetAttribute("MarketSlideDoor") then
		setupSlideDoor(d)
	end
end

----------------------------------------------------------------------
-- The PA
----------------------------------------------------------------------

local nextAnnounce = serverNow() + rng:NextNumber(18, 30)
local lastLine = {}

local function announce()
	-- V18: Level1Director owns the PA during a store blackout, and it goes quiet while the store listens
	if market:GetAttribute("StoreBlackout") or (market:GetAttribute("ListeningUntil") or 0) > serverNow() then
		return
	end
	local ph = phase()
	local lines = Data.Announcements[ph]
	if not lines or #lines == 0 then
		return
	end
	local i = rng:NextInteger(1, #lines)
	if #lines > 1 and i == lastLine[ph] then
		i = i % #lines + 1
	end
	lastLine[ph] = i
	market:SetAttribute("AnnounceText", lines[i])
	market:SetAttribute("AnnounceStyle", if ph == "Confronting" then "distorted" else "normal")
	market:SetAttribute("AnnounceAt", serverNow())
end

----------------------------------------------------------------------
-- Rare market events
----------------------------------------------------------------------

-- spots in the aisles that aren't blocked by anything
local validSpots = {}
do
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { workspace.Terrain }
	for i, s in Data.Spots do
		if #workspace:GetPartBoundsInBox(CFrame.new(s.pos + Vector3.new(0, 3.2, 0)), Vector3.new(3, 4.6, 3), params) == 0 then
			table.insert(validSpots, i)
		end
	end
	if #validSpots == 0 then
		for i in Data.Spots do
			table.insert(validSpots, i)
		end
	end
end

local lastRun = {} -- [id] = server time it last started
local lastId = nil
local active = nil -- { id, ends }
local nextId, nextAt = nil, serverNow() + rng:NextNumber(45, 70)

local function eligible(def, ph)
	if not def or def.scope ~= "shared" or not def.phases[ph] then
		return false
	end
	local last = lastRun[def.id]
	return last == nil or serverNow() - last >= def.cooldown
end

local function roll(ph)
	local pool, total = {}, 0
	for _, def in Data.Events do
		if def.id ~= lastId and eligible(def, ph) then
			local w = def.weight * def.phases[ph]
			total += w
			table.insert(pool, { id = def.id, w = w })
		end
	end
	if total <= 0 then
		return nil
	end
	local r = rng:NextNumber() * total
	for _, e in pool do
		r -= e.w
		if r <= 0 then
			return e.id
		end
	end
	return pool[#pool].id
end

local function publishNext()
	market:SetAttribute("NextEvent", nextId)
	market:SetAttribute("NextEventAt", if nextId then nextAt else nil)
end

local function schedule()
	local ph = phase()
	local gap = Data.EventGap[ph]
	if gap then
		nextId = roll(ph)
		nextAt = math.max(serverNow() + rng:NextNumber(gap[1], gap[2]), (if active then active.ends else 0) + 8)
	else
		nextId = nil
	end
	publishNext()
end

local EVENT_KEYS = { "EventId", "EventAt", "EventEnds", "EventSeed", "EventSpot", "PowerCutCenter", "PowerCutRadius", "PowerCutUntil" }
local function endEvent()
	active = nil
	for _, key in EVENT_KEYS do
		market:SetAttribute(key, nil)
	end
end

local function aisleClear()
	-- the thirteenth aisle never appears on top of anyone
	local a = Data.Aisle13
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = characters()
	return #workspace:GetPartBoundsInBox(CFrame.new(a.origin + Vector3.new(0, 4, a.length / 2)), Vector3.new(18, 8, a.length + 6), params) == 0
end

local function startEvent(id)
	local def = Data.EventById[id]
	if not def or def.scope ~= "shared" then
		return false
	end
	if id == "MissingAisle" and not aisleClear() then
		return false
	end
	if id == "PowerFailure" and market:GetAttribute("StoreBlackout") then
		return false -- the whole store is already dark
	end
	endEvent()
	local now = serverNow()
	market:SetAttribute("EventSeed", rng:NextInteger(1, 1000000))
	market:SetAttribute("EventSpot", validSpots[rng:NextInteger(1, #validSpots)])
	market:SetAttribute("EventEnds", now + def.duration)
	if id == "PowerFailure" then
		local zone = Data.PowerZones[rng:NextInteger(1, #Data.PowerZones)]
		market:SetAttribute("PowerCutCenter", zone.center)
		market:SetAttribute("PowerCutRadius", zone.radius)
		market:SetAttribute("PowerCutUntil", now + def.duration)
	end
	market:SetAttribute("EventId", id)
	market:SetAttribute("EventAt", now) -- set last: clients start the event when this changes
	lastRun[id] = now
	lastId = id
	active = { id = id, ends = now + def.duration }
	return true
end

story:GetAttributeChangedSignal("Phase"):Connect(function()
	local ph = phase()
	if QUIET[ph] and active then
		endEvent()
	end
	-- each new part of the story gets an announcement soon after it starts
	nextAnnounce = math.min(nextAnnounce, serverNow() + (if ph == "Confronting" then rng:NextNumber(4, 7) else rng:NextNumber(6, 12)))
	if Data.EventGap[ph] then
		if not eligible(Data.EventById[nextId], ph) then
			nextId = roll(ph)
		end
		-- the market gets busier as it turns on you
		nextAt = math.min(nextAt, serverNow() + rng:NextNumber(20, 35))
	else
		nextId = nil
	end
	publishNext()
end)

market:GetAttributeChangedSignal("DebugEvent"):Connect(function()
	local id = market:GetAttribute("DebugEvent")
	if not id then
		return
	end
	market:SetAttribute("DebugEvent", nil)
	if startEvent(id) then
		schedule()
	else
		warn("[Market] couldn't start event " .. tostring(id))
	end
end)
market:GetAttributeChangedSignal("DebugAnnounce"):Connect(function()
	if market:GetAttribute("DebugAnnounce") then
		market:SetAttribute("DebugAnnounce", nil)
		announce()
	end
end)

----------------------------------------------------------------------
-- Shopping baskets
----------------------------------------------------------------------

do
	local stand = extras:FindFirstChild("BasketStand")
	local template = game:GetService("ServerStorage"):FindFirstChild("ShoppingBasket")
	local prompt = stand and stand:FindFirstChild("ProximityPrompt", true)
	if prompt and template then
		prompt.Triggered:Connect(function(player)
			local character = player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			local backpack = player:FindFirstChildOfClass("Backpack")
			if not humanoid or humanoid.Health <= 0 or not backpack then
				return
			end
			if character:FindFirstChild(template.Name) or backpack:FindFirstChild(template.Name) then
				return -- one each
			end
			local basket = template:Clone()
			basket.Parent = backpack
			humanoid:EquipTool(basket)
		end)
		-- baskets put down and forgotten are tidied away after a while
		workspace.ChildAdded:Connect(function(child)
			if child:IsA("Tool") and child.Name == template.Name then
				task.delay(120, function()
					if child.Parent == workspace then
						child:Destroy()
					end
				end)
			end
		end)
	end
end

----------------------------------------------------------------------
-- The EXIT past the self checkouts (it leads back to aisle 1)
----------------------------------------------------------------------

do
	local exitDoors = extras:FindFirstChild("ExitDoors")
	local doorway = exitDoors and exitDoors:FindFirstChild("Doorway")
	local destination = exitDoors and exitDoors:GetAttribute("Destination")
	if doorway and typeof(destination) == "Vector3" then
		local panels = {}
		for _, p in exitDoors:GetChildren() do
			if p.Name == "DoorPanel" then
				table.insert(panels, { part = p, closed = p.CFrame, side = p:GetAttribute("Side") or 1 })
			end
		end
		local whoosh = attachSound(doorway, "Whoosh", { Volume = 0.35, PlaybackSpeed = 1.4, RollOffMaxDistance = 40 })
		local params = OverlapParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		local isOpen, lastNear = false, -math.huge
		local lastSent = {} -- [Player] = os.clock() of their last trip
		local function setOpen(open)
			if open == isOpen then
				return
			end
			isOpen = open
			if whoosh then
				whoosh:Play()
			end
			for _, p in panels do
				local target = if open then p.closed + p.closed.RightVector * (p.side * 2.9) else p.closed
				TweenService:Create(p.part, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = target }):Play()
			end
		end
		Players.PlayerRemoving:Connect(function(player)
			lastSent[player] = nil
		end)
		task.spawn(function()
			while true do
				task.wait(0.2)
				local ph = phase()
				local allowed = ph ~= "Cutscene" and ph ~= "Chase"
				params.FilterDescendantsInstances = characters()
				local now = os.clock()
				if allowed and #workspace:GetPartBoundsInBox(doorway.CFrame * CFrame.new(0, 0, -4), Vector3.new(8, 8, 8), params) > 0 then
					lastNear = now
				end
				setOpen(allowed and now - lastNear < 1.5)
				if isOpen then
					for _, hit in workspace:GetPartBoundsInBox(doorway.CFrame, doorway.Size, params) do
						if hit.Name == "HumanoidRootPart" then
							local character = hit.Parent
							local player = Players:GetPlayerFromCharacter(character)
							if player and now - (lastSent[player] or -math.huge) > 3 then
								lastSent[player] = now
								-- out through the doors... and in again at aisle 1
								local at = destination + Vector3.new(0, 3, 0)
								character:PivotTo(CFrame.lookAt(at, at + Vector3.new(1, 0, 0)))
								player:SetAttribute("ExitLoops", (player:GetAttribute("ExitLoops") or 0) + 1)
								player:SetAttribute("ExitLoopAt", serverNow())
							end
						end
					end
				end
			end
		end)
	end
end

----------------------------------------------------------------------
-- Breaker C (maintenance): somewhere in the store, the lights go out
----------------------------------------------------------------------

do
	local maintenance = extras:FindFirstChild("Maintenance")
	local lever = maintenance and maintenance:FindFirstChild("Breaker")
	local prompt = lever and lever:FindFirstChildOfClass("ProximityPrompt")
	if prompt then
		local up = lever.CFrame
		local flippedAt = -math.huge
		local clunk = attachSound(lever, "Clang", { Volume = 0.6, PlaybackSpeed = 0.7, RollOffMaxDistance = 50 })
		prompt.Triggered:Connect(function()
			if os.clock() - flippedAt < 90 or QUIET[phase()] or story:GetAttribute("Phase") == "NoteRead" or active then
				return -- it clunks back up on its own; nothing happens
			end
			flippedAt = os.clock()
			if clunk then
				clunk:Play()
			end
			lever.CFrame = up * CFrame.Angles(math.rad(50), 0, 0)
			if startEvent("PowerFailure") then
				schedule()
			end
			task.delay(Data.EventById.PowerFailure.duration, function()
				lever.CFrame = up
			end)
		end)
	end
end

nextId = roll(phase())
publishNext()

task.spawn(function()
	while true do
		task.wait(1)
		local now = serverNow()
		local ph = phase()
		if active and now >= active.ends then
			endEvent()
		end
		if now >= nextAnnounce then
			announce()
			local gap = Data.AnnounceGap[ph] or { 60, 100 }
			nextAnnounce = now + rng:NextNumber(gap[1], gap[2])
		end
		if not active and not QUIET[ph] and Data.EventGap[ph] and now >= nextAt then
			local id = if eligible(Data.EventById[nextId], ph) then nextId else roll(ph)
			if id and startEvent(id) then
				schedule()
			else
				nextAt = now + 15
				publishNext()
			end
		end
	end
end)
