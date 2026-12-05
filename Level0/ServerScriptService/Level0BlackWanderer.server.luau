-- The Black Wanderer. One at a time, each visit rolls a behavior and a size:
-- passive (30% scare if approached), vanishing, weeping angel (hums only unseen), hostile.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PathfindingService = game:GetService("PathfindingService")
local RunService = game:GetService("RunService")
local Entities = ReplicatedStorage:WaitForChild("Level0Entities")
local level0 = ReplicatedStorage:WaitForChild("Level0")
local scare = Entities:WaitForChild("Scare")
local screams = ReplicatedStorage:WaitForChild("ScrapMonster"):WaitForChild("Sounds")
local HUM = "rbxassetid://126716121470722"
local rng = Random.new()
local actors = workspace:FindFirstChild("Level0Actors") or Instance.new("Folder")
actors.Name = "Level0Actors"
actors.Parent = workspace
local current = nil

local function flat(v) return Vector3.new(v.X, 0, v.Z) end

local function live(p)
	local ch = p and p.Character
	local h = ch and ch:FindFirstChildOfClass("Humanoid")
	local r = ch and ch:FindFirstChild("HumanoidRootPart")
	local head = ch and ch:FindFirstChild("Head")
	if h and r and head and h.Health > 0 and r.Position.Y < 40 and r.Position.Y > -5 then
		return { player = p, character = ch, humanoid = h, root = r, head = head }
	end
end

local function rayParams()
	local list = { actors }
	for _, p in Players:GetPlayers() do if p.Character then table.insert(list, p.Character) end end
	local rp = RaycastParams.new()
	rp.FilterDescendantsInstances = list
	rp.FilterType = Enum.RaycastFilterType.Exclude
	return rp
end

local function clear(from, to, rp)
	return workspace:Raycast(from, to - from, rp) == nil
end

local function seenBy(v, point, rp)
	local d = point - v.head.Position
	if d.Magnitude < 0.1 or v.head.CFrame.LookVector:Dot(d.Unit) < 0.62 then return false end
	return clear(v.head.Position, point, rp)
end

local function anyoneSees(point, rp)
	for _, p in Players:GetPlayers() do
		local v = live(p)
		if v and seenBy(v, point, rp) then return true end
	end
	return false
end

local function openFloor(x, z)
	local p = Vector3.new(x, 5, z)
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Include
	op.FilterDescendantsInstances = { workspace.Map }
	for _, h in workspace:GetPartBoundsInBox(CFrame.new(p), Vector3.new(4, 7, 4), op) do
		if h.CanCollide and h.Size.Y > 3 then return nil end
	end
	local down = workspace:Raycast(p, Vector3.new(0, -9, 0), rayParams())
	if down and down.Position.Y < 1.2 then return Vector3.new(x, down.Position.Y, z) end
end

local function spot(v, minD, maxD, wantHidden, rp)
	for _ = 1, 44 do
		local a = rng:NextNumber(0, math.pi * 2)
		local d = rng:NextNumber(minD, maxD)
		local q = openFloor(v.root.Position.X + math.cos(a) * d, v.root.Position.Z + math.sin(a) * d)
		if q then
			local hidden = not clear(v.head.Position, q + Vector3.new(0, 5, 0), rp)
			if hidden == wantHidden then return q end
		end
	end
end

local function make(scale)
	local m = Entities.Wanderer:Clone()
	m:ScaleTo(scale)
	m.Name = "BlackWanderer"
	local hum = Instance.new("Sound")
	hum.Name = "Hum"
	hum.SoundId = HUM
	hum.Looped = true
	hum.Volume = 0.75
	hum.RollOffMode = Enum.RollOffMode.InverseTapered
	hum.RollOffMinDistance = 10
	hum.RollOffMaxDistance = 95
	hum.Parent = m.Body
	return m, hum
end

local function place(m, floor, target, scale, lean)
	local h = m.Body.Size.Y
	local c = floor + Vector3.new(0, h / 2, 0)
	local to = flat(target - c)
	local look = if to.Magnitude > 0.1 then to.Unit else Vector3.zAxis
	m:PivotTo(CFrame.lookAt(c, c + look))
	m:SetAttribute("Peek", lean or 0)
end

local function stinger(m, name)
	local s = screams:FindFirstChild(name)
	if s then
		s = s:Clone(); s.Volume = 1.1; s.Parent = m.Body; s:Play()
	end
end

local function scareVictim(m, v, lethal)
	if v.character:GetAttribute("Hidden") then return false end
	local front = v.root.CFrame.LookVector
	local p = flat(v.root.Position + front * 5.5) + Vector3.new(0, m.Body.Position.Y, 0)
	m:PivotTo(CFrame.lookAt(p, Vector3.new(v.root.Position.X, p.Y, v.root.Position.Z)))
	m:SetAttribute("Lunge", true)
	scare:FireClient(v.player, m, "Jumpscare")
	task.wait(0.75)
	if lethal and v.humanoid.Parent and v.humanoid.Health > 0 then v.humanoid.Health = 0 end
	return true
end

local behaviors = {}

local function fadeOut(m)
	local TweenService = game:GetService("TweenService")
	for _, p in m:GetChildren() do
		if p:IsA("BasePart") then
			TweenService:Create(p, TweenInfo.new(0.4), { Transparency = 1 }):Play()
		end
	end
	local hum = m.Body:FindFirstChild("Hum")
	if hum then hum:Stop() end
	task.wait(0.42)
end

local function nearestDistance(m)
	local best = math.huge
	for _, p in Players:GetPlayers() do
		local x = live(p)
		if x then best = math.min(best, flat(x.root.Position - m.Body.Position).Magnitude) end
	end
	return best
end

-- Passive: stands and stares. Get close and it has a 30% chance to scare you; otherwise it's gone.
function behaviors.passive(m, hum, v, scale)
	if rng:NextNumber() < 0.5 then hum:Play() end
	local t0 = os.clock()
	while os.clock() - t0 < 40 do
		v = live(v.player)
		if not v then return end
		if flat(v.root.Position - m.Body.Position).Magnitude < 9 + 3 * scale then
			if rng:NextNumber() < 0.3 and scareVictim(m, v, false) then
				task.wait(0.5)
			end
			fadeOut(m)
			return
		end
		task.wait(0.12)
	end
	fadeOut(m)
end

-- Disappearing: hums until you look at it and away again, or until you walk up to it.
function behaviors.vanish(m, hum, v, scale)
	hum:Play()
	local seen, lost, t0 = false, 0, os.clock()
	while os.clock() - t0 < 40 do
		local rp = rayParams()
		if nearestDistance(m) < 9 + 3 * scale then break end
		local c = m.Body.Position
		if anyoneSees(m.UpperTeeth.Position, rp) or anyoneSees(c, rp) then
			seen, lost = true, 0
		elseif seen then
			lost += 0.1
			if lost >= 0.35 then break end
		end
		task.wait(0.1)
	end
	fadeOut(m)
end

-- The weeping angel follows a real walking route to its target (PathfindingService) and only ever
-- reappears ON that route, a few studs further along, so it rounds corners and doorways instead of
-- getting pinned against the nearest wall. Every jump spot must be unseen by everyone.
local anglePath = PathfindingService:CreatePath({ AgentRadius = 2, AgentHeight = 6, AgentCanJump = false, WaypointSpacing = 3 })

local function routeTo(from, to)
	local ok = pcall(function() anglePath:ComputeAsync(from + Vector3.new(0, 3, 0), to) end)
	if not ok or anglePath.Status ~= Enum.PathStatus.Success then return nil end
	local wps = anglePath:GetWaypoints()
	local pts, total = { wps[1].Position }, 0
	for i = 2, #wps do
		total += flat(wps[i].Position - wps[i - 1].Position).Magnitude
		pts[i] = wps[i].Position
	end
	return pts, total
end

-- the point `distance` studs along the route
local function along(pts, distance)
	local walked = 0
	for i = 2, #pts do
		local seg = pts[i] - pts[i - 1]
		local len = flat(seg).Magnitude
		if len > 0 and walked + len >= distance then
			return pts[i - 1] + seg * ((distance - walked) / len), pts[math.min(i + 1, #pts)]
		end
		walked += len
	end
	return pts[#pts], pts[#pts]
end

function behaviors.angel(m, hum, v, scale)
	local t0, nextJump = os.clock(), os.clock() + 1
	local route, routeLen, routeAt, routeGoal = nil, 0, 0, nil
	local misses = 0
	while os.clock() - t0 < 62 do
		v = live(v.player)
		if not v then return end
		local rp = rayParams()
		local watched = anyoneSees(m.UpperTeeth.Position, rp) or anyoneSees(m.Body.Position, rp)
		if watched then
			if hum.IsPlaying then hum:Stop() end
		else
			if not hum.IsPlaying then hum:Play() end
			if os.clock() >= nextJump then
				nextJump = os.clock() + rng:NextNumber(0.85, 1.5)
				local here = m.Body.Position
				local feet = here - Vector3.new(0, m.Body.Size.Y / 2, 0)
				local target = v.root.Position
				-- re-plan when the target has moved off the old route's end, or the route is stale
				if not route or os.clock() - routeAt > 2.5 or (routeGoal and flat(routeGoal - target).Magnitude > 6) then
					route, routeLen = routeTo(feet, target)
					routeAt, routeGoal = os.clock(), target
				end
				if route and routeLen <= 8 then
					-- it caught up and you still aren't looking: gone
					fadeOut(m)
					return
				elseif route then
					-- try a full jump first, then shorter ones, so a watched stretch doesn't freeze it
					local moved = false
					for _, f in { 1, 0.6, 0.35 } do
						local step = math.min(rng:NextNumber(7, 12) * f, routeLen - 7)
						if step < 2 then break end
						local p, ahead = along(route, step)
						local q = openFloor(p.X, p.Z) or p
						if not anyoneSees(q + Vector3.new(0, 6, 0), rp) and not anyoneSees(q + Vector3.new(0, 2, 0), rp) then
							-- face along the route (round the corner), or at the target once in the open
							local lookAt = if clear(q + Vector3.new(0, 5, 0), target, rp) then target else ahead
							place(m, q, lookAt, scale)
							route = nil -- the rest of the route starts from the new spot
							moved, misses = true, 0
							break
						end
					end
					if not moved then misses += 1 end
				else
					misses += 1
				end
				-- no route for a while (sealed off, a shift closed the way): slip to an unseen spot near you
				if misses >= 6 then
					misses = 0
					local q = spot(v, 18, 34, true, rp)
					if q and not anyoneSees(q + Vector3.new(0, 6, 0), rp) then
						place(m, q, target, scale)
						route = nil
					end
				end
			end
		end
		task.wait(0.1)
	end
	fadeOut(m)
end

function behaviors.hostile(m, hum, v, scale)
	stinger(m, "Growl")
	local t0, waypoints, wi, nextPlan = os.clock(), nil, 2, 0
	local path = PathfindingService:CreatePath({ AgentRadius = 2.2, AgentHeight = 6, AgentCanJump = false })
	local last = os.clock()
	while os.clock() - t0 < 24 do
		v = live(v.player)
		if not v then return end
		local now = os.clock()
		local dt = math.min(now - last, .082)
		last = now
		local me = m.Body.Position
		if flat(v.root.Position - me).Magnitude < 5 + scale and now - t0 > 1.6 then
			if scareVictim(m, v, true) then return end
		end
		if now >= nextPlan then
			nextPlan = now + 0.55
			local base = Vector3.new(me.X, 3, me.Z)
			local ok = pcall(function() path:ComputeAsync(base, v.root.Position) end)
			if ok and path.Status == Enum.PathStatus.Success then waypoints, wi = path:GetWaypoints(), 2 end
		end
		local goal = if waypoints and waypoints[wi] then waypoints[wi].Position else v.root.Position
		local d = flat(goal - me)
		if d.Magnitude < 1.5 and waypoints then wi += 1 end
		if d.Magnitude > 0.05 then
			local nextP = me + d.Unit * math.min(d.Magnitude, 18.5 * dt)
			local heading=CFrame.lookAt(Vector3.zero, d.Unit).Rotation
			m:PivotTo(CFrame.new(nextP) * m.Body.CFrame.Rotation:Lerp(heading,1-math.exp(-dt*7)))
		end
		task.wait()
	end
end

local WEIGHTS = { { "passive", 38 }, { "vanish", 28 }, { "angel", 20 }, { "hostile", 14 } }
local function rollKind()
	local n = rng:NextNumber(0, 100)
	for _, row in WEIGHTS do
		n -= row[2]
		if n <= 0 then return row[1] end
	end
	return "passive"
end

local function visit(kind, size, afterBlackout, forced)
	if current then return false, "busy" end
	local all = {}
	for _, p in Players:GetPlayers() do local v = live(p); if v then table.insert(all, v) end end
	if #all == 0 then return false, "no players" end
	local v = forced and forced.target and live(forced.target) or all[rng:NextInteger(1, #all)]
	kind = kind or rollKind()
	if not size then
		local r = rng:NextNumber()
		size = if afterBlackout then (if r < 0.5 then "room" else "tall") elseif r < 0.5 then "normal" elseif r < 0.82 then "tall" else "room"
	end
	if size == "room" and kind == "hostile" then size = "tall" end
	local scale = if size == "room" then 1.72 elseif size == "tall" then rng:NextNumber(1.25, 1.65) else rng:NextNumber(0.68, 0.85)
	local rp = rayParams()
	local q = if forced and forced.near then spot(v, 15, 30, false, rp) elseif size == "room" then spot(v, 26, 60, true, rp) else spot(v, 30, 72, kind == "angel" or kind == "hostile", rp)
	q = q or spot(v, 24, 80, true, rp)
	if not q then return false, "no spot" end
	local m, hum = make(scale)
	current = m
	place(m, q, v.root.Position, scale, if size == "room" then math.rad(rng:NextNumber(14, 24)) * (rng:NextNumber() < 0.5 and -1 or 1) else nil)
	m:SetAttribute("Behavior", kind)
	m:SetAttribute("SizeClass", size)
	game:GetService("CollectionService"):AddTag(m, "OwnerCameraWanderer")
	m.Parent = actors
	task.spawn(function()
		local ok, err = pcall(behaviors[kind], m, hum, v, scale)
		if not ok and m.Parent then warn("[BlackWanderer] " .. tostring(err)) end
		m:Destroy()
		current = nil
	end)
	return true, kind .. "/" .. size
end

-- Server-only hook (used by Level0OwnerPanel). Clients can't reach ServerStorage.
do
	local old = game.ServerStorage:FindFirstChild("Level0EntityDebug")
	if old then old:Destroy() end
	local f = Instance.new("BindableFunction")
	f.Name = "Level0EntityDebug"
	f.OnInvoke = function(kind, size, target, near)
		if kind == "clear" then
			if current then current:Destroy() end
			return true, "cleared"
		end
		if current then
			current:Destroy()
			local t0 = os.clock()
			while current and os.clock() - t0 < 1 do task.wait(0.05) end
		end
		return visit(kind, size, false, { target = target, near = near })
	end
	f.Parent = game.ServerStorage
end

while not level0:GetAttribute("WorldBuilt") do task.wait(1) end
local lastClear = level0:GetAttribute("ShiftClear")
level0:GetAttributeChangedSignal("ShiftClear"):Connect(function()
	local c = level0:GetAttribute("ShiftClear")
	if c ~= lastClear then
		lastClear = c
		if rng:NextNumber() < 0.4 then
			task.delay(rng:NextNumber(1.5, 5), function() visit(nil, nil, true) end)
		end
	end
end)
task.wait(rng:NextNumber(100, 150))
while true do
	visit()
	task.wait(rng:NextNumber(85, 175))
end
