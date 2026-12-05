--!strict
-- Set dressing for one built chunk: the lived-in layer from the reference art.
--  * vignettes: small prop groups placed against a closed wall, facing into the room (camp, supplies, desk, hazard...)
--  * stencils: painted wall text, with real arrows to the nearest waypoint and the nearest sector
--  * hub base camp: hanging direction board, a map board drawn from the actual seed, supplies
-- Prop fronts: Level 0 / Site-0 kit meshes face local -Z (desk drawers, CRT screen, cabinet drawers, cooler taps).
-- L0Vending, L0TV and L0LockerBody are left out: their atlas UVs render black (fix in the Blender re-export).
local RS = game:GetService("ReplicatedStorage")
local FR = RS:WaitForChild("FreeRun")
local Hash = require(FR.Hash)
local Maze = require(FR.Maze)
local Lore = require(FR.Lore)

local N, CELL = Maze.N, Maze.CELL
local Dressing = {}

export type Api = {
	part: (Vector3, Vector3, Color3, Enum.Material?, { [string]: any }?) -> BasePart, -- chunk-local size, pos
	prop: (string, number, number, number?, number?) -> BasePart?, -- name, x, z, rotY degrees, y
	sign: (BasePart, Enum.NormalId, string, Color3?) -> SurfaceGui,
	light: (number, number, number, Color3, number, number) -> BasePart, -- x, y, z, color, brightness, range
	origin: Vector3, seed: number, cx: number, cz: number,
}

-- A prop group in wall space: u along the wall (to the viewer's right), v out from the wall face, rot relative to "front faces the room".
type Item = { string | number } -- { name, u, v, rot?, y? }
local VIGNETTES: { [string]: { Item } } = {
	camp = { { "L0Mattress", 0, 2.4, 90 }, { "L0Lantern", 4.5, 1 }, { "L0Backpack", -4.7, 1.2, 20 }, { "L0Bottle", 4.4, 2.8 }, { "L0Shoe", -1.5, 5.2, 70 } },
	supplies = { { "CardboardBox", -2.5, 2 }, { "CardboardBox", .4, 2, 5 }, { "CardboardBox", -2.5, 2, -3, 2.01 }, { "L0Bucket", 3.25, 1.2 }, { "L0Bottle", 2.65, 2.9 }, { "L0Bottle", 3.55, 3.1 } },
	desk = { { "Desk", 0, 2.25 }, { "CRT", -1, 2.25, 0, 3.14 }, { "L0PlainChair", .4, 5.45, 180 }, { "FilingCabinet", 3.5, 5.9 }, { "CardboardBox", -2.65, 6.05, 8 } },
	hazard = { { "L0WetSignB", 0, 2.4, 15 }, { "L0Cone", -2.4, 3.2 }, { "L0Cone", 2.6, 4 }, { "L0Bucket", 4, 1.2 } }, -- L0WetSign renders invisible from every side; L0WetSignB is the Blender batch 4 rebuild (absent until imported)
	cabinets = { { "FilingCabinet", -1.4, 1.5 }, { "FilingCabinet", 1.4, 1.5 }, { "CardboardBox", -1.4, 1.5, 3, 4.6 }, { "L0Phone", 1.4, 1.85, 0, 4.6 } },
	water = { { "L0Cooler", 0, 1.2 }, { "L0Bottle", 1.6, 1.4 }, { "L0Bottle", 2.2, 1.9 }, { "CardboardBox", -2.4, 1.5, 6 } },
	lost = { { "L0Teddy", 0, 1.2, 25 }, { "L0Shoe", 1.8, 2.4, 140 } },
	survey = { { "L0Tripod", 0, 2.4, 180 }, { "L0Backpack", 1.8, 1.2 }, { "L0Lantern", -1.6, 1 } },
	vending = { { "L0Vending", 0, 1.8 }, { "L0Bottle", 2.8, 1.2 }, { "CardboardBox", -3.4, 1.5, 10 } },
	lockers = { { "L0LockerBody", -1.45, 1.4 }, { "L0LockerBody", 1.45, 1.4 }, { "L0Shoe", .6, 3.4, 60 } }, -- two wide: three reached the corner neighbour
	lounge = { { "L0TV", 0, 1.4 }, { "L0PlainChair", .3, 5.2, 180 }, { "L0Bottle", 2.2, 1.2 } },
	terminal = { { "CardboardBox", 0, 1.5, 4 }, { "CRT", 0, 1.6, 0, 2.0 }, { "L0Bottle", 1.8, 1.4 } }, -- a monitor left running on a crate
	cart = { { "AsylumCart", 0, 1.6, 90 }, { "L0Bottle", -.3, 1.6, 0, 3.2 }, { "L0Bottle", .4, 1.4, 0, 3.2 }, { "CardboardBox", 2.6, 1.5 } },
}
-- Weighted vignette mix per region (corridors only get the small ones).
local MIX: { [string]: { { string | number } } } = {
	backrooms = { { "supplies", 3 }, { "desk", 2 }, { "camp", 1 }, { "hazard", 2 }, { "cabinets", 2 }, { "lost", 2 }, { "water", 1 }, { "survey", 1 }, { "vending", 1 }, { "lounge", 1 }, { "lockers", 1 }, { "terminal", 1 } },
	maze = { { "lost", 3 }, { "hazard", 1 }, { "supplies", 1 } },
	hub = { { "supplies", 3 }, { "camp", 2 }, { "cart", 2 }, { "water", 2 }, { "desk", 1 }, { "vending", 2 }, { "lounge", 1 }, { "terminal", 1 } },
	storage = { { "supplies", 5 }, { "cart", 2 }, { "cabinets", 1 }, { "lockers", 1 } },
	utilities = { { "hazard", 3 }, { "supplies", 2 }, { "cabinets", 2 }, { "terminal", 1 } },
	filtration = { { "water", 3 }, { "hazard", 2 }, { "cart", 1 } },
	maintenance = { { "hazard", 4 }, { "supplies", 2 }, { "survey", 1 }, { "lockers", 2 }, { "terminal", 1 } },
	residential = { { "camp", 4 }, { "desk", 2 }, { "lost", 2 }, { "water", 1 }, { "lockers", 2 }, { "lounge", 2 }, { "terminal", 1 } },
	service = { { "desk", 3 }, { "cabinets", 3 }, { "supplies", 2 }, { "lockers", 2 }, { "vending", 1 }, { "terminal", 1 } },
	medical = { { "cart", 4 }, { "cabinets", 2 }, { "water", 2 }, { "desk", 1 } },
	research = { { "survey", 3 }, { "terminal", 2 }, { "desk", 2 }, { "cabinets", 1 } },
	mall = { { "lounge", 2 }, { "vending", 2 }, { "hazard", 1 }, { "water", 1 } },
}
local SMALL = { lost = true, hazard = true, survey = true, terminal = true }
local CORRIDOR_MIX = { { "lost", 2 }, { "hazard", 2 }, { "survey", 1 }, { "terminal", 1 } } -- corridors only fit the small groups
local DENSITY = { backrooms = .6, maze = .35, hub = 1.3, storage = 1, utilities = .9, filtration = .8, maintenance = 1, residential = 1.2, service = 1,
	medical = .48, research = .42, mall = .35 }
-- Flat wall decor for spots no vignette took: { name, v (half thickness off the wall), extra rot, y, weight }.
-- Fake locked doors, clocks and radiators break up long wallpaper runs the way Level 0 photos do.
-- Blender modules (L0Outlet, L0WallVent) pivot on their back face, so v = 0 and y is their centre height.
local WALL_DECOR = { { "L0Door", .5, 0, 0, 3 }, { "L0ClockRim", .2, 0, 7, 2 }, { "AsylumRadiator", .3, 90, 0, 2 }, { "L0Umbrella", .6, 0, 0, 1 }, { "L0Ladder", .2, 0, 0, 1 },
	{ "L0Outlet", 0, 0, 2.6, 3 }, { "L0WallVent", 0, 0, 8.6, 2 } }
local STAINS = { "rbxassetid://133324779057508", "rbxassetid://123872798968992", "rbxassetid://119710686916960" } -- Blender-baked water stains
local DECOR_CHANCE = { backrooms = .22, maze = .25 }

local STENCILS = {
	"17 DAYS\n|||| |||| |||| ||", "DON'T FOLLOW\nTHE HUM", "COUNT THE LIGHTS", "SITE-0 TEAM 3\nWAS HERE", "AVOID THE\nSILENT HALLS",
	"IT WAITS WHERE\nIT'S QUIET", "UNEXPLORED", "NO WATER HERE", "WE CAME FROM\nTHE HUB", "DAY 9 - LIGHTS\nWENT OUT TWICE", "KEEP MOVING",
}
local PAINT = Color3.fromRGB(58, 40, 22)
local WARN = Color3.fromRGB(150, 32, 24)

local function pickWeighted(list: { { string | number } }, roll: number): string
	local total = 0
	for _, e in ipairs(list) do total += e[2] :: number end
	local r = roll * total
	for _, e in ipairs(list) do
		r -= e[2] :: number
		if r < 0 then return e[1] :: string end
	end
	return list[1][1] :: string
end

-- Closed boundary walls of a room: { x, z of the wall-face midpoint (chunk-local), d = into-room direction }.
type WallSpot = { x: number, z: number, d: Vector3 }
local function wallSpots(c: Maze.Chunk, r: Maze.Room): { WallSpot }
	local out = {}
	local function closed(axis: number, key: number?): boolean
		if key == nil then return true end
		local t = if axis == 0 then c.openE[key] else c.openN[key]
		return t == nil
	end
	local inset = .5 -- half wall thickness
	for j = r.z, r.z + r.d - 1 do
		-- west wall (line x = r.x), east wall (line x = r.x + r.w)
		local wOk = if r.x == 0 then not table.find(c.portals.W, j) else closed(0, (r.x - 1) * N + j)
		local eOk = if r.x + r.w == N then not table.find(c.portals.E, j) else closed(0, (r.x + r.w - 1) * N + j)
		if wOk then table.insert(out, { x = r.x * CELL + inset, z = (j + .5) * CELL, d = Vector3.xAxis }) end
		if eOk then table.insert(out, { x = (r.x + r.w) * CELL - inset, z = (j + .5) * CELL, d = -Vector3.xAxis }) end
	end
	for i = r.x, r.x + r.w - 1 do
		local sOk = if r.z == 0 then not table.find(c.portals.S, i) else closed(1, i * N + r.z - 1)
		local nOk = if r.z + r.d == N then not table.find(c.portals.N, i) else closed(1, i * N + r.z + r.d - 1)
		if sOk then table.insert(out, { x = (i + .5) * CELL, z = r.z * CELL + inset, d = Vector3.zAxis }) end
		if nOk then table.insert(out, { x = (i + .5) * CELL, z = (r.z + r.d) * CELL - inset, d = -Vector3.zAxis }) end
	end
	return out
end

-- Right-hand direction for someone facing the wall (looking along -d).
local function rightOf(d: Vector3): Vector3
	return (-d):Cross(Vector3.yAxis)
end

-- Y rotation (degrees) that turns a -Z-facing prop to face direction d.
local function faceAngle(d: Vector3): number
	return math.deg(math.atan2(-d.X, -d.Z))
end

-- A CRT that is still on: green screen text and a prompt that opens one of the Lore logs (picked by position, so a seed always shows the same log there).
local SCREEN = Color3.fromRGB(14, 26, 16)
local function terminal(api: Api, crt: BasePart)
	if Hash.hash(api.seed, math.floor(crt.Position.X), math.floor(crt.Position.Z), 12) > .3 then return end -- most CRTs are just dead
	local logId = Hash.pick(api.seed, math.floor(crt.Position.X), math.floor(crt.Position.Z), 11, #Lore) + 1
	local screen = Instance.new("Part")
	screen.Name = "TerminalScreen"
	screen.Anchored, screen.CanCollide, screen.CanTouch, screen.CastShadow = true, false, false, false
	screen.Size, screen.Color, screen.Material = Vector3.new(2.0, 1.55, .04), SCREEN, Enum.Material.Glass
	screen.CFrame = crt.CFrame * CFrame.new(0, .04, -1.33) -- the CRT's glass sits just behind its bezel (front faces -Z)
	local g = Instance.new("SurfaceGui")
	g.Face, g.LightInfluence, g.Brightness = Enum.NormalId.Front, 0, 1.6
	g.SizingMode, g.PixelsPerStud = Enum.SurfaceGuiSizingMode.PixelsPerStud, 60
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency, label.Size, label.Position = 1, UDim2.new(1, -12, 1, -10), UDim2.fromOffset(6, 5)
	label.Font, label.TextSize, label.TextColor3 = Enum.Font.Code, 13, Color3.fromRGB(120, 255, 140)
	label.TextXAlignment, label.TextYAlignment, label.TextWrapped = Enum.TextXAlignment.Left, Enum.TextYAlignment.Top, true
	label.Text = "SITE-0 RELAY\n> " .. Lore[logId].title .. "\n> 1 UNREAD\n_"
	label.Parent = g
	g.Parent = screen
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText, prompt.ObjectText = "Read", "Site-0 terminal"
	prompt.HoldDuration, prompt.MaxActivationDistance, prompt.RequiresLineOfSight = 0, 9, false
	prompt:SetAttribute("LoreLog", logId)
	prompt.Parent = screen
	screen.Parent = crt.Parent
end

-- Keep a different gap on each side of a seam. The two chunks independently
-- compute complementary widths, so their sum is the same spacing as in a room.
-- The seam's hash varies by scene and axis, leaving other kinds free to fill the edge.
local SCENE_CHANNEL = { camp = 701, supplies = 702, desk = 703, hazard = 704, cabinets = 705,
	water = 706, lost = 707, survey = 708, vending = 709, lockers = 710, lounge = 711, terminal = 712, cart = 713 }
local function reserveScene(api: Api, name: string, spot: WallSpot, placed: { [string]: { Vector3 } }): boolean
	local spacing = if name == "lost" then 54 else 22
	local channel = SCENE_CHANNEL[name]
	local function edgeWidth(boundary: number, axis: number): number
		return spacing * (.15 + .7 * Hash.hash(api.seed, boundary, axis, channel))
	end
	local x, z = spot.x, spot.z
	if x < edgeWidth(api.cx, 0) or Maze.CHUNK - x < spacing - edgeWidth(api.cx + 1, 0)
		or z < edgeWidth(api.cz, 1) or Maze.CHUNK - z < spacing - edgeWidth(api.cz + 1, 1) then return false end
	local pos = Vector3.new(x, 0, z)
	local seen = placed[name] or {}
	for _, other in seen do
		if (pos - other).Magnitude < spacing then return false end
	end
	table.insert(seen, pos)
	placed[name] = seen
	return true
end

local function placeVignette(api: Api, name: string, s: WallSpot)
	local right = rightOf(s.d)
	local base = faceAngle(s.d)
	for _, it in ipairs(VIGNETTES[name]) do
		local u, v = it[2] :: number, it[3] :: number
		local p = Vector3.new(s.x, 0, s.z) + right * u + s.d * v
		local placed = api.prop(it[1] :: string, p.X, p.Z, base + ((it[4] :: number?) or 0), it[5] :: number?)
		if it[1] == "CRT" and placed and placed:IsA("BasePart") then terminal(api, placed) end
	end
	if name == "camp" or name == "survey" then
		local p = Vector3.new(s.x, 0, s.z) + right * (if name == "camp" then 4.5 else -1.6) + s.d * 1
		api.light(p.X, 1.6, p.Z, Color3.fromRGB(255, 170, 90), 1.4, 14)
	end
end

-- Painted text on a wall face, facing into the room.
local function stencil(api: Api, s: WallSpot, text: string, color: Color3, y: number, w: number, h: number)
	local pos = Vector3.new(s.x, y, s.z) + s.d * .06
	local plate = api.part(Vector3.new(w, h, .05), pos, color, Enum.Material.SmoothPlastic, { Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false })
	plate.CFrame = CFrame.lookAt(api.origin + pos, api.origin + pos + s.d)
	plate.Name = "Stencil"
	local g = api.sign(plate, Enum.NormalId.Front, text, color)
	g.LightInfluence = 1 -- painted, not glowing
	local label = g:FindFirstChildOfClass("TextLabel") :: TextLabel
	label.Font = Enum.Font.PermanentMarker
	label.TextTransparency = .12
end

-- Nearest station / other-region chunk within radius chunks, as world points.
local function nearestStation(seed: number, cx: number, cz: number, radius: number): (Vector3?, string?)
	local best, bd, label = nil, math.huge, nil
	for x = cx - radius, cx + radius do
		for z = cz - radius, cz + radius do
			if x == cx and z == cz then continue end
			local sp = Maze.stationPos(seed, x, z)
			if sp then
				local d = (Vector3.new(x - cx, 0, z - cz)).Magnitude
				if d < bd then best, bd, label = sp, d, if x == 0 and z == 0 then "HUB" else ("WAYPOINT %d.%d"):format(x, z) end
			end
		end
	end
	return best, label
end

local function nearestSectors(seed: number, cx: number, cz: number, radius: number): { { label: string, pos: Vector3 } }
	local found: { [string]: { label: string, pos: Vector3, d: number } } = {}
	local here = Maze.region(seed, cx, cz)
	for x = cx - radius, cx + radius do
		for z = cz - radius, cz + radius do
			local r = Maze.region(seed, x, z)
			if r == here or r == "backrooms" then continue end
			local d = math.abs(x - cx) + math.abs(z - cz)
			if not found[r] or d < found[r].d then
				found[r] = { label = string.upper(Maze.RECIPES[r].label), pos = Maze.origin(x, z) + Vector3.new(Maze.CHUNK / 2, 0, Maze.CHUNK / 2), d = d }
			end
		end
	end
	local list = {}
	for _, v in pairs(found) do table.insert(list, v) end
	table.sort(list, function(a, b) return a.d < b.d end)
	return list
end

local ARROWS = { "→", "↗", "↑", "↖", "←", "↙", "↓", "↘" } -- counter-clockwise from right; ↑ = straight ahead (through the wall / sign)
-- Arrow for a world direction as seen by someone facing along `look`.
local function arrowFor(look: Vector3, dir: Vector3): string
	local right = look:Cross(Vector3.yAxis)
	local a = math.atan2(dir:Dot(look), dir:Dot(right)) -- 0 = right, +90 = ahead
	local k = math.floor((a / (math.pi / 4)) + .5) % 8
	return ARROWS[k + 1]
end

local function distLabel(studs: number): string
	return ("%d m"):format(math.floor(studs / 3.4 / 10 + .5) * 10) -- 12-stud cell is about 3.4 m
end

---------------------------------------------------------------- hub base camp
local function hubCamp(api: Api, c: Maze.Chunk, r: Maze.Room)
	local xa, za = r.x * CELL, r.z * CELL
	local xb, zb = (r.x + r.w) * CELL, (r.z + r.d) * CELL
	local cx, cz = (xa + xb) / 2, (za + zb) / 2
	-- carpet runner through the hall (the ref's worn path)
	api.part(Vector3.new(xb - xa - 8, .06, 14), Vector3.new(cx, .03, cz - 14), Color3.fromRGB(96, 52, 44), Enum.Material.Fabric, { CanCollide = false, CanQuery = false }).Name = "Runner"
	-- map pillar: the real layout around the hub, drawn from the seed
	local px, pz = cx + 18, cz + 18
	local board = api.part(Vector3.new(5.6, 5.6, .2), Vector3.new(px, 5, pz - 3.15), Color3.fromRGB(214, 200, 168), Enum.Material.Fabric)
	board.Name = "MapBoard"
	local g = Instance.new("SurfaceGui")
	g.Face = Enum.NormalId.Front
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = 50
	g.MaxDistance = 60
	g.LightInfluence = 1
	g.Parent = board
	local title = Instance.new("TextLabel")
	title.Size, title.BackgroundTransparency = UDim2.new(1, 0, .1, 0), 1
	title.Font, title.TextScaled, title.TextColor3, title.Text = Enum.Font.PermanentMarker, true, Color3.fromRGB(40, 30, 20), "MAPPED AREAS (17 DAYS)"
	title.Parent = g
	local map = Instance.new("Frame")
	map.Position, map.Size, map.BackgroundTransparency = UDim2.new(.04, 0, .12, 0), UDim2.new(.92, 0, .85, 0), 1
	map.Parent = g
	local R = 1
	local span = (2 * R + 1) * N
	for x = -R, R do
		for z = -R, R do
			local ch = Maze.chunk(api.seed, c.cx + x, c.cz + z)
			for _, rm in ipairs(ch.rooms) do
				if rm.void then continue end
				local f = Instance.new("Frame")
				f.BorderSizePixel = 0
				f.BackgroundColor3 = if x == 0 and z == 0 then Color3.fromRGB(150, 40, 30) else Color3.fromRGB(60, 50, 40)
				f.BackgroundTransparency = if ch.region == "backrooms" then .55 else .25
				-- the reader faces +z, so +z is up and world +x is to their left (mirror x)
				local gx = (x + R) * N + rm.x
				local gz = (z + R) * N + rm.z
				f.Position = UDim2.fromScale(1 - (gx + rm.w) / span + .002, 1 - (gz + rm.d) / span + .002)
				f.Size = UDim2.fromScale(rm.w / span - .004, rm.d / span - .004)
				f.Parent = map
			end
		end
	end
	-- notes sheet beside the map
	local notes = api.part(Vector3.new(3, 4, .2), Vector3.new(px - 3.15, 5.5, pz), Color3.fromRGB(232, 226, 206), Enum.Material.Fabric)
	notes.CFrame = CFrame.lookAt(notes.Position, notes.Position - Vector3.xAxis) -- on the column's west face
	notes.Name = "Notes"
	local sectors = nearestSectors(api.seed, c.cx, c.cz, 6)
	local lines = { "NOTES:", "[x] Hub (base)" }
	for i, s in ipairs(sectors) do
		if i > 5 then break end
		table.insert(lines, (if i <= 2 then "[x] " else "[ ] ") .. s.label:lower():gsub("^%l", string.upper))
	end
	table.insert(lines, "[ ] Lower levels?")
	local ng = api.sign(notes, Enum.NormalId.Front, table.concat(lines, "\n"), Color3.fromRGB(40, 30, 20))
	ng.LightInfluence = 1
	local nl = ng:FindFirstChildOfClass("TextLabel") :: TextLabel
	nl.Font, nl.TextXAlignment, nl.TextYAlignment = Enum.Font.PermanentMarker, Enum.TextXAlignment.Left, Enum.TextYAlignment.Top
	-- hanging direction board over the hall: real directions to the nearest sectors (two faces, read both ways)
	local hy = math.min(r.h - 4, 14)
	local hb = api.part(Vector3.new(12, 6, .4), Vector3.new(cx - 14, hy, cz + 10), Color3.fromRGB(34, 38, 34), Enum.Material.Metal)
	hb.Name = "DirectionBoard"
	for s = -1, 1, 2 do api.part(Vector3.new(.15, r.h - hy - 3, .15), Vector3.new(cx - 14 + s * 5, (r.h + hy + 3) / 2, cz + 10), Color3.fromRGB(50, 50, 50), Enum.Material.Metal) end
	for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
		local look = if face == Enum.NormalId.Front then Vector3.zAxis else -Vector3.zAxis -- viewer of the -Z face looks +Z
		local rows = { "↑ HUB (CURRENT BASE)" }
		for i, s in ipairs(sectors) do
			if i > 4 then break end
			local d = s.pos - (api.origin + Vector3.new(cx, 0, cz))
			table.insert(rows, arrowFor(look, Vector3.new(d.X, 0, d.Z).Unit) .. " " .. s.label)
		end
		local sg = api.sign(hb, face, table.concat(rows, "\n"), Color3.fromRGB(226, 220, 196))
		local tl = sg:FindFirstChildOfClass("TextLabel") :: TextLabel
		tl.Font, tl.TextXAlignment = Enum.Font.SpecialElite, Enum.TextXAlignment.Left
	end
	api.light(cx - 14, hy + 4, cz + 10, Color3.fromRGB(255, 226, 170), .8, 16)
	-- supplies around the column
	for k, it in ipairs({ { "L0Table", px - 10, pz - 8, 0 }, { "L0Lantern", px - 11, pz - 8, 0, 3 }, { "L0Phone", px - 9, pz - 8.3, 0, 3 },
		{ "L0PlainChair", px - 10, pz - 11, 180 }, { "AsylumCart", px + 8, pz - 9, 70 }, { "L0Bottle", px + 7.8, pz - 9, 0, 3.2 }, { "L0Bottle", px + 8.4, pz - 8.6, 0, 3.2 },
		{ "CardboardBox", px - 4.2, pz - 7.3, 5 }, { "CardboardBox", px - .9, pz - 6, -6 }, { "CardboardBox", px - 4.2, pz - 7.3, 2, 2.01 } }) do
		api.prop(it[1] :: string, it[2] :: number, it[3] :: number, it[4] :: number, it[5] :: number?)
		if k == 2 then api.light(px - 11, 4.2, pz - 8, Color3.fromRGB(255, 170, 90), 1.6, 18) end
	end
end

---------------------------------------------------------------- chunk
function Dressing.dress(api: Api, c: Maze.Chunk, skipRooms: { [number]: boolean })
	local rng = Random.new(Hash.streamSeed(api.seed, 6, c.cx, c.cz)) -- dressing stream: tuning it never moves walls
	local density = DENSITY[c.region] or .5
	local mix = MIX[c.region] or MIX.backrooms
	local scenes: { [string]: { Vector3 } } = {}
	local stencilBudget = if c.region == "maze" then 1 else 3
	local stTarget, stLabel = nearestStation(api.seed, c.cx, c.cz, 3)
	local sectors = nearestSectors(api.seed, c.cx, c.cz, 3)
	for _, r in ipairs(c.rooms) do
		if r.void or skipRooms[r.id] or r.kind == "crawl" then continue end
		local spots = wallSpots(c, r)
		if #spots == 0 then continue end
		local corridor = r.w == 1 or r.d == 1
		local count = math.floor(density * (1 + r.w * r.d / 10) + rng:NextNumber())
		local used: { [number]: boolean } = {}
		local placed: { WallSpot } = {}
		for _ = 1, count do
			local k = rng:NextInteger(1, #spots)
			if used[k] then continue end
			local s = spots[k]
			local crowded = false
			for _, q in ipairs(placed) do -- one cell apart at least: corner neighbours clipped, and twin groups read as copies
				if math.abs(q.x - s.x) + math.abs(q.z - s.z) < 14 then crowded = true; break end
			end
			if crowded then continue end
			used[k] = true
			table.insert(placed, s)
			local name = pickWeighted(mix, rng:NextNumber())
			if corridor and not SMALL[name] then name = pickWeighted(CORRIDOR_MIX, rng:NextNumber()) end
			if reserveScene(api, name, s, scenes) then placeVignette(api, name, s) end
		end
		-- painted stencils: directions first, then lore
		if stencilBudget > 0 and rng:NextNumber() < .35 then
			local k = rng:NextInteger(1, #spots)
			if not used[k] then
				used[k] = true
				stencilBudget -= 1
				local s = spots[k]
				local roll = rng:NextNumber()
				local here = api.origin + Vector3.new(s.x, 0, s.z)
				if stTarget and roll < .4 then
					local d = stTarget - here
					stencil(api, s, ("%s %s\n(%s)"):format(stLabel :: string, arrowFor(-s.d, Vector3.new(d.X, 0, d.Z).Unit), distLabel(d.Magnitude)), PAINT, 6.5, 9, 3.4)
				elseif sectors[1] and roll < .65 then
					local d = sectors[1].pos - here
					stencil(api, s, ("%s %s"):format(sectors[1].label, arrowFor(-s.d, Vector3.new(d.X, 0, d.Z).Unit)), PAINT, 6.5, 9, 2.4)
				else
					local text = STENCILS[rng:NextInteger(1, #STENCILS)]
					stencil(api, s, text, if string.find(text, "AVOID") or string.find(text, "WAITS") or string.find(text, "HUM") then WARN else PAINT, 5.5, 8, 3.2)
				end
			end
		end
		-- water stain on the ceiling tiles (Level 0 leaks)
		if rng:NextNumber() < .3 then
			local sz = 5 + rng:NextNumber() * 6
			local i, j = rng:NextInteger(r.x, r.x + r.w - 1), rng:NextInteger(r.z, r.z + r.d - 1)
			local plate = api.part(Vector3.new(sz, .05, sz), Vector3.new((i + .5) * CELL, r.h - .06, (j + .5) * CELL), PAINT, Enum.Material.SmoothPlastic,
				{ Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false })
			plate.Name = "Stain"
			local dc = Instance.new("Decal")
			dc.Texture, dc.Face, dc.Transparency = STAINS[rng:NextInteger(1, #STAINS)], Enum.NormalId.Bottom, .15
			dc.Parent = plate
		end
		-- ceiling damage on a fixture-free cell ((i + j) odd), snapped to the 6-stud tile grid
		local roll = rng:NextNumber()
		if roll < .18 and r.h <= 20 then
			local i, j = rng:NextInteger(r.x, r.x + r.w - 1), rng:NextInteger(r.z, r.z + r.d - 1)
			if (i + j) % 2 == 1 then
				local tx = (i + .5) * CELL + (if rng:NextNumber() < .5 then -2 else 2)
				local tz = (j + .5) * CELL + (if rng:NextNumber() < .5 then -2 else 2)
				if roll < .12 then
					api.prop("L0CeilingHole", tx, tz, rng:NextInteger(0, 3) * 90, r.h)
				else
					api.prop("L0HangingTile", tx, tz, rng:NextInteger(0, 3) * 90, r.h) -- shortcut: no fallen tile under it yet, it lands on vignettes; needs a free-floor check
				end
			end
		end
		-- wall decor on the spots that are still bare
		local chance = DECOR_CHANCE[c.region] or .15
		for k, s in ipairs(spots) do
			if used[k] or rng:NextNumber() >= chance then continue end
			used[k] = true
			local total = 0
			for _, d in ipairs(WALL_DECOR) do total += d[5] :: number end
			local roll = rng:NextNumber() * total
			for _, d in ipairs(WALL_DECOR) do
				roll -= d[5] :: number
				if roll < 0 then
					local p = Vector3.new(s.x, 0, s.z) + s.d * (d[2] :: number)
					api.prop(d[1] :: string, p.X, p.Z, faceAngle(s.d) + (d[3] :: number), d[4] :: number)
					break
				end
			end
		end
	end
	if c.region == "hub" then
		for _, r in ipairs(c.rooms) do
			if r.kind == "hub_hall" then hubCamp(api, c, r) end
		end
	end
end

-- Exposed for tests.
Dressing.arrowFor = arrowFor
Dressing.faceAngle = faceAngle
return Dressing
