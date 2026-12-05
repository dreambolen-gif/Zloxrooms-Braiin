-- Mimics (server)
--
-- Something that looks exactly like one of you. It's a copy of the game's character (everyone
-- wears the StarterCharacter) carrying a real player's display name in its name tag, and it
-- walks like a player. Now and then one turns up somewhere nobody is looking, near someone
-- who has wandered off on their own, and:
--   * keeps its distance at first, following like a teammate catching up;
--   * stands perfectly still and stares whenever its target looks at it;
--   * creeps closer the longer it goes on;
--   * if it gets close, or you stare at it from close up for too long, its face splits into a
--     grin and it runs at you (faster than walking, slower than sprinting). Touch = a life.
-- Two or more people looking at it at once expose it: it screams and comes apart. It also
-- gives up after a while, if its target dies or leaves, or if the person it's copying leaves.
--
-- It is NOT a player: it's a plain model in workspace.Mimics tagged "Mimic", with attributes
-- DisplayName (whose name it wears) and CopyUserId. Nothing about real players' data changes.
-- Tuning: the Mimic* values in ReplicatedStorage.Level0.Config.
-- Testing: set ReplicatedStorage.Level0's "ForceMimic" attribute to true during a playtest.

local CollectionService = game:GetService("CollectionService")
local PathfindingService = game:GetService("PathfindingService")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local TweenService = game:GetService("TweenService")

local level0 = ReplicatedStorage:WaitForChild("Level0")
local Config = require(level0:WaitForChild("Config"))
local monsterShared = ReplicatedStorage:WaitForChild("ScrapMonster")
local jumpscare = monsterShared:WaitForChild("Remotes"):WaitForChild("Jumpscare")
local monsterSounds = monsterShared:WaitForChild("Sounds")

local GROUP = "Mimics"
if not PhysicsService:IsCollisionGroupRegistered(GROUP) then
	PhysicsService:RegisterCollisionGroup(GROUP)
end
for _, other in { "ScrapMonsterPlayers", "ScrapMonster", GROUP } do
	if PhysicsService:IsCollisionGroupRegistered(other) then
		PhysicsService:CollisionGroupSetCollidable(GROUP, other, false)
	end
end

local folder = Instance.new("Folder")
folder.Name = "Mimics"
folder.Parent = workspace

local rng = Random.new()
local mimics = {} -- [model] = record
local spawnedAt = {} -- [Player] = os.clock()

local WALK_ANIM = "rbxassetid://180426354"
local IDLE_ANIM = "rbxassetid://180435571"

local function serverNow()
	return workspace:GetServerTimeNow()
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function inMainMap(p)
	return p.Y < 60 and p.Y > -60 and p.X > -100 and p.X < 1500 and p.Z > -500 and p.Z < 1150
end

local function living(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and root and humanoid.Health > 0 then
		return { player = player, character = character, humanoid = humanoid, root = root, head = character:FindFirstChild("Head") or root }
	end
	return nil
end

local function allLiving()
	local list = {}
	for _, player in Players:GetPlayers() do
		local v = living(player)
		if v then
			table.insert(list, v)
		end
	end
	return list
end

local function onCharacter(player)
	spawnedAt[player] = os.clock()
end
Players.PlayerAdded:Connect(function(player)
	player.CharacterAdded:Connect(function()
		onCharacter(player)
	end)
end)
for _, player in Players:GetPlayers() do
	player.CharacterAdded:Connect(function()
		onCharacter(player)
	end)
	onCharacter(player)
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true
local function refreshFilter()
	local ignore = { folder }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	for _, monster in CollectionService:GetTagged("ScrapMonster") do
		table.insert(ignore, monster)
	end
	rayParams.FilterDescendantsInstances = ignore
end

local function clearLine(a, b)
	return workspace:Raycast(a, b - a, rayParams) == nil
end

-- Who can see this point right now (field of view + line of sight)?
local function watchers(point)
	local list = {}
	for _, v in allLiving() do
		local eye = v.head.Position
		local offset = point - eye
		local dist = offset.Magnitude
		if dist < 90 then
			local look = flat(v.root.CFrame.LookVector)
			local dir = flat(offset)
			if look.Magnitude > 0.01 and dir.Magnitude > 0.01 and look.Unit:Dot(dir.Unit) > 0.8 and clearLine(eye, point) then
				table.insert(list, { victim = v, dist = dist })
			end
		end
	end
	return list
end

local function hiddenFromAll(point)
	for _, v in allLiving() do
		local eye = v.head.Position
		if (point - eye).Magnitude < 300 and clearLine(eye, point) then
			return false
		end
	end
	return true
end

local function slightlyWrong(name)
	-- most of the time the name is perfect. Sometimes it isn't.
	if rng:NextNumber() > 0.25 or #name < 4 then
		return name
	end
	local i = rng:NextInteger(1, #name - 1)
	return string.sub(name, 1, i - 1) .. string.sub(name, i + 1, i + 1) .. string.sub(name, i, i) .. string.sub(name, i + 2)
end

----------------------------------------------------------------------
-- Building one
----------------------------------------------------------------------

local function grinOn(head)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Grin"
	gui.Face = Enum.NormalId.Front
	gui.Enabled = false
	gui.LightInfluence = 0
	gui.Parent = head
	local function blob(x, y, w, h, color)
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromScale(x, y)
		f.Size = UDim2.fromScale(w, h)
		f.BackgroundColor3 = color
		f.BorderSizePixel = 0
		f.Parent = gui
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0.5, 0)
		c.Parent = f
		return f
	end
	blob(0.3, 0.32, 0.2, 0.24, Color3.new(0, 0, 0))
	blob(0.7, 0.32, 0.2, 0.24, Color3.new(0, 0, 0))
	local mouth = blob(0.5, 0.72, 0.86, 0.3, Color3.new(0, 0, 0))
	for i = 0, 7 do
		local tooth = Instance.new("Frame")
		tooth.Position = UDim2.fromScale(0.08 + i * 0.11, 0.1)
		tooth.Size = UDim2.fromScale(0.07, 0.35)
		tooth.BackgroundColor3 = Color3.fromRGB(232, 228, 210)
		tooth.BorderSizePixel = 0
		tooth.Parent = mouth
	end
	return gui
end

local function build(copyPlayer)
	local source = StarterPlayer:FindFirstChild("StarterCharacter")
	if not source then
		return nil
	end
	local model = source:Clone()
	model.Name = "Mimic"
	for _, d in model:GetDescendants() do
		if d:IsA("BaseScript") or d:IsA("Sound") or d:IsA("ForceField") then
			d:Destroy()
		end
	end
	local saves = model:FindFirstChild("AnimSaves")
	if saves then
		saves:Destroy()
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	local head = model:FindFirstChild("Head")
	if not humanoid or not root or not head then
		model:Destroy()
		return nil
	end
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.BreakJointsOnDeath = false
	humanoid.MaxHealth = math.huge
	humanoid.Health = math.huge
	humanoid.UseJumpPower = true
	humanoid.JumpPower = 0
	humanoid.WalkSpeed = Config.MimicWalkSpeed or 11
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Seated, false)
	local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator")
	animator.Parent = humanoid
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CollisionGroup = GROUP
			d.Anchored = false
		end
	end
	model:SetAttribute("DisplayName", slightlyWrong(copyPlayer.DisplayName))
	model:SetAttribute("CopyUserId", copyPlayer.UserId)
	local grin = grinOn(head)
	return model, humanoid, root, head, animator, grin
end

----------------------------------------------------------------------
-- Behaviour
----------------------------------------------------------------------

local function dissolve(record, scream)
	if record.dead then
		return
	end
	record.dead = true
	mimics[record.model] = nil
	if scream then
		local s = monsterSounds:FindFirstChild("ScreamAlt")
		if s then
			s = s:Clone()
			s.Volume = 0.9
			s.PlaybackSpeed = 1.3
			s.Parent = record.head
			s:Play()
		end
		record.grin.Enabled = true
	end
	record.humanoid:MoveTo(record.root.Position)
	for _, d in record.model:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 1 then
			TweenService:Create(d, TweenInfo.new(1.6), { Transparency = 1 }):Play()
		elseif d:IsA("Decal") or d:IsA("Texture") then
			TweenService:Create(d, TweenInfo.new(1.6), { Transparency = 1 }):Play()
		end
	end
	task.delay(2, function()
		record.model:Destroy()
	end)
end

local function kill(record, victim)
	if victim.humanoid.Health <= 0 then
		return
	end
	record.grin.Enabled = true
	jumpscare:FireClient(victim.player, record.model)
	victim.humanoid.Health = 0
	task.delay(1.2, function()
		dissolve(record, false)
	end)
end

local function plan(record, goal)
	local ok = pcall(function()
		record.path:ComputeAsync(record.root.Position, goal)
	end)
	if ok and record.path.Status == Enum.PathStatus.Success then
		record.waypoints = record.path:GetWaypoints()
		record.wp = math.min(2, #record.waypoints)
		record.goal = goal
	else
		record.waypoints = nil
		record.goal = goal
	end
	record.lastPlan = os.clock()
end

local function walk(record, goal)
	local now = os.clock()
	if not record.goal or (record.goal - goal).Magnitude > 6 or now - record.lastPlan > 1.2 then
		plan(record, goal)
	end
	if record.waypoints then
		local wp = record.waypoints[record.wp]
		while wp and flat(wp.Position - record.root.Position).Magnitude < 2.5 do
			record.wp += 1
			wp = record.waypoints[record.wp]
		end
		if wp then
			record.humanoid:MoveTo(wp.Position)
			return
		end
	end
	record.humanoid:MoveTo(goal)
end

local function faceToward(record, point)
	local p = record.root.Position
	local look = Vector3.new(point.X, p.Y, point.Z)
	if (look - p).Magnitude > 0.5 then
		record.root.CFrame = CFrame.lookAt(p, look)
	end
end

local function think(record)
	local now = os.clock()
	local target = living(record.target)
	local copyStillHere = record.copy.Parent ~= nil
	if not target or not copyStillHere or not inMainMap(target.root.Position) or now - record.born > (Config.MimicLifetime or 160) then
		dissolve(record, false)
		return
	end
	refreshFilter()
	local myHead = record.head.Position
	local seenBy = watchers(myHead)
	local targetWatching, closeWatchers = false, 0
	for _, w in seenBy do
		if w.victim.player == record.target then
			targetWatching = true
		end
		if w.dist < 40 then
			closeWatchers += 1
		end
	end
	-- two people staring at it at once: it can't keep the act up
	if closeWatchers >= 2 then
		dissolve(record, true)
		return
	end
	local toTarget = target.root.Position - record.root.Position
	local dist = flat(toTarget).Magnitude
	local fresh = now - (spawnedAt[record.target] or 0) < 12

	if record.attacking then
		record.humanoid.WalkSpeed = Config.MimicAttackSpeed or 21
		walk(record, target.root.Position)
		if dist < 3.8 and not fresh and not target.character:GetAttribute("Hidden") then
			kill(record, target)
			return
		end
		if now - record.attacking > 7 or dist > 60 then
			dissolve(record, false) -- you got away
		end
		return
	end

	-- the longer this goes on, the closer it wants to be (the "Rush" attribute skips ahead, for testing)
	local age = now - record.born + (if record.model:GetAttribute("Rush") then 60 else 0)
	local preferred = math.max(4, 46 - age * 0.9)
	local stalking = preferred > 4.5 -- once it's done stalking, it closes the last gap
	if targetWatching then
		record.watched += 0.15
	else
		record.watched = math.max(0, record.watched - 0.1)
	end
	if not fresh and not target.character:GetAttribute("Hidden") and (dist < 8 or (record.watched > 4.5 and dist < 24)) then
		record.attacking = now
		record.grin.Enabled = true
		local s = monsterSounds:FindFirstChild("Scream")
		if s then
			s = s:Clone()
			s.Volume = 1.2
			s.PlaybackSpeed = 1.25
			s.Parent = record.head
			s:Play()
		end
		return
	end
	if targetWatching and dist > 12 then
		-- caught: stand perfectly still and stare
		record.humanoid:MoveTo(record.root.Position)
		record.waypoints = nil
		faceToward(record, target.root.Position)
		return
	end
	record.humanoid.WalkSpeed = Config.MimicWalkSpeed or 11
	-- every so often it just... stops, for no reason, and looks at you
	if now < (record.pauseUntil or 0) then
		record.humanoid:MoveTo(record.root.Position)
		faceToward(record, target.root.Position)
		return
	end
	if stalking and rng:NextNumber() < 0.012 then
		record.pauseUntil = now + rng:NextNumber(1.2, 3)
		return
	end
	if dist > preferred + 4 or not stalking then
		walk(record, target.root.Position - flat(toTarget).Unit * preferred)
	else
		record.humanoid:MoveTo(record.root.Position)
		faceToward(record, target.root.Position)
	end
end

local function animate(record)
	local walkTrack, idleTrack
	pcall(function()
		local w = Instance.new("Animation")
		w.AnimationId = WALK_ANIM
		walkTrack = record.animator:LoadAnimation(w)
		local i = Instance.new("Animation")
		i.AnimationId = IDLE_ANIM
		idleTrack = record.animator:LoadAnimation(i)
		idleTrack:Play()
	end)
	record.humanoid.Running:Connect(function(speed)
		if not walkTrack then
			return
		end
		if speed > 1 then
			if not walkTrack.IsPlaying then
				walkTrack:Play()
			end
			walkTrack:AdjustSpeed(speed / 12)
		elseif walkTrack.IsPlaying then
			walkTrack:Stop(0.2)
		end
	end)
end

----------------------------------------------------------------------
-- Spawning
----------------------------------------------------------------------

local spotParams = RaycastParams.new()
spotParams.FilterType = Enum.RaycastFilterType.Exclude
spotParams.RespectCanCollide = true

local function findSpawn(center)
	refreshFilter()
	local path = PathfindingService:CreatePath({ AgentRadius = 2, AgentHeight = 5.5, AgentCanJump = false })
	for attempt = 1, 30 do
		local angle = rng:NextNumber(0, math.pi * 2)
		local dist = rng:NextNumber(45, 80)
		local probe = Vector3.new(center.X + math.cos(angle) * dist, center.Y + 8, center.Z + math.sin(angle) * dist)
		local hit = workspace:Raycast(probe, Vector3.new(0, -30, 0), rayParams)
		if hit and hit.Normal.Y > 0.8 and inMainMap(hit.Position) then
			local floor = hit.Position
			local blocked = #workspace:GetPartBoundsInBox(CFrame.new(floor + Vector3.new(0, 3.2, 0)), Vector3.new(3, 5, 3)) > 0
			if not blocked and hiddenFromAll(floor + Vector3.new(0, 4.5, 0)) and hiddenFromAll(floor + Vector3.new(0, 1.5, 0)) then
				local ok = pcall(function()
					path:ComputeAsync(floor + Vector3.new(0, 3, 0), center)
				end)
				if ok and path.Status == Enum.PathStatus.Success then
					local waypoints = path:GetWaypoints()
					local length = 0
					for i = 2, #waypoints do
						length += (waypoints[i].Position - waypoints[i - 1].Position).Magnitude
					end
					if length < 220 then
						return floor
					end
				end
			end
		end
		if attempt % 5 == 0 then
			task.wait()
		end
	end
	return nil
end

local function pickTarget()
	local candidates = {}
	local list = allLiving()
	for _, v in list do
		local fresh = os.clock() - (spawnedAt[v.player] or 0) < 20
		if not fresh and inMainMap(v.root.Position) and not v.character:GetAttribute("Hidden") then
			local alone = true
			for _, other in list do
				if other ~= v and (other.root.Position - v.root.Position).Magnitude < 50 then
					alone = false
				end
			end
			-- people on their own are much more likely to be chosen
			table.insert(candidates, { v = v, weight = if alone then 4 else 1 })
		end
	end
	local total = 0
	for _, c in candidates do
		total += c.weight
	end
	local roll = rng:NextNumber(0, total)
	for _, c in candidates do
		roll -= c.weight
		if roll <= 0 then
			return c.v
		end
	end
	return nil
end

local function spawnMimic(forcedTarget)
	local target = forcedTarget or pickTarget()
	if not target then
		return false
	end
	-- it wears somebody else's face if it can (yours, if you're alone)
	local others = {}
	for _, player in Players:GetPlayers() do
		if player ~= target.player then
			table.insert(others, player)
		end
	end
	local copy = if #others > 0 then others[rng:NextInteger(1, #others)] else target.player
	local spot = findSpawn(target.root.Position)
	if not spot then
		return false
	end
	local model, humanoid, root, head, animator, grin = build(copy)
	if not model then
		return false
	end
	model:PivotTo(CFrame.lookAt(spot + Vector3.new(0, 3.2, 0), Vector3.new(target.root.Position.X, spot.Y + 3.2, target.root.Position.Z)))
	model.Parent = folder
	pcall(function()
		root:SetNetworkOwner(nil)
	end)
	CollectionService:AddTag(model, "Mimic")
	local record = {
		model = model,
		humanoid = humanoid,
		root = root,
		head = head,
		animator = animator,
		grin = grin,
		target = target.player,
		copy = copy,
		born = os.clock(),
		watched = 0,
		path = PathfindingService:CreatePath({ AgentRadius = 2, AgentHeight = 5.5, AgentCanJump = false, WaypointSpacing = 5 }),
		lastPlan = -math.huge,
	}
	mimics[model] = record
	animate(record)
	task.spawn(function()
		while not record.dead and model.Parent do
			local ok, err = pcall(think, record)
			if not ok then
				warn("[Mimic] " .. tostring(err))
				dissolve(record, false)
				break
			end
			task.wait(0.15)
		end
	end)
	return true
end

Players.PlayerRemoving:Connect(function(player)
	spawnedAt[player] = nil
	for _, record in mimics do
		if record.target == player or record.copy == player then
			dissolve(record, false)
		end
	end
end)

level0:GetAttributeChangedSignal("ForceMimic"):Connect(function()
	if level0:GetAttribute("ForceMimic") then
		level0:SetAttribute("ForceMimic", nil)
		local first = Players:GetPlayers()[1]
		local v = first and living(first)
		print("[Mimic] forced spawn: " .. tostring(spawnMimic(v)))
	end
end)

task.spawn(function()
	while true do
		task.wait(rng:NextNumber(Config.MimicIntervalMin or 200, Config.MimicIntervalMax or 380))
		local start = level0:GetAttribute("LevelStart")
		local count = 0
		for _ in mimics do
			count += 1
		end
		local limit = if #Players:GetPlayers() >= 4 then 2 else 1
		if typeof(start) == "number" and serverNow() - start > (Config.MimicFirstDelay or 240) and count < limit and rng:NextNumber() < (Config.MimicChance or 0.6) then
			spawnMimic(nil)
		end
	end
end)
