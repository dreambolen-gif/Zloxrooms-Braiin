-- V18: the dream / mini-dimension fragments, built far outside the store (x = 3000).
--   Dim_FakeLevel0   yellow rooms, damp carpet, the hum (ref: Level 0 / the lobby's framing)
--   Dim_Poolrooms    white tile, still water, silence (ref 03)
--   Dim_GridHall     a monumental grid hall built for something with long arms (ref 02)
--   Dim_Level4       an office that wants you to take a number (ref 01)
-- Each has a DreamSpawn part and one or more DreamExit parts (Level1Director handles both).
-- Run: require(ServerStorage.Level1Tools.BuildDimensions:Clone())(workspace.Level1)
local ServerStorage = game:GetService("ServerStorage")
local Kit = require(ServerStorage.Level1Tools.BuildKit:Clone())

local X0 = 3000

local function spawnPart(m, name, cf)
	return Kit.part(m, "DreamSpawn", Vector3.new(4, 0.2, 4), cf * CFrame.Angles(0, math.pi, 0), Color3.new(), nil, { transparency = 1, collide = false, query = false, touch = false, attrs = { DreamSpawn = name } })
end
local function exitPart(m, cf, size, label, color)
	local p = Kit.part(m, "DreamExit", size, cf, color or Color3.fromRGB(255, 250, 235), Enum.Material.Neon, { collide = false, attrs = { DreamExit = true } })
	Kit.prompt(p, label or "Wake up", "", 0.8, 9)
	local l = Instance.new("PointLight")
	l.Range = 20
	l.Brightness = 2
	l.Color = p.Color
	l.Parent = p
	return p
end

----------------------------------------------------------------------
local function fakeLevel0(root)
	local m = Kit.model(root, "Dim_FakeLevel0")
	m:SetAttribute("Dimension", "FakeLevel0")
	m:SetAttribute("Title", "???")
	m:SetAttribute("Ambient", Color3.fromRGB(110, 98, 52))
	m:SetAttribute("FogColor", Color3.fromRGB(120, 108, 60))
	m:SetAttribute("FogEnd", 120)
	m:SetAttribute("Tint", Color3.fromRGB(255, 240, 190))
	local O = Vector3.new(X0, Kit.F, 0)
	local S, H = 132, 10
	local WALL = Color3.fromRGB(196, 176, 92)
	local rng = Random.new(1)
	Kit.box(m, "Carpet", O + Vector3.new(-S / 2, -1, -S / 2), O + Vector3.new(S / 2, 0, S / 2), Color3.fromRGB(150, 128, 68), Enum.Material.Carpet)
	Kit.box(m, "Ceiling", O + Vector3.new(-S / 2, H, -S / 2), O + Vector3.new(S / 2, H + 0.6, S / 2), Color3.fromRGB(214, 204, 160), Enum.Material.SmoothPlastic, { variant = "Kostco V15 Perforated Panel" })
	for _, w in { { -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 } } do
		local c = O + Vector3.new(w[1] * S / 2, H / 2, w[2] * S / 2)
		Kit.part(m, "OuterWall", if w[1] ~= 0 then Vector3.new(1, H, S) else Vector3.new(S, H, 1), CFrame.new(c), WALL, Enum.Material.Fabric)
	end
	-- the maze: 12-stud cells, random wall stubs, never fully closed
	local cell = 12
	for gx = -5, 5 do
		for gz = -5, 5 do
			local c = O + Vector3.new(gx * cell, 0, gz * cell)
			local r = rng:NextNumber()
			if r < 0.42 then
				local len = rng:NextInteger(6, 12)
				Kit.part(m, "Wall", Vector3.new(len, H, 1), CFrame.new(c + Vector3.new(0, H / 2, cell / 2)), WALL, Enum.Material.Fabric)
			elseif r < 0.8 then
				local len = rng:NextInteger(6, 12)
				Kit.part(m, "Wall", Vector3.new(1, H, len), CFrame.new(c + Vector3.new(cell / 2, H / 2, 0)), WALL, Enum.Material.Fabric)
			end
			if r > 0.93 then
				Kit.part(m, "Pillar", Vector3.new(3, H, 3), CFrame.new(c + Vector3.new(0, H / 2, 0)), WALL, Enum.Material.Fabric)
			end
			-- light panels (one in three is dead)
			if (gx + gz) % 2 == 0 then
				local dead = rng:NextNumber() < 0.3
				local p = Kit.part(m, "LightPanel", Vector3.new(4, 0.2, 2), CFrame.new(c + Vector3.new(0, H - 0.1, 0)), if dead then Color3.fromRGB(120, 116, 100) else Color3.fromRGB(255, 250, 220), if dead then Enum.Material.SmoothPlastic else Enum.Material.Neon, { collide = false, shadow = false, attrs = { DimLight = true } })
				if not dead and (gx % 2 == 0) then
					local l = Instance.new("PointLight")
					l.Range = 22
					l.Brightness = 0.9
					l.Color = Color3.fromRGB(255, 240, 180)
					l.Parent = p
				end
			end
		end
	end
	-- wet patches
	for i = 1, 10 do
		local p = O + Vector3.new(rng:NextNumber(-60, 60), 0.02, rng:NextNumber(-60, 60))
		Kit.part(m, "DampPatch", Vector3.new(rng:NextNumber(4, 10), 0.05, rng:NextNumber(4, 10)), CFrame.new(p), Color3.fromRGB(110, 92, 46), Enum.Material.Carpet, { collide = false, query = false })
	end
	-- out of place: a Kostco cart, a receipt, a member card on the carpet
	Kit.box(m, "KostcoCart", O + Vector3.new(20, 0, 30), O + Vector3.new(23, 3.6, 35), Color3.fromRGB(170, 172, 176), Enum.Material.DiamondPlate, { transparency = 0.2 })
	Kit.doc(m, "WaitingRoomMemo", CFrame.new(O + Vector3.new(22, 3.7, 32)) * CFrame.Angles(0, 0.4, 0), "paper", "Catalogue card")
	spawnPart(m, "FakeLevel0", CFrame.new(O + Vector3.new(-56, 0.2, -56)))
	-- the way out: a Kostco EXIT door, in the far corner, that shouldn't be here
	local door = exitPart(m, CFrame.new(O + Vector3.new(S / 2 - 0.8, 4.5, S / 2 - 8)), Vector3.new(0.4, 9, 6), "Go through", Color3.fromRGB(255, 244, 230))
	Kit.sign(m, "ExitSign", Vector3.new(4, 1, 0.2), CFrame.lookAt(O + Vector3.new(S / 2 - 1, 9.4, S / 2 - 8), O + Vector3.new(0, 9.4, S / 2 - 8)), "KOSTCO  EXIT", Color3.fromRGB(30, 140, 60), Color3.new(1, 1, 1))
	door:SetAttribute("ReturnHint", "the hum follows you back")
	return m
end

----------------------------------------------------------------------
local function poolrooms(root)
	local m = Kit.model(root, "Dim_Poolrooms")
	m:SetAttribute("Dimension", "Poolrooms")
	m:SetAttribute("Title", "")
	m:SetAttribute("Ambient", Color3.fromRGB(150, 170, 176))
	m:SetAttribute("FogColor", Color3.fromRGB(210, 230, 236))
	m:SetAttribute("FogEnd", 260)
	m:SetAttribute("Tint", Color3.fromRGB(230, 246, 255))
	local O = Vector3.new(X0, Kit.F, 400)
	local TILE = Color3.fromRGB(236, 242, 242)
	local W, L, H = 70, 140, 22
	local function tile(name, a, b)
		return Kit.box(m, name, a, b, TILE, Enum.Material.Marble, { variant = "Kostco V17 Pale Ceramic" })
	end
	-- floor with two sunken pools
	tile("Floor_A", O + Vector3.new(-W / 2, -1, -L / 2), O + Vector3.new(W / 2, 0, -20))
	tile("Floor_B", O + Vector3.new(-W / 2, -1, 10), O + Vector3.new(W / 2, 0, 30))
	tile("Floor_C", O + Vector3.new(-W / 2, -1, 60), O + Vector3.new(W / 2, 0, L / 2))
	tile("Floor_A_side", O + Vector3.new(-W / 2, -1, -20), O + Vector3.new(-W / 2 + 8, 0, 10))
	tile("Floor_B_side", O + Vector3.new(W / 2 - 8, -1, 30), O + Vector3.new(W / 2, 0, 60))
	for i, pool in { { -W / 2 + 8, W / 2, -20, 10 }, { -W / 2, W / 2 - 8, 30, 60 } } do
		tile("PoolBed", O + Vector3.new(pool[1], -5, pool[3]), O + Vector3.new(pool[2], -4, pool[4]))
		Kit.box(m, "Water", O + Vector3.new(pool[1], -4, pool[3]), O + Vector3.new(pool[2], -0.4, pool[4]), Color3.fromRGB(120, 196, 214), Enum.Material.Glass, { collide = false, query = false, transparency = 0.45, reflectance = 0.15, attrs = { DimWater = true } })
		-- steps back up
		for s = 0, 2 do
			tile("Step", O + Vector3.new(pool[1] + 2, -4 + s * 1.2, pool[4] - 3 - s * 2), O + Vector3.new(pool[1] + 8, -4 + (s + 1) * 1.2, pool[4] - 1 - s * 2))
		end
	end
	tile("WallL", O + Vector3.new(-W / 2 - 1, -5, -L / 2), O + Vector3.new(-W / 2, H, L / 2))
	tile("WallR", O + Vector3.new(W / 2, -5, -L / 2), O + Vector3.new(W / 2 + 1, H, L / 2))
	tile("WallBack", O + Vector3.new(-W / 2, -5, -L / 2 - 1), O + Vector3.new(W / 2, H, -L / 2))
	tile("WallEnd", O + Vector3.new(-W / 2, -5, L / 2), O + Vector3.new(W / 2, H, L / 2 + 1))
	tile("Ceiling", O + Vector3.new(-W / 2, H, -L / 2), O + Vector3.new(W / 2, H + 1, L / 2))
	-- arches
	for z = -50, 50, 25 do
		for _, x in { -W / 2 + 4, W / 2 - 4 } do
			tile("Pillar", O + Vector3.new(x - 2, 0, z - 2), O + Vector3.new(x + 2, H, z + 2))
		end
		tile("Beam", O + Vector3.new(-W / 2, H - 3, z - 2), O + Vector3.new(W / 2, H, z + 2))
	end
	-- skylights
	for z = -60, 60, 30 do
		local p = Kit.part(m, "Skylight", Vector3.new(30, 0.3, 10), CFrame.new(O + Vector3.new(0, H - 0.2, z)), Color3.fromRGB(255, 255, 250), Enum.Material.Neon, { collide = false, shadow = false })
		local l = Instance.new("SurfaceLight")
		l.Face = Enum.NormalId.Bottom
		l.Range = 30
		l.Brightness = 1.4
		l.Angle = 110
		l.Parent = p
	end
	local tileFind = Kit.part(m, "RareFind_PoolTile", Vector3.new(1, 0.15, 1), CFrame.new(O + Vector3.new(10, -3.9, 45)), TILE, Enum.Material.Marble, { collide = false, attrs = { L1RareFind = "PoolroomsTile" } })
	local pr = Kit.prompt(tileFind, "Pick up", "A loose tile", 0.3, 8)
	pr:SetAttribute("MarketAction", "RareFind")
	pr:SetAttribute("FindId", "PoolroomsTile")
	spawnPart(m, "Poolrooms", CFrame.new(O + Vector3.new(0, 0.2, -L / 2 + 8)))
	exitPart(m, CFrame.new(O + Vector3.new(0, 6, L / 2 - 0.6)), Vector3.new(8, 12, 0.4), "Step into the light")
	return m
end

----------------------------------------------------------------------
local function gridHall(root)
	local m = Kit.model(root, "Dim_GridHall")
	m:SetAttribute("Dimension", "GridHall")
	m:SetAttribute("Title", "")
	m:SetAttribute("Ambient", Color3.fromRGB(70, 70, 76))
	m:SetAttribute("FogColor", Color3.fromRGB(60, 60, 66))
	m:SetAttribute("FogEnd", 340)
	m:SetAttribute("Tint", Color3.fromRGB(220, 220, 230))
	local O = Vector3.new(X0, Kit.F, 800)
	local W, L, H = 72, 232, 120
	local PALE, LINE = Color3.fromRGB(206, 206, 200), Color3.fromRGB(70, 70, 74)
	Kit.box(m, "Floor", O + Vector3.new(-W / 2, -1, -L / 2), O + Vector3.new(W / 2, 0, L / 2), PALE, Enum.Material.SmoothPlastic)
	Kit.box(m, "WallL", O + Vector3.new(-W / 2 - 2, 0, -L / 2), O + Vector3.new(-W / 2, H, L / 2), PALE, Enum.Material.SmoothPlastic)
	Kit.box(m, "WallR", O + Vector3.new(W / 2, 0, -L / 2), O + Vector3.new(W / 2 + 2, H, L / 2), PALE, Enum.Material.SmoothPlastic)
	Kit.box(m, "WallBack", O + Vector3.new(-W / 2, 0, -L / 2 - 2), O + Vector3.new(W / 2, H, -L / 2), PALE, Enum.Material.SmoothPlastic)
	Kit.box(m, "WallEnd", O + Vector3.new(-W / 2, 0, L / 2), O + Vector3.new(W / 2, H, L / 2 + 2), PALE, Enum.Material.SmoothPlastic)
	Kit.box(m, "Ceiling", O + Vector3.new(-W / 2, H, -L / 2), O + Vector3.new(W / 2, H + 2, L / 2), PALE, Enum.Material.SmoothPlastic)
	local lines = Kit.model(m, "Grid")
	local G = 8
	local o = { collide = false, query = false, touch = false, shadow = false }
	for z = -L / 2, L / 2, G do
		Kit.part(lines, "Line", Vector3.new(W, 0.06, 0.18), CFrame.new(O + Vector3.new(0, 0.03, z)), LINE, Enum.Material.SmoothPlastic, o)
		Kit.part(lines, "Line", Vector3.new(0.06, H, 0.18), CFrame.new(O + Vector3.new(-W / 2 + 0.03, H / 2, z)), LINE, Enum.Material.SmoothPlastic, o)
		Kit.part(lines, "Line", Vector3.new(0.06, H, 0.18), CFrame.new(O + Vector3.new(W / 2 - 0.03, H / 2, z)), LINE, Enum.Material.SmoothPlastic, o)
	end
	for x = -W / 2, W / 2, G do
		Kit.part(lines, "Line", Vector3.new(0.18, 0.06, L), CFrame.new(O + Vector3.new(x, 0.03, 0)), LINE, Enum.Material.SmoothPlastic, o)
	end
	for y = G, H, G * 2 do
		Kit.part(lines, "Line", Vector3.new(0.06, 0.18, L), CFrame.new(O + Vector3.new(-W / 2 + 0.03, y, 0)), LINE, Enum.Material.SmoothPlastic, o)
		Kit.part(lines, "Line", Vector3.new(0.06, 0.18, L), CFrame.new(O + Vector3.new(W / 2 - 0.03, y, 0)), LINE, Enum.Material.SmoothPlastic, o)
	end
	-- monumental piers, much too big for people
	for z = -80, 80, 40 do
		for _, x in { -W / 2 + 10, W / 2 - 10 } do
			Kit.box(m, "Pier", O + Vector3.new(x - 5, 0, z - 5), O + Vector3.new(x + 5, H, z + 5), PALE:Lerp(LINE, 0.12), Enum.Material.SmoothPlastic)
		end
	end
	-- high windows of light
	for z = -90, 90, 45 do
		local p = Kit.part(m, "HighWindow", Vector3.new(0.4, 30, 10), CFrame.new(O + Vector3.new(W / 2 - 0.3, H - 30, z)), Color3.fromRGB(255, 252, 240), Enum.Material.Neon, { collide = false, shadow = false })
		local l = Instance.new("SurfaceLight")
		l.Face = Enum.NormalId.Left
		l.Range = 60
		l.Angle = 70
		l.Brightness = 1.2
		l.Parent = p
	end
	-- at the far end, something tall stands perfectly still. It is the right scale for this hall.
	local fig = Kit.model(m, "TallFigure")
	fig:SetAttribute("FinalFormEcho", true)
	local base = O + Vector3.new(0, 0, L / 2 - 30)
	local BLACK = Color3.fromRGB(8, 8, 10)
	local oo = { collide = false, query = false }
	Kit.part(fig, "LegL", Vector3.new(1.2, 26, 1.2), CFrame.new(base + Vector3.new(-1.6, 13, 0)) * CFrame.Angles(0, 0, 0.05), BLACK, Enum.Material.SmoothPlastic, oo)
	Kit.part(fig, "LegR", Vector3.new(1.2, 26, 1.2), CFrame.new(base + Vector3.new(1.6, 13, 0)) * CFrame.Angles(0, 0, -0.05), BLACK, Enum.Material.SmoothPlastic, oo)
	Kit.part(fig, "Torso", Vector3.new(4, 14, 2), CFrame.new(base + Vector3.new(0, 32, 0)), BLACK, Enum.Material.SmoothPlastic, oo)
	Kit.part(fig, "Neck", Vector3.new(1, 6, 1), CFrame.new(base + Vector3.new(0.8, 41, -0.6)) * CFrame.Angles(-0.4, 0, -0.3), BLACK, Enum.Material.SmoothPlastic, oo)
	Kit.part(fig, "Head", Vector3.new(4, 5.2, 4), CFrame.new(base + Vector3.new(2.2, 44, -2)), BLACK, Enum.Material.SmoothPlastic, { collide = false, query = false, shape = Enum.PartType.Ball })
	for _, s in { -1, 1 } do
		Kit.part(fig, "Arm", Vector3.new(0.9, 30, 0.9), CFrame.new(base + Vector3.new(s * 3.4, 24, 0)) * CFrame.Angles(0, 0, s * 0.08), BLACK, Enum.Material.SmoothPlastic, oo)
		for f = -1, 1 do
			Kit.part(fig, "Finger", Vector3.new(0.3, 7, 0.3), CFrame.new(base + Vector3.new(s * 4.6 + f * 0.4, 6.5, f * 0.4)) * CFrame.Angles(f * 0.15, 0, s * 0.12), BLACK, Enum.Material.SmoothPlastic, oo)
		end
	end
	Kit.part(fig, "Grin", Vector3.new(2.4, 0.35, 0.1), CFrame.new(base + Vector3.new(2.2, 43.2, -4.02)), Color3.fromRGB(255, 255, 255), Enum.Material.Neon, oo)
	Kit.doc(m, "GridHallNote", CFrame.new(O + Vector3.new(-6, 0.05, -40)) * CFrame.Angles(0, 0.7, 0), "paper", "Field note")
	spawnPart(m, "GridHall", CFrame.new(O + Vector3.new(0, 0.2, -L / 2 + 10)))
	-- the way back is behind you: a doorway of light where you came in
	exitPart(m, CFrame.new(O + Vector3.new(0, 6, -L / 2 + 0.6)), Vector3.new(6, 12, 0.4), "Go back")
	return m
end

----------------------------------------------------------------------
local function level4(root)
	local m = Kit.model(root, "Dim_Level4")
	m:SetAttribute("Dimension", "Level4")
	m:SetAttribute("Title", "LEVEL 4")
	m:SetAttribute("Ambient", Color3.fromRGB(120, 118, 112))
	m:SetAttribute("FogColor", Color3.fromRGB(140, 138, 130))
	m:SetAttribute("FogEnd", 200)
	m:SetAttribute("Tint", Color3.fromRGB(240, 240, 232))
	local O = Vector3.new(X0, Kit.F, 1200)
	local W, L, H = 80, 64, 10
	local rng = Random.new(4)
	Kit.box(m, "Carpet", O + Vector3.new(-W / 2, -1, -L / 2), O + Vector3.new(W / 2, 0, L / 2), Color3.fromRGB(96, 98, 104), Enum.Material.Carpet)
	Kit.box(m, "Ceiling", O + Vector3.new(-W / 2, H, -L / 2), O + Vector3.new(W / 2, H + 0.5, L / 2), Color3.fromRGB(226, 224, 216), Enum.Material.SmoothPlastic, { variant = "Kostco V15 Perforated Panel" })
	for _, w in { { -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 } } do
		local c = O + Vector3.new(w[1] * W / 2, H / 2, w[2] * L / 2)
		Kit.part(m, "Wall", if w[1] ~= 0 then Vector3.new(1, H, L) else Vector3.new(W, H, 1), CFrame.new(c), Color3.fromRGB(214, 210, 198), Enum.Material.SmoothPlastic)
	end
	for gx = -3, 3 do
		for gz = -2, 2 do
			local c = O + Vector3.new(gx * 10, 0, gz * 11)
			if not (gx == 0 and gz == 0) then
				local cub = Kit.model(m, "Cubicle")
				Kit.box(cub, "Partition", c + Vector3.new(-4, 0, -4), c + Vector3.new(4, 5, -3.7), Color3.fromRGB(150, 150, 160), Enum.Material.Fabric)
				Kit.box(cub, "Partition", c + Vector3.new(-4, 0, -4), c + Vector3.new(-3.7, 5, 3), Color3.fromRGB(150, 150, 160), Enum.Material.Fabric)
				Kit.box(cub, "Desk", c + Vector3.new(-3.6, 2.6, -3.6), c + Vector3.new(3, 2.9, -1.2), Color3.fromRGB(190, 176, 150), Enum.Material.Wood)
				Kit.box(cub, "Monitor", c + Vector3.new(-1, 2.9, -3.2), c + Vector3.new(1, 4.4, -3.0), if rng:NextNumber() < 0.2 then Color3.fromRGB(60, 110, 200) else Color3.fromRGB(20, 22, 26), Enum.Material.Neon)
			end
			if (gx + gz) % 2 == 0 then
				local p = Kit.part(m, "Panel", Vector3.new(4, 0.2, 2), CFrame.new(c + Vector3.new(0, H - 0.1, 0)), Color3.fromRGB(250, 252, 255), Enum.Material.Neon, { collide = false, shadow = false })
				if gz % 2 == 0 then
					local l = Instance.new("PointLight")
					l.Range = 20
					l.Brightness = 0.8
					l.Parent = p
				end
			end
		end
	end
	Kit.sign(m, "Sign", Vector3.new(14, 2, 0.2), CFrame.lookAt(O + Vector3.new(0, 7.6, -L / 2 + 0.7), O + Vector3.new(0, 7.6, 0)), "LEVEL 4 - PLEASE TAKE A NUMBER", Color3.fromRGB(36, 50, 90), Color3.new(1, 1, 1))
	Kit.box(m, "TicketDispenser", O + Vector3.new(-3, 0, -L / 2 + 2), O + Vector3.new(-1.6, 4.2, -L / 2 + 3.2), Color3.fromRGB(200, 40, 40), Enum.Material.SmoothPlastic)
	Kit.box(m, "WaterCooler", O + Vector3.new(W / 2 - 3, 0, 10), O + Vector3.new(W / 2 - 1.4, 4.6, 11.6), Color3.fromRGB(220, 236, 246), Enum.Material.Glass, { transparency = 0.2 })
	Kit.doc(m, "OfficeMemo", CFrame.new(O + Vector3.new(0.5, 2.95, 0.2)) * CFrame.Angles(0, 0.2, 0), "paper", "Internal memo")
	Kit.box(m, "MemoDesk", O + Vector3.new(-2, 0, -1.5), O + Vector3.new(3, 2.9, 1.5), Color3.fromRGB(190, 176, 150), Enum.Material.Wood)
	spawnPart(m, "Level4", CFrame.new(O + Vector3.new(0, 0.2, -L / 2 + 6)))
	-- the elevator back down
	exitPart(m, CFrame.new(O + Vector3.new(0, 4.5, L / 2 - 0.8)), Vector3.new(6, 9, 0.4), "Take the elevator", Color3.fromRGB(230, 220, 190))
	Kit.sign(m, "Elevator", Vector3.new(5, 1, 0.2), CFrame.lookAt(O + Vector3.new(0, 9.4, L / 2 - 0.9), O + Vector3.new(0, 9.4, 0)), "DOWN - KOSTCO", Color3.fromRGB(30, 30, 30), Color3.fromRGB(255, 180, 60))
	return m
end

return function(root)
	local old = root:FindFirstChild("Dimensions")
	if old then old:Destroy() end
	local f = Kit.folder(root, "Dimensions")
	fakeLevel0(f)
	task.wait()
	poolrooms(f)
	task.wait()
	gridHall(f)
	task.wait()
	level4(f)
	return f
end
