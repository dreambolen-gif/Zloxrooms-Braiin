-- V18.1: the Poolrooms dream (refs: 03_poolrooms + the user's two mosaic-hall references).
-- A long hall in small cream mosaic tile. Tall slits down both walls: on the west side they open onto
-- the sky, so the afternoon sun (ClockTime 16 comes from -X at ~27 degrees) throws real stripes of
-- light across the floor and into the pool; on the east side they glow from light boxes. A swimming
-- lane of real terrain water runs down the middle, a wavy ceiling rolls over the far half, a spiral
-- stair climbs into a hole in the ceiling, and a glowing green arch at the end is the way back.
-- Run: require(ServerStorage.Level1Tools.BuildPoolrooms:Clone())(workspace.Level1.Dimensions)
local ServerStorage = game:GetService("ServerStorage")
local Kit = require(ServerStorage.Level1Tools.BuildKit:Clone())

local MOSAIC = "" -- built-in CeramicTiles: a clean small square mosaic (AI variants came out as random pavers)
local TILE = Color3.fromRGB(236, 230, 210)
local TILE_WALL = Color3.fromRGB(232, 226, 204)
local CHROME = Color3.fromRGB(196, 200, 204)
local WARM = Color3.fromRGB(255, 244, 220)

return function(dimFolder)
	local old = dimFolder:FindFirstChild("Dim_Poolrooms")
	local T = workspace.Terrain
	if old then
		-- clear the old pools' terrain water
		for _, w in old:GetChildren() do
			if w:GetAttribute("DimWater") then
				T:FillBlock(w.CFrame, w.Size + Vector3.new(8, 8, 8), Enum.Material.Air)
			end
		end
		old:Destroy()
	end
	local m = Kit.model(dimFolder, "Dim_Poolrooms")
	m:SetAttribute("Dimension", "Poolrooms")
	m:SetAttribute("Title", "")
	m:SetAttribute("Builder", "Level1Tools.BuildPoolrooms")
	-- lighting while you are inside (Level1Client)
	m:SetAttribute("ClockTime", 16)
	m:SetAttribute("Brightness", 3.4)
	m:SetAttribute("Exposure", 0.2)
	m:SetAttribute("Ambient", Color3.fromRGB(118, 114, 104))
	m:SetAttribute("OutdoorAmbient", Color3.fromRGB(160, 154, 140))
	m:SetAttribute("FogColor", Color3.fromRGB(250, 244, 226))
	m:SetAttribute("FogEnd", 100000)
	m:SetAttribute("AtmDensity", 0.34)
	m:SetAttribute("AtmHaze", 2.4)
	m:SetAttribute("AtmGlare", 0.6)
	m:SetAttribute("AtmColor", Color3.fromRGB(255, 248, 228))
	m:SetAttribute("AtmDecay", Color3.fromRGB(255, 236, 200))
	m:SetAttribute("Tint", Color3.fromRGB(255, 251, 238))
	m:SetAttribute("Saturation", -0.05)
	m:SetAttribute("Contrast", 0.08)

	local O = Vector3.new(3000, Kit.F, 400)
	local W, L, H = 28, 100, 26 -- half width, half length, ceiling height
	local function V(x, y, z) return O + Vector3.new(x, y, z) end
	local function tile(parent, name, a, b, color, opts)
		opts = opts or {}
		opts.variant = MOSAIC
		local p = Kit.box(parent, name, a, b, color or TILE, Enum.Material.CeramicTiles, opts)
		p.Reflectance = opts.refl or 0.05
		return p
	end
	local shell = Kit.model(m, "Shell")

	-- floor (thick, so its sides are the pool walls) around a sunken swimming lane
	local PX, PZ0, PZ1, DEPTH = 9, -70, 80, 4.5
	tile(shell, "Floor_W", V(-W - 2, -DEPTH, -L), V(-PX, 0, L), TILE, { refl = 0.12 })
	tile(shell, "Floor_E", V(PX, -DEPTH, -L), V(W + 2, 0, L), TILE, { refl = 0.12 })
	tile(shell, "Floor_S", V(-PX, -DEPTH, -L), V(PX, 0, PZ0), TILE, { refl = 0.12 })
	tile(shell, "Floor_N", V(-PX, -DEPTH, PZ1), V(PX, 0, L), TILE, { refl = 0.12 })
	tile(shell, "PoolBed", V(-PX, -DEPTH - 1, PZ0), V(PX, -DEPTH, PZ1), Color3.fromRGB(176, 222, 214))
	-- a lane line on the pool floor
	Kit.box(shell, "LaneLine", V(-0.4, -DEPTH + 0.02, PZ0 + 4), V(0.4, -DEPTH + 0.05, PZ1 - 4), Color3.fromRGB(40, 70, 90), Enum.Material.SmoothPlastic, { collide = false, query = false })
	-- steps down into the near end
	for s = 0, 3 do
		tile(shell, "PoolStep", V(-PX, -DEPTH, PZ0 + s * 1.6), V(-PX + 6, -DEPTH + (4 - s) * 1.1, PZ0 + (s + 1) * 1.6))
	end

	-- the west wall: piers with slits open to the sky
	local walls = Kit.model(m, "Walls")
	local shafts = Kit.model(m, "LightShafts")
	local SLIT_TOP, PERIOD, PIER = 19, 10, 6
	local sunTravel = Vector3.new(0.794, -0.459, 0.399).Unit -- direction the light travels at ClockTime 16
	local function sideWall(side) -- -1 west, +1 east
		local x0, x1 = side * W, side * (W + 2.5)
		local xa, xb = math.min(x0, x1), math.max(x0, x1)
		local z = -L
		while z < L do
			tile(walls, "Pier", V(xa, 0, z), V(xb, H, z + PIER), TILE_WALL)
			local s0, s1 = z + PIER, math.min(z + PERIOD, L)
			if s1 > s0 then
				tile(walls, "Lintel", V(xa, SLIT_TOP, s0), V(xb, H, s1), TILE_WALL)
				tile(walls, "Sill", V(xa, 0, s0), V(xb, 0.8, s1), TILE_WALL)
				-- you can't climb out into the light
				Kit.box(walls, "SlitBarrier", V(xa, 0.8, s0), V(xb, SLIT_TOP, s1), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, { transparency = 1, query = false })
				local mid = V(side * (W + 1), (SLIT_TOP + 0.8) / 2, (s0 + s1) / 2)
				if side < 0 then
					-- shafts of sun that follow the real light: from the top and middle of the slit, along
					-- the sun's direction (ClockTime 16), down to where that light lands on the floor / water
					for _, startY in { SLIT_TOP - 1.5, (SLIT_TOP + 0.8) / 2 } do
						local start = Vector3.new(mid.X, O.Y + startY, mid.Z)
						local t = startY / -sunTravel.Y -- until it reaches floor / water level
						local finish = start + sunTravel * t
						local a0 = Kit.part(shafts, "ShaftStart", Vector3.one * 0.2, CFrame.new(start), Color3.new(), nil, { transparency = 1, collide = false, query = false, touch = false })
						local at0 = Instance.new("Attachment")
						at0.Parent = a0
						local at1 = Instance.new("Attachment")
						at1.Parent = a0
						at1.WorldPosition = finish
						local beam = Instance.new("Beam")
						beam.Attachment0, beam.Attachment1 = at0, at1
						beam.FaceCamera = true
						beam.Width0, beam.Width1 = 3.6, 5.2
						beam.LightEmission = 1
						beam.LightInfluence = 0
						beam.Brightness = 1.3
						beam.Color = ColorSequence.new(WARM)
						beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(0.75, 0.93), NumberSequenceKeypoint.new(1, 0.98) })
						beam.Segments = 1
						beam.Parent = a0
					end
				else
					-- east: glowing light boxes, blown out like overexposed daylight
					local glow = Kit.part(walls, "LightBox", Vector3.new(0.3, SLIT_TOP - 0.8, s1 - s0), CFrame.new(V(W + 3.4, (SLIT_TOP + 0.8) / 2, (s0 + s1) / 2)), WARM, Enum.Material.Neon, { collide = false, shadow = false })
					local sl = Instance.new("SurfaceLight")
					sl.Face = Enum.NormalId.Left
					sl.Range = 34
					sl.Angle = 80
					sl.Brightness = 1.6
					sl.Color = WARM
					sl.Shadows = true
					sl.Parent = glow
				end
			end
			z += PERIOD
		end
	end
	sideWall(-1)
	sideWall(1)
	-- the east light boxes' enclosure, and the west sun terrace beyond the slits (open sky above it)
	tile(walls, "EastBoxBack", V(W + 3.6, -1, -L), V(W + 4.4, H + 2, L), TILE_WALL)
	tile(walls, "EastBoxTop", V(W + 2.5, H, -L), V(W + 4.4, H + 2, L), TILE_WALL)
	tile(walls, "WestTerrace", V(-W - 40, -1, -L - 10), V(-W - 2.5, 0, L + 10), TILE, { refl = 0.15 })

	-- end walls; the north one has the arch
	tile(walls, "SouthWall", V(-W - 2.5, 0, -L - 2), V(W + 4.4, H + 2, -L), TILE_WALL)
	local R = 7
	tile(walls, "NorthWall_W", V(-W - 2.5, 0, L), V(-R, H + 2, L + 2), TILE_WALL)
	tile(walls, "NorthWall_E", V(R, 0, L), V(W + 4.4, H + 2, L + 2), TILE_WALL)
	tile(walls, "NorthWall_Top", V(-R, R, L), V(R, H + 2, L + 2), TILE_WALL)
	for i = 0, 13 do
		local y0, y1 = i * 0.5, (i + 1) * 0.5
		local half = math.sqrt(math.max(0, R * R - y1 * y1))
		if half < R - 0.05 then
			tile(walls, "ArchFill", V(-R, y0, L), V(-half, y1, L + 2), TILE_WALL)
			tile(walls, "ArchFill", V(half, y0, L), V(R, y1, L + 2), TILE_WALL)
		end
	end

	-- the roof, and a ceiling that rolls in waves over the far half of the hall
	local ceiling = Kit.model(m, "Ceiling")
	tile(ceiling, "Roof", V(-W - 2.5, H, -L - 2), V(W + 2.5, H + 2, L + 2), TILE_WALL)
	tile(ceiling, "FlatCeiling", V(-W, 24, -L), V(W, 24.6, 20), TILE_WALL)
	local function waveY(z)
		return 21.2 + 2.8 * math.cos((z - 20) * 0.12)
	end
	local STEP = 1 -- fine strips so the waves read smooth, not stepped
	for z = 20, L - STEP, STEP do
		local y0, y1 = waveY(z), waveY(z + STEP)
		local mid = Vector3.new(0, (y0 + y1) / 2, z + STEP / 2)
		local len = math.sqrt(STEP * STEP + (y1 - y0) ^ 2) + 0.15
		local angle = math.atan2(y1 - y0, STEP)
		local p = Kit.part(ceiling, "WaveCeiling", Vector3.new(W * 2, 0.4, len + 0.12), CFrame.new(O + mid) * CFrame.Angles(angle, 0, 0), TILE_WALL, Enum.Material.CeramicTiles, { variant = MOSAIC })
		p.Reflectance = 0.04
	end

	-- spiral stair around a tiled column, up into a dark hole in the ceiling
	local stair = Kit.model(m, "SpiralStair")
	local C = Vector3.new(18, 0, 62)
	local col = Kit.part(stair, "Column", Vector3.new(H, 7, 7), CFrame.new(O + C + Vector3.new(0, H / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2), TILE_WALL, Enum.Material.CeramicTiles, { variant = MOSAIC, shape = Enum.PartType.Cylinder })
	col.Reflectance = 0.04
	local top = waveY(C.Z) - 1.2
	local n = 24
	for i = 0, n - 1 do
		local a = math.rad(200 + i * 21)
		local y = 0.55 + i * (top - 0.8) / n
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local pos = O + C + dir * 5.6 + Vector3.new(0, y, 0)
		local step = Kit.part(stair, "Step", Vector3.new(4.6, 0.7, 2.6), CFrame.lookAt(pos, pos + dir) * CFrame.Angles(0, math.pi / 2, 0), TILE_WALL, Enum.Material.CeramicTiles, { variant = MOSAIC })
		step.Reflectance = 0.04
	end
	Kit.part(stair, "Hole", Vector3.new(0.3, 14, 14), CFrame.new(O + C + Vector3.new(0, waveY(C.Z) - 0.25, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(10, 10, 12), Enum.Material.SmoothPlastic, { shape = Enum.PartType.Cylinder, collide = false, shadow = false })

	-- chrome: pool ladders and a wall rail
	local metal = Kit.model(m, "Chrome")
	local function rail(a, b, r)
		local len = (b - a).Magnitude
		local p = Kit.part(metal, "Rail", Vector3.new(len, r * 2, r * 2), CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.pi / 2, 0), CHROME, Enum.Material.Metal, { shape = Enum.PartType.Cylinder })
		p.Reflectance = 0.35
		return p
	end
	for _, lx in { -4, 4 } do
		for _, off in { -0.9, 0.9 } do
			local x = lx + off
			local zEdge = PZ1 - 0.3
			rail(V(x, -3.5, zEdge - 0.8), V(x, 1.6, zEdge - 0.8), 0.12)
			rail(V(x, 1.6, zEdge - 0.8), V(x, 2.4, zEdge + 0.2), 0.12)
			rail(V(x, 2.4, zEdge + 0.2), V(x, 0, zEdge + 1.4), 0.12)
		end
		for r = 0, 3 do
			rail(V(lx - 0.9, -3 + r * 1.1, PZ1 - 1.1), V(lx + 0.9, -3 + r * 1.1, PZ1 - 1.1), 0.09)
		end
	end
	rail(V(-W + 0.5, 3.6, -40), V(-W + 0.5, 3.6, -36), 0.1)

	-- the arch tunnel: a vault of pale green tile with a light at the end
	local tunnel = Kit.model(m, "ArchTunnel")
	local TL = 18
	for k = 0, 15 do
		local a0, a1 = math.pi * k / 16, math.pi * (k + 1) / 16
		local am = (a0 + a1) / 2
		local pos = Vector3.new(math.cos(am) * (R + 0.3), math.sin(am) * (R + 0.3), L + 2 + TL / 2)
		local seg = Kit.part(tunnel, "Vault", Vector3.new(0.6, 2 * (R + 0.3) * math.sin(math.pi / 32) + 0.1, TL), CFrame.new(O + pos) * CFrame.Angles(0, 0, am), Color3.fromRGB(150, 214, 196), Enum.Material.CeramicTiles, { variant = MOSAIC })
		seg.Reflectance = 0.06
	end
	tile(tunnel, "TunnelFloor", V(-R, -1, L + 2), V(R, 0, L + 2 + TL), Color3.fromRGB(150, 214, 196))
	for i = 0, 2 do
		local p = Kit.part(tunnel, "GreenGlow", Vector3.new(0.4, 0.4, 0.4), CFrame.new(V(0, 5, L + 5 + i * 5)), Color3.new(), nil, { transparency = 1, collide = false, query = false })
		local l = Instance.new("PointLight")
		l.Color = Color3.fromRGB(110, 255, 190)
		l.Range = 18
		l.Brightness = 2.2
		l.Parent = p
	end
	local exit = Kit.part(tunnel, "DreamExit", Vector3.new(10, 8, 0.4), CFrame.new(V(0, 4, L + 2 + TL - 0.6)), Color3.fromRGB(230, 255, 240), Enum.Material.Neon, { collide = false, attrs = { DreamExit = true } })
	Kit.prompt(exit, "Step into the light", "", 0.8, 10)
	local el = Instance.new("PointLight")
	el.Color = Color3.fromRGB(180, 255, 220)
	el.Range = 26
	el.Brightness = 2.5
	el.Parent = exit

	-- terrain water: the lane, still and glassy
	local waterMarker = Kit.box(m, "Water", V(-PX, -DEPTH, PZ0), V(PX, -0.35, PZ1), Color3.new(), nil, { transparency = 1, collide = false, query = false, touch = false, attrs = { DimWater = true, TerrainWater = true } })
	T:FillBlock(waterMarker.CFrame, waterMarker.Size, Enum.Material.Water)

	-- underwater lights: the lane glows teal from below, like a lit pool at dusk
	local under = Kit.model(m, "PoolLights")
	for z = PZ0 + 10, PZ1 - 10, 20 do
		for _, x in { -PX + 0.6, PX - 0.6 } do
			local lamp = Kit.part(under, "PoolLamp", Vector3.new(0.3, 0.8, 1.4), CFrame.new(V(x, -2.6, z)), Color3.fromRGB(200, 255, 240), Enum.Material.Neon, { collide = false, shadow = false, query = false })
			local l = Instance.new("PointLight")
			l.Color = Color3.fromRGB(90, 230, 200)
			l.Range = 14
			l.Brightness = 1.6
			l.Parent = lamp
		end
	end
	-- rounded coping along the pool edge
	for _, x in { -PX, PX } do
		local c = Kit.part(shell, "Coping", Vector3.new(PZ1 - PZ0, 0.7, 0.7), CFrame.new(V(x, -0.05, (PZ0 + PZ1) / 2)) * CFrame.Angles(0, math.pi / 2, 0), Color3.fromRGB(242, 238, 226), Enum.Material.CeramicTiles, { shape = Enum.PartType.Cylinder })
		c.Reflectance = 0.1
	end
	-- the rare find, on the pool floor
	local find = Kit.part(m, "RareFind_PoolTile", Vector3.new(1, 0.15, 1), CFrame.new(V(5, -DEPTH + 0.1, 30)) * CFrame.Angles(0, 0.5, 0), TILE, Enum.Material.CeramicTiles, { collide = false, variant = MOSAIC, attrs = { L1RareFind = "PoolroomsTile" } })
	local pr = Kit.prompt(find, "Pick up", "A loose tile", 0.3, 9)
	pr:SetAttribute("MarketAction", "RareFind")
	pr:SetAttribute("FindId", "PoolroomsTile")

	-- where you wake up: the south end, looking down the hall
	Kit.part(m, "DreamSpawn", Vector3.new(4, 0.2, 4), CFrame.new(V(-14, 0.2, -94)) * CFrame.Angles(0, math.pi, 0), Color3.new(), nil, { transparency = 1, collide = false, query = false, touch = false, attrs = { DreamSpawn = "Poolrooms" } })
	return m
end
