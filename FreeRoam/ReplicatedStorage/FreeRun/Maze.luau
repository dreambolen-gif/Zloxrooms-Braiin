--!strict
-- FreeRoam v2 layout: an endless Backrooms maze with sectors that appear suddenly.
-- Pure data (no Instances), deterministic from (seed, cx, cz). The Builder, server, Director and Tests all read it.
--
-- World = square cells (CELL studs) in N x N chunks; chunk (cx, cz) covers x in [cx*CHUNK, (cx+1)*CHUNK), same for z.
-- Regions: jittered Voronoi sites every SITE chunks; ~70% of sites are Level 0 backrooms, the rest are sectors,
-- so a sector is a blob of several chunks that you walk into through a single threshold.
-- Inside a chunk: guillotine partition into rectangular rooms and corridors (a sector reserves one big hall first),
-- some rooms left solid (void), a random spanning tree of doors plus extra loop doors, pillars in big rooms.
-- Chunk edges carry 1-3 portals chosen from the shared edge's hash, so both neighbours agree without talking.
local Hash = require(script.Parent.Hash)
local hash = Hash.hash

local Maze = {}
local N, CELL = 16, 12
Maze.N, Maze.CELL, Maze.CHUNK = N, CELL, N * CELL
Maze.SITE = 3
Maze.VERSION = 2

export type Recipe = {
	label: string, theme: string, max: number, corridor: number, void: number, loop: number, wide: number,
	h: number, pillar: number, dead: number, hall: { number }?, hallH: number?, weight: number,
	keep: number?, -- chance a fitting rect stops splitting; low = mostly 1-cell hallways (Level 0 travel), high = rooms
	maxRoomArea: number?, -- area limit for rooms wider than a single-cell passage
}

-- theme = the client's ambience/tint key (office, mall, school, reservoir, relay).
local RECIPES: { [string]: Recipe } = {
	-- compact on purpose: rooms of 1-4 cells (12-48 studs), more corridors and solid blocks, so halls never feel empty
	backrooms = { label = "Level 0", theme = "office", max = 3, corridor = .45, void = .12, loop = .2, wide = .1, h = 12, pillar = .6, dead = .12, weight = 70, keep = .18 },
	maze = { label = "Maze Wing", theme = "office", max = 5, maxRoomArea = 4, keep = .65, corridor = .55, void = 0, loop = .1, wide = 0, h = 11, pillar = 0, dead = .3, weight = 5 },
	hub = { label = "Central Hub", theme = "hub", max = 3, corridor = .5, void = .15, loop = .35, wide = .1, h = 12, pillar = .2, dead = .05, hall = { 6, 5 }, hallH = 14, weight = 0, keep = .3 },
	storage = { label = "Storage", theme = "relay", max = 3, corridor = .5, void = .25, loop = .25, wide = .1, h = 12, pillar = .1, dead = .35, hall = { 8, 6 }, hallH = 20, weight = 4 },
	utilities = { label = "Utilities", theme = "relay", max = 3, corridor = .55, void = .25, loop = .25, wide = .05, h = 11, pillar = 0, dead = .3, hall = { 6, 4 }, hallH = 14, weight = 4 },
	filtration = { label = "Filtration", theme = "reservoir", max = 3, corridor = .45, void = .2, loop = .2, wide = .1, h = 12, pillar = .1, dead = .2, hall = { 7, 6 }, hallH = 18, weight = 3 },
	maintenance = { label = "Maintenance", theme = "relay", max = 3, corridor = .6, void = .3, loop = .2, wide = 0, h = 11, pillar = 0, dead = .4, weight = 4 },
	residential = { label = "Residential", theme = "school", max = 3, corridor = .45, void = .15, loop = .3, wide = .05, h = 11, pillar = 0, dead = .15, weight = 4 },
	service = { label = "Office Wing", theme = "service", max = 3, corridor = .5, void = .2, loop = .25, wide = .05, h = 12, pillar = .1, dead = .2, weight = 4 },
	medical = { label = "Medical Wing", theme = "medical", max = 4, corridor = .62, void = .21, loop = .2, wide = .16, h = 11, pillar = 0, dead = .18, hall = { 6, 4 }, hallH = 13, weight = 0, keep = .43 },
	mall = { label = "Mall Concourse", theme = "mall", max = 5, corridor = .38, void = .20, loop = .34, wide = .55, h = 15, pillar = .08, dead = .18, hall = { 8, 5 }, hallH = 21, weight = 0, keep = .48 },
	research = { label = "Research and Observation", theme = "research", max = 4, corridor = .57, void = .24, loop = .18, wide = .1, h = 11, pillar = 0, dead = .26, hall = { 5, 4 }, hallH = 12, weight = 0, keep = .37 },
}
Maze.RECIPES = RECIPES
local SITE_TYPES: { string } = { "backrooms", "maze", "storage", "utilities", "filtration", "maintenance", "residential", "service", "hub" }
local SITE_TOTAL = 0
for _, k in ipairs(SITE_TYPES) do SITE_TOTAL += RECIPES[k].weight end

export type Room = { id: number, x: number, z: number, w: number, d: number, h: number, void: boolean, kind: string? }
export type Chunk = {
	cx: number, cz: number, seed: number, region: string, recipe: Recipe,
	rooms: { Room },
	cell: { number }, -- [i*N + j + 1] = room id (0 never happens: every cell belongs to a room; check rooms[id].void)
	openE: { [number]: string }, -- edge (i,j)-(i+1,j), key i*N+j: "open" | "shutter" | "sealed"
	openN: { [number]: string }, -- edge (i,j)-(i,j+1), key i*N+j
	portals: { W: { number }, E: { number }, S: { number }, N: { number } }, -- cell index along that side
	pillars: { { number } }, -- grid points {gi, gj} in 0..N (cell corners)
	fragments: { { number } }, -- free wall pieces {gi, gj, axis 0 = along x / 1 = along z}, one cell long
	lights: { { number } }, -- {i, j, state 0 unlit fixture / 1 lit / 2 dead}
	station: { i: number, j: number, room: number }?,
	relay: { room: number, id: string }?,
	sealed: number?, -- room id behind a sealed door (Director reveal)
	anomaly: string?,
}

local function idx(i: number, j: number): number return i * N + j + 1 end
Maze.idx = idx

---------------------------------------------------------------- regions
-- Region type of a Voronoi site (whole sites, so neighbouring chunks share it).
local function siteType(seed: number, gx: number, gz: number): string
	local r = hash(seed, gx, gz, 13) * SITE_TOTAL
	for _, k in ipairs(SITE_TYPES) do
		r -= RECIPES[k].weight
		if r < 0 then return k end
	end
	return "backrooms"
end

-- Three connected destination districts per 16-chunk survey square. Seeded rotations,
-- slight offsets and clipped corners keep their thresholds abrupt without checkerboarding rooms.
local districts = {
	{ name = "medical", x = -4, z = -4, width = 2, depth = 1 },
	{ name = "mall", x = 4, z = -3, width = 2, depth = 2 },
	{ name = "research", x = 1, z = 4, width = 1, depth = 2 },
}
local function district(seed: number, cx: number, cz: number): (string?, boolean)
	local gx, gz = math.floor((cx + 8) / 16), math.floor((cz + 8) / 16)
	local x, z = cx - gx * 16, cz - gz * 16
	local turn = Hash.pick(seed, gx, gz, 402, 4)
	for _ = 1, turn do x, z = -z, x end
	for index, wing in districts do
		local dx = math.abs(x - wing.x - Hash.pick(seed, gx, gz, 403 + index * 2, 2))
		local dz = math.abs(z - wing.z - Hash.pick(seed, gx, gz, 404 + index * 2, 2))
		if dx <= wing.width and dz <= wing.depth and dx + dz < wing.width + wing.depth then
			return wing.name, dx == 0 and dz == 0
		end
	end
	return nil, false
end

function Maze.region(seed: number, cx: number, cz: number): string
	if cx == 0 and cz == 0 then return "hub" end -- the anchor every seed expands from (hub weight 0: the only hub)
	local destination = district(seed, cx, cz)
	if destination then return destination end
	local sx, sz = (cx + .5) / Maze.SITE, (cz + .5) / Maze.SITE
	local gx, gz = math.floor(sx), math.floor(sz)
	local best, bx, bz = math.huge, gx, gz
	for ox = -1, 1 do
		for oz = -1, 1 do
			local x, z = gx + ox, gz + oz
			local dx, dz = sx - x - hash(seed, x, z, 11), sz - z - hash(seed, x, z, 12)
			local d = dx * dx + dz * dz
			if d < best then best, bx, bz = d, x, z end
		end
	end
	return siteType(seed, bx, bz)
end

---------------------------------------------------------------- portals
-- side: "W" edge shared with (cx-1, cz); "S" shared with (cx, cz-1). E and N read the neighbour's W / S.
local function edgePortals(seed: number, ax: number, az: number, channel: number, single: boolean): { number }
	local count = if single then 1 else 1 + math.floor(hash(seed, ax, az, channel) * 2.6)
	local out, used = {}, {}
	for k = 1, count do
		local p = 1 + Hash.pick(seed, ax, az, channel + k, N - 2) -- 1..N-2: never in a corner cell
		if not used[p] then used[p] = true; table.insert(out, p) end
	end
	table.sort(out)
	return out
end

function Maze.portals(seed: number, cx: number, cz: number): { W: { number }, E: { number }, S: { number }, N: { number } }
	local r = Maze.region(seed, cx, cz)
	local function single(ox: number, oz: number) return Maze.region(seed, cx + ox, cz + oz) ~= r end -- thresholds: one door between regions
	return {
		W = edgePortals(seed, cx, cz, 21, single(-1, 0)),
		E = edgePortals(seed, cx + 1, cz, 21, single(1, 0)),
		S = edgePortals(seed, cx, cz, 31, single(0, -1)),
		N = edgePortals(seed, cx, cz + 1, 31, single(0, 1)),
	}
end

---------------------------------------------------------------- partition
type Rect = { x: number, z: number, w: number, d: number }

local function partition(rng: Random, rect: Rect, rc: Recipe, out: { Rect })
	local w, d = rect.w, rect.d
	local fits = w <= rc.max and d <= rc.max
	if rc.maxRoomArea and math.min(w, d) > 1 then
		fits = fits and w * d <= rc.maxRoomArea
	end
	-- small enough rooms stop at random (bigger ones less often), so sizes vary
	if fits and (w * d <= 2 or rng:NextNumber() < (rc.keep or .35 + 1 / (w * d))) then
		table.insert(out, rect)
		return
	end
	local alongX = if w == d then rng:NextNumber() < .5 else w > d
	local len = if alongX then w else d
	if len < 2 then table.insert(out, rect); return end
	local cut
	if rng:NextNumber() < rc.corridor and len >= 4 then
		cut = if rng:NextNumber() < .5 then 1 else len - 1 -- peel a one-cell corridor off one side
	else
		cut = rng:NextInteger(1, len - 1)
	end
	if alongX then
		partition(rng, { x = rect.x, z = rect.z, w = cut, d = d }, rc, out)
		partition(rng, { x = rect.x + cut, z = rect.z, w = w - cut, d = d }, rc, out)
	else
		partition(rng, { x = rect.x, z = rect.z, w = w, d = cut }, rc, out)
		partition(rng, { x = rect.x, z = rect.z + cut, w = w, d = d - cut }, rc, out)
	end
end

---------------------------------------------------------------- generation
local cache: { [string]: Chunk } = {}
local cacheOrder: { string } = {}
local CACHE_MAX = 400

function Maze.clearCache() table.clear(cache); table.clear(cacheOrder) end

local function generate(seed: number, cx: number, cz: number): Chunk
	local region = Maze.region(seed, cx, cz)
	local rc = RECIPES[region]
	local rng = Random.new(Hash.streamSeed(seed, 10, cx, cz))
	local rects: { Rect } = {}
	local hallId = 0
	local destination, landmark = district(seed, cx, cz)
	if rc.hall and (not destination or landmark) then
		-- the sector's big hall, then the four strips around it (guillotine), each partitioned normally
		local hw, hd = rc.hall[1], rc.hall[2]
		if rng:NextNumber() < .5 then hw, hd = hd, hw end
		local hx, hz = rng:NextInteger(1, N - hw - 1), rng:NextInteger(1, N - hd - 1)
		table.insert(rects, { x = hx, z = hz, w = hw, d = hd })
		hallId = 1
		local strips = {
			{ x = 0, z = 0, w = hx, d = N }, { x = hx + hw, z = 0, w = N - hx - hw, d = N },
			{ x = hx, z = 0, w = hw, d = hz }, { x = hx, z = hz + hd, w = hw, d = N - hz - hd },
		}
		for _, s in ipairs(strips) do if s.w > 0 and s.d > 0 then partition(rng, s, rc, rects) end end
	else
		partition(rng, { x = 0, z = 0, w = N, d = N }, rc, rects)
	end

	local rooms: { Room } = {}
	local cell = table.create(N * N, 0)
	for id, r in ipairs(rects) do
		local h = rc.h
		local roll = rng:NextNumber()
		if id == hallId then h = rc.hallH :: number
		elseif region == "backrooms" and roll < .1 then h = 10 -- cramped
		elseif region == "backrooms" and roll < .18 and r.w * r.d >= 6 then h = 20
		elseif region == "maze" and math.max(r.w, r.d) >= 3 and roll < .30 then h = 10
		elseif region == "maze" and r.w == 2 and r.d == 2 and roll < .45 then h = 14 end
		local void = id ~= hallId and r.w * r.d <= 12 and rng:NextNumber() < rc.void
		rooms[id] = { id = id, x = r.x, z = r.z, w = r.w, d = r.d, h = h, void = void, kind = if id == hallId then region .. "_hall" else nil }
		for i = r.x, r.x + r.w - 1 do
			for j = r.z, r.z + r.d - 1 do cell[idx(i, j)] = id end
		end
	end

	-- portals: their cells must be walkable
	local portals = Maze.portals(seed, cx, cz)
	for _, j in ipairs(portals.W) do rooms[cell[idx(0, j)]].void = false end
	for _, j in ipairs(portals.E) do rooms[cell[idx(N - 1, j)]].void = false end
	for _, i in ipairs(portals.S) do rooms[cell[idx(i, 0)]].void = false end
	for _, i in ipairs(portals.N) do rooms[cell[idx(i, N - 1)]].void = false end

	-- room adjacency: shared cell edges per room pair
	type Shared = { a: number, b: number, edges: { { number } } } -- edge = {axis 0 = E / 1 = N, i, j}
	local pairs_: { [number]: Shared } = {}
	local pairList: { Shared } = {}
	local function addEdge(a: number, b: number, axis: number, i: number, j: number)
		if a == b then return end
		local lo, hi = math.min(a, b), math.max(a, b)
		local key = lo * 4096 + hi
		local s = pairs_[key]
		if not s then
			s = { a = lo, b = hi, edges = {} }
			pairs_[key] = s
			table.insert(pairList, s)
		end
		table.insert(s.edges, { axis, i, j })
	end
	for i = 0, N - 1 do
		for j = 0, N - 1 do
			if i < N - 1 then addEdge(cell[idx(i, j)], cell[idx(i + 1, j)], 0, i, j) end
			if j < N - 1 then addEdge(cell[idx(i, j)], cell[idx(i, j + 1)], 1, i, j) end
		end
	end
	-- deterministic shuffle (pairList order is already deterministic)
	for k = #pairList, 2, -1 do
		local m = rng:NextInteger(1, k)
		pairList[k], pairList[m] = pairList[m], pairList[k]
	end

	local parent: { number } = {}
	for id in ipairs(rooms) do parent[id] = id end
	local function find(x: number): number
		while parent[x] ~= x do parent[x] = parent[parent[x]]; x = parent[x] end
		return x
	end
	local openE, openN = {}, {}
	local opened: { [Shared]: boolean } = {}
	local degree: { [number]: number } = {}
	local function open(s: Shared, kind: string)
		opened[s] = true
		degree[s.a] = (degree[s.a] or 0) + 1
		degree[s.b] = (degree[s.b] or 0) + 1
		local e = s.edges
		local first, count = 1, 1
		if #e > 1 and rng:NextNumber() < rc.wide then
			count = #e -- the whole wall is missing: rooms bleed into one irregular space
		elseif #e > 2 then
			count = rng:NextInteger(1, 2)
			first = rng:NextInteger(1, #e - count + 1)
		else
			first = rng:NextInteger(1, #e)
		end
		for k = first, first + count - 1 do
			local ed = e[k]
			local key = ed[2] * N + ed[3]
			if ed[1] == 0 then openE[key] = kind else openN[key] = kind end
		end
	end

	local tree: { [Shared]: boolean } = {}
	local function kruskal()
		for _, s in ipairs(pairList) do
			if rooms[s.a].void or rooms[s.b].void then continue end
			local ra, rb = find(s.a), find(s.b)
			if ra ~= rb then
				parent[ra] = rb
				tree[s] = true
				open(s, "open")
			end
		end
	end
	kruskal()
	-- voids can cut the chunk apart: un-void rooms that touch the walkable area until one component is left
	while true do
		local roots: { [number]: boolean } = {}
		local count = 0
		for id, r in ipairs(rooms) do
			if not r.void and not roots[find(id)] then roots[find(id)] = true; count += 1 end
		end
		if count <= 1 then break end
		local fixed = false
		for _, s in ipairs(pairList) do
			local va, vb = rooms[s.a].void, rooms[s.b].void
			if va ~= vb then
				rooms[if va then s.a else s.b].void = false
				fixed = true
				break
			end
		end
		if not fixed then break end
		kruskal()
	end
	-- extra doors: loops and alternate routes
	for _, s in ipairs(pairList) do
		if not opened[s] and not rooms[s.a].void and not rooms[s.b].void and rng:NextNumber() < rc.loop then open(s, "open") end
	end

	local chunk: Chunk = {
		cx = cx, cz = cz, seed = seed, region = region, recipe = rc, rooms = rooms, cell = cell, openE = openE, openN = openN,
		portals = portals, pillars = {}, fragments = {}, lights = {},
	}

	local portalRoom: { [number]: boolean } = {}
	for _, j in ipairs(portals.W) do portalRoom[cell[idx(0, j)]] = true end
	for _, j in ipairs(portals.E) do portalRoom[cell[idx(N - 1, j)]] = true end
	for _, i in ipairs(portals.S) do portalRoom[cell[idx(i, 0)]] = true end
	for _, i in ipairs(portals.N) do portalRoom[cell[idx(i, N - 1)]] = true end

	-- largest walkable room hosts the station / relay
	local biggest: Room? = nil
	for _, r in ipairs(rooms) do
		if not r.void and (not biggest or r.w * r.d > biggest.w * biggest.d) then biggest = r end
	end
	local big = biggest :: Room
	local stationRoll = hash(seed, cx, cz, 41)
	if region == "hub" or ((region == "backrooms" or region == "residential" or region == "service") and stationRoll < .07) then
		chunk.station = { i = big.x + big.w // 2, j = big.z + big.d // 2, room = big.id }
	elseif region == "utilities" and stationRoll < .7 then
		chunk.relay = { room = big.id, id = ("relay:%d:%d"):format(cx, cz) }
		-- the relay's reward: one closed loop door in this chunk becomes a shutter it opens
		for _, s in ipairs(pairList) do
			if not opened[s] and not rooms[s.a].void and not rooms[s.b].void then
				local e = s.edges[1]
				local key = e[2] * N + e[3]
				if e[1] == 0 then openE[key] = "shutter" else openN[key] = "shutter" end
				break
			end
		end
	end

	-- sealed room for the Director's reveal: a dead end (one door), no portal, small, not the special room
	if hash(seed, cx, cz, 42) < .35 then
		for _, s in ipairs(pairList) do
			if not opened[s] then continue end
			for _, id in ipairs({ s.a, s.b }) do
				local r = rooms[id]
				if degree[id] == 1 and not portalRoom[id] and r.w * r.d <= 12 and id ~= big.id and not chunk.sealed then
					chunk.sealed = id
					for _, ed in ipairs(s.edges) do
						local key = ed[2] * N + ed[3]
						if ed[1] == 0 and openE[key] then openE[key] = "sealed" end
						if ed[1] == 1 and openN[key] then openN[key] = "sealed" end
					end
				end
			end
		end
	end

	-- pillar fields and loose wall fragments inside big rooms (the Level 0 look)
	for _, r in ipairs(rooms) do
		if r.void or r.w < 3 or r.d < 3 or r.id == hallId or r.id == chunk.sealed then continue end
		if rng:NextNumber() < rc.pillar then
			for gi = r.x + 1, r.x + r.w - 1 do
				for gj = r.z + 1, r.z + r.d - 1 do
					if (gi + gj) % 2 == 0 and rng:NextNumber() < .7 then table.insert(chunk.pillars, { gi, gj }) end
				end
			end
		elseif r.w * r.d >= 12 and region ~= "maze" then
			for _ = 1, rng:NextInteger(0, 2) do
				local axis = rng:NextInteger(0, 1)
				-- a one-cell wall between two interior grid points never touches the room's own doors
				local gi = if axis == 0 then rng:NextInteger(r.x + 1, r.x + r.w - 2) else rng:NextInteger(r.x + 1, r.x + r.w - 1)
				local gj = if axis == 0 then rng:NextInteger(r.z + 1, r.z + r.d - 1) else rng:NextInteger(r.z + 1, r.z + r.d - 2)
				table.insert(chunk.fragments, { gi, gj, axis })
			end
		end
	end
	-- remove fragments/pillars that would sit in the station room (props go there)
	if chunk.station then
		local sr = rooms[chunk.station.room]
		local function inside(gi: number, gj: number) return gi >= sr.x and gi <= sr.x + sr.w and gj >= sr.z and gj <= sr.z + sr.d end
		for k = #chunk.pillars, 1, -1 do if inside(chunk.pillars[k][1], chunk.pillars[k][2]) then table.remove(chunk.pillars, k) end end
		for k = #chunk.fragments, 1, -1 do if inside(chunk.fragments[k][1], chunk.fragments[k][2]) then table.remove(chunk.fragments, k) end end
	end

	-- anomalies (rare, backrooms only): one room breaks the rules
	if region == "backrooms" then
		local a = hash(seed, cx, cz, 43)
		if a < .05 then
			local eligible = {}
			for _, room in rooms do
				if not room.void and room.w * room.d >= 4 and not room.kind and room.id ~= chunk.sealed
					and not (chunk.station and chunk.station.room == room.id)
					and not (chunk.relay and chunk.relay.room == room.id) then
					table.insert(eligible, room)
				end
			end
			if #eligible > 0 then
				local pick = eligible[1 + Hash.pick(seed, cx, cz, 44, #eligible)]
				if a < .02 then pick.h = 60; pick.kind = "tall"; chunk.anomaly = "Endless Ceiling"
				elseif a < .035 then pick.kind = "pool"; chunk.anomaly = "Flooded Room"
				else pick.h = 7; pick.kind = "crawl"; chunk.anomaly = "Crawlspace" end
			end
		end
	end

	-- troffers on a checker; every other row/column carries a light (sun is off: fixtures are the only light); some are dead
	for i = 0, N - 1 do
		for j = 0, N - 1 do
			local r = rooms[cell[idx(i, j)]]
			if r.void or (i + j) % 2 == 1 then continue end
			local state = if i % 2 == 0 and j % 2 == 0 then 1 else 0 -- light budget: 64 lit fixtures per chunk at most
			if hash(seed, cx * N + i, cz * N + j, 45) < rc.dead then state = 2 end
			if r.id == chunk.sealed then state = 2 end
			table.insert(chunk.lights, { i, j, state })
		end
	end
	return chunk
end

Maze.generateChunk = generate

function Maze.chunk(seed: number, cx: number, cz: number): Chunk
	local key = seed .. ":" .. cx .. ":" .. cz
	local c = cache[key]
	if c then return c end
	c = generate(seed, cx, cz)
	cache[key] = c
	table.insert(cacheOrder, key)
	if #cacheOrder > CACHE_MAX then cache[table.remove(cacheOrder, 1) :: string] = nil end -- bounded: a long run never grows memory
	return c
end

-- Seed for a relay's symbol code (Symbols.codeFor), from the relay id "relay:cx:cz".
function Maze.relaySeed(seed: number, id: string): number?
	local cx, cz = string.match(id, "^relay:(%-?%d+):(%-?%d+)$")
	if not cx or not cz then return nil end
	return Hash.streamSeed(seed, 5, tonumber(cx) :: number, tonumber(cz) :: number)
end

---------------------------------------------------------------- coordinates
function Maze.key(cx: number, cz: number): string return cx .. ":" .. cz end

function Maze.chunkAt(x: number, z: number): (number, number)
	return math.floor(x / Maze.CHUNK), math.floor(z / Maze.CHUNK)
end

function Maze.origin(cx: number, cz: number): Vector3
	return Vector3.new(cx * Maze.CHUNK, 0, cz * Maze.CHUNK)
end

-- World centre of a cell's floor.
function Maze.cellCenter(cx: number, cz: number, i: number, j: number): Vector3
	return Vector3.new(cx * Maze.CHUNK + (i + .5) * CELL, 0, cz * Maze.CHUNK + (j + .5) * CELL)
end

-- Where crew stand at a chunk's station (world), or nil when the chunk has none.
function Maze.stationPos(seed: number, cx: number, cz: number): Vector3?
	local c = Maze.chunk(seed, cx, cz)
	if not c.station then return nil end
	local r = c.rooms[c.station.room]
	return Maze.origin(cx, cz) + Vector3.new((r.x + r.w / 2) * CELL - 3, 3, (r.z + r.d / 2) * CELL + 3)
end

-- Centre of a room (world, floor level).
function Maze.roomCenter(c: Chunk, id: number): Vector3
	local r = c.rooms[id]
	return Maze.origin(c.cx, c.cz) + Vector3.new((r.x + r.w / 2) * CELL, 0, (r.z + r.d / 2) * CELL)
end

-- Room at a world position (nil in a void).
function Maze.roomAt(seed: number, x: number, z: number): (Chunk, Room?, number, number)
	local cx, cz = Maze.chunkAt(x, z)
	local c = Maze.chunk(seed, cx, cz)
	local i = math.clamp(math.floor((x - cx * Maze.CHUNK) / CELL), 0, N - 1)
	local j = math.clamp(math.floor((z - cz * Maze.CHUNK) / CELL), 0, N - 1)
	local r = c.rooms[c.cell[idx(i, j)]]
	return c, if r.void then nil else r, i, j
end

-- Walkable neighbours of a cell, across chunk portals too: { {cx, cz, i, j} }. Closed doors count only when passed.
function Maze.neighbours(seed: number, cx: number, cz: number, i: number, j: number, passable: ((string) -> boolean)?): { { number } }
	local c = Maze.chunk(seed, cx, cz)
	local ok = passable or function(kind: string) return kind == "open" end
	local here = c.cell[idx(i, j)]
	local out = {}
	local function inner(ni: number, nj: number, kind: string?)
		local other = c.cell[idx(ni, nj)]
		if c.rooms[other].void then return end
		if other == here or (kind and ok(kind)) then table.insert(out, { cx, cz, ni, nj }) end
	end
	if i < N - 1 then inner(i + 1, j, c.openE[i * N + j]) end
	if i > 0 then inner(i - 1, j, c.openE[(i - 1) * N + j]) end
	if j < N - 1 then inner(i, j + 1, c.openN[i * N + j]) end
	if j > 0 then inner(i, j - 1, c.openN[i * N + j - 1]) end
	if i == 0 and table.find(c.portals.W, j) then table.insert(out, { cx - 1, cz, N - 1, j }) end
	if i == N - 1 and table.find(c.portals.E, j) then table.insert(out, { cx + 1, cz, 0, j }) end
	if j == 0 and table.find(c.portals.S, i) then table.insert(out, { cx, cz - 1, i, N - 1 }) end
	if j == N - 1 and table.find(c.portals.N, i) then table.insert(out, { cx, cz + 1, i, 0 }) end
	return out
end

-- Order-independent fingerprint of a chunk (determinism test).
function Maze.signature(c: Chunk): number
	local h = 0
	local function mix(v: number) h = (h * 31 + v) % 4294967296 end
	for _, id in ipairs(c.cell) do mix(id) end
	for _, r in ipairs(c.rooms) do mix(r.h); mix(if r.void then 1 else 0) end
	for k = 0, N * N - 1 do
		mix(if c.openE[k] then #c.openE[k] else 0)
		mix(if c.openN[k] then #c.openN[k] else 0)
	end
	for _, l in ipairs(c.lights) do mix(l[3]) end
	return h
end

return Maze
