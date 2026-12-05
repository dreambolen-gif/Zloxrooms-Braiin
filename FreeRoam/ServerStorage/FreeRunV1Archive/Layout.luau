--!strict
-- Luau port of free-run-layout.js (district graph for one sector). Cell ids are 0-based like the JS.
-- Output must stay identical to the JS reference: Tests.layoutParity compares both.
local Hash = require(script.Parent.Hash)
local hash, valueNoise, cellularEdge = Hash.hash, Hash.valueNoise, Hash.cellularEdge

local Layout = {}

local WIDTH, HEIGHT = 13, 9
local SIZE = WIDTH * HEIGHT
Layout.WIDTH, Layout.HEIGHT = WIDTH, HEIGHT

Layout.scaleProfiles = {
	office = {
		{ "Office Campus", 1150, 860 },
		{ "Switchback Offices", 920, 800 },
		{ "Fog Exchange", 1350, 1000 },
		{ "Endless Office Floor", 2392, 2832 },
	},
	altered = {
		{ "Flooded Office Campus", 1050, 950 },
		{ "Split-Light Offices", 900, 750 },
		{ "Walnut Copy Complex", 1250, 900 },
	},
	specialty = {
		{ "Directory Mall", 1900, 1500 },
		{ "School Campus", 1100, 900 },
		{ "Tile Reservoir", 1600, 1200 },
	},
	relay = { { "Relay Concourse", 340, 180 } },
	seam = { { "Transition Wing", 500, 280 } },
}

type Field = (x: number, y: number, n: (number, number) -> number, cell: (number, number) -> number) -> number
local patterns: { { name: string, rooms: number, loops: number, field: Field } } = {
	{ name = "Soft clusters", rooms = 66, loops = .30, field = function(x, y, n) return n(x / 4, y / 4) end },
	{ name = "Long halls", rooms = 57, loops = .22, field = function(x, y, n) return n(x / 8, y * .85) end },
	{ name = "Column bays", rooms = 61, loops = .37, field = function(x, y, n) return n(x * .8, y / 7) end },
	{ name = "Broken grid", rooms = 76, loops = .47, field = function(x, y, n)
		return .44 * n(x / 4, y / 4) + .28 * (1 + math.cos(x * 1.7) * math.cos(y * 1.7))
	end },
	{ name = "Ridges", rooms = 50, loops = .18, field = function(x, y, n)
		return 1 - math.abs(2 * n(x / 2.6, y / 2.6) - 1)
	end },
	{ name = "Pocket rooms", rooms = 67, loops = .24, field = function(x, y, n)
		return math.max(n(x / 3, y / 3), .82 * n((x + 5) / 1.6, (y - 3) / 1.6))
	end },
	{ name = "Cell boundaries", rooms = 62, loops = .32, field = function(x, y, n, cell) return cell(x, y) end },
	{ name = "Bent bands", rooms = 54, loops = .28, field = function(x, y, n)
		return .6 * n((y + 5 * n(x / 4, y / 5)) * .55, 3) + .4 * n(x / 4, y / 4)
	end },
	{ name = "Ring courts", rooms = 68, loops = .56, field = function(x, y, n)
		local dx, dy = x - 3 - 6 * n(2, 0), y - 2 - 4 * n(0, 2)
		local r = math.sqrt(dx * dx + dy * dy)
		return .35 * n(x / 4, y / 4) + .65 * (.5 + .5 * math.cos(r * 2))
	end },
	{ name = "Mixed scale", rooms = 72, loops = .40, field = function(x, y, n)
		return .6 * n(x / 5, y / 5) + .25 * n(x / 2, y / 2) + .15 * n(x, y)
	end },
}
Layout.patterns = patterns

local function coords(id: number): (number, number)
	return id % WIDTH, id // WIDTH
end
Layout.coords = coords

local neighbors: { { number } } = {}
for id = 0, SIZE - 1 do
	local x, y = coords(id)
	local list = {}
	if x > 0 then table.insert(list, id - 1) end
	if x < WIDTH - 1 then table.insert(list, id + 1) end
	if y > 0 then table.insert(list, id - WIDTH) end
	if y < HEIGHT - 1 then table.insert(list, id + WIDTH) end
	neighbors[id] = list
end

local function findSpine(start: number, finish: number, weights: { number }): { number }
	local costs, previous, visited = {}, {}, {}
	for i = 0, SIZE - 1 do costs[i] = math.huge; previous[i] = -1 end
	costs[start] = 0
	while not visited[finish] do
		local id = -1
		for i = 0, SIZE - 1 do
			if not visited[i] and (id < 0 or costs[i] < costs[id]) then id = i end
		end
		visited[id] = true
		for _, nxt in ipairs(neighbors[id]) do
			local cost = costs[id] + .18 + 2 * (1 - weights[nxt]) ^ 2
			if cost < costs[nxt] then
				costs[nxt] = cost
				previous[nxt] = id
			end
		end
	end
	local route = {}
	local id = finish
	while id >= 0 do
		table.insert(route, 1, id)
		id = previous[id]
	end
	return route
end

export type Room = { id: number, x: number, y: number, type: string, name: string, widthMeters: number, depthMeters: number }
export type Edge = { a: number, b: number, kind: string }
export type SectorGraph = {
	seed: number, sector: number, pattern: number, entry: number, exit: number, relay: number,
	spine: { number }, rooms: { Room }, roomById: { [number]: Room }, edges: { Edge },
}

-- Row of the seam on boundary `boundary` (sector n's exit row == sector n+1's entry row).
function Layout.seamRow(seed: number, boundary: number): number
	return 1 + math.floor(hash(seed, boundary, 0, 11) * (HEIGHT - 2))
end

function Layout.generate(seed: number, sector: number, pattern: number?): SectorGraph
	assert(seed == math.floor(seed) and seed >= 0 and seed <= 0xffffffff, "Invalid seed")
	assert(sector == math.floor(sector) and sector >= 0 and sector <= 0x7ffffffe, "Invalid sector")
	local patternIndex = pattern or math.floor(hash(seed, sector, 0, 9) * #patterns)
	local profile = patterns[patternIndex + 1]
	assert(profile, "Invalid pattern")
	local fieldSeed = math.floor(hash(seed, sector, patternIndex, 10) * 4294967296)
	local function noise(x: number, y: number) return valueNoise(fieldSeed, x, y) end
	local function cell(x: number, y: number) return cellularEdge(fieldSeed, x, y) end
	local weights = {}
	for id = 0, SIZE - 1 do
		local x, y = coords(id)
		weights[id] = profile.field(x, y, noise, cell)
	end
	local entry = Layout.seamRow(seed, sector) * WIDTH
	local exit = Layout.seamRow(seed, sector + 1) * WIDTH + WIDTH - 1
	local spine = findSpine(entry, exit, weights)

	-- occupiedOrder mirrors JS Set insertion order; frontier mirrors JS Map insertion order.
	local occupied, occupiedOrder = {}, {}
	local function occupy(id: number) occupied[id] = true; table.insert(occupiedOrder, id) end
	for _, id in ipairs(spine) do occupy(id) end
	local edges, edgeSet = {}, {}
	local function edgeKey(a: number, b: number) return math.min(a, b) * SIZE + math.max(a, b) end
	local function addEdge(a: number, b: number, kind: string)
		local k = edgeKey(a, b)
		if not edgeSet[k] then edgeSet[k] = true; table.insert(edges, { a = a, b = b, kind = kind }) end
	end
	for i = 2, #spine do addEdge(spine[i - 1], spine[i], "spine") end

	local frontierOrder, frontierParent = {}, {}
	local function addFrontier(parent: number)
		for _, nxt in ipairs(neighbors[parent]) do
			if not occupied[nxt] and frontierParent[nxt] == nil then
				frontierParent[nxt] = parent
				table.insert(frontierOrder, nxt)
			end
		end
	end
	for _, id in ipairs(spine) do addFrontier(id) end
	while #occupiedOrder < profile.rooms do
		local bestIndex, high = -1, -math.huge
		for i, id in ipairs(frontierOrder) do
			local score = weights[id] + .22 * hash(fieldSeed, id, 0, 12)
			if score > high then high = score; bestIndex = i end
		end
		local best = frontierOrder[bestIndex]
		addEdge(frontierParent[best], best, "branch")
		table.remove(frontierOrder, bestIndex)
		frontierParent[best] = nil
		occupy(best)
		addFrontier(best)
	end
	for _, id in ipairs(occupiedOrder) do
		for _, nb in ipairs(neighbors[id]) do
			if nb > id and occupied[nb] and not edgeSet[edgeKey(id, nb)] then
				if hash(fieldSeed, id, nb, 13) < profile.loops then addEdge(id, nb, "loop") end
			end
		end
	end

	local relay = spine[math.floor(#spine * .58) + 1]
	local onSpine = {}
	for _, id in ipairs(spine) do onSpine[id] = true end
	local branchRooms = {}
	for _, id in ipairs(occupiedOrder) do if not onSpine[id] then table.insert(branchRooms, id) end end
	table.sort(branchRooms, function(a, b) return hash(fieldSeed, a, 0, 14) < hash(fieldSeed, b, 0, 14) end)
	local specialty = {}
	for i = 1, math.min(3, #branchRooms) do specialty[branchRooms[i]] = i - 1 end

	local sortedIds = table.clone(occupiedOrder)
	table.sort(sortedIds)
	local rooms, roomById = {}, {}
	for _, id in ipairs(sortedIds) do
		local x, y = coords(id)
		local kind = "office"
		if specialty[id] ~= nil then kind = "specialty"
		elseif hash(fieldSeed, id, 0, 15) < .20 then kind = "altered" end
		if id == relay then kind = "relay" end
		if id == entry or id == exit then kind = "seam" end
		local options = Layout.scaleProfiles[kind]
		local variant = specialty[id] or math.floor(hash(fieldSeed, id, 0, 16) * #options)
		-- JS uses specialty.get(id) ?? ...; a seam/relay room that was specialty keeps that index.
		local option = options[variant + 1] or options[1]
		local room = { id = id, x = x, y = y, type = kind, name = option[1], widthMeters = option[2], depthMeters = option[3] }
		table.insert(rooms, room)
		roomById[id] = room
	end
	return {
		seed = seed, sector = sector, pattern = patternIndex, entry = entry, exit = exit, relay = relay,
		spine = spine, rooms = rooms, roomById = roomById, edges = edges,
	}
end

-- Canonical text used by the parity test (same format as tools/layout-dump.js).
function Layout.signature(g: SectorGraph): string
	local parts = { ("%d/%d/p%d e%d x%d r%d"):format(g.seed, g.sector, g.pattern, g.entry, g.exit, g.relay) }
	local roomParts = {}
	for _, r in ipairs(g.rooms) do table.insert(roomParts, ("%d:%s:%s"):format(r.id, r.type, r.name)) end
	table.insert(parts, table.concat(roomParts, ","))
	local edgeParts = {}
	for _, e in ipairs(g.edges) do
		table.insert(edgeParts, ("%d-%d:%s"):format(math.min(e.a, e.b), math.max(e.a, e.b), e.kind))
	end
	table.sort(edgeParts)
	table.insert(parts, table.concat(edgeParts, ","))
	local spineParts = {}
	for _, id in ipairs(g.spine) do table.insert(spineParts, tostring(id)) end
	table.insert(parts, table.concat(spineParts, ">"))
	return table.concat(parts, "|")
end

return Layout
