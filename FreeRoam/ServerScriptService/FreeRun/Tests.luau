--!strict
-- Free Run v2 self-checks. Run from the command bar / execute_luau:
--   require(game.ServerScriptService.FreeRun.Tests).all()
-- Returns a report string; every failure names the seed and chunk so it can be reproduced.
local RS = game:GetService("ReplicatedStorage")
local FR = RS:WaitForChild("FreeRun")
local Maze = require(FR.Maze)

local N = Maze.N
local Tests = {}
Tests.SEEDS = { 1847, 221781380, 99, 4242, 7, 31337, 555, 90210 }

-- Same seed -> same chunk, whether generated fresh or in another order.
function Tests.determinism(): { string }
	local out = {}
	for _, seed in ipairs(Tests.SEEDS) do
		local sigs = {}
		for cx = -2, 2 do for cz = -2, 2 do sigs[Maze.key(cx, cz)] = Maze.signature(Maze.chunk(seed, cx, cz)) end end
		Maze.clearCache()
		for cx = 2, -2, -1 do
			for cz = 2, -2, -1 do
				if Maze.signature(Maze.chunk(seed, cx, cz)) ~= sigs[Maze.key(cx, cz)] then
					table.insert(out, ("seed %d chunk %d,%d differs between runs"):format(seed, cx, cz))
				end
			end
		end
	end
	return out
end

-- Seams: both sides of every chunk edge agree on portals, and portal cells are walkable on both sides.
function Tests.seams(): { string }
	local out = {}
	for _, seed in ipairs(Tests.SEEDS) do
		for cx = -3, 3 do
			for cz = -3, 3 do
				local a, east, north = Maze.chunk(seed, cx, cz), Maze.chunk(seed, cx + 1, cz), Maze.chunk(seed, cx, cz + 1)
				local function same(x: { number }, y: { number }) return table.concat(x, ",") == table.concat(y, ",") end
				if not same(a.portals.E, east.portals.W) then table.insert(out, ("seed %d %d,%d east seam mismatch"):format(seed, cx, cz)) end
				if not same(a.portals.N, north.portals.S) then table.insert(out, ("seed %d %d,%d north seam mismatch"):format(seed, cx, cz)) end
				if #a.portals.E == 0 or #a.portals.N == 0 then table.insert(out, ("seed %d %d,%d edge without a portal"):format(seed, cx, cz)) end
				for _, j in ipairs(a.portals.E) do
					if a.rooms[a.cell[Maze.idx(N - 1, j)]].void or east.rooms[east.cell[Maze.idx(0, j)]].void then
						table.insert(out, ("seed %d %d,%d east portal %d lands in a void"):format(seed, cx, cz, j))
					end
				end
			end
		end
	end
	return out
end

-- Connectivity: flood fill from the hub over a 9 x 9 chunk window (closed doors stay closed);
-- every walkable cell of the inner 7 x 7, except sealed rooms, must be reached.
-- Also counts loops (edges - nodes + 1 over the room graph) and the region mix.
function Tests.connectivity(seed: number): ({ string }, number, number, { [string]: number })
	local out = {}
	local R = 4
	local seen: { [string]: boolean } = {}
	local function k(cx: number, cz: number, i: number, j: number) return cx .. ":" .. cz .. ":" .. i .. ":" .. j end
	local start = Maze.chunk(seed, 0, 0)
	local st = start.station :: { i: number, j: number, room: number }
	local queue = { { 0, 0, st.i, st.j } }
	seen[k(0, 0, st.i, st.j)] = true
	local head = 1
	while head <= #queue do
		local q = queue[head]
		head += 1
		for _, n in ipairs(Maze.neighbours(seed, q[1], q[2], q[3], q[4])) do
			if math.abs(n[1]) > R or math.abs(n[2]) > R then continue end
			local key = k(n[1], n[2], n[3], n[4])
			if not seen[key] then seen[key] = true; table.insert(queue, n) end
		end
	end
	local cells, missed, loops = 0, 0, 0
	local mix: { [string]: number } = {}
	for cx = -R + 1, R - 1 do
		for cz = -R + 1, R - 1 do
			local c = Maze.chunk(seed, cx, cz)
			mix[c.region] = (mix[c.region] or 0) + 1
			local live, links = 0, 0
			local linked: { [number]: boolean } = {}
			for _, r in ipairs(c.rooms) do if not r.void then live += 1 end end
			for key, kind in pairs(c.openE) do
				local a, b = c.cell[key + 1], c.cell[key + N + 1]
				if kind == "open" and not linked[a * 4096 + b] then linked[a * 4096 + b] = true; links += 1 end
			end
			for key, kind in pairs(c.openN) do
				local a, b = c.cell[key + 1], c.cell[key + 2]
				if kind == "open" and not linked[a * 4096 + b] then linked[a * 4096 + b] = true; links += 1 end
			end
			loops += math.max(0, links - live + 1)
			local doors: { [number]: number } = {}
			for i = 0, N - 1 do
				for j = 0, N - 1 do
					local r = c.rooms[c.cell[Maze.idx(i, j)]]
					if r.void or r.id == c.sealed then continue end
					cells += 1
					if not seen[k(cx, cz, i, j)] then
						missed += 1
						if missed <= 5 then table.insert(out, ("seed %d chunk %d,%d cell %d,%d unreachable (%s)"):format(seed, cx, cz, i, j, c.region)) end
					end
				end
			end
			for key, kind in pairs(c.openE) do
				if kind == "open" then
					local a, b = c.cell[key + 1], c.cell[key + N + 1]
					doors[a] = (doors[a] or 0) + 1; doors[b] = (doors[b] or 0) + 1
				end
			end
			for key, kind in pairs(c.openN) do
				if kind == "open" then
					local a, b = c.cell[key + 1], c.cell[key + 2]
					doors[a] = (doors[a] or 0) + 1; doors[b] = (doors[b] or 0) + 1
				end
			end
			for _, r in ipairs(c.rooms) do
				if not r.void and r.id ~= c.sealed and not doors[r.id] and live > 1 then
					-- a room may still be reached only through a portal; that is fine
					local portal = false
					for _, j in ipairs(c.portals.W) do if r.x == 0 and j >= r.z and j < r.z + r.d then portal = true end end
					for _, j in ipairs(c.portals.E) do if r.x + r.w == N and j >= r.z and j < r.z + r.d then portal = true end end
					for _, i in ipairs(c.portals.S) do if r.z == 0 and i >= r.x and i < r.x + r.w then portal = true end end
					for _, i in ipairs(c.portals.N) do if r.z + r.d == N and i >= r.x and i < r.x + r.w then portal = true end end
					if not portal then table.insert(out, ("seed %d chunk %d,%d room %d has no door"):format(seed, cx, cz, r.id)) end
				end
			end
		end
	end
	if missed > 5 then table.insert(out, ("seed %d: %d more unreachable cells"):format(seed, missed - 5)) end
	return out, cells, loops, mix
end

-- Region mix over a wide area: mostly backrooms, with every sector type present.
function Tests.regions(): { string }
	local out = {}
	for _, seed in ipairs({ 1847, 99, 4242 }) do
		local mix, total = {}, 0
		for cx = -15, 14 do
			for cz = -15, 14 do
				local r = Maze.region(seed, cx, cz)
				mix[r] = (mix[r] or 0) + 1
				total += 1
			end
		end
		local share = (mix.backrooms or 0) / total
		if share < .55 or share > .85 then table.insert(out, ("seed %d: backrooms %.0f%% of 900 chunks (want ~70%%)"):format(seed, share * 100)) end
		local kinds = 0
		for _ in pairs(mix) do kinds += 1 end
		if kinds < 6 then table.insert(out, ("seed %d: only %d region types in 900 chunks"):format(seed, kinds)) end
	end
	return out
end

-- Build smoke: build the hub and a few chunks of every region type, report errors and part counts.
function Tests.buildSmoke(): { string }
	local Builder = require(script.Parent.Builder)
	local out = {}
	local seen: { [string]: number } = {}
	local errors, parts, built = 0, 0, 0
	local t0 = os.clock()
	for _, seed in ipairs({ 1847, 99 }) do
		for cx = -6, 6 do
			for cz = -6, 6 do
				local region = Maze.region(seed, cx, cz)
				if (seen[region] or 0) >= 2 then continue end
				seen[region] = (seen[region] or 0) + 1
				local ok, m = pcall(Builder.buildChunk, seed, cx, cz, { relays = {}, revealed = {} })
				if ok then
					built += 1
					parts += #m:GetDescendants()
					m:Destroy()
				else
					errors += 1
					table.insert(out, ("build error seed %d chunk %d,%d %s: %s"):format(seed, cx, cz, region, tostring(m)))
				end
			end
		end
	end
	table.insert(out, 1, ("built %d chunks in %.2fs (%.0f instances each), %d errors"):format(built, os.clock() - t0, parts / math.max(1, built), errors))
	return out
end

local function checkWingDoorways(m: Model, c: Maze.Chunk, room: Maze.Room, out: { string })
	local origin = Maze.origin(c.cx, c.cz)
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { m }
	params.RespectCanCollide = true
	local function opening(i: number, j: number, di: number, dj: number)
		local passable = false
		for _, n in Maze.neighbours(c.seed, c.cx, c.cz, i, j) do
			local dx = (n[1] - c.cx) * N + n[3] - i
			local dz = (n[2] - c.cz) * N + n[4] - j
			if dx == di and dz == dj then passable = true; break end
		end
		if not passable then return end
		local face = origin + Vector3.new((i + .5 + di / 2) * Maze.CELL, 3, (j + .5 + dj / 2) * Maze.CELL)
		local inward = Vector3.new(-di, 0, -dj)
		local box = CFrame.lookAt(face + inward * 2.6, face + inward * 4)
		for _, obstacle in workspace:GetPartBoundsInBox(box, Vector3.new(3.6, 4.8, 4.8), params) do
			table.insert(out, ("%s %s doorway (%d,%d) blocked by %s"):format(c.region, m.Name, i, j, obstacle:GetFullName()))
		end
	end
	for i = room.x, room.x + room.w - 1 do
		opening(i, room.z, 0, -1)
		opening(i, room.z + room.d - 1, 0, 1)
	end
	for j = room.z, room.z + room.d - 1 do
		opening(room.x, j, -1, 0)
		opening(room.x + room.w - 1, j, 1, 0)
	end
end

-- Exercise one real landmark from every new wing, even when the hub's immediate
-- clipping-test window contains only familiar halls. Kit imports are optional.
function Tests.wings(): { string }
	local out = {}
	local Builder = require(script.Parent.Builder)
	local kit = game.ServerStorage:FindFirstChild("FreeRunPropKit")
	local wingModels: { [string]: { string } } = {
		medical = { "MedicalExamCouch", "AsylumBed", "MedicalVitalsCart", "AsylumCart" },
		research = { "ResearchObservationBay", "Desk" },
		mall = { "MallStorefrontBay", "L0Table" },
	}
	local checked: { [string]: boolean } = {}
	local remaining = 3
	for radius = 0, 30 do
		for cx = -radius, radius do
			for cz = -radius, radius do
				if math.max(math.abs(cx), math.abs(cz)) ~= radius then continue end
				local region = Maze.region(1847, cx, cz)
				if checked[region] or not wingModels[region] then continue end
				local c = Maze.chunk(1847, cx, cz)
				local found = false
				for _, room in c.rooms do if room.kind == region .. "_hall" then found = true; break end end
				if not found then continue end
				checked[region] = true
				remaining -= 1
				local m = Builder.buildChunk(1847, cx, cz, { relays = {}, revealed = {} })
				local where = ("%s %s"):format(region, m.Name)
				local hall: Maze.Room? = nil
				for _, r in c.rooms do if r.kind == region .. "_hall" then hall = r; break end end
				local floor = m:FindFirstChild("Floor")
				if m:GetAttribute("Theme") ~= region or not floor or floor:GetAttribute("Theme") ~= region or not hall then
					table.insert(out, where .. ": missing or mislabelled wing or hall")
				else
					local room = hall
					local function inHall(name: string): number
						local total = 0
						for _, p in m:GetChildren() do
							if p.Name ~= name or not (p:IsA("BasePart") or p:IsA("Model")) then continue end
							local pos = p:GetPivot().Position - Maze.origin(cx, cz)
							if pos.X > room.x * Maze.CELL and pos.X < (room.x + room.w) * Maze.CELL
								and pos.Z > room.z * Maze.CELL and pos.Z < (room.z + room.d) * Maze.CELL then total += 1 end
						end
						return total
					end
					local names = wingModels[region]
					for j = 1, #names, 2 do
						local primary, fallback = names[j], names[j+1]
						local expected = if kit and kit:FindFirstChild(primary, true) then primary else fallback
						if inHall(expected) == 0 then table.insert(out, where .. ": no " .. expected .. " in its landmark") end
					end
					if region == "mall" and inHall("L0Table") < 2 then table.insert(out, where .. ": missing dining island") end
					m.Parent = workspace
					local ok, err = pcall(checkWingDoorways, m, c, room, out)
					if not ok then table.insert(out, where .. ": doorway test error " .. tostring(err)) end
				end
				m:Destroy()
				task.wait()
			end
		end
		if remaining == 0 then break end
	end
	for region in wingModels do
		if not checked[region] then table.insert(out, "seed 1847: no " .. region .. " within 30 chunks of hub") end
	end
	return out
end

-- Clipping: kit props that sit inside walls, pillars or other props (boxes shrunk to 85%, so touching is fine).
function Tests.clipping(): (number, { string })
	local Builder = require(script.Parent.Builder)
	local kit = game:GetService("ServerStorage"):FindFirstChild("FreeRunPropKit")
	if not kit then return 0, { "no FreeRunPropKit" } end
	local propNames, fixtures = {}, { L0CeilingGrid = true, L0Fixture = true, L0Baseboard = true, L0Vent = true, WallCap = true } -- WallCap hugs wall ends by design
	for _, d in ipairs(kit:GetDescendants()) do
		if not d:IsA("BasePart") then continue end
		if d.Name:match("^L0Acoustic[1-4]x[1-4]$") then fixtures[d.Name] = true end
		if not fixtures[d.Name] then propNames[d.Name] = true end
	end
	local function label(x: BasePart): string
		local m = x.Parent
		return if m and m:IsA("Model") and kit:FindFirstChild(m.Name, true) then m.Name else x.Name
	end
	local stacked = { ["CRT|Desk"] = true, ["Desk|CRT"] = true, ["CardboardBox|FilingCabinet"] = true, ["FilingCabinet|CardboardBox"] = true }
	local folder = Instance.new("Folder")
	folder.Name = "FreeRunClipTest"
	folder.Parent = workspace -- spatial queries only see parts in the workspace
	local hits, samples, built = {}, {}, 0
	for _, seed in ipairs(Tests.SEEDS) do
		for cx = -2, 2 do
			for cz = -2, 2 do
				local ok, m = pcall(Builder.buildChunk, seed, cx, cz, { relays = {}, revealed = {} })
				if not ok then hits["build error " .. tostring(m)] = 1; continue end
				built += 1
				local region = m:GetAttribute("Region")
				m.Parent = folder
				local params = OverlapParams.new()
				params.FilterType = Enum.RaycastFilterType.Include
				params.FilterDescendantsInstances = { m }
				for _, x in ipairs(m:GetDescendants()) do
					if not (x:IsA("BasePart") and propNames[x.Name]) then continue end
					local exact: { BasePart }? = nil
					for _, o in ipairs(workspace:GetPartBoundsInBox(x.CFrame, x.Size * .85, params)) do
						-- Parts of one imported prop can overlap. Direct children of the
						-- chunk, however, are separate placed props (including the rally chairs).
						if o == x or (o.Parent == x.Parent and x.Parent ~= m) or o.Transparency >= 1 or o.Name == "Floor" or fixtures[o.Name] or o.Name == "LightPanel" or o.Name == "DeadPanel" then continue end
						if o.Name == "Ceiling" then
							local kind = label(x)
							-- Recessed fixtures and damaged-tile kits are fitted into the slab.
							if kind == "L0TrofferPair" or kind == "L0Troffer" or kind == "L0CeilingHole" or kind == "L0HangingTile" then continue end
							exact = exact or workspace:GetPartsInPart(x, params)
							if not table.find(exact, o) then continue end
						end
						if o.Parent == m and x.Parent == m then
							-- A slatted frame or rim has empty space inside its bounds.
							-- Test the actual collision geometry once a broad hit is found.
							exact = exact or workspace:GetPartsInPart(x, params)
							if not table.find(exact, o) then continue end
						end
						if stacked[label(x) .. "|" .. label(o)] then continue end
						local k = tostring(region) .. ": " .. label(x) .. " in " .. (if propNames[o.Name] then label(o) else o.Name)
						hits[k] = (hits[k] or 0) + 1
						samples[k] = samples[k] or ("seed %d %s @ %s; %s @ %s"):format(seed, x:GetFullName(), tostring(x.Position), o:GetFullName(), tostring(o.Position))
					end
				end
				m:Destroy()
				if built % 4 == 0 then task.wait() end
			end
		end
	end
	folder:Destroy()
	local out = {}
	for k, n in pairs(hits) do table.insert(out, k .. " x" .. n .. " " .. (samples[k] or "")) end
	table.sort(out)
	return built, out
end

-- Each PipeRun combines two small hanger rods and its low flanges in one mesh.
-- The paired light also shares one mesh across two panels. Whole-mesh bounds
-- cannot tell whether a rod actually passes through the face of a fixture.
local function checkPipeFixtures(m: Model, issues: { string }, directions: { [string]: boolean })
	local pipes: { CFrame } = {}
	local lights: { CFrame } = {}
	for _, child in m:GetChildren() do
		if not child:IsA("Model") then continue end
		if child.Name == "PipeRun" then table.insert(pipes, child:GetPivot()) end
		if child.Name == "L0TrofferPair" then table.insert(lights, child:GetPivot()) end
	end
	-- Values are the Blender geometry in studs. The rolled lip is slightly
	-- wider than the acrylic. Allow another .02 studs beyond the rod edges.
	local halfLength = 1.251 / .28 / 2 + .06 + .02
	local halfWidth = .642 / .28 / 2 + .06 + .02
	for _, pipe in pipes do
		for _, offset in { -3, 3 } do
			local base = pipe:PointToWorldSpace(Vector3.new(offset, .55, 0))
			local top = pipe:PointToWorldSpace(Vector3.new(offset, 1.95, 0))
			for _, light in lights do
				local point = light:PointToObjectSpace(top)
				if math.abs(point.Z) > 10 or math.abs(point.X) > 10 then continue end
				local axis = if math.abs(pipe.RightVector.X) > .9 then "X" else "Z"
				directions[axis] = true
				if top.Y < light.Y - .42 or base.Y > light.Y - .014 then continue end
				if math.abs(point.Z) < halfWidth and math.abs(math.abs(point.X) - 2.6) < halfLength then
					table.insert(issues, ("%s: pipe hanger at %s crosses troffer at %s"):format(m.Name, tostring(top), tostring(light.Position)))
				end
			end
		end
	end
end

local function checkCeilingPanels(m: Model, issues: { string })
	local ceilings: { BasePart } = {}
	local panels: { BasePart } = {}
	for _, p in m:GetChildren() do
		if not p:IsA("BasePart") then continue end
		if p.Name == "Ceiling" then table.insert(ceilings, p) end
		if p.Name == "L0CeilingGrid" or p.Name:match("^L0Acoustic[1-4]x[1-4]$") then table.insert(panels, p) end
	end
	if m:GetAttribute("Region") == "hub" and #panels == 0 then table.insert(issues, m.Name .. ": hub has no acoustic grid") end
	for _, sheet in panels do
		if sheet.Name == "L0CeilingGrid" then
			if math.abs(sheet.Size.X / 24 - 2) > .01 or math.abs(sheet.Size.Y / 24 - 2) > .01 then
				table.insert(issues, m.Name .. ": stretched stock grid at " .. tostring(sheet.Position))
			end
			continue
		end
		local w, d = sheet.Name:match("^L0Acoustic(%d)x(%d)$")
		if math.abs(sheet.Size.X - (tonumber(w) :: number) * Maze.CELL) > .02 or math.abs(sheet.Size.Z - (tonumber(d) :: number) * Maze.CELL) > .02 then
			table.insert(issues, m.Name .. ": wrong metric panel pitch for " .. sheet.Name)
		end
		local spans = 0
		for _, slab in ceilings do
			local delta = sheet.Position - slab.Position
			if math.abs(delta.X) + sheet.Size.X / 2 <= slab.Size.X / 2 + .02 and math.abs(delta.Z) + sheet.Size.Z / 2 <= slab.Size.Z / 2 + .02
				and math.abs(delta.Y + (sheet.Size.Y + slab.Size.Y) / 2 + .005) < .02 then spans += 1 end
		end
		if spans ~= 1 then table.insert(issues, m.Name .. ": misplaced acoustic panel at " .. tostring(sheet.Position)) end
	end
end

-- Audit regressions. Use built assets and absolute positions, including pairs
-- straddling a chunk boundary. Elevated ward bears are a separate bed detail.
function Tests.placement(): { string }
	local Builder = require(script.Parent.Builder)
	local issues = {}
	local positions: { Vector3 } = {}
	local pipeDirections: { [string]: boolean } = {}
	for _, key in { { 0, 0 }, { -1, 0 }, { 0, -1 }, { -1, -1 }, { 7, 3 }, { 6, 3 }, { 7, 2 }, { 6, 2 },
		{ -4, -2 }, { -2, 2 }, { 12, 8 }, { 5, -5 }, { 0, 6 } } do
		local m = Builder.buildChunk(1847, key[1], key[2], { relays = {}, revealed = {} })
		checkCeilingPanels(m, issues)
		checkPipeFixtures(m, issues, pipeDirections)
		if key[1] == 0 and key[2] == 0 then
			local station = m:GetAttribute("StationPos") :: Vector3
			local anchor = Vector3.new(station.X - 5, 0, station.Z - 9)
			local top: BasePart? = nil
			local chairs: { BasePart } = {}
			for _, p in m:GetChildren() do
				if not p:IsA("BasePart") then continue end
				local delta = Vector3.new(p.Position.X, 0, p.Position.Z) - anchor
				if p.Name == "L0Table" and delta.Magnitude < .1 then top = p end
				if p.Name == "L0PlainChair" and delta.Magnitude < 6 then table.insert(chairs, p) end
			end
			if not top or #chairs ~= 2 then
				table.insert(issues, "seed 1847: rally table or either chair missing")
			else
				for _, chair in chairs do
					local centerDistance = math.abs(chair.Position.X - top.Position.X)
					local gap = centerDistance - (top.Size.X + chair.Size.Z) / 2
					if gap < .15 then table.insert(issues, ("seed 1847: rally chair at %s, table gap %.2f"):format(tostring(chair.Position), gap)) end
				end
			end
		end
		for _, p in m:GetChildren() do
			if p:IsA("BasePart") and p.Name == "L0Teddy" and p.Position.Y < 2 then
				for _, other in positions do
					-- Each bear stands 1.2 studs from its reserved wall anchor.
					if (p.Position - other).Magnitude < 51.5 then
						table.insert(issues, ("seed 1847: repeated floor bears at %s and %s"):format(tostring(p.Position), tostring(other)))
					end
				end
				table.insert(positions, p.Position)
			end
		end
		m:Destroy()
		task.wait()
	end
	if not pipeDirections.X or not pipeDirections.Z then table.insert(issues, "seed 1847: missing a pipe/fixture orientation in sampled chunks") end
	if #positions == 0 then table.insert(issues, "seed 1847: no surviving teddy-and-shoe scene in sampled chunks") end
	return issues
end

function Tests.all(): string
	local lines = {}
	local function section(name: string, problems: { string })
		table.insert(lines, ("%s: %d problems"):format(name, #problems))
		for i, p in ipairs(problems) do if i <= 8 then table.insert(lines, "  " .. p) end end
	end
	section("determinism", Tests.determinism())
	section("seams", Tests.seams())
	local all, cells, loops, chunks = {}, 0, 0, 0
	for _, seed in ipairs(Tests.SEEDS) do
		local p, c, l = Tests.connectivity(seed)
		for _, x in ipairs(p) do table.insert(all, x) end
		cells += c; loops += l; chunks += 49
	end
	section(("connectivity (%d cells, %.1f loops per chunk)"):format(cells, loops / chunks), all)
	if loops / chunks < 1 then table.insert(lines, "  too few loops") end
	section("regions", Tests.regions())
	section("destination wings", Tests.wings())
	section("placement", Tests.placement())
	local b = Tests.buildSmoke()
	table.insert(lines, "build: " .. table.remove(b, 1))
	for _, x in ipairs(b) do table.insert(lines, "  " .. x) end
	local built, clips = Tests.clipping()
	section(("clipping (%d chunks)"):format(built), clips)
	return table.concat(lines, "\n")
end

return Tests
