-- Phantom maze (client only). A headache hits (blur, throbbing, the head lolls), the camera snaps
-- level, and the real hallways around you rearrange into a maze: fake walls that you can walk
-- through, and some real walls that turn invisible but still block you. Nothing you can't trust
-- is marked. Sometimes you're boxed in completely. When it ends, everything snaps back.
-- Nobody else sees it, and real collisions, items and monsters never change.
-- Testing: set the PhantomMazeTest attribute on the local player.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")

local player = Players.LocalPlayer
local level0 = ReplicatedStorage:WaitForChild("Level0")
local sounds = level0:WaitForChild("Sounds")
local RoomWallVisuals = require(level0:WaitForChild("RoomWallVisuals"))
local rng = Random.new()

local CELL = 12
local RADIUS = 4 -- cells each way (about 100 x 100 studs)
local WALL_H, WALL_T = 26.1, 1.9
local active = false
local lastRun = -math.huge

local function root()
	local c = player.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	local r = c and c:FindFirstChild("HumanoidRootPart")
	if h and r and h.Health > 0 then return r end
end

local function isRealWall(p)
	return p:IsA("BasePart") and p.Size.Y > 20 and p.CanCollide and p:IsDescendantOf(workspace.Map)
end

local blockParams = OverlapParams.new()
blockParams.FilterType = Enum.RaycastFilterType.Include
local floorParams = RaycastParams.new()
floorParams.FilterType = Enum.RaycastFilterType.Include

local function refreshFilters()
	local list = { workspace.Map }
	local world = workspace:FindFirstChild("Level0World")
	if world then table.insert(list, world) end
	blockParams.FilterDescendantsInstances = list
	floorParams.FilterDescendantsInstances = { workspace.Map }
end

local function blocked(cf, size)
	for _, p in workspace:GetPartBoundsInBox(cf, size, blockParams) do
		if p.CanCollide and p.Size.Y > 5 then return true end
	end
	return false
end

local function floorAt(x, z)
	local hit = workspace:Raycast(Vector3.new(x, 8, z), Vector3.new(0, -14, 0), floorParams)
	return hit and hit.Position.Y < 2 and hit.Position.Y
end

-- copy the look of the walls nearby
local function sampleWall(center)
	local best, bd
	for _, p in workspace:GetPartBoundsInBox(CFrame.new(center), Vector3.new(80, 30, 80), blockParams) do
		if isRealWall(p) and p.MaterialVariant ~= "" then
			local d = (p.Position - center).Magnitude
			if not bd or d < bd then best, bd = p, d end
		end
	end
	return best
end

local stash = {}
local function vanish(part)
	table.insert(stash, { part, "LocalTransparencyModifier", part.LocalTransparencyModifier })
	part.LocalTransparencyModifier = 1
	for _, detail in part:GetDescendants() do
		if detail:IsA("SurfaceGui") and detail.Enabled then
			table.insert(stash, { detail, "Enabled", true })
			detail.Enabled = false
		elseif detail:IsA("Decal") and detail.Transparency < 1 then
			table.insert(stash, { detail, "Transparency", detail.Transparency })
			detail.Transparency = 1
		end
	end
end

local function restoreAll()
	for _, entry in stash do
		local inst, property, value = entry[1], entry[2], entry[3]
		if inst.Parent then inst[property] = value end
	end
	table.clear(stash)
end

local function fakeWall(folder, cf, length, look, trim)
	local w = Instance.new("Part")
	w.Name = "PhantomWall"
	w.Anchored, w.CanCollide, w.CanQuery, w.CanTouch = true, false, false, false
	w.Size = Vector3.new(length, WALL_H, WALL_T)
	w.CFrame = cf
	w.TopSurface, w.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	if look then
		w.Material, w.MaterialVariant, w.Color = look.Material, look.MaterialVariant, look.Color
	else
		w.Material, w.Color = Enum.Material.Plastic, Color3.fromRGB(208, 190, 83)
		w.MaterialVariant = "L0Wallpaper"
	end
	w.Parent = folder
	if trim then RoomWallVisuals.addReplacementTrim(w) end
	return w
end

-- The whole map, as one maze. Built in chunks while the headache blurs the screen.
local MCELL = 16
local function mapBounds()
	local lo, hi = Vector3.new(math.huge, 0, math.huge), Vector3.new(-math.huge, 0, -math.huge)
	for _, p in workspace.Map:GetDescendants() do
		if p:IsA("BasePart") and p.Size.Y < 1 and p.Position.Y < 2 and p.Size.X > 20 then
			lo = lo:Min(p.Position - p.Size / 2)
			hi = hi:Max(p.Position + p.Size / 2)
		end
	end
	return lo, hi
end

local function build(center)
	refreshFilters()
	local folder = Instance.new("Folder")
	folder.Name = "PhantomMaze"
	local look = sampleWall(center)
	local floorY = floorAt(center.X, center.Z) or 0.5
	local cy = floorY + WALL_H / 2 - 0.25
	local lo, hi = mapBounds()
	local ox = math.floor(center.X / MCELL) * MCELL + MCELL / 2
	local oz = math.floor(center.Z / MCELL) * MCELL + MCELL / 2
	local i0, i1 = math.floor((lo.X - ox) / MCELL), math.ceil((hi.X - ox) / MCELL)
	local j0, j1 = math.floor((lo.Z - oz) / MCELL), math.ceil((hi.Z - oz) / MCELL)
	local open, n = {}, 0
	local function key(i, j) return i .. "," .. j end
	for i = i0, i1 do
		for j = j0, j1 do
			local x, z = ox + i * MCELL, oz + j * MCELL
			if floorAt(x, z) and not blocked(CFrame.new(x, cy, z), Vector3.new(3, 8, 3)) then
				open[key(i, j)] = true
			end
			n += 1
			if n % 350 == 0 then task.wait() end
		end
	end
	open[key(0, 0)] = true
	local linked, seen = {}, {}
	local function link(a, b) linked[a .. "|" .. b] = true; linked[b .. "|" .. a] = true end
	-- carve from every open region so the whole map becomes maze, not only the part you're in
	local dirs = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
	local function carve(si, sj)
		local stack = { { si, sj } }
		seen[key(si, sj)] = true
		local steps = 0
		while #stack > 0 do
			local c = stack[#stack]
			local options = {}
			for _, d in dirs do
				local k = key(c[1] + d[1], c[2] + d[2])
				if open[k] and not seen[k] then table.insert(options, { c[1] + d[1], c[2] + d[2] }) end
			end
			if #options == 0 then
				table.remove(stack)
			else
				local nx = options[rng:NextInteger(1, #options)]
				seen[key(nx[1], nx[2])] = true
				link(key(c[1], c[2]), key(nx[1], nx[2]))
				table.insert(stack, nx)
			end
			steps += 1
			if steps % 1500 == 0 then task.wait() end
		end
	end
	carve(0, 0)
	for k in open do
		if not seen[k] then
			local p = string.split(k, ",")
			carve(tonumber(p[1]), tonumber(p[2]))
		end
	end
	local placed, here = 0, Vector3.new(center.X, cy, center.Z)
	n = 0
	for i = i0, i1 do
		for j = j0, j1 do
			local a = key(i, j)
			if open[a] then
				for _, d in { { 1, 0 }, { 0, 1 } } do
					local b = key(i + d[1], j + d[2])
					if open[b] and not linked[a .. "|" .. b] and rng:NextNumber() > 0.12 then
						local x = ox + (i + d[1] * 0.5) * MCELL
						local z = oz + (j + d[2] * 0.5) * MCELL
						local cf = CFrame.new(x, cy, z) * (if d[1] == 1 then CFrame.Angles(0, math.pi / 2, 0) else CFrame.identity)
						local flat = Vector3.new(x - here.X, 0, z - here.Z).Magnitude
						if flat > 3.5 and not blocked(cf, Vector3.new(MCELL - 1, 8, 1)) then
							-- Keep distant walls to one part.
							fakeWall(folder, cf, MCELL + WALL_T, look, flat < 90)
							placed += 1
						end
					end
				end
			end
			n += 1
			if n % 300 == 0 then task.wait() end
		end
	end
	local boxed = rng:NextNumber() < 0.35
	if boxed then
		local r = rng:NextNumber(6, 8)
		local yaw = math.rad(rng:NextInteger(0, 3) * 90)
		for k = 0, 3 do
			local cf = CFrame.new(here) * CFrame.Angles(0, yaw + k * math.pi / 2, 0) * CFrame.new(0, 0, -r)
			if not blocked(cf, Vector3.new(r * 2 - 1, 8, 1)) then
				fakeWall(folder, cf, r * 2 + WALL_T, look, true)
				placed += 1
			end
		end
	end
	local hidden = {}
	local generatedTrim = RoomWallVisuals.indexGeneratedTrim()
	local details = {}
	for _, root in { workspace:FindFirstChild("Level0World"), workspace.Map } do
		if root then
			for _, d in root:GetDescendants() do
				if d:IsA("BasePart") and not d.CanCollide and math.min(d.Size.X, d.Size.Y, d.Size.Z) < 0.6 and (d:FindFirstChildWhichIsA("SurfaceGui") or d:FindFirstChildWhichIsA("Decal")) then
					table.insert(details, d)
				end
			end
		end
	end

	n = 0
	for _, p in workspace.Map:GetDescendants() do
		if isRealWall(p) and p.Size.X < 60 and p.Size.Z < 60 and (p.Position - here).Magnitude > 10 and rng:NextNumber() < 0.22 then
			table.insert(hidden, p)
			RoomWallVisuals.addOwnedTrim(p, hidden)
			RoomWallVisuals.addGeneratedTrim(p, hidden, generatedTrim)
			local half = p.Size / 2 + Vector3.new(0.7, 0.2, 0.7)
			for _, d in details do
				local rel = p.CFrame:PointToObjectSpace(d.Position)
				if math.abs(rel.X) <= half.X and math.abs(rel.Y) <= half.Y and math.abs(rel.Z) <= half.Z then table.insert(hidden, d) end
			end
			n += 1
			if n % 120 == 0 then task.wait() end
		end
	end
	return folder, hidden, placed, boxed
end

local function playLocal(name, volume, speed)
	local src = sounds:FindFirstChild(name)
	if not src then return end
	local s = src:Clone()
	s.Looped = false
	s.Volume = volume
	s.PlaybackSpeed = speed or 1
	s.Parent = SoundService
	s:Play()
	task.delay(8, function() s:Destroy() end)
	return s
end

local function run()
	if active then return false end
	local r = root()
	if not r then return false end
	active = true
	lastRun = os.clock()
	local cam = workspace.CurrentCamera
	if cam:GetAttribute("WeepingRoomsActive") or cam:GetAttribute("PhantomActive") then
		active = false
		return false
	end
	cam:SetAttribute("PhantomMazeActive", true)
	local blur = Instance.new("BlurEffect")
	blur.Size = 0
	blur.Parent = cam
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "PhantomMazeGrade"
	cc.Parent = cam
	local roll, pitch, bob, throb = 0, 0, 0, 0
	local phase = "headache"
	local t0 = os.clock()
	local name = "PhantomMazeHead"
	RunService:BindToRenderStep(name, Enum.RenderPriority.Camera.Value + 2, function()
		if player:GetAttribute("ReducedEffects") then
			if phase == "headache" then blur.Size = 0 end
			roll, pitch, bob = 0, 0, 0
			return
		end
		local t = os.clock() - t0
		if phase == "headache" then
			local k = math.clamp(t / 2.8, 0, 1)
			throb = (math.sin(t * 7.5) * 0.5 + 0.5) ^ 3
			blur.Size = 4 + 18 * k + 6 * throb
			cc.Saturation = -0.45 * k
			cc.Contrast = 0.2 * throb
			cc.Brightness = -0.06 * k
			roll = math.rad(9) * k * math.sin(t * 1.35)
			pitch = math.rad(4) * k * math.sin(t * 2.1 + 1)
			bob = 0.55 * k * math.sin(t * 4.2)
		elseif phase == "realign" then
			roll *= 0.82
			pitch *= 0.82
			bob *= 0.82
		end
		cam.CFrame = cam.CFrame * CFrame.new(0, bob, 0) * CFrame.Angles(pitch, 0, roll)
	end)
	playLocal("Heartbeat", 0.9, 1.15)
	playLocal("Rumble", 0.35, 0.8)
	local folder, hidden, placed, boxed, built = nil, nil, 0, false, false
	task.spawn(function()
		local ok, f, h, p, b = pcall(build, r.Position)
		if ok then folder, hidden, placed, boxed = f, h, p, b else warn("[PhantomMaze] " .. tostring(f)) end
		built = true
	end)
	task.wait(3.0)
	local waited = 0
	while not built and waited < 6 do task.wait(0.1); waited += 0.1 end
	if folder then folder.Parent = cam end
	local hiddenSet = {}
	for _, part in hidden or {} do
		if part.Parent and not hiddenSet[part] then
			hiddenSet[part] = true
			vanish(part)
		end
	end
	-- the camera snaps back level and the world is wrong
	phase = "realign"
	cam:SetAttribute("VHSGlitch", os.clock())
	TweenService:Create(blur, TweenInfo.new(0.5), { Size = 0 }):Play()
	TweenService:Create(cc, TweenInfo.new(0.7), {
		TintColor = Color3.fromRGB(211, 231, 250),
		Saturation = -0.33,
		Contrast = 0.1,
		Brightness = 0.025,
	}):Play()
	task.wait(0.6)
	RunService:UnbindFromRenderStep(name)
	local length = rng:NextNumber(26, 40)
	local died = false
	local conn = player.CharacterRemoving:Connect(function() died = true end)
	local tEnd = os.clock() + length
	while os.clock() < tEnd and not died and not player:GetAttribute("PhantomMazeStop") do task.wait(0.2) end
	conn:Disconnect()
	player:SetAttribute("PhantomMazeStop", nil)
	-- it ends the way it started: a flash of blur, then the real hallways
	if not player:GetAttribute("ReducedEffects") then
		TweenService:Create(blur, TweenInfo.new(0.25), { Size = 18 }):Play()
	end
	task.wait(0.28)
	if folder then folder:Destroy() end
	restoreAll()
	cam:SetAttribute("VHSGlitch", os.clock())
	TweenService:Create(blur, TweenInfo.new(0.6), { Size = 0 }):Play()
	TweenService:Create(cc, TweenInfo.new(0.6), {
		TintColor = Color3.new(1, 1, 1),
		Saturation = 0,
		Contrast = 0,
		Brightness = 0,
	}):Play()
	task.wait(0.65)
	blur:Destroy()
	cc:Destroy()
	cam:SetAttribute("PhantomMazeActive", nil)
	active = false
	player:SetAttribute("PhantomMazeLast", string.format("%d walls, %d hidden, boxed=%s", placed or 0, #(hidden or {}), tostring(boxed)))
	return true
end

player:GetAttributeChangedSignal("PhantomMazeTest"):Connect(function()
	if player:GetAttribute("PhantomMazeTest") then
		player:SetAttribute("PhantomMazeTest", nil)
		task.spawn(run)
	end
end)

-- naturally: only when the mind is going (sanity 45 or less)
task.spawn(function()
	while true do
		task.wait(20)
		local sanity = level0:GetAttribute("Sanity") or 100
		local start = level0:GetAttribute("LevelStart")
		local r = root()
		local cam = workspace.CurrentCamera
		local ok = r and not active and sanity <= 45
			and typeof(start) == "number" and workspace:GetServerTimeNow() - start > 90
			and os.clock() - lastRun > 240
			and r.Position.Y < 100 and not player.Character:GetAttribute("Hidden")
			and not cam:GetAttribute("PhantomActive") and not cam:GetAttribute("EpisodeActive") and not cam:GetAttribute("WeepingRoomsActive")
			and (cam:GetAttribute("VHSInterference") or 0) < 0.3
		if ok and rng:NextNumber() < 0.09 then
			task.spawn(run)
		end
	end
end)
