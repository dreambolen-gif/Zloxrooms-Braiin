local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local PathfindingService = game:GetService("PathfindingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local level = ReplicatedStorage:WaitForChild("Level0")
local remotes = level:WaitForChild("Remotes")
local signal = Instance.new("RemoteEvent")
signal.Name = "SmilerSignal"
signal.Parent = remotes
local folder = Instance.new("Folder")
folder.Name = "Level0Smilers"
folder.Parent = workspace
local rng = Random.new()
local actors, gaze = {}, {}
local activeUntil, eventNumber = 0, 0
local LOOK_RANGE = 100
local loopBounds
local function now() return workspace:GetServerTimeNow() end
local function flat(v) return Vector3.new(v.X, 0, v.Z) end

local function living(p)
	local c = p.Character
	local r = c and c:FindFirstChild("HumanoidRootPart")
	local h = c and c:FindFirstChildOfClass("Humanoid")
	local head = c and c:FindFirstChild("Head")
	if r and h and head and h.Health > 0 and not c:GetAttribute("Hidden") and not p:GetAttribute("Spectating") then
		return { player = p, character = c, root = r, hum = h, head = head }
	end
end

local function loopRoom()
	local world = workspace:FindFirstChild("Level0World")
	local annex = world and world:FindFirstChild("Annex")
	return annex and annex:FindFirstChild("LoopHall")
end

local function area(v)
	local p = v.root.Position
	if p.X > -150 and p.X < 1600 and p.Z > -600 and p.Z < 1250 and p.Y > -8 and p.Y < 38 then return "main" end
	local hall = loopRoom()
	if hall then
		if not loopBounds or loopBounds.model ~= hall then
			local cf, size = hall:GetBoundingBox()
			loopBounds = {model=hall,cf=cf,half=size/2}
		end
		local q = loopBounds.cf:PointToObjectSpace(p)
		local half = loopBounds.half
		if math.abs(q.X) < half.X and math.abs(q.Z) < half.Z and math.abs(q.Y) < half.Y + 2 then return "loop" end
	end
end

local function candidates(wanted)
	local list = {}
	for _, p in Players:GetPlayers() do
		local v = living(p)
		if v then
			local zone = area(v)
			if zone and (not wanted or zone == wanted) then table.insert(list, v) end
		end
	end
	return list
end

local function rayParams()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	local ignored = { folder }
	for _, p in Players:GetPlayers() do
		if p.Character then table.insert(ignored, p.Character) end
	end
	params.FilterDescendantsInstances = ignored
	return params
end

signal.OnServerEvent:Connect(function(p, direction)
	if typeof(direction) ~= "Vector3" or math.abs(direction.Magnitude - 1) > 0.03 or direction.Magnitude ~= direction.Magnitude then return end
	local t = now()
	if gaze[p] and t - gaze[p].at < 0.13 then return end
	gaze[p] = { direction = direction, at = t }
end)
Players.PlayerRemoving:Connect(function(p) gaze[p] = nil end)

local function looking(v, point, params, threshold)
	local delta = point - v.head.Position
	if delta.Magnitude < 0.05 or delta.Magnitude > LOOK_RANGE then return false end
	local aim = gaze[v.player]
	local heading = if aim and now() - aim.at < 0.65 then aim.direction else v.head.CFrame.LookVector
	return heading:Dot(delta.Unit) >= threshold and not workspace:Raycast(v.head.Position, delta, params)
end

local function findSpot(v, kind, params)
	local eye = v.head.Position
	local forward = flat(v.root.CFrame.LookVector)
	if forward.Magnitude < 0.1 then forward = Vector3.zAxis else forward = forward.Unit end
	for i = 1, 24 do
		local yaw = if i <= 8 then rng:NextNumber(-0.7, 0.7) else rng:NextNumber(-math.pi, math.pi)
		local direction = CFrame.Angles(0, yaw, 0):VectorToWorldSpace(forward)
		local ray = workspace:Raycast(eye, direction * 65, params)
		if kind == "wall" and ray and ray.Distance > 9 and math.abs(ray.Normal.Y) < 0.2 then
			return ray.Position + ray.Normal * 0.3
		end
		if kind ~= "wall" then
			local room = if ray then ray.Distance - 2 else 52
			if room >= 13 then
				local candidate = eye + direction * rng:NextNumber(11, math.min(47, room))
				local ground = workspace:Raycast(candidate + Vector3.yAxis * 1.7, -Vector3.yAxis * 9, params)
				if ground and ground.Normal.Y > 0.8 and math.abs(ground.Position.Y - v.root.Position.Y) < 6 then
					return ground.Position + Vector3.yAxis * rng:NextNumber(4.3, 5.3)
				end
			end
		end
	end
end

local function dissolve(actor)
	actors[actor.part] = nil
	actor.part:Destroy()
end

local function spawn(v, kind, duration, zone, debugPosition)
	local count = 0
	for _, actor in actors do
		count += 1
		if actor.target == v.player and actor.kind == kind then return end
	end
	if count >= 7 then return end
	local point = debugPosition or findSpot(v, kind, rayParams())
	if not point then return end
	local part = Instance.new("Part")
	part.Name = "Smiler"
	part.Size = Vector3.one
	part.Position = point
	part.Transparency = 1
	part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery = true, false, false, false
	part:SetAttribute("Kind", kind)
	part:SetAttribute("Lit", true)
	part:SetAttribute("Born", now())
	part.Parent = folder
	actors[part] = {
		part = part, kind = kind, target = v.player, zone = zone, born = now(),
		expires = now() + duration, nextPath = 0, speed = rng:NextNumber(2.6, 3.35),
	}
	return part
end

local function moveFollower(actor, v, params, dt)
	local point = actor.part.Position
	local delta = flat(v.head.Position - point)
	if delta.Magnitude < 0.25 then return end
	local toward = delta.Unit
	if workspace:Raycast(point, v.head.Position - point, params) then
		if not actor.planning and now() >= actor.nextPath then
			actor.nextPath = now() + 2.8
			actor.planning = true
			task.spawn(function()
				local path = PathfindingService:CreatePath({AgentRadius = 1.25, AgentHeight = 4, AgentCanJump = false})
				local ok = pcall(function() path:ComputeAsync(point - Vector3.yAxis * 3.3, v.root.Position) end)
				if ok and path.Status == Enum.PathStatus.Success then
					actor.route = path:GetWaypoints()
					actor.routeIndex = 2
				else
					actor.route = nil
				end
				path:Destroy()
				actor.planning = false
			end)
		end
		local waypoint = actor.route and actor.route[actor.routeIndex]
		if not waypoint then return end
		local change = flat(waypoint.Position - point)
		if change.Magnitude < 1.3 then actor.routeIndex += 1; return end
		toward = change.Unit
	end
	local move = toward * math.min(delta.Magnitude, actor.speed * dt)
	if workspace:Raycast(point, toward * (move.Magnitude + 0.5), params) then return end
	local floor = workspace:Raycast(point + move, -Vector3.yAxis * 7.5, params)
	if floor and floor.Normal.Y > 0.75 then
		actor.part.Position = Vector3.new(point.X + move.X, floor.Position.Y + 4.8, point.Z + move.Z)
	end
end

local function strike(v, kind, lethal)
	if v.character:FindFirstChildOfClass("ForceField") then return end
	signal:FireClient(v.player, "scare", kind)
	if lethal then
		task.delay(0.43, function()
			if v.hum.Parent and v.player.Character == v.character and not v.character:FindFirstChildOfClass("ForceField")
				and activeUntil > now() then v.hum.Health = 0 end
		end)
	end
end

local function update(actor, params, dt)
	local t = now()
	local v = living(actor.target)
	if not v or area(v) ~= actor.zone or t >= actor.expires then dissolve(actor); return end
	local point, kind = actor.part.Position, actor.kind
	local dist = (v.head.Position - point).Magnitude
	if dist > 125 then dissolve(actor); return end
	local seen = looking(v, point, params, 0.71)
	if kind == "ambush" then
		if t - actor.born > 1.3 then strike(v, "smiler", false); dissolve(actor) end
		return
	end
	if kind == "phase" then
		local age = t - actor.born
		local lit = age < 1.05 or (age > 2.15 and age < 4.0) or age > 5.4
		if actor.part:GetAttribute("Lit") ~= lit then
			actor.part:SetAttribute("Lit", lit)
			if lit and not workspace:Raycast(point, Vector3.new(0, -7, 0), params) then dissolve(actor); return end
			if not lit and not actor.slipped then
				actor.slipped = true
				local heading = flat(point - v.head.Position)
				local cross = if heading.Magnitude > 0.1 then heading.Unit else Vector3.zAxis
				local barrier = workspace:Raycast(point, cross * 9, params)
				if barrier and math.abs(barrier.Normal.Y) < 0.25 then
					for step = 2, 12, 2 do
						local far = barrier.Position + cross * step
						local ground = workspace:Raycast(far, -Vector3.yAxis * 7, params)
						if ground and ground.Normal.Y > .75 then
							actor.part.Position = ground.Position + Vector3.yAxis * 4.8
							break
						end
					end
				end
			end
		end
	end
	-- The cone is checked from the character and the server validates line of sight.
	for _, other in Players:GetPlayers() do
		local w = living(other)
		if w and w.character:GetAttribute("Flashlight") and (w.head.Position - point).Magnitude <= 37
			and actor.part:GetAttribute("Lit") and looking(w, point, params, 0.92) then
			if kind == "lightShy" or kind == "wall" then dissolve(actor); return end
			local untilTime = w.character:GetAttribute("FlashlightCutUntil") or 0
			if untilTime <= t then
				w.character:SetAttribute("FlashlightCutUntil", t + 4.5)
				w.character:SetAttribute("Flashlight", false)
				local lamp = w.head:FindFirstChild("Flashlight")
				if lamp then lamp.Enabled = false end
			end
		end
	end
	if kind == "hall" then
		if seen then actor.seenAt = t end
		if dist < 10 or (actor.seenAt and t - actor.seenAt > 0.8) then dissolve(actor) end
	elseif kind == "stalk" then
		if dist < 8 and seen then dissolve(actor); return end
		if dist < 3.35 and not workspace:Raycast(point, v.head.Position - point, params) then
			strike(v, "smiler", activeUntil > t)
			dissolve(actor)
		else
			moveFollower(actor, v, params, dt)
		end
	elseif dist < 7.5 then
		dissolve(actor)
	end
end

local function active()
	return activeUntil > now()
end

local function finish()
	activeUntil = 0
	level:SetAttribute("LongBlackoutUntil", nil)
	for _, actor in actors do
		if actor.zone == "main" or actor.fromBlackout then dissolve(actor) end
	end
end

local function queueWave(epoch, delay, kind)
	task.delay(delay, function()
		if epoch ~= eventNumber or not active() then return end
		local pool = candidates()
		if #pool == 0 then return end
		local v = pool[rng:NextInteger(1, #pool)]
		if kind == "wanderer" then
			local debugHook = ServerStorage:FindFirstChild("Level0EntityDebug")
			if debugHook then
				local added = debugHook:Invoke("angel", "normal", v.player, true)
				if added then
					task.wait(2.2)
					local chosen = living(v.player)
					if chosen and epoch == eventNumber and active() then strike(chosen,"wanderer",false) end
				end
			end
		else
			local part = spawn(v, kind, rng:NextNumber(11, 24), area(v))
			if part then actors[part].fromBlackout = true end
		end
	end)
end

local function start()
	if active() or #candidates() == 0 then return false end
	for _, mimic in CollectionService:GetTagged("Mimic") do
		if mimic:GetAttribute("Mood") == "grab" then return false end
	end
	for _, scrap in CollectionService:GetTagged("ScrapMonster") do
		if scrap:GetAttribute("State") == "Kill" then return false end
	end
	eventNumber += 1
	activeUntil = now() + 120
	level:SetAttribute("LongBlackoutUntil", activeUntil)
	level:SetAttribute("PowerWarning", nil)
	local deck = { "stare", "stalk", "phase", "hall", "lightShy" }
	for i = #deck, 2, -1 do
		local j = rng:NextInteger(1, i)
		deck[i], deck[j] = deck[j], deck[i]
	end
	for phase = 1, rng:NextInteger(3, 5) do
		queueWave(eventNumber, 7 + (phase - 1) * 19 + rng:NextNumber(0, 6), deck[phase])
	end
	if rng:NextNumber() < 0.28 then
		queueWave(eventNumber, rng:NextNumber(48, 108), if rng:NextNumber() < 0.66 then "ambush" else "wanderer")
	end
	return true
end

local function localLoopDark(hall, pool)
	local lights = {}
	for _, item in hall:GetDescendants() do
		if item:IsA("BasePart") and item.Name == "LoopLight" then table.insert(lights, item) end
	end
	table.sort(lights, function(a, b) return (a.Position - pool[1].root.Position).Magnitude < (b.Position - pool[1].root.Position).Magnitude end)
	local saved = {}
	for i = 2, math.min(#lights, rng:NextInteger(5, 9)) do
		local tube = lights[i]
		local source = tube:FindFirstChildWhichIsA("Light")
		if source then
			table.insert(saved, { tube, tube.Material, source, source.Enabled })
			tube.Material = Enum.Material.SmoothPlastic
			source.Enabled = false
		end
	end
	local duration = rng:NextNumber(16, 25)
	spawn(pool[1], if rng:NextNumber()<0.5 then "hall" else "phase", duration, "loop")
	task.delay(duration, function()
		for _, entry in saved do
			if entry[1].Parent then entry[1].Material, entry[3].Enabled = entry[2], entry[4] end
		end
	end)
end

level:GetAttributeChangedSignal("ForceLongBlackout"):Connect(function()
	if level:GetAttribute("ForceLongBlackout") then
		level:SetAttribute("ForceLongBlackout", nil)
		start()
	end
end)
level:GetAttributeChangedSignal("BlackoutStart"):Connect(function()
	if not active() and level:GetAttribute("BlackoutStart") and rng:NextNumber() < 0.035 then
		local pool = candidates("main")
		if #pool > 0 then spawn(pool[rng:NextInteger(1,#pool)], "wall", 8.5, "main") end
	end
end)
local events = ServerStorage:WaitForChild("Level0Events")
events:WaitForChild("LevelRestart").Event:Connect(function()
	eventNumber += 1
	finish()
	for _, actor in actors do dissolve(actor) end
end)

if RunService:IsStudio() then
	local debug = Instance.new("BindableFunction")
	debug.Name = "SmilerStudio"
	debug.OnInvoke = function(action, target, kind, point)
		if action == "finish" then finish(); return true end
		if action == "start" then return start() end
		if action == "loop" then
			local pool, hall = candidates("loop"), loopRoom()
			if hall and #pool > 0 then localLoopDark(hall, pool); return true end
			return false
		end
		local v = target and living(target)
		if action == "spawn" and v then return spawn(v, kind, 30, area(v), point) end
	end
	debug.Parent = ServerStorage
end

task.spawn(function()
	while true do
		task.wait(120)
		local startAt = level:GetAttribute("BlackoutStart") or 0
		local length = level:GetAttribute("BlackoutLength") or 0
		if level:GetAttribute("WorldBuilt") and not active() and now() >= startAt + length
			and rng:NextNumber() < 0.12 then start() end
	end
end)

task.spawn(function()
	while true do
		task.wait(rng:NextNumber(44, 72))
		local pool, hall = candidates("loop"), loopRoom()
		if hall and #pool > 0 and rng:NextNumber() < 0.46 then localLoopDark(hall, pool) end
	end
end)

while true do
	local dt = math.min(task.wait(0.13), 0.28)
	if activeUntil > 0 and not active() then finish() end
	if next(actors) then
		local params = rayParams()
		for _, actor in actors do update(actor, params, dt) end
	end
end
