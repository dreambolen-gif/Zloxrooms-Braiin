-- Level 0 world (server)
--
-- Runs once when the server starts and makes this server's Level 0 different from the last
-- one, while staying identical for everyone playing in it (it's all built on the server from one
-- random seed, published as ReplicatedStorage.Level0's "WorldSeed" attribute):
--   Dressing      wallpaper / lighting zones, dead and faulty tubes, ceiling and carpet damage,
--                 water streaks, writing on the walls, sector stencils, pillars
--   Anomalies     rare rooms behind doors that shouldn't be there, and the maintenance room
--   Vignettes     abandoned offices, a camp, chairs facing the wall, lockers, clocks, phones...
--   Interactables terminals, collectibles, hiding in lockers, ringing phones
-- Everything goes in workspace.Level0World. The original map (workspace.Map) is only re-tinted,
-- never moved or removed, so collisions, pathfinding and the exit route stay as they were.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local level0 = ReplicatedStorage:WaitForChild("Level0")
local Lore = require(level0:WaitForChild("Lore"))
local Placement = require(script:WaitForChild("Placement"))
local Dressing = require(script:WaitForChild("Dressing"))
local Vignettes = require(script:WaitForChild("Vignettes"))
local Interactables = require(script:WaitForChild("Interactables"))
local RouteSurvey = require(script:WaitForChild("RouteSurvey"))
local anomaliesModule = script:FindFirstChild("Anomalies")
local Anomalies = anomaliesModule and require(anomaliesModule)

local seed = level0:GetAttribute("ForceWorldSeed") or Random.new():NextInteger(1, 2 ^ 30)
level0:SetAttribute("WorldSeed", seed)
local rng = Random.new(seed)

local root = Instance.new("Folder")
root.Name = "Level0World"
local function folder(name)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = root
	return f
end
local props = folder("Props")
local details = folder("Details")
local interact = folder("Interactables")
local annex = folder("Annex")
root.Parent = workspace

Placement.init(rng, props)

local ctx = {
	rng = rng,
	seed = seed,
	noiseSeed = (seed % 997) / 7 + 0.37,
	root = root,
	props = props,
	details = details,
	interact = interact,
	annex = annex,
	terminals = {},
	spots = {},
	lockers = {},
	phones = {},
	clockSpots = {},
	sectors = {},
	reservedEntries = {},
	vars = {},
	lockerBanks = {},
	carts = {},
}
Placement.world = ctx -- Level0Shifts moves some of this during blackouts

local exitDoor = workspace:FindFirstChild("Next Level Teleporter")
-- the maintenance keypad code; a rewound tape asks for a new one (Anomalies)
function ctx.newCode()
	return string.format("%d%d%d%d", rng:NextInteger(1, 9), rng:NextInteger(0, 9), rng:NextInteger(0, 9), rng:NextInteger(0, 9))
end
ctx.vars.CODE = ctx.newCode()
ctx.vars.XSECTOR = Lore.sector(if exitDoor then exitDoor.Position else Vector3.new(164, 0, 297))

local started = os.clock()
local stats = {}
local function step(name, fn)
	local ok, a, b = pcall(fn)
	if not ok then
		warn("[Level0World] " .. name .. " failed: " .. tostring(a))
	else
		stats[name] = if b ~= nil then tostring(a) .. "/" .. tostring(b) else a
	end
	task.wait()
end

-- first, so everything below only lands on floor a player can walk to
step("walkable", function()
	return Placement.mapWalkable()
end)
step("walls", function()
	return Dressing.walls(ctx)
end)
step("lights", function()
	return Dressing.lights(ctx)
end)
level0:SetAttribute("WorldReady", true) -- clients index the lights after this

if Anomalies then
	step("anomalies", function()
		return Anomalies.run(ctx)
	end)
end
step("vignettes", function()
	local placed = Vignettes.run(ctx)
	return placed.offices + placed.camps + placed.lockers + placed.clocks + placed.phones + placed.flavour
end)
step("ceiling", function()
	return Dressing.ceiling(ctx)
end)
step("floor", function()
	return Dressing.floor(ctx)
end)
step("walldetails", function()
	local c = Dressing.details(ctx)
	return c.streaks + c.peels + c.writing + c.stencils + c.pillars
end)

-- hints on the terminals point at real places in this server
ctx.vars.CAMPSECTOR = ctx.sectors.CAMPSECTOR or Lore.sector(Vector3.new(rng:NextNumber(0, 1200), 0, rng:NextNumber(-300, 900)))
ctx.vars.MSECTOR = ctx.sectors.MSECTOR or "??"
ctx.vars.RSECTOR = ctx.sectors.RSECTOR or Lore.sector(Vector3.new(rng:NextNumber(0, 1200), 0, rng:NextNumber(-300, 900)))
level0:SetAttribute("MaintenanceSector", ctx.vars.MSECTOR)

step("terminals", function()
	return Interactables.terminals(ctx)
end)
step("route surveys", function()
	return RouteSurvey.cabinets(ctx)
end)
step("collectibles", function()
	return Interactables.collectibles(ctx)
end)
step("roomitems", function()
	if ctx.placeInRooms then
		ctx.placeInRooms(Interactables)
	end
	return true
end)
step("lockers", function()
	return Interactables.lockers(ctx)
end)
step("phones", function()
	return Interactables.phones(ctx)
end)

-- The maintenance code has to be findable before the keypad is open: a terminal out in the
-- level, the phone recording, and at least one paper memo taped to a wall.
step("memos", function()
	return Interactables.codeMemos(ctx, if (ctx.codeSources or 0) == 0 then 3 else 1)
end)
if ctx.maintenance and (ctx.codeSources or 0) == 0 then
	-- nowhere to learn the code in this world: an unlocked door beats an unwinnable level
	warn("[Level0World] No code source could be placed; the maintenance door starts unlocked")
	ctx.keypadBypass = true
	ctx.maintenance.unlock()
end

-- The run can't be finished without the main breaker, so someone has to be able to walk to it.
-- If there is none, or no route, the exits start powered instead (Level0Director reads AutoPower).
local breakerAt = if ctx.maintenance then ctx.maintenance.portal.front.Position else ctx.breakerInLevel
if ctx.noBreaker or not breakerAt then
	level0:SetAttribute("AutoPower", true)
else
	task.spawn(function()
		local path = game:GetService("PathfindingService"):CreatePath({ AgentRadius = 2, AgentHeight = 5.5, AgentCanJump = false })
		-- patient on purpose: a false alarm here skips the whole breaker objective
		for _ = 1, 8 do
			for _, spawnPoint in workspace:GetChildren() do
				if spawnPoint:IsA("SpawnLocation") and spawnPoint.Enabled then
					local ok = pcall(function()
						path:ComputeAsync(spawnPoint.Position + Vector3.new(0, 3, 0), breakerAt)
					end)
					if ok and path.Status == Enum.PathStatus.Success then
						level0:SetAttribute("BreakerReachable", true)
						return
					end
				end
			end
			task.wait(4)
		end
		warn("[Level0World] No walking route to the main breaker; the exits start powered so the level can be finished")
		level0:SetAttribute("AutoPower", true)
	end)
end

local parts = 0
for _, d in root:GetDescendants() do
	if d:IsA("BasePart") then
		parts += 1
	end
end
local summary = {}
for k, v in stats do
	table.insert(summary, k .. "=" .. tostring(v))
end
table.sort(summary)
print(string.format("[Level0World] seed %d built in %.1fs (%d parts): %s", seed, os.clock() - started, parts, table.concat(summary, " ")))
level0:SetAttribute("WorldBuilt", true)
