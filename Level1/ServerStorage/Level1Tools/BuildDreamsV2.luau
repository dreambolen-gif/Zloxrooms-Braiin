-- V18.1: the other three dream spaces, rebuilt to their references.
--   Dim_GridHall   (ref 02) a canyon of deep square tiled coffers, sunlit from above, a red room at the end
--   Dim_Level4     (ref 01) an empty open-plan office: grey carpet, drop ceiling with vents, bright windows
--   Dim_FakeLevel0 the yellow rooms: wallpaper, damp carpet, a tiled drop ceiling, buzzing panels
-- Each has a DreamSpawn (facing in) and a DreamExit; lighting comes from attributes (Level1Client).
-- Run: require(ServerStorage.Level1Tools.BuildDreamsV2:Clone())(workspace.Level1.Dimensions)
local ServerStorage = game:GetService("ServerStorage")
local Kit = require(ServerStorage.Level1Tools.BuildKit:Clone())

local X0 = 3000

local function setLighting(m, t)
	for k, v in t do
		m:SetAttribute(k, v)
	end
end
local function spawnAt(m, name, pos)
	return Kit.part(m, "DreamSpawn", Vector3.new(4, 0.2, 4), CFrame.new(pos) * CFrame.Angles(0, math.pi, 0), Color3.new(), nil, { transparency = 1, collide = false, query = false, touch = false, attrs = { DreamSpawn = name } })
end
local function exitAt(m, cf, size, label, color, lightColor)
	local p = Kit.part(m, "DreamExit", size, cf, color, Enum.Material.Neon, { collide = false, attrs = { DreamExit = true } })
	Kit.prompt(p, label, "", 0.8, 10)
	local l = Instance.new("PointLight")
	l.Range = 22
	l.Brightness = 2
	l.Color = lightColor or color
	l.Parent = p
	return p
end
local function surfaceLight(part, face, range, brightness, color, angle)
	local l = Instance.new("SurfaceLight")
	l.Face = face
	l.Range = range
	l.Brightness = brightness
	l.Color = color or Color3.new(1, 1, 1)
	l.Angle = angle or 90
	l.Shadows = true
	l.Parent = part
	return l
end

----------------------------------------------------------------------
-- GRID HALL (ref 02)
----------------------------------------------------------------------
local function gridHall(folder)
	local m = Kit.model(folder, "Dim_GridHall")
	m:SetAttribute("Dimension", "GridHall")
	m:SetAttribute("Title", "")
	setLighting(m, {
		ClockTime = 12.4, Brightness = 2.8, Exposure = 0.35,
		Ambient = Color3.fromRGB(96, 86, 72), OutdoorAmbient = Color3.fromRGB(120, 108, 90),
		FogColor = Color3.fromRGB(180, 168, 148), FogEnd = 100000,
		AtmDensity = 0.36, AtmHaze = 1.8, AtmGlare = 0.2, AtmColor = Color3.fromRGB(196, 184, 162), AtmDecay = Color3.fromRGB(120, 108, 90),
		Tint = Color3.fromRGB(255, 242, 222), Saturation = -0.28, Contrast = 0.18,
	})
	local O = Vector3.new(X0, Kit.F, 800)
	local W, L, H, D, G, TB = 12, 110, 84, 5, 8, 1.6
	local TILE = Color3.fromRGB(206, 196, 176)
	local function V(x, y, z) return O + Vector3.new(x, y, z) end
	local function tile(parent, name, a, b, color, refl)
		local p = Kit.box(parent, name, a, b, color or TILE, Enum.Material.CeramicTiles)
		p.Reflectance = refl or 0.02
		return p
	end
	tile(m, "Floor", V(-W - D - 1, -1, -L - 2), V(W + D + 1, 0, L + 30), Color3.fromRGB(204, 196, 178), 0.12)
	-- the coffered walls: a deep grid of square cells, bars every 8 studs
	local walls = Kit.model(m, "CofferWalls")
	for _, side in { -1, 1 } do
		local x0, x1 = side * W, side * (W + D)
		local xa, xb = math.min(x0, x1), math.max(x0, x1)
		for z = -L, L, G do
			tile(walls, "Mullion", V(xa, 0, z - TB / 2), V(xb, H, z + TB / 2))
		end
		for y = 0, H, G do
			tile(walls, "Transom", V(xa, y - TB / 2, -L), V(xb, y + TB / 2, L))
		end
		tile(walls, "CellBack", V(math.min(side * (W + D), side * (W + D + 1)), 0, -L), V(math.max(side * (W + D), side * (W + D + 1)), H, L), TILE:Lerp(Color3.new(0, 0, 0), 0.08))
	end
	-- the south end: coffers too
	for x = -W, W, G do
		tile(walls, "SouthMullion", V(x - TB / 2, 0, -L - D), V(x + TB / 2, H, -L))
	end
	for y = 0, H, G do
		tile(walls, "SouthTransom", V(-W, y - TB / 2, -L - D), V(W, y + TB / 2, -L))
	end
	tile(walls, "SouthBack", V(-W - D, 0, -L - D - 1), V(W + D, H, -L - D))
	-- the north end: a plain wall with a lit two-storey room set into its foot
	local RW, RH, RD = 7, 13, 18
	tile(walls, "NorthWall_W", V(-W - D, 0, L), V(-RW, H, L + 2))
	tile(walls, "NorthWall_E", V(RW, 0, L), V(W + D, H, L + 2))
	tile(walls, "NorthWall_Top", V(-RW, RH, L), V(RW, H, L + 2))
	local room = Kit.model(m, "RedRoom")
	local PINK = Color3.fromRGB(200, 128, 124)
	Kit.box(room, "Back", V(-RW, 0, L + 2 + RD), V(RW, RH, L + 3 + RD), PINK, Enum.Material.Plaster)
	Kit.box(room, "SideW", V(-RW - 1, 0, L + 2), V(-RW, RH, L + 3 + RD), PINK, Enum.Material.Plaster)
	Kit.box(room, "SideE", V(RW, 0, L + 2), V(RW + 1, RH, L + 3 + RD), PINK, Enum.Material.Plaster)
	Kit.box(room, "Ceiling", V(-RW - 1, RH, L + 2), V(RW + 1, RH + 1, L + 3 + RD), Color3.fromRGB(220, 200, 196), Enum.Material.Plaster)
	Kit.box(room, "Mezzanine", V(-RW, 6.2, L + 10), V(RW, 6.8, L + 2 + RD), Color3.fromRGB(150, 146, 140), Enum.Material.Concrete)
	Kit.box(room, "MezzRail", V(-RW, 6.8, L + 10), V(RW, 7.9, L + 10.2), Color3.fromRGB(60, 58, 56), Enum.Material.Metal, { collide = false })
	Kit.part(room, "Column", Vector3.new(RH, 2.4, 2.4), CFrame.new(V(2.5, RH / 2, L + 8)) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(150, 146, 140), Enum.Material.Concrete, { shape = Enum.PartType.Cylinder })
	for i = 0, 6 do
		Kit.box(room, "Stair", V(-RW + 0.2, 0, L + 10 - i * 1.1 - 1.1), V(-RW + 3, (i + 1) * 0.9, L + 10 - i * 1.1), Color3.fromRGB(236, 232, 226), Enum.Material.Marble)
	end
	for _, y in { 3, 10 } do
		local lamp = Kit.part(room, "Glow", Vector3.new(0.4, 0.4, 0.4), CFrame.new(V(0, y, L + 12)), Color3.new(), nil, { transparency = 1, collide = false, query = false })
		local l = Instance.new("PointLight")
		l.Color = Color3.fromRGB(255, 150, 140)
		l.Range = 20
		l.Brightness = 2.6
		l.Shadows = true
		l.Parent = lamp
	end
	exitAt(m, CFrame.new(V(0, 3.2, L + 2 + RD - 0.4)), Vector3.new(4, 6.4, 0.3), "Go through", Color3.fromRGB(255, 226, 220), Color3.fromRGB(255, 170, 160))
	-- the thing this hall was built for, standing just outside the red room, perfectly still
	local fig = Kit.model(m, "TallFigure")
	fig:SetAttribute("FinalFormEcho", true)
	local base = V(-9, 0, L - 8)
	local BLACK = Color3.fromRGB(8, 8, 10)
	local oo = { collide = false, query = false }
	Kit.part(fig, "LegL", Vector3.new(1, 22, 1), CFrame.new(base + Vector3.new(-1.3, 11, 0)) * CFrame.Angles(0, 0, 0.04), BLACK, Enum.Material.SmoothPlastic, oo)
	Kit.part(fig, "LegR", Vector3.new(1, 22, 1), CFrame.new(base + Vector3.new(1.3, 11, 0)) * CFrame.Angles(0, 0, -0.04), BLACK, Enum.Material.SmoothPlastic, oo)
	Kit.part(fig, "Torso", Vector3.new(3.2, 11, 1.6), CFrame.new(base + Vector3.new(0, 27, 0)) * CFrame.Angles(0.12, 0, 0), BLACK, Enum.Material.SmoothPlastic, oo)
	Kit.part(fig, "Neck", Vector3.new(0.9, 5, 0.9), CFrame.new(base + Vector3.new(0.6, 34, -1.2)) * CFrame.Angles(-0.6, 0, -0.25), BLACK, Enum.Material.SmoothPlastic, oo)
	Kit.part(fig, "Head", Vector3.new(3.2, 4.2, 3.2), CFrame.new(base + Vector3.new(1.6, 36.4, -3.2)), BLACK, Enum.Material.SmoothPlastic, { collide = false, query = false, shape = Enum.PartType.Ball })
	for _, s in { -1, 1 } do
		Kit.part(fig, "Arm", Vector3.new(0.7, 25, 0.7), CFrame.new(base + Vector3.new(s * 2.6, 19.5, -0.5)) * CFrame.Angles(0.05, 0, s * 0.06), BLACK, Enum.Material.SmoothPlastic, oo)
		for f = -2, 2 do
			Kit.part(fig, "Finger", Vector3.new(0.22, 6, 0.22), CFrame.new(base + Vector3.new(s * 3.4 + f * 0.25, 4.6, -0.5 + f * 0.2)) * CFrame.Angles(f * 0.12, 0, s * (0.1 + 0.05 * math.abs(f))), BLACK, Enum.Material.SmoothPlastic, oo)
		end
	end
	for k = 1, 11 do
		local u = (k - 1) / 10 * 2 - 1
		Kit.part(fig, "Tooth", Vector3.new(0.18, 0.32, 0.08), CFrame.new(base + Vector3.new(1.6 + math.sin(u * 1.1) * 1.25, 35.6 + (1 - math.cos(u * 1.1)) * 0.6 + (if k % 2 == 0 then 0.1 else -0.1), -4.75)), Color3.fromRGB(250, 248, 240), Enum.Material.Neon, oo)
	end
	for _, s in { -1, 1 } do
		Kit.part(fig, "Eye", Vector3.new(0.22, 0.22, 0.08), CFrame.new(base + Vector3.new(1.6 + s * 0.6, 37.2, -4.75)), Color3.fromRGB(250, 248, 240), Enum.Material.Neon, oo)
	end
	-- a ceiling far overhead, with one long skylight slot: the sun comes straight down the canyon
	tile(m, "RoofW", V(-W - D - 1, H, -L - D - 1), V(-3, H + 2, L + 2))
	tile(m, "RoofE", V(3, H, -L - D - 1), V(W + D + 1, H + 2, L + 2))
	tile(m, "RoofEnds", V(-3, H, -L - D - 1), V(3, H + 2, -L + 10))
	-- the light ceiling: a long glowing panel under the roof, throwing light down the coffers
	local glow = Kit.part(m, "LightCeiling", Vector3.new(W * 2 - 1, 0.3, L * 2 - 14), CFrame.new(V(0, H - 0.4, 4)), Color3.fromRGB(255, 246, 228), Enum.Material.Neon, { collide = false, shadow = false })
	glow.Transparency = 0.15
	for z = -L + 14, L - 6, 26 do
		local holder = Kit.part(m, "CeilingLight", Vector3.new(W * 2 - 2, 0.2, 4), CFrame.new(V(0, H - 0.7, z)), Color3.new(), nil, { transparency = 1, collide = false, query = false, touch = false })
		surfaceLight(holder, Enum.NormalId.Bottom, 60, 2.2, Color3.fromRGB(255, 238, 214), 150)
	end
	for _, side in { -1, 1 } do
		for z = -L + 20, L - 10, 40 do
			local wash = Kit.part(m, "WallWash", Vector3.new(0.2, 0.2, 0.2), CFrame.new(V(side * (W - 2), H * 0.35, z)), Color3.new(), nil, { transparency = 1, collide = false, query = false, touch = false })
			local l = Instance.new("PointLight")
			l.Range = 30
			l.Brightness = 0.7
			l.Color = Color3.fromRGB(255, 226, 190)
			l.Parent = wash
		end
	end
	fig.WorldPivot = CFrame.new(base) -- turn it about its own feet
	Kit.doc(m, "GridHallNote", CFrame.new(V(-4, 0.05, -40)) * CFrame.Angles(0, 0.7, 0), "paper", "Field note")
	spawnAt(m, "GridHall", V(0, 0.2, -L + 8))
	return m
end

----------------------------------------------------------------------
-- LEVEL 4 (ref 01)
----------------------------------------------------------------------
local function level4(folder)
	local m = Kit.model(folder, "Dim_Level4")
	m:SetAttribute("Dimension", "Level4")
	m:SetAttribute("Title", "LEVEL 4")
	setLighting(m, {
		ClockTime = 13, Brightness = 1.2, Exposure = 0.15,
		Ambient = Color3.fromRGB(132, 132, 130), OutdoorAmbient = Color3.fromRGB(150, 150, 148),
		FogColor = Color3.fromRGB(200, 200, 196), FogEnd = 100000,
		AtmDensity = 0.14, AtmHaze = 0.6, AtmGlare = 0, AtmColor = Color3.fromRGB(210, 210, 206), AtmDecay = Color3.fromRGB(180, 180, 176),
		Tint = Color3.fromRGB(240, 242, 246), Saturation = -0.22, Contrast = 0.1,
	})
	local O = Vector3.new(X0, Kit.F, 1200)
	local W, L, H = 50, 36, 10
	local WALL = Color3.fromRGB(226, 224, 218)
	local function V(x, y, z) return O + Vector3.new(x, y, z) end
	local shell = Kit.model(m, "Shell")
	Kit.box(shell, "Carpet", V(-W, -1, -L), V(W, 0, L), Color3.fromRGB(84, 90, 100), Enum.Material.Carpet)
	-- drop ceiling with its grid, vents and light panels
	Kit.box(shell, "Ceiling", V(-W, H, -L), V(W, H + 0.5, L), Color3.fromRGB(214, 212, 206), Enum.Material.Plaster)
	local grid = Kit.model(m, "CeilingGrid")
	local oo = { collide = false, query = false, touch = false, shadow = false }
	for x = -W + 4, W - 4, 4 do
		Kit.part(grid, "T", Vector3.new(0.12, 0.06, L * 2), CFrame.new(V(x, H - 0.03, 0)), Color3.fromRGB(176, 174, 168), Enum.Material.SmoothPlastic, oo)
	end
	for z = -L + 4, L - 4, 4 do
		Kit.part(grid, "T", Vector3.new(W * 2, 0.06, 0.12), CFrame.new(V(0, H - 0.03, z)), Color3.fromRGB(176, 174, 168), Enum.Material.SmoothPlastic, oo)
	end
	local rng = Random.new(41)
	for i = 1, 16 do
		local x, z = rng:NextInteger(-11, 11) * 4 + 2, rng:NextInteger(-8, 7) * 4 + 2
		Kit.part(grid, "Vent", Vector3.new(3.2, 0.05, 0.8), CFrame.new(V(x, H - 0.04, z)), Color3.fromRGB(40, 40, 42), Enum.Material.SmoothPlastic, oo)
	end
	local n = 0
	for x = -40, 40, 16 do
		for z = -26, 26, 13 do
			n += 1
			local dead = n % 7 == 3
			local p = Kit.part(grid, "Panel", Vector3.new(3.6, 0.08, 1.6), CFrame.new(V(x, H - 0.05, z)), if dead then Color3.fromRGB(150, 150, 146) else Color3.fromRGB(246, 248, 252), if dead then Enum.Material.SmoothPlastic else Enum.Material.Neon, oo)
			if not dead and n % 2 == 0 then
				surfaceLight(p, Enum.NormalId.Bottom, 18, 0.9, Color3.fromRGB(240, 244, 255), 110)
			end
		end
	end
	-- side walls with windows full of overcast daylight
	local walls = Kit.model(m, "Walls")
	for _, side in { -1, 1 } do
		local x0, x1 = side * W, side * (W + 1)
		local xa, xb = math.min(x0, x1), math.max(x0, x1)
		Kit.box(walls, "Lower", V(xa, 0, -L), V(xb, 2.4, L), WALL, Enum.Material.Plaster)
		Kit.box(walls, "Upper", V(xa, 8.4, -L), V(xb, H, L), WALL, Enum.Material.Plaster)
		local z = -L
		while z < L do
			Kit.box(walls, "Pier", V(xa, 2.4, z), V(xb, 8.4, z + 6), WALL, Enum.Material.Plaster)
			local w0, w1 = z + 6, math.min(z + 10, L)
			if w1 > w0 then
				Kit.box(walls, "Glass", V(xa + 0.4, 2.4, w0), V(xb - 0.4, 8.4, w1), Color3.fromRGB(220, 230, 236), Enum.Material.Glass, { transparency = 0.55 })
				local day = Kit.part(walls, "Daylight", Vector3.new(0.3, 6, w1 - w0), CFrame.new(V(side * (W + 3), 5.4, (w0 + w1) / 2)), Color3.fromRGB(250, 250, 248), Enum.Material.Neon, { collide = false, shadow = false })
				surfaceLight(day, if side < 0 then Enum.NormalId.Right else Enum.NormalId.Left, 26, 1.3, Color3.fromRGB(246, 248, 255), 70)
				Kit.box(walls, "Sill", V(xa - side * 0.3, 2.2, w0), V(xb - side * 0.3, 2.45, w1), WALL, Enum.Material.SmoothPlastic)
				Kit.box(walls, "Radiator", V(side * (W - 0.6) - 0.2, 0.4, w0 + 0.4), V(side * (W - 0.6) + 0.2, 2, w1 - 0.4), Color3.fromRGB(236, 236, 232), Enum.Material.SmoothPlastic)
			end
			z += 10
		end
		-- the frame the daylight sits in
		Kit.box(walls, "OuterFrame", V(math.min(side * (W + 1), side * (W + 3.6)), 0, -L), V(math.max(side * (W + 1), side * (W + 3.6)), 0.1, L), WALL, Enum.Material.Plaster)
		Kit.box(walls, "OuterTop", V(math.min(side * (W + 1), side * (W + 3.6)), H, -L), V(math.max(side * (W + 1), side * (W + 3.6)), H + 0.5, L), WALL, Enum.Material.Plaster)
	end
	Kit.box(walls, "SouthWall", V(-W, 0, -L - 1), V(W, H, -L), WALL, Enum.Material.Plaster)
	-- north wall: two wooden fire doors, a recess with a cleaning trolley
	Kit.box(walls, "NorthWall_A", V(-W, 0, L), V(-6, H, L + 1), WALL, Enum.Material.Plaster)
	Kit.box(walls, "NorthWall_B", V(-2, 0, L), V(4, H, L + 1), WALL, Enum.Material.Plaster)
	Kit.box(walls, "NorthWall_C", V(8, 0, L), V(W, H, L + 1), WALL, Enum.Material.Plaster)
	Kit.box(walls, "NorthWall_Lintels", V(-6, 7.2, L), V(8, H, L + 1), WALL, Enum.Material.Plaster)
	Kit.box(walls, "NorthWall_B2", V(-2, 0, L), V(4, 7.2, L + 1), WALL, Enum.Material.Plaster)
	local WOOD = Color3.fromRGB(184, 128, 78)
	Kit.box(walls, "DoorLeft", V(-6, 0, L + 0.3), V(-2, 7.2, L + 0.6), WOOD, Enum.Material.Wood)
	Kit.box(walls, "DoorLeftWindow", V(-4.6, 4.2, L + 0.25), V(-3.4, 6.4, L + 0.3), Color3.fromRGB(40, 44, 48), Enum.Material.Glass, { collide = false, transparency = 0.2 })
	local exitDoor = exitAt(m, CFrame.new(V(6, 3.6, L + 0.45)), Vector3.new(4, 7.2, 0.3), "Take the stairs", WOOD, Color3.fromRGB(255, 236, 200))
	exitDoor.Material = Enum.Material.Wood
	Kit.sign(walls, "ExitSign", Vector3.new(2.4, 0.8, 0.15), CFrame.lookAt(V(6, 8, L - 0.1), V(6, 8, 0)), "EXIT", Color3.fromRGB(30, 140, 60), Color3.new(1, 1, 1))
	Kit.sign(walls, "StairSign", Vector3.new(2.4, 0.8, 0.15), CFrame.lookAt(V(-4, 8, L - 0.1), V(-4, 8, 0)), "STAIRS - KOSTCO", Color3.fromRGB(240, 240, 236), Color3.fromRGB(30, 30, 30))
	-- columns, and the few things somebody left behind
	local props = Kit.model(m, "Props")
	for _, x in { -26, 26 } do
		for _, z in { -12, 12 } do
			Kit.box(props, "Column", V(x - 1.2, 0, z - 1.2), V(x + 1.2, H, z + 1.2), WALL, Enum.Material.Plaster)
		end
	end
	Kit.part(props, "Extinguisher", Vector3.new(1.8, 0.7, 0.7), CFrame.new(V(9, 1.2, L - 0.6)) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(200, 30, 30), Enum.Material.SmoothPlastic, { shape = Enum.PartType.Cylinder })
	Kit.box(props, "Trolley", V(-11, 0, L - 3), V(-8.4, 3.6, L - 1), Color3.fromRGB(230, 190, 30), Enum.Material.SmoothPlastic)
	Kit.box(props, "TrolleyBag", V(-10.8, 1, L - 2.8), V(-8.6, 3.2, L - 1.2), Color3.fromRGB(30, 30, 32), Enum.Material.Fabric)
	Kit.box(props, "ChairSeat", V(14, 1.6, -4), V(16, 1.9, -2), Color3.fromRGB(40, 42, 48), Enum.Material.Fabric)
	Kit.box(props, "ChairBack", V(14, 1.9, -2.2), V(16, 4.2, -2), Color3.fromRGB(40, 42, 48), Enum.Material.Fabric)
	Kit.box(props, "ChairPost", V(14.85, 0.2, -3.15), V(15.15, 1.6, -2.85), Color3.fromRGB(80, 80, 84), Enum.Material.Metal)
	Kit.box(props, "MemoDesk", V(-20, 0, -8), V(-14, 2.9, -5), Color3.fromRGB(196, 182, 156), Enum.Material.Wood)
	Kit.doc(props, "OfficeMemo", CFrame.new(V(-17, 2.95, -6.5)) * CFrame.Angles(0, 0.2, 0), "paper", "Internal memo")
	Kit.box(props, "TicketDispenser", V(-1.2, 0, -L + 1), V(0.2, 4.2, -L + 2.2), Color3.fromRGB(200, 40, 40), Enum.Material.SmoothPlastic)
	Kit.sign(props, "NumberSign", Vector3.new(8, 1.6, 0.15), CFrame.lookAt(V(0, 7.6, -L + 0.12), V(0, 7.6, 0)), "PLEASE TAKE A NUMBER", Color3.fromRGB(36, 50, 90), Color3.new(1, 1, 1))
	spawnAt(m, "Level4", V(0, 0.2, -L + 5))
	return m
end

----------------------------------------------------------------------
-- FAKE LEVEL 0
----------------------------------------------------------------------
local function fakeLevel0(folder)
	local m = Kit.model(folder, "Dim_FakeLevel0")
	m:SetAttribute("Dimension", "FakeLevel0")
	m:SetAttribute("Title", "???")
	setLighting(m, {
		ClockTime = 0, Brightness = 0, Exposure = 0.3,
		Ambient = Color3.fromRGB(128, 116, 66), OutdoorAmbient = Color3.fromRGB(90, 82, 46),
		FogColor = Color3.fromRGB(160, 146, 84), FogEnd = 100000,
		AtmDensity = 0.3, AtmHaze = 0.9, AtmGlare = 0, AtmColor = Color3.fromRGB(196, 178, 104), AtmDecay = Color3.fromRGB(120, 108, 60),
		Tint = Color3.fromRGB(255, 244, 204), Saturation = -0.08, Contrast = 0.1,
	})
	local O = Vector3.new(X0, Kit.F, 0)
	local S, H = 132, 9
	local WALL = Color3.fromRGB(204, 184, 96)
	local BASE = Color3.fromRGB(122, 104, 56)
	local rng = Random.new(7)
	local function V(x, y, z) return O + Vector3.new(x, y, z) end
	local function wall(parent, size, cf)
		local p = Kit.part(parent, "Wall", size, cf, WALL, Enum.Material.Plaster)
		local skirt = Kit.part(parent, "Baseboard", Vector3.new(size.X + (if size.X > size.Z then 0 else 0.15), 0.5, size.Z + (if size.Z > size.X then 0 else 0.15)), cf * CFrame.new(0, -size.Y / 2 + 0.25, 0), BASE, Enum.Material.Wood, { collide = false, query = false })
		return p, skirt
	end
	local shell = Kit.model(m, "Shell")
	Kit.box(shell, "Carpet", V(-S / 2, -1, -S / 2), V(S / 2, 0, S / 2), Color3.fromRGB(168, 146, 80), Enum.Material.Carpet)
	Kit.box(shell, "Ceiling", V(-S / 2, H, -S / 2), V(S / 2, H + 0.5, S / 2), Color3.fromRGB(222, 214, 176), Enum.Material.Plaster)
	local grid = Kit.model(m, "CeilingGrid")
	local oo = { collide = false, query = false, touch = false, shadow = false }
	for x = -S / 2 + 4, S / 2 - 4, 4 do
		Kit.part(grid, "T", Vector3.new(0.12, 0.06, S), CFrame.new(V(x, H - 0.03, 0)), Color3.fromRGB(180, 170, 132), Enum.Material.SmoothPlastic, oo)
	end
	for z = -S / 2 + 4, S / 2 - 4, 4 do
		Kit.part(grid, "T", Vector3.new(S, 0.06, 0.12), CFrame.new(V(0, H - 0.03, z)), Color3.fromRGB(180, 170, 132), Enum.Material.SmoothPlastic, oo)
	end
	for _, w in { { -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 } } do
		local c = V(w[1] * S / 2, H / 2, w[2] * S / 2)
		wall(shell, if w[1] ~= 0 then Vector3.new(1, H, S) else Vector3.new(S, H, 1), CFrame.new(c))
	end
	-- the maze: 12-stud cells, wall stubs and doorways, never fully closed
	local maze = Kit.model(m, "Maze")
	local cell = 12
	local n = 0
	for gx = -5, 5 do
		for gz = -5, 5 do
			local c = V(gx * cell, 0, gz * cell)
			local r = rng:NextNumber()
			if r < 0.42 then
				local len = rng:NextInteger(6, 12)
				wall(maze, Vector3.new(len, H, 0.8), CFrame.new(c + Vector3.new(0, H / 2, cell / 2)))
			elseif r < 0.8 then
				local len = rng:NextInteger(6, 12)
				wall(maze, Vector3.new(0.8, H, len), CFrame.new(c + Vector3.new(cell / 2, H / 2, 0)))
			end
			if r > 0.93 then
				wall(maze, Vector3.new(2.6, H, 2.6), CFrame.new(c + Vector3.new(0, H / 2, 0)))
			end
			-- light panels in the grid; about one in four flickers dead
			for _, off in { Vector3.new(-2, 0, -2), Vector3.new(2, 0, 2) } do
				n += 1
				local dead = rng:NextNumber() < 0.22
				local p = Kit.part(grid, "LightPanel", Vector3.new(3.8, 0.08, 1.8), CFrame.new(c + off + Vector3.new(0, H - 0.05, 0)), if dead then Color3.fromRGB(150, 146, 120) else Color3.fromRGB(255, 252, 228), if dead then Enum.Material.SmoothPlastic else Enum.Material.Neon, { collide = false, shadow = false, attrs = { DimLight = true } })
				if not dead and n % 3 == 0 then
					surfaceLight(p, Enum.NormalId.Bottom, 16, 0.75, Color3.fromRGB(255, 240, 190), 120)
				end
			end
		end
	end
	for i = 1, 12 do
		local p = V(rng:NextNumber(-60, 60), 0.02, rng:NextNumber(-60, 60))
		Kit.part(shell, "DampPatch", Vector3.new(rng:NextNumber(4, 10), 0.04, rng:NextNumber(4, 10)), CFrame.new(p) * CFrame.Angles(0, rng:NextNumber(0, 3), 0), Color3.fromRGB(104, 86, 42), Enum.Material.Carpet, { collide = false, query = false, reflectance = 0.06 })
	end
	-- out of place: a Kostco cart and a catalogue card
	Kit.box(m, "KostcoCart", V(20, 0, 30), V(23, 3.6, 35), Color3.fromRGB(170, 172, 176), Enum.Material.DiamondPlate, { transparency = 0.2 })
	Kit.doc(m, "WaitingRoomMemo", CFrame.new(V(22, 3.7, 32)) * CFrame.Angles(0, 0.4, 0), "paper", "Catalogue card")
	spawnAt(m, "FakeLevel0", V(-56, 0.2, -56))
	local door = exitAt(m, CFrame.new(V(S / 2 - 0.8, 4, S / 2 - 8)), Vector3.new(0.4, 8, 5), "Go through", Color3.fromRGB(255, 244, 230))
	door:SetAttribute("ReturnHint", "the hum follows you back")
	Kit.sign(m, "ExitSign", Vector3.new(4, 1, 0.2), CFrame.lookAt(V(S / 2 - 1, 8.4, S / 2 - 8), V(0, 8.4, S / 2 - 8)), "KOSTCO  EXIT", Color3.fromRGB(30, 140, 60), Color3.new(1, 1, 1))
	return m
end

return function(folder)
	for _, name in { "Dim_GridHall", "Dim_Level4", "Dim_FakeLevel0" } do
		local old = folder:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end
	gridHall(folder)
	task.wait()
	level4(folder)
	task.wait()
	fakeLevel0(folder)
	return folder
end
