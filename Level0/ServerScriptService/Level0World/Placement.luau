-- Placement: finding good spots in the existing Level 0 geometry (workspace.Map) for new
-- furniture and details, without blocking hallways or overlapping anything.
--   Placement.init(rng, propsFolder)
--   Placement.mapWalkable()               find the floor players can walk to from the spawns
--   Placement.walkable(x, z)              is this on (or right beside) that floor?
--   Placement.floorAt(x, z)               visible carpet point (skips the invisible walk plane)
--   Placement.wallSpot(opts)              CFrame on the floor with its back to a wall, facing the room
--   Placement.openSpot(radius, height)    CFrame in an open area
--   Placement.ceilingSpot()               CFrame on the ceiling between light fixtures
--   Placement.wallPoint(width, height, minY, maxY) a flat stretch of wall for writing / stains
--   Placement.reserve(position, radius)   keep other things away from here
-- For the maze (Level0Shifts):
--   Placement.mapMonsterFloor()           the same floor map at the monster's size (run once)
--   Placement.panelBlocks(center, size)   which moves a wall panel would block
--   Placement.stillConnected(list)        with these panels up, can everyone still reach everything?
--   Placement.promptNear(point, radius)   is something you press a key on already here?

local Placement = {}

-- The playable building (from the map's layout) and places to keep clear.
Placement.MIN = Vector3.new(-20, 0, -380)
Placement.MAX = Vector3.new(1300, 0, 1000)
local KEEP_CLEAR = {
	{ p = Vector3.new(1059, 0, 728), r = 34 }, -- spawns
	{ p = Vector3.new(1010.6, 0, 272.7), r = 34 },
	{ p = Vector3.new(859.6, 0, 172.7), r = 34 },
	{ p = Vector3.new(164, 0, 297), r = 46 }, -- the exit door
	{ p = Vector3.new(174, 0, -116), r = 40 }, -- exit door B
	{ p = Vector3.new(577, 0, -364), r = 40 }, -- exit door C
	{ p = Vector3.new(1180, 0, 821), r = 26 }, -- the extras-level door
}
-- hallways that can seal after a blackout (Level0Shifts): nothing gets built across them
for _, g in require(script.Parent:WaitForChild("MazeGates")) do
	table.insert(KEEP_CLEAR, { p = Vector3.new(g[1], 0, g[2]), r = g[4] / 2 + 3 })
end

local rng
local map = workspace:WaitForChild("Map")
local reserved = {}

local archParams = RaycastParams.new()
archParams.FilterType = Enum.RaycastFilterType.Include
archParams.RespectCanCollide = true

local overlapParams = OverlapParams.new()
overlapParams.FilterType = Enum.RaycastFilterType.Include
overlapParams.RespectCanCollide = false

local solidParams = OverlapParams.new() -- the walls and doors themselves
solidParams.FilterType = Enum.RaycastFilterType.Include
solidParams.RespectCanCollide = true

-- Two prompts in one spot fight over the same key, so nothing that moves or spawns lands within
-- reach of another one. This keeps a live list of them instead of scanning the world.
local prompts = {}
local function watchPrompts(root)
	local function add(d)
		if d:IsA("ProximityPrompt") then
			prompts[d] = true
		end
	end
	for _, d in root:GetDescendants() do
		add(d)
	end
	root.DescendantAdded:Connect(add)
	root.DescendantRemoving:Connect(function(d)
		prompts[d] = nil
	end)
end

function Placement.promptNear(point, radius, ignore)
	for prompt in prompts do
		local part = prompt.Parent
		if part and part:IsA("BasePart") and (part.Position - point).Magnitude < radius and not (ignore and part:IsDescendantOf(ignore)) then
			return true
		end
	end
	return false
end

function Placement.init(random, propsFolder)
	rng = random
	if propsFolder.Parent then
		watchPrompts(propsFolder.Parent)
	end
	task.spawn(function()
		watchPrompts(workspace:WaitForChild("Level0Items"))
	end)
	local include = { map }
	local exitDoor = workspace:FindFirstChild("Exit Door")
	if exitDoor then
		table.insert(include, exitDoor)
	end
	local exitCandidates = workspace:FindFirstChild("ExitCandidates")
	if exitCandidates then
		table.insert(include, exitCandidates)
	end
	archParams.FilterDescendantsInstances = include
	solidParams.FilterDescendantsInstances = include
	local overlapInclude = table.clone(include)
	table.insert(overlapInclude, propsFolder)
	overlapParams.FilterDescendantsInstances = overlapInclude
	Placement.archParams = archParams
	Placement.overlapParams = overlapParams
end

function Placement.reserve(position, radius)
	table.insert(reserved, { p = position, r = radius })
end

local function flatDist(a, b)
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

-- Spawns, exit doors and the maze's corridor modules: places a new wall must never be.
function Placement.nearFixedPlace(position, radius)
	for _, zone in KEEP_CLEAR do
		if flatDist(zone.p, position) < zone.r + radius then
			return true
		end
	end
	return false
end

function Placement.isClear(position, radius)
	for _, zone in KEEP_CLEAR do
		if flatDist(zone.p, position) < zone.r + radius then
			return false
		end
	end
	for _, zone in reserved do
		if flatDist(zone.p, position) < zone.r + radius then
			return false
		end
	end
	return true
end

----------------------------------------------------------------------
-- Walkable floor
----------------------------------------------------------------------
-- The map has large floored areas nobody can get into. Anything placed there is wasted, and a
-- sealed-off maintenance door would skip the breaker objective. Before anything is placed, this
-- walks out from the spawns on a 4-stud grid, keeping a player's width off the walls, and
-- randomXZ then only picks from the floor it reached. If that fails, placement works as before
-- and Level0World's route check to the breaker is still the safety net.
local WALK_CELL = 4
local WALK_MIN_X, WALK_MIN_Z = -60, -420
local WALK_COLS, WALK_ROWS = 350, 365
local WALK_BOX = Vector3.new(2.6, 3.8, 2.6) -- about a player, from the shins up
local WALK_JITTER = 1.2 -- stays inside the clear box around a cell's center
local WALK_MINIMUM = 5000 -- fewer cells than this means the map isn't what this expects
local WALK_TIME_LIMIT = 30 -- real seconds; the server is busy starting up while this runs
local WALK_SLICE = 0.04 -- seconds of work between yields
local WALK_DOWN = Vector3.new(0, -10, 0)
local WALK_STEPS = {
	{ 1, 0, Vector3.new(WALK_CELL, 0, 0) },
	{ -1, 0, Vector3.new(-WALK_CELL, 0, 0) },
	{ 0, 1, Vector3.new(0, 0, WALK_CELL) },
	{ 0, -1, Vector3.new(0, 0, -WALK_CELL) },
}
-- A cell's byte: bit 1 = reachable, then one bit per direction a player can step from it.
local EDGE = { 2, 4, 8, 16 } -- +X, -X, +Z, -Z
local BACK = { 2, 1, 4, 3 } -- the same step, seen from the other cell
local STEP_OFFSET = { 1, -1, WALK_COLS, -WALK_COLS }
local MONSTER_BOX = Vector3.new(7, 10, 7) -- its hitbox is 8 wide; the grid only samples every 4 studs
local MONSTER_Y = 7.2
local AGENT_BOX = Vector3.new(3.8, 4, 3.8) -- the pathfinding agent the route checks use (radius 2)
local AGENT_Y = 4.2
local walkCells = nil -- buffer, one byte per cell
local walkList = nil -- buffer of the reachable cell indices (u32)
local walkCount = 0
local monsterCells = nil -- the same layout, for a body the size of the monster
local monsterStart, monsterCount = nil, 0
local agentCells, agentStart, agentCount = nil, nil, 0

local function walkCenter(i, j)
	return WALK_MIN_X + (i + 0.5) * WALK_CELL, WALK_MIN_Z + (j + 0.5) * WALK_CELL
end

-- Returns how many cells a player can reach (0 if the map couldn't be used).
function Placement.mapWalkable()
	local cells = buffer.create(WALK_COLS * WALK_ROWS)
	local queue = table.create(48000)
	local head, tail = 1, 0
	local function visit(k)
		buffer.writeu8(cells, k, bit32.bor(buffer.readu8(cells, k), 1))
		tail += 1
		queue[tail] = k
	end
	for _, s in workspace:GetChildren() do
		if s:IsA("SpawnLocation") and s.Enabled then
			local i = math.floor((s.Position.X - WALK_MIN_X) / WALK_CELL)
			local j = math.floor((s.Position.Z - WALK_MIN_Z) / WALK_CELL)
			if i >= 0 and i < WALK_COLS and j >= 0 and j < WALK_ROWS and bit32.band(buffer.readu8(cells, i + j * WALK_COLS), 1) == 0 then
				visit(i + j * WALK_COLS)
			end
		end
	end
	local started, breath = os.clock(), os.clock()
	while head <= tail do
		local k = queue[head]
		head += 1
		local i, j = k % WALK_COLS, k // WALK_COLS
		local x, z = walkCenter(i, j)
		local from = CFrame.new(x, 3.5, z)
		for d, step in WALK_STEPS do
			local ni, nj = i + step[1], j + step[2]
			if ni >= 0 and ni < WALK_COLS and nj >= 0 and nj < WALK_ROWS and bit32.band(buffer.readu8(cells, k), EDGE[d]) == 0 then
				local n = ni + nj * WALK_COLS
				-- every step is measured, even between two known cells: the maze needs the real graph
				if not workspace:Blockcast(from, WALK_BOX, step[3], archParams) then
					local theirs = buffer.readu8(cells, n)
					local isFloor = bit32.band(theirs, 1) == 1
					if not isFloor then
						local nx, nz = walkCenter(ni, nj)
						local ground = workspace:Raycast(Vector3.new(nx, 7, nz), WALK_DOWN, archParams)
						isFloor = ground ~= nil and ground.Normal.Y > 0.7 and ground.Position.Y > -1.6 and ground.Position.Y < 2.4
					end
					if isFloor then
						buffer.writeu8(cells, k, bit32.bor(buffer.readu8(cells, k), EDGE[d]))
						buffer.writeu8(cells, n, bit32.bor(theirs, EDGE[BACK[d]]))
						if bit32.band(theirs, 1) == 0 then
							visit(n)
						end
					end
				end
			end
		end
		if head % 64 == 0 and os.clock() - breath > WALK_SLICE then
			task.wait()
			breath = os.clock()
			if breath - started > WALK_TIME_LIMIT then
				warn("[Placement] Mapping the walkable floor took too long; placing anywhere")
				return 0
			end
		end
	end
	if tail < WALK_MINIMUM then
		warn(string.format("[Placement] Only %d walkable cells found; placing anywhere", tail))
		return 0
	end
	local list = buffer.create(tail * 4)
	for n = 1, tail do
		buffer.writeu32(list, (n - 1) * 4, queue[n])
	end
	walkCells, walkList, walkCount = cells, list, tail
	return tail, string.format("%.1fs", os.clock() - started)
end

-- Is this point inside something solid? (A ray that starts inside a wall doesn't hit that wall, so
-- the line-of-sight check below can't tell.)
function Placement.insideWall(x, z, params)
	return #workspace:GetPartBoundsInBox(CFrame.new(x, 3.5, z), Vector3.new(0.8, 2.4, 0.8), params or solidParams) > 0
end

-- The closest open spot on the playable floor, with room for a body.
function Placement.nearestFloor(position, params)
	if not walkCells then
		return nil
	end
	local ci = math.floor((position.X - WALK_MIN_X) / WALK_CELL)
	local cj = math.floor((position.Z - WALK_MIN_Z) / WALK_CELL)
	local box = Vector3.new(3, 4.6, 3)
	for radius = 0, 70 do
		for dj = -radius, radius do
			for di = -radius, radius do
				if math.max(math.abs(di), math.abs(dj)) == radius then
					local i, j = ci + di, cj + dj
					if i >= 0 and i < WALK_COLS and j >= 0 and j < WALK_ROWS and bit32.band(buffer.readu8(walkCells, i + j * WALK_COLS), 1) == 1 then
						local x, z = walkCenter(i, j)
						if #workspace:GetPartBoundsInBox(CFrame.new(x, 3.6, z), box, params or solidParams) == 0 then
							return Vector3.new(x, 3.6, z)
						end
					end
				end
			end
		end
		if radius % 8 == 7 then
			task.wait()
		end
	end
	return nil
end

function Placement.walkable(x, z)
	if not walkCells then
		return true -- no floor map: don't rule anything out
	end
	if Placement.insideWall(x, z) then
		return false
	end
	local i, j = math.floor((x - WALK_MIN_X) / WALK_CELL), math.floor((z - WALK_MIN_Z) / WALK_CELL)
	local from = Vector3.new(x, 3.5, z)
	for dj = -1, 1 do
		for di = -1, 1 do
			local ci, cj = i + di, j + dj
			if ci >= 0 and ci < WALK_COLS and cj >= 0 and cj < WALK_ROWS and bit32.band(buffer.readu8(walkCells, ci + cj * WALK_COLS), 1) == 1 then
				-- reachable floor only counts if no wall stands between it and this point
				local cx, cz = walkCenter(ci, cj)
				local toCell = Vector3.new(cx - x, 0, cz - z)
				if toCell.Magnitude < 0.01 or not workspace:Raycast(from, toCell, archParams) then
					return true
				end
			end
		end
	end
	return false
end

----------------------------------------------------------------------
-- Is the floor still all one piece? (the maze, Level0Shifts)
----------------------------------------------------------------------

-- The same map for a bigger body: the biggest connected piece of floor it fits through.
local function bodyFloor(box, height)
	local cells = buffer.create(WALK_COLS * WALK_ROWS)
	local fits = buffer.create(WALK_COLS * WALK_ROWS) -- 1 = fits, 2 = doesn't, 0 = not measured
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = archParams.FilterDescendantsInstances
	params.RespectCanCollide = true
	local function standsAt(k)
		local state = buffer.readu8(fits, k)
		if state == 0 then
			local x, z = walkCenter(k % WALK_COLS, k // WALK_COLS)
			state = if #workspace:GetPartBoundsInBox(CFrame.new(x, height, z), box, params) == 0 then 1 else 2
			buffer.writeu8(fits, k, state)
		end
		return state == 1
	end
	local breath = os.clock()
	for n = 0, walkCount - 1 do
		local k = buffer.readu32(walkList, n * 4)
		if standsAt(k) then
			local x, z = walkCenter(k % WALK_COLS, k // WALK_COLS)
			local from = CFrame.new(x, height, z)
			for d = 1, 3, 2 do -- +X and +Z: each step once
				if bit32.band(buffer.readu8(walkCells, k), EDGE[d]) ~= 0 then
					local m = k + STEP_OFFSET[d]
					if standsAt(m) and not workspace:Blockcast(from, box, WALK_STEPS[d][3], archParams) then
						buffer.writeu8(cells, k, bit32.bor(buffer.readu8(cells, k), 1, EDGE[d]))
						buffer.writeu8(cells, m, bit32.bor(buffer.readu8(cells, m), 1, EDGE[BACK[d]]))
					end
				end
			end
		end
		if n % 32 == 0 and os.clock() - breath > WALK_SLICE then
			task.wait()
			breath = os.clock()
		end
	end
	-- keep the biggest connected piece: that's where the monster can really go
	local label = buffer.create(WALK_COLS * WALK_ROWS)
	local queue = table.create(walkCount)
	local bestStart, bestCount = nil, 0
	for n = 0, walkCount - 1 do
		local k = buffer.readu32(walkList, n * 4)
		if bit32.band(buffer.readu8(cells, k), 1) == 1 and buffer.readu8(label, k) == 0 then
			local head, tail = 1, 1
			queue[1] = k
			buffer.writeu8(label, k, 1)
			while head <= tail do
				local c = queue[head]
				head += 1
				local flags = buffer.readu8(cells, c)
				for d = 1, 4 do
					if bit32.band(flags, EDGE[d]) ~= 0 then
						local m = c + STEP_OFFSET[d]
						if buffer.readu8(label, m) == 0 then
							buffer.writeu8(label, m, 1)
							tail += 1
							queue[tail] = m
						end
					end
				end
			end
			if tail > bestCount then
				bestStart, bestCount = k, tail
			end
		end
		if n % 512 == 0 and os.clock() - breath > WALK_SLICE then
			task.wait()
			breath = os.clock()
		end
	end
	if bestStart then
		-- keep only that piece, so the count below is exact
		local clean = buffer.create(WALK_COLS * WALK_ROWS)
		local head, tail = 1, 1
		queue[1] = bestStart
		buffer.writeu8(clean, bestStart, buffer.readu8(cells, bestStart))
		while head <= tail do
			local c = queue[head]
			head += 1
			local flags = buffer.readu8(cells, c)
			for d = 1, 4 do
				if bit32.band(flags, EDGE[d]) ~= 0 then
					local m = c + STEP_OFFSET[d]
					if buffer.readu8(clean, m) == 0 then
						buffer.writeu8(clean, m, buffer.readu8(cells, m))
						tail += 1
						queue[tail] = m
					end
				end
			end
		end
		return clean, bestStart, tail
	end
	return nil, nil, 0
end

-- Measured once, after the world is built: where a route-finding agent and the monster can go.
function Placement.mapMonsterFloor()
	if not walkCells then
		return 0
	end
	agentCells, agentStart, agentCount = bodyFloor(AGENT_BOX, AGENT_Y)
	monsterCells, monsterStart, monsterCount = bodyFloor(MONSTER_BOX, MONSTER_Y)
	return monsterCount
end

-- Which steps on one map a wall panel would stop for a body of this half-width, and which cells
-- that body could no longer stand in.
local function blocksFor(grid, half, minX, maxX, minZ, maxZ)
	local i0 = math.max(0, math.floor((minX - half - WALK_CELL - WALK_MIN_X) / WALK_CELL))
	local i1 = math.min(WALK_COLS - 1, math.ceil((maxX + half - WALK_MIN_X) / WALK_CELL))
	local j0 = math.max(0, math.floor((minZ - half - WALK_CELL - WALK_MIN_Z) / WALK_CELL))
	local j1 = math.min(WALK_ROWS - 1, math.ceil((maxZ + half - WALK_MIN_Z) / WALK_CELL))
	local moves, standing = {}, {}
	for j = j0, j1 do
		for i = i0, i1 do
			local k = i + j * WALK_COLS
			local flags = buffer.readu8(grid, k)
			if bit32.band(flags, 1) == 1 then
				local x, z = walkCenter(i, j)
				if x + half > minX and x - half < maxX and z + half > minZ and z - half < maxZ then
					table.insert(standing, k)
				end
				for d = 1, 3, 2 do
					if bit32.band(flags, EDGE[d]) ~= 0 then
						local x1 = if d == 1 then x + half + WALK_CELL else x + half
						local z1 = if d == 3 then z + half + WALK_CELL else z + half
						if x1 > minX and x - half < maxX and z1 > minZ and z - half < maxZ then
							table.insert(moves, k)
							table.insert(moves, d)
						end
					end
				end
			end
		end
	end
	return { moves = moves, cells = standing }
end

function Placement.panelBlocks(center, size)
	if not walkCells then
		return nil
	end
	local minX, maxX = center.X - size.X / 2, center.X + size.X / 2
	local minZ, maxZ = center.Z - size.Z / 2, center.Z + size.Z / 2
	return {
		walk = blocksFor(walkCells, WALK_BOX.X / 2, minX, maxX, minZ, maxZ),
		agent = agentCells and blocksFor(agentCells, AGENT_BOX.X / 2, minX, maxX, minZ, maxZ),
		monster = monsterCells and blocksFor(monsterCells, MONSTER_BOX.X / 2, minX, maxX, minZ, maxZ),
	}
end

local checkWork, checkQueue
local function floodCheck(grid, start, expected, blocks, body)
	if not checkWork then
		checkWork = buffer.create(WALK_COLS * WALK_ROWS)
		checkQueue = table.create(walkCount)
	end
	local work, queue = checkWork, checkQueue
	buffer.copy(work, 0, grid)
	local removed = 0
	for _, panel in blocks do
		local b = panel[body]
		if b then
			local moves = b.moves
			for m = 1, #moves, 2 do
				local k, d = moves[m], moves[m + 1]
				buffer.writeu8(work, k, bit32.band(buffer.readu8(work, k), bit32.bnot(EDGE[d])))
				local other = k + STEP_OFFSET[d]
				buffer.writeu8(work, other, bit32.band(buffer.readu8(work, other), bit32.bnot(EDGE[BACK[d]])))
			end
			for _, k in b.cells do
				if bit32.band(buffer.readu8(work, k), 1) == 1 then
					buffer.writeu8(work, k, 0)
					removed += 1
				end
			end
		end
	end
	if bit32.band(buffer.readu8(work, start), 1) == 0 then
		return false, 0, expected - removed
	end
	local head, tail = 1, 1
	queue[1] = start
	buffer.writeu8(work, start, bit32.bor(buffer.readu8(work, start), 128))
	while head <= tail do
		local c = queue[head]
		head += 1
		local flags = buffer.readu8(work, c)
		for d = 1, 4 do
			if bit32.band(flags, EDGE[d]) ~= 0 then
				local m = c + STEP_OFFSET[d]
				local theirs = buffer.readu8(work, m)
				if theirs < 128 and bit32.band(theirs, 1) == 1 then
					buffer.writeu8(work, m, theirs + 128)
					tail += 1
					queue[tail] = m
				end
			end
		end
	end
	return tail == expected - removed, tail, expected - removed
end

-- With these panels up (a list of panelBlocks results): can a player still reach every cell of
-- the floor, and can the monster still go everywhere it could before?
function Placement.stillConnected(blocks)
	if not walkCells then
		return false, "no floor map"
	end
	local ok, reached, wanted = floodCheck(walkCells, buffer.readu32(walkList, 0), walkCount, blocks, "walk")
	if not ok then
		return false, ("player floor %d/%d"):format(reached, wanted)
	end
	if agentCells then
		ok, reached, wanted = floodCheck(agentCells, agentStart, agentCount, blocks, "agent")
		if not ok then
			return false, ("route floor %d/%d"):format(reached, wanted)
		end
	end
	if monsterCells then
		ok, reached, wanted = floodCheck(monsterCells, monsterStart, monsterCount, blocks, "monster")
		if not ok then
			return false, ("monster floor %d/%d"):format(reached, wanted)
		end
	end
	return true
end

function Placement.floorSizes()
	return walkCount, monsterCount
end

function Placement.randomXZ()
	if walkList then
		local k = buffer.readu32(walkList, (rng:NextInteger(1, walkCount) - 1) * 4)
		local x, z = walkCenter(k % WALK_COLS, k // WALK_COLS)
		return x + rng:NextNumber(-WALK_JITTER, WALK_JITTER), z + rng:NextNumber(-WALK_JITTER, WALK_JITTER)
	end
	return rng:NextNumber(Placement.MIN.X, Placement.MAX.X), rng:NextNumber(Placement.MIN.Z, Placement.MAX.Z)
end

-- The visible carpet below (x, z), skipping the invisible walking plane. Also checks there's a
-- ceiling overhead (so it's inside the building).
function Placement.floorAt(x, z)
	local origin = Vector3.new(x, 14, z)
	for _ = 1, 4 do
		local hit = workspace:Raycast(origin, Vector3.new(0, -20, 0), archParams)
		if not hit then
			return nil
		end
		if hit.Normal.Y < 0.9 then
			return nil
		end
		if hit.Instance.Transparency < 0.9 then
			if hit.Position.Y > 1 or hit.Position.Y < -1 then
				return nil -- on top of something, or a pit
			end
			local up = workspace:Raycast(hit.Position + Vector3.new(0, 1, 0), Vector3.new(0, 40, 0), archParams)
			if not up or up.Position.Y < 20 then
				return nil -- no ceiling, or something low overhead
			end
			return hit.Position, hit.Instance
		end
		origin = hit.Position - Vector3.new(0, 0.05, 0)
	end
	return nil
end

function Placement.boxClear(cframe, size)
	return #workspace:GetPartBoundsInBox(cframe, size, overlapParams) == 0
end

local function isWallHit(hit)
	return hit and math.abs(hit.Normal.Y) < 0.05 and hit.Instance.Size.Y > 10 and hit.Instance.Transparency < 0.5
end

-- opts: width, depth, height, front (clear room needed in front), minDist/maxDist from the
-- random start point to the wall, clear (keep-away radius)
function Placement.wallSpot(opts)
	local width, depth, height = opts.width or 4, opts.depth or 3, opts.height or 6
	local front = opts.front or 8
	for attempt = 1, opts.tries or 40 do
		local x, z = Placement.randomXZ()
		local floor = Placement.floorAt(x, z)
		if floor and Placement.isClear(floor, opts.clear or 8) then
			local angle = rng:NextNumber(0, math.pi * 2)
			local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
			local origin = floor + Vector3.new(0, 4, 0)
			local hit = workspace:Raycast(origin, dir * (opts.maxDist or 30), archParams)
			if isWallHit(hit) then
				local n = Vector3.new(hit.Normal.X, 0, hit.Normal.Z).Unit
				local along = Vector3.new(-n.Z, 0, n.X)
				local wallBase = Vector3.new(hit.Position.X, floor.Y, hit.Position.Z)
				local flat = true
				for _, s in { -width / 2, 0, width / 2 } do
					for _, h in { 2, math.min(height, 9) } do
						local probe = workspace:Raycast(wallBase + Vector3.new(0, h, 0) + n * 1 + along * s, -n * 2, archParams)
						if not probe or math.abs(probe.Distance - 1) > 0.25 then
							flat = false
						end
					end
				end
				if flat then
					-- room to walk past it
					local blocked = workspace:Raycast(wallBase + Vector3.new(0, 4, 0) + n * 0.3, n * (depth + front), archParams)
					local aheadX, aheadZ = wallBase.X + n.X * (depth + 2), wallBase.Z + n.Z * (depth + 2)
					local floorAhead = Placement.floorAt(aheadX, aheadZ)
					if not blocked and floorAhead and Placement.walkable(aheadX, aheadZ) then
						local center = wallBase + n * (depth / 2 + 0.2)
						local base = CFrame.lookAt(center, center + n)
						local box = base * CFrame.new(0, 0.7 + math.min(height, 21) / 2, 0)
						if Placement.boxClear(box, Vector3.new(width, math.min(height, 21), depth)) then
							return base, n, wallBase
						end
					end
				end
			end
		end
		if attempt % 10 == 0 then
			task.wait()
		end
	end
	return nil
end

function Placement.openSpot(radius, height, tries)
	for attempt = 1, tries or 40 do
		local x, z = Placement.randomXZ()
		local floor = Placement.floorAt(x, z)
		if floor and Placement.isClear(floor, radius + 4) then
			local h = math.min(height or 6, 21)
			if Placement.boxClear(CFrame.new(floor + Vector3.new(0, 0.7 + h / 2, 0)), Vector3.new(radius * 2, h, radius * 2)) then
				return CFrame.new(floor) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
			end
		end
		if attempt % 10 == 0 then
			task.wait()
		end
	end
	return nil
end

-- A spot on the ceiling (returns a CFrame at the ceiling surface, Y up).
function Placement.ceilingSpot(clearance)
	for attempt = 1, 30 do
		local x, z = Placement.randomXZ()
		local floor = Placement.floorAt(x, z)
		if floor then
			local hit = workspace:Raycast(floor + Vector3.new(0, 2, 0), Vector3.new(0, 40, 0), archParams)
			if hit and hit.Normal.Y < -0.9 and hit.Position.Y > 24 and hit.Instance.Material ~= Enum.Material.Neon then
				local c = clearance or 2.4
				local around = workspace:GetPartBoundsInBox(CFrame.new(hit.Position - Vector3.new(0, 0.7, 0)), Vector3.new(c * 2, 1.2, c * 2), overlapParams)
				if #around == 0 then
					return CFrame.new(hit.Position) * CFrame.Angles(0, math.rad(rng:NextInteger(0, 3) * 90), 0)
				end
			end
		end
		if attempt % 10 == 0 then
			task.wait()
		end
	end
	return nil
end

-- A flat stretch of wall: returns the CFrame of a surface facing out of the wall at a random
-- height between minY and maxY (front face = into the room).
function Placement.wallPoint(width, height, minY, maxY)
	for attempt = 1, 30 do
		local x, z = Placement.randomXZ()
		local floor = Placement.floorAt(x, z)
		if floor and Placement.isClear(floor, 4) then
			local angle = rng:NextNumber(0, math.pi * 2)
			local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
			local y = rng:NextNumber(minY, maxY)
			local hit = workspace:Raycast(Vector3.new(floor.X, y, floor.Z), dir * 28, archParams)
			if isWallHit(hit) then
				local n = Vector3.new(hit.Normal.X, 0, hit.Normal.Z).Unit
				local along = Vector3.new(-n.Z, 0, n.X)
				local flat = true
				for _, s in { -width / 2, width / 2 } do
					for _, h in { -height / 2, height / 2 } do
						local probe = workspace:Raycast(hit.Position + Vector3.new(0, h, 0) + n * 1 + along * s, -n * 2, archParams)
						if not probe or math.abs(probe.Distance - 1) > 0.2 then
							flat = false
						end
					end
				end
				if flat then
					local center = hit.Position + n * 0.04
					return CFrame.lookAt(center, center + n), n
				end
			end
		end
		if attempt % 10 == 0 then
			task.wait()
		end
	end
	return nil
end

return Placement
