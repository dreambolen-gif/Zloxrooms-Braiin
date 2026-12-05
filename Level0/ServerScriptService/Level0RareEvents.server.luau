-- Rare Level 0 events (server).
--
-- WEEPING ROOMS: now and then one player's hallways start rearranging whenever they look away
--   (30 s, only on their screen; see StarterPlayerScripts.Level0WeepingRooms).
--
-- THE TREE: every 5 minutes, anyone who is walking has a very small chance to noclip through the
--   floor into a dark room far outside the map where a Christmas tree slowly turns, its lights
--   blinking to a detuned music box. Never guaranteed. You wake back where you fell after about a
--   minute, or by the door. Visuals/spin: StarterPlayerScripts.Level0XmasRoom. Models: Blender kit
--   ServerStorage.Level0XmasKit (Exports/XmasRoom).
--
-- Owner console / testing: ServerStorage.Level0RareEventsDebug:Invoke("weeping" | "xmas" | "xmasReturn", player)
-- Tuning attributes on this script: XmasChance (default 0.02 per walking player per check),
-- XmasInterval (300), WeepingChance (0.2 per roll).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local level0 = ReplicatedStorage:WaitForChild("Level0")
local rng = Random.new()
local secretRooms = require(ServerStorage:WaitForChild("Level0SecretRooms"))

local XMAS_ORIGIN = CFrame.new(-9000, 300, 0)
local XMAS_STAY = 60
local MUSIC = "rbxassetid://123127028600773"

local function living(p)
	local ch = p.Character
	local h = ch and ch:FindFirstChildOfClass("Humanoid")
	local r = ch and ch:FindFirstChild("HumanoidRootPart")
	if h and r and h.Health > 0 then return r, h, ch end
end

local function inMainMap(pos)
	return pos.Y < 40 and pos.Y > -10 and pos.X > -150 and pos.X < 1600 and pos.Z > -600 and pos.Z < 1250
end

local function levelElapsed()
	local start = level0:GetAttribute("LevelStart")
	return if typeof(start) == "number" then workspace:GetServerTimeNow() - start else 0
end

----------------------------------------------------------------------
-- Weeping Rooms
----------------------------------------------------------------------
local weepingAt = {}
local function weeping(p)
	weepingAt[p] = os.clock()
	p:SetAttribute("WeepingRoomsTest", true)
	return true
end

task.spawn(function()
	while true do
		task.wait(rng:NextNumber(120, 210))
		if levelElapsed() > 120 and rng:NextNumber() < (script:GetAttribute("WeepingChance") or 0.2) then
			local pool = {}
			for _, p in Players:GetPlayers() do
				local r, _, ch = living(p)
				if r and inMainMap(r.Position) and not ch:GetAttribute("Hidden") and os.clock() - (weepingAt[p] or -1e9) > 360 then
					table.insert(pool, p)
				end
			end
			if #pool > 0 then weeping(pool[rng:NextInteger(1, #pool)]) end
		end
	end
end)

----------------------------------------------------------------------
-- The tree room
----------------------------------------------------------------------
local room
local visits = {} -- [Player] = { back = CFrame, untilT = number }

local function block(parent, size, cf, props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Size = size
	p.CFrame = cf
	for k, v in props or {} do p[k] = v end
	p.Parent = parent
	return p
end

local function buildRoom()
	if room and room.Parent then return room end
	local kit = ServerStorage:WaitForChild("Level0XmasKit")
	local m = Instance.new("Model")
	m.Name = "XmasRoom"
	local O = XMAS_ORIGIN
	local W, D, H = 60, 60, 32
	-- the room: old yellow wallpaper gone grey, wet carpet, no ceiling lights at all
	local wallLook = { Color = Color3.fromRGB(120, 112, 70), Material = Enum.Material.Plastic, MaterialVariant = "L0Wallpaper" }
	block(m, Vector3.new(W + 2, 1, D + 2), O * CFrame.new(0, -0.5, 0), { Color = Color3.fromRGB(92, 82, 52), Material = Enum.Material.Fabric, MaterialVariant = "L0Carpet" })
	block(m, Vector3.new(W + 2, 1, D + 2), O * CFrame.new(0, H + 0.5, 0), { Color = Color3.fromRGB(40, 38, 32), Material = Enum.Material.SmoothPlastic })
	block(m, Vector3.new(1, H, D), O * CFrame.new(-W / 2 - 0.5, H / 2, 0), wallLook)
	block(m, Vector3.new(1, H, D), O * CFrame.new(W / 2 + 0.5, H / 2, 0), wallLook)
	block(m, Vector3.new(W + 2, H, 1), O * CFrame.new(0, H / 2, -D / 2 - 0.5), wallLook)
	block(m, Vector3.new(W + 2, H, 1), O * CFrame.new(0, H / 2, D / 2 + 0.5), wallLook)
	-- the tree, its wire, bulbs and star turn together (spun on each client); presents stay put
	local spin = Instance.new("Model")
	spin.Name = "TreeSpin"
	for _, mesh in kit:GetChildren() do
		local c = mesh:Clone()
		c.CFrame = O * CFrame.new(c:GetAttribute("Center"))
		c.Parent = if c.Name == "XmasPresents" then m else spin
		if c.Name == "XmasPresents" then
			c.CanCollide = true
		end
	end
	spin.WorldPivot = O
	spin:SetAttribute("SpinSpeed", 0.22) -- radians per second
	spin.Parent = m
	-- you bump into the tree, not walk through it (the colliders don't turn)
	for _, row in { { 6.8, 3.0, 4.6 }, { 5.0, 3.0, 9.0 }, { 3.2, 3.0, 13.5 }, { 1.6, 3.0, 18.0 } } do
		local c = block(m, Vector3.new(row[2] * 2, row[1] * 2, row[1] * 2), O * CFrame.new(0, row[3], 0) * CFrame.Angles(0, 0, math.pi / 2), { Shape = Enum.PartType.Cylinder, Transparency = 1, CanQuery = false, CanTouch = false, CastShadow = false })
		c.Size = Vector3.new(row[2] * 2, row[1] * 2, row[1] * 2)
	end
	-- light: only the tree. One coloured light per bulb string; clients blink them.
	local colors = { Color3.fromRGB(255, 70, 60), Color3.fromRGB(70, 255, 120), Color3.fromRGB(80, 130, 255), Color3.fromRGB(255, 200, 90) }
	for i, col in colors do
		local a = (i - 1) * math.pi / 2
		local holder = block(m, Vector3.one * 0.4, O * CFrame.new(math.cos(a) * 5, 9 + i * 1.6, math.sin(a) * 5), { Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false })
		holder.Name = "BulbLight" .. i
		local l = Instance.new("PointLight")
		l.Color, l.Range, l.Brightness, l.Shadows = col, 34, 1.3, i == 1
		l.Parent = holder
	end
	local starHolder = block(m, Vector3.one * 0.4, O * CFrame.new(0, 23.5, 0), { Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false })
	starHolder.Name = "StarLight"
	local sl = Instance.new("PointLight")
	sl.Color, sl.Range, sl.Brightness = Color3.fromRGB(255, 226, 160), 40, 1.6
	sl.Parent = starHolder
	-- the music box, from the tree
	local music = Instance.new("Sound")
	music.Name = "TreeMusic"
	music.SoundId = MUSIC
	music.Looped = true
	music.Volume = 0.9
	music.RollOffMode = Enum.RollOffMode.InverseTapered
	music.RollOffMinDistance = 40
	music.RollOffMaxDistance = 140
	music.Parent = starHolder
	music:Play()
	local sounds = level0:FindFirstChild("Sounds")
	local hum = sounds and sounds:FindFirstChild("AirHum")
	if hum then
		hum = hum:Clone()
		hum.Looped, hum.Volume = true, 0.12
		hum.Parent = starHolder
		hum:Play()
	end
	-- the way back: an ordinary office door in the far wall, light under it
	-- The door mesh is made to sit in a wall opening (frame on both faces), but this wall is solid,
	-- so it stands proud of the wall: its back face just touches the wallpaper and nothing is buried.
	local propKit = ServerStorage:FindFirstChild("Level0PropKit")
	local doorFront = D / 2 - 0.9
	if propKit and propKit:FindFirstChild("L0Door") then
		local door = propKit.L0Door:Clone()
		local depth = door.Size.Z
		local c = door:GetAttribute("Center") or Vector3.zero
		door.CFrame = O * CFrame.new(0, door.Size.Y / 2 + 0.01, D / 2 - depth / 2 - 0.02) * CFrame.new(c) -- unrotated: its front already faces into the room (-Z), as in the asylum
		door.Color = Color3.fromRGB(150, 140, 120)
		door.CanCollide, door.CanQuery, door.CanTouch = false, false, false
		door.Parent = m
		doorFront = D / 2 - depth - 0.02
	end
	local exit = block(m, Vector3.new(4, 8.2, 0.4), O * CFrame.new(0, 4.1, doorFront - 0.25), { Transparency = 1, CanCollide = false, CanTouch = false })
	exit.Name = "Exit"
	-- warm light leaking out under the door onto the carpet (a light, not a glowing bar)
	local leak = block(m, Vector3.new(3.4, 0.2, 0.2), O * CFrame.new(0, 0.12, doorFront - 0.12), { Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false })
	local spill = Instance.new("SurfaceLight")
	spill.Face = Enum.NormalId.Front -- -Z: out into the room, toward the tree
	spill.Angle, spill.Range, spill.Brightness = 120, 7, 1.2
	spill.Color = Color3.fromRGB(255, 226, 170)
	spill.Parent = leak
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Wake up"
	prompt.ObjectText = "Door"
	prompt.HoldDuration = 1.2
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = exit
	m.Parent = workspace
	room = m
	prompt.Triggered:Connect(function(p)
		if visits[p] then visits[p].untilT = 0 end
	end)
	return m
end

local function returnFromXmas(p)
	local v = visits[p]
	if not v or v.leaving then return false end
	v.leaving = true
	p:SetAttribute("XmasNoclip", "out")
	task.wait(0.9)
	local r = living(p)
	if r then r.CFrame = v.back end
	visits[p] = nil
	p:SetAttribute("InXmasRoom", nil)
	return true
end

local function sendToXmas(p)
	local r, _, ch = living(p)
	if not r or visits[p] or p:GetAttribute("SecretRoomTravel") then return false end
	buildRoom()
	visits[p] = { back = r.CFrame, untilT = os.clock() + XMAS_STAY + 1 }
	-- the floor gives way: the client plays the fall, then you land under the tree
	p:SetAttribute("XmasNoclip", "in")
	task.wait(1.1)
	r = living(p)
	if not r then
		visits[p] = nil
		p:SetAttribute("XmasNoclip", nil)
		return false
	end
	local a = rng:NextNumber(0, math.pi * 2)
	local spot = XMAS_ORIGIN.Position + Vector3.new(math.cos(a) * 17, 3.2, math.sin(a) * 17)
	r.CFrame = CFrame.lookAt(spot, Vector3.new(XMAS_ORIGIN.X, spot.Y, XMAS_ORIGIN.Z))
	r.AssemblyLinearVelocity = Vector3.zero
	p:SetAttribute("InXmasRoom", true)
	return true
end

task.spawn(function()
	while true do
		task.wait(1)
		for p, v in visits do
			if not p.Parent then
				visits[p] = nil
			elseif os.clock() > v.untilT and not v.leaving then
				task.spawn(returnFromXmas, p)
			elseif not living(p) then
				visits[p] = nil -- died / respawned: LivesService puts them back on the map
				p:SetAttribute("InXmasRoom", nil)
			end
		end
	end
end)
Players.PlayerRemoving:Connect(function(p)
	visits[p] = nil
	weepingAt[p] = nil
end)

-- Every 5 minutes: anyone walking might slip through. Very rare, never certain.
task.spawn(function()
	while true do
		task.wait(script:GetAttribute("XmasInterval") or 300)
		local chance = math.clamp(script:GetAttribute("XmasChance") or 0.02, 0, 0.5)
		for _, p in Players:GetPlayers() do
			local r, h, ch = living(p)
			if r and not visits[p] and inMainMap(r.Position) and not ch:GetAttribute("Hidden") and not p:GetAttribute("SecretRoomTravel") then
				local v = r.AssemblyLinearVelocity
				local walking = Vector3.new(v.X, 0, v.Z).Magnitude > 3 and h.MoveDirection.Magnitude > 0.1
				if walking and rng:NextNumber() < chance then
					task.spawn(sendToXmas, p)
				end
			end
		end
	end
end)

-- A rare fall can happen to someone walking. An unmarked door can linger for other players to find.
task.spawn(function()
	while true do
		task.wait(rng:NextNumber(140, 220))
		if levelElapsed() < 150 then continue end
		local walkingPlayers = {}
		for _, p in Players:GetPlayers() do
			local r, h, ch = living(p)
			if r and inMainMap(r.Position) and h.FloorMaterial ~= Enum.Material.Air
				and not ch:GetAttribute("Hidden") and not p:GetAttribute("SecretRoomTravel") then
				local v = r.AssemblyLinearVelocity
				if Vector3.new(v.X, 0, v.Z).Magnitude > 3 then table.insert(walkingPlayers, p) end
			end
		end
		if #walkingPlayers == 0 then continue end
		local p = walkingPlayers[rng:NextInteger(1, #walkingPlayers)]
		local roll = rng:NextNumber()
		if roll < 0.045 then
			secretRooms.Enter(p, "random", "fall", false)
		elseif roll < 0.175 then
			secretRooms.PlaceDoor(p, false)
		end
	end
end)

-- Server-only hook for the owner console and testing.
do
	local old = ServerStorage:FindFirstChild("Level0RareEventsDebug")
	if old then old:Destroy() end
	local f = Instance.new("BindableFunction")
	f.Name = "Level0RareEventsDebug"
	f.OnInvoke = function(kind, p)
		if typeof(p) ~= "Instance" or not p:IsA("Player") then return false, "no player" end
		if kind == "weeping" then
			return weeping(p), "weeping rooms"
		elseif kind == "xmas" then
			if visits[p] then return false, "already under the tree" end
			task.spawn(sendToXmas, p)
			return true, "noclip -> tree"
		elseif kind == "xmasReturn" then
			if not visits[p] then return false, "not in the tree room" end
			task.spawn(returnFromXmas, p)
			return true, "woke up"
		end
		return false, "unknown"
	end
	f.Parent = ServerStorage
end
