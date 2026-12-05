-- Level1NPCs (server), V18: the market's other "shoppers" and "staff".
--
-- Avatars come from the friends lists of the people in the server (so the shoppers look like people
-- you might know), with plain randomised bodies as a fallback. Roles (attribute NPCRole):
--   Wanderer   walks slowly between spots in its department (server pathfinding). Vanishes in the dark.
--   Patrol     night staff walking the staff hallway route; carries a torch during a blackout.
--   Starer     stands at an aisle end; Level1Client turns it to face YOU, and it inches closer when
--              you look away.
--   Peeker     half hidden behind cover; withdraws when you come close (client).
--   Watcher    far away, at the end of a long sightline; gone if you walk towards it (client).
--   Glitch     stands partly inside a shelf and twitches / repeats a motion (client).
--   Sitter     seated in the food court, perfectly still, facing the wall.
--   Survivor   looks like someone who could help. Silent. Follows you in the dark.
-- Every few minutes one of the still ones is moved somewhere impossible while nobody is near it.
-- During a listening event everyone freezes. Nothing here runs in the cutscene or the chase.

local Players = game:GetService("Players")
local PathfindingService = game:GetService("PathfindingService")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local story = ReplicatedStorage:WaitForChild("Story")
local market = ReplicatedStorage:WaitForChild("Market")
local root = workspace:WaitForChild("Level1")
local spotsFolder = root:WaitForChild("Spots")

local rng = Random.new()
local QUIET = { Cutscene = true, Chase = true }
local F = 3.17
local MAX_FRIEND_IDS = 60

local npcFolder = root:FindFirstChild("NPCs") or Instance.new("Folder")
npcFolder.Name = "NPCs"
npcFolder.Parent = root
local stash = Instance.new("Folder") -- NPCs that are "not here right now"
stash.Name = "Level1NPCStash"
stash.Parent = ServerStorage

pcall(function()
	PhysicsService:RegisterCollisionGroup("L1NPC")
end)
pcall(function()
	PhysicsService:CollisionGroupSetCollidable("L1NPC", "L1NPC", false)
end)

local ANIM = {
	walk = "rbxassetid://507777826",
	idle = "rbxassetid://507766388",
	sit = "rbxassetid://2506281703",
}

local function phase()
	return story:GetAttribute("Phase") or "Start"
end
local function serverNow()
	return workspace:GetServerTimeNow()
end
local function listening()
	return (market:GetAttribute("ListeningUntil") or 0) > serverNow()
end
local function blackout()
	return market:GetAttribute("StoreBlackout") == true
end

----------------------------------------------------------------------
-- Avatar sources
----------------------------------------------------------------------

local friendIds, seen = {}, {}
local function addFriendsOf(player)
	task.spawn(function()
		local ok, pages = pcall(function()
			return Players:GetFriendsAsync(player.UserId)
		end)
		if not ok or not pages then
			return
		end
		while #friendIds < MAX_FRIEND_IDS do
			for _, item in pages:GetCurrentPage() do
				if not seen[item.Id] then
					seen[item.Id] = true
					table.insert(friendIds, item.Id)
				end
			end
			if pages.IsFinished then
				break
			end
			local ok2 = pcall(function()
				pages:AdvanceToNextPageAsync()
			end)
			if not ok2 then
				break
			end
		end
	end)
end
Players.PlayerAdded:Connect(addFriendsOf)
for _, p in Players:GetPlayers() do
	addFriendsOf(p)
end

local SKIN = { Color3.fromRGB(234, 196, 160), Color3.fromRGB(204, 142, 105), Color3.fromRGB(160, 104, 72), Color3.fromRGB(110, 70, 50), Color3.fromRGB(255, 224, 189), Color3.fromRGB(245, 205, 48) }
local SHIRT = { Color3.fromRGB(150, 30, 30), Color3.fromRGB(40, 70, 120), Color3.fromRGB(90, 90, 90), Color3.fromRGB(200, 200, 190), Color3.fromRGB(60, 100, 60), Color3.fromRGB(120, 80, 140) }

local function fallbackDescription()
	local d = Instance.new("HumanoidDescription")
	local skin = SKIN[rng:NextInteger(1, #SKIN)]
	d.HeadColor, d.LeftArmColor, d.RightArmColor = skin, skin, skin
	d.TorsoColor = SHIRT[rng:NextInteger(1, #SHIRT)]
	local legs = Color3.fromRGB(rng:NextInteger(20, 70), rng:NextInteger(20, 70), rng:NextInteger(30, 90))
	d.LeftLegColor, d.RightLegColor = legs, legs
	return d
end

local usedIds = {}
local function nextDescription(role)
	-- staff wear the uniform colours over whoever they used to be
	local desc
	for _ = 1, 4 do
		if #friendIds == 0 then
			break
		end
		local i = rng:NextInteger(1, #friendIds)
		local id = friendIds[i]
		if not usedIds[id] then
			usedIds[id] = true
			local ok, d = pcall(function()
				return Players:GetHumanoidDescriptionFromUserId(id)
			end)
			if ok and d then
				desc = d
				break
			end
		end
	end
	desc = desc or fallbackDescription()
	-- keep them ordinary: no emotes, no giant packages, normal proportions
	pcall(function()
		desc.HeightScale, desc.WidthScale, desc.DepthScale, desc.HeadScale = 1, 1, 1, 1
		desc.ProportionScale, desc.BodyTypeScale = 0, 0
	end)
	return desc
end

----------------------------------------------------------------------
-- Building one
----------------------------------------------------------------------

local function loadTrack(humanoid, key)
	local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator", humanoid)
	local a = Instance.new("Animation")
	a.AnimationId = ANIM[key]
	local ok, track = pcall(function()
		return animator:LoadAnimation(a)
	end)
	return if ok then track else nil
end

local function makeNpc(role, cf, region)
	local desc = nextDescription(role)
	local ok, model = pcall(function()
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15, Enum.AssetTypeVerification.Always)
	end)
	if not ok or not model then
		ok, model = pcall(function()
			return Players:CreateHumanoidModelFromDescription(fallbackDescription(), Enum.HumanoidRigType.R15)
		end)
		if not ok or not model then
			return nil
		end
	end
	model.Name = "Shopper"
	for _, d in model:GetDescendants() do
		if d:IsA("BaseScript") then
			d:Destroy()
		end
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local hrp = model:FindFirstChild("HumanoidRootPart")
	if not humanoid or not hrp then
		model:Destroy()
		return nil
	end
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.NameDisplayDistance = 0
	humanoid.BreakJointsOnDeath = false
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	humanoid.MaxHealth, humanoid.Health = math.huge, math.huge
	local mobile = role == "Wanderer" or role == "Patrol"
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.CollisionGroup = "L1NPC"
			p.CanTouch = false
			if not mobile then
				p.CanCollide = false
			end
		end
	end
	hrp.Anchored = not mobile
	model:SetAttribute("NPCRole", role)
	model:SetAttribute("Region", region or "")
	model:SetAttribute("Seed", rng:NextInteger(1, 1e6))
	if role == "Patrol" then
		-- the uniform: a red vest over whatever they came in wearing
		local torso = model:FindFirstChild("UpperTorso")
		if torso then
			local vest = Instance.new("Part")
			vest.Name = "Vest"
			vest.Size = torso.Size + Vector3.new(0.12, -0.1, 0.12)
			vest.Color = Color3.fromRGB(176, 26, 30)
			vest.Material = Enum.Material.Fabric
			vest.CanCollide, vest.CanQuery, vest.CanTouch, vest.Massless = false, false, false, true
			vest.CFrame = torso.CFrame
			local w = Instance.new("WeldConstraint")
			w.Part0, w.Part1 = vest, torso
			w.Parent = vest
			vest.Parent = model
		end
		local head = model:FindFirstChild("Head")
		if head then
			local torch = Instance.new("SpotLight")
			torch.Name = "Torch"
			torch.Angle = 40
			torch.Range = 34
			torch.Brightness = 3
			torch.Color = Color3.fromRGB(255, 240, 210)
			torch.Face = Enum.NormalId.Front
			torch.Shadows = true
			torch.Enabled = false
			torch.Parent = head
		end
	end
	-- R15 hip height: place feet on the floor
	local hip = humanoid.HipHeight + hrp.Size.Y / 2
	model:PivotTo(CFrame.new(cf.Position.X, F + hip, cf.Position.Z) * cf.Rotation)
	model.Parent = npcFolder
	if mobile then
		pcall(function()
			hrp:SetNetworkOwner(nil)
		end)
		humanoid.WalkSpeed = if role == "Patrol" then 7 else rng:NextNumber(4.5, 6.5)
	end
	local tracks = { idle = loadTrack(humanoid, "idle"), walk = loadTrack(humanoid, "walk"), sit = if role == "Sitter" then loadTrack(humanoid, "sit") else nil }
	if role == "Sitter" and tracks.sit then
		tracks.sit.Looped = true
		tracks.sit:Play(0)
		model:PivotTo(model:GetPivot() - Vector3.new(0, 1.1, 0))
	elseif tracks.idle then
		tracks.idle.Looped = true
		tracks.idle:Play()
		if role == "Starer" or role == "Watcher" then
			tracks.idle:AdjustSpeed(0) -- perfectly, unnaturally still
		end
	end
	return { model = model, humanoid = humanoid, hrp = hrp, role = role, region = region, tracks = tracks }
end

----------------------------------------------------------------------
-- Placement
----------------------------------------------------------------------

local function spotsIn(region)
	local list = {}
	for _, s in spotsFolder:GetChildren() do
		if region == nil or s:GetAttribute("Region") == region then
			table.insert(list, s)
		end
	end
	return list
end
local taken = {}
local function freeSpot(region)
	local list = spotsIn(region)
	for _ = 1, 12 do
		local s = list[rng:NextInteger(1, #list)]
		if s and not taken[s] then
			taken[s] = true
			return s
		end
	end
	return list[1]
end
local function facing(pos, yaw)
	return CFrame.new(pos) * CFrame.Angles(0, yaw or rng:NextNumber(0, math.pi * 2), 0)
end

-- food court chairs: find the dining chairs in the store fixtures
local function chairSeats(max)
	local seats = {}
	local fixtures = workspace:FindFirstChild("KostcoEnvironment") and workspace.KostcoEnvironment.Market:FindFirstChild("Fixtures")
	if not fixtures then
		return seats
	end
	for _, d in fixtures:GetDescendants() do
		if #seats >= max then
			break
		end
		if (d:IsA("Model") or d:IsA("BasePart")) and d.Name:find("Dining side chair") then
			local cf, size
			if d:IsA("Model") then
				cf, size = d:GetBoundingBox()
			else
				cf, size = d.CFrame, d.Size
			end
			if size.Y < 6 then
				table.insert(seats, cf)
			end
		end
	end
	return seats
end

local npcs = {}
local PLAN = {
	{ "Wanderer", "GROCERY AISLES" }, { "Wanderer", "BULK WAREHOUSE" }, { "Wanderer", "SEASONAL & BULK" }, { "Wanderer", "FROZEN FOODS" },
	{ "Starer", "HOUSEHOLD" }, { "Starer", "HOUSEHOLD" }, { "Starer", "GROCERY AISLES" },
	{ "Peeker", "GROCERY AISLES" }, { "Peeker", "BULK WAREHOUSE" },
	{ "Watcher", "BULK WAREHOUSE" }, { "Watcher", "SEASONAL & BULK" },
	{ "Glitch", "BACK STORAGE" }, { "Glitch", "SEASONAL & BULK" },
	{ "Survivor", "SEASONAL & BULK" },
	{ "Patrol", "STAFF" },
}

local function spawnAll()
	-- wait briefly for friend lists so the first shoppers can be people you know
	local t0 = os.clock()
	while #friendIds < 8 and os.clock() - t0 < 8 do
		task.wait(0.5)
	end
	for _, entry in PLAN do
		local role, region = entry[1], entry[2]
		local cf
		if role == "Patrol" then
			cf = facing(Vector3.new(334, F, -90), math.pi / 2)
		else
			local s = freeSpot(region)
			cf = if s then facing(s.Position) else nil
		end
		if cf then
			local n = makeNpc(role, cf, region)
			if n then
				table.insert(npcs, n)
				if role == "Glitch" then
					-- push it partly into the nearest shelf or wall
					local params = RaycastParams.new()
					params.FilterDescendantsInstances = { npcFolder }
					params.FilterType = Enum.RaycastFilterType.Exclude
					local best
					for a = 0, 7 do
						local dir = Vector3.new(math.cos(a * math.pi / 4), 0, math.sin(a * math.pi / 4))
						local hit = workspace:Raycast(n.hrp.Position, dir * 14, params)
						if hit and (not best or hit.Distance < best.Distance) then
							best = hit
						end
					end
					if best then
						local p = best.Position + (n.hrp.Position - best.Position).Unit * -0.6
						n.model:PivotTo(CFrame.lookAt(Vector3.new(p.X, n.hrp.Position.Y, p.Z), Vector3.new(best.Position.X, n.hrp.Position.Y, best.Position.Z) - best.Normal))
					end
				end
			end
		end
		task.wait(0.2)
	end
	-- seated shoppers face the nearest table (a random facing put their knees through it)
	local tables = {}
	local fixtures = workspace:FindFirstChild("KostcoEnvironment") and workspace.KostcoEnvironment.Market:FindFirstChild("Fixtures")
	if fixtures then
		for _, d in fixtures:GetDescendants() do
			if d:IsA("Model") and (d.Name:find("Dining set") or d.Name:find("dining")) and not d.Name:find("chair") then
				table.insert(tables, (d:GetBoundingBox()).Position)
			end
		end
	end
	for i, seat in chairSeats(3) do
		local p = seat.Position
		local best, bd = nil, 9
		for _, t in tables do
			local d = Vector3.new(t.X - p.X, 0, t.Z - p.Z).Magnitude
			if d < bd and d > 0.5 then
				best, bd = t, d
			end
		end
		local facing = if best then CFrame.lookAt(p, Vector3.new(best.X, p.Y, best.Z)) else seat
		local n = makeNpc("Sitter", CFrame.new(p) * facing.Rotation, "FOOD COURT")
		if n then
			table.insert(npcs, n)
		end
		task.wait(0.2)
	end
end

----------------------------------------------------------------------
-- Behaviour
----------------------------------------------------------------------

local agent = { AgentRadius = 2, AgentHeight = 5, AgentCanJump = false, WaypointSpacing = 6 }
local patrolPoints = {}
do
	local block = root:FindFirstChild("StaffBlock")
	if block then
		for _, d in block:GetDescendants() do
			if d:IsA("BasePart") and d:GetAttribute("PatrolRoute") == "StaffHall" then
				table.insert(patrolPoints, d)
			end
		end
		table.sort(patrolPoints, function(a, b)
			return a:GetAttribute("Order") < b:GetAttribute("Order")
		end)
	end
end

local function walkTo(n, target)
	local path = PathfindingService:CreatePath(agent)
	local ok = pcall(function()
		path:ComputeAsync(n.hrp.Position, target)
	end)
	if not ok or path.Status ~= Enum.PathStatus.Success then
		return false
	end
	if n.tracks.walk and not n.tracks.walk.IsPlaying then
		n.tracks.walk.Looped = true
		n.tracks.walk:Play(0.3)
	end
	for _, wp in path:GetWaypoints() do
		if not n.model.Parent or n.model.Parent ~= npcFolder then
			break
		end
		while listening() and n.model.Parent == npcFolder do
			n.humanoid:Move(Vector3.zero)
			if n.tracks.walk then
				n.tracks.walk:AdjustSpeed(0)
			end
			task.wait(0.25)
		end
		if n.tracks.walk then
			n.tracks.walk:AdjustSpeed(n.humanoid.WalkSpeed / 12)
		end
		n.humanoid:MoveTo(wp.Position)
		local reached = n.humanoid.MoveToFinished:Wait()
		if not reached then
			break
		end
	end
	if n.tracks.walk then
		n.tracks.walk:Stop(0.4)
	end
	return true
end

local function runWanderer(n)
	while n.model.Parent do
		if QUIET[phase()] or blackout() then
			-- in the dark (and during the story's big moments) the shoppers are simply... not there
			if n.model.Parent == npcFolder then
				n.model.Parent = stash
			end
			task.wait(2)
		else
			if n.model.Parent == stash then
				n.model.Parent = npcFolder
			end
			local list = spotsIn(n.region)
			local s = list[rng:NextInteger(1, #list)]
			if s then
				walkTo(n, s.Position + Vector3.new(rng:NextNumber(-2, 2), 0, rng:NextNumber(-2, 2)))
			end
			-- browse a while, facing a shelf
			task.wait(rng:NextNumber(4, 12))
		end
	end
end

local function runPatrol(n)
	local i = 1
	local torch = n.model:FindFirstChild("Torch", true)
	while n.model.Parent do
		if QUIET[phase()] then
			n.model.Parent = stash
			task.wait(2)
		else
			if n.model.Parent == stash then
				n.model.Parent = npcFolder
			end
			if torch then
				torch.Enabled = blackout()
			end
			local p = patrolPoints[i]
			if p then
				walkTo(n, p.Position)
				i = i % #patrolPoints + 1
			end
			task.wait(rng:NextNumber(1, 3))
		end
	end
end

local function nearestPlayer(pos)
	local best, bd
	for _, p in Players:GetPlayers() do
		local c = p.Character
		local r = c and c:FindFirstChild("HumanoidRootPart")
		if r and not p:GetAttribute("InDimension") then
			local d = (r.Position - pos).Magnitude
			if not bd or d < bd then
				best, bd = r, d
			end
		end
	end
	return best, bd or math.huge
end

-- the survivor: during an outage it is always somewhere behind you
local function runSurvivor(n)
	local home = n.model:GetPivot()
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Talk"
	prompt.ObjectText = "Shopper?"
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = n.hrp
	prompt.Triggered:Connect(function(player)
		player:SetAttribute("SurvivorTalks", (player:GetAttribute("SurvivorTalks") or 0) + 1)
		player:SetAttribute("SurvivorTalkAt", serverNow())
	end)
	while n.model.Parent do
		task.wait(3)
		if QUIET[phase()] then
			n.model.Parent = stash
		elseif blackout() then
			n.model.Parent = npcFolder
			local r = nearestPlayer(n.hrp.Position)
			if r and rng:NextNumber() < 0.35 then
				-- 18-26 studs behind whoever is closest, on the floor, facing them
				local back = -r.CFrame.LookVector
				local pos = r.Position + back * rng:NextNumber(18, 26)
				local params = RaycastParams.new()
				params.FilterType = Enum.RaycastFilterType.Exclude
				params.FilterDescendantsInstances = { npcFolder, r.Parent }
				local clear = workspace:Raycast(r.Position, pos - r.Position, params) == nil
				local floor = workspace:Raycast(pos + Vector3.new(0, 4, 0), Vector3.new(0, -8, 0), params)
				if clear and floor then
					local y = n.hrp.Position.Y
					n.model:PivotTo(CFrame.lookAt(Vector3.new(pos.X, y, pos.Z), Vector3.new(r.Position.X, y, r.Position.Z)))
				end
			end
		else
			n.model.Parent = npcFolder
			if (n.model:GetPivot().Position - home.Position).Magnitude > 1 then
				local _, d = nearestPlayer(n.hrp.Position)
				if d > 50 then
					n.model:PivotTo(home) -- back where it was, as if it never moved
				end
			end
		end
	end
end

-- the still ones: in the dark more of them appear; every few minutes one turns up somewhere impossible
local IMPOSSIBLE = {
	CFrame.new(-55, F, 60), -- in the storage room doorway
	CFrame.new(54, F + 20.6, -6), -- on top of the ceiling beams (Level1Client crouches it)
	CFrame.new(444, F, -97.5), -- behind the cold storage frosted glass
	CFrame.new(160, F, -112), -- next to the vending machine
	CFrame.new(-30, F, -150), -- in the cold room
}
local function relocateOne()
	local pool = {}
	for _, n in npcs do
		if (n.role == "Starer" or n.role == "Watcher" or n.role == "Glitch") and n.model.Parent == npcFolder then
			local _, d = nearestPlayer(n.hrp.Position)
			if d > 60 then
				table.insert(pool, n)
			end
		end
	end
	if #pool == 0 then
		return
	end
	local n = pool[rng:NextInteger(1, #pool)]
	local target = IMPOSSIBLE[rng:NextInteger(1, #IMPOSSIBLE)]
	local _, d = nearestPlayer(target.Position)
	if d < 40 then
		return -- never pop in while someone is looking that way
	end
	if not n.home then
		n.home = n.model:GetPivot()
	end
	local hip = n.humanoid.HipHeight + n.hrp.Size.Y / 2
	n.model:PivotTo(CFrame.new(target.Position + Vector3.new(0, hip, 0)) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0))
	n.model:SetAttribute("Impossible", true)
	task.delay(rng:NextNumber(70, 140), function()
		if n.home and n.model.Parent then
			local _, d2 = nearestPlayer(n.hrp.Position)
			if d2 > 40 then
				n.model:PivotTo(n.home)
				n.model:SetAttribute("Impossible", nil)
			end
		end
	end)
end

task.spawn(function()
	spawnAll()
	for _, n in npcs do
		if n.role == "Wanderer" then
			task.spawn(runWanderer, n)
		elseif n.role == "Patrol" then
			task.spawn(runPatrol, n)
		elseif n.role == "Survivor" then
			task.spawn(runSurvivor, n)
		end
	end
	while true do
		task.wait(rng:NextNumber(110, 200))
		if not QUIET[phase()] then
			pcall(relocateOne)
		end
	end
end)

-- the cutscene and the chase have no audience
story:GetAttributeChangedSignal("Phase"):Connect(function()
	local quiet = QUIET[phase()]
	for _, n in npcs do
		if n.role ~= "Wanderer" and n.role ~= "Patrol" and n.role ~= "Survivor" then
			n.model.Parent = if quiet then stash else npcFolder
		end
	end
end)
