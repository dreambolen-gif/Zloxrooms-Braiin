-- WEEPING ROOMS (client only, 30 s). Like the weeping angel, but it's the hallways: every wall slot
-- within about four rooms of you rearranges the moment you stop looking at it, and stays put while
-- you watch. Turn around and the corridor behind you is a different corridor.
--   * Shifted-in walls exist only on this player's screen, but they are solid for them.
--   * Real walls that vanish are gone for this player: invisible and walk-through (local only).
--     That includes long main walls and the server maze walls (Level0World.Junctions).
--     Map-edge walls (no floor on one side) never vanish. A wall never comes back on top of you.
--   * Nobody else sees any of it. Monsters, items and other players are unaffected.
-- Started by the server (ServerScriptService.Level0RareEvents) or the owner console through the
-- player attribute WeepingRoomsTest. Set WeepingRoomsStop to end it early.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")

local player = Players.LocalPlayer
local level0 = ReplicatedStorage:WaitForChild("Level0")
local sounds = level0:WaitForChild("Sounds")
local RoomWallVisuals = require(level0:WaitForChild("RoomWallVisuals"))
local rng = Random.new()

local DURATION = 30
local CELL = 16
local RADIUS = 4 -- cells: about four rooms each way
local WALL_H, WALL_T = 26.1, 1.9
local SETTLE = 0.3 -- how long a slot must be out of sight before it moves
local FAKE_CHANCE = 0.45 -- chance a shifted gap becomes a wall
local HIDE_CHANCE = 0.3 -- chance a shifted real wall goes invisible
local active = false

local function root()
	local c = player.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	local r = c and c:FindFirstChild("HumanoidRootPart")
	if h and r and h.Health > 0 then return r end
end

-- Server maze walls (Level0Shifts): junction gates and blackout walls. They are part of the real
-- layout too, so they join the shuffle like the map's own walls.
local function junctions()
	local w = workspace:FindFirstChild("Level0World")
	return w and w:FindFirstChild("Junctions")
end

local function isRealWall(p)
	if not (p:IsA("BasePart") and p.Size.Y > 20 and p.CanCollide) then return false end
	if p:IsDescendantOf(workspace.Map) then return true end
	local j = junctions()
	return j ~= nil and p:IsDescendantOf(j)
end

-- Hidden things, counted: a part shared by two wall slots (a sign near a corner) comes back only
-- when no hidden slot still needs it gone. props holds the real values to put back.
local hiddenBy = {} -- [instance] = { n = count, props = { [name] = original } }
local junctionConn = nil

local function hideInst(inst, props)
	local h = hiddenBy[inst]
	if not h then
		h = { n = 0, props = {} }
		hiddenBy[inst] = h
		for name, v in props do
			h.props[name] = inst[name]
			inst[name] = v
		end
	end
	h.n += 1
end

local function showInst(inst)
	local h = hiddenBy[inst]
	if not h then return end
	h.n -= 1
	if h.n > 0 then return end
	hiddenBy[inst] = nil
	for name, v in h.props do
		pcall(function() inst[name] = v end) -- even if the server has it parented away right now
	end
end

local function restoreAll()
	for inst, h in hiddenBy do
		for name, v in h.props do
			pcall(function() inst[name] = v end)
		end
	end
	table.clear(hiddenBy)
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
		if (p.CanCollide or (hiddenBy[p] and hiddenBy[p].props.CanCollide)) and p.Size.Y > 5 then return true end
	end
	return false
end

local function floorAt(x, z)
	local hit = workspace:Raycast(Vector3.new(x, 8, z), Vector3.new(0, -14, 0), floorParams)
	return hit and hit.Position.Y < 2 and hit.Position.Y
end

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

-- Floor on both sides along the whole wall? Walls on the edge of the map never vanish.
local function insideMap(p)
	local alongX = p.Size.X > p.Size.Z
	local len = if alongX then p.Size.X else p.Size.Z
	local along = if alongX then p.CFrame.RightVector else p.CFrame.LookVector
	local thin = if alongX then p.CFrame.LookVector * (p.Size.Z / 2 + 4) else p.CFrame.RightVector * (p.Size.X / 2 + 4)
	local n = math.max(1, math.floor(len / 16))
	for k = 0, n do
		local c = p.Position + along * ((k / n - 0.5) * math.max(len - 4, 0))
		local s1, s2 = c + thin, c - thin
		if not (floorAt(s1.X, s1.Z) and floorAt(s2.X, s2.Z)) then return false end
	end
	return true
end

-- A wall that only this player has. Solid for them (their character is simulated here).
local function makeFakeWall(cf, length, look)
	local m = Instance.new("Model")
	m.Name = "WeepingWall"
	local w = Instance.new("Part")
	w.Name = "Wall"
	w.Anchored, w.CanCollide, w.CanQuery, w.CanTouch = true, true, false, false
	w.Size = Vector3.new(length, WALL_H, WALL_T)
	w.CFrame = cf
	w.TopSurface, w.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	if look then
		w.Material, w.MaterialVariant, w.Color = look.Material, look.MaterialVariant, look.Color
	else
		w.Material, w.Color = Enum.Material.Plastic, Color3.fromRGB(208, 190, 83)
		w.MaterialVariant = "L0Wallpaper"
	end
	w.Parent = m
	RoomWallVisuals.addReplacementTrim(w)
	return m
end

-- Hiding a real wall: gone for this player only. Invisible and walk-through (client-side change,
-- the server and other players still have it). Everything is put back by showReal.
local function hideReal(slot)
	if slot.hidden then return end
	slot.hidden = true
	slot.held = {}
	for _, p in slot.parts do
		if p.Parent then
			hideInst(p, if p.CanCollide then { Transparency = 1, CanCollide = false } else { Transparency = 1 })
			table.insert(slot.held, p)
			for _, d in p:GetChildren() do
				if d:IsA("SurfaceGui") then
					hideInst(d, { Enabled = false })
					table.insert(slot.held, d)
				elseif d:IsA("Decal") or d:IsA("Texture") then
					hideInst(d, { Transparency = 1 })
					table.insert(slot.held, d)
				end
			end
		end
	end
end
local function showReal(slot)
	if not slot.hidden then return end
	slot.hidden = false
	for _, inst in slot.held or {} do showInst(inst) end
	slot.held = nil
end

local function key(i, j) return i .. "," .. j end

-- One shared world grid (cells line up the same way every time), so the area can follow you:
-- new slots are added as you walk and old ones settle back to normal once you can't see them.
local World = {}
World.__index = World

function World.new(center)
	refreshFilters()
	local self = setmetatable({}, World)
	self.look = sampleWall(center)
	self.generatedTrim = RoomWallVisuals.indexGeneratedTrim()
	local floorY = floorAt(center.X, center.Z) or 0.5
	self.cy = floorY + WALL_H / 2 - 0.25
	self.open = {} -- [cellKey] = bool (cached)
	self.edges = {} -- [cellKey|cellKey] = slot
	self.slots = {}
	self.real = {} -- [wall part] = slot
	self.built = {} -- [cellKey] = true once its edges were considered
	return self
end

function World:cellOf(pos)
	return math.floor(pos.X / CELL), math.floor(pos.Z / CELL)
end

function World:isOpen(i, j)
	local k = key(i, j)
	local v = self.open[k]
	if v == nil then
		local x, z = (i + 0.5) * CELL, (j + 0.5) * CELL
		v = if floorAt(x, z) then not blocked(CFrame.new(x, self.cy, z), Vector3.new(3, 8, 3)) else false
		self.open[k] = v
	end
	return v
end

function World:addArea(center, radius)
	local ci, cj = self:cellOf(center)
	local added = 0
	for di = -radius, radius do
		for dj = -radius, radius do
			if di * di + dj * dj <= (radius + 0.5) ^ 2 then
				local i, j = ci + di, cj + dj
				local a = key(i, j)
				if not self.built[a] and self:isOpen(i, j) then
					self.built[a] = true
					for _, d in { { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } } do
						local ni, nj = i + d[1], j + d[2]
						local b = key(ni, nj)
						if not self.edges[a .. "|" .. b] and self:isOpen(ni, nj) then
							local x = (i + 0.5 + d[1] * 0.5) * CELL
							local z = (j + 0.5 + d[2] * 0.5) * CELL
							local cf = CFrame.new(x, self.cy, z) * (if d[1] ~= 0 then CFrame.Angles(0, math.pi / 2, 0) else CFrame.identity)
							local slot = false
							if not blocked(cf, Vector3.new(CELL - 1, 8, 1)) then
								local half = (CELL + WALL_T) / 2
								slot = {
									kind = "fake", a = a, b = b, cf = cf,
									points = { cf.Position, (cf * CFrame.new(-half, 0, 0)).Position, (cf * CFrame.new(half, 0, 0)).Position, cf.Position - Vector3.new(0, WALL_H / 2 - 3, 0) },
									model = makeFakeWall(cf, CELL + WALL_T, self.look),
									on = false,
								}
								table.insert(self.slots, slot)
								added += 1
							end
							self.edges[a .. "|" .. b] = slot
							self.edges[b .. "|" .. a] = slot
						end
					end
				end
			end
		end
	end
	-- real walls in the area, with their baseboards, signs and writing
	local reach = (radius + 0.5) * CELL

	local fresh = {}
	for _, p in workspace:GetPartBoundsInBox(CFrame.new(center.X, self.cy, center.Z), Vector3.new(reach * 2, WALL_H, reach * 2), blockParams) do
		if self.real[p] == nil and isRealWall(p) then
			if insideMap(p) then
				table.insert(fresh, p)
			else
				self.real[p] = false -- the edge of the map never opens
			end
		end
	end
	if #fresh > 0 then
		local details = {}
		for _, rootFolder in { workspace:FindFirstChild("Level0World"), workspace.Map } do
			if rootFolder then
				for _, d in rootFolder:GetDescendants() do
					if d:IsA("BasePart") and not d.CanCollide and math.min(d.Size.X, d.Size.Y, d.Size.Z) < 0.6 and (d.Position - center).Magnitude < reach + 30
						and (d:FindFirstChildWhichIsA("SurfaceGui") or d:FindFirstChildWhichIsA("Decal")) then
						table.insert(details, d)
					end
				end
			end
		end
		for _, p in fresh do
			local parts = { p }
			RoomWallVisuals.addOwnedTrim(p, parts)
			RoomWallVisuals.addGeneratedTrim(p, parts, self.generatedTrim)
			local half = p.Size / 2 + Vector3.new(0.7, 0.2, 0.7)
			for _, d in details do
				local rel = p.CFrame:PointToObjectSpace(d.Position)
				if math.abs(rel.X) <= half.X and math.abs(rel.Y) <= half.Y and math.abs(rel.Z) <= half.Z then table.insert(parts, d) end
			end
			local long = if p.Size.X > p.Size.Z then p.CFrame.RightVector * p.Size.X / 2 else p.CFrame.LookVector * p.Size.Z / 2
			local mid = Vector3.new(p.Position.X, self.cy, p.Position.Z)
			local points = { mid, mid + long, mid - long, mid - Vector3.new(0, WALL_H / 2 - 3, 0) }
			-- long main walls: watch their whole length, so a wall you can see any part of stays put
			local len = long.Magnitude * 2
			if len > 12 then
				local n = math.floor(len / 8)
				local low = Vector3.new(0, WALL_H / 2 - 3, 0)
				for k = 1, n - 1 do
					local q = mid - long + long * (2 * k / n)
					table.insert(points, q)
					table.insert(points, q - low)
				end
			end
			local slot = { kind = "real", wall = p, parts = parts, points = points, hidden = false }
			self.real[p] = slot
			table.insert(self.slots, slot)
			added += 1
		end
	end
	return added
end

-- Is any part of this slot inside the camera's view? (a little wider than the screen, so nothing
-- ever changes at the very edge of your vision)
local function inView(cam, slot)
	local vp = cam.ViewportSize
	local camPos = cam.CFrame.Position
	for _, p in slot.points do
		if (p - camPos).Magnitude < 260 then
			local v = cam:WorldToViewportPoint(p)
			if v.Z > 0 and v.X > -vp.X * 0.15 and v.X < vp.X * 1.15 and v.Y > -vp.Y * 0.2 and v.Y < vp.Y * 1.2 then
				return true
			end
		end
	end
	return false
end

local function distToSegment(p, slot)
	local a, b = slot.points[2], slot.points[3]
	local ab = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	local ap = Vector3.new(p.X - a.X, 0, p.Z - a.Z)
	local t = math.clamp(ap:Dot(ab) / math.max(ab:Dot(ab), 1e-6), 0, 1)
	return (ap - ab * t).Magnitude
end

-- Is the player standing where this real wall is (so showing it would trap them)?
local function insideWall(slot, pos, pad)
	local w = slot.wall
	if not w or not w.Parent then return false end
	local rel = w.CFrame:PointToObjectSpace(pos)
	local half = w.Size / 2 + Vector3.new(pad, 0, pad)
	return math.abs(rel.X) <= half.X and math.abs(rel.Z) <= half.Z
end

-- Push the player out to the nearest side of a wall they are standing in.
local function pushOut(slot, r)
	local w = slot.wall
	local rel = w.CFrame:PointToObjectSpace(r.Position)
	local half = w.Size / 2
	local dx, dz = half.X - math.abs(rel.X), half.Z - math.abs(rel.Z)
	local out
	if dx < dz then
		out = Vector3.new((half.X + 2.5) * (if rel.X >= 0 then 1 else -1), rel.Y, rel.Z)
	else
		out = Vector3.new(rel.X, rel.Y, (half.Z + 2.5) * (if rel.Z >= 0 then 1 else -1))
	end
	r.CFrame = CFrame.new(w.CFrame:PointToWorldSpace(out)) * r.CFrame.Rotation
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
end

----------------------------------------------------------------------
-- On-screen title
----------------------------------------------------------------------
local OSD = Font.fromEnum(Enum.Font.Code)
local function banner()
	local gui = Instance.new("ScreenGui")
	gui.Name = "WeepingRoomsBanner"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 30
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.AnchorPoint = Vector2.new(0.5, 0.5)
	title.Position = UDim2.fromScale(0.5, 0.36)
	title.Size = UDim2.fromScale(0.7, 0.085)
	title.FontFace = OSD
	title.TextScaled = true
	title.TextColor3 = Color3.fromRGB(232, 222, 190)
	title.TextStrokeTransparency = 0.4
	title.Text = "WEEPING ROOMS"
	title.TextTransparency = 1
	title.TextStrokeTransparency = 1
	title.Parent = gui
	local sub = title:Clone()
	sub.Position = UDim2.fromScale(0.5, 0.43)
	sub.Size = UDim2.fromScale(0.6, 0.032)
	sub.TextColor3 = Color3.fromRGB(200, 180, 140)
	sub.Text = "the walls move when you look away"
	sub.Parent = gui
	local timer = title:Clone()
	timer.AnchorPoint = Vector2.new(0.5, 0)
	timer.Position = UDim2.fromScale(0.5, 0.06)
	timer.Size = UDim2.fromScale(0.3, 0.028)
	timer.TextColor3 = Color3.fromRGB(214, 120, 96)
	timer.Text = ""
	timer.Parent = gui
	gui.Parent = player:WaitForChild("PlayerGui")
	return gui, title, sub, timer
end

local function reveal(labels)
	for _, label in labels do
		TweenService:Create(label, TweenInfo.new(0.45), {
			TextTransparency = 0,
			TextStrokeTransparency = 0.45,
		}):Play()
	end
end

local function fadeOut(labels, t)
	for _, l in labels do
		TweenService:Create(l, TweenInfo.new(t), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	end
end

----------------------------------------------------------------------
-- The event
----------------------------------------------------------------------
local ACTIVE_R = (RADIUS + 0.5) * CELL -- slots this close to you can shift (~4 rooms)

local function run()
	if active then return false end
	local r = root()
	if not r then return false end
	local cam = workspace.CurrentCamera
	if cam:GetAttribute("PhantomMazeActive") or cam:GetAttribute("PhantomActive") then return false end
	active = true
	cam:SetAttribute("WeepingRoomsActive", true)
	local ok, world = pcall(World.new, r.Position)
	if ok then
		ok, world = pcall(function() world:addArea(r.Position, RADIUS + 1); return world end)
	end
	if not ok then
		warn("[WeepingRooms] " .. tostring(world))
		active = false
		cam:SetAttribute("WeepingRoomsActive", nil)
		return false
	end
	local folder = Instance.new("Folder")
	folder.Name = "WeepingRooms"
	folder.Parent = cam

	local gui, title, sub, timer = banner()
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "WeepingRoomsGrade"
	grade.Parent = cam
	TweenService:Create(grade, TweenInfo.new(0.8), {
		TintColor = Color3.fromRGB(255, 239, 214),
		Saturation = -0.14,
		Contrast = 0.07,
		Brightness = 0.018,
	}):Play()
	cam:SetAttribute("VHSGlitch", os.clock())
	playLocal("Rumble", 0.5, 0.6)
	task.spawn(function()
		reveal({ title, sub })
		task.wait(3.2)
		fadeOut({ title, sub }, 1.2)
	end)
	timer.TextTransparency, timer.TextStrokeTransparency = 0.25, 0.6

	-- would this wall seal you into your cell? keep at least two ways out of where you stand
	local function sealsYouIn(slot, pos)
		local i, j = world:cellOf(pos)
		local here = key(i, j)
		if slot.a ~= here and slot.b ~= here then return false end
		local exits = 0
		for _, d in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
			local e = world.edges[here .. "|" .. key(i + d[1], j + d[2])]
			if e and e ~= slot and not e.on then exits += 1 end
		end
		return exits < 2
	end

	local function setFake(slot, on)
		if slot.on == on then return false end
		slot.on = on
		slot.model.Parent = if on then folder else nil
		return true
	end

	local function shift(slot, rp)
		if slot.kind == "fake" then
			local want = rng:NextNumber() < FAKE_CHANCE
			if want and (distToSegment(rp, slot) < 3.5 or sealsYouIn(slot, rp)) then want = false end
			return setFake(slot, want)
		end
		local want = rng:NextNumber() < HIDE_CHANCE
		if want and not slot.hidden then hideReal(slot); return true end
		if not want and slot.hidden then
			if insideWall(slot, rp, 2.5) then slot.pending = true; return false end
			showReal(slot); return true
		end
		return false
	end

	local function settle(slot)
		if slot.kind == "fake" then return setFake(slot, false) end
		if slot.hidden then
			local r2 = root()
			if r2 and insideWall(slot, r2.Position, 2.5) then return false end
			showReal(slot); return true
		end
		return false
	end

	local function prime(list)
		local now = os.clock()
		for _, s2 in list do
			if s2.seen == nil then
				s2.seen = inView(cam, s2)
				s2.pending = not s2.seen -- what's already behind you is different on the first look back
				s2.awaySince = now - SETTLE
			end
		end
	end
	prime(world.slots)

	local tEnd = os.clock() + DURATION
	local lastSound, moments, shifts = 0, 0, 0
	local died = false
	local conn = player.CharacterRemoving:Connect(function() died = true end)
	local builtAt = r.Position
	local last = r.Position
	local rescan = false -- a server wall appeared (maze shift): take it into the shuffle
	local jf = junctions()
	junctionConn = jf and jf.ChildAdded:Connect(function() rescan = true end)
	while os.clock() < tEnd and not died and not player:GetAttribute("WeepingRoomsStop") do
		r = root()
		if not r or (r.Position - last).Magnitude > 60 or r.Position.Y > 60 then break end -- teleported away
		last = r.Position
		local rp = r.Position
		-- the area follows you: add cells ahead of you as you walk
		if rescan or Vector3.new(rp.X - builtAt.X, 0, rp.Z - builtAt.Z).Magnitude > CELL * 1.5 then
			rescan = false
			builtAt = rp
			world:addArea(rp, RADIUS + 1)
			prime(world.slots)
		end
		cam = workspace.CurrentCamera
		local now = os.clock()
		local changed = 0
		for _, s2 in world.slots do
			local seen = inView(cam, s2)
			if seen then
				s2.seen = true
			elseif s2.seen then
				-- it just left your view: it moves once it's been out of sight for a moment
				s2.seen = false
				s2.pending = true
				s2.awaySince = now
			end
			if not s2.seen and now - s2.awaySince >= SETTLE then
				local near = distToSegment(rp, s2) <= ACTIVE_R
				if near and s2.pending then
					s2.pending = false
					if shift(s2, rp) then changed += 1 end
				elseif not near and settle(s2) then
					-- left behind: quietly goes back to how it really is, out of sight
					s2.pending = true
				end
			end
		end
		if changed > 0 then
			shifts += changed
			moments += 1
			if now - lastSound > 1.6 then
				lastSound = now
				playLocal("Rumble", 0.16 + math.min(changed, 10) * 0.02, rng:NextNumber(0.55, 0.75))
			end
		end
		timer.Text = string.format("WEEPING ROOMS  %02d", math.max(0, math.ceil(tEnd - now)))
		task.wait(0.08)
	end
	conn:Disconnect()
	if junctionConn then junctionConn:Disconnect(); junctionConn = nil end
	player:SetAttribute("WeepingRoomsStop", nil)

	-- the rooms go still: everything back the way it really is
	cam:SetAttribute("VHSGlitch", os.clock())
	TweenService:Create(grade, TweenInfo.new(0.6), {
		TintColor = Color3.new(1, 1, 1),
		Saturation = 0,
		Contrast = 0,
		Brightness = 0,
	}):Play()
	task.delay(0.65, function() grade:Destroy() end)
	folder:Destroy()
	local rEnd = root()
	for _, s2 in world.slots do
		if s2.kind == "real" then
			local was = s2.hidden
			showReal(s2)
			if was and rEnd and insideWall(s2, rEnd.Position, 1.5) then pushOut(s2, rEnd) end
		else
			s2.model:Destroy()
		end
	end
	restoreAll() -- nothing stays hidden after the event
	timer.Text = "the rooms are still"
	fadeOut({ timer }, 2.5)
	task.delay(3, function() gui:Destroy() end)
	cam:SetAttribute("WeepingRoomsActive", nil)
	active = false
	player:SetAttribute("WeepingRoomsLast", string.format("%d slots, %d shifts in %d moments", #world.slots, shifts, moments))
	return true
end

player:GetAttributeChangedSignal("WeepingRoomsTest"):Connect(function()
	if player:GetAttribute("WeepingRoomsTest") then
		player:SetAttribute("WeepingRoomsTest", nil)
		task.spawn(function()
			local ok, err = pcall(run)
			if ok then return end
			-- never leave walls invisible or walk-through if something broke mid-event
			warn("[WeepingRooms] " .. tostring(err))
			if junctionConn then junctionConn:Disconnect(); junctionConn = nil end
			restoreAll()
			local cam = workspace.CurrentCamera
			local f = cam:FindFirstChild("WeepingRooms")
			if f then f:Destroy() end
			local grade = cam:FindFirstChild("WeepingRoomsGrade")
			if grade then grade:Destroy() end
			local pg = player:FindFirstChild("PlayerGui")
			local g = pg and pg:FindFirstChild("WeepingRoomsBanner")
			if g then g:Destroy() end
			cam:SetAttribute("WeepingRoomsActive", nil)
			active = false
		end)
	end
end)
