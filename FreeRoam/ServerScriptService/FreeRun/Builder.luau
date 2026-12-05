--!strict
-- Builds one Maze chunk (16 x 16 cells) from Maze data: floor, merged walls with doorways and headers,
-- merged ceilings with the Level 0 T-grid, troffers, pillars, the station / relay / sealed room, sector halls.
-- Chunk-local axes: x east, z north, y up; origin = Maze.origin(cx, cz). A chunk owns its west and south boundary walls.
local ServerStorage = game:GetService("ServerStorage")
local RS = game:GetService("ReplicatedStorage")
local FR = RS:WaitForChild("FreeRun")
local Config = require(FR.Config)
local Hash = require(FR.Hash)
local Maze = require(FR.Maze)
local Symbols = require(FR.Symbols)
local Dressing = require(script.Parent.Dressing)
local hash = Hash.hash

local N, CELL = Maze.N, Maze.CELL
local T = Config.WALL_T
local DOOR_TOP = 10
local Builder = {}

-- wallVar / floorVar: Level 0 PBR MaterialVariants (MaterialService). grid: Level 0 ceiling T-grid meshes.
type Palette = { wall: Color3, wallMat: Enum.Material, wallVar: string?, floor: Color3, floorMat: Enum.Material, floorVar: string?,
	ceiling: Color3, ceilTex: string?, grid: boolean?, light: Color3, trim: Color3, accent: Color3 }

local PALETTES: { [string]: Palette } = {
	-- colours copied from the Level 0 place (wallpaper 208,190,83 / carpet 186,162,66)
	office = { wall = Color3.fromRGB(208, 190, 83), wallMat = Enum.Material.Plastic, wallVar = "L0Wallpaper",
		floor = Color3.fromRGB(186, 162, 66), floorMat = Enum.Material.Plastic, floorVar = "L0Carpet",
		ceiling = Color3.fromRGB(245, 250, 241), ceilTex = Config.Assets.CeilingTile, grid = true, light = Color3.fromRGB(255, 244, 214),
		trim = Color3.fromRGB(150, 120, 70), accent = Color3.fromRGB(196, 150, 40) },
	-- hub: stained yellow concrete and polished floor (base-camp reference), warm light
	hub = { wall = Color3.fromRGB(184, 160, 96), wallMat = Enum.Material.Concrete, floor = Color3.fromRGB(132, 112, 78),
		floorMat = Enum.Material.SmoothPlastic, ceiling = Color3.fromRGB(206, 196, 160), ceilTex = Config.Assets.CeilingTile, grid = true,
		light = Color3.fromRGB(255, 239, 213), trim = Color3.fromRGB(96, 80, 50), accent = Color3.fromRGB(230, 190, 90) },
	school = { wall = Color3.fromRGB(198, 200, 176), wallMat = Enum.Material.Concrete, floor = Color3.fromRGB(190, 190, 178),
		floorMat = Enum.Material.CeramicTiles, ceiling = Color3.fromRGB(220, 222, 214), ceilTex = Config.Assets.CeilingTile, grid = true,
		light = Color3.fromRGB(255, 236, 205), trim = Color3.fromRGB(120, 140, 110), accent = Color3.fromRGB(150, 180, 120) },
	service = { wall = Color3.fromRGB(178, 174, 156), wallMat = Enum.Material.Plaster, floor = Color3.fromRGB(123, 117, 103),
		floorMat = Enum.Material.Plastic, floorVar = "L0Carpet", ceiling = Color3.fromRGB(190, 187, 172), ceilTex = Config.Assets.CeilingTile, grid = true,
		light = Color3.fromRGB(236, 235, 221), trim = Color3.fromRGB(88, 85, 75), accent = Color3.fromRGB(173, 160, 119) },
	reservoir = { wall = Color3.fromRGB(153, 159, 149), wallMat = Enum.Material.Concrete, floor = Color3.fromRGB(94, 99, 92),
		floorMat = Enum.Material.Concrete, ceiling = Color3.fromRGB(118, 125, 119), light = Color3.fromRGB(221, 235, 227),
		trim = Color3.fromRGB(120, 190, 170), accent = Color3.fromRGB(90, 130, 170) },
	relay = { wall = Color3.fromRGB(104, 108, 102), wallMat = Enum.Material.Concrete, floor = Color3.fromRGB(78, 80, 76),
		floorMat = Enum.Material.Concrete, ceiling = Color3.fromRGB(90, 94, 90), light = Color3.fromRGB(214, 232, 255),
		trim = Color3.fromRGB(40, 96, 74), accent = Color3.fromRGB(118, 255, 152) },
	medical = { wall = Color3.fromRGB(173, 181, 168), wallMat = Enum.Material.Plaster, floor = Color3.fromRGB(120, 140, 134),
		floorMat = Enum.Material.CeramicTiles, ceiling = Color3.fromRGB(211, 214, 204), ceilTex = Config.Assets.CeilingTile, grid = true,
		light = Color3.fromRGB(236, 245, 231), trim = Color3.fromRGB(91, 107, 100), accent = Color3.fromRGB(143, 177, 161) },
	research = { wall = Color3.fromRGB(111, 127, 133), wallMat = Enum.Material.Concrete, floor = Color3.fromRGB(76, 82, 83),
		floorMat = Enum.Material.Concrete, ceiling = Color3.fromRGB(141, 149, 146), ceilTex = Config.Assets.CeilingTile, grid = true,
		light = Color3.fromRGB(215, 231, 240), trim = Color3.fromRGB(58, 68, 69), accent = Color3.fromRGB(132, 168, 180) },
	mall = { wall = Color3.fromRGB(176, 161, 144), wallMat = Enum.Material.Plaster, floor = Color3.fromRGB(163, 153, 143),
		floorMat = Enum.Material.Marble, ceiling = Color3.fromRGB(205, 196, 179), ceilTex = Config.Assets.CeilingTile, grid = true,
		light = Color3.fromRGB(249, 234, 216), trim = Color3.fromRGB(105, 91, 82), accent = Color3.fromRGB(195, 154, 99) },
}
Builder.PALETTES = PALETTES

type Ctx = { model: Model, origin: Vector3, pal: Palette, seed: number, cx: number, cz: number }

local function part(ctx: Ctx, size: Vector3, pos: Vector3, color: Color3, mat: Enum.Material?, props: { [string]: any }?): BasePart
	local p = Instance.new("Part")
	p.Anchored = true
	p.Size = size
	p.CFrame = CFrame.new(ctx.origin + pos)
	p.Color = color
	p.Material = mat or Enum.Material.SmoothPlastic
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.CastShadow = true -- structure blocks fixture light; decor passes CastShadow = false
	if props then for k, v in pairs(props) do (p :: any)[k] = v end end
	p.Parent = ctx.model
	return p
end

local propKit: Instance? = nil
local function kitPart(name: string): BasePart?
	propKit = propKit or ServerStorage:FindFirstChild("FreeRunPropKit")
	local src = propKit and propKit:FindFirstChild(name, true)
	return if src and src:IsA("BasePart") then src:Clone() else nil
end

-- Level 0 kit mesh (no collide / no query), placed by chunk-local CFrame and stretched to size.
local function kitMesh(ctx: Ctx, name: string, cf: CFrame, size: Vector3?): BasePart?
	local p = kitPart(name)
	if not p then return nil end
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	if size then p.Size = size end
	p.CFrame = CFrame.new(ctx.origin) * cf
	p.Parent = ctx.model
	return p
end

local function prop(ctx: Ctx, name: string, x: number, z: number, rotY: number?, y: number?): BasePart?
	propKit = propKit or ServerStorage:FindFirstChild("FreeRunPropKit")
	local src = propKit and propKit:FindFirstChild(name, true)
	if src and src:IsA("Model") then -- multi-part import (Kostco kit): pivot sits at the bottom centre
		local m = src:Clone()
		m:PivotTo(CFrame.new(ctx.origin + Vector3.new(x, y or 0, z)) * CFrame.Angles(0, math.rad(rotY or 0), 0))
		m.Parent = ctx.model
		return m.PrimaryPart
	end
	local p = kitPart(name)
	if not p then return nil end
	p.Anchored = true
	p.CastShadow = false
	p.CFrame = CFrame.new(ctx.origin + Vector3.new(x, p.Size.Y / 2 + (y or 0), z)) * CFrame.Angles(0, math.rad(rotY or 0), 0)
	p.Parent = ctx.model
	return p
end

-- Sector kit pieces (Blender batch 4) are used when imported; until then the halls keep their simple stand-ins.
local function hasKit(name: string): boolean
	propKit = propKit or ServerStorage:FindFirstChild("FreeRunPropKit")
	return propKit ~= nil and propKit:FindFirstChild(name, true) ~= nil
end

local function pointLight(ctx: Ctx, x: number, y: number, z: number, color: Color3, brightness: number, range: number, size: number?)
	local p = part(ctx, Vector3.new(size or 1, size or 1, size or 1), Vector3.new(x, y, z), color, Enum.Material.Neon, { CanCollide = false, CanQuery = false, CastShadow = false, Shape = Enum.PartType.Ball })
	local l = Instance.new("PointLight")
	l.Color, l.Brightness, l.Range, l.Shadows = color, brightness, range, false
	l.Parent = p
	return p
end

local function sign(p: BasePart, face: Enum.NormalId, text: string, color: Color3?)
	local g = Instance.new("SurfaceGui")
	g.Face = face
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = 40
	g.LightInfluence = 0
	g.MaxDistance = 140
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.Michroma
	t.TextScaled = true
	t.TextColor3 = color or Config.Colors.Text
	t.Text = text
	t.Parent = g
	g.Parent = p
	return g
end

-- Decor randomness (stream 200), separate from layout picks.
local function decor(ctx: Ctx, i: number): number
	return hash(ctx.seed, ctx.cx * 4096 + i, ctx.cz, 200)
end

---------------------------------------------------------------- walls
-- One straight wall piece on a grid line (axis "X": runs along x at z = fixed), from a to b, y0..y1, wallpapered.
local function wallPiece(ctx: Ctx, axis: string, fixed: number, a: number, b: number, y0: number, y1: number, faces: { number }?)
	if b - a < .05 or y1 - y0 < .05 then return end
	local mid, len = (a + b) / 2, b - a
	local size = if axis == "X" then Vector3.new(len, y1 - y0, T) else Vector3.new(T, y1 - y0, len)
	local pos = if axis == "X" then Vector3.new(mid, (y0 + y1) / 2, fixed) else Vector3.new(fixed, (y0 + y1) / 2, mid)
	local p = part(ctx, size, pos, ctx.pal.wall, ctx.pal.wallMat)
	p.Name = "Wall"
	if ctx.pal.wallVar then p.MaterialVariant = ctx.pal.wallVar end
	if y0 == 0 and ctx.pal.wallVar then
		-- Level 0 baseboard on the walkable faces (mesh X = length, front = -Z)
		for _, side in ipairs(faces or { -1, 1 }) do
			local off = side * (T / 2 + .15)
			local cf = if axis == "X" then CFrame.new(mid, .82, fixed + off) * CFrame.Angles(0, if side > 0 then math.pi else 0, 0)
				else CFrame.new(fixed + off, .82, mid) * CFrame.Angles(0, if side > 0 then -math.pi / 2 else math.pi / 2, 0)
			kitMesh(ctx, "L0Baseboard", cf, Vector3.new(len, 1.64, .3))
		end
	end
end

type EdgeInfo = { kind: string?, lo: Maze.Room?, hi: Maze.Room? } -- lo = west / south side, hi = east / north side

-- All wall lines a chunk owns: x = 0..N-1 lines (west boundary + interior) and z = 0..N-1 lines.
-- Painted steel corner guard (Modules.L0WallCap: one mesh, front -Z) on a wall end at `at` along the wall line,
-- facing `dir` (+1 = towards +along) into an opening, stretched to the opening height.
local function jamb(ctx: Ctx, axis: string, fixed: number, at: number, dir: number, top: number)
	propKit = propKit or ServerStorage:FindFirstChild("FreeRunPropKit")
	local mod = propKit and propKit:FindFirstChild("Modules") and propKit.Modules:FindFirstChild("L0WallCap")
	if not mod then return end
	local p = (mod:FindFirstChild("WallCap") :: BasePart):Clone()
	p.Size = Vector3.new(p.Size.X, top, p.Size.Z)
	-- the mesh centre sits half its depth behind the face; lookAt turns local -Z to the facing direction
	local face = if axis == "Z" then Vector3.new(0, 0, dir) else Vector3.new(dir, 0, 0)
	local pos = (if axis == "Z" then Vector3.new(fixed, top / 2, at) else Vector3.new(at, top / 2, fixed)) - face * (p.Size.Z / 2 - .03)
	p.CFrame = CFrame.lookAt(ctx.origin + pos, ctx.origin + pos + face)
	p.Parent = ctx.model
end

local function buildWalls(ctx: Ctx, c: Maze.Chunk, west: Maze.Chunk, south: Maze.Chunk, state: any)
	local function info(axis: string, g: number, k: number): EdgeInfo
		-- axis "Z": line x = g, cell row j = k; axis "X": line z = g, cell column i = k
		local lo, hi, kind
		if axis == "Z" then
			hi = c.rooms[c.cell[Maze.idx(g, k)]]
			if g == 0 then
				lo = west.rooms[west.cell[Maze.idx(N - 1, k)]]
				kind = if table.find(c.portals.W, k) then "open" else nil
			else
				lo = c.rooms[c.cell[Maze.idx(g - 1, k)]]
				kind = if lo == hi then "same" else c.openE[(g - 1) * N + k]
			end
		else
			hi = c.rooms[c.cell[Maze.idx(k, g)]]
			if g == 0 then
				lo = south.rooms[south.cell[Maze.idx(k, N - 1)]]
				kind = if table.find(c.portals.S, k) then "open" else nil
			else
				lo = c.rooms[c.cell[Maze.idx(k, g - 1)]]
				kind = if lo == hi then "same" else c.openN[k * N + g - 1]
			end
		end
		return { kind = kind, lo = if lo.void then nil else lo, hi = if hi.void then nil else hi }
	end
	local function heights(e: EdgeInfo): (number, number)
		local a, b = e.lo and e.lo.h, e.hi and e.hi.h
		if a and b then return math.min(a, b), math.max(a, b) end
		local h = a or b or 0
		return h, h
	end
	for _, axis in ipairs({ "Z", "X" }) do
		for g = 0, N - 1 do
			local line: { [number]: EdgeInfo } = {}
			for k = 0, N - 1 do line[k] = info(axis, g, k) end
			local fixed = g * CELL
			local k = 0
			while k < N do
				local e = line[k]
				local hmin, hmax = heights(e)
				if e.kind == "same" or (not e.lo and not e.hi) then
					k += 1
				elseif e.kind == nil then
					-- solid: merge the run of closed edges with the same height and the same walkable faces
					local faces = {}
					if e.lo then table.insert(faces, -1) end
					if e.hi then table.insert(faces, 1) end
					local k1 = k
					while k1 + 1 < N do
						local n = line[k1 + 1]
						local _, nh = heights(n)
						if n.kind ~= nil or nh ~= hmax or (n.lo ~= nil) ~= (e.lo ~= nil) or (n.hi ~= nil) ~= (e.hi ~= nil) then break end
						k1 += 1
					end
					wallPiece(ctx, axis, fixed, k * CELL - T / 2, (k1 + 1) * CELL + T / 2, 0, hmax, faces)
					k = k1 + 1
				else
					-- opening: header between the two ceilings, a door lintel when it is a lone doorway
					local a, b = k * CELL, (k + 1) * CELL
					if hmax > hmin then wallPiece(ctx, axis, fixed, a, b, hmin, hmax) end
					local prev, nxt = line[k - 1], line[k + 1]
					local lone = (not prev or prev.kind == nil) and (not nxt or nxt.kind == nil)
					local mid = (a + b) / 2
					local lintel = e.kind == "open" and lone and hmin > DOOR_TOP + .5 and decor(ctx, g * 64 + k + (if axis == "X" then 2000 else 0)) < (if c.region == "backrooms" or c.region == "maze" then .2 else .6) -- Level 0 openings mostly run to the ceiling
					if e.kind == "open" then
						-- Blender corner guards wrap the wall ends either side of the opening (walls overhang T/2 into it)
						local top = if lintel then DOOR_TOP else hmin
						if prev and prev.kind == nil and (prev.lo or prev.hi) then jamb(ctx, axis, fixed, a + T / 2, 1, top) end
						if nxt and nxt.kind == nil and (nxt.lo or nxt.hi) then jamb(ctx, axis, fixed, b - T / 2, -1, top) end
					end
					if lintel then
						wallPiece(ctx, axis, fixed, a, b, DOOR_TOP, hmin)
					elseif e.kind == "shutter" or e.kind == "sealed" then
						local size = if axis == "X" then Vector3.new(CELL, hmin, 1.2) else Vector3.new(1.2, hmin, CELL)
						local pos = if axis == "X" then Vector3.new(mid, hmin / 2, fixed) else Vector3.new(fixed, hmin / 2, mid)
						if e.kind == "shutter" then
							local opened = c.relay ~= nil and state.relays[c.relay.id] == true
							local sh = part(ctx, size, pos + Vector3.new(0, if opened then hmin - 1 else 0, 0), Color3.fromRGB(180, 150, 40), Enum.Material.CorrodedMetal)
							sh.Name, sh.CanCollide = "Shutter", not opened
							sh:SetAttribute("ShutterId", c.relay and c.relay.id)
							sh:SetAttribute("Rise", hmin - 1)
							for _, f in ipairs(if axis == "X" then { Enum.NormalId.Front, Enum.NormalId.Back } else { Enum.NormalId.Left, Enum.NormalId.Right }) do
								sign(sh, f, "SERVICE LINE\nRELAY LOCKED", Color3.fromRGB(30, 30, 30))
							end
							local lp = if axis == "X" then pos + Vector3.new(CELL / 2 - 1, hmin / 2 - 1.5, 1.2) else pos + Vector3.new(1.2, hmin / 2 - 1.5, CELL / 2 - 1)
							local lamp = pointLight(ctx, lp.X, lp.Y, lp.Z, if opened then Config.Colors.Green else Config.Colors.Red, 1.5, 12, .6)
							lamp.Name = "ShutterLamp"
							lamp:SetAttribute("ShutterId", c.relay and c.relay.id)
						elseif not state.revealed[Maze.key(c.cx, c.cz)] then
							part(ctx, size, pos, Color3.fromRGB(120, 116, 104), Enum.Material.DiamondPlate).Name = "SealedDoor"
						end
					end
					-- region threshold: a lit sign over boundary portals between different regions
					local other = if axis == "Z" then west else south
					if g == 0 and other.region ~= c.region then
						local along = axis == "X"
						local plate = part(ctx, if along then Vector3.new(CELL - 2, 2, 1.6) else Vector3.new(1.6, 2, CELL - 2),
							if along then Vector3.new(mid, hmin - 1.2, fixed) else Vector3.new(fixed, hmin - 1.2, mid), Color3.fromRGB(20, 24, 22))
						plate.Name = "ThresholdSign"
						-- the west / south face is seen from the neighbour: it names this region, and the other face names the neighbour
						sign(plate, if along then Enum.NormalId.Front else Enum.NormalId.Left, "> " .. string.upper(c.recipe.label), PALETTES[c.recipe.theme].accent)
						sign(plate, if along then Enum.NormalId.Back else Enum.NormalId.Right, "> " .. string.upper(other.recipe.label), PALETTES[other.recipe.theme].accent)
					end
					k += 1
				end
			end
		end
	end
end

---------------------------------------------------------------- ceilings + lights
-- Metric panels come from one Blender export. Require the whole family before
-- using it so every rectangle in a streamed chunk gets the same seam and lens scale.
local function acousticPanels(): { [string]: BasePart }?
	propKit = propKit or ServerStorage:FindFirstChild("FreeRunPropKit")
	local first = propKit and propKit:FindFirstChild("L0Acoustic1x1", true)
	if not first or not first:IsA("BasePart") or not first.Parent then return nil end
	local panels: { [string]: BasePart } = {}
	for w = 1, 4 do
		for d = 1, 4 do
			local id = ("%dx%d"):format(w, d)
			local template = first.Parent:FindFirstChild("L0Acoustic" .. id)
			if not template or not template:IsA("BasePart") then return nil end
			panels[id] = template
		end
	end
	return panels
end

-- Greedy rectangles of walkable cells with equal ceiling height: few big ceiling parts per chunk.
local function buildCeilings(ctx: Ctx, c: Maze.Chunk)
	local used: { [number]: boolean } = {}
	local panels = if ctx.pal.grid then acousticPanels() else nil
	local function hAt(i: number, j: number): number
		local r = c.rooms[c.cell[Maze.idx(i, j)]]
		return if r.void then 0 else r.h
	end
	for j = 0, N - 1 do
		for i = 0, N - 1 do
			local h = hAt(i, j)
			if h == 0 or used[Maze.idx(i, j)] then continue end
			local i1 = i
			while i1 + 1 < N and hAt(i1 + 1, j) == h and not used[Maze.idx(i1 + 1, j)] do i1 += 1 end
			local j1 = j
			while j1 + 1 < N do
				local ok = true
				for x = i, i1 do if hAt(x, j1 + 1) ~= h or used[Maze.idx(x, j1 + 1)] then ok = false; break end end
				if not ok then break end
				j1 += 1
			end
			for x = i, i1 do for z = j, j1 do used[Maze.idx(x, z)] = true end end
			local sx, sz = (i1 - i + 1) * CELL, (j1 - j + 1) * CELL
			local ceil = part(ctx, Vector3.new(sx, 1, sz), Vector3.new(i * CELL + sx / 2, h + .5, j * CELL + sz / 2), ctx.pal.ceiling)
			ceil.Name = "Ceiling"
			if panels then
				for x = i, i1, 4 do
					for z = j, j1, 4 do
						local w, d = math.min(4, i1 - x + 1), math.min(4, j1 - z + 1)
						local sheet = panels[("%dx%d"):format(w, d)]:Clone()
						sheet.Anchored, sheet.CanCollide, sheet.CanQuery, sheet.CanTouch, sheet.CastShadow = true, false, false, false, false
						sheet.CFrame = CFrame.new(ctx.origin + Vector3.new((x + w / 2) * CELL, h - sheet.Size.Y / 2 - .005, (z + d / 2) * CELL))
						sheet.Parent = ctx.model
					end
				end
			elseif ctx.pal.grid and ctx.pal.ceilTex then
				local t = Instance.new("Texture")
				t.Texture, t.Face, t.Color3 = ctx.pal.ceilTex, Enum.NormalId.Bottom, ctx.pal.ceiling
				t.StudsPerTileU, t.StudsPerTileV = 8, 8 -- four square bays per texture repeat
				t.Parent = ceil
			end
		end
	end
	if panels or not ctx.pal.grid then return end
	-- The Blender sheet contains 24 x 24 bays. Keep its physical pitch constant
	-- across halls. At height steps, lower slabs conceal the upper grid.
	local span = 4 * CELL
	for i = 0, N - 1, 4 do
		for j = 0, N - 1, 4 do
			local h = 0
			for x = i, i + 3 do
				for z = j, j + 3 do h = math.max(h, hAt(x, z)) end
			end
			if h > 0 then
				local center = Vector3.new((i + 2) * CELL, h - .04, (j + 2) * CELL)
				kitMesh(ctx, "L0CeilingGrid", CFrame.fromMatrix(center, -Vector3.xAxis, Vector3.zAxis, Vector3.yAxis), Vector3.new(span, span, .075))
			end
		end
	end
end

local NEON_GREY = Color3.fromRGB(163, 162, 165)
local DEAD = Color3.fromRGB(120, 118, 110)
-- Level 0 troffers: a pair of Blender 2x4 parabolic fixtures (Modules.L0Troffer, pivot = ceiling plane), long axis along z.
-- The lamp part keeps the LightPanel / DeadPanel names the client blackout and the clip test look for.
local WHITE = Color3.new(1, 1, 1)
local function troffer(ctx: Ctx, x: number, h: number, z: number, state: number, color: Color3, shadows: boolean)
	propKit = propKit or ServerStorage:FindFirstChild("FreeRunPropKit")
	local mods = propKit and propKit:FindFirstChild("Modules")
	local pair = mods and mods:FindFirstChild("L0TrofferPair") -- batch 3: both fixtures in 2 meshes (Body, Lamp)
	local mod = mods and mods:FindFirstChild("L0Troffer")
	local dead = state == 2
	local p: BasePart
	if pair then
		local m = pair:Clone()
		m:PivotTo(CFrame.new(ctx.origin + Vector3.new(x, h, z)) * CFrame.Angles(0, math.pi / 2, 0))
		p = m:FindFirstChild("Lamp") :: BasePart
		p.Name = if dead then "DeadPanel" else "LightPanel"
		if dead then p.Color, p.Material = DEAD, Enum.Material.SmoothPlastic else p.Color = color:Lerp(WHITE, .45) end
		m.Parent = ctx.model
	elseif mod then
		for k, dz in ipairs({ -2.6, 2.6 }) do
			local m = mod:Clone()
			m:PivotTo(CFrame.new(ctx.origin + Vector3.new(x, h, z + dz)) * CFrame.Angles(0, math.pi / 2, 0))
			local lamp = m:FindFirstChild("Lamp") :: BasePart
			lamp.Name = if dead then "DeadPanel" else "LightPanel"
			if dead then lamp.Color, lamp.Material = DEAD, Enum.Material.SmoothPlastic else lamp.Color = color:Lerp(WHITE, .45) end
			m.Parent = ctx.model
			if k == 1 then p = lamp end
		end
	else
		kitMesh(ctx, "L0Fixture", CFrame.fromMatrix(Vector3.new(x, h - .16, z), Vector3.zAxis, Vector3.xAxis, Vector3.yAxis))
		p = part(ctx, Vector3.new(6.08, .3, 12.28), Vector3.new(x, h - .2, z), if dead then DEAD else color:Lerp(NEON_GREY, .4),
			if dead then Enum.Material.SmoothPlastic else Enum.Material.Neon, { CanCollide = false, CanQuery = false, CastShadow = false })
		p.Name = if dead then "DeadPanel" else "LightPanel"
	end
	if state ~= 1 then return end
	local l = Instance.new("SurfaceLight")
	l.Face = Enum.NormalId.Bottom
	l.Color = color
	l.Brightness = 1.25 -- dense fixtures overlap: brighter or wider washes every wall flat yellow
	l.Range = 24
	l.Angle = 130
	l.Shadows = shadows -- shadow budget: 1 in 4 lit fixtures
	l.Parent = p
end

---------------------------------------------------------------- special rooms
local function roomBounds(r: Maze.Room): (number, number, number, number)
	return r.x * CELL, r.z * CELL, (r.x + r.w) * CELL, (r.z + r.d) * CELL
end

-- Rally station: break nook with a tall green rally lamp (the callable silhouette) and the survey console.
local function station(ctx: Ctx, c: Maze.Chunk)
	local st = c.station :: { i: number, j: number, room: number }
	local r = c.rooms[st.room]
	local xa, za, xb, zb = roomBounds(r)
	local cx, cz = (xa + xb) / 2, (za + zb) / 2
	local label = if c.region == "hub" then "CENTRAL HUB" else ("WAYPOINT %d.%d"):format(c.cx, c.cz)
	-- Outside the hub, a waypoint can be just two cells wide. Fit the complete
	-- table and chairs inside its wall faces, with room for the chair backs.
	local tableX = math.clamp(cx - 8, xa + 5.9, xb - 5.9)
	local tableZ = math.clamp(cz - 6, za + 2.6, zb - 2.6)
	prop(ctx, "L0Table", tableX, tableZ, 0)
	prop(ctx, "L0PlainChair", tableX - 4.25, tableZ, -90)
	prop(ctx, "L0PlainChair", tableX + 4.25, tableZ, 90)
	local pole = part(ctx, Vector3.new(1, 10, 1), Vector3.new(cx, 5, cz), Color3.fromRGB(40, 50, 46), Enum.Material.Metal)
	pole.Name = "RallyPole"
	local lamp = pointLight(ctx, cx, 10.2, cz, Config.Colors.Green, .5, 10, 2.2) -- a cue, not the room light
	lamp.Name = "RallyLamp"
	local console = prop(ctx, "Desk", cx + 6, cz, 0) or part(ctx, Vector3.new(4, 4, 2.5), Vector3.new(cx + 6, 2, cz), Color3.fromRGB(30, 40, 36), Enum.Material.Metal)
	console.Name = "SurveyConsole"
	local crt = prop(ctx, "CRT", cx + 6, cz + .2, 0, console.Size.Y)
	local top = console.Size.Y + (if crt then crt.Size.Y / 2 else 2.6)
	local screen = part(ctx, Vector3.new(1.9, 1.4, .05), Vector3.new(cx + 6, top, cz - (if crt then crt.Size.Z / 2 - .1 else 1.2)), Config.Colors.Background, Enum.Material.Neon, { CanCollide = false, Transparency = .15 })
	sign(screen, Enum.NormalId.Front, label, Config.Colors.Green)
	if r.w >= 3 and r.d >= 3 then
		-- The hub map camp has a second table at (+8,+10). Keep the cabinet
		-- beside its own survey desk so it cannot cut into that tabletop.
		if c.region == "hub" then prop(ctx, "FilingCabinet", cx + 12, cz, 180)
		else prop(ctx, "FilingCabinet", cx + 9, cz + 8, 180) end
		prop(ctx, "L0Cooler", cx - 10, cz + 8, 180)
	end
	ctx.model:SetAttribute("Station", label)
	ctx.model:SetAttribute("StationPos", Maze.stationPos(ctx.seed, c.cx, c.cz))
	console:SetAttribute("Station", label)
end

-- Trace the Relay: a hanging symbol display on one side of the room, the setting panel on the other.
local function relay(ctx: Ctx, c: Maze.Chunk)
	local rl = c.relay :: { room: number, id: string }
	local r = c.rooms[rl.room]
	local xa, za, xb, zb = roomBounds(r)
	local cx, cz = (xa + xb) / 2, (za + zb) / 2
	local off = math.min((zb - za) / 2 - 3, 10)
	local code = Symbols.codeFor(Maze.relaySeed(ctx.seed, rl.id) :: number)
	local display = part(ctx, Vector3.new(10, 3.6, .5), Vector3.new(cx, r.h - 3, cz + off), Config.Colors.Background, Enum.Material.Neon, { CanCollide = false })
	display.Name = "RelayDisplay"
	local g = sign(display, Enum.NormalId.Front, Symbols.render(code), Config.Colors.Amber)
	g.MaxDistance = 26 -- readable only up close
	display:SetAttribute("RelaySymbols", Symbols.render(code))
	for s = -1, 1, 2 do part(ctx, Vector3.new(.15, 1.2, .15), Vector3.new(cx + s * 4.5, r.h - .6, cz + off), Color3.fromRGB(40, 40, 40), Enum.Material.Metal) end
	pointLight(ctx, cx, r.h - 6, cz + off - 3, Config.Colors.Amber, 1.2, 16)
	local panel = part(ctx, Vector3.new(12, 6, 1.5), Vector3.new(cx, 3, cz - off), Color3.fromRGB(40, 46, 44), Enum.Material.Metal)
	panel.Name = "RelayPanel"
	panel:SetAttribute("RelayId", rl.id)
	for i = 1, 3 do
		local slot = part(ctx, Vector3.new(2.6, 2.6, .4), Vector3.new(cx - 4 + (i - 1) * 4, 4.2, cz - off - .9), Config.Colors.Panel, Enum.Material.Neon, { CanCollide = false })
		slot.Name = "RelaySlot" .. i
		slot:SetAttribute("RelayId", rl.id)
		slot:SetAttribute("Slot", i)
		sign(slot, Enum.NormalId.Front, "?", Config.Colors.Text)
	end
	pointLight(ctx, cx, 9, cz - off - 4, Config.Colors.Green, 1, 18)
	ctx.model:SetAttribute("Relay", rl.id)
end

-- Residential rooms: a dorm block. Beds head-to-wall in pairs along the closed long walls, lockers on the closed end walls.
-- Closed-edge tests match Dressing.wallSpots.
local function closedSide(c: Maze.Chunk, r: Maze.Room, side: string, k: number): boolean
	if side == "S" then return if r.z == 0 then not table.find(c.portals.S, k) else c.openN[k * N + r.z - 1] == nil end
	if side == "N" then return if r.z + r.d == N then not table.find(c.portals.N, k) else c.openN[k * N + r.z + r.d - 1] == nil end
	if side == "W" then return if r.x == 0 then not table.find(c.portals.W, k) else c.openE[(r.x - 1) * N + k] == nil end
	return if r.x + r.w == N then not table.find(c.portals.E, k) else c.openE[(r.x + r.w - 1) * N + k] == nil
end

local function dorm(ctx: Ctx, c: Maze.Chunk, r: Maze.Room)
	local xa, za, xb, zb = roomBounds(r)
	for i = r.x, r.x + r.w - 1 do
		for _, side in ipairs({ { closedSide(c, r, "S", i), za + 4.6, 0 }, { closedSide(c, r, "N", i), zb - 4.6, 180 } }) do
			if not side[1] then continue end
			for k = -1, 1, 2 do
				if (i == r.x and k < 0) or (i == r.x + r.w - 1 and k > 0) then continue end -- corner cells: keep the end walls' lockers and doors clear
				local bx = (i + .5) * CELL + k * 3.2
				local bed = prop(ctx, "AsylumBed", bx, side[2], side[3])
				local roll = decor(ctx, i * 7 + k + side[3] + r.id * 97)
				if roll < .3 and bed then
					local socket = bed:FindFirstChild("TeddySupport")
					local perch = if socket and socket:IsA("Attachment") then socket.WorldPosition - ctx.origin
						else Vector3.new(bx, 1.9, side[2] + (if side[3] == 0 then -2.6 else 2.6))
					prop(ctx, "L0Teddy", perch.X, perch.Z, side[3] + 180, perch.Y)
				elseif roll < .45 and (r.d >= 3 or side[3] == 0) then
					-- A square footlocker clears the frame. Keep the opposing side of
					-- a two-cell dorm aisle open for players passing one another.
					prop(ctx, "CardboardBox", bx, side[2] + (if side[3] == 0 then 5.45 else -5.45), side[3])
				end
			end
		end
	end
	for j = r.z, r.z + r.d - 1 do
		for k = -1, 1, 2 do
			local lz = (j + .5) * CELL + k * 1.45
			if closedSide(c, r, "W", j) then prop(ctx, "L0LockerBody", xa + 1.5, lz, -90) end
			if closedSide(c, r, "E", j) then prop(ctx, "L0LockerBody", xb - 1.5, lz, 90) end
		end
	end
end

-- Service rooms: an abandoned office floor. Desk pods on the inner cells (walls stay free for the dressing), chairs pushed back.
local function office(ctx: Ctx, r: Maze.Room)
	for i = r.x + 1, r.x + r.w - 2 do -- inner cells only (rooms of 3x3 and up): doors and wall dressing stay clear
		for j = r.z + 1, r.z + r.d - 2 do
			if (i + j) % 2 == 1 then continue end -- checkerboard keeps aisles open
			local x, z = (i + .5) * CELL, (j + .5) * CELL
			local roll = decor(ctx, 5000 + i * N + j)
			local rot = if roll < .5 then 0 else 180
			local dir = if rot == 0 then -1 else 1 -- desk front (drawers, screen) faces -Z at rot 0
			local desk = prop(ctx, "Desk", x, z, rot)
			if desk then prop(ctx, "CRT", x - 1, z, rot, desk.Position.Y + desk.Size.Y / 2) end
			prop(ctx, "L0PlainChair", x + .4 + roll, z + dir * 3.2, rot + 180 + (roll - .5) * 50)
			if roll > .75 then prop(ctx, "FilingCabinet", x + 4.2, z, rot) end
		end
	end
end

-- The destination wings use the same room-relative fixtures when a hall rotates.
-- The importer sets a floor pivot and a -Z front (a rear-edge pivot for shopfronts).
local function wingKit(ctx: Ctx, name: string, location: CFrame): boolean
	propKit = propKit or ServerStorage:FindFirstChild("FreeRunPropKit")
	local template = propKit and propKit:FindFirstChild(name, true)
	if not template or not (template:IsA("Model") or template:IsA("BasePart")) then return false end
	local piece = template:Clone() :: PVInstance
	piece:PivotTo(CFrame.new(ctx.origin) * location)
	piece.Parent = ctx.model
	return true
end

-- Local -Z points into the room. Openings and chunk portals never receive panels.
local function closedWallCells(c: Maze.Chunk, r: Maze.Room, skipEnds: boolean, visit: (CFrame) -> ())
	local xa, za, xb, zb = roomBounds(r)
	local margin = if skipEnds then 1 else 0
	local inset = T / 2 + .04
	local function edge(side: string, k: number, x: number, z: number, yaw: number)
		if closedSide(c, r, side, k) then visit(CFrame.new(x, 0, z) * CFrame.Angles(0, math.rad(yaw), 0)) end
	end
	for i = r.x + margin, r.x + r.w - 1 - margin do
		edge("S", i, (i + .5) * CELL, za + inset, 180)
		edge("N", i, (i + .5) * CELL, zb - inset, 0)
	end
	for j = r.z + margin, r.z + r.d - 1 - margin do
		edge("W", j, xa + inset, (j + .5) * CELL, -90)
		edge("E", j, xb - inset, (j + .5) * CELL, 90)
	end
end

local function wingRoom(ctx: Ctx, c: Maze.Chunk, r: Maze.Room, landmark: boolean)
	local xa, za, xb, zb = roomBounds(r)
	local yaw = if r.w >= r.d then 0 else 90
	local origin = CFrame.new((xa + xb)/2, 0, (za + zb)/2) * CFrame.Angles(0, math.rad(yaw), 0)
	local halfWidth = math.max(r.w, r.d) * CELL / 2
	local halfDepth = math.min(r.w, r.d) * CELL / 2
	local function at(u: number, v: number, rot: number): CFrame
		return origin * CFrame.new(u, 0, v) * CFrame.Angles(0, math.rad(rot), 0)
	end
	local function stock(name: string, u: number, v: number, rot: number, height: number?): BasePart?
		local p = at(u, v, rot).Position
		return prop(ctx, name, p.X, p.Z, yaw + rot, height)
	end
	local function screenDesk(u: number, v: number)
		local desk = stock("Desk", u, v, 0)
		if desk then stock("CRT", u - .65, v, 0, desk.Position.Y + desk.Size.Y / 2) end
	end
	if c.region == "medical" then
		-- Keep at least a six-stud circulation strip around equipment in the hall.
		local line = if landmark then halfDepth - 10 else 0
		local count = if landmark then 3 else 1
		for bay = 1, count do
			local u = if landmark then (bay - 2) * (halfWidth - 13) else -3
			if not wingKit(ctx, "MedicalExamCouch", at(u, line, 180)) then stock("AsylumBed", u, line, 180) end
			if not wingKit(ctx, "MedicalVitalsCart", at(u + 5, line + .5, 180)) then stock("AsylumCart", u + 5, line + .5, 180) end
			if landmark and bay ~= 3 then wingKit(ctx, "MedicalPrivacyScreen", at(u - 5, line - 1, 90)) end
		end
		if landmark then
			screenDesk(-halfWidth + 14, -halfDepth + 11)
			stock("L0PlainChair", -halfWidth + 14, -halfDepth + 6.5, 180)
			stock("AsylumCabinetA", halfWidth - 12, -halfDepth + 11, 0)
		end
	elseif c.region == "research" then
		local v = if landmark then halfDepth - 12 else 0
		local u = if landmark then -halfWidth + 17 else 0
		local desired = at(u, v, 0)
		local bay, nearest = desired, math.huge
		closedWallCells(c, r, false, function(face)
			local anchor = face * CFrame.new(0, 0, -2.24)
			local dist = (anchor.Position - desired.Position).Magnitude
			if dist < nearest then bay, nearest = anchor, dist end
		end)
		if not wingKit(ctx, "ResearchObservationBay", bay) then
			screenDesk(u, v)
			stock("L0Tripod", u + 6, v - 1, 180)
		end
		if landmark then
			screenDesk(halfWidth - 15, -halfDepth + 13)
			stock("FilingCabinet", halfWidth - 9, -halfDepth + 13, 0)
			stock("L0PlainChair", halfWidth - 15, -halfDepth + 8.5, 180)
		end
	elseif c.region == "mall" then
		-- Shopfronts only attach to closed stretches, never doors or portal cells.
		-- Skip both end cells so perpendicular walls and corner trim stay clear.
		local bays: { CFrame } = {}
		closedWallCells(c, r, true, function(face) table.insert(bays, face) end)
		table.sort(bays, function(a, b)
			local da, db = (a.Position - origin.Position).Magnitude, (b.Position - origin.Position).Magnitude
			if da ~= db then return da < db end
			if a.X ~= b.X then return a.X < b.X end
			return a.Z < b.Z
		end)
		local installed: { Vector3 } = {}
		for _, bay in bays do
			local clear = true
			for _, other in installed do
				if (bay.Position - other).Magnitude < 28 then clear = false; break end
			end
			if not clear then continue end
			wingKit(ctx, "MallStorefrontBay", bay)
			table.insert(installed, bay.Position)
			if #installed >= (if landmark then 5 else 1) then break end
		end
		-- Food-court islands sit off the central concourse and away from the doors.
		local u = if landmark then -halfWidth * .44 else 0
		local v = if landmark then halfDepth * .43 else 0
		stock("L0Table", u, v, 0)
		stock("L0PlainChair", u - 4.25, v, -90)
		stock("L0PlainChair", u + 4.25, v, 90)
		if landmark then
			stock("L0Table", halfWidth * .44, -v, 0)
			stock("L0PlainChair", halfWidth * .44 + 4.45, -v + .2, 80)
			stock("L0Vending", halfWidth * .32, v, 0)
		end
	end
end

local function destinationWing(region: string): boolean
	return region == "medical" or region == "research" or region == "mall"
end

-- Sector halls.
local function hall(ctx: Ctx, c: Maze.Chunk, r: Maze.Room)
	local xa, za, xb, zb = roomBounds(r)
	local cx, cz = (xa + xb) / 2, (za + zb) / 2
	if destinationWing(c.region) then
		wingRoom(ctx, c, r, true)
	elseif c.region == "storage" then
		for z = za + 14, zb - 14, 16 do
			for x = xa + 10, xb - 10, 5.4 do
				if math.abs(x - cx) > 6 then prop(ctx, "StorageRack", x, z, 0) end -- cross aisle down the middle
			end
		end
	elseif c.region == "filtration" then
		local w = part(ctx, Vector3.new(xb - xa - 24, .4, zb - za - 24), Vector3.new(cx, .15, cz), Color3.fromRGB(37, 56, 53), Enum.Material.Glass,
			{ Transparency = .44, Reflectance = .08, CanCollide = false, CanQuery = false })
		w.Name = "Water"
		if hasKit("FiltrationTank") then
			-- tank rows on the two long margins around the basin, a pump between every other pair, a header pipe over each row
			for _, z in ipairs({ za + 6, zb - 6 }) do
				for x = xa + 8, xb - 8, 11 do
					prop(ctx, "FiltrationTank", x, z, if z < cz then 180 else 0) -- kit fronts face -Z: ladder and gauge toward the basin
					if (x - xa) % 22 < 11 and x + 5.5 < xb - 8 then prop(ctx, "PumpUnit", x + 5.5, z + (if z < cz then 3 else -3), 90) end -- long axis along z so it fits the 3.9-stud gap between tanks
				end
				for x = xa + 6, xb - 6, 12 do prop(ctx, "PipeRun", x, z, 0, r.h - 2) end
			end
		end
	elseif c.region == "utilities" then
		if hasKit("PipeRun") then
			-- a pipe rack along the hall ceiling, valves on the low line, breakers and pumps on the walls
			for k = 0, 2 do
				for x = xa + 6, xb - 6, 12 do prop(ctx, "PipeRun", x, za + 3 + k * 2.2, 0, r.h - 2 - k * .9) end
			end
			for x = xa + 12, xb - 12, 24 do prop(ctx, "Valve", x, za + 7.4, 0, r.h - 3.8) end
			for x = xa + 8, xb - 8, 10 do prop(ctx, "BreakerPanel", x, zb - .5, 0) end
			prop(ctx, "PumpUnit", cx, cz, 90)
		else
			for k = 0, 2 do
				local p = part(ctx, Vector3.new(xb - xa, 1.1, 1.1), Vector3.new(cx, r.h - 1.5 - k * 1.3, za + 3 + k * 2.2), Color3.fromRGB(86, 96, 90), Enum.Material.Metal, { Shape = Enum.PartType.Cylinder })
				p.Name = "Pipe"
			end
		end
	elseif c.region == "residential" then
		dorm(ctx, c, r)
	elseif c.region == "hub" then
		local col = part(ctx, Vector3.new(6, r.h, 6), Vector3.new(cx + 18, r.h / 2, cz + 18), ctx.pal.wall, ctx.pal.wallMat)
		col.Name = "HubColumn"
		local plate = part(ctx, Vector3.new(6.4, 2, 6.4), Vector3.new(cx + 18, 9, cz + 18), Color3.fromRGB(20, 24, 22), Enum.Material.SmoothPlastic)
		for _, f in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right }) do sign(plate, f, "CENTRAL HUB", ctx.pal.accent) end
	end
end

local function isHall(r: Maze.Room): boolean
	return r.kind ~= nil and string.sub(r.kind, -5) == "_hall"
end

---------------------------------------------------------------- chunk
function Builder.buildChunk(seed: number, cx: number, cz: number, state: { relays: { [string]: boolean }, revealed: { [string]: boolean } }): Model
	local c = Maze.chunk(seed, cx, cz)
	local model = Instance.new("Model")
	model.Name = Maze.key(cx, cz)
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local pal = PALETTES[c.recipe.theme] or PALETTES.office
	local ctx: Ctx = { model = model, origin = Maze.origin(cx, cz), pal = pal, seed = seed, cx = cx, cz = cz }
	local S = Maze.CHUNK
	local floor = part(ctx, Vector3.new(S, 1, S), Vector3.new(S / 2, -.5, S / 2), pal.floor, pal.floorMat)
	floor.Name = "Floor"
	floor:SetAttribute("Theme", c.recipe.theme)
	floor:SetAttribute("Region", c.region)
	if pal.floorVar then floor.MaterialVariant = pal.floorVar end
	if c.region == "hub" or c.region == "maintenance" or c.region == "utilities" then floor.Reflectance = .12 end -- wet / polished

	buildWalls(ctx, c, Maze.chunk(seed, cx - 1, cz), Maze.chunk(seed, cx, cz - 1), state)
	buildCeilings(ctx, c)

	for _, pt in ipairs(c.pillars) do
		local r = c.rooms[c.cell[Maze.idx(pt[1], pt[2])]]
		local x, z = pt[1] * CELL, pt[2] * CELL
		local p = part(ctx, Vector3.new(2.4, r.h, 2.4), Vector3.new(x, r.h / 2, z), pal.wall, pal.wallMat)
		p.Name = "Pillar"
		if pal.wallVar then
			p.MaterialVariant = pal.wallVar
			for k = 0, 3 do
				local a = k * math.pi / 2
				local o = CFrame.Angles(0, a, 0) * Vector3.new(0, 0, -1.35)
				kitMesh(ctx, "L0Baseboard", CFrame.new(x + o.X, .82, z + o.Z) * CFrame.Angles(0, a, 0), Vector3.new(2.7, 1.64, .3))
			end
		end
	end
	for _, f in ipairs(c.fragments) do
		local r = c.rooms[c.cell[Maze.idx(f[1], f[2])]]
		if f[3] == 0 then wallPiece(ctx, "X", f[2] * CELL, f[1] * CELL, (f[1] + 1) * CELL, 0, r.h)
		else wallPiece(ctx, "Z", f[1] * CELL, f[2] * CELL, (f[2] + 1) * CELL, 0, r.h) end
	end

	local litRooms: { [number]: boolean } = {}
	for _, l in ipairs(c.lights) do
		local r = c.rooms[c.cell[Maze.idx(l[1], l[2])]]
		local lx, lz = (l[1] + .5) * CELL, (l[2] + .5) * CELL
		if r.kind == "hub_hall" then
			-- keep fixtures off the hub column (hall centre + 18) and the hanging direction board (centre - 14, + 10)
			local xa, za, xb, zb = roomBounds(r)
			local hx, hz = (xa + xb) / 2, (za + zb) / 2
			if (math.abs(lx - hx - 18) < 9 and math.abs(lz - hz - 18) < 9) or (math.abs(lx - hx + 14) < 9 and math.abs(lz - hz - 10) < 6) then continue end
		end
		troffer(ctx, lx, r.h, lz, l[3], pal.light, l[1] % 4 == 0 and l[2] % 4 == 0)
		litRooms[r.id] = true
		if l[3] == 0 and decor(ctx, l[1] * N + l[2]) < .15 then
			kitMesh(ctx, "L0Vent", CFrame.new((l[1] + .5) * CELL + 6, r.h - .15, (l[2] + .5) * CELL) * CFrame.Angles(math.pi, 0, 0))
		end
	end

	local sectorRooms: { [number]: boolean } = {} -- rooms whose walls a sector layout already uses
	for _, r in ipairs(c.rooms) do
		if r.void then continue end
		if (c.region == "utilities" or c.region == "maintenance") and (r.w == 1 or r.d == 1) and not isHall(r) and hasKit("PipeRun") then
			-- service corridors carry a pipe pair along the ceiling, offset to one side
			local xa, za, xb, zb = roomBounds(r)
			-- Centre the full-size pipe modules between two six-stud maintenance
			-- clearances. Joining flanges meet end-to-end instead of telescoping.
			local a, b = if r.w == 1 then za else xa, if r.w == 1 then zb else xb
			local n = math.floor((b - a) / 12 + .5)
			-- North/south hangers share the long axis of the troffers. At 4.7
			-- the rod clears the enamel lip by .09 and the pipe flanges by .10.
			local secondX = xa + (if litRooms[r.id] then 4.7 else 5.2)
			for k = 1, n - 1 do
				local m = a + k * 12
				-- These Blender hangers extend 1.95 studs above the pipe axis.
				if r.w == 1 then prop(ctx, "PipeRun", xa + 3, m, 90, r.h - 1.96); prop(ctx, "PipeRun", secondX, m, 90, r.h - 1.96)
				else prop(ctx, "PipeRun", m, za + 3, 0, r.h - 1.96); prop(ctx, "PipeRun", m, za + 5.2, 0, r.h - 1.96) end
			end
		end
		if isHall(r) then
			hall(ctx, c, r)
			if c.region == "filtration" or destinationWing(c.region) then sectorRooms[r.id] = true end
		elseif r.w >= 2 and r.d >= 2 and r.id ~= (c.station and c.station.room) and r.id ~= (c.relay and c.relay.room) and r.id ~= c.sealed then
			-- Furnish some quiet side rooms too. Leave larger rooms with generator pillars
			-- to the wall dressing and preserve the approach to every station, relay and seal.
			if destinationWing(c.region) and math.min(r.w,r.d) == 2 and decor(ctx, 7100 + r.id) < .45 then
				wingRoom(ctx, c, r, false)
				sectorRooms[r.id] = true
			elseif c.region == "residential" then dorm(ctx, c, r); sectorRooms[r.id] = true
			elseif c.region == "service" then office(ctx, r) end -- office keeps its walls for the dressing
		end
		if r.kind == "pool" then
			local xa, za, xb, zb = roomBounds(r)
			local w = part(ctx, Vector3.new(xb - xa - 1, .3, zb - za - 1), Vector3.new((xa + xb) / 2, .12, (za + zb) / 2), Color3.fromRGB(60, 70, 60), Enum.Material.Glass,
				{ Transparency = .35, Reflectance = .2, CanCollide = false, CanQuery = false })
			w.Name = "Water"
		end
		if r.kind == "tall" or r.kind == "pool" or r.kind == "crawl" then
			local xa, za, xb, zb = roomBounds(r)
			model:SetAttribute("Anomaly", c.anomaly)
			model:SetAttribute("AnomalyPos", ctx.origin + Vector3.new((xa + xb) / 2, 3, (za + zb) / 2))
		end
	end
	-- wet carpet patches and the odd prop: Level 0 is mostly empty, so keep it sparse
	if c.region == "backrooms" and decor(ctx, 900) < .25 then
		for k = 1, 3 do
			local i, j = math.floor(decor(ctx, 910 + k) * N), math.floor(decor(ctx, 920 + k) * N)
			if c.rooms[c.cell[Maze.idx(i, j)]].void then continue end
			local w = part(ctx, Vector3.new(5 + decor(ctx, 930 + k) * 6, .05, 4 + decor(ctx, 940 + k) * 5), Vector3.new((i + .5) * CELL, .03, (j + .5) * CELL),
				pal.floor:Lerp(Color3.new(), .35), Enum.Material.Glass, { Transparency = .7, Reflectance = .25, CanCollide = false, CanQuery = false })
			w.Name = "WetCarpet"
		end
	end
	-- lived-in layer: wall vignettes, painted stencils, the hub base camp (Dressing.luau)
	local skip: { [number]: boolean } = sectorRooms
	if c.station then skip[c.station.room] = true end
	if c.relay then skip[c.relay.room] = true end
	if c.sealed then skip[c.sealed] = true end
	Dressing.dress({
		part = function(size, pos, color, mat, props) return part(ctx, size, pos, color, mat, props) end,
		prop = function(name, x, z, rot, y) return prop(ctx, name, x, z, rot, y) end,
		sign = sign,
		light = function(x, y, z, color, brightness, range) return pointLight(ctx, x, y, z, color, brightness, range, .4) end,
		origin = ctx.origin, seed = seed, cx = cx, cz = cz,
	}, c, skip)

	if c.station then station(ctx, c) end
	if c.relay then relay(ctx, c) end
	if c.sealed and state.revealed[model.Name] then
		local r = c.rooms[c.sealed]
		local xa, za, xb, zb = roomBounds(r)
		local x, z = (xa + xb) / 2, (za + zb) / 2
		local pack = prop(ctx, "L0Backpack", x, z, 40)
		if pack then pack.Name = "ExpeditionPack" end
		prop(ctx, "L0Lantern", x + 3, z + 2, 0)
		pointLight(ctx, x + 2, 4, z, Color3.fromRGB(255, 200, 120), 1.2, 20, .5)
		model:SetAttribute("Revealed", true)
		model:SetAttribute("RevealedPos", ctx.origin + Vector3.new(x, 3, z))
	end
	model:SetAttribute("Region", c.region)
	model:SetAttribute("Theme", c.recipe.theme)
	return model
end

return Builder
