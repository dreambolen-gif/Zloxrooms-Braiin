-- Scrap Monster AI
-- Idles and wanders around until it sees a player, then taunts, starts the
-- chase music and runs at them. Loses interest after not seeing them for a while.
-- Tune it with the attributes on the monster model (select it > Properties > Attributes).

local Players = game:GetService("Players")
local PathfindingService = game:GetService("PathfindingService")

local monster = script.Parent
local humanoid = monster:WaitForChild("Humanoid") :: Humanoid
local root = monster:WaitForChild("HumanoidRootPart") :: BasePart
local head = monster:WaitForChild("Head") :: BasePart
local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator", humanoid)

local tauntSound = head:FindFirstChild("Taunt") :: Sound?
local chaseSound = head:FindFirstChild("Yell") :: Sound?
local helloSound = head:FindFirstChild("Hello?") :: Sound?
local footsteps = head:FindFirstChild("fotsteps") :: Sound?

local DEFAULTS = {
	WalkSpeed = 9,        -- speed while wandering
	ChaseSpeed = 26,      -- speed while chasing (players walk at 16)
	DetectRange = 90,     -- how far away he can spot a player (needs line of sight)
	LoseSightTime = 5,    -- seconds without seeing the player before he gives up
	WanderRadius = 70,    -- how far he wanders from where he is
	AttackRange = 6,      -- how close he has to get to hit
	Damage = 100,         -- damage per hit (100 = instant kill)
	AttackCooldown = 1,
}
for name, value in DEFAULTS do
	if monster:GetAttribute(name) == nil then
		monster:SetAttribute(name, value)
	end
end
local function setting(name: string): number
	return monster:GetAttribute(name) or DEFAULTS[name]
end

-- Never die, never show a name/health bar
humanoid.BreakJointsOnDeath = false
humanoid.MaxHealth = math.huge
humanoid.Health = math.huge
humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
humanoid.HealthChanged:Connect(function()
	if humanoid.Health < humanoid.MaxHealth then
		humanoid.Health = humanoid.MaxHealth
	end
end)

-- Server controls the physics so movement is smooth for everyone
pcall(function()
	root:SetNetworkOwner(nil)
end)

----------------------------------------------------------------------
-- Animations
----------------------------------------------------------------------
local animFolder = script:WaitForChild("Animations")
local tracks: { [string]: AnimationTrack } = {}
for _, name in { "Idle", "Walk", "Run" } do
	local track = animator:LoadAnimation(animFolder:WaitForChild(name) :: Animation)
	track.Looped = true
	track.Priority = if name == "Idle" then Enum.AnimationPriority.Idle else Enum.AnimationPriority.Movement
	tracks[name] = track
end

local currentTrack: AnimationTrack? = nil
local function playTrack(name: string, speed: number)
	local track = tracks[name]
	if currentTrack ~= track then
		if currentTrack then
			currentTrack:Stop(0.3)
		end
		track:Play(0.3)
		currentTrack = track
	end
	track:AdjustSpeed(speed)
end

-- He is ~2.5x taller than a normal avatar, so his legs need fewer steps per stud
local heightScale = math.max(humanoid.HipHeight / 2, 1)

----------------------------------------------------------------------
-- State
----------------------------------------------------------------------
type State = "Idle" | "Wander" | "Chase" | "Search"
local state: State = "Idle"
local idleUntil = os.clock() + 2
local target: Model? = nil
local lastSeenTime = 0
local lastSeenPos: Vector3? = nil
local lastAttack = 0
local nextHello = os.clock() + math.random(10, 20)

local function setState(newState: State)
	if state == newState then
		return
	end
	local oldState = state
	state = newState

	if newState == "Chase" then
		humanoid.WalkSpeed = setting("ChaseSpeed")
		if oldState ~= "Search" and tauntSound then
			tauntSound:Play()
		end
		if chaseSound and not chaseSound.IsPlaying then
			chaseSound.Looped = true
			chaseSound:Play()
		end
	elseif newState == "Search" then
		humanoid.WalkSpeed = setting("ChaseSpeed") * 0.6
	else
		humanoid.WalkSpeed = setting("WalkSpeed")
		if chaseSound and chaseSound.IsPlaying then
			chaseSound:Stop()
		end
		target = nil
	end
end

----------------------------------------------------------------------
-- Vision
----------------------------------------------------------------------
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true

local function getTargetPart(character: Model): BasePart?
	local hum = character:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return nil
	end
	return character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function canSee(character: Model): boolean
	local part = getTargetPart(character)
	if not part then
		return false
	end
	local origin = head.Position
	local offset = part.Position - origin
	if offset.Magnitude > setting("DetectRange") then
		return false
	end
	rayParams.FilterDescendantsInstances = { monster }
	local result = workspace:Raycast(origin, offset, rayParams)
	return result == nil or result.Instance:IsDescendantOf(character)
end

local function findVisiblePlayer(): Model?
	local best, bestDist = nil, math.huge
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character and canSee(character) then
			local part = getTargetPart(character) :: BasePart
			local dist = (part.Position - root.Position).Magnitude
			if dist < bestDist then
				best, bestDist = character, dist
			end
		end
	end
	return best
end

----------------------------------------------------------------------
-- Pathfinding
----------------------------------------------------------------------
local path = PathfindingService:CreatePath({
	AgentRadius = 2,
	AgentHeight = 10,
	AgentCanJump = false,
	WaypointSpacing = 6,
})
local waypoints: { PathWaypoint }? = nil
local waypointIndex = 0
local lastPathTime = 0

local function computePath(goal: Vector3): boolean
	lastPathTime = os.clock()
	local ok = pcall(function()
		path:ComputeAsync(root.Position, goal)
	end)
	if ok and path.Status == Enum.PathStatus.Success then
		waypoints = path:GetWaypoints()
		waypointIndex = 2
		return true
	end
	waypoints = nil
	return false
end

-- Moves along the current path. Returns true once the path is finished.
local function followPath(): boolean
	local list = waypoints
	if not list then
		return true
	end
	local wp = list[waypointIndex]
	while wp do
		local flat = (wp.Position - root.Position) * Vector3.new(1, 0, 1)
		if flat.Magnitude > 3 then
			break
		end
		waypointIndex += 1
		wp = list[waypointIndex]
	end
	if not wp then
		waypoints = nil
		return true
	end
	humanoid:MoveTo(wp.Position)
	return false
end

local function stopMoving()
	waypoints = nil
	humanoid:MoveTo(root.Position)
end

local function pickWanderPoint(): boolean
	local radius = setting("WanderRadius")
	for _ = 1, 6 do
		local angle = math.random() * math.pi * 2
		local dist = radius * (0.35 + math.random() * 0.65)
		local goal = root.Position + Vector3.new(math.cos(angle) * dist, 0, math.sin(angle) * dist)
		if computePath(goal) then
			return true
		end
	end
	return false
end

-- Stuck detection: if he should be moving but isn't, re-plan
local stuckSince: number? = nil
local function checkStuck(): boolean
	local speed = (root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude
	if waypoints and speed < 0.5 then
		stuckSince = stuckSince or os.clock()
		if os.clock() - (stuckSince :: number) > 1.5 then
			stuckSince = nil
			return true
		end
	else
		stuckSince = nil
	end
	return false
end

----------------------------------------------------------------------
-- Animation + footsteps loop
----------------------------------------------------------------------
task.spawn(function()
	while monster.Parent do
		local speed = (root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude
		if speed < 1 then
			playTrack("Idle", 1)
		elseif state == "Chase" or state == "Search" then
			playTrack("Run", math.clamp(speed / (9 * heightScale), 0.8, 2))
		else
			playTrack("Walk", math.clamp(speed / (5 * heightScale), 0.6, 1.6))
		end

		if footsteps then
			if speed >= 1 then
				footsteps.PlaybackSpeed = if state == "Chase" then 2.2 else 1.3
				if not footsteps.IsPlaying then
					footsteps:Play()
				end
			elseif footsteps.IsPlaying then
				footsteps:Stop()
			end
		end
		task.wait(0.1)
	end
end)

----------------------------------------------------------------------
-- Brain
----------------------------------------------------------------------
humanoid.WalkSpeed = setting("WalkSpeed")
if footsteps then
	footsteps:Stop()
end

while monster.Parent do
	local now = os.clock()

	if state ~= "Chase" then
		local seen = findVisiblePlayer()
		if seen then
			target = seen
			lastSeenTime = now
			setState("Chase")
		end
	end

	if state == "Idle" then
		stopMoving()
		if helloSound and now >= nextHello then
			helloSound:Play()
			nextHello = now + math.random(15, 30)
		end
		if now >= idleUntil then
			if pickWanderPoint() then
				setState("Wander")
			else
				idleUntil = now + 1
			end
		end
	elseif state == "Wander" then
		if helloSound and now >= nextHello then
			helloSound:Play()
			nextHello = now + math.random(15, 30)
		end
		if followPath() or checkStuck() then
			idleUntil = now + math.random(2, 5)
			setState("Idle")
		end
	elseif state == "Chase" then
		local character = target
		local part = character and getTargetPart(character)
		if not character or not part then
			setState("Idle")
		else
			if canSee(character) then
				lastSeenTime = now
				lastSeenPos = part.Position
			end

			if now - lastSeenTime > setting("LoseSightTime") then
				-- lost them: go check the last place they were seen
				if lastSeenPos and computePath(lastSeenPos) then
					setState("Search")
				else
					setState("Idle")
				end
			else
				local offset = part.Position - root.Position
				local seesThem = now - lastSeenTime < 0.2
				if seesThem and math.abs(offset.Y) < 6 then
					-- straight line to the player
					waypoints = nil
					humanoid:MoveTo(part.Position)
				else
					if now - lastPathTime > 0.4 or not waypoints then
						computePath(part.Position)
					end
					if followPath() then
						humanoid:MoveTo(part.Position)
					end
				end

				-- attack
				if offset.Magnitude <= setting("AttackRange") and now - lastAttack >= setting("AttackCooldown") then
					lastAttack = now
					local hum = character:FindFirstChildOfClass("Humanoid")
					if hum then
						hum:TakeDamage(setting("Damage"))
					end
				end
			end
		end
	elseif state == "Search" then
		if followPath() or checkStuck() then
			idleUntil = now + 3
			setState("Idle")
		end
	end

	task.wait(0.1)
end
