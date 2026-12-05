-- Scrap Monster AI (server)
--
-- The monster always knows where every player is. Out of sight it stalks toward its target
-- with pathfinding; the moment it sees (or is right next to) you it stops, screams and starts the
-- chase music (that pause is your head start), then runs at you, getting a little faster the
-- longer the chase lasts. A sprinting player is still faster, so breaking line of sight and
-- running is how you escape. It kills the instant its body touches you. If its walking route to
-- you gets long it slips through the dark and reappears closer, somewhere nobody can see, and
-- when the lights go out (Level0 blackouts) it creeps in closer and stalks faster. After a kill
-- it backs away from the respawn point so the respawned player gets a head start.
--
-- Every model tagged "ScrapMonster" is driven by this script, so duplicating the monster adds
-- another hunter. Tuning: ReplicatedStorage.ScrapMonster.Config (or attributes on a monster).
-- Poses, footsteps, the jumpscare and the death camera run on each client (ScrapMonsterClient).

local CollectionService = game:GetService("CollectionService")
local PathfindingService = game:GetService("PathfindingService")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local shared = ReplicatedStorage:WaitForChild("ScrapMonster")
local Config = require(shared:WaitForChild("Config"))
local jumpscareRemote = shared:WaitForChild("Remotes"):WaitForChild("Jumpscare")
local level0 = ReplicatedStorage:WaitForChild("Level0", 5)

local TAG = "ScrapMonster"
local MONSTER_GROUP = "ScrapMonster"
local PLAYER_GROUP = "ScrapMonsterPlayers"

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
-- Players
----------------------------------------------------------------------

local function flatDist(a, b)
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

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
end)

-- Everyone the monster can currently hunt.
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
				})
			end
		end
	end
	return list
end

-- Line-of-sight checks ignore every monster and every character, so a ray that hits nothing
-- means the two points can see each other. Non-collidable decorations don't block sight.
local sightParams = RaycastParams.new()
sightParams.FilterType = Enum.RaycastFilterType.Exclude
sightParams.RespectCanCollide = true

local clearanceParams = OverlapParams.new()
clearanceParams.FilterType = Enum.RaycastFilterType.Exclude
clearanceParams.RespectCanCollide = true

local function refreshFilters()
	local ignore = CollectionService:GetTagged(TAG)
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	sightParams.FilterDescendantsInstances = ignore
	clearanceParams.FilterDescendantsInstances = ignore
end

-- Freshly spawned players can't be caught, chased, or crept up on for SpawnGrace seconds.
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

	self.state = ""
	self.target = nil
	self.lastSeen = -math.huge
	self.lostAt = -math.huge
	self.chaseStart = 0
	self.spotUntil = 0
	self.blackoutHandled = nil
	self.killUntil = 0
	self.lastTaunt = -math.huge
	self.nextGrowl = os.clock() + self.rng:NextNumber(6, 12)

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
	self.lastRelocate = -math.huge
	self.retreatFrom = nil
	self.retreatUntil = 0
	self.wanderPauseUntil = 0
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
	self:setState("Hunt")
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

function Monster:setState(state)
	if self.state == state then
		return
	end
	local previous = self.state
	self.state = state
	self.model:SetAttribute("State", state)

	if state == "Chase" or state == "Spot" then
		if state == "Chase" then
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

----------------------------------------------------------------------
-- Senses
----------------------------------------------------------------------

function Monster:canSee(victim)
	local eye = self.head.Position
	local range = self:get("SightRange")
	for _, point in { eyeOf(victim), victim.root.Position } do
		if (point - eye).Magnitude <= range and clearLine(eye, point) then
			return true
		end
	end
	return false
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

-- Finds a floor point min..max studs from center that nobody can see, with room for the body
-- and (optionally) a walkable route to reachTo.
function Monster:findSpot(center, minDist, maxDist, victims, reachTo)
	for attempt = 1, 36 do
		local angle = self.rng:NextNumber(0, math.pi * 2)
		local dist = self.rng:NextNumber(minDist, maxDist)
		local probe = Vector3.new(center.X + math.cos(angle) * dist, center.Y + 9, center.Z + math.sin(angle) * dist)
		local hit = workspace:Raycast(probe, Vector3.new(0, -40, 0), sightParams)
		if hit and hit.Normal.Y > 0.8 then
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
		local flat = Vector3.new(faceToward.X, position.Y, faceToward.Z)
		if (flat - position).Magnitude > 0.1 then
			cframe = CFrame.lookAt(position, flat)
		end
	end
	-- move by the root itself (the model's pivot isn't at the root); the rigid joints carry the body
	self.root.CFrame = cframe
	self.root.AssemblyLinearVelocity = Vector3.zero
	self.waypoints = nil
	self.lastPlan = -math.huge
	self.stuckPos = self.root.Position
	self.stuckStrikes = 0
	self.lastRelocate = os.clock()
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
	if moved > 2 or self.state == "Kill" or self.state == "Spot" then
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
		if not self:visibleToAnyone(victims) then
			local center = if self.target then self.target.root.Position else position
			local spot = self:findSpot(center, 40, 160, victims, self.target and self.target.root.Position)
			if spot then
				self:teleport(spot, center)
			end
		end
	end
end

----------------------------------------------------------------------
-- Behaviour
----------------------------------------------------------------------

function Monster:chooseTarget(victims)
	local now = os.clock()
	local grace = self:get("SpawnGrace")
	local anySettled = false
	for _, victim in victims do
		if now - (spawnedAt[victim.player] or 0) >= grace then
			anySettled = true
		end
	end
	local best, bestScore = nil, math.huge
	for _, victim in victims do
		local fresh = now - (spawnedAt[victim.player] or 0) < grace
		if not (fresh and anySettled) then
			local score = (victim.root.Position - self.root.Position).Magnitude
			if self.target and self.target.player == victim.player then
				score *= 0.7 -- don't flip-flop between players
			end
			if score < bestScore then
				best, bestScore = victim, score
			end
		end
	end
	return best
end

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
	if victim.humanoid.Health <= 0 or victim.character:FindFirstChildOfClass("ForceField") then
		return
	end
	self:setState("Kill")
	self.killUntil = os.clock() + self:get("KillPause")
	self.target = nil
	self.waypoints = nil
	self.humanoid:MoveTo(self.root.Position)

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

function Monster:wander()
	self:setState("Wander")
	self.humanoid.WalkSpeed = self:get("StalkSpeed") * 0.7
	if self.waypoints then
		if self:follow() then
			self.wanderPauseUntil = os.clock() + self.rng:NextNumber(2, 5)
		end
		return
	end
	if os.clock() < self.wanderPauseUntil then
		self.humanoid:MoveTo(self.root.Position)
		return
	end
	local angle = self.rng:NextNumber(0, math.pi * 2)
	local dist = self.rng:NextNumber(30, 90)
	local goal = self.root.Position + Vector3.new(math.cos(angle) * dist, 0, math.sin(angle) * dist)
	if not self:plan(goal) then
		self.wanderPauseUntil = os.clock() + 1
	end
end

function Monster:think()
	local now = os.clock()
	refreshFilters()
	local victims = livingVictims()
	local humanoid = self.humanoid

	-- Set the "AIDisabled" attribute on a monster to freeze it (cutscenes, testing).
	if self.model:GetAttribute("AIDisabled") then
		if not self.root.Anchored then
			humanoid:MoveTo(self.root.Position)
		end
		if self.state == "Chase" or self.state == "Spot" then
			self:setState("Hunt") -- a frozen monster isn't chasing anyone (stops the music and sanity drain)
		end
		return
	end

	-- Fell out of the map somehow: put it back near the action.
	if self.root.Position.Y < -60 and now >= self.nextSpotSearch then
		self.nextSpotSearch = now + 2
		local center = if victims[1] then victims[1].root.Position else Vector3.new(440, 1, 272)
		local spot = self:findSpot(center, 120, 260, victims, nil)
		if spot then
			self:teleport(spot, center)
		end
		return
	end

	-- Standing over a victim.
	if self.state == "Kill" then
		if now < self.killUntil then
			humanoid:MoveTo(self.root.Position)
			return
		end
		self:setState(if #victims > 0 then "Hunt" else "Wander")
	end

	-- Someone just respawned nearby: slip away so they get a head start.
	if self.retreatFrom then
		if now > self.retreatUntil then
			self.retreatFrom = nil
		elseif now >= self.nextSpotSearch and not self:visibleToAnyone(victims) then
			self.nextSpotSearch = now + 2
			local from = self.retreatFrom
			local retreat = self:get("RetreatDistance")
			local spot = self:findSpot(from, retreat, retreat + 140, victims, from)
			if spot then
				self:teleport(spot, from)
				self.retreatFrom = nil
			end
		end
	end

	local target = self:chooseTarget(victims)
	self.target = target
	if not target then
		self:wander()
		self:checkStuck(victims)
		return
	end
	if self.state == "Wander" then
		self:setState("Hunt")
		self.waypoints = nil
	end

	local targetPos = target.root.Position
	local dist = (targetPos - self.root.Position).Magnitude
	local sees = self:canSee(target)
	local senses = dist <= self:get("SenseRange")
	-- a freshly spawned player only gets stalked, never sprinted at
	local fresh = now - (spawnedAt[target.player] or 0) < self:get("SpawnGrace")
	if sees or senses then
		self.lastSeen = now
	end

	if self.state == "Spot" then
		if fresh then
			self:setState("Hunt")
		elseif now >= self.spotUntil then
			self:setState("Chase")
		end
	elseif self.state == "Chase" then
		if fresh or now - self.lastSeen > self:get("LoseSightTime") then
			self:setState("Hunt")
		end
	elseif (sees or senses) and not fresh then
		if now - self.lostAt < 5 or dist < 14 then
			-- picked them straight back up (or they're already in reach): no time to stop and scream
			self:setState("Chase")
		else
			-- it stops dead, turns to face you and screams: that pause is your head start
			self.spotUntil = now + self:get("SpotPause")
			self.waypoints = nil
			local look = Vector3.new(targetPos.X, self.root.Position.Y, targetPos.Z)
			if (look - self.root.Position).Magnitude > 0.5 then
				self.root.CFrame = CFrame.lookAt(self.root.Position, look)
			end
			self:setState("Spot")
		end
	end

	if self.state == "Spot" then
		humanoid:MoveTo(self.root.Position)
		self:checkStuck(victims)
		return
	end

	-- Just respawned: give them room. Slip away if nobody's looking, otherwise back off into the dark.
	if fresh then
		humanoid.WalkSpeed = self:get("StalkSpeed")
		if dist < self:get("RetreatDistance") * 0.6 then
			if now >= self.nextSpotSearch and not self:visibleToAnyone(victims) then
				self.nextSpotSearch = now + 2
				local retreat = self:get("RetreatDistance")
				local spot = self:findSpot(targetPos, retreat, retreat + 140, victims, targetPos)
				if spot then
					self:teleport(spot, targetPos)
					return
				end
			end
			local awayDir = (self.root.Position - targetPos) * Vector3.new(1, 0, 1)
			if awayDir.Magnitude < 0.1 then
				awayDir = Vector3.new(1, 0, 0)
			end
			if not self.waypoints or now - self.lastPlan > 1.5 then
				self:plan(self.root.Position + awayDir.Unit * 45)
			end
			if self.waypoints then
				self:follow()
			end
			self:checkStuck(victims)
			return
		end
	end

	local dark = blackoutActive()
	if self.state == "Chase" then
		local ramp = math.clamp((now - self.chaseStart) / self:get("ChaseRampTime"), 0, 1)
		humanoid.WalkSpeed = self:get("ChaseSpeed") + (self:get("ChaseSpeedMax") - self:get("ChaseSpeed")) * ramp
	elseif fresh then
		humanoid.WalkSpeed = self:get("StalkSpeed")
	elseif now - self.lostAt < self:get("SearchTime") then
		humanoid.WalkSpeed = self:get("SearchSpeed")
	else
		humanoid.WalkSpeed = self:get("StalkSpeed") * (if dark then self:get("BlackoutSpeedBoost") else 1)
	end

	-- The lights just died: creep in closer through the dark (once per blackout).
	if dark and self.state == "Hunt" and not fresh and level0 then
		local stamp = level0:GetAttribute("BlackoutStart")
		if stamp ~= self.blackoutHandled and now >= self.nextSpotSearch then
			self.blackoutHandled = stamp
			self.nextSpotSearch = now + 2
			if dist > self:get("BlackoutRelocateMax") and not self:visibleToAnyone(victims) then
				local spot = self:findSpot(targetPos, self:get("BlackoutRelocateMin"), self:get("BlackoutRelocateMax"), victims, targetPos)
				if spot then
					self:teleport(spot, targetPos)
					return
				end
			end
		end
	end

	if now < self.sidestepUntil then
		return
	end

	-- Clear run at a visible target: go straight for it, aiming a little ahead of where it's moving.
	local direct = false
	if (sees or senses) and math.abs(targetPos.Y - self.root.Position.Y) < 9 then
		local flatVelocity = target.root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
		local lead = flatVelocity * math.min(self:get("TurnLead"), dist / math.max(humanoid.WalkSpeed, 1))
		for _, aim in { targetPos + lead, targetPos } do
			if self:clearPath(self.root.Position, aim) then
				direct = true
				self.waypoints = nil
				humanoid:MoveTo(aim)
				break
			end
		end
	end

	if not direct then
		local replanEvery = if self.state == "Chase" then 0.3 elseif now - self.lostAt < self:get("SearchTime") then 0.5 else 1
		local goalMoved = not self.pathGoal or (self.pathGoal - targetPos).Magnitude > 6
		if not self.waypoints or (goalMoved and now - self.lastPlan > replanEvery) or now - self.lastPlan > 3 then
			if not self:plan(targetPos) then
				humanoid:MoveTo(targetPos) -- no route at all: get as close as it can
			end
		end
		if self.waypoints and self:follow() then
			humanoid:MoveTo(targetPos)
		end

		-- Its route is long: reappear closer, somewhere no one is looking.
		if self.state == "Hunt" and not fresh and self.pathLength > self:get("RelocateDistance") and now - self.lastRelocate > self:get("RelocateCooldown") then
			self.lastRelocate = now
			if not self:visibleToAnyone(victims) then
				local spot = self:findSpot(targetPos, self:get("RelocateMin"), self:get("RelocateMax"), victims, targetPos)
				if spot then
					self:teleport(spot, targetPos)
				end
			end
		end
	end

	-- Growls now and then while it's closing in out of sight.
	if self.state == "Hunt" and dist < self:get("GrowlRange") and now > self.nextGrowl then
		self.nextGrowl = now + self.rng:NextNumber(7, 14)
		self:playSound(if self.rng:NextNumber() < 0.5 then "Growl" else "Growl2")
	end

	self:checkStuck(victims)
end

function Monster:run()
	while self.alive and self.model.Parent do
		local ok, err = pcall(self.think, self)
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
					monster:kill(victim)
					break
				end
			end
		end
	end
end)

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
