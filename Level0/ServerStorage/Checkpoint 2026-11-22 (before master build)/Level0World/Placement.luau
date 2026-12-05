-- Placement: finding good spots in the existing Level 0 geometry (workspace.Map) for new
-- furniture and details, without blocking hallways or overlapping anything.
--   Placement.init(rng, propsFolder)
--   Placement.floorAt(x, z)               visible carpet point (skips the invisible walk plane)
--   Placement.wallSpot(opts)              CFrame on the floor with its back to a wall, facing the room
--   Placement.openSpot(radius, height)    CFrame in an open area
--   Placement.ceilingSpot()               CFrame on the ceiling between light fixtures
--   Placement.wallPoint(width, height, minY, maxY) a flat stretch of wall for writing / stains
--   Placement.reserve(position, radius)   keep other things away from here

local Placement = {}

-- The playable building (from the map's layout) and places to keep clear.
Placement.MIN = Vector3.new(-20, 0, -380)
Placement.MAX = Vector3.new(1300, 0, 1000)
local KEEP_CLEAR = {
	{ p = Vector3.new(1059, 0, 728), r = 34 }, -- spawns
	{ p = Vector3.new(1010.6, 0, 272.7), r = 34 },
	{ p = Vector3.new(859.6, 0, 172.7), r = 34 },
	{ p = Vector3.new(164, 0, 297), r = 46 }, -- the exit door
	{ p = Vector3.new(1180, 0, 821), r = 26 }, -- the extras-level door
}

local rng
local map = workspace:WaitForChild("Map")
local reserved = {}

local archParams = RaycastParams.new()
archParams.FilterType = Enum.RaycastFilterType.Include
archParams.RespectCanCollide = true

local overlapParams = OverlapParams.new()
overlapParams.FilterType = Enum.RaycastFilterType.Include
overlapParams.RespectCanCollide = false

function Placement.init(random, propsFolder)
	rng = random
	local include = { map }
	local exitDoor = workspace:FindFirstChild("Exit Door")
	if exitDoor then
		table.insert(include, exitDoor)
	end
	archParams.FilterDescendantsInstances = include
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

function Placement.randomXZ()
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
					local floorAhead = Placement.floorAt(wallBase.X + n.X * (depth + 2), wallBase.Z + n.Z * (depth + 2))
					if not blocked and floorAhead then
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
