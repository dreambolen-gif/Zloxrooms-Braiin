-- Level 0 shifts (server): after a blackout the building isn't quite where you left it.
--
-- Everything here happens while the lights are out, and only where nobody can see it:
--   * Props: chairs and boxes turn in place (furniture that collides never moves, so it can't
--     narrow a hallway); loose clutter creeps a few studs and may leave a pale mark on the carpet.
--   * Almond water: a bottle nobody is near can turn up somewhere else.
--   * The chair: one chair with a red coat over its back. It turns up a little closer to someone
--     each time, facing them. It never touches anything and never hurts anyone.
--   * Where someone was caught, a knocked-over chair and a stain can be there after a later blackout.
--   * Notes, phones, empty locker banks and workstation carts can turn up on another wall, as long
--     as nobody found the note, the phone isn't ringing, and nobody is in the lockers.
--   * The maze: 60 wall modules (MazeGates) across the level's corridors. A share of them are up
--     at any time, growing over a run, and every blackout changes a few.
--   * Short free-standing walls also appear around each player, only while the fade has every
--     screen black and never within WALL_CLEARANCE of anyone, so the room you're in changes too.
--   * Player clearance, actor footprints and floor connectivity are checked before committing a
--     layout. During a chase there is no fade, so changes stay far away and out of sight.
-- A rewound tape puts the props back. The maze keeps whatever (always valid) layout it's in.
-- Level0Events.WorldShifted tells the monster to forget its route.
-- Testing: set ForceBlackout on ReplicatedStorage.Level0 during a playtest. The LastShift and
-- MazeLog attributes on ServerStorage.Level0Events say what the last shifts did.

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local level0 = ReplicatedStorage:WaitForChild("Level0")
local events = ServerStorage:WaitForChild("Level0Events")
local worldScript = script.Parent:WaitForChild("Level0World")
local Kit = require(worldScript:WaitForChild("PropKit"))
local Placement = require(worldScript:WaitForChild("Placement"))
local MazeGates = require(worldScript:WaitForChild("MazeGates"))
local ServiceRooms = require(worldScript:WaitForChild("ServiceRooms"))
local Lore = require(level0:WaitForChild("Lore"))

while not level0:GetAttribute("WorldBuilt") do
	level0:GetAttributeChangedSignal("WorldBuilt"):Wait()
end

local world = workspace:WaitForChild("Level0World")
local propsFolder = world:WaitForChild("Props")
local interactFolder = world:WaitForChild("Interactables")
local map = workspace:WaitForChild("Map")
local rng = Random.new((level0:GetAttribute("WorldSeed") or 0) + 101)

local SAFE_DISTANCE = 30 -- nothing changes this close to anyone

local MAX_MARKS = 14
local PROMPT_GAP = 9 -- nothing lands this close to something else you press a key on
local MONSTER_CLEARANCE = 10
local WALL_CLEARANCE = 14 -- while every screen is black the room can change, but never this close to anyone
local MAX_NEAR_WALLS = 6
local concealedUntil = 0 -- os.clock() until which the fade hides this blackout's changes
local nearWalls = {} -- the free-standing walls up right now
local wallEpoch = 0 -- bumps on a restart so an old undo can't bring walls back
local wallUpAt -- set once the maze exists
-- Each server rolls a layout: how much of the junction maze is already walled off at the start.
-- Every combination is still checked by the route test, so exits and rooms always stay reachable.
local LAYOUTS = { { "standard", 0.1, 0.5 }, { "shifted", 0.18, 0.3 }, { "labyrinth", 0.26, 0.2 } }
local layoutName, layoutShare = "standard", 0.1
do
	local roll = rng:NextNumber()
	for _, l in LAYOUTS do
		roll -= l[3]
		if roll <= 0 then layoutName, layoutShare = l[1], l[2]; break end
	end
	level0:SetAttribute("LayoutVariant", layoutName)
end
local MAZE_START_SHARE = layoutShare -- of the wall modules up when the server starts
local MAZE_SHARE_STEP = 0.05 -- a little more each blackout...
local MAZE_MAX_SHARE = math.max(0.28, layoutShare + 0.1) -- ...up to this

local MOVABLE = { Chair = true, PlainChair = true, Box = true, EmptyBottle = true, Bucket = true, Shoe = true, Backpack = true, Papers = true }
local FIXED_GROUPS = { Boxes = true, ChairTower = true, Barricade = true } -- stacks stay stacked

local function serverNow()
	return workspace:GetServerTimeNow()
end

local function livingPlayers()
	local out = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local head = character and character:FindFirstChild("Head")
		if humanoid and root and humanoid.Health > 0 then
			table.insert(out, { player = player, character = character, root = root, eye = (head or root).Position })
		end
	end
	return out
end

local sightParams = RaycastParams.new()
sightParams.FilterType = Enum.RaycastFilterType.Exclude
sightParams.RespectCanCollide = true

-- Could anyone see any of these points (or are they simply too close)?
local function seenByAnyone(points, living)
	local ignore = {}
	for _, l in living do
		table.insert(ignore, l.character)
	end
	sightParams.FilterDescendantsInstances = ignore
	local concealed = os.clock() < concealedUntil
	for _, l in living do
		for _, point in points do
			local offset = point - l.eye
			local dist = offset.Magnitude
			if dist < (if concealed then WALL_CLEARANCE else SAFE_DISTANCE) then
				return true
			end
			if dist > 0 and not concealed then
				local hit = workspace:Raycast(l.eye, offset, sightParams)
				if not hit or (hit.Position - point).Magnitude < 2.5 then
					return true
				end
			end
		end
	end
	local feeds = ServiceRooms.liveCameraFeeds()
	if feeds then
		for _, feed in feeds do
			if feed.mode == "LIVE" then
				for _, point in points do
					local ray = point - feed.eye
					local forward = feed.at - feed.eye
					if ray.Magnitude < 2 then return true end
					if forward.Unit:Dot(ray.Unit) > 0.4 then
						local hit = workspace:Raycast(feed.eye, ray, sightParams)
						if not hit or (hit.Position - point).Magnitude < 2.5 then return true end
					end
				end
			end
		end
	end
	return false
end

-- Everyone a wall must not land on, where they are this instant. wide = keep well away.
local function bodiesNow(living, wide)
	local out = {}
	for _, l in living do
		if l.root.Parent then
			table.insert(out, { p = l.root.Position, margin = if os.clock() < concealedUntil then WALL_CLEARANCE else SAFE_DISTANCE })
		end
	end
	for _, tag in { "ScrapMonster", "Mimic" } do
		for _, m in CollectionService:GetTagged(tag) do
			if m:IsA("Model") and m:IsDescendantOf(workspace) then
				table.insert(out, { p = m:GetPivot().Position, margin = if wide then SAFE_DISTANCE else MONSTER_CLEARANCE })
			end
		end
	end
	return out
end

local function clearOfBodies(center, size, bodies)
	for _, b in bodies do
		if math.abs(b.p.X - center.X) < size.X / 2 + b.margin and math.abs(b.p.Z - center.Z) < size.Z / 2 + b.margin then
			return false
		end
	end
	return true
end

-- The entire old and new footprints must be clear on the server, even off camera.
local function socketClear(position, width, depth, living)
	local footprint = Vector3.new(width, 0, depth)
	return clearOfBodies(position, footprint, bodiesNow(living, false)) and not (wallUpAt and wallUpAt(position, footprint))
end

local function chaseOn()
	for _, monster in CollectionService:GetTagged("ScrapMonster") do
		local mood = monster:GetAttribute("State")
		if mood == "Chase" or mood == "Spot" then
			return true
		end
	end
	return false
end

local function shuffled(list)
	local out = table.clone(list)
	for i = #out, 2, -1 do
		local j = rng:NextInteger(1, i)
		out[i], out[j] = out[j], out[i]
	end
	return out
end

----------------------------------------------------------------------
-- Props
----------------------------------------------------------------------

local overlapParams = OverlapParams.new()
overlapParams.FilterType = Enum.RaycastFilterType.Include
do
	local include = { map, propsFolder, interactFolder }
	for _, name in { "Exit Door", "ExitCandidates" } do
		local extra = workspace:FindFirstChild(name)
		if extra then
			table.insert(include, extra)
		end
	end
	overlapParams.FilterDescendantsInstances = include
end

local function footprintFree(model, box, size)
	local check = box + Vector3.new(0, 0.3, 0) -- lifted clear of the carpet
	local checkSize = Vector3.new(size.X, math.max(size.Y - 0.9, 0.2), size.Z)
	for _, part in workspace:GetPartBoundsInBox(check, checkSize, overlapParams) do
		if not part:IsDescendantOf(model) then
			return false
		end
	end
	return true
end

local props = {}
local function addProp(model)
	local pivot = model:GetPivot()
	local box, size = model:GetBoundingBox()
	local center = box.Position
	if center.Y - size.Y / 2 > 1.4 or model:FindFirstChildWhichIsA("ProximityPrompt", true) then
		return -- on a desk, on a shelf, or something you use
	end
	local collide = false
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.CanCollide then
			collide = true
			break
		end
	end
	local homeFloor = Placement.floorAt(center.X, center.Z)
	local sockets = {}
	for _ = 1, 8 do
		if #sockets >= 3 then
			break
		end
		local yaw = math.rad(rng:NextNumber(25, 165) * (if rng:NextNumber() < 0.5 then -1 else 1))
		local offset = Vector3.zero
		if not collide then
			local angle = rng:NextNumber(0, math.pi * 2)
			local r = rng:NextNumber(1.5, 4)
			offset = Vector3.new(math.cos(angle) * r, 0, math.sin(angle) * r)
		end
		local move = CFrame.new(center + offset) * CFrame.Angles(0, yaw, 0) * CFrame.new(-center)
		local ok = true
		if not collide then
			local floor = Placement.floorAt(center.X + offset.X, center.Z + offset.Z)
			ok = floor ~= nil and homeFloor ~= nil and math.abs(floor.Y - homeFloor.Y) < 0.25
		end
		if ok and footprintFree(model, move * box, size) then
			table.insert(sockets, { pivot = move * pivot, at = center + offset })
		end
	end
	if #sockets > 0 then
		table.insert(props, { model = model, home = pivot, center = center, size = size, collide = collide, sockets = sockets, current = 0 })
	end
end

do
	local count = 0
	for _, m in propsFolder:GetDescendants() do
		if m:IsA("Model") and MOVABLE[m.Name] and not FIXED_GROUPS[m.Parent.Name] then
			addProp(m)
			count += 1
			if count % 12 == 0 then
				task.wait()
			end
		end
	end
end

local marks = {}
local function leaveMark(at, size, squared)
	local floor = Placement.floorAt(at.X, at.Z)
	if not floor then
		return
	end
	local mark = Kit.part(world.Details, Vector3.new(math.max(size.X, 1), 0.02, math.max(size.Z, 1)), CFrame.new(floor + Vector3.new(0, 0.04, 0)) * (if squared then CFrame.identity else CFrame.Angles(0, rng:NextNumber(0, math.pi), 0)), Color3.fromRGB(176, 158, 104), Enum.Material.SmoothPlastic, { transparency = 0.74, shadow = false, name = "CarpetMark" })
	table.insert(marks, mark)
	if #marks > MAX_MARKS then
		table.remove(marks, 1):Destroy()
	end
end

local function shiftProps(count, living, bodies)
	local wanted = math.min(3 + count * 2, 12)
	local moved = 0
	for _, prop in shuffled(props) do
		if moved >= wanted then
			break
		end
		if prop.model.Parent then
			local index = rng:NextInteger(1, #prop.sockets)
			if index ~= prop.current then
				local socket = prop.sockets[index]
				local from = if prop.current == 0 then prop.center else prop.sockets[prop.current].at
				local free = clearOfBodies(socket.at, prop.size, bodies) and clearOfBodies(from, prop.size, bodies)
					and not wallUpAt(socket.at, prop.size)
					and not seenByAnyone({ from + Vector3.new(0, 1, 0), socket.at + Vector3.new(0, 1, 0) }, living)
				if free then
					prop.model:PivotTo(socket.pivot)
					prop.current = index
					moved += 1
					if not prop.collide and (from - socket.at).Magnitude > 1.2 and rng:NextNumber() < 0.45 then
						leaveMark(from, prop.size)
					end
				end
			end
		end
	end
	return moved
end

----------------------------------------------------------------------
-- Free spots along the walls (for the chair and for bottles)
----------------------------------------------------------------------

local wallSpots = {}
do
	for i = 1, 70 do
		local base = Placement.wallSpot({ width = 3, depth = 3, height = 5, front = 4, clear = 5, tries = 10 })
		if base then
			table.insert(wallSpots, base)
		end
		if i % 6 == 0 then
			task.wait()
		end
	end
end

local function shiftBottles(count, living)
	local items = workspace:FindFirstChild("Level0Items")
	if not items or #wallSpots == 0 then
		return 0
	end
	local bottles = {}
	for _, m in items:GetChildren() do
		if m.Name == "AlmondWater" and m:FindFirstChild("Body") then
			table.insert(bottles, m)
		end
	end
	local wanted = if count >= 3 then 2 else 1
	local moved = 0
	for _, bottle in shuffled(bottles) do
		if moved >= wanted then
			break
		end
		local body = bottle.Body
		if socketClear(body.Position,2,2,living) and not seenByAnyone({ body.Position }, living) then
			for _, spot in shuffled(wallSpots) do
				local target = spot.Position + spot.LookVector * 0.6
				local spaced = true
				for _, other in bottles do
					if other ~= bottle and other:FindFirstChild("Body") and (other.Body.Position - target).Magnitude < 60 then
						spaced = false
						break
					end
				end
				if spaced and socketClear(target,2,2,living) and not Placement.promptNear(target + Vector3.new(0, 1, 0), PROMPT_GAP, bottle) and not seenByAnyone({ target + Vector3.new(0, 1, 0) }, living) then
					bottle:PivotTo(bottle:GetPivot() + Vector3.new(target.X - body.Position.X, target.Y + 0.58 - body.Position.Y, target.Z - body.Position.Z))
					moved += 1
					break
				end
			end
		end
	end
	return moved
end

----------------------------------------------------------------------
-- The chair
----------------------------------------------------------------------

local theChair = nil
if #wallSpots > 0 then
	local base = wallSpots[rng:NextInteger(1, #wallSpots)]
	local model = Kit.chair(base, propsFolder, false)
	model.Name = "TheChair"
	Kit.part(model, Vector3.new(1.75, 1.7, 0.22), base * CFrame.new(0, 2.95, 1.05) * CFrame.Angles(math.rad(-8), 0, 0), Color3.fromRGB(116, 32, 28), Enum.Material.Fabric)
	Kit.part(model, Vector3.new(0.3, 1.15, 0.14), base * CFrame.new(-0.98, 2.65, 0.95), Color3.fromRGB(104, 28, 25), Enum.Material.Fabric)
	Kit.part(model, Vector3.new(0.3, 1.15, 0.14), base * CFrame.new(0.98, 2.65, 0.95), Color3.fromRGB(104, 28, 25), Enum.Material.Fabric)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanQuery = false
		end
	end
	theChair = { model = model, offset = base:ToObjectSpace(model:GetPivot()), at = base.Position }
end

local function moveTheChair(count, living)
	if not theChair then
		return false
	end
	local candidates = {}
	for _, l in living do
		if l.root.Position.Y < 100 then
			table.insert(candidates, l)
		end
	end
	if #candidates == 0 or not socketClear(theChair.at,4,4,living) or seenByAnyone({ theChair.at + Vector3.new(0, 2, 0) }, living) then
		return false
	end
	local target = candidates[rng:NextInteger(1, #candidates)].root.Position
	local wanted = math.max(38, 170 - count * 28)
	local ranked = {}
	for _, spot in wallSpots do
		local d = (Vector3.new(spot.X, 0, spot.Z) - Vector3.new(target.X, 0, target.Z)).Magnitude
		if d >= SAFE_DISTANCE + 4 and (spot.Position - theChair.at).Magnitude > 8 then
			table.insert(ranked, { spot = spot, score = math.abs(d - wanted) })
		end
	end
	table.sort(ranked, function(a, b)
		return a.score < b.score
	end)
	for i = 1, math.min(#ranked, 12) do
		local spot = ranked[i].spot
		if socketClear(spot.Position,4,4,living) and not seenByAnyone({ spot.Position + Vector3.new(0, 2, 0) }, living) then
			local facing = CFrame.lookAt(spot.Position, Vector3.new(target.X, spot.Y, target.Z))
			theChair.model:PivotTo(facing * theChair.offset)
			theChair.at = spot.Position
			return true
		end
	end
	return false
end

----------------------------------------------------------------------
-- Things that turn up somewhere else: notes, phones, lockers, carts
----------------------------------------------------------------------
-- Moved only while nobody is near or looking, and only when nothing depends on where they are.
-- Each keeps its identity and its prompt; a rewound tape puts them all back.

local spotTaken, spotOf, homes = {}, {}, {} -- [wall spot] = item, [item] = wall spot, [item] = pivot

local function takeSpot(item, index)
	if spotOf[item] then
		spotTaken[spotOf[item]] = nil
	end
	spotOf[item] = index
	spotTaken[index] = item
end

local function freeSpot(living, awayFrom, minDistance, moving)
	local order = table.create(#wallSpots)
	for i = 1, #wallSpots do
		order[i] = i
	end
	for _, index in shuffled(order) do
		local spot = wallSpots[index]
		if not spotTaken[index] and socketClear(spot.Position,5,5,living) and socketClear(awayFrom,5,5,living) and (spot.Position - awayFrom).Magnitude >= minDistance
			and Placement.boxClear(spot * CFrame.new(0, 2.2, 0), Vector3.new(3, 3.4, 3))
			and not Placement.promptNear(spot.Position + Vector3.new(0, 1.5, 0), PROMPT_GAP, moving)
			and not seenByAnyone({ spot.Position + Vector3.new(0, 2, 0) }, living) then
			return index, spot
		end
	end
	return nil
end

local function nobodyFound(id)
	for _, player in Players:GetPlayers() do
		local ok, has = pcall(function()
			return events.HasFound:Invoke(player, id)
		end)
		if not ok or has then
			return false
		end
	end
	return true
end

local function shiftNotes(count, living)
	local wanted = if count >= 3 then 2 else 1
	local moved = 0
	for _, model in shuffled(CollectionService:GetTagged("Level0Collectible")) do
		if moved >= wanted then
			break
		end
		local id = model:GetAttribute("EntryId")
		-- the brass key stays where it is: it's the only way into Room 0
		if id and id ~= "o4" and model:IsDescendantOf(interactFolder) and model:GetPivot().Y < 100 and nobodyFound(id) then
			local from = model:GetPivot().Position
			if not seenByAnyone({ from + Vector3.new(0, 0.5, 0) }, living) then
				local index, spot = freeSpot(living, from, 40, model)
				if spot then
					homes[model] = homes[model] or model:GetPivot()
					model:PivotTo(spot * CFrame.new(0, 0.06, -0.4))
					takeSpot(model, index)
					if from.Y < 1.4 then
						leaveMark(from, Vector3.new(1.5, 0, 1.8))
					end
					moved += 1
				end
			end
		end
	end
	return moved
end

-- keeps the model's height, for things that stand on the floor
local function moveOnFloor(model, target)
	local y = model:GetPivot().Y
	model:PivotTo(target + Vector3.new(0, y - target.Y, 0))
end

local function shiftPhones(count, living)
	local ctx = Placement.world
	if count < 2 or not ctx then
		return 0
	end
	for _, phone in shuffled(ctx.phones) do
		if not phone.ringing and phone.prompt then
			local from = phone.base.Position
			if not seenByAnyone({ from + Vector3.new(0, 0.6, 0) }, living) then
				local index, spot = freeSpot(living, from, 60, phone.model)
				if spot then
					homes[phone.model] = homes[phone.model] or phone.model:GetPivot()
					moveOnFloor(phone.model, spot * CFrame.new(0, 0, 0.2) * CFrame.Angles(0, math.rad(rng:NextNumber(-30, 30)), 0))
					phone.sector = Lore.sector(phone.base.Position)
					takeSpot(phone.model, index)
					leaveMark(from, Vector3.new(1.4, 0, 1.6))
					return 1
				end
			end
		end
	end
	return 0
end

-- Both sockets already support the same monitor and keyboard. Keep their file IDs and prompts.
local function shiftTerminals(count, living, bodies)
	if count < 3 then return 0 end
	local choices = {}
	for _, terminal in CollectionService:GetTagged("Level0Terminal") do
		if terminal:GetAttribute("OptionalShift") and terminal:IsDescendantOf(workspace) then
			local pivot, size = terminal:GetBoundingBox()
			local width = math.max(size.X, size.Z)
			if clearOfBodies(pivot.Position, Vector3.new(width, size.Y, width), bodies)
				and not seenByAnyone({ pivot.Position }, living) then table.insert(choices, terminal) end
		end
	end
	local candidates = shuffled(choices)
	local first = candidates[1]
	if not first then return 0 end
	local a = first:GetPivot()
	for index = 2, #candidates do
		local second = candidates[index]
		local b = second:GetPivot()
		if (a.Position-b.Position).Magnitude >= 40 then
			homes[first] = homes[first] or a
			homes[second] = homes[second] or b
			first:PivotTo(b)
			second:PivotTo(a)
			return 2
		end
	end
	return 0
end

local function bankOccupied(bank)
	for _, record in bank.records do
		if record.model:GetAttribute("Occupant") then
			return true
		end
	end
	return false
end

local function moveBank(bank, base)
	local move = base * bank.base:Inverse()
	bank.model:PivotTo(move * bank.model:GetPivot())
	for _, record in bank.records do
		record.hide = move * record.hide
		record.front = move * record.front
	end
	bank.base = base
end

local function shiftLockers(count, living)
	local ctx = Placement.world
	if count < 2 or not ctx then
		return 0
	end
	for _, bank in shuffled(ctx.lockerBanks) do
		if not bankOccupied(bank) and socketClear(bank.base.Position,#bank.records*3+1,#bank.records*3+1,living) and not seenByAnyone({ bank.base.Position + Vector3.new(0, 3, 0) }, living) then
			local n = #bank.records
			local base = Placement.wallSpot({ width = n * 3 + 0.6, depth = 2.8, height = 8, front = 9, clear = 10, tries = 14 })
			if base and socketClear(base.Position,n*3+1,n*3+1,living) and (base.Position - bank.base.Position).Magnitude > 30 and not Placement.promptNear(base.Position + Vector3.new(0, 3, 0), PROMPT_GAP + n * 1.5, bank.model) and not seenByAnyone({ base.Position + Vector3.new(0, 3, 0) }, living) and not bankOccupied(bank) then
				leaveMark(bank.base.Position, Vector3.new(n * 3, 0, 2.6))
				moveBank(bank, base)
				Placement.reserve(base.Position, 12)
				return 1
			end
		end
	end
	return 0
end

local function shiftCarts(count, living)
	local ctx = Placement.world
	if count < 2 or not ctx then
		return 0
	end
	for _, cart in shuffled(ctx.carts) do
		local from = cart.model:GetPivot().Position
		if not seenByAnyone({ from + Vector3.new(0, 2, 0) }, living) then
			local index, spot = freeSpot(living, from, 60, cart.model)
			if spot then
				homes[cart.model] = homes[cart.model] or cart.model:GetPivot()
				moveOnFloor(cart.model, spot)
				takeSpot(cart.model, index)
				leaveMark(from, Vector3.new(3.4, 0, 2.6))
				return 1
			end
		end
	end
	return 0
end

local function restoreMoved()
	for model, pivot in homes do
		if model.Parent then
			model:PivotTo(pivot)
		end
	end
	table.clear(homes)
	table.clear(spotOf)
	table.clear(spotTaken)
	local ctx = Placement.world
	if ctx then
		for _, phone in ctx.phones do
			if phone.base.Parent then
				phone.sector = Lore.sector(phone.base.Position)
			end
		end
		for _, bank in ctx.lockerBanks do
			if bank.base ~= bank.home and not bankOccupied(bank) then
				moveBank(bank, bank.home)
			end
		end
	end
end

----------------------------------------------------------------------
-- The maze
----------------------------------------------------------------------

local function gate(x, z, axis, width)
	local center = Vector3.new(x, 13.2, z)
	local size = if axis == "Z" then Vector3.new(1.2, 26.2, width + 0.5) else Vector3.new(width + 0.5, 26.2, 1.2)
	return { center = center, cframe = CFrame.new(center), size = size, axis = axis, width = width }
end

local gates = {}
do
	Placement.mapMonsterFloor() -- how far the monster can really go, measured once
	for _, def in MazeGates do
		local g = gate(def[1], def[2], def[3], def[4])
		g.id, g.closed, g.changedAt = #gates + 1, false, -99
		g.blocks = Placement.panelBlocks(g.center, g.size)
		if g.blocks then -- no floor map, no walls: the level stays as built
			table.insert(gates, g)
		end
	end
end

local gatesFolder = Instance.new("Folder")
gatesFolder.Name = "Junctions"
gatesFolder.Parent = world

local mapParams = RaycastParams.new()
mapParams.FilterType = Enum.RaycastFilterType.Include
mapParams.FilterDescendantsInstances = { map }
mapParams.RespectCanCollide = true

local furnitureParams = OverlapParams.new()
furnitureParams.FilterType = Enum.RaycastFilterType.Include
do
	local include = { propsFolder, interactFolder }
	for _, name in {"Exit Door", "ExitCandidates"} do
		local exits = workspace:FindFirstChild(name)
		if exits then table.insert(include, exits) end
	end
	local items = workspace:FindFirstChild("Level0Items")
	if items then
		table.insert(include, items)
	end
	furnitureParams.FilterDescendantsInstances = include
end
furnitureParams.RespectCanCollide = false -- a note on the floor counts too

local mapOverlap = OverlapParams.new()
mapOverlap.FilterType = Enum.RaycastFilterType.Include
mapOverlap.FilterDescendantsInstances = { map }
mapOverlap.RespectCanCollide = false

local function footprintsTouch(a, b, gap)
	return math.abs(a.center.X - b.center.X) < (a.size.X + b.size.X) / 2 + gap
		and math.abs(a.center.Z - b.center.Z) < (a.size.Z + b.size.Z) / 2 + gap
end

-- Is a wall standing on this footprint right now? Nothing that moves may land inside one.
wallUpAt = function(center, size)
	local box = { center = center, size = size }
	for _, g in gates do
		if g.closed and footprintsTouch(g, box, 1) then
			return true
		end
	end
	for _, w in nearWalls do
		if footprintsTouch(w, box, 1) then
			return true
		end
	end
	return false
end



local function buildPanel(g)
	local along = if g.axis == "Z" then Vector3.zAxis else Vector3.xAxis
	local p = Instance.new("Part")
	p.Name = "JunctionWall"
	p.Anchored = true
	p.CanCollide = true
	p.CanTouch = false
	p.CanQuery = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = g.size
	p.CFrame = g.cframe
	p.Color = Kit.Colors.wall
	p.Material = Enum.Material.Plastic
	-- copy the look of the nearest real wall
	local from = Vector3.new(g.center.X, 4.5, g.center.Z)
	local across = Vector3.new(along.Z, 0, along.X)
	local hit = nil
	for _, dir in { along, -along, across, -across } do
		local found = workspace:Raycast(from, dir * (g.width / 2 + 44), mapParams)
		if found and found.Instance.Size.Y > 10 then
			hit = found
			break
		end
	end
	local source = nil
	if hit then
		p.Color = hit.Instance.Color
		p.Material = hit.Instance.Material
		p.MaterialVariant = hit.Instance.MaterialVariant
		source = hit.Instance:FindFirstChildOfClass("Texture")
	end
	if source then
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right } do
			local t = source:Clone()
			t.Face = face
			t.Parent = p
		end
	else
		Kit.wallpaper(p)
	end
	return p
end

local function setClosed(g, closed)
	if closed and not g.panel then
		g.panel = buildPanel(g)
	end
	if g.panel then
		g.panel.Parent = if closed then gatesFolder else nil
	end
	g.closed = closed
end

local function countClosed()
	local n = 0
	for _, g in gates do
		if g.closed then
			n += 1
		end
	end
	return n
end

-- every wall currently up, plus one more
local function closedBlocks(extra)
	local list = {}
	for _, g in gates do
		if g.closed then
			table.insert(list, g.blocks)
		end
	end
	if extra then
		table.insert(list, extra.blocks)
	end
	return list
end

-- Veto occupied footprints and potential sightlines from every living player.
local function gateBusy(g, bodies, comingDown, watchers)
	if not clearOfBodies(g.center, g.size, bodies) then return true end
	if not comingDown and #workspace:GetPartBoundsInBox(g.cframe, g.size, furnitureParams) > 0 then return true end
	if not comingDown and os.clock() >= concealedUntil then -- no fade: the free walls are staying up
		for _, w in nearWalls do
			if footprintsTouch(w, g, 1) then return true end
		end
	end
	local side = if g.axis == "Z" then Vector3.zAxis else Vector3.xAxis
	local points = {}
	for _, y in { 2, 6, 13, 23 } do
		local middle = Vector3.new(g.center.X, y, g.center.Z)
		for i = 0, math.ceil(g.width / 6) do
			table.insert(points, middle + side * (g.width * i / math.ceil(g.width / 6) - g.width / 2))
		end
	end
	return seenByAnyone(points, watchers)
end

local routePath = PathfindingService:CreatePath({ AgentRadius = 2, AgentHeight = 5.5, AgentCanJump = false, WaypointSpacing = 12 })

local function requiredPlaces()
	local places = {}
	local ctx = Placement.world
	local function approach(key, portal)
		if portal and portal.front then places[key] = portal.front.Position end
	end
	if ctx then
		approach("maintenance",ctx.maintenance and ctx.maintenance.portal)
		approach("room0",ctx.room0 and ctx.room0.portal)
		if ctx.breakerInLevel then places.breaker=ctx.breakerInLevel end
	end
	-- A real code source stays accessible before the breaker. The global floor test still
	-- covers every other walkable cell and every authored player and monster connection.
	if level0:GetAttribute("ExitState")=="SEALED" then
		local memo=interactFolder:FindFirstChild("CodeMemo")
		local sheet=memo and memo:FindFirstChildWhichIsA("BasePart")
		if sheet then
			local p=sheet.Position+sheet.CFrame.LookVector*4
			places.memo=Vector3.new(p.X,3.6,p.Z)
		end
	end
	for _, model in CollectionService:GetTagged("Level0Collectible") do
		if model:GetAttribute("EntryId")=="o4" then
			local p=model:GetPivot().Position
			if p.Y<100 then places.key=Vector3.new(p.X,3.6,p.Z) end
			break
		end
	end
	for _, model in CollectionService:GetTagged("Level0Exit") do
		local pv = model:GetPivot()
		places["exit"..tostring(model:GetAttribute("ExitId"))] = Vector3.new(pv.X,3.6,pv.Z) + pv.LookVector*9
	end
	return places
end

local function routeSnapshot(living, deadline)
	local results = {}
	local places = requiredPlaces()
	for _, l in living do
		if l.root.Position.Y < 100 then
			for key, place in places do
				if os.clock() > deadline then return nil end
				local ok = pcall(function()
					routePath:ComputeAsync(l.root.Position, place)
				end)
				if not ok then return nil end
				results[l.player.UserId.."/"..key] = routePath.Status == Enum.PathStatus.Success
			end
		end
	end
	return results
end

local function routesIntact(before, living, deadline)
	local after = routeSnapshot(living, deadline)
	if not after then return false end
	for key, reachable in before do
		if reachable and after[key] ~= true then return false end
	end
	return true
end

local function groan(position)
	local template = level0.Sounds:FindFirstChild("Rumble")
	if not template then
		return
	end
	local carrier = Instance.new("Part")
	carrier.Name = "Groan"
	carrier.Anchored = true
	carrier.CanCollide = false
	carrier.CanQuery = false
	carrier.CanTouch = false
	carrier.Transparency = 1
	carrier.Size = Vector3.one
	carrier.Position = position
	carrier.Parent = gatesFolder
	local s = template:Clone()
	s.Looped = false
	s.Volume = 0.9
	s.PlaybackSpeed = 0.62
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = 30
	s.RollOffMaxDistance = 320
	s.Parent = carrier
	s:Play()
	Debris:AddItem(carrier, 9)
end

-- A short history for bug reports: which walls changed on which blackout.
local mazeLog = {}
local function logMaze(line)
	table.insert(mazeLog, line)
	if #mazeLog > 8 then
		table.remove(mazeLog, 1)
	end
	events:SetAttribute("MazeLog", table.concat(mazeLog, " | "))
end

-- The layout a plan would leave, for the floor check.
local function plannedBlocks(plan, extra)
	local list = {}
	for _, g in gates do
		local up = g.closed
		if plan.opens[g] then
			up = false
		elseif plan.closes[g] then
			up = true
		end
		if up then
			table.insert(list, g.blocks)
		end
	end
	for _, w in plan.walls do
		table.insert(list, w.blocks)
	end
	if plan.keepOld then
		for _, w in nearWalls do
			table.insert(list, w.blocks)
		end
	end
	if extra then
		table.insert(list, extra.blocks)
	end
	return list
end


-- Decides this blackout's layout. Nothing moves here.
local function planGates(plan, count, living, chase)
	local bodies = bodiesNow(living, chase)
	local watchers = living
	for _, g in gates do
		if count - g.changedAt >= 2 and not gateBusy(g, bodies, g.closed, watchers) then
			plan.eligible += 1
		end
	end
	local target = math.round(#gates * math.min(MAZE_START_SHARE + count * MAZE_SHARE_STEP, MAZE_MAX_SHARE))
	local budget = math.round(plan.eligible * math.min(0.10 + count * 0.035, 0.27))
	if budget == 0 then return end
	local opened, shut = 0, 0

	local standing = {}
	for _, g in gates do
		if g.closed and count - g.changedAt >= 2 then
			table.insert(standing, g)
		end
	end
	table.sort(standing, function(a, b)
		return a.changedAt < b.changedAt
	end)
	-- below the target, take fewer down so the share can grow
	local comingDown = if countClosed() < target then math.max(1, budget // 3) else math.max(1, budget // 2)
	for _, g in standing do
		if opened >= comingDown then
			break
		end
		if gateBusy(g, bodies, true, watchers) then
			plan.refused += 1
		else
			plan.opens[g] = true
			opened += 1
			table.insert(plan.log, "-" .. g.id)
		end
	end

	local stillUp = countClosed() - opened
	local wantedUp = math.clamp(target - stillUp, math.min(opened, budget - opened), budget - opened)
	for _, g in shuffled(gates) do
		if shut >= wantedUp then
			break
		end
		if not g.closed and count - g.changedAt >= 2 then
			if gateBusy(g, bodies, false, watchers) then
				plan.refused += 1
			elseif Placement.stillConnected(plannedBlocks(plan, g)) then
				plan.closes[g] = true
				shut += 1
				table.insert(plan.log, "+" .. g.id)
			else
				plan.refused += 1
			end
			task.wait()
		end
	end
end

-- A short wall somewhere around one player: ahead of them if `facing` is given, so they notice.
local function planNearWall(root, facing, bodies, plan)
	for _ = 1, 26 do
		local angle = rng:NextNumber(0, math.pi * 2)
		local distance = rng:NextNumber(18, 46)
		local axis = if rng:NextNumber() < 0.5 then "X" else "Z"
		if facing then
			angle = math.atan2(facing.Z, facing.X) + math.rad(rng:NextNumber(-24, 24))
			distance = rng:NextNumber(20, 38)
			if rng:NextNumber() < 0.75 then
				axis = if math.abs(facing.X) > math.abs(facing.Z) then "Z" else "X"
			end
		end
		local x, z = root.X + math.cos(angle) * distance, root.Z + math.sin(angle) * distance
		if Placement.walkable(x, z) then
			local along = if axis == "X" then Vector3.xAxis else Vector3.zAxis
			local from = Vector3.new(x, 4.5, z)
			local hitA = workspace:Raycast(from, along * 44, mapParams)
			local hitB = workspace:Raycast(from, -along * 44, mapParams)
			local a, b = if hitA then hitA.Distance else 44, if hitB then hitB.Distance else 44
			local length = rng:NextNumber(12, 26)
			local first, last = -length / 2, length / 2 -- standing free, in a big enough room
			if (hitA or hitB) and not (facing and math.min(a, b) > 27) then
				if facing then
					length = math.max(length, math.min(a, b) + 5) -- long enough to reach into view
				end
				length = math.min(length, a + b - 11)
				if hitA and (not hitB or a <= b) then
					first, last = a - length, a + 0.5
				else
					first, last = -b - 0.5, -b + length
				end
			end
			if length >= 8 then
				local span = last - first
				local center = Vector3.new(x, 13.2, z) + along * ((first + last) / 2)
				local size = if axis == "X" then Vector3.new(span, 26.2, 1.2) else Vector3.new(1.2, 26.2, span)
				local inner = if axis == "X" then Vector3.new(span - 1.8, 22, 1) else Vector3.new(1, 22, span - 1.8)
				local box = { center = center, size = size }
				local clear = clearOfBodies(center, size, bodies) and not Placement.nearFixedPlace(center, span / 2 + 2)
				if clear then
					for _, w in plan.walls do
						if footprintsTouch(w, box, 8) then
							clear = false
							break
						end
					end
				end
				if clear then
					for _, g in gates do
						if ((g.closed and not plan.opens[g]) or plan.closes[g]) and footprintsTouch(g, box, 4) then
							clear = false
							break
						end
					end
				end
				if clear then
					for s = -span / 2, span / 2, 6 do
						if Placement.promptNear(Vector3.new(center.X, 3, center.Z) + along * s, 8) then
							clear = false
							break
						end
					end
				end
				if clear then
					local cf = CFrame.new(center)
					if #workspace:GetPartBoundsInBox(cf, size, furnitureParams) == 0 and #workspace:GetPartBoundsInBox(cf, inner, mapOverlap) == 0 then
						local wall = { center = center, cframe = cf, size = size, axis = axis, width = span }
						wall.blocks = Placement.panelBlocks(center, size)
						if wall.blocks and Placement.stillConnected(plannedBlocks(plan, wall)) then
							return wall
						end
					end
				end
			end
		end
	end
	return nil
end

local function planMaze(count, living, chase)
	local plan = { opens = {}, closes = {}, walls = {}, keepOld = chase, log = {}, refused = 0, eligible = 0 }
	if #gates == 0 then
		return plan
	end
	planGates(plan, count, living, chase)
	if chase then -- no fade to hide behind
		return plan
	end
	local bodies = bodiesNow(living, false)
	local stopAt = os.clock() + 1.1
	for _, l in living do
		if l.root.Position.Y < 100 then
			for n = 1, rng:NextInteger(2, 3) do
				if #plan.walls >= MAX_NEAR_WALLS or os.clock() > stopAt then
					break
				end
				local facing = if n == 1 then l.root.CFrame.LookVector else nil
				local wall = planNearWall(l.root.Position, facing, bodies, plan)
				if wall then
					table.insert(plan.walls, wall)
				end
				task.wait()
			end
		end
	end
	return plan
end

-- Everything changes in one frame, while every screen is black. Positions are checked again here
-- because people kept moving while the plan was made.
local function applyPlan(plan, living, count)
	local bodies = bodiesNow(living, false)
	local undo = { gates = {}, walls = {}, epoch = wallEpoch }
	for g in plan.opens do
		if gateBusy(g, bodies, true, living) then
			plan.refused += 1
			return undo
		end
	end
	for g in plan.opens do
		undo.gates[g] = true
		setClosed(g, false)
		g.changedAt = count
		leaveMark(g.center, g.size, true)
	end
	if not plan.keepOld then
		undo.oldWalls = nearWalls
		nearWalls = {}
		for _, w in undo.oldWalls do
			if w.panel then
				w.panel.Parent = nil
				leaveMark(w.center, w.size, true)
			end
		end
	end
	for g in plan.closes do
		if not gateBusy(g, bodies, false, living) then
			undo.gates[g] = false
			setClosed(g, true)
			g.changedAt = count
		else
			plan.refused += 1
		end
	end
	for _, w in plan.walls do
		if clearOfBodies(w.center, w.size, bodies) then
			w.panel = buildPanel(w)
			w.panel.Name = "ShiftWall"
			w.panel.Parent = gatesFolder
			table.insert(nearWalls, w)
			table.insert(undo.walls, w)
		else
			plan.refused += 1
		end
	end
	return undo
end

local function undoPlan(undo, living)
	local bodies = bodiesNow(living, false)

	for g, was in undo.gates do
		setClosed(g, was and not gateBusy(g, bodies, false, living))
	end
	if undo.epoch ~= wallEpoch then
		return -- the level restarted; those walls are already gone
	end
	for _, w in undo.walls do
		if w.panel then
			w.panel:Destroy()
			w.panel = nil
		end
		local at = table.find(nearWalls, w)
		if at then
			table.remove(nearWalls, at)
		end
	end
	if undo.oldWalls then
		for _, w in undo.oldWalls do
			if w.panel and clearOfBodies(w.center, w.size, bodies) then
				w.panel.Parent = gatesFolder
				table.insert(nearWalls, w)
			elseif w.panel then
				w.panel:Destroy()
				w.panel = nil
			end
		end
		undo.oldWalls = nil
	end
end

-- After the cut: walk the required routes again, keep the change or put it all back.
local function settlePlan(plan, undo, before, living, count, deadline)
	local opened, shut = 0, 0
	for _, was in undo.gates do
		if was then
			opened += 1
		else
			shut += 1
		end
	end
	local near = #undo.walls
	local removed = if undo.oldWalls then #undo.oldWalls else 0
	events:SetAttribute("ShiftEligible", plan.eligible)
	events:SetAttribute("ShiftChanged", opened + shut + near)
	if opened + shut + near + removed == 0 then
		logMaze(("B%d none (%d/%d up)"):format(count, countClosed(), #gates))
		return 0, 0, 0, plan.refused
	end
	task.wait(0.7) -- let the navigation catch up
	if not routesIntact(before, living, deadline) then
		level0:SetAttribute("ShiftCut", serverNow() + 0.08)
		task.wait(1.2) -- fully faded out first
		undoPlan(undo, livingPlayers())
		events:SetAttribute("ShiftChanged", 0)
		level0:SetAttribute("ShiftClear", serverNow())
		warn("[Level0Shifts] A maze change cut off a required place and was undone")
		logMaze(("B%d undone (%s)"):format(count, table.concat(plan.log, " ")))
		return 0, 0, 0, plan.refused + opened + shut + near
	end

	if undo.oldWalls then
		for _, w in undo.oldWalls do
			if w.panel then
				w.panel:Destroy()
				w.panel = nil
			end
		end
		undo.oldWalls = nil
	end

	-- a rumble only from far off: close to you, the change stays silent
	local groans = 0
	local farFrom = {}
	for _, l in living do
		table.insert(farFrom, { p = l.root.Position, margin = 60 })
	end
	for g in undo.gates do
		if groans < 2 and clearOfBodies(g.center, g.size, farFrom) then
			groan(g.center)
			groans += 1
		end
	end
	if events:FindFirstChild("WorldShifted") then
		events.WorldShifted:Fire()
	end
	logMaze(("B%d %s +%d near (%d/%d up)"):format(count, if #plan.log > 0 then table.concat(plan.log, " ") else "none", near, countClosed(), #gates))
	return opened, shut, near, plan.refused
end

-- the opening layout: a wall only goes up if nobody is anywhere near it
do
	local wanted = math.round(#gates * MAZE_START_SHARE)
	local bodies = bodiesNow(livingPlayers(), true)
	for _, g in shuffled(gates) do
		if countClosed() >= wanted then
			break
		end
		if not gateBusy(g, bodies, false, livingPlayers()) and Placement.stillConnected(closedBlocks(g)) then
			setClosed(g, true)
			g.changedAt = 0
		end
	end
	logMaze(("start %d/%d up"):format(countClosed(), #gates))
end

----------------------------------------------------------------------
-- Nobody ends up outside the level
----------------------------------------------------------------------
-- A safety net: a living player who is ever inside a wall, under the floor, or somewhere with no
-- way back to the playable floor gets moved to the nearest open spot on it.

local strayParams = OverlapParams.new()
strayParams.FilterType = Enum.RaycastFilterType.Include
strayParams.RespectCanCollide = true
do
	local include = { map, gatesFolder }
	for _, name in { "Exit Door", "ExitCandidates" } do
		local extra = workspace:FindFirstChild(name)
		if extra then
			table.insert(include, extra)
		end
	end
	strayParams.FilterDescendantsInstances = include
end

local strayPath = PathfindingService:CreatePath({ AgentRadius = 1.2, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 12 })

local function isStray(p)
	if p.Y < -8 then
		return true -- fell through the floor
	end
	if p.Y < 8 and Placement.insideWall(p.X, p.Z, strayParams) then
		return true
	end
	if p.Y > 6.5 or Placement.walkable(p.X, p.Z) then
		return false -- on the floor, or up on something
	end
	-- off the floor map: only a problem if there's no way back to it (a tight gap is fine)
	local floor = Placement.nearestFloor(p, strayParams)
	if not floor then
		return false
	end
	local ok = pcall(function()
		strayPath:ComputeAsync(p, floor)
	end)
	return ok and strayPath.Status == Enum.PathStatus.NoPath
end

local strays = {}
Players.PlayerRemoving:Connect(function(player)
	strays[player] = nil
end)
task.spawn(function()
	while true do
		task.wait(1.25)
		local exitState = level0:GetAttribute("ExitState")
		if exitState ~= "OPENING" and exitState ~= "OPEN" then -- the finale has its own doorway
			for _, l in livingPlayers() do
				local p = l.root.Position
				if p.Y < 100 and not l.root.Anchored and not l.character:GetAttribute("Hidden") and isStray(p) then
					strays[l.player] = (strays[l.player] or 0) + 1
					if strays[l.player] >= 2 then
						strays[l.player] = nil
						local spot = Placement.nearestFloor(p, strayParams)
						if spot then
							l.character:PivotTo(CFrame.new(spot))
							events:SetAttribute("LastRescue", ("%.0f,%.0f to %.0f,%.0f"):format(p.X, p.Z, spot.X, spot.Z))
						end
					end
				else
					strays[l.player] = nil
				end
			end
		end
	end
end)

----------------------------------------------------------------------
-- Running it
----------------------------------------------------------------------

local run = 0
local blackouts = 0

-- Where someone was caught, the next blackout may leave a fallen chair and a stain.
local caughtAt = {}
local scenes = {}
events.PlayerDied.Event:Connect(function(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root.Position.Y < 100 and #caughtAt < 6 then
		table.insert(caughtAt, root.Position)
	end
end)

local function stageScene(living)
	if #scenes >= 3 then
		return false
	end
	for i, at in caughtAt do
		local floor = Placement.floorAt(at.X, at.Z)
		if floor and not wallUpAt(floor, Vector3.new(4, 0, 4)) and Placement.boxClear(CFrame.new(floor + Vector3.new(0, 2.2, 0)), Vector3.new(4, 3, 4)) and not seenByAnyone({ floor + Vector3.new(0, 2, 0) }, living) then
			table.remove(caughtAt, i)
			local cf = CFrame.new(floor) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
			local scene = Kit.model("Remembered", world.Details)
			Kit.chair(cf, scene, true)
			Kit.stain(cf * CFrame.new(rng:NextNumber(-1.5, 1.5), 0.03, rng:NextNumber(-1.5, 1.5)), scene, rng, false)
			table.insert(scenes, scene)
			return true
		end
	end
	return false
end

local function shift(count, start, deadline, thisRun)
	local living = livingPlayers()
	if #living == 0 then
		return
	end
	local state = level0:GetAttribute("ExitState")
	local mazeMoves = state ~= "OPENING" and state ~= "OPEN" -- never while the release motor is running
	local chase = chaseOn()
	concealedUntil = if chase then 0 else deadline -- the fade covers what's decided from here on
	local before, plan = nil, nil
	if mazeMoves then
		before = routeSnapshot(living, deadline)
		if before then plan = planMaze(count, living, chase) end
	end

	-- The picture eases down to black just after the tubes die. Everything below moves while it's
	-- fully black, and clients hold the black until ShiftClear says the room has finished changing.
	if run ~= thisRun or os.clock() + 1.4 >= deadline then
		concealedUntil = 0
		events:SetAttribute("LastShift", ("blackout %d: skipped; insufficient time for a concealed commit"):format(count))
		events:SetAttribute("ShiftChanged", 0)
		return
	end
	local fade = math.max(serverNow() + 0.12, start + 1.3)
	if not chase then
		level0:SetAttribute("ShiftCut", fade)
	end
	task.wait(math.max(0, fade + 1.05 - serverNow()))
	if run ~= thisRun then
		concealedUntil = 0
		return
	end
	living = livingPlayers()
	local undo = plan and applyPlan(plan, living, count)
	local movedProps = shiftProps(count, living, bodiesNow(living, false))
	local movedBottles = shiftBottles(count, living)
	local chairMoved = moveTheChair(count, living)
	local staged = stageScene(living)
	local notes, phones, lockers, carts = shiftNotes(count, living), shiftPhones(count, living), shiftLockers(count, living), shiftCarts(count, living)
	local terminals = shiftTerminals(count, living, bodiesNow(living, false))
	events:SetAttribute("ShiftTerminals", terminals)
	local rooms = ServiceRooms.onBlackout(count, living, seenByAnyone)
	level0:SetAttribute("ShiftClear", serverNow())
	concealedUntil = 0
	local opened, shut, near, refused = 0, 0, 0, 0
	if undo then
		opened, shut, near, refused = settlePlan(plan, undo, before, living, count, deadline)
	end
	events:SetAttribute("LastShift", ("blackout %d: props %d, bottles %d, chair %s, scene %s, notes %d, phones %d, lockers %d, carts %d, rooms %d, walls -%d +%d, near you %d, refused %d, %d/%d up"):format(count, movedProps, movedBottles, tostring(chairMoved), tostring(staged), notes, phones, lockers, carts, rooms, opened, shut, near, refused, countClosed(), #gates))
end

level0:GetAttributeChangedSignal("BlackoutStart"):Connect(function()
	local start, length = level0:GetAttribute("BlackoutStart"), level0:GetAttribute("BlackoutLength")
	if typeof(start) ~= "number" or typeof(length) ~= "number" then
		return
	end
	blackouts += 1
	local thisRun, count = run, blackouts
	task.delay(math.max(0, start + 0.05 - serverNow()), function() -- plans first, moves at the cut
		if run == thisRun then
			local left = start + length - 1 - serverNow()
			if left > 0 then
				shift(count, start, os.clock() + left, thisRun)
			end
		end
	end)
end)

events.LevelRestart.Event:Connect(function()
	run += 1
	blackouts = 0
	concealedUntil = 0
	wallEpoch += 1
	for _, w in nearWalls do
		if w.panel then
			w.panel:Destroy()
			w.panel = nil
		end
	end
	table.clear(nearWalls)
	for _, g in gates do
		g.changedAt = -99
	end

	restoreMoved()
	for _, prop in props do
		if prop.current ~= 0 and prop.model.Parent then
			prop.model:PivotTo(prop.home)
			prop.current = 0
		end
	end
	for _, mark in marks do
		mark:Destroy()
	end
	table.clear(marks)
	for _, scene in scenes do
		scene:Destroy()
	end
	table.clear(scenes)
	table.clear(caughtAt)
end)

-- A new server starts with a different connected set of junction walls.
local function seedStartingRoutes()
	local layoutRng = Random.new((level0:GetAttribute("WorldSeed") or 1) + 293771)
	local order = table.clone(gates)
	for i = #order, 2, -1 do
		local j = layoutRng:NextInteger(1, i)
		order[i], order[j] = order[j], order[i]
	end
	local limit = math.min(8, math.max(2, math.floor(#order * .19)))
	local selected = {}
	for _, gateInfo in order do
		if #selected >= limit then break end
		local bodies = bodiesNow(livingPlayers(), false)
		if clearOfBodies(gateInfo.center, gateInfo.size, bodies)
			and #workspace:GetPartBoundsInBox(gateInfo.cframe, gateInfo.size, furnitureParams) == 0
			and Placement.stillConnected(closedBlocks(gateInfo)) then
			setClosed(gateInfo, true)
			table.insert(selected, gateInfo.id)
		end
		task.wait()
	end
	table.sort(selected)
	level0:SetAttribute("StartingJunctions", table.concat(selected,","))
end
seedStartingRoutes()

do
	local cells, monsterCells = Placement.floorSizes()
	events:SetAttribute("ShiftReady", ("%d props, %d wall spots, chair %s, %d wall modules (%d up), floor %d cells, monster %d"):format(#props, #wallSpots, tostring(theChair ~= nil), #gates, countClosed(), cells, monsterCells))
end
