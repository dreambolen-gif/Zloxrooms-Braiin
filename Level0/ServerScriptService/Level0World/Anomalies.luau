-- Anomalies: rooms that shouldn't exist, behind doors that shouldn't be there.
--
-- Each room is real, shared geometry (everyone in the server sees the same room) built far
-- above the level ("the annex", y = 600). A door on a wall in Level 0 leads in; the door inside
-- leads back to it. Which rooms exist differs per server (some are rare):
--   Long Hall      a storage closet that opens onto a 300-stud corridor (bigger on the inside)
--   Loop Hall      a zig-zag corridor that keeps bringing you back (clients loop you seamlessly,
--                  a few times, before letting you reach the far door)
--   Cathedral      ordinary walls that go up ~220 studs into the dark; tubes hang on long cables
--   Red Room       red light, a terminal that knows your name
--   Pool Room      white tiles and still water (very rare)
--   Upside Down    an office stuck to the ceiling, lights on the floor (rare)
--   Shifting Room  different every time someone walks in
--   Maintenance    keypad door (code on the terminals / a phone call); supplies, a spare tape
--                  (+1 life, once per person per run), a board listing where the anomalies are
--   Room 0         a locked door marked 0 that opens only for someone carrying the brass key
-- Plus a few locked decoy doors (sometimes something knocks back).
-- No room is a hiding place forever: after a few minutes it lets you go.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Kit = require(script.Parent.PropKit)
local Placement = require(script.Parent.Placement)
local ServiceRooms = require(script.Parent.ServiceRooms)
local level0 = ReplicatedStorage:WaitForChild("Level0")
local Lore = require(level0:WaitForChild("Lore"))
local remotes = level0:WaitForChild("Remotes")
local events = ServerStorage:WaitForChild("Level0Events")
local sounds = level0:WaitForChild("Sounds")

local A = Kit.A
local part = Kit.part
local Anomalies = {}

local ANNEX_X, ANNEX_Y, SPACING = 3400, 600, 560
local CARPET = "rbxassetid://1192119235"
local CEILING = "rbxassetid://451274317"
local MARKER = Font.fromEnum(Enum.Font.PermanentMarker)

local function texture(p, id, face, tile, color, transparency)
	local t = Instance.new("Texture")
	t.Texture = id
	t.Face = face
	t.StudsPerTileU = tile
	t.StudsPerTileV = tile
	t.Color3 = color or Color3.new(1, 1, 1)
	t.Transparency = transparency or 0
	t.Parent = p
	return t
end

local function playSound(parent, name, volume, speed)
	local t = sounds:FindFirstChild(name)
	if not t then
		return
	end
	local s = t:Clone()
	s.Volume = volume or s.Volume
	s.PlaybackSpeed = speed or 1
	s.RollOffMaxDistance = 80
	s.Parent = parent
	s:Play()
	task.delay(8, function()
		s:Destroy()
	end)
end

local function loopSound(parent, name, volume, speed, rolloff)
	local t = sounds:FindFirstChild(name)
	if not t then
		return
	end
	local s = t:Clone()
	s.Volume = volume
	s.PlaybackSpeed = speed or 1
	s.Looped = true
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = 8
	s.RollOffMaxDistance = rolloff or 70
	s.Parent = parent
	s.Playing = true
	return s
end

----------------------------------------------------------------------
-- Building blocks
----------------------------------------------------------------------

-- A box room: floor centre at origin, +Z is "into the room" from the door wall (at -Z).
-- opts: wall (tint), wallColor, floorColor, floorMaterial, carpet (bool), ceilingColor,
--       lights (spacing), lightColor, lightBrightness, tiles (bool), concrete (bool)
local function room(ctx, name, origin, size, opts)
	opts = opts or {}
	local model = Kit.model(name, ctx.annex)
	local W, H, L = size.X, size.Y, size.Z
	local T = 2
	local floorColor = opts.floorColor or Color3.fromRGB(162, 142, 78)
	local floor = part(model, Vector3.new(W + T * 2, 1, L + T * 2), origin * CFrame.new(0, -0.5, 0), floorColor, opts.floorMaterial or Enum.Material.Plastic, { collide = true })
	if opts.carpet ~= false and not opts.tiles and not opts.concrete then
		texture(floor, CARPET, Enum.NormalId.Top, 6, Color3.new(0.97, 0.89, 0))
	end
	local wallColor = opts.wallColor or Color3.fromRGB(162, 142, 78)
	local wallMaterial = if opts.tiles then Enum.Material.CeramicTiles elseif opts.concrete then Enum.Material.Concrete else Enum.Material.Plastic
	local walls = {
		part(model, Vector3.new(W + T * 2, H, T), origin * CFrame.new(0, H / 2, -L / 2 - T / 2), wallColor, wallMaterial, { collide = true }),
		part(model, Vector3.new(W + T * 2, H, T), origin * CFrame.new(0, H / 2, L / 2 + T / 2), wallColor, wallMaterial, { collide = true }),
		part(model, Vector3.new(T, H, L), origin * CFrame.new(-W / 2 - T / 2, H / 2, 0), wallColor, wallMaterial, { collide = true }),
		part(model, Vector3.new(T, H, L), origin * CFrame.new(W / 2 + T / 2, H / 2, 0), wallColor, wallMaterial, { collide = true }),
	}
	if not opts.tiles and not opts.concrete then
		for _, w in walls do
			Kit.wallpaper(w, opts.wall)
		end
	end
	local ceiling = part(model, Vector3.new(W + T * 2, 1, L + T * 2), origin * CFrame.new(0, H + 0.5, 0), opts.ceilingColor or Color3.fromRGB(150, 132, 92), if opts.concrete then Enum.Material.Concrete else Enum.Material.SmoothPlastic, { collide = true })
	if not opts.tiles and not opts.concrete then
		texture(ceiling, CEILING, Enum.NormalId.Bottom, 25)
	end
	local spacing = opts.lights or 20
	local lightY = math.min(H, opts.lightHeight or H) - 0.35
	for x = -W / 2 + spacing / 2, W / 2 - spacing / 4, spacing do
		for z = -L / 2 + spacing / 2, L / 2 - spacing / 4, spacing do
			local tube = part(model, Vector3.new(6, 0.6, 2.4), origin * CFrame.new(x, lightY, z), opts.tubeColor or Color3.fromRGB(236, 232, 214), Enum.Material.Neon)
			if opts.fittedFluorescents then
				local case = part(model, Vector3.new(6.18, .27, 2.56), tube.CFrame * CFrame.new(0, .17, 0), Color3.fromRGB(117, 113, 96), Enum.Material.SmoothPlastic)
				case.Name = "Fluorescent housing"
				tube.Size = Vector3.new(5.8, .09, 2.2)
				tube.CFrame *= CFrame.new(0, -.02, 0)
				tube.Color = opts.tubeColor or Color3.fromRGB(230, 228, 209)
				tube.CastShadow = false
				local beam = Instance.new("SurfaceLight")
				beam.Name = "ServiceRoomDownlight"
				beam.Face = Enum.NormalId.Bottom
				beam.Angle = 112
				beam.Range = math.min(opts.lightRange or 20, 21)
				beam.Brightness = (opts.lightBrightness or .9) * .72
				beam.Color = opts.lightColor or Color3.fromRGB(255, 246, 220)
				beam.Shadows = true
				beam.Parent = tube
			end
			local light = Instance.new("PointLight")
			light.Range = if opts.fittedFluorescents then 15 else opts.lightRange or 24
			light.Brightness = (opts.lightBrightness or 1.35) * (if opts.fittedFluorescents then .38 else 1)
			light.Color = opts.lightColor or (if opts.fittedFluorescents then Color3.fromRGB(255, 246, 220) else Color3.fromRGB(255, 250, 190))
			light.Shadows = false
			light.Parent = tube
		end
	end
	return model, { origin = origin, size = size, model = model }
end

-- A door in a wall. cf: floor-level centre of the doorway, LookVector pointing out of the wall.
local function door(parent, cf, opts)
	opts = opts or {}
	local m = Kit.model(opts.name or "Door", parent)
	local h = opts.height or 8.4
	local frameColor = opts.frameColor or Color3.fromRGB(96, 74, 50)
	part(m, Vector3.new(0.45, h + 0.4, 0.7), cf * CFrame.new(-2.3, (h + 0.4) / 2, 0.05), frameColor, Enum.Material.Wood, { collide = true })
	part(m, Vector3.new(0.45, h + 0.4, 0.7), cf * CFrame.new(2.3, (h + 0.4) / 2, 0.05), frameColor, Enum.Material.Wood, { collide = true })
	part(m, Vector3.new(5.05, 0.45, 0.7), cf * CFrame.new(0, h + 0.22, 0.05), frameColor, Enum.Material.Wood, { collide = true })
	local leaf = part(m, Vector3.new(4.1, h, 0.25), cf * CFrame.new(0, h / 2, -0.12), opts.color or Color3.fromRGB(140, 108, 74), opts.material or Enum.Material.Wood, { collide = true, name = "Leaf" })
	local knobY = if opts.upsideDown then h - 3.4 else 3.6
	part(m, Vector3.new(0.3, 0.3, 0.3), cf * CFrame.new(1.55, knobY, -0.32), Color3.fromRGB(190, 168, 110), Enum.Material.Metal, { shape = Enum.PartType.Ball })
	if opts.plate then
		local plate = part(m, Vector3.new(2.2, 0.6, 0.06), cf * CFrame.new(0, if opts.upsideDown then 1.6 else h - 1.4, -0.27) * (if opts.upsideDown then A(0, 0, 180) else CFrame.identity), Color3.fromRGB(46, 44, 40), Enum.Material.Metal)
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Front
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 60
		gui.LightInfluence = 1
		gui.Parent = plate
		local t = Instance.new("TextLabel")
		t.Name = "PlateText"
		t.BackgroundTransparency = 1
		t.Size = UDim2.fromScale(1, 1)
		t.TextScaled = true
		t.Text = opts.plate
		t.FontFace = Font.fromEnum(Enum.Font.Michroma)
		t.TextColor3 = Color3.fromRGB(220, 214, 196)
		t.Parent = gui
	end
	return m, leaf
end

local function prompt(parent, action, object, hold, distance, name)
	local p = Instance.new("ProximityPrompt")
	p.Name = name or "ProximityPrompt"
	p.ActionText = action
	p.ObjectText = object or ""
	p.HoldDuration = hold or 0.25
	p.MaxActivationDistance = distance or 7
	p.RequiresLineOfSight = false
	p.Parent = parent
	return p
end

local function living(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and root and humanoid.Health > 0 then
		return character, root
	end
	return nil
end

----------------------------------------------------------------------
-- Going in and out
----------------------------------------------------------------------

local inside = {} -- [Player] = { room, portal, at }
local lastTeleport = {} -- [Player] = os.clock()

local function teleport(player, cf)
	local character = living(player)
	if not character then
		return false
	end
	local now = os.clock()
	if now - (lastTeleport[player] or 0) < 1 then
		return false
	end
	lastTeleport[player] = now
	character:PivotTo(cf)
	return true
end

local function enter(player, portal)
	local character, root = living(player)
	if not character or (root.Position - portal.leaf.Position).Magnitude > 10 then
		return
	end
	local roomInfo = portal.room
	if roomInfo.beforeEnter then
		roomInfo.beforeEnter(player)
	end
	playSound(portal.leaf, "DoorCreak", 0.9, 1.1)
	events.Noise:Fire(portal.leaf.Position, 24, player)
	if teleport(player, roomInfo.entry) then
		inside[player] = { room = roomInfo, portal = portal, at = os.clock() }
		playSound(roomInfo.exitLeaf, "DoorCreak", 0.7, 0.9)
		events.Objective:Fire(roomInfo.objective or "anomaly", player)
	end
end

-- The last room each person walked out of, this run only (a phone call may bring it up).
local lastRoomLeft = {} -- [Player] = name
local ROOM_NAMES = {
	LongHall = "the storage closet", LoopHall = "corridor B-1", Cathedral = "the tall room", RedRoom = "the red room",
	PoolRoom = "the pool room", UpsideDown = "the upside-down office", ShiftingRoom = "room 117",
	Maintenance = "maintenance", Room0 = "room 0", Remembers = "office 3",
}
events.LevelRestart.Event:Connect(function()
	table.clear(lastRoomLeft)
end)

local function leave(player, forced)
	local record = inside[player]
	if not record then
		return
	end
	if teleport(player, record.portal.front) then
		inside[player] = nil
		lastRoomLeft[player] = ROOM_NAMES[record.room.model.Name]
		playSound(record.portal.leaf, "DoorCreak", 0.8, 0.95)
		if forced then
			remotes.Notice:FireClient(player, "Anomaly", "THE ROOM LETS YOU GO", "it doesn't like guests who stay", 2.5)
		end
	end
end

events.LevelRestart.Event:Connect(function()
	for player, record in inside do
		lastTeleport[player] = nil
		if living(player) then teleport(player, record.portal.front) end
		inside[player] = nil
	end
	table.clear(lastTeleport)
end)
Players.PlayerRemoving:Connect(function(player)
	inside[player] = nil
	lastRoomLeft[player] = nil
	lastTeleport[player] = nil
end)

task.spawn(function()
	while true do
		task.wait(2)
		local now = os.clock()
		for player, record in inside do
			local character, root = living(player)
			if not character or root.Position.Y < ANNEX_Y - 50 then
				inside[player] = nil -- died, respawned or left some other way
			elseif now - record.at > (record.room.maxTime or 150) then
				leave(player, true)
			end
		end
	end
end)

-- The door inside a room (on its -Z wall, facing in) and where you arrive.
local function roomDoor(ctx, info, opts)
	local origin = info.origin
	local cf = origin * CFrame.new(opts and opts.x or 0, 0, -info.size.Z / 2) * A(0, 180, 0) -- facing into the room
	local _, leaf = door(info.model, cf, { name = "WayBack", plate = opts and opts.plate, color = opts and opts.color })
	info.exitLeaf = leaf
	info.entry = cf * CFrame.new(0, 3.5, -4.5)
	local p = prompt(leaf, "Leave", "Door", 0.25, 7)
	p.Triggered:Connect(function(player)
		leave(player, false)
	end)
	return leaf
end

-- A door on a Level 0 wall leading to a room.
local function portalDoor(ctx, info, opts)
	local base = Placement.wallSpot({ width = 6, depth = 0.8, height = opts.height or 10, front = 10, clear = 22 })
	if not base then
		return nil
	end
	local wallFace = base * CFrame.new(0, 0, 0.4) -- on the wall surface, facing out
	local model, leaf = door(ctx.props, wallFace, {
		name = "Door_" .. info.model.Name,
		plate = opts.plate,
		color = opts.color,
		material = opts.material,
		height = opts.height,
		upsideDown = opts.upsideDown,
	})
	local portal = { model = model, leaf = leaf, room = info, front = wallFace * CFrame.new(0, 3.5, -5) }
	model:SetAttribute("Room", info.model.Name)
	CollectionService:AddTag(model, "Level0Portal")
	if not opts.locked then
		local p = prompt(leaf, "Open", opts.object or "Door", 0.35, 7, "DoorPrompt")
		p.Triggered:Connect(function(player)
			enter(player, portal)
		end)
		portal.prompt = p
	end
	Placement.reserve(base.Position, 26)
	info.portal = portal
	info.sector = Lore.sector(base.Position)
	return portal
end

----------------------------------------------------------------------
-- The rooms
----------------------------------------------------------------------

local function originFor(index)
	return CFrame.new(ANNEX_X + index * SPACING, ANNEX_Y, 0)
end

local BUILDERS = {}

function BUILDERS.LongHall(ctx, index)
	local origin = originFor(index)
	local _, info = room(ctx, "LongHall", origin, Vector3.new(16, 18, 320), { lights = 16, lightBrightness = 1.0 })
	info.model.Name = "LongHall"
	roomDoor(ctx, info)
	-- doors along both walls that go nowhere
	for z = -140, 140, 28 do
		for _, side in { -1, 1 } do
			local cf = origin * CFrame.new(side * 8, 0, z) * A(0, side * 90, 0)
			door(info.model, cf, { name = "SideDoor", color = Color3.fromRGB(120, 96, 68) })
		end
	end
	-- something at the far end
	local desk, top = Kit.desk(origin * CFrame.new(0, 0, 157.6), info.model)
	ctx.annexSpots.LongHall = top * CFrame.new(1.4, 0, 0)
	info.reserve = "p1"
	return info, { plate = "STORAGE", object = "Storage closet", height = 8.4 }
end

-- The loop: a zig-zag of 12x12 cells that repeats every 4 cells in x and z.
local LOOP_CELLS = {
	{ 0, 0 }, { 0, 1 }, { 0, 2 }, { 0, 3 }, { 1, 3 }, { 2, 3 }, { 3, 3 }, { 4, 3 },
	{ 4, 4 }, { 4, 5 }, { 4, 6 }, { 4, 7 }, { 5, 7 }, { 6, 7 }, { 7, 7 }, { 8, 7 },
	{ 8, 8 }, { 8, 9 }, { 8, 10 }, { 8, 11 }, { 9, 11 }, { 10, 11 }, { 11, 11 }, { 12, 11 },
}
function BUILDERS.LoopHall(ctx, index)
	local origin = originFor(index)
	local model = Kit.model("LoopHall", ctx.annex)
	local C, H = 12, 16
	-- One optional dead end per seed. It branches off the original loop route, so the exit and
	-- the repeating turn are still reachable.
	local layout = Random.new(ctx.seed + 62881)
	local options = {
		{ {1,1,true}, {2,1,true}, {2,0,true} },
		{ {5,4,true}, {6,4,true}, {6,5,true} },
		{ {9,8,true}, {10,8,true}, {10,9,true} },
	}
	local branch = layout:NextInteger(1,#options)
	local corridor = table.clone(LOOP_CELLS)
	for _, c in options[branch] do table.insert(corridor,c) end
	model:SetAttribute("LoopAlcove",branch)
	local path = {}
	for _, c in corridor do
		path[c[1] .. "," .. c[2]] = true
	end
	local function cellCf(i, j)
		return origin * CFrame.new(i * C, 0, j * C)
	end
	part(model, Vector3.new(15 * C, 1, 15 * C), origin * CFrame.new(6 * C, -0.5, 5.5 * C), Color3.fromRGB(162, 142, 78), Enum.Material.Plastic, { collide = true })
	local floorTexture = model:FindFirstChildWhichIsA("BasePart")
	texture(floorTexture, CARPET, Enum.NormalId.Top, 6, Color3.new(0.97, 0.89, 0))
	local ceil = part(model, Vector3.new(15 * C, 1, 15 * C), origin * CFrame.new(6 * C, H + 0.5, 5.5 * C), Color3.fromRGB(150, 132, 92), Enum.Material.SmoothPlastic, { collide = true })
	texture(ceil, CEILING, Enum.NormalId.Bottom, 25)
	for i = -1, 13 do
		for j = -1, 12 do
			if not path[i .. "," .. j] then
				local near = false
				for di = -1, 1 do
					for dj = -1, 1 do
						if path[(i + di) .. "," .. (j + dj)] then
							near = true
						end
					end
				end
				if near then
					local w = part(model, Vector3.new(C, H, C), cellCf(i, j) * CFrame.new(0, H / 2, 0), Color3.fromRGB(162, 142, 78), Enum.Material.Plastic, { collide = true })
					Kit.wallpaper(w)
				end
			end
		end
	end
	for _, c in corridor do
		local tube = part(model, Vector3.new(6, 0.6, 2.4), cellCf(c[1], c[2]) * CFrame.new(0, H - 0.35, 0), Color3.fromRGB(236, 232, 214), Enum.Material.Neon, { name = "LoopLight" })
		local light = Instance.new("PointLight")
		light.Range = 22
		light.Brightness = if c[3] then .55 else 1.4
		light.Color = if c[3] then Color3.fromRGB(181,168,114) else Color3.fromRGB(255, 250, 190)
		light.Shadows = false
		light.Parent = tube
		if c[3] then tube:SetAttribute("SmilerAlcove",true) end
	end
	local info = { origin = origin, size = Vector3.new(C, H, C), model = model }
	-- way in: south end of the first cell; way out: east end of the last
	local inCf = cellCf(0, 0) * CFrame.new(0, 0, -C / 2) * A(0, 180, 0)
	local _, inLeaf = door(model, inCf, { name = "WayBack" })
	info.exitLeaf = inLeaf
	info.entry = inCf * CFrame.new(0, 3.5, -4.5)
	prompt(inLeaf, "Leave", "Door", 0.25, 7).Triggered:Connect(function(player)
		leave(player, false)
	end)
	local outCf = cellCf(12, 11) * CFrame.new(C / 2, 0, 0) * A(0, 90, 0)
	local _, outLeaf = door(model, outCf, { name = "FarDoor", plate = "EXIT?" })
	prompt(outLeaf, "Leave", "Door", 0.25, 7).Triggered:Connect(function(player)
		leave(player, false)
	end)
	-- clients loop you from the third leg back to the second (see Level0Ambience)
	model:SetAttribute("LoopOrigin", origin.Position)
	model:SetAttribute("LoopCell", C)
	model:SetAttribute("LoopShift", Vector3.new(4 * C, 0, 4 * C))
	CollectionService:AddTag(model, "Level0Loop")
	return info, { plate = "B-1", object = "Door" }
end

function BUILDERS.Cathedral(ctx, index)
	local origin = originFor(index)
	local _, info = room(ctx, "Cathedral", origin, Vector3.new(70, 220, 70), { lights = 1000, ceilingColor = Color3.fromRGB(20, 18, 14) })
	-- tubes hanging on cables from somewhere far above
	for x = -24, 24, 24 do
		for z = -24, 24, 24 do
			local cf = origin * CFrame.new(x, 24, z)
			local tube = part(info.model, Vector3.new(6, 0.6, 2.4), cf, Color3.fromRGB(236, 232, 214), Enum.Material.Neon)
			local light = Instance.new("PointLight")
			light.Range = 34
			light.Brightness = 1.6
			light.Color = Color3.fromRGB(255, 244, 196)
			light.Shadows = false
			light.Parent = tube
			for _, s in { -2.6, 2.6 } do
				part(info.model, Vector3.new(0.08, 196, 0.08), cf * CFrame.new(s, 98.3, 0), Color3.fromRGB(30, 30, 30), Enum.Material.Metal, { shadow = false })
			end
		end
	end
	roomDoor(ctx, info)
	Kit.plainChair(origin * CFrame.new(0, 0, 6) * A(0, 180, 0), info.model, true)
	ctx.annexSpots.Cathedral = origin * CFrame.new(1.5, 0, 3)
	info.reserve = "o4"
	return info, { object = "Door", height = 11.5, plate = nil }
end

function BUILDERS.RedRoom(ctx, index)
	local origin = originFor(index)
	local _, info = room(ctx, "RedRoom", origin, Vector3.new(40, 24, 40), {
		wall = Color3.new(1, 0.42, 0.36),
		wallColor = Color3.fromRGB(140, 40, 30),
		lightColor = Color3.fromRGB(255, 40, 26),
		tubeColor = Color3.fromRGB(255, 70, 50),
		lightBrightness = 2.4,
	})
	roomDoor(ctx, info)
	local desk, top = Kit.desk(origin * CFrame.new(0, 0, 4), info.model)
	local terminal, screen = Kit.terminal(top * CFrame.new(1.2, 0, -0.2), info.model)
	table.insert(ctx.terminals, { model = terminal, screen = screen })
	loopSound(desk:FindFirstChildWhichIsA("BasePart"), "Drone", 0.45, 0.8, 60)
	return info, { object = "Door", color = Color3.fromRGB(110, 70, 56) }
end

function BUILDERS.PoolRoom(ctx, index)
	local origin = originFor(index)
	local white = Color3.fromRGB(226, 230, 232)
	local model = Kit.model("PoolRoom", ctx.annex)
	local W, H, L = 60, 26, 80
	local info = { origin = origin, size = Vector3.new(W, H, L), model = model }
	-- floor with a pool in the middle
	local pw, pl, depth = 24, 40, 4
	part(model, Vector3.new(W, 1, (L - pl) / 2), origin * CFrame.new(0, -0.5, -L / 2 + (L - pl) / 4), white, Enum.Material.CeramicTiles, { collide = true })
	part(model, Vector3.new(W, 1, (L - pl) / 2), origin * CFrame.new(0, -0.5, L / 2 - (L - pl) / 4), white, Enum.Material.CeramicTiles, { collide = true })
	part(model, Vector3.new((W - pw) / 2, 1, pl), origin * CFrame.new(-W / 2 + (W - pw) / 4, -0.5, 0), white, Enum.Material.CeramicTiles, { collide = true })
	part(model, Vector3.new((W - pw) / 2, 1, pl), origin * CFrame.new(W / 2 - (W - pw) / 4, -0.5, 0), white, Enum.Material.CeramicTiles, { collide = true })
	part(model, Vector3.new(pw, 1, pl), origin * CFrame.new(0, -depth - 0.5, 0), Color3.fromRGB(180, 214, 226), Enum.Material.CeramicTiles, { collide = true })
	for _, s in { -1, 1 } do
		part(model, Vector3.new(0.5, depth, pl), origin * CFrame.new(s * pw / 2, -depth / 2, 0), white, Enum.Material.CeramicTiles, { collide = true })
		part(model, Vector3.new(pw, depth, 0.5), origin * CFrame.new(0, -depth / 2, s * pl / 2), white, Enum.Material.CeramicTiles, { collide = true })
	end
	part(model, Vector3.new(pw, depth - 0.6, pl), origin * CFrame.new(0, -depth / 2 - 0.3, 0), Color3.fromRGB(110, 190, 220), Enum.Material.Glass, { transparency = 0.45, reflectance = 0.15 })
	for _, spec in {
		{ Vector3.new(W + 4, H, 2), CFrame.new(0, H / 2, -L / 2 - 1) },
		{ Vector3.new(W + 4, H, 2), CFrame.new(0, H / 2, L / 2 + 1) },
		{ Vector3.new(2, H, L), CFrame.new(-W / 2 - 1, H / 2, 0) },
		{ Vector3.new(2, H, L), CFrame.new(W / 2 + 1, H / 2, 0) },
	} do
		part(model, spec[1], origin * spec[2], white, Enum.Material.CeramicTiles, { collide = true })
	end
	part(model, Vector3.new(W + 4, 1, L + 4), origin * CFrame.new(0, H + 0.5, 0), white, Enum.Material.CeramicTiles, { collide = true })
	for x = -20, 20, 20 do
		for z = -30, 30, 20 do
			local panel = part(model, Vector3.new(6, 0.3, 6), origin * CFrame.new(x, H - 0.2, z), Color3.fromRGB(250, 252, 255), Enum.Material.Neon)
			local light = Instance.new("PointLight")
			light.Range = 30
			light.Brightness = 1.8
			light.Color = Color3.fromRGB(235, 245, 255)
			light.Shadows = false
			light.Parent = panel
		end
	end
	loopSound(model:FindFirstChildWhichIsA("BasePart"), "Drip", 0.5, 0.8, 90)
	roomDoor(ctx, info, { color = Color3.fromRGB(200, 204, 206) })
	ctx.annexSpots.PoolRoom = origin * CFrame.new(-W / 2 + 6, 0, -L / 2 + 10)
	info.reserve = "p3"
	return info, { plate = "POOL", object = "Door", color = Color3.fromRGB(190, 196, 196) }
end

function BUILDERS.UpsideDown(ctx, index)
	local origin = originFor(index)
	local H = 24
	local _, info = room(ctx, "UpsideDown", origin, Vector3.new(40, H, 40), { lights = 1000 })
	-- the lights are on the floor...
	for x = -12, 12, 12 do
		for z = -12, 12, 12 do
			local tube = part(info.model, Vector3.new(6, 0.6, 2.4), origin * CFrame.new(x, 0.3, z), Color3.fromRGB(236, 232, 214), Enum.Material.Neon)
			local light = Instance.new("PointLight")
			light.Range = 26
			light.Brightness = 2
			light.Color = Color3.fromRGB(255, 250, 190)
			light.Shadows = false
			light.Parent = tube
		end
	end
	-- ...and the office is on the ceiling
	local flip = origin * CFrame.new(0, H, 0) * A(180, 0, 0)
	for _, offset in { CFrame.new(-8, 0, -6), CFrame.new(8, 0, -6), CFrame.new(-8, 0, 8), CFrame.new(8, 0, 8) } do
		local _, top = Kit.desk(flip * offset, info.model)
		Kit.chair(flip * offset * CFrame.new(0, 0, -2.6) * A(0, 180, 0), info.model, false)
		Kit.paper(top, info.model)
	end
	roomDoor(ctx, info)
	ctx.annexSpots.UpsideDown = origin * CFrame.new(3, 0, 2)
	info.reserve = "o5"
	return info, { object = "Door", upsideDown = true, plate = "OFFICE" }
end

-- Different every time someone walks in (while nobody else is inside).
local SHIFT_TINTS = { Color3.new(1, 0.94, 0.9), Color3.new(1, 0.55, 0.5), Color3.new(0.8, 0.95, 0.8), Color3.new(0.7, 0.7, 0.75), Color3.new(1, 1, 0.75) }
function BUILDERS.Shifting(ctx, index)
	local origin = originFor(index)
	local _, info = room(ctx, "ShiftingRoom", origin, Vector3.new(36, 24, 36), {})
	roomDoor(ctx, info)
	local rng = Random.new(ctx.seed + 77)
	local contents = nil
	local plateText = nil
	local function rearrange()
		if contents then
			contents:Destroy()
		end
		contents = Kit.model("Contents", info.model)
		local tint = SHIFT_TINTS[rng:NextInteger(1, #SHIFT_TINTS)]
		for _, d in info.model:GetDescendants() do
			if d:IsA("BasePart") and d.MaterialVariant == "L0Wallpaper" and not d:IsDescendantOf(contents) then
				local base = d:GetAttribute("BaseWall") or d.Color
				d:SetAttribute("BaseWall", base)
				d.Color = Color3.new(base.R * tint.R, base.G * tint.G, base.B * tint.B)
			elseif d:IsA("Texture") and d.Texture == Kit.WALLPAPER and not d:IsDescendantOf(contents) then
				d.Color3 = tint
			elseif d:IsA("PointLight") then
				d.Brightness = rng:NextNumber(0.4, 2.4)
			end
		end
		local layout = rng:NextInteger(1, 5)
		if layout == 1 then
			for x = -10, 10, 10 do
				for z = -6, 10, 8 do
					Kit.desk(origin * CFrame.new(x, 0, z), contents)
				end
			end
		elseif layout == 2 then
			Kit.plainChair(origin * CFrame.new(0, 0, 0) * A(0, rng:NextNumber(0, 360), 0), contents, true)
		elseif layout == 3 then
			-- figures facing the door. They're only plaster. Probably.
			for i = 1, rng:NextInteger(3, 6) do
				local cf = origin * CFrame.new(rng:NextNumber(-13, 13), 0, rng:NextNumber(0, 14)) * A(0, 180 + rng:NextNumber(-10, 10), 0)
				local grey = Color3.fromRGB(200, 196, 188)
				part(contents, Vector3.new(2, 2, 1), cf * CFrame.new(0, 5.2, 0), grey, Enum.Material.SmoothPlastic, { collide = true })
				part(contents, Vector3.new(1.2, 1.2, 1.2), cf * CFrame.new(0, 6.9, 0), grey, Enum.Material.SmoothPlastic, { collide = true })
				part(contents, Vector3.new(0.9, 2.2, 0.9), cf * CFrame.new(-0.5, 2.1, 0), grey, Enum.Material.SmoothPlastic, { collide = true })
				part(contents, Vector3.new(0.9, 2.2, 0.9), cf * CFrame.new(0.5, 2.1, 0), grey, Enum.Material.SmoothPlastic, { collide = true })
				part(contents, Vector3.new(0.8, 2, 0.8), cf * CFrame.new(-1.4, 5, 0), grey, Enum.Material.SmoothPlastic)
				part(contents, Vector3.new(0.8, 2, 0.8), cf * CFrame.new(1.4, 5, 0), grey, Enum.Material.SmoothPlastic)
			end
		elseif layout == 4 then
			for i = 1, 8 do
				Kit.box(origin * CFrame.new(12 + rng:NextNumber(-3, 3), (i % 3) * 2, 12 + rng:NextNumber(-3, 3)) * A(0, rng:NextNumber(0, 90), 0), contents, Vector3.new(2.4, 2, 2.4), i <= 3)
			end
			Kit.teddy(origin * CFrame.new(0, 0, 16), contents)
		else
			Kit.tv(origin * CFrame.new(0, 0, 14), contents, ReplicatedStorage.ScrapMonster.Sounds:FindFirstChild("Static"))
		end
		if plateText then
			plateText.Text = tostring(rng:NextInteger(1, 999))
		end
	end
	rearrange()
	info.beforeEnter = function()
		for _, record in inside do
			if record.room == info then
				return -- someone's in there; it can't change while watched
			end
		end
		rearrange()
	end
	info.afterPortal = function(portal)
		plateText = portal.model:FindFirstChild("PlateText", true)
	end
	return info, { plate = "117", object = "Door" }
end

-- The main breaker: a grey distribution cabinet with one big red handle. Throwing it brings the
-- exit doors back to life (Level0Events.RestorePower -> Level0Director, once per run). It follows
-- ReplicatedStorage.Level0's ExitState, so a rewound tape drops the handle again.
-- cf: floor point at the wall, LookVector pointing out of the wall. ceiling: how high the conduit runs.
local function breakerPanel(parent, cf, ceiling)
	local m = Kit.model("Breaker", parent)
	local grey = Color3.fromRGB(98, 104, 100)
	local dark = Color3.fromRGB(40, 42, 40)
	local top = ceiling or 18
	part(m, Vector3.new(3.6, 4.8, 0.5), cf * CFrame.new(0, 4.6, -0.25), grey, Enum.Material.Metal, { collide = true, name = "Cabinet" })
	part(m, Vector3.new(3.2, 4.4, 0.05), cf * CFrame.new(0, 4.6, -0.52), Color3.fromRGB(70, 74, 72), Enum.Material.Metal)
	part(m, Vector3.new(0.2, top - 7, 0.2), cf * CFrame.new(-1.2, 7 + (top - 7) / 2, -0.15), grey, Enum.Material.Metal, { name = "Conduit" })
	for row = 0, 1 do
		for i = 0, 5 do
			part(m, Vector3.new(0.2, 0.42, 0.12), cf * CFrame.new(-1.3 + i * 0.3, 6.1 - row * 0.75, -0.6), dark, Enum.Material.SmoothPlastic)
		end
	end
	part(m, Vector3.new(0.5, 1.7, 0.06), cf * CFrame.new(1.15, 5.7, -0.56), dark, Enum.Material.SmoothPlastic, { name = "Slot" })
	local down = cf * CFrame.new(1.15, 5.15, -0.82)
	local up = cf * CFrame.new(1.15, 6.25, -0.82)
	local handle = part(m, Vector3.new(0.4, 0.36, 0.62), down, Color3.fromRGB(176, 34, 26), Enum.Material.SmoothPlastic, { name = "Handle", query = true })
	local lamp = part(m, Vector3.new(0.3, 0.3, 0.1), cf * CFrame.new(-1.15, 3.6, -0.56), Color3.fromRGB(235, 48, 34), Enum.Material.Neon, { name = "Lamp" })
	local plate = part(m, Vector3.new(2.3, 0.8, 0.05), cf * CFrame.new(0.35, 3.6, -0.56), dark, Enum.Material.SmoothPlastic)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 60
	gui.LightInfluence = 1
	gui.Parent = plate
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Size = UDim2.fromScale(1, 1)
	text.TextScaled = true
	text.Text = "MAIN BREAKER\nEXIT CONTROL CIRCUIT"
	text.FontFace = Font.fromEnum(Enum.Font.Michroma)
	text.TextColor3 = Color3.fromRGB(220, 214, 196)
	text.Parent = gui
	local hum = loopSound(lamp, "Machine", 0, 0.8, 60)
	local p = prompt(handle, "Restore power", "Main breaker", 2, 8, "BreakerPrompt")
	local function refresh()
		local state = level0:GetAttribute("ExitState")
		local on = state ~= nil and state ~= "SEALED"
		handle.CFrame = if on then up else down
		lamp.Color = if on then Color3.fromRGB(70, 255, 110) else Color3.fromRGB(235, 48, 34)
		p.Enabled = not on
		if hum then
			hum.Volume = if on then 0.35 else 0
		end
	end
	level0:GetAttributeChangedSignal("ExitState"):Connect(refresh)
	refresh()
	p.Triggered:Connect(function(player)
		local _, root = living(player)
		if not root or (root.Position - handle.Position).Magnitude > 12 then
			return
		end
		local state = level0:GetAttribute("ExitState")
		if state ~= nil and state ~= "SEALED" then
			return
		end
		playSound(handle, "LightSwitch", 1, 0.5)
		playSound(handle, "MetalBoom", 0.9, 1.1)
		events.RestorePower:Fire(player)
	end)
	CollectionService:AddTag(m, "Level0Breaker")
	return m
end

function BUILDERS.Maintenance(ctx, index)
	local origin = originFor(index)
	local _, info = room(ctx, "Maintenance", origin, Vector3.new(34, 18, 44), {
		concrete = true,
		wallColor = Color3.fromRGB(112, 112, 106),
		floorColor = Color3.fromRGB(96, 96, 92),
		ceilingColor = Color3.fromRGB(90, 90, 86),
		lightColor = Color3.fromRGB(255, 244, 214),
		lightBrightness = 1.1,
		lights = 14,
	})
	roomDoor(ctx, info, { color = Color3.fromRGB(90, 96, 92) })
	local m = info.model
	-- pipes along the ceiling
	for x = -12, 12, 6 do
		Kit.part(m, Vector3.new(44, 1, 1), origin * CFrame.new(x, 16.6, 0) * A(0, 90, 0), Color3.fromRGB(120, 110, 96), Enum.Material.Metal, { shape = Enum.PartType.Cylinder })
	end
	-- shelves with boxes
	for i = 0, 2 do
		local cf = origin * CFrame.new(-15, 0, -12 + i * 12) * A(0, 90, 0)
		for level = 0, 2 do
			part(m, Vector3.new(8, 0.25, 2.4), cf * CFrame.new(0, 0.6 + level * 2.6, 0), Color3.fromRGB(110, 112, 108), Enum.Material.Metal, { collide = true })
			Kit.box(cf * CFrame.new(-2, 0.75 + level * 2.6, 0), m, Vector3.new(2, 1.6, 1.8), false)
		end
	end
	-- workbench with the maintenance terminal
	local _, top = Kit.desk(origin * CFrame.new(8, 0, 19.8), m)
	local terminal, screen = Kit.terminal(top * CFrame.new(1.2, 0, -0.2), m)
	table.insert(ctx.terminals, { model = terminal, screen = screen })
	ctx.annexSpots.Maintenance = top * CFrame.new(-1.0, 0, 0.2)
	info.reserve = "r5"
	-- the board: where the reported anomalies are
	local board = part(m, Vector3.new(10, 6, 0.2), origin * CFrame.new(0, 7, 21.9), Color3.fromRGB(40, 44, 40), Enum.Material.SmoothPlastic)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0.6
	gui.Parent = board
	local label = Instance.new("TextLabel")
	label.Name = "BoardText"
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, -20, 1, -20)
	label.Position = UDim2.fromOffset(10, 10)
	label.TextScaled = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.FontFace = Font.fromEnum(Enum.Font.SpecialElite)
	label.TextColor3 = Color3.fromRGB(226, 222, 206)
	label.Text = "ANOMALIES REPORTED"
	label.Parent = gui
	info.board = label
	-- supplies: almond water, and a spare tape (a life) for each person once per run
	local tapeTakers = {}
	events.LevelRestart.Event:Connect(function()
		table.clear(tapeTakers)
	end)
	local tape = part(m, Vector3.new(1.4, 0.35, 0.9), top * CFrame.new(-2.6, 0.18, 0), Color3.fromRGB(26, 26, 28), Enum.Material.SmoothPlastic, { query = true })
	part(m, Vector3.new(1.0, 0.36, 0.5), top * CFrame.new(-2.6, 0.19, 0.05), Color3.fromRGB(230, 70, 50), Enum.Material.SmoothPlastic)
	local tapePrompt = prompt(tape, "Take", "Spare tape (+1 life)", 0.6, 7)
	tapePrompt.Triggered:Connect(function(player)
		if not living(player) then
			return
		end
		if tapeTakers[player.UserId] then
			remotes.Notice:FireClient(player, "Anomaly", "ALREADY TAKEN", "one spare tape each", 2)
			return
		end
		-- The tape is only used up if it really gave a life (LivesService answers through
		-- TryGrantLife). At full lives it stays on the bench for later.
		tapeTakers[player.UserId] = true
		local ok, granted = pcall(function()
			return events.TryGrantLife:Invoke(player, "a spare tape")
		end)
		if not (ok and granted) then
			tapeTakers[player.UserId] = nil
			remotes.Notice:FireClient(player, "Anomaly", "LIVES FULL", "the tape stays here until you need it", 2.5)
		end
	end)
	-- two bottles on the shelf; each comes back a few minutes after someone drinks it
	local function stock(i)
		local bottleCf = origin * CFrame.new(-15, 3.2 + i * 2.6, 12 + i * 2) * A(0, 90, 0)
		local bottle = Kit.bottle(bottleCf, m)
		local body = bottle:FindFirstChildWhichIsA("BasePart")
		local used = false
		local p = prompt(body, "Drink", "Almond Water", 0.4, 7)
		p.Triggered:Connect(function(player)
			if used or not living(player) then
				return
			end
			used = true
			bottle:Destroy()
			events.SanityDelta:Fire(18)
			events.Objective:Fire("water", player)
			task.delay(240, function()
				stock(i) -- restocked, somehow
			end)
		end)
	end
	stock(0)
	stock(1)
	-- the main breaker, on the wall across from the shelves
	info.breaker = breakerPanel(m, origin * CFrame.new(17, 0, -6) * A(0, 90, 0), 18)
	loopSound(board, "AirHum", 0.5, 1, 70)
	info.objective = "maintenance"
	info.maxTime = 200
	return info, { plate = "MAINTENANCE", object = "Maintenance", color = Color3.fromRGB(88, 94, 90), material = Enum.Material.Metal, locked = true }
end

-- The Room That Remembers: an ordinary office with one thing wrong, and the wrong thing depends
-- on what has happened this run. It only keeps a few temporary flags, and they reset with the tape.
function BUILDERS.Remembers(ctx, index)
	local origin = originFor(index)
	local _, info = room(ctx, "Remembers", origin, Vector3.new(30, 14, 32), { lights = 15, lightBrightness = 1.05 })
	info.model.Name = "Remembers"
	roomDoor(ctx, info)
	local m = info.model
	local rng = Random.new(ctx.seed + 11)
	local _, top = Kit.desk(origin * CFrame.new(1, 0, 13.6), m)
	Kit.papers(top * CFrame.new(-1.6, 0, 0), m, 3, 0.6, rng)
	Kit.phone(top * CFrame.new(2, 0, -0.1) * A(0, 200, 0), m)
	Kit.filingCabinet(origin * CFrame.new(-12, 0, 14.4), m, true)
	Kit.plainChair(origin * CFrame.new(-11, 0, -4) * A(0, 120, 0), m, true)
	local chairSpot = origin * CFrame.new(1, 0, 9.8) * A(0, 180, 0)
	local upright = Kit.chair(chairSpot, m, false)
	local fallen = Kit.chair(chairSpot * CFrame.new(1.4, 0, 1.6) * A(0, 40, 0), m, true)
	fallen.Parent = nil
	local _, gui = Kit.decalCarrier(m, origin * CFrame.new(0, 7.4, 15.94), Vector2.new(16, 5))
	local note = Kit.text(gui, "", MARKER, Color3.fromRGB(58, 40, 30), 0.12)

	local memory = { caught = 0, sector = nil, blackouts = 0, lastAction = nil }
	events.Objective.Event:Connect(function(kind)
		if kind == "phone" or kind == "hide" then memory.lastAction = kind end
	end)
	events.Discovered.Event:Connect(function(_, id)
		if Lore.Entries[id] and Lore.Entries[id].kind == "NOTE" then memory.lastAction = "note" end
	end)
	events.PlayerDied.Event:Connect(function(player)
		memory.caught += 1
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root.Position.Y < 100 then
			memory.sector = Lore.sector(root.Position)
		end
	end)
	level0:GetAttributeChangedSignal("BlackoutStart"):Connect(function()
		if level0:GetAttribute("BlackoutStart") then
			memory.blackouts += 1
		end
	end)
	events.LevelRestart.Event:Connect(function()
		memory.caught, memory.sector, memory.blackouts, memory.lastAction = 0, nil, 0, nil
	end)
	info.beforeEnter = function()
		local fell = memory.sector ~= nil
		upright.Parent = if fell then nil else m
		fallen.Parent = if fell then m else nil
		if fell then
			note.Text = "someone went down in " .. memory.sector .. ".\nthe chair fell over.\nnobody came to pick it up."
		elseif memory.lastAction then
			local lines = {phone = "someone picked up. the receiver is still warm.", hide = "the locker clicked twice. we kept your chair.", note = "there was writing here. someone already read it."}
			note.Text = lines[memory.lastAction]
		elseif memory.blackouts >= 2 then
			note.Text = "the lights went out " .. memory.blackouts .. " times.\nyou were here for all of them.\nwe counted."
		else
			note.Text = "you came in through the door in " .. tostring(info.sector) .. ".\nyou always do."
		end
	end
	info.maxTime = 150
	return info, { plate = "3", object = "Office" }
end

function BUILDERS.Room0(ctx, index)
	local origin = originFor(index)
	local _, info = room(ctx, "Room0", origin, Vector3.new(16, 11, 18), { lights = 1000 })
	roomDoor(ctx, info)
	local m = info.model
	Kit.mattress(origin * CFrame.new(-3.5, 0, 4) * A(0, 0, 0), m, Random.new(ctx.seed))
	Kit.lantern(origin * CFrame.new(3.5, 0, 6), m)
	local _, top = Kit.desk(origin * CFrame.new(5.9, 0, -3) * A(0, 90, 0), m)
	local terminal, screen = Kit.terminal(top * CFrame.new(1.2, 0, -0.2), m)
	table.insert(ctx.terminals, { model = terminal, screen = screen })
	local _, gui = Kit.decalCarrier(m, origin * CFrame.new(0, 6, 8.95), Vector2.new(9, 2))
	Kit.text(gui, "YOU KEPT THE KEY", MARKER, Color3.fromRGB(40, 36, 34), 0.1)
	ctx.annexSpots.Room0 = origin * CFrame.new(-3, 0.85, 3)
	info.reserve = "c3"
	return info, { plate = "0", object = "Door", locked = true }
end

----------------------------------------------------------------------
-- Run
----------------------------------------------------------------------

-- how many people are inside a room right now (a room never rearranges around someone)
local function occupants(info)
	local count = 0
	for _, record in inside do
		if record.room == info then
			count += 1
		end
	end
	return count
end

ServiceRooms.install({
	BUILDERS = BUILDERS, ROOM_NAMES = ROOM_NAMES, room = room, door = door, prompt = prompt,
	roomDoor = roomDoor, portalDoor = portalDoor, living = living, playSound = playSound,
	loopSound = loopSound, teleport = teleport, enter = enter, leave = leave, occupants = occupants,
	texture = texture,
})

local CHANCES = {
	{ name = "LongHall", chance = 0.6 },
	{ name = "LoopHall", chance = 1 }, -- the looping corridor is always in the level
	{ name = "Cathedral", chance = 0.4 },
	{ name = "RedRoom", chance = 0.35 },
	{ name = "Shifting", chance = 0.4 },
	{ name = "UpsideDown", chance = 0.2 },
	{ name = "PoolRoom", chance = 0.12 },
	{ name = "Remembers", chance = 0.5 },
}

function Anomalies.run(ctx)
	local rng = ctx.rng
	ctx.annexSpots = {}
	ctx.lastRoom = function(player)
		return lastRoomLeft[player]
	end
	local chosen = {}
	for _, c in CHANCES do
		if level0:GetAttribute("ForceAllAnomalies") or rng:NextNumber() < c.chance then
			table.insert(chosen, c.name)
		end
	end
	while #chosen < 2 do
		local pick = CHANCES[rng:NextInteger(1, 3)].name
		if not table.find(chosen, pick) then
			table.insert(chosen, pick)
		end
	end
	table.insert(chosen, 1, "Maintenance")
	if level0:GetAttribute("ForceAllAnomalies") or rng:NextNumber() < 0.5 then
		table.insert(chosen, "Room0")
	end
	-- the ordinary rooms come last, so they never take a wall from Maintenance or Room 0
	local isService = {}
	for _, name in ServiceRooms.pick(rng, level0:GetAttribute("ForceAllAnomalies")) do
		table.insert(chosen, name)
		isService[name] = true
	end

	local built = {}
	for index, name in chosen do
		local ok, info, doorOpts = pcall(BUILDERS[name], ctx, index)
		if ok and info then
			local portal = portalDoor(ctx, info, doorOpts)
			if portal then
				table.insert(built, { name = name, info = info })
				if info.afterPortal then
					info.afterPortal(portal)
				end
				if info.reserve then
					ctx.reservedEntries[info.reserve] = true
				end
				if name == "Maintenance" then
					ctx.sectors.MSECTOR = info.sector
					ctx.maintenance = { info = info, portal = portal }
				elseif name == "Room0" then
					ctx.room0 = { info = info, portal = portal }
				end
			else
				if info.companion then
					info.companion:Destroy()
				end
				info.model:Destroy()
				ServiceRooms.rooms[name] = nil
			end
		elseif not ok then
			warn("[Anomalies] " .. name .. ": " .. tostring(info))
		end
		task.wait()
	end

	-- rooms behind doors that only turn up during blackouts (ServiceRooms)
	ServiceRooms.buildSecrets(ctx)

	-- The level can't be finished without the main breaker. If the maintenance room couldn't be
	-- built (no free wall for its door), bolt an emergency breaker to a wall out in the level; if
	-- even that has no room, Level0World turns the exit power on from the start (AutoPower).
	if not ctx.maintenance then
		local base = Placement.wallSpot({ width = 5, depth = 0.8, height = 9, front = 8, clear = 16 })
		if base then
			breakerPanel(ctx.props, base * CFrame.new(0, 0, 0.4), 9)
			ctx.sectors.MSECTOR = Lore.sector(base.Position)
			ctx.breakerInLevel = (base * CFrame.new(0, 3, -5)).Position
			Placement.reserve(base.Position, 14)
			warn("[Anomalies] No maintenance room in this world; emergency breaker placed in sector " .. ctx.sectors.MSECTOR)
		else
			ctx.noBreaker = true
			warn("[Anomalies] No maintenance room and no wall for an emergency breaker; the exits will start powered")
		end
	end

	-- a hint for the terminals: one of the anomalies, by sector
	local rare = {}
	for _, b in built do
		if b.name ~= "Maintenance" and b.name ~= "Room0" and not isService[b.name] then
			table.insert(rare, b)
		end
	end
	if #rare > 0 then
		ctx.sectors.RSECTOR = rare[rng:NextInteger(1, #rare)].info.sector
	end

	-- the maintenance board lists every anomaly in this server
	if ctx.maintenance then
		local lines = { "ANOMALIES REPORTED", "" }
		local labels = { LongHall = "STORAGE CLOSET (too deep)", LoopHall = "CORRIDOR B-1 (repeats)", Cathedral = "TALL DOOR (no ceiling)", RedRoom = "RED ROOM", Shifting = "ROOM 117 (changes)", UpsideDown = "OFFICE (inverted)", PoolRoom = "POOL", Room0 = "ROOM 0 (needs key)", Remembers = "OFFICE 3 (you have been here)" }
		for _, b in built do
			if labels[b.name] then
				table.insert(lines, string.format("%s  -  sector %s", labels[b.name], b.info.sector))
			end
		end
		table.insert(lines, "")
		-- the exit lines only appear once the exit circuit has power (Level0Director's ExitState).
		-- This board rules out one wrong door; a terminal rules out the other.
		local function refreshBoard()
			local text = table.clone(lines)
			local state = level0:GetAttribute("ExitState")
			local clues = nil
			if state ~= nil and state ~= "SEALED" and events:FindFirstChild("ExitClues") then
				local ok, result = pcall(function()
					return events.ExitClues:Invoke()
				end)
				clues = if ok then result else nil
			end
			if clues then
				table.insert(text, "EXIT RELEASES")
				for _, sector in clues.sectors do
					table.insert(text, sector .. (if sector == clues.boardFault then "  -  INSPECTION FAILED" else "  -  ?"))
				end
			else
				table.insert(text, "EXIT RELEASES  -  NO POWER")
			end
			ctx.maintenance.info.board.Text = table.concat(text, "\n")
		end
		level0:GetAttributeChangedSignal("ExitState"):Connect(refreshBoard)
		refreshBoard()

		-- the keypad
		local portal = ctx.maintenance.portal
		local keypadBox = part(portal.model, Vector3.new(0.9, 1.3, 0.3), portal.leaf.CFrame * CFrame.new(3.3, 0.2, -0.05), Color3.fromRGB(36, 38, 36), Enum.Material.Metal)
		local led = part(portal.model, Vector3.new(0.18, 0.18, 0.05), keypadBox.CFrame * CFrame.new(0, 0.45, -0.17), Color3.fromRGB(255, 40, 30), Enum.Material.Neon, { name = "Led" })
		CollectionService:AddTag(portal.model, "Level0Keypad")
		local keyPrompt = prompt(keypadBox, "Enter code", "Keypad", 0, 6, "KeypadPrompt")
		local open = prompt(portal.leaf, "Open", "Maintenance", 0.35, 7, "DoorPrompt")
		open.Enabled = false
		open.Triggered:Connect(function(player)
			enter(player, portal)
		end)
		local attempts = {}
		local function setLocked(locked)
			portal.model:SetAttribute("Unlocked", not locked)
			led.Color = if locked then Color3.fromRGB(255, 40, 30) else Color3.fromRGB(60, 255, 90)
			keyPrompt.Enabled = locked
			open.Enabled = not locked
		end
		ctx.maintenance.unlock = function()
			setLocked(false)
		end
		-- A rewound tape locks the room again and changes the code. Terminals, the phone line and
		-- the memos all read ctx.vars.CODE when they are used, so every source changes together.
		events.LevelRestart.Event:Connect(function()
			table.clear(attempts)
			if ctx.newCode then
				ctx.vars.CODE = ctx.newCode()
			end
			if ctx.codeChanged then
				ctx.codeChanged()
			end
			if not ctx.keypadBypass then
				setLocked(true)
			end
		end)
		remotes.Keypad.OnServerEvent:Connect(function(player, model, code)
			if model ~= portal.model or typeof(code) ~= "string" or #code ~= 4 then
				return
			end
			local _, root = living(player)
			if not root or (root.Position - keypadBox.Position).Magnitude > 12 then
				return
			end
			local now = os.clock()
			local a = attempts[player] or { n = 0, t = now }
			if now - a.t > 30 then
				a = { n = 0, t = now }
			end
			a.n += 1
			attempts[player] = a
			if a.n > 8 then
				remotes.Notice:FireClient(player, "Keypad", "KEYPAD LOCKED", "too many tries. wait.", 2)
				return
			end
			if code == ctx.vars.CODE then
				portal.model:SetAttribute("Unlocked", true)
				led.Color = Color3.fromRGB(60, 255, 90)
				keyPrompt.Enabled = false
				open.Enabled = true
				playSound(keypadBox, "LightSwitch", 0.8, 1.4)
				remotes.Notice:FireClient(player, "Keypad", "ACCESS GRANTED", "the maintenance door unlocks", 2.5)
			else
				playSound(keypadBox, "Buzz", 0.5, 1.6)
				remotes.Notice:FireClient(player, "Keypad", "ACCESS DENIED", nil, 1.5)
			end
		end)
	end

	-- Room 0: only opens for whoever has found the brass key this run
	if ctx.room0 then
		local portal = ctx.room0.portal
		local p = prompt(portal.leaf, "Open", "Door 0", 0.35, 7, "DoorPrompt")
		p.Triggered:Connect(function(player)
			local ok, has = pcall(function()
				return events.HasFound:Invoke(player, "o4")
			end)
			if ok and has then
				enter(player, portal)
			else
				playSound(portal.leaf, "Knock", 0.7, 0.8)
				remotes.Notice:FireClient(player, "Anomaly", "LOCKED", "an old brass keyhole. warm air comes through it.", 2.5)
			end
		end)
	end

	-- decoy doors: locked; sometimes something knocks back
	local decoys = 0
	for _ = 1, rng:NextInteger(3, 5) do
		local base = Placement.wallSpot({ width = 6, depth = 0.8, height = 10, front = 9, clear = 14 })
		if base then
			local face = base * CFrame.new(0, 0, 0.4)
			local model, leaf = door(ctx.props, face, { name = "LockedDoor", color = Color3.fromRGB(128 + rng:NextInteger(-12, 12), 100, 70), plate = if rng:NextNumber() < 0.4 then tostring(rng:NextInteger(100, 199)) else nil })
			local p = prompt(leaf, "Open", "Door", 0.35, 7)
			p.Triggered:Connect(function(player)
				if rng:NextNumber() < 0.3 then
					task.delay(0.8, function()
						for _ = 1, 3 do
							playSound(leaf, "Knock", 0.9, rng:NextNumber(0.75, 0.9))
							task.wait(0.45)
						end
					end)
					remotes.Notice:FireClient(player, "Anomaly", "LOCKED", "something on the other side heard that", 2)
				else
					playSound(leaf, "Knock", 0.4, 1.3)
					remotes.Notice:FireClient(player, "Anomaly", "LOCKED", "it won't open", 1.5)
				end
			end)
			Placement.reserve(base.Position, 14)
			decoys += 1
		end
	end

	-- collectibles that live in the rooms
	ctx.placeInRooms = function(Interactables)
		local map = { LongHall = "p1", Cathedral = "o4", PoolRoom = "p3", UpsideDown = "o5", Maintenance = "r5", Room0 = "c3" }
		for roomName, id in map do
			local cf = ctx.annexSpots[roomName]
			if cf then
				Interactables.placeCollectible(ctx, id, cf)
			end
		end
		ServiceRooms.placeDocuments(ctx, Interactables)
	end
	return #built, decoys
end

return Anomalies
