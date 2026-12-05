-- Scrap Monster AI (server)
--
-- A hunter that has to FIND you. It never knows where anyone is. It patrols the halls and only
-- learns where you are by:
--   * seeing you: a field-of-view cone plus line of sight (walls block it). Awareness builds up
--     over a moment (faster the closer you are and the faster you move); a half-noticed glimpse
--     makes it stop and turn toward you, a full one starts the chase.
--   * hearing you: sprinting is loud and gets louder the longer you keep it up, walking is quiet,
--     standing still is silent, walls muffle sound, and it only ever gets a rough idea of where a
--     sound came from. Other scripts can make noise too (see below).
--
--   Patrol -> Suspicious (stops, turns toward a glimpse or a sound) -> Investigate (goes to look)
--   -> Spot (it's sure: stops and screams; that pause is your head start) -> Chase (runs you down
--   while it can see you; out of sight it only heads for where you were going) -> after
--   LoseSightTime (3 s) unseen: Lost (it realises you're gone) -> Search (sweeps nearby rooms in
--   several directions, around corners, pausing to listen) -> Return -> Patrol
--
-- A sprinting player outruns the chase; a walking one doesn't. Break line of sight, then move
-- quietly, and it loses you. It kills the instant its body touches you. When nobody has crossed
-- its path for a while it slips through the dark to somewhere nearer the group (never to anyone's
-- exact position); when the lights go out it creeps closer and listens harder. After a kill it
-- backs away from the respawn point so the respawned player gets a head start.
--
-- Every model tagged "ScrapMonster" is driven by this script, so duplicating the monster adds
-- another hunter. Tuning: ReplicatedStorage.ScrapMonster.Config (or attributes on a monster).
-- Poses, footsteps, the jumpscare and the death camera run on each client (ScrapMonsterClient).
--
-- Server hooks (ServerStorage.Level0Events):
--   Noise:Fire(position, radius, player?)   something made a sound the monster may hear
--   Escaped (fired here)                     (player, chaseSeconds) when a chase is lost
--   LevelRestart (listened to)               send every monster home and back to patrolling

local CollectionService = game:GetService("CollectionService")
local PathfindingService = game:GetService("PathfindingService")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")

local shared = ReplicatedStorage:WaitForChild("ScrapMonster")
local Config = require(shared:WaitForChild("Config"))
local jumpscareRemote = shared:WaitForChild("Remotes"):WaitForChild("Jumpscare")
local level0 = ReplicatedStorage:WaitForChild("Level0", 5)
local events = ServerStorage:WaitForChild("Level0Events", 5)
local noiseEvent = events and events:FindFirstChild("Noise")
local escapedEvent = events and events:FindFirstChild("Escaped")
local restartEvent = events and events:FindFirstChild("LevelRestart")

local TAG = "ScrapMonster"
local MONSTER_GROUP = "ScrapMonster"
local PLAYER_GROUP = "ScrapMonsterPlayers"
local SPRINT_THRESHOLD = 17 -- studs/s: players walk at 12 and sprint at 24

Players.RespawnTime = Config.RespawnTime

-- The monster passes through players physically; kills are a contact check instead, so it
-- never shoves people around or stands on their heads.
for _, name in { MONSTER_GROUP, PLAYER_GROUP } do
	if not PhysicsService:IsCollisionGroupRegistered(name) then
		PhysicsService:RegisterCollisionGroup(name)
	end
end
PhysicsService:CollisionGroupSetCollidable(MONSTER_GROUP, PLAYER_GROUP, false)
PhysicsService:CollisionGroupSetCollidable(MONSTER_GROUP, MONSTER_GROUP, false)

local monsters = {} -- [Model] = Monster
local spawnedAt = {} -- [Player] = os.clock() of their latest spawn

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------

local function flatDist(a, b)
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

-- The real Level 0 (rare rooms and other spaces are built far away from it).
local function inMainMap(p)
	return p.Y < 60 and p.Y > -60 and p.X > -100 and p.X < 1500 and p.Z > -500 and p.Z < 1150
end

----------------------------------------------------------------------
-- Players
----------------------------------------------------------------------

local function setPlayerGroup(inst)
	if inst:IsA("BasePart") then
		inst.CollisionGroup = PLAYER_GROUP
	end
end

local function onCharacter(player, character)
	spawnedAt[player] = os.clock()
	for _, d in character:GetDescendants() do
		setPlayerGroup(d)
	end
	character.DescendantAdded:Connect(setPlayerGroup)
	for _, monster in monsters do
		monster:onPlayerSpawned(character)
	end
end

local function onPlayer(player)
	player.CharacterAdded:Connect(function(character)
		onCharacter(player, character)
	end)
	if player.Character then
		onCharacter(player, player.Character)
	end
end

Players.PlayerAdded:Connect(onPlayer)
Players.PlayerRemoving:Connect(function(player)
	spawnedAt[player] = nil
	for _, monster in monsters do
		monster.awareness[player] = nil
		if monster.target and monster.target.player == player then
			monster.target = nil
		end
	end
end)

-- Everyone the monster could currently hunt.
local function livingVictims()
	local list = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character and character.Parent then
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			local root = character:FindFirstChild("HumanoidRootPart")
			if humanoid and root and humanoid.Health > 0 then
				table.insert(list, {
					player = player,
					character = character,
					humanoid = humanoid,
					root = root,
					head = character:FindFirstChild("Head"),
					hidden = character:GetAttribute("Hidden") == true,
					flashlight = character:GetAttribute("Flashlight") == true,
				})
			end
		end
	end
	return list
end

-- Line-of-sight checks ignore every monster, mimic and character, so a ray that hits nothing
-- means the two points can see each other. Non-collidable decorations don't block sight.
local sightParams = RaycastParams.new()
sightParams.FilterType = Enum.RaycastFilterType.Exclude
sightParams.RespectCanCollide = true

local clearanceParams = OverlapParams.new()
clearanceParams.FilterType = Enum.RaycastFilterType.Exclude
clearanceParams.RespectCanCollide = true

local lastFilterRefresh = 0
local function refreshFilters()
	local now = os.clock()
	if now - lastFilterRefresh < 0.5 then
		return
	end
	lastFilterRefresh = now
	local ignore = CollectionService:GetTagged(TAG)
	for _, mimic in CollectionService:GetTagged("Mimic") do
		table.insert(ignore, mimic)
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	sightParams.FilterDescendantsInstances = ignore
	clearanceParams.FilterDescendantsInstances = ignore
end

-- Freshly spawned players can't be caught, noticed or crept up on for SpawnGrace seconds.
local function isFresh(player, monster)
	return os.clock() - (spawnedAt[player] or 0) < monster:get("SpawnGrace")
end

local function eyeOf(victim)
	return if victim.head then victim.head.Position else victim.root.Position + Vector3.new(0, 1.5, 0)
end

local function clearLine(from, to)
	return workspace:Raycast(from, to - from, sightParams) == nil
end

-- Are the lights out right now? (Level0Director publishes the blackout window.)
local function blackoutActive()
	if not level0 then
		return false
	end
	local start, length = level0:GetAttribute("BlackoutStart"), level0:GetAttribute("BlackoutLength")
	if typeof(start) ~= "number" or typeof(length) ~= "number" then
		return false
	end
	local t = workspace:GetServerTimeNow() - start
	return t >= 0 and t <= length
end

----------------------------------------------------------------------
-- Noise: how loud each player is right now (shared by every monster)
----------------------------------------------------------------------

local playerNoise = {} -- [Player] = { radius, heat, sprinting }

task.spawn(function()
	local last = os.clock()
	while true do
		task.wait(0.2)
		local now = os.clock()
		local dt = now - last
		last = now
		local present = {}
		for _, victim in livingVictims() do
			local state = playerNoise[victim.player]
			if not state then
				state = { radius = 0, heat = 0, sprinting = false }
				playerNoise[victim.player] = state
			end
			present[victim.player] = true
			local speed = flat(victim.root.AssemblyLinearVelocity).Magnitude
			local sprinting = speed > SPRINT_THRESHOLD and not victim.hidden
			if sprinting then
				-- running keeps getting louder the longer you keep it up
				state.heat = math.min(1, state.heat + dt / Config.SprintHeatTime)
				state.radius = Config.SprintNoise + (Config.SprintNoiseMax - Config.SprintNoise) * state.heat
			else
				state.heat = math.max(0, state.heat - dt / (Config.SprintHeatTime * 1.5))
				state.radius = if speed > 2 and not victim.hidden then Config.WalkNoise else 0
			end
			state.sprinting = sprinting
		end
		for player in playerNoise do
			if not present[player] then
				playerNoise[player] = nil
			end
		end
	end
end)

----------------------------------------------------------------------
-- Monster
----------------------------------------------------------------------

local Monster = {}
Monster.__index = Monster

function Monster.new(model)
	local self = setmetatable({}, Monster)
	self.model = model
	self.humanoid = model:WaitForChild("Humanoid")
	self.root = model:WaitForChild("HumanoidRootPart")
	self.head = model:WaitForChild("Head")
	self.rng = Random.new()
	self.alive = true
	self.connections = {}
	self.home = self.root.CFrame

	self.state = ""
	self.target = nil
	self.awareness = {} -- [Player] = 0..1.25 (1 = spotted)
	self.lastSeen = -math.huge
	self.lastKnown = nil
	self.lastVelocity = Vector3.zero
	self.lostAt = -math.huge
	self.chaseStart = 0
	self.chaseClosest = math.huge
	self.spotUntil = 0
	self.killUntil = 0
	self.lastTaunt = -math.huge
	self.nextGrowl = os.clock() + self.rng:NextNumber(6, 12)
	self.listening = false
	self.nextListen = 0
	self.lastContact = os.clock() -- last time it saw or heard anyone (drives the drift)
	self.driftAfter = self:get("DriftInterval") * self.rng:NextNumber(0.8, 1.25)
	self.blackoutHandled = nil

	self.stimulus = nil
	self.suspiciousUntil = 0
	self.investigatePoint = nil
	self.investigateUrgent = false
	self.investigateArrived = nil
	self.searchCenter = nil
	self.searchHeading = Vector3.zero
	self.searchUntil = 0
	self.searchPoints = {}
	self.searchGoal = nil
	self.searchLegStart = 0
	self.pauseUntil = 0
	self.nextTurn = 0
	self.returnUntil = 0
	self.lostUntil = 0

	self.waypoints = nil
	self.wpIndex = 0
	self.pathGoal = nil
	self.pathLength = 0
	self.lastPlan = -math.huge
	self.lastSmooth = 0

	self.stuckCheckAt = os.clock() + 1
	self.stuckPos = self.root.Position
	self.stuckStrikes = 0
	self.sidestepUntil = 0
	self.retreatFrom = nil
	self.retreatUntil = 0
	self.nextSpotSearch = 0 -- throttles the (fairly expensive) hidden-spot searches

	self.path = PathfindingService:CreatePath({
		AgentRadius = self:get("AgentRadius"),
		AgentHeight = self:get("AgentHeight"),
		AgentCanJump = false,
		AgentCanClimb = false,
		WaypointSpacing = 6,
	})
	table.insert(self.connections, self.path.Blocked:Connect(function(blockedIndex)
		if self.waypoints and blockedIndex >= self.wpIndex then
			self.lastPlan = -math.huge -- re-plan on the next think
		end
	end))

	self:setup()
	self:setState("Patrol")
	return self
end

function Monster:get(name)
	local value = self.model:GetAttribute(name)
	if value == nil then
		value = Config[name]
	end
	return value
end

function Monster:setup()
	local humanoid = self.humanoid
	humanoid.BreakJointsOnDeath = false
	humanoid.MaxHealth = math.huge
	humanoid.Health = math.huge
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.AutoRotate = true
	humanoid.UseJumpPower = true
	humanoid.JumpPower = 0
	for _, state in {
		Enum.HumanoidStateType.Dead,
		Enum.HumanoidStateType.Climbing,
		Enum.HumanoidStateType.Swimming,
		Enum.HumanoidStateType.FallingDown,
		Enum.HumanoidStateType.Ragdoll,
		Enum.HumanoidStateType.Seated,
		Enum.HumanoidStateType.PlatformStanding,
		Enum.HumanoidStateType.Jumping,
	} do
		humanoid:SetStateEnabled(state, false)
	end
	table.insert(self.connections, humanoid.HealthChanged:Connect(function()
		if humanoid.Health < humanoid.MaxHealth then
			humanoid.Health = humanoid.MaxHealth
		end
	end))

	for _, d in self.model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CollisionGroup = MONSTER_GROUP
			d.Anchored = false
		end
	end
	pcall(function()
		self.root:SetNetworkOwner(nil) -- the server drives it, so everyone sees the same thing
	end)

	local music = self.head:FindFirstChild("Yell")
	self.musicVolume = if music then music.Volume else 0.6
end

function Monster:destroy()
	self.alive = false
	for _, c in self.connections do
		c:Disconnect()
	end
end

function Monster:groundY()
	return self.root.Position.Y - (self.humanoid.HipHeight + self.root.Size.Y / 2)
end

function Monster:playSound(name)
	local sound = self.head:FindFirstChild(name)
	if sound and sound:IsA("Sound") then
		sound:Play()
	end
end

function Monster:startChaseMusic()
	local music = self.head:FindFirstChild("Yell")
	if not music then
		return
	end
	if self.musicTween then
		self.musicTween:Cancel()
		self.musicTween = nil
	end
	music.Looped = true
	music.Volume = self.musicVolume
	if not music.IsPlaying then
		music:Play()
	end
end

function Monster:stopChaseMusic()
	local music = self.head:FindFirstChild("Yell")
	if not music or not music.IsPlaying or self.musicTween then
		return
	end
	local tween = TweenService:Create(music, TweenInfo.new(self:get("ChaseMusicFade")), { Volume = 0 })
	self.musicTween = tween
	tween.Completed:Connect(function(playbackState)
		if self.musicTween == tween then
			self.musicTween = nil
		end
		if playbackState == Enum.PlaybackState.Completed then
			music:Stop()
			music.Volume = self.musicVolume
		end
	end)
	tween:Play()
end

function Monster:setListening(on)
	if self.listening ~= on then
		self.listening = on
		self.model:SetAttribute("Listening", on)
	end
end

function Monster:setState(state)
	if self.state == state then
		return
	end
	local previous = self.state
	self.state = state
	self.model:SetAttribute("State", state)
	self:setListening(state == "Suspicious" or state == "Lost")

	if state == "Chase" or state == "Spot" then
		if state == "Chase" and previous ~= "Chase" then
			self.chaseStart = os.clock()
		end
		if os.clock() - self.lastTaunt > 10 then
			self.lastTaunt = os.clock()
			self:playSound("Taunt")
		end
		self:startChaseMusic()
	else
		if previous == "Chase" or previous == "Spot" then
			self.lostAt = os.clock()
		end
		self:stopChaseMusic()
	end
end

-- Turn the body to face a point (only while standing still).
function Monster:faceToward(point)
	local p = self.root.Position
	local look = Vector3.new(point.X, p.Y, point.Z)
	if (look - p).Magnitude > 0.5 then
		self.root.CFrame = CFrame.lookAt(p, look)
	end
end

----------------------------------------------------------------------
-- Senses
----------------------------------------------------------------------

function Monster:lookVector()
	local look = flat(self.root.CFrame.LookVector)
	return if look.Magnitude > 0.01 then look.Unit else Vector3.new(0, 0, -1)
end

function Monster:sightRange(dark, victim)
	if dark then
		-- in the dark a lit flashlight gives you away from further off (but never instantly)
		return if victim and victim.flashlight then self:get("SightRange") * 0.85 else self:get("SightRangeDark")
	end
	return self:get("SightRange")
end

-- Can it see this victim right now (field of view + line of sight)?
function Monster:canSee(victim, dark)
	if victim.hidden then
		return false, math.huge
	end
	local eye = self.head.Position
	local target = eyeOf(victim)
	local offset = target - eye
	local dist = offset.Magnitude
	if dist > self:sightRange(dark, victim) then
		return false, dist
	end
	if dist > self:get("PeripheralRange") then
		local f = flat(offset)
		if f.Magnitude > 0.01 and f.Unit:Dot(self:lookVector()) < math.cos(math.rad(self:get("FieldOfView") / 2)) then
			return false, dist
		end
	end
	if clearLine(eye, target) or clearLine(eye, victim.root.Position) then
		return true, dist
	end
	return false, dist
end

-- Builds up (or lets go of) awareness of every player. Returns the most noticed one.
function Monster:perceive(victims, dt, dark)
	local best, bestAwareness = nil, 0
	local seen = {}
	local engaged = self.state == "Chase" or self.state == "Spot" or self.state == "Lost" or self.state == "Search"
	for _, victim in victims do
		local player = victim.player
		local a = self.awareness[player] or 0
		if isFresh(player, self) then
			a = math.max(0, a - dt * 2)
		else
			local visible, dist = self:canSee(victim, dark)
			if visible then
				seen[player] = victim
				local range = self:sightRange(dark, victim)
				local closeness = 1 - math.clamp((dist - 12) / math.max(range - 12, 1), 0, 1)
				local falloff = self:get("AwarenessFalloff")
				local rate = self:get("AwarenessRate") * (falloff + (1 - falloff) * closeness)
				local speed = flat(victim.root.AssemblyLinearVelocity).Magnitude
				if speed > SPRINT_THRESHOLD then
					rate *= 1.6
				elseif speed < 2 then
					rate *= 0.6 -- standing still is harder to notice
				end
				if dark then
					rate *= if victim.flashlight then 1.15 else 0.6
				end
				if engaged then
					rate *= 2.5 -- it's already looking for someone
				end
				if dist < self:get("PeripheralRange") then
					rate = math.max(rate, 3)
				end
				a = math.min(1.25, a + rate * dt)
			else
				a = math.max(0, a - self:get("AwarenessDecay") * dt)
			end
		end
		self.awareness[player] = a
		if a > bestAwareness then
			best, bestAwareness = victim, a
		end
	end
	return best, bestAwareness, seen
end

-- Is anyone making enough noise for it to hear? Reports the loudest one.
function Monster:listen(victims, dark)
	local now = os.clock()
	if now < self.nextListen then
		return
	end
	self.nextListen = now + 0.3
	local eye = self.head.Position
	local boost = if dark then self:get("BlackoutHearing") else 1
	local loudest, loudness = nil, 0
	for _, victim in victims do
		if not isFresh(victim.player, self) and not victim.hidden then
			local n = playerNoise[victim.player]
			local radius = if n then n.radius else 0
			local dist = (victim.root.Position - eye).Magnitude
			if dist <= self:get("SenseRange") then
				radius = math.max(radius, self:get("SenseRange") + 2) -- breathing right around the corner
			end
			radius *= boost
			if radius > 0 and dist < radius then
				local effective = radius
				if not clearLine(eye, victim.root.Position) then
					effective = radius * self:get("OccludedHearing")
				end
				if dist < effective then
					local strength = 1 - dist / effective
					if strength > loudness then
						loudest, loudness = victim, strength
					end
				end
			end
		end
	end
	if loudest then
		local n = playerNoise[loudest.player]
		self:hear(loudest.root.Position, loudness, loudest.player, n ~= nil and n.sprinting)
	end
end

-- A sound at position: it only gets a rough idea of where.
function Monster:hear(position, strength, player, loud)
	local dist = (position - self.root.Position).Magnitude
	local err = math.min(self:get("HeardErrorMax"), dist * self:get("HeardError"))
	local angle = self.rng:NextNumber(0, math.pi * 2)
	local r = self.rng:NextNumber(0, err)
	local guess = position + Vector3.new(math.cos(angle) * r, 0, math.sin(angle) * r)
	self:onStimulus(guess, strength, player, "sound", loud)
end

-- Something caught its attention at point (a glimpse or a sound).
function Monster:onStimulus(point, strength, player, kind, loud)
	local now = os.clock()
	local state = self.state
	self.lastContact = now
	if state == "Kill" or state == "Spot" then
		return
	end
	if state == "Chase" then
		-- hearing the one it's chasing keeps it on their trail while they're out of sight
		if kind == "sound" and self.target and self.target.player == player and now - self.lastSeen < self:get("LoseSightTime") then
			self.lastKnown = point
		end
		return
	end
	if state == "Return" and now < self.returnUntil and strength < 0.45 and kind == "sound" then
		return -- too faint; it's moving on
	end
	if state == "Suspicious" then
		self.stimulus = point
		return
	end
	if state == "Investigate" then
		if not self.investigatePoint or (point - self.investigatePoint).Magnitude > 10 then
			self.investigatePoint = point
			self.investigateArrived = nil
			self.waypoints = nil
		end
		if loud then
			self.investigateUrgent = true
		end
		return
	end
	-- Patrol / Search / Lost / Return
	if loud and strength > 0.45 then
		self:startInvestigate(point, true) -- loud and close: no hesitation
	else
		self:startSuspicious(point)
	end
end

----------------------------------------------------------------------
-- Pathfinding
----------------------------------------------------------------------

function Monster:usePath(goal)
	local waypoints = self.path:GetWaypoints()
	self.waypoints = waypoints
	self.wpIndex = math.min(2, #waypoints)
	self.pathGoal = goal
	local length = 0
	for i = 2, #waypoints do
		length += (waypoints[i].Position - waypoints[i - 1].Position).Magnitude
	end
	self.pathLength = length
end

function Monster:computeTo(from, goal)
	local ok = pcall(function()
		if game:GetService("RunService"):IsStudio() then
			script:SetAttribute("PathRequests", (script:GetAttribute("PathRequests") or 0) + 1)
		end
		self.path:ComputeAsync(from, goal)
	end)
	return ok and self.path.Status == Enum.PathStatus.Success
end

function Monster:plan(goal)
	self.lastPlan = os.clock()
	local start = self.root.Position
	if self:computeTo(start, goal) then
		self:usePath(goal)
		return true
	end
	-- The goal is probably hugging a wall (inside the agent radius): try points around it.
	for i = 1, 6 do
		local angle = i / 6 * math.pi * 2
		local near = goal + Vector3.new(math.cos(angle) * 5, 0, math.sin(angle) * 5)
		if self:computeTo(start, near) then
			self:usePath(near)
			return true
		end
	end
	self.waypoints = nil
	return false
end

-- Walks the current path. Returns true when there is no path left to walk.
function Monster:follow()
	local waypoints = self.waypoints
	if not waypoints then
		return true
	end
	local position = self.root.Position

	-- Smooth the route: jump ahead to the furthest waypoint the body can reach in a straight
	-- line, so it takes clean lines instead of zig-zagging (and never cuts through corners).
	local now = os.clock()
	if now - self.lastSmooth > 0.25 then
		self.lastSmooth = now
		for k = math.min(#waypoints, self.wpIndex + 5), self.wpIndex + 1, -1 do
			if self:clearPath(position, waypoints[k].Position) then
				self.wpIndex = k
				break
			end
		end
	end

	local waypoint = waypoints[self.wpIndex]
	while waypoint and flatDist(waypoint.Position, position) < 2.5 do
		self.wpIndex += 1
		waypoint = waypoints[self.wpIndex]
	end
	if not waypoint then
		self.waypoints = nil
		return true
	end
	self.humanoid:MoveTo(waypoint.Position)
	return false
end

-- Walk to goal, re-planning every so often. Returns true once it has arrived (or can't get closer).
function Monster:goTo(goal, replanEvery)
	local now = os.clock()
	local moved = not self.pathGoal or (self.pathGoal - goal).Magnitude > 6
	if not self.waypoints or (moved and now - self.lastPlan > (replanEvery or 1)) or now - self.lastPlan > 4 then
		if not self:plan(goal) then
			self.humanoid:MoveTo(goal) -- no route at all: get as close as it can
			return flatDist(self.root.Position, goal) < 6
		end
	end
	if self:follow() then
		return true
	end
	return flatDist(self.root.Position, goal) < 4
end

function Monster:stand()
	self.waypoints = nil
	self.humanoid:MoveTo(self.root.Position)
end

-- Can the monster's whole body travel in a straight line between these points?
function Monster:clearPath(from, to)
	local ground = self:groundY()
	local a = Vector3.new(from.X, ground + 4.6, from.Z)
	local b = Vector3.new(to.X, ground + 4.6, to.Z)
	local direction = b - a
	if direction.Magnitude < 0.5 then
		return true
	end
	local radius = math.max(1, self:get("AgentRadius") - 0.6)
	return workspace:Spherecast(a, radius, direction, sightParams) == nil
end

-- Is any living player able to see the monster right now?
function Monster:visibleToAnyone(victims)
	local points = { self.head.Position, self.root.Position, self.root.Position - Vector3.new(0, 5, 0) }
	for _, victim in victims do
		local eye = eyeOf(victim)
		for _, point in points do
			if (point - eye).Magnitude < 600 and clearLine(eye, point) then
				return true
			end
		end
	end
	return false
end

-- Would a monster standing on this floor point be hidden from every living player?
function Monster:spotHidden(floor, victims)
	local points = { floor + Vector3.new(0, 11.5, 0), floor + Vector3.new(0, 6, 0), floor + Vector3.new(0, 1.5, 0) }
	for _, victim in victims do
		local eye = eyeOf(victim)
		for _, point in points do
			if (point - eye).Magnitude < 600 and clearLine(eye, point) then
				return false
			end
		end
	end
	return true
end

-- A walkable floor point near (x, z) with room for the body, or nil.
function Monster:floorAt(x, z, y)
	local probe = Vector3.new(x, (y or self:groundY()) + 9, z)
	local hit = workspace:Raycast(probe, Vector3.new(0, -40, 0), sightParams)
	if not hit or hit.Normal.Y < 0.8 then
		return nil
	end
	local floor = hit.Position
	local blockers = workspace:GetPartBoundsInBox(CFrame.new(floor + Vector3.new(0, 7.5, 0)), Vector3.new(6, 12, 6), clearanceParams)
	if #blockers > 0 then
		return nil
	end
	return floor
end

-- Finds a floor point min..max studs from center that nobody can see, with room for the body
-- and (optionally) a walkable route to reachTo.
function Monster:findSpot(center, minDist, maxDist, victims, reachTo)
	for attempt = 1, 36 do
		local angle = self.rng:NextNumber(0, math.pi * 2)
		local dist = self.rng:NextNumber(minDist, maxDist)
		local probe = Vector3.new(center.X + math.cos(angle) * dist, center.Y + 9, center.Z + math.sin(angle) * dist)
		local hit = workspace:Raycast(probe, Vector3.new(0, -40, 0), sightParams)
		if hit and hit.Normal.Y > 0.8 and inMainMap(hit.Position) then
			local floor = hit.Position
			local blockers = workspace:GetPartBoundsInBox(CFrame.new(floor + Vector3.new(0, 7.5, 0)), Vector3.new(8, 12, 8), clearanceParams)
			if #blockers == 0 and self:spotHidden(floor, victims) then
				if not reachTo then
					return floor
				end
				if self:computeTo(floor + Vector3.new(0, 3, 0), reachTo) then
					local waypoints = self.path:GetWaypoints()
					local length = 0
					for i = 2, #waypoints do
						length += (waypoints[i].Position - waypoints[i - 1].Position).Magnitude
					end
					if length < maxDist * 2.2 then
						return floor
					end
				end
			end
		end
		if attempt % 6 == 0 then
			task.wait()
		end
	end
	return nil
end

function Monster:teleport(floor, faceToward)
	local position = floor + Vector3.new(0, self.humanoid.HipHeight + self.root.Size.Y / 2 + 0.1, 0)
	local cframe = CFrame.new(position)
	if faceToward then
		local f = Vector3.new(faceToward.X, position.Y, faceToward.Z)
		if (f - position).Magnitude > 0.1 then
			cframe = CFrame.lookAt(position, f)
		end
	end
	-- move by the root itself (the model's pivot isn't at the root); the rigid joints carry the body
	self.root.CFrame = cframe
	self.root.AssemblyLinearVelocity = Vector3.zero
	self.waypoints = nil
	self.lastPlan = -math.huge
	self.stuckPos = self.root.Position
	self.stuckStrikes = 0
	self.model:SetAttribute("Teleported", os.clock()) -- clients cut the death cam on this
end

-- If it's been trying to move but hasn't, re-plan, then sidestep, then slip away somewhere.
function Monster:checkStuck(victims)
	local now = os.clock()
	if now < self.stuckCheckAt then
		return
	end
	self.stuckCheckAt = now + 1
	local position = self.root.Position
	local moved = flatDist(position, self.stuckPos)
	self.stuckPos = position
	local trying = self.waypoints ~= nil or self.state == "Chase"
	if moved > 2 or not trying or self.state == "Kill" or self.state == "Spot" then
		self.stuckStrikes = 0
		return
	end
	self.stuckStrikes += 1
	self.lastPlan = -math.huge
	if self.stuckStrikes == 2 then
		local angle = self.rng:NextNumber(0, math.pi * 2)
		self.sidestepUntil = now + 0.8
		self.humanoid:MoveTo(position + Vector3.new(math.cos(angle) * 8, 0, math.sin(angle) * 8))
	elseif self.stuckStrikes >= 4 then
		self.stuckStrikes = 0
		self.waypoints = nil
		if self.state ~= "Chase" and not self:visibleToAnyone(victims) then
			local center = self.pathGoal or position
			local spot = self:findSpot(center, 20, 90, victims, nil)
			if spot then
				self:teleport(spot, center)
			end
		end
	end
end

----------------------------------------------------------------------
-- Behaviour
----------------------------------------------------------------------

function Monster:onPlayerSpawned(character)
	task.defer(function()
		local root = character:WaitForChild("HumanoidRootPart", 5)
		if root and self.alive and (root.Position - self.root.Position).Magnitude < self:get("RetreatDistance") then
			self.retreatFrom = root.Position
			self.retreatUntil = os.clock() + 8
		end
	end)
end

function Monster:kill(victim)
	if (level0:GetAttribute("LongBlackoutUntil") or 0) > workspace:GetServerTimeNow() then return end
	if victim.humanoid.Health <= 0 or victim.character:FindFirstChildOfClass("ForceField") then
		return
	end
	self:setState("Kill")
	self.killUntil = os.clock() + self:get("KillPause")
	self.target = nil
	self:stand()
	self.awareness[victim.player] = 0

	local look = Vector3.new(victim.root.Position.X, self.root.Position.Y, victim.root.Position.Z)
	if (look - self.root.Position).Magnitude > 0.2 then
		self.root.CFrame = CFrame.lookAt(self.root.Position, look)
	end

	-- The victim's screen starts the jumpscare in the same moment they die.
	jumpscareRemote:FireClient(victim.player, self.model)
	victim.humanoid.Health = 0
	self:playSound("KillScream")
	self.model:SetAttribute("LastKill", os.clock())
end

function Monster:startSuspicious(point)
	self.stimulus = point
	self.suspiciousUntil = os.clock() + self:get("SuspiciousTime") * self.rng:NextNumber(0.8, 1.3)
	self:stand()
	self:faceToward(point)
	self:setState("Suspicious")
end

function Monster:startInvestigate(point, urgent)
	self.investigatePoint = point
	self.investigateUrgent = urgent == true
	self.investigateArrived = nil
	self.investigateStart = os.clock()
	self.waypoints = nil
	self:setState("Investigate")
end

-- Search points around center: several directions, preferring spots around corners (out of
-- sight of the center) and, often, the direction the player was last heading.
function Monster:makeSearchPoints(center, heading)
	local points = {}
	local radius = self:get("SearchRadius")
	local hasHeading = heading.Magnitude > 2
	local headingUnit = if hasHeading then flat(heading).Unit else Vector3.zero
	local guessesRight = self.rng:NextNumber() < 0.5
	local eye = center + Vector3.new(0, 3, 0)
	local count = 12
	local offset = self.rng:NextNumber(0, math.pi * 2)
	for i = 1, count do
		local angle = offset + i / count * math.pi * 2 + self.rng:NextNumber(-0.2, 0.2)
		local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local dist = self.rng:NextNumber(16, radius)
		local floor = self:floorAt(center.X + dir.X * dist, center.Z + dir.Z * dist, center.Y - 4)
		if floor and inMainMap(floor) then
			local score = self.rng:NextNumber(0, 1)
			if not clearLine(eye, floor + Vector3.new(0, 3, 0)) then
				score += 1.2 -- around a corner: somewhere you could be hiding
			end
			if hasHeading and guessesRight and dir:Dot(headingUnit) > 0.5 then
				score += 1.5
			end
			table.insert(points, { floor = floor, score = score })
		end
	end
	table.sort(points, function(a, b)
		return a.score > b.score
	end)
	local result = {}
	for i = 1, math.min(#points, 6) do
		table.insert(result, points[i].floor)
	end
	-- not strictly best-first: it wanders between them a little unpredictably
	for i = #result, 2, -1 do
		if self.rng:NextNumber() < 0.35 then
			local j = self.rng:NextInteger(1, i)
			result[i], result[j] = result[j], result[i]
		end
	end
	return result
end

function Monster:startSearch(center, heading, duration)
	self.searchCenter = center
	self.searchHeading = heading or Vector3.zero
	self.searchUntil = os.clock() + (duration or self:get("SearchDuration")) * self.rng:NextNumber(0.85, 1.2)
	self.searchPoints = self:makeSearchPoints(center, self.searchHeading)
	table.insert(self.searchPoints, 1, center) -- first: where it thinks you went
	self.searchGoal = nil
	self.pauseUntil = 0
	self.waypoints = nil
	self:setState("Search")
end

function Monster:startReturn()
	local now = os.clock()
	self.returnUntil = now + self:get("ReturnTime")
	self.returnGoal = nil
	local from = self.searchCenter or self.root.Position
	for _ = 1, 8 do
		local angle = self.rng:NextNumber(0, math.pi * 2)
		local dist = self.rng:NextNumber(60, 140)
		local floor = self:floorAt(self.root.Position.X + math.cos(angle) * dist, self.root.Position.Z + math.sin(angle) * dist)
		if floor and inMainMap(floor) and (floor - from).Magnitude > 50 then
			self.returnGoal = floor
			break
		end
	end
	self.waypoints = nil
	self.searchCenter = nil
	self:setState("Return")
end

-- It's sure: stop and scream (or go straight for them if it only just lost them).
function Monster:engage(victim)
	local now = os.clock()
	self.target = victim
	self.lastSeen = now
	self.lastKnown = victim.root.Position
	self.lastVelocity = flat(victim.root.AssemblyLinearVelocity)
	self.lastContact = now
	local dist = (victim.root.Position - self.root.Position).Magnitude
	self.chaseClosest = dist
	if now - self.lostAt < 4 or dist < 14 then
		-- picked them straight back up (or they're already in reach): no time to stop and scream
		self:setState("Chase")
	else
		self.spotUntil = now + self:get("SpotPause")
		self:stand()
		self:faceToward(victim.root.Position)
		self:setState("Spot")
	end
end

function Monster:loseTarget()
	local now = os.clock()
	local target = self.target
	if target and escapedEvent and now - self.chaseStart >= 5 and self.chaseClosest < 45 and target.player.Parent then
		escapedEvent:Fire(target.player, now - self.chaseStart)
	end
	if target then
		self.awareness[target.player] = math.min(self.awareness[target.player] or 0, 0.15)
	end
	local guess = (self.lastKnown or self.root.Position) + self.lastVelocity * self:get("MemoryLead")
	self.searchCenter = guess
	self.searchHeading = self.lastVelocity
	self.lostUntil = now + self:get("LostPause") * self.rng:NextNumber(0.8, 1.3)
	self.target = nil
	self:stand()
	self:setState("Lost")
	if self.rng:NextNumber() < 0.7 then
		self:playSound(if self.rng:NextNumber() < 0.5 then "Growl" else "Growl2")
	end
end

-- Now and then, while standing still, it turns to look somewhere else.
function Monster:lookAround()
	local now = os.clock()
	if now >= self.nextTurn then
		self.nextTurn = now + self.rng:NextNumber(0.9, 2.2)
		self.turnLeft = self.rng:NextNumber(-2.2, 2.2) -- radians still to turn
	end
	local left = self.turnLeft
	if left and math.abs(left) > 0.01 then
		local step = math.clamp(left, -0.3, 0.3)
		self.turnLeft = left - step
		local p = self.root.Position
		self.root.CFrame = CFrame.new(p) * CFrame.Angles(0, step, 0) * (self.root.CFrame - p)
	end
end

function Monster:choosePatrolGoal(victims)
	local here = self.root.Position
	if #victims > 0 and self.rng:NextNumber() < self:get("PatrolBias") then
		-- drift toward the players' general area (it doesn't know where anyone is exactly);
		-- people off on their own get picked more often
		local total, weights = 0, {}
		for i, victim in victims do
			local alone = true
			for _, other in victims do
				if other ~= victim and (other.root.Position - victim.root.Position).Magnitude < 60 then
					alone = false
				end
			end
			local w = if inMainMap(victim.root.Position) then (if alone then 3 else 1) else 0
			weights[i] = w
			total += w
		end
		if total > 0 then
			local roll = self.rng:NextNumber(0, total)
			for i, victim in victims do
				roll -= weights[i]
				if roll <= 0 then
					local p = victim.root.Position
					for _ = 1, 6 do
						local angle = self.rng:NextNumber(0, math.pi * 2)
						local dist = self.rng:NextNumber(55, 120)
						local floor = self:floorAt(p.X + math.cos(angle) * dist, p.Z + math.sin(angle) * dist)
						if floor and inMainMap(floor) then
							return floor
						end
					end
					break
				end
			end
		end
	end
	for _ = 1, 8 do
		local angle = self.rng:NextNumber(0, math.pi * 2)
		local dist = self.rng:NextNumber(40, 130)
		local floor = self:floorAt(here.X + math.cos(angle) * dist, here.Z + math.sin(angle) * dist)
		if floor and inMainMap(floor) then
			return floor
		end
	end
	return nil
end

-- States -----------------------------------------------------------

function Monster:statePatrol(_, dark)
	local now = os.clock()
	self.humanoid.WalkSpeed = self:get("PatrolSpeed") * (if dark then self:get("BlackoutSpeedBoost") else 1)
	if self.waypoints then
		if self:follow() then
			-- arrived: stand and listen (sometimes for a long, unnerving while)
			local long = self.rng:NextNumber() < 0.18
			self.pauseUntil = now + (if long then self.rng:NextNumber(6, 10) else self.rng:NextNumber(1.5, 4.5))
			self:setListening(true)
		end
		return
	end
	if now < self.pauseUntil then
		self.humanoid:MoveTo(self.root.Position)
		self:lookAround()
		return
	end
	self:setListening(false)
	local goal = self:choosePatrolGoal(self.victims)
	if not goal or not self:plan(goal) then
		self.pauseUntil = now + 1
	end
end

function Monster:stateSuspicious()
	local now = os.clock()
	self.humanoid:MoveTo(self.root.Position)
	if self.stimulus then
		self:faceToward(self.stimulus)
	end
	if now >= self.suspiciousUntil then
		self:startInvestigate(self.stimulus or self.root.Position, false)
	end
end

function Monster:stateInvestigate(_, dark)
	local now = os.clock()
	local speed = if self.investigateUrgent then self:get("InvestigateUrgentSpeed") else self:get("InvestigateSpeed")
	self.humanoid.WalkSpeed = speed * (if dark then 1.1 else 1)
	local point = self.investigatePoint
	if not point then
		self:startReturn()
		return
	end
	if self.investigateArrived then
		self.humanoid:MoveTo(self.root.Position)
		self:lookAround()
		if now - self.investigateArrived > self:get("InvestigatePause") then
			-- nothing here; have a proper look around the area
			self:startSearch(point, Vector3.zero, self:get("SearchDuration") * (if self.investigateUrgent then 0.75 else 0.5))
		end
		return
	end
	if now < self.sidestepUntil then
		return
	end
	if self:goTo(point, 0.8) or now - (self.investigateStart or now) > 25 then
		self.investigateArrived = now
		self:stand()
		self:setListening(true)
	end
end

function Monster:stateSpot()
	local now = os.clock()
	self.humanoid:MoveTo(self.root.Position)
	local target = self.target
	if not target or not target.character.Parent or target.humanoid.Health <= 0 then
		self:startReturn()
		return
	end
	if now >= self.spotUntil then
		self:setState("Chase")
	end
end

function Monster:stateChase(_, _, seen)
	local now = os.clock()
	local humanoid = self.humanoid
	local target = self.target
	if not target or not target.character.Parent or target.humanoid.Health <= 0 or not target.player.Parent or isFresh(target.player, self) then
		self.target = nil
		self:startReturn()
		return
	end
	-- someone else it can clearly see is much closer: go for them instead
	for player, victim in seen do
		if player ~= target.player and (self.awareness[player] or 0) >= 1 then
			local dOther = (victim.root.Position - self.root.Position).Magnitude
			local dTarget = (target.root.Position - self.root.Position).Magnitude
			if dOther < dTarget * 0.6 then
				target = victim
				self.target = victim
				self.lastSeen = now
				break
			end
		end
	end

	local targetPos = target.root.Position
	local dist = (targetPos - self.root.Position).Magnitude
	local visible = seen[target.player] ~= nil
	if visible then
		self.lastSeen = now
		self.lastKnown = targetPos
		self.lastVelocity = flat(target.root.AssemblyLinearVelocity)
		self.chaseClosest = math.min(self.chaseClosest, dist)
	else
		-- it watched you climb into a hiding spot: it knows exactly where you are
		if target.hidden and now - self.lastSeen < self:get("LoseSightTime") and dist < 8 then
			self:kill(target)
			return
		end
		if now - self.lastSeen > self:get("LoseSightTime") then
			self:loseTarget()
			return
		end
	end

	local ramp = math.clamp((now - self.chaseStart) / self:get("ChaseRampTime"), 0, 1)
	humanoid.WalkSpeed = self:get("ChaseSpeed") + (self:get("ChaseSpeedMax") - self:get("ChaseSpeed")) * ramp
	if now < self.sidestepUntil then
		return
	end

	if visible then
		-- Clear run at the target: go straight for it, aiming a little ahead of where it's moving.
		if math.abs(targetPos.Y - self.root.Position.Y) < 9 then
			local lead = self.lastVelocity * math.min(self:get("TurnLead"), dist / math.max(humanoid.WalkSpeed, 1))
			for _, aim in { targetPos + lead, targetPos } do
				if self:clearPath(self.root.Position, aim) then
					self.waypoints = nil
					humanoid:MoveTo(aim)
					return
				end
			end
		end
		self:goTo(targetPos, 0.3)
	else
		-- Out of sight: it only knows where it last saw you and which way you were going.
		local unseen = now - self.lastSeen
		local guess = self.lastKnown + self.lastVelocity * math.min(unseen, self:get("MemoryLead"))
		if self:goTo(guess, 0.6) then
			self.humanoid:MoveTo(self.root.Position)
			self:lookAround()
		end
	end
end

function Monster:stateLost()
	self.humanoid:MoveTo(self.root.Position)
	self:lookAround()
	if os.clock() >= self.lostUntil then
		self:startSearch(self.searchCenter or self.root.Position, self.searchHeading, self:get("SearchDuration"))
	end
end

function Monster:stateSearch(_, dark)
	local now = os.clock()
	self.humanoid.WalkSpeed = self:get("SearchSpeed") * (if dark then 1.15 else 1)
	if now > self.searchUntil then
		self:startReturn()
		return
	end
	if now < self.pauseUntil then
		self.humanoid:MoveTo(self.root.Position)
		self:lookAround()
		return
	end
	self:setListening(false)
	if not self.searchGoal then
		self.searchGoal = table.remove(self.searchPoints, 1)
		if not self.searchGoal then
			self.searchPoints = self:makeSearchPoints(self.root.Position, Vector3.zero)
			self.searchGoal = table.remove(self.searchPoints, 1)
			if not self.searchGoal then
				self:startReturn()
				return
			end
		end
		if not self:plan(self.searchGoal) then
			self.searchGoal = nil
			self.pauseUntil = now + 0.3
			return
		end
		self.searchLegStart = now
	end
	-- now and then it changes its mind halfway and heads somewhere else
	if now - self.searchLegStart > 2 and self.rng:NextNumber() < 0.005 then
		self.searchGoal = nil
		return
	end
	if now < self.sidestepUntil then
		return
	end
	if self:follow() or flatDist(self.root.Position, self.searchGoal) < 5 or now - self.searchLegStart > 14 then
		self.searchGoal = nil
		self:stand()
		local stillness = if self.rng:NextNumber() < 0.15 then 2.5 else 1 -- sometimes it just stands there
		self.pauseUntil = now + self.rng:NextNumber(self:get("SearchPauseMin"), self:get("SearchPauseMax")) * stillness
		self:setListening(true)
	end
end

function Monster:stateReturn(_, dark)
	local now = os.clock()
	self.humanoid.WalkSpeed = self:get("PatrolSpeed") * (if dark then self:get("BlackoutSpeedBoost") else 1)
	if not self.returnGoal or now - self.returnUntil > 14 then
		self.pauseUntil = now + self.rng:NextNumber(1, 3)
		self:setState("Patrol")
		return
	end
	if now < self.sidestepUntil then
		return
	end
	if self:goTo(self.returnGoal, 2) then
		self.pauseUntil = now + self.rng:NextNumber(1.5, 4)
		self:stand()
		self:setState("Patrol")
	end
end

-- No one has crossed its path in a while: slip through the dark to somewhere nearer the group.
-- When the lights die it creeps closer. Never to anyone's exact position, never where it's seen.
function Monster:keepPressure(victims, dark)
	local now = os.clock()
	if self.state ~= "Patrol" and self.state ~= "Return" then
		return
	end
	if now < self.nextSpotSearch or #victims == 0 then
		return
	end
	local candidates = {}
	for _, victim in victims do
		if inMainMap(victim.root.Position) and not isFresh(victim.player, self) then
			table.insert(candidates, victim)
		end
	end
	if #candidates == 0 then
		return
	end
	local nearest = math.huge
	for _, victim in candidates do
		nearest = math.min(nearest, (victim.root.Position - self.root.Position).Magnitude)
	end

	-- While the exit's release motor runs (and once the door is open) there is no slipping closer
	-- through the dark: it has to walk to whatever it hears.
	local exitState = level0 and level0:GetAttribute("ExitState")
	if exitState == "OPENING" or exitState == "OPEN" then
		return
	end

	if dark and level0 then
		local stamp = level0:GetAttribute("BlackoutStart")
		if stamp ~= self.blackoutHandled then
			self.blackoutHandled = stamp
			self.nextSpotSearch = now + 2
			if nearest > self:get("BlackoutRelocateMax") and not self:visibleToAnyone(victims) then
				local victim = candidates[self.rng:NextInteger(1, #candidates)]
				local p = victim.root.Position
				local spot = self:findSpot(p, self:get("BlackoutRelocateMin"), self:get("BlackoutRelocateMax"), victims, p)
				if spot then
					self:teleport(spot, p)
					self.lastContact = now
					self:setState("Patrol")
				end
			end
			return
		end
	end

	if now - self.lastContact > self.driftAfter and nearest > self:get("DriftMax") * 0.8 then
		self.nextSpotSearch = now + 3
		if not self:visibleToAnyone(victims) then
			local victim = candidates[self.rng:NextInteger(1, #candidates)]
			local p = victim.root.Position
			local spot = self:findSpot(p, self:get("DriftMin"), self:get("DriftMax"), victims, p)
			if spot then
				self:teleport(spot, p + Vector3.new(self.rng:NextNumber(-40, 40), 0, self.rng:NextNumber(-40, 40)))
				self.lastContact = now
				self.driftAfter = self:get("DriftInterval") * self.rng:NextNumber(0.8, 1.25)
				self.pauseUntil = now + self.rng:NextNumber(1, 3)
				self:setState("Patrol")
			end
		end
	end
end

function Monster:think(dt)
	local dark = (level0:GetAttribute("LongBlackoutUntil") or 0) > workspace:GetServerTimeNow()
	if dark then
		if not self.blackoutParent and self.model:IsDescendantOf(workspace) then
			self.target = nil
			self:setState("Patrol")
			self.blackoutParent = self.model.Parent
			self.model.Parent = game:GetService("ServerStorage")
		end
		return
	elseif self.blackoutParent then
		self.model.Parent = self.blackoutParent
		self.blackoutParent = nil
		self:reset()
		return
	end
	local now = os.clock()
	refreshFilters()
	local victims = livingVictims()
	self.victims = victims
	local humanoid = self.humanoid

	-- Set the "AIDisabled" attribute on a monster to freeze it (cutscenes, testing).
	if self.model:GetAttribute("AIDisabled") then
		if not self.root.Anchored then
			humanoid:MoveTo(self.root.Position)
		end
		if self.state ~= "Patrol" then
			self.target = nil
			self:setState("Patrol") -- a frozen monster isn't chasing anyone (stops the music and sanity drain)
		end
		return
	end

	-- Fell out of the map somehow: put it back near the action.
	if self.root.Position.Y < -60 and now >= self.nextSpotSearch then
		self.nextSpotSearch = now + 2
		local center = if victims[1] and inMainMap(victims[1].root.Position) then victims[1].root.Position else self.home.Position
		local spot = self:findSpot(center, 120, 260, victims, nil)
		if spot then
			self:teleport(spot, center)
			self:setState("Patrol")
		end
		return
	end

	-- Standing over a victim.
	if self.state == "Kill" then
		if now < self.killUntil then
			humanoid:MoveTo(self.root.Position)
			return
		end
		self:startReturn()
	end

	-- Someone just respawned nearby: slip away so they get a head start.
	if self.retreatFrom then
		if now > self.retreatUntil then
			self.retreatFrom = nil
		elseif self.state ~= "Chase" and now >= self.nextSpotSearch and not self:visibleToAnyone(victims) then
			self.nextSpotSearch = now + 2
			local from = self.retreatFrom
			local retreat = self:get("RetreatDistance")
			local spot = self:findSpot(from, retreat, retreat + 140, victims, from)
			if spot then
				self:teleport(spot, from)
				self.retreatFrom = nil
				if self.state ~= "Patrol" then
					self:startReturn()
				end
			end
		end
	end

	local dark = blackoutActive()
	local best, bestAwareness, seen = self:perceive(victims, dt, dark)
	local alert = math.floor(math.min(bestAwareness, 1) * 10 + 0.5) / 10
	if alert ~= self.alert then
		self.alert = alert
		self.model:SetAttribute("Alert", alert)
	end

	if self.state ~= "Chase" and self.state ~= "Spot" then
		if best and bestAwareness >= 1 and seen[best.player] then
			self:engage(best)
		else
			if best and seen[best.player] and bestAwareness >= self:get("SuspiciousAt") then
				self:onStimulus(best.root.Position, bestAwareness, best.player, "sight", false)
			end
			self:listen(victims, dark)
		end
	end

	local handler = self["state" .. self.state]
	if handler then
		handler(self, victims, dark, seen)
	end

	-- Growls now and then while it's prowling near you, out of sight.
	if (self.state == "Search" or self.state == "Investigate" or self.state == "Patrol") and now > self.nextGrowl then
		self.nextGrowl = now + self.rng:NextNumber(8, 16)
		for _, victim in victims do
			if (victim.root.Position - self.root.Position).Magnitude < self:get("GrowlRange") then
				self:playSound(if self.rng:NextNumber() < 0.5 then "Growl" else "Growl2")
				break
			end
		end
	end

	self:keepPressure(victims, dark)
	self:checkStuck(victims)
end

function Monster:reset()
	self.target = nil
	table.clear(self.awareness)
	self:teleport(self.home.Position - Vector3.new(0, self.humanoid.HipHeight + self.root.Size.Y / 2 + 0.1, 0), nil)
	self.lastContact = os.clock()
	self.pauseUntil = os.clock() + 3
	self:setState("Patrol")
end

function Monster:run()
	local last = os.clock()
	while self.alive and self.model.Parent do
		local now = os.clock()
		local dt = math.min(now - last, 0.5)
		last = now
		local ok, err = pcall(self.think, self, dt)
		if not ok then
			warn("[ScrapMonster] " .. tostring(err))
			task.wait(0.5)
		end
		task.wait(0.1)
	end
end

----------------------------------------------------------------------
-- Contact kills (every physics frame, so touching it is instant)
----------------------------------------------------------------------

local contactParams = OverlapParams.new()
contactParams.FilterType = Enum.RaycastFilterType.Include
local victimByCharacter = {}
local lastContactRefresh = 0

RunService.Heartbeat:Connect(function()
	if (level0:GetAttribute("LongBlackoutUntil") or 0) > workspace:GetServerTimeNow() then return end
	local now = os.clock()
	if now - lastContactRefresh > 0.2 then
		lastContactRefresh = now
		local characters, map = {}, {}
		for _, victim in livingVictims() do
			table.insert(characters, victim.character)
			map[victim.character] = victim
		end
		contactParams.FilterDescendantsInstances = characters
		victimByCharacter = map
	end
	if next(victimByCharacter) == nil then
		return
	end
	for _, monster in monsters do
		if monster.state ~= "Kill" and monster.model.Parent and not monster.model:GetAttribute("AIDisabled") then
			local pad = monster:get("CatchPadding")
			-- its body plus the hunched head and arms reaching forward
			local box = monster.root.CFrame * CFrame.new(0, -1.9, -1.4)
			local size = Vector3.new(4.6 + pad * 2, 12, 4.8 + pad * 2)
			for _, part in workspace:GetPartBoundsInBox(box, size, contactParams) do
				local character = part:FindFirstAncestorOfClass("Model")
				local victim = character and victimByCharacter[character]
				if victim and victim.humanoid.Health > 0 and not isFresh(victim.player, monster) then
					local hidden = victim.character:GetAttribute("Hidden") == true
					local sawThem = monster.state == "Chase" and monster.target ~= nil and monster.target.player == victim.player
					if not hidden or sawThem then
						monster:kill(victim)
						break
					end
				end
			end
		end
	end
end)

----------------------------------------------------------------------
-- Noise from the rest of the game, and level restarts
----------------------------------------------------------------------

if noiseEvent then
	noiseEvent.Event:Connect(function(position, radius, player)
		if typeof(position) ~= "Vector3" or typeof(radius) ~= "number" then
			return
		end
		for _, monster in monsters do
			if monster.alive and monster.state ~= "Kill" and not monster.model:GetAttribute("AIDisabled") then
				local eye = monster.head.Position
				local dist = (position - eye).Magnitude
				local effective = radius * (if blackoutActive() then monster:get("BlackoutHearing") else 1)
				refreshFilters()
				if not clearLine(eye, position) then
					effective *= monster:get("OccludedHearing")
				end
				if dist < effective then
					monster:hear(position, 1 - dist / effective, player, radius > 40)
				end
			end
		end
	end)
end

-- The exit's release motor (Level0Director: ExitState "OPENING", ExitMotorAt = where). The motor's
-- noise does the real work through the Noise event above. But a monster on the far side of the
-- map could never walk there while the motor runs, so it gets ONE ordinary slip through the dark:
-- out of everyone's sight, ExitRelocateMin..Max studs from the door, never onto anyone. From
-- there it has to walk. (ExitRelocateMax = 0 in the config turns this off.)
if level0 then
	level0:GetAttributeChangedSignal("ExitState"):Connect(function()
		local at = level0:GetAttribute("ExitMotorAt")
		if level0:GetAttribute("ExitState") ~= "OPENING" or typeof(at) ~= "Vector3" then
			return
		end
		for _, monster in monsters do
			task.spawn(function()
				local maxDist = monster:get("ExitRelocateMax")
				local minDist = monster:get("ExitRelocateMin")
				if typeof(maxDist) ~= "number" or typeof(minDist) ~= "number" or maxDist <= 0 or not monster.alive then
					return
				end
				if monster.state ~= "Patrol" and monster.state ~= "Return" and monster.state ~= "Search" and monster.state ~= "Lost" then
					return -- it's already busy with someone
				end
				if (monster.root.Position - at).Magnitude <= maxDist or monster.model:GetAttribute("AIDisabled") then
					return
				end
				local victims = livingVictims()
				if monster:visibleToAnyone(victims) then
					return
				end
				local spot = monster:findSpot(at, math.min(minDist, maxDist), maxDist, victims, at)
				if spot and level0:GetAttribute("ExitState") == "OPENING" and monster:spotHidden(spot, livingVictims()) then
					monster:teleport(spot, at)
					monster.lastContact = os.clock()
					monster:setState("Patrol")
				end
			end)
		end
	end)
end

-- A hallway sealed or opened during a blackout (Level0Shifts): forget the route and plan again.
local worldShifted = events and events:FindFirstChild("WorldShifted")
if worldShifted then
	worldShifted.Event:Connect(function()
		for _, monster in monsters do
			monster.waypoints = nil
			monster.lastPlan = -math.huge
		end
	end)
end

if restartEvent then
	restartEvent.Event:Connect(function()
		for _, monster in monsters do
			pcall(monster.reset, monster)
		end
	end)
end

----------------------------------------------------------------------
-- Registration
----------------------------------------------------------------------

local function addMonster(model)
	if monsters[model] or not model:IsA("Model") or not model:IsDescendantOf(workspace) then
		return
	end
	local monster = Monster.new(model)
	monsters[model] = monster
	task.spawn(monster.run, monster)
end

CollectionService:GetInstanceAddedSignal(TAG):Connect(addMonster)
CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(model)
	local monster = monsters[model]
	if monster then
		monster:destroy()
		monsters[model] = nil
	end
end)
for _, model in CollectionService:GetTagged(TAG) do
	task.spawn(addMonster, model)
end
for _, player in Players:GetPlayers() do
	task.spawn(onPlayer, player)
end
