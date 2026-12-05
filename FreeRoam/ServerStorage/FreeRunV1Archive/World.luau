--!strict
-- Physical placement of a sector (districts, doors, connectors) and each district's internal plan.
-- Everything here is a pure function of (seed, sector): any server or test can rebuild it identically.
local Config = require(script.Parent.Config)
local Hash = require(script.Parent.Hash)
local Layout = require(script.Parent.Layout)
local Registry = require(script.Parent.Registry)
local hash = Hash.hash

local P, HALL, GAP = Config.PITCH, Config.HALL, Config.SEAM_GAP
local World = {}

local THEME_BY_NAME: { [string]: { theme: string, mod: string? } } = {
	["Office Campus"] = { theme = "office" },
	["Switchback Offices"] = { theme = "office", mod = "switchback" },
	["Fog Exchange"] = { theme = "office", mod = "fog" },
	["Endless Office Floor"] = { theme = "office" },
	["Flooded Office Campus"] = { theme = "office", mod = "flooded" },
	["Split-Light Offices"] = { theme = "office", mod = "splitlight" },
	["Walnut Copy Complex"] = { theme = "office", mod = "walnut" },
	["Directory Mall"] = { theme = "mall" },
	["School Campus"] = { theme = "school" },
	["Tile Reservoir"] = { theme = "reservoir" },
	["Relay Concourse"] = { theme = "relay" },
	["Transition Wing"] = { theme = "seam" },
}
World.THEME_BY_NAME = THEME_BY_NAME

export type Door = {
	id: string, side: string, x: number, z: number, -- world position of the door centre on the boundary
	district: number, target: number?, connector: string?, kind: string, -- kind: link | entry | exit
}
export type District = {
	id: number, sector: number, name: string, type: string, theme: string, mod: string?,
	nbx: number, nby: number, x0: number, z0: number, w: number, d: number, y: number,
	doors: { Door }, seed: number,
	specials: { [string]: { kind: string, template: string, label: string? } },
	relayBlock: { number }?, expressRow: number?, annexBlock: { number }?, stations: { { number } },
	wetBlocks: { [string]: boolean },
	cache: { [string]: any },
}
export type Connector = { id: string, x0: number, z0: number, x1: number, z1: number, y: number, axis: string, a: number, b: number, kind: string }
export type Sector = {
	seed: number, index: number, slot: number, y: number, graph: Layout.SectorGraph,
	districts: { [number]: District }, districtList: { District }, connectors: { Connector },
	doorsById: { [string]: { Door } }, entryDoor: Door, exitDoor: Door,
}

local function key(bx: number, by: number) return bx .. "," .. by end
World.key = key

-- Snap a design footprint to whole blocks plus one perimeter hall.
local function blocksFor(meters: number): number
	return math.max(2, math.floor((meters * Config.STUDS_PER_METER - HALL) / P))
end

local function districtPlan(s: Sector, dist: District)
	local seed = dist.seed
	local nbx, nby = dist.nbx, dist.nby
	-- Rally stations: about one per STATION_SPACING blocks each way, evenly spread.
	local nsx = math.max(1, math.floor(nbx / Config.STATION_SPACING + .5))
	local nsy = math.max(1, math.floor(nby / Config.STATION_SPACING + .5))
	for i = 0, nsx - 1 do
		for j = 0, nsy - 1 do
			local bx = math.floor((i + .5) * nbx / nsx)
			local by = math.floor((j + .5) * nby / nsy)
			dist.specials[key(bx, by)] = { kind = "station", template = "break_nook", label = ("%s STATION %s%d"):format(string.upper(string.sub(dist.name, 1, 3)), string.char(65 + i), j + 1) }
			table.insert(dist.stations, { bx, by })
		end
	end
	-- Trace the Relay: one relay room per non-hub district big enough to hold an express hall.
	if dist.theme ~= "relay" and dist.theme ~= "seam" and nbx >= 4 and nby >= 3 then
		local rx = math.clamp(math.floor(nbx / 2 + (hash(seed, 1, 0, 40) - .5) * nbx * .5), 1, nbx - 2)
		local ry = math.clamp(math.floor(nby / 2 + (hash(seed, 2, 0, 40) - .5) * nby * .5), 1, nby - 1)
		if dist.specials[key(rx, ry)] then rx = math.clamp(rx + 1, 1, nbx - 2) end
		if dist.specials[key(rx, ry)] then ry = math.max(1, ry - 1) end
		if not dist.specials[key(rx, ry)] then
			dist.specials[key(rx, ry)] = { kind = "relay", template = "relay_room" }
			dist.relayBlock = { rx, ry }
			dist.expressRow = ry
		end
	end
	-- Rare annex reached by following a distant hum. Forced in sector 0's entry district (first decision).
	local wantsAnnex = hash(seed, 3, 0, 40) < .65 or (s.index == 0 and dist.id == s.graph.entry)
	local pool = Registry.pool(dist.theme, "annex")
	if wantsAnnex and #pool > 0 then
		local ax = if hash(seed, 4, 0, 40) < .5 then 0 else nbx - 1
		local ay = if hash(seed, 5, 0, 40) < .5 then 0 else nby - 1
		if dist.specials[key(ax, ay)] then ax = if ax == 0 then math.min(1, nbx - 1) else math.max(0, nbx - 2) end
		if not dist.specials[key(ax, ay)] then
			local tpl = pool[1 + Hash.pick(seed, 6, 0, 40, #pool)]
			dist.specials[key(ax, ay)] = { kind = "annex", template = tpl.id, label = tpl.name }
			dist.annexBlock = { ax, ay }
		end
	end
	-- Landmarks: callable lit silhouettes, ~1 per 40 blocks.
	local count = math.clamp(math.floor(nbx * nby / 40), 1, 6)
	for i = 1, count * 3 do
		if count <= 0 then break end
		local bx, by = Hash.pick(seed, i, 7, 41, nbx), Hash.pick(seed, i, 8, 41, nby)
		if not dist.specials[key(bx, by)] then
			dist.specials[key(bx, by)] = { kind = "landmark", template = "" }
			count -= 1
		end
	end
	-- Wet carpet near doors that lead toward water (subtle clue).
	for _, door in ipairs(dist.doors) do
		local other = door.target and s.districts[door.target]
		if other and (other.theme == "reservoir" or other.mod == "flooded") then
			local bx = math.clamp(math.floor((door.x - dist.x0) / P), 0, nbx - 1)
			local by = math.clamp(math.floor((door.z - dist.z0) / P), 0, nby - 1)
			for dx = -2, 2 do for dy = -2, 2 do dist.wetBlocks[key(bx + dx, by + dy)] = true end end
		end
	end
end

local cache: { [string]: Sector } = {}

-- pattern: optional override (tests force each of the 10 presets); nil = seeded choice like the JS.
function World.sector(seed: number, index: number, pattern: number?): Sector
	local ck = seed .. ":" .. index .. ":" .. tostring(pattern)
	if cache[ck] then return cache[ck] end
	local graph = Layout.generate(seed, index, pattern)
	local slot = index % 2
	local s: Sector = {
		seed = seed, index = index, slot = slot, y = Config.SLOT_Y[slot], graph = graph,
		districts = {}, districtList = {}, connectors = {}, doorsById = {},
		entryDoor = nil :: any, exitDoor = nil :: any,
	}
	-- Column widths / row depths = largest district in that column / row, so footprints can never overlap.
	local colW, rowD = {}, {}
	for c = 0, Layout.WIDTH - 1 do colW[c] = 0 end
	for r = 0, Layout.HEIGHT - 1 do rowD[r] = 0 end
	for _, room in ipairs(graph.rooms) do
		local nbx, nby = blocksFor(room.widthMeters), blocksFor(room.depthMeters)
		colW[room.x] = math.max(colW[room.x], nbx * P + HALL)
		rowD[room.y] = math.max(rowD[room.y], nby * P + HALL)
	end
	local colX, rowZ, total = {}, {}, 0
	for c = 0, Layout.WIDTH - 1 do colX[c] = total; total += colW[c] + GAP end
	local cx = total / 2
	total = 0
	for r = 0, Layout.HEIGHT - 1 do rowZ[r] = total; total += rowD[r] + GAP end
	local cz = total / 2
	for _, room in ipairs(graph.rooms) do
		local nbx, nby = blocksFor(room.widthMeters), blocksFor(room.depthMeters)
		local w, d = nbx * P + HALL, nby * P + HALL
		local info = THEME_BY_NAME[room.name]
		local dist: District = {
			id = room.id, sector = index, name = room.name, type = room.type, theme = info.theme, mod = info.mod,
			nbx = nbx, nby = nby, w = w, d = d, y = s.y,
			x0 = math.floor(colX[room.x] + (colW[room.x] - w) / 2 - cx),
			z0 = math.floor(rowZ[room.y] + (rowD[room.y] - d) / 2 - cz),
			doors = {}, seed = Hash.streamSeed(seed, 1, index, room.id),
			specials = {}, stations = {}, wetBlocks = {}, cache = {},
		}
		s.districts[room.id] = dist
		table.insert(s.districtList, dist)
	end
	local function addDoor(door: Door)
		table.insert(s.districts[door.district].doors, door)
		s.doorsById[door.id] = s.doorsById[door.id] or {}
		table.insert(s.doorsById[door.id], door)
	end
	-- Reciprocal door pairs and straight connectors across the gap.
	for _, e in ipairs(graph.edges) do
		local a, b = s.districts[math.min(e.a, e.b)], s.districts[math.max(e.a, e.b)]
		local id = ("S%d-D%d-D%d"):format(index, a.id, b.id)
		local margin = HALL + Config.DOOR_W
		if b.id == a.id + 1 then -- a west of b
			local lo, hi = math.max(a.z0, b.z0) + margin, math.min(a.z0 + a.d, b.z0 + b.d) - margin
			local z = math.floor(lo + (hi - lo) * hash(seed, a.id, b.id, 20))
			addDoor({ id = id, side = "E", x = a.x0 + a.w, z = z, district = a.id, target = b.id, connector = id, kind = "link" })
			addDoor({ id = id, side = "W", x = b.x0, z = z, district = b.id, target = a.id, connector = id, kind = "link" })
			table.insert(s.connectors, { id = id, x0 = a.x0 + a.w, x1 = b.x0, z0 = z - Config.CONNECTOR_W / 2, z1 = z + Config.CONNECTOR_W / 2, y = s.y, axis = "X", a = a.id, b = b.id, kind = e.kind })
		else -- a south of b (ids differ by WIDTH)
			local lo, hi = math.max(a.x0, b.x0) + margin, math.min(a.x0 + a.w, b.x0 + b.w) - margin
			local x = math.floor(lo + (hi - lo) * hash(seed, a.id, b.id, 20))
			addDoor({ id = id, side = "N", x = x, z = a.z0 + a.d, district = a.id, target = b.id, connector = id, kind = "link" })
			addDoor({ id = id, side = "S", x = x, z = b.z0, district = b.id, target = a.id, connector = id, kind = "link" })
			table.insert(s.connectors, { id = id, x0 = x - Config.CONNECTOR_W / 2, x1 = x + Config.CONNECTOR_W / 2, z0 = a.z0 + a.d, z1 = b.z0, y = s.y, axis = "Z", a = a.id, b = b.id, kind = e.kind })
		end
	end
	-- Sector seams: entry on the entry district's west wall, exit on the exit district's east wall.
	local en, ex = s.districts[graph.entry], s.districts[graph.exit]
	local entryZ = math.floor(en.z0 + en.d / 2)
	local exitZ = math.floor(ex.z0 + ex.d / 2)
	local entryDoor: Door = { id = ("SEAM-%d"):format(index), side = "W", x = en.x0, z = entryZ, district = en.id, kind = "entry" }
	local exitDoor: Door = { id = ("SEAM-%d"):format(index + 1), side = "E", x = ex.x0 + ex.w, z = exitZ, district = ex.id, kind = "exit" }
	table.insert(en.doors, entryDoor)
	table.insert(ex.doors, exitDoor)
	s.entryDoor, s.exitDoor = entryDoor, exitDoor
	-- Seam vestibules (the transfer corridor) sit in the gap outside the entry/exit doors.
	table.insert(s.connectors, { id = entryDoor.id .. "-in", x0 = en.x0 - 80, x1 = en.x0, z0 = entryZ - 8, z1 = entryZ + 8, y = s.y, axis = "X", a = -1, b = en.id, kind = "entry" })
	table.insert(s.connectors, { id = exitDoor.id .. "-out", x0 = ex.x0 + ex.w, x1 = ex.x0 + ex.w + 80, z0 = exitZ - 8, z1 = exitZ + 8, y = s.y, axis = "X", a = ex.id, b = -1, kind = "exit" })
	for _, dist in ipairs(s.districtList) do districtPlan(s, dist) end
	-- Start desk: the first station in sector 0's entry district becomes the lit service desk.
	cache[ck] = s
	return s
end

function World.clearCache() table.clear(cache) end
-- Drop one recycled sector (the seeded default pattern) so long runs do not keep every sector.
function World.forget(seed: number, index: number) cache[seed .. ":" .. index .. ":nil"] = nil end

-- District containing a world point (x, z) at sector y, or nil.
function World.districtAt(s: Sector, x: number, z: number): District?
	for _, d in ipairs(s.districtList) do
		if x >= d.x0 and x < d.x0 + d.w and z >= d.z0 and z < d.z0 + d.d then return d end
	end
	return nil
end

-- Block coords containing a point, clamped into the district.
function World.blockAt(d: District, x: number, z: number): (number, number)
	return math.clamp(math.floor((x - d.x0) / P), 0, d.nbx - 1), math.clamp(math.floor((z - d.z0) / P), 0, d.nby - 1)
end

-- World-space centre of a block's room interior (floor level).
function World.blockCenter(d: District, bx: number, by: number): Vector3
	return Vector3.new(d.x0 + bx * P + HALL + (P - HALL) / 2, d.y, d.z0 + by * P + HALL + (P - HALL) / 2)
end

-- Stable chunk key: seed, generation version, sector, district, block.
function World.chunkKey(s: Sector, d: District, bx: number, by: number): string
	return ("%d:v%d:s%d:d%d:%d,%d"):format(s.seed, Config.GENERATION_VERSION, s.index, d.id, bx, by)
end

-- Weighted pick from a registry pool with a hash roll.
local function weighted(pool: { Registry.Entry }, roll: number, bias: { [string]: number }?): Registry.Entry?
	local total = 0
	for _, e in ipairs(pool) do total += e.weight * ((bias and bias[e.id]) or 1) end
	if total <= 0 then return nil end
	local t = roll * total
	for _, e in ipairs(pool) do
		t -= e.weight * ((bias and bias[e.id]) or 1)
		if t <= 0 then return e end
	end
	return pool[#pool]
end

local MOD_BIAS: { [string]: { [string]: number } } = {
	fog = { fog_exchange = 4 }, splitlight = { split_light_corridor = 4 }, walnut = { walnut_copy_wing = 5 },
	switchback = { switchback_office = 3 }, flooded = {},
}
local MERGE_CHANCE = { office = .10, mall = .30, school = .22, reservoir = .30, relay = 0, seam = 0 }

-- Macro (2x2) decision. Macros containing a special block or the perimeter-less last odd row/col stay split.
function World.macro(d: District, mx: number, my: number): Registry.Entry?
	local ck = "m" .. mx .. "," .. my
	if d.cache[ck] ~= nil then return d.cache[ck] or nil end
	local result: Registry.Entry? = nil
	local bx, by = mx * 2, my * 2
	if bx + 1 < d.nbx and by + 1 < d.nby then
		local blocked = false
		for qx = 0, 1 do for qy = 0, 1 do if d.specials[key(bx + qx, by + qy)] then blocked = true end end end
		if d.expressRow == by + 1 then blocked = true end -- keep the express hall clear
		local chance = MERGE_CHANCE[d.theme] or 0
		if d.mod == "fog" then chance = .35 end
		if not blocked and hash(d.seed, mx, my, 50) < chance then
			local pool = Registry.pool(d.theme, "macro")
			result = weighted(pool, hash(d.seed, mx, my, 51), d.mod and MOD_BIAS[d.mod] or nil)
		end
	end
	d.cache[ck] = result or false
	return result
end

local SIDES = { "W", "E", "S", "N" }
export type BlockSpec = {
	template: string, special: string?, label: string?, macro: { mx: number, my: number, qx: number, qy: number }?,
	openings: { [string]: { number } }, -- side -> list of opening centres (block-local coordinate along the wall)
	walls: { [string]: boolean }, -- which room walls this block builds
	westHall: string?, southHall: string?, -- nil | "baffle" | "dark" | "shutter" | "interior"
	wet: boolean, landmark: boolean,
}

function World.blockSpec(s: Sector, d: District, bx: number, by: number): BlockSpec
	local ck = "b" .. bx .. "," .. by
	if d.cache[ck] then return d.cache[ck] end
	local seed = d.seed
	local spec: BlockSpec = { template = "open_office", openings = {}, walls = { W = true, E = true, S = true, N = true }, wet = d.wetBlocks[key(bx, by)] == true or d.mod == "flooded", landmark = false }
	local special = d.specials[key(bx, by)]
	local macro = World.macro(d, bx // 2, by // 2)
	if macro then
		local qx, qy = bx % 2, by % 2
		spec.template = macro.id
		spec.macro = { mx = bx // 2, my = by // 2, qx = qx, qy = qy }
		spec.walls = { W = qx == 0, E = qx == 1, S = qy == 0, N = qy == 1 }
		-- 8 perimeter wall segments; each open with p=.45, at least two open.
		local mx, my = bx // 2, by // 2
		local bits = {}
		local n = 0
		for i = 0, 7 do bits[i] = hash(seed, mx, my, 60 + i) < .45; if bits[i] then n += 1 end end
		if n < 2 then local f = Hash.pick(seed, mx, my, 59, 8); bits[f] = true; bits[(f + 4) % 8] = true end
		-- segment order: W(q0), W(q1), E(q0), E(q1), S(q0), S(q1), N(q0), N(q1)
		local function seg(side: string, q: number) local base = ({ W = 0, E = 2, S = 4, N = 6 })[side]; return bits[base + q] end
		for _, side in ipairs(SIDES) do
			if spec.walls[side] then
				local q = if side == "W" or side == "E" then qy else qx
				if seg(side, q) then spec.openings[side] = { P / 2 + (if q == 0 then HALL / 2 else 0) } end
			end
		end
		if qx == 1 then spec.westHall = "interior" end
		if qy == 1 then spec.southHall = "interior" end
	else
		if special then
			spec.special = special.kind
			spec.label = special.label
			if special.kind == "landmark" then
				spec.landmark = true
			else
				spec.template = special.template
			end
		end
		if not special or special.kind == "landmark" then
			local roll = hash(seed, bx, by, 70)
			local w = Config.GROUP_WEIGHTS
			local group = if roll < w.common / 100 then "common" elseif roll < (w.common + w.altered) / 100 then "altered" else "rare"
			local pool = Registry.pool(d.theme, "interior", group)
			if #pool == 0 then pool = Registry.pool(d.theme, "interior", "common") end
			local e = weighted(pool, hash(seed, bx, by, 71), d.mod and MOD_BIAS[d.mod] or nil)
			spec.template = if e then e.id else "open_office"
			if spec.landmark and spec.template == "closed_block" then spec.template = "open_office" end
		end
		local entry = Registry.byId[spec.template]
		local sockets = entry and entry.sockets or SIDES
		if #sockets > 0 then
			local count = 1 + Hash.pick(seed, bx, by, 72, math.min(3, #sockets))
			if special and (special.kind == "station" or special.kind == "relay") then count = #sockets end
			local start = Hash.pick(seed, bx, by, 73, #sockets)
			for i = 0, count - 1 do
				local side = sockets[(start + i) % #sockets + 1]
				local off = HALL + 20 + math.floor(hash(seed, bx, by, 74 + i) * (P - HALL - 40))
				if special then off = HALL + (P - HALL) / 2 end
				spec.openings[side] = { off }
			end
		end
	end
	-- Hall segment features (not for interior halls of merged macros).
	if spec.southHall ~= "interior" then
		local nearRelay = d.relayBlock and math.abs(d.relayBlock[1] - bx) <= 1
		if d.expressRow == by and (bx + d.seed) % 3 == 1 and not nearRelay then spec.southHall = "shutter"
		elseif hash(seed, bx, by, 80) < .10 then spec.southHall = "baffle"
		elseif hash(seed, bx, by, 81) < .08 or d.mod == "splitlight" and hash(seed, bx, by, 82) < .3 then spec.southHall = "dark" end
	end
	if spec.westHall ~= "interior" then
		if hash(seed, bx, by, 83) < .10 then spec.westHall = "baffle"
		elseif hash(seed, bx, by, 84) < .08 then spec.westHall = "dark" end
	end
	d.cache[ck] = spec
	return spec
end

-- Shutter id for the express hall segment in block (bx, by); opened by the district relay.
function World.shutterId(d: District): string
	return ("relay:s%d:d%d"):format(d.sector, d.id)
end

return World
