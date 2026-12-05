--!strict
-- Horror pacing: quiet -> unease -> threat -> recovery, three atmospheric events and one entity (the Waiter).
-- Uses its own encounter random stream, so tuning events never changes layout.
local Players = game:GetService("Players")
local PathfindingService = game:GetService("PathfindingService")
local RS = game:GetService("ReplicatedStorage")
local FR = RS:WaitForChild("FreeRun")
local Config = require(FR.Config)
local Hash = require(FR.Hash)
local Maze = require(FR.Maze)

local Director = {}

local ctx: any = nil
local rng = Random.new(1)
local phase, phaseEnd, lastEvent, lastEntity = "quiet", 0, -999, -999
type Motion = { pos: Vector3, still: number, moving: number, speed: number }
local motion: { [Player]: Motion } = {}

function Director.init(c: any) ctx = c end

local despawnMimicRef: () -> () = function() end -- set once the Mimic code below is defined

function Director.reset(seed: number)
	rng = Random.new(Hash.streamSeed(seed, 4, 0, 0)) -- encounter stream
	phase, phaseEnd = "quiet", os.clock() + rng:NextNumber(Config.QUIET_MIN, Config.QUIET_MAX)
	lastEvent, lastEntity = os.clock(), os.clock() - Config.ENTITY_COOLDOWN / 2
	table.clear(motion)
	Director.despawn("reset")
	despawnMimicRef()
end

local function players(): { { p: Player, pos: Vector3, m: Motion } }
	local out = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local pos = ctx.charPos(p)
		if pos and motion[p] then table.insert(out, { p = p, pos = pos, m = motion[p] }) end
	end
	return out
end

local function event(kind: string, pos: Vector3, dur: number, extra: { [string]: any }?)
	local msg: { [string]: any } = { type = "event", kind = kind, pos = pos, dur = dur }
	if extra then for k, v in pairs(extra) do msg[k] = v end end
	ctx.broadcast(msg)
	lastEvent = os.clock()
end

-- Event 3: a sealed dead-end room near a player opens (persisted in run state; the chunk is rebuilt).
local function shutterReveal(pos: Vector3): boolean
	local seed = ctx.run.seed
	local pcx, pcz = Maze.chunkAt(pos.X, pos.Z)
	for r = 0, 1 do
		for cx = pcx - r, pcx + r do
			for cz = pcz - r, pcz + r do
				local key = Maze.key(cx, cz)
				local c = Maze.chunk(seed, cx, cz)
				if c.sealed and not ctx.run.revealed[key] and ctx.active[key] then
					ctx.run.revealed[key] = true
					ctx.rebuild(key)
					event("shutter", Maze.roomCenter(c, c.sealed) + Vector3.new(0, 5, 0), 3)
					return true
				end
			end
		end
	end
	return false
end

local function hasLOS(from: Vector3, to: Vector3, ignore: { Instance }): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(from, to - from, params)
	return hit == nil
end

-- Walkable cell centre in loaded chunks minD-maxD studs from pos. hidden: prefer no line of sight (stalkers); else prefer one (apparitions).
-- Returns the spot and whether that preference was met.
local function spawnSpot(pos: Vector3, ignore: { Instance }, minD: number, maxD: number, hidden: boolean): (Vector3?, boolean)
	local seed = ctx.run.seed
	local pcx, pcz = Maze.chunkAt(pos.X, pos.Z)
	local best, bestScore = nil, -math.huge
	for cx = pcx - 1, pcx + 1 do
		for cz = pcz - 1, pcz + 1 do
			if not ctx.active[Maze.key(cx, cz)] then continue end
			local c = Maze.chunk(seed, cx, cz)
			for i = 0, Maze.N - 1, 2 do
				for j = 0, Maze.N - 1, 2 do
					local r = c.rooms[c.cell[Maze.idx(i, j)]]
					if r.void or r.h < 11 or r.id == c.sealed then continue end
					local cc = Maze.cellCenter(cx, cz, i, j)
					local dist = (cc - pos).Magnitude
					if dist < minD or dist > maxD then continue end
					local seen = hasLOS(cc + Vector3.new(0, 6, 0), pos + Vector3.new(0, 2, 0), ignore)
					local score = rng:NextNumber() + (if seen ~= hidden then 2 else 0)
					if score > bestScore then best, bestScore = cc, score end
				end
			end
		end
	end
	return best, bestScore >= 2
end

local spawnMimic: (Vector3, number) -> boolean
local mimicActive: () -> boolean

-- Level 0 style outage. Long ones cover more of the floor and nearly always let a Mimic out.
local function blackout(pos: Vector3, long: boolean)
	local dur = if long then rng:NextNumber(24, 36) else rng:NextNumber(10, 16)
	event("blackout", pos, dur, { radius = if long then 150 else 90 })
	if not mimicActive() and rng:NextNumber() < (if long then .9 else .45) then
		task.delay(2.5, function() spawnMimic(pos, dur - 2.5) end)
	end
end

-- The Observer: a distant figure down a sightline. Client-only, harmless, gone when approached.
local function observer(p: Player, pos: Vector3): boolean
	local spot, seen = spawnSpot(pos, { p.Character :: Instance }, 50, 110, false)
	if not spot or not seen then return false end
	event("observer", spot, 18, { look = (pos - spot) * Vector3.new(1, 0, 1) })
	return true
end

local function minorEvent()
	local list = players()
	if #list == 0 then return end
	local pick = list[rng:NextInteger(1, #list)]
	if ctx.nearStation(pick.pos, Config.STATION_SAFE_RADIUS) then return end
	-- Event 1 needs a room that has fallen silent; event 2 needs a group that just stopped.
	if rng:NextNumber() < .22 then
		blackout(pick.pos, rng:NextNumber() < .25)
	elseif rng:NextNumber() < .2 and observer(pick.p, pick.pos) then
		-- done
	elseif pick.m.still > 4 and rng:NextNumber() < .6 then
		event("amber", pick.pos, rng:NextNumber(14, 22))
	elseif pick.m.still > 1.2 and pick.m.still < 4 and pick.m.moving > 5 then
		local look = pick.p.Character and pick.p.Character:GetPivot().LookVector or Vector3.xAxis
		local dir = Vector3.new(look.X, 0, look.Z).Unit
		event("steps", pick.pos - dir * 22, 3.2, { dir = dir })
	elseif rng:NextNumber() < .5 and shutterReveal(pick.pos) then
		-- done
	else
		event("flicker", pick.pos, 2.5)
	end
end

---------------------------------------------------------------- entities: the Waiter and Mimics
type Entity = { model: Model, hum: Humanoid, root: BasePart, target: Player, goal: Vector3, unseen: number, born: number,
	nextPath: number, waypoints: { PathWaypoint }, wi: number, nextTap: number, safeTime: number, life: number }
local entity: Entity? = nil -- the Waiter
local mimic: Entity? = nil

-- Body plans (studs, relative to the HumanoidRootPart). A Blender model named Entity<kind> in FreeRunPropKit replaces the parts when present.
local BODIES = {
	Waiter = { hip = 4, body = Vector3.new(1.3, 8.8, .7), bodyY = .4, head = 1.2, headY = 5.3, color = Color3.fromRGB(8, 8, 8), headColor = Color3.fromRGB(6, 6, 6) },
	Mimic = { hip = 2, body = Vector3.new(1.7, 4.4, .9), bodyY = -.8, head = 1.15, headY = 2.05, color = Color3.fromRGB(52, 56, 50), headColor = Color3.fromRGB(150, 128, 108) },
}

local function weld(root: BasePart, part: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0, w.Part1 = root, part
	w.Parent = root
end

local function makeFigure(kind: string, pos: Vector3, speed: number): (Model, Humanoid, BasePart)
	local b = BODIES[kind]
	local m = Instance.new("Model")
	m.Name = if kind == "Waiter" then "TheWaiter" else kind
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2, 2, 1)
	root.Transparency, root.CanCollide = 1, false
	root.CFrame = CFrame.new(pos + Vector3.new(0, b.hip + 1, 0))
	root.Parent = m
	local propKit = game:GetService("ServerStorage"):FindFirstChild("FreeRunPropKit")
	local kit = propKit and propKit:FindFirstChild("Entity" .. kind, true)
	local head: BasePart
	if kit and kit:IsA("Model") then
		local k = kit:Clone()
		k:PivotTo(root.CFrame * CFrame.new(0, -(b.hip + 1), 0)) -- kit pivot: between the feet
		for _, d in ipairs(k:GetDescendants()) do
			if d:IsA("BasePart") then d.Anchored, d.CanCollide, d.Massless = false, false, true; weld(root, d) end
		end
		for _, c in ipairs(k:GetChildren()) do c.Parent = m end -- flat, so Shirt/Pants find the limbs like on a player
		head = (m:FindFirstChild("Head", true) :: BasePart?) or root
	else
		local body = Instance.new("Part")
		body.Name = "Body"
		body.Size = b.body
		body.Color, body.Material, body.CanCollide = b.color, Enum.Material.SmoothPlastic, false
		body.CFrame = root.CFrame * CFrame.new(0, b.bodyY, 0)
		body.Parent = m
		head = Instance.new("Part")
		head.Name = "Head"
		head.Shape = Enum.PartType.Ball
		head.Size = Vector3.one * b.head
		head.Color, head.CanCollide = b.headColor, false
		head.CFrame = root.CFrame * CFrame.new(0, b.headY, -.1)
		head.Parent = m
		weld(root, body)
		weld(root, head)
	end
	local hum = Instance.new("Humanoid")
	hum.HipHeight = if m:FindFirstChild("Left Leg") then b.hip - 2 else b.hip -- R6 adds its 2-stud legs itself
	hum.RequiresNeck = false -- suit limbs are welded, not jointed to a root
	hum.RigType = Enum.HumanoidRigType.R6
	hum.WalkSpeed = speed
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.Parent = m
	m.PrimaryPart = root
	m:SetAttribute("Head", head.Name)
	return m, hum, root
end

local function newEntity(m: Model, hum: Humanoid, root: BasePart, target: Player, goal: Vector3, life: number): Entity
	return { model = m, hum = hum, root = root, target = target, goal = goal, unseen = 0, born = os.clock(),
		nextPath = 0, waypoints = {}, wi = 1, nextTap = os.clock() + 8, safeTime = 0, life = life }
end

-- Repath every .7 s towards e.goal and walk the waypoints.
local function followPath(e: Entity, now: number)
	local pos = e.root.Position
	if now >= e.nextPath then
		e.nextPath = now + .7
		local path = PathfindingService:CreatePath({ AgentRadius = 2, AgentHeight = 10, AgentCanJump = false, WaypointSpacing = 6 })
		local ok = pcall(function() path:ComputeAsync(pos, e.goal) end)
		if ok and path.Status == Enum.PathStatus.Success then
			e.waypoints = path:GetWaypoints()
			e.wi = math.min(2, #e.waypoints)
		else
			e.waypoints = {}
			e.hum:MoveTo(e.goal) -- straight line fallback inside open rooms
		end
	end
	local wp = e.waypoints[e.wi]
	if wp then
		if (Vector3.new(wp.Position.X, pos.Y, wp.Position.Z) - pos).Magnitude < 3 then e.wi += 1; wp = e.waypoints[e.wi] end
		if wp then e.hum:MoveTo(wp.Position) end
	end
end

function Director.despawn(reason: string)
	local e = entity
	if not e then return end
	entity = nil
	lastEntity = os.clock()
	if reason == "lost" then event("taps", e.root.Position, 1) end
	e.model:Destroy()
	phase, phaseEnd = "recovery", os.clock() + 30
end

local function despawnMimic()
	local e = mimic
	if not e then return end
	mimic = nil
	e.model:Destroy()
end
despawnMimicRef = despawnMimic

local function spawnWaiter(): boolean
	local list = players()
	if #list == 0 then return false end
	local pick = list[rng:NextInteger(1, #list)]
	if ctx.nearStation(pick.pos, Config.STATION_SAFE_RADIUS * 1.5) then return false end
	local best = spawnSpot(pick.pos, { pick.p.Character :: Instance }, 70, 170, true)
	if not best then return false end
	local m, hum, root = makeFigure("Waiter", best, Config.ENTITY_SPEED)
	m.Parent = ctx.worldRoot
	root:SetNetworkOwner(nil)
	entity = newEntity(m, hum, root, pick.p, pick.pos, 75)
	-- telegraph: two dry taps where it stands, and the nearby lights stutter
	event("taps", best + Vector3.new(0, 5, 0), 1)
	event("flicker", best, 3)
	return true
end

-- Mimic (Site-0 canon): wears a crewmate's name, freezes while anyone looks at it, rushes when close. Only out during a blackout.
mimicActive = function() return mimic ~= nil end
spawnMimic = function(pos: Vector3, life: number): boolean
	if mimic or entity then return false end
	local list = players()
	if #list == 0 then return false end
	local nearest = list[1]
	for _, it in ipairs(list) do if (it.pos - pos).Magnitude < (nearest.pos - pos).Magnitude then nearest = it end end
	if ctx.nearStation(nearest.pos, Config.STATION_SAFE_RADIUS * 1.5) then return false end
	local spot = spawnSpot(nearest.pos, { nearest.p.Character :: Instance }, 35, 75, true)
	if not spot then return false end
	local m, hum, root = makeFigure("Mimic", spot, 0)
	local wearer = list[rng:NextInteger(1, #list)].p
	local tag = Instance.new("BillboardGui") -- the borrowed name, drawn like a crew tag
	tag.Size, tag.StudsOffset, tag.MaxDistance, tag.LightInfluence = UDim2.fromOffset(160, 22), Vector3.new(0, 4.2, 0), 40, 0
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency, t.Size, t.Font, t.TextSize = 1, UDim2.fromScale(1, 1), Enum.Font.GothamMedium, 14
	t.TextColor3, t.TextStrokeTransparency, t.Text = Color3.fromRGB(220, 220, 210), .6, wearer.DisplayName
	t.Parent = tag
	tag.Parent = root
	local lamp = Instance.new("PointLight") -- a headlamp, like any crewmate's
	lamp.Color, lamp.Brightness, lamp.Range, lamp.Shadows = Color3.fromRGB(255, 214, 160), .8, 10, false
	lamp.Parent = m:FindFirstChild(m:GetAttribute("Head") :: string, true) or root
	m.Parent = ctx.worldRoot
	root:SetNetworkOwner(nil)
	mimic = newEntity(m, hum, root, nearest.p, nearest.pos, life)
	event("whisper", spot + Vector3.new(0, 4, 0), 1, { name = wearer.DisplayName })
	return true
end

-- Someone is looking at pos: within 140 studs, inside ~45 degrees of where they face, clear line of sight.
local function watched(pos: Vector3, ignoreModel: Model): boolean
	for _, p in ipairs(Players:GetPlayers()) do
		local c = p.Character
		local hrp = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not (c and hrp) then continue end
		local eye = hrp.Position + Vector3.new(0, 1.5, 0)
		local to = pos - eye
		if to.Magnitude < 140 and hrp.CFrame.LookVector:Dot(to.Unit) > .7 and hasLOS(eye, pos, { ignoreModel, c }) then return true end
	end
	return false
end

local function caught(p: Player, e: Entity)
	local isMimic = e == mimic
	ctx.tell(p, { type = "caught" })
	ctx.addLog("caught", p.DisplayName .. " was taken back",
		(if isMimic then "It was wearing a crewmate's name." else "The Waiter reached them.") .. " Returned to " .. (ctx.run.rally and ctx.run.rally.label or "the start") .. ".", p.Name)
	if isMimic then despawnMimic() else Director.despawn("caught") end
	task.delay(1.2, function()
		local r = ctx.run.rally
		if r and p.Parent then ctx.place(p, r.pos) end
	end)
end

-- Any player in reach is caught (never inside a station).
local function reach(e: Entity): boolean
	local pos = e.root.Position
	for _, p in ipairs(Players:GetPlayers()) do
		local pp = ctx.charPos(p)
		if pp and (pp - pos).Magnitude < 4.2 and not ctx.nearStation(pp, Config.STATION_SAFE_RADIUS) then caught(p, e); return true end
	end
	return false
end

local function mimicStep(now: number)
	local e = mimic
	if not e then return end
	if now - e.born > e.life then return despawnMimic() end -- power is back: it is just gone
	if reach(e) then return end
	local pos = e.root.Position
	local best, bd = nil, math.huge
	for _, p in ipairs(Players:GetPlayers()) do
		local pp = ctx.charPos(p)
		if pp and not ctx.nearStation(pp, Config.STATION_SAFE_RADIUS) and (pp - pos).Magnitude < bd then best, bd = pp, (pp - pos).Magnitude end
	end
	if not best then return despawnMimic() end
	e.goal = best
	if watched(pos + Vector3.new(0, 3, 0), e.model) then
		e.hum.WalkSpeed = 0 -- frozen mid-step
		e.hum:MoveTo(pos)
		return
	end
	e.hum.WalkSpeed = if bd < 28 then 26 else 12 -- rushes when close: faster than a sprint
	followPath(e, now)
end

function Director.entityStep(_dt: number)
	local now = os.clock()
	mimicStep(now)
	local e = entity
	if not e then return end
	local tp = ctx.charPos(e.target)
	if not tp or not e.target.Parent then return Director.despawn("lost") end
	local pos = e.root.Position
	if reach(e) then return end
	if ctx.nearStation(tp, Config.STATION_SAFE_RADIUS) then
		e.safeTime += _dt
		e.hum:MoveTo(pos)
		if e.safeTime > 4 then return Director.despawn("lost") end
		return
	end
	local m = motion[e.target]
	local sees = (tp - pos).Magnitude < 140 and hasLOS(pos + Vector3.new(0, 5, 0), tp + Vector3.new(0, 1.5, 0), { e.model, e.target.Character :: Instance })
	local hearing = if m and m.speed > 16 then 100 elseif m and m.speed > 2 then 45 else 0
	if sees or (tp - pos).Magnitude < hearing then
		e.goal = tp
		e.unseen = 0
	else
		e.unseen += _dt
	end
	-- loses interest once the crew breaks line of sight and pauses
	if e.unseen > Config.ENTITY_LOSE_INTEREST and m and m.speed < 1 then return Director.despawn("lost") end
	if now - e.born > e.life then return Director.despawn("lost") end
	if now >= e.nextTap then
		e.nextTap = now + rng:NextNumber(7, 11)
		event("taps", pos + Vector3.new(0, 5, 0), 1)
	end
	followPath(e, now)
end

---------------------------------------------------------------- pacing
function Director.step(dt: number)
	if not ctx then return end
	for _, p in ipairs(Players:GetPlayers()) do
		local pos = ctx.charPos(p)
		if not pos then continue end
		local m = motion[p] or { pos = pos, still = 0, moving = 0, speed = 0 }
		local flat = Vector3.new(pos.X - m.pos.X, 0, pos.Z - m.pos.Z).Magnitude
		m.speed = flat / dt
		if m.speed < 1 then m.still += dt else
			if m.still > 0 then m.moving = 0 end
			m.still = 0
			m.moving += dt
		end
		m.pos = pos
		motion[p] = m
	end
	for p in pairs(motion) do if not p.Parent then motion[p] = nil end end
	local now = os.clock()
	if phase == "quiet" then
		if now > phaseEnd then phase, phaseEnd = "unease", now + rng:NextNumber(40, 70) end
	elseif phase == "unease" then
		if now - lastEvent > Config.EVENT_COOLDOWN and rng:NextNumber() < .35 then minorEvent() end
		if now > phaseEnd then
			if now - lastEntity > Config.ENTITY_COOLDOWN and not entity and spawnWaiter() then
				phase, phaseEnd = "threat", now + 80
			else
				phase, phaseEnd = "recovery", now + 25
			end
		end
	elseif phase == "threat" then
		if not entity then phase, phaseEnd = "recovery", now + 30 end
	elseif phase == "recovery" then
		if now > phaseEnd then phase, phaseEnd = "quiet", now + rng:NextNumber(Config.QUIET_MIN, Config.QUIET_MAX) end
	end
	workspace:SetAttribute("FreeRunPhase", phase)
end

-- Studio hook: force an event or the entity.
function Director.force(kind: string): any
	local list = players()
	if kind == "waiter" then lastEntity = -999; return spawnWaiter() end
	if kind == "despawn" then Director.despawn("lost"); return true end
	if #list == 0 then return "no players with motion yet" end
	local pos = list[1].pos
	if kind == "shutter" then return shutterReveal(pos) end
	if kind == "blackout" then blackout(pos, false); return true end
	if kind == "longblackout" then blackout(pos, true); return true end
	if kind == "mimic" then return spawnMimic(pos, 30) end
	if kind == "observer" then return observer(list[1].p, pos) end
	if kind == "steps" then event("steps", pos - Vector3.xAxis * 22, 3.2, { dir = Vector3.xAxis }); return true end
	event(kind, pos, 15)
	return true
end

function Director.state() return { phase = phase, entity = entity ~= nil, mimic = mimic ~= nil } end

return Director
