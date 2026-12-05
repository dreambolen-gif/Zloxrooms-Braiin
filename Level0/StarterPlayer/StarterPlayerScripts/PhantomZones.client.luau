-- Phantom zones (client only)
--
-- Now and then someone whose mind is still clear (shared sanity 75+) notices a doorway that
-- shouldn't be there. It looks like part of Level 0. Walk through it and you're somewhere else:
-- a stretch of Level 0 that exists only on YOUR screen. It's built locally, far away from the
-- real map, so the server's map never changes, nobody else sees it, nothing in it counts for
-- anything, and it can't be used to skip or exploit anything. The doorway behind you (or the
-- door at the far end) takes you back to exactly where you were; after a minute and a half it
-- lets you go on its own. Other players just see you step into the wall and vanish for a while.
-- While you're inside, the camera's "PhantomActive" attribute is set (hallucinations pause).
-- Testing: set the PhantomTest attribute on the local player to true.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local level0 = ReplicatedStorage:WaitForChild("Level0")
local sounds = level0:WaitForChild("Sounds")

local WALLPAPER = "rbxassetid://9457505111"
local CARPET = "rbxassetid://1192119235"
local CEILING = "rbxassetid://451274317"
local ZONE_ORIGIN = CFrame.new(-6000, 300, 0)
local MAX_TIME = 90

local rng = Random.new()
local state = "idle" -- idle / offered / inside
local doorway = nil -- { model, center, normal, born }
local zone = nil -- { model, entry, exitPoint, entered, returnCf }
local lastZone = -math.huge
local nextCheck = os.clock() + 30

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.RespectCanCollide = true

local function root()
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart")
end

local function alive()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

local function part(parent, size, cf, color, material, collide, transparency)
	local p = Instance.new("Part")
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.CanCollide = collide == true
	p.CanQuery = collide == true
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Transparency = transparency or 0
	p.Parent = parent
	return p
end

local function texture(p, id, face, tile, color)
	local t = Instance.new("Texture")
	t.Texture = id
	t.Face = face
	t.StudsPerTileU = tile
	t.StudsPerTileV = tile
	t.Color3 = color or Color3.new(1, 1, 1)
	t.Transparency = 0.15
	t.Parent = p
end

local function wall(parent, size, cf, tint)
	local w = part(parent, size, cf, Color3.fromRGB(162, 142, 78), Enum.Material.Plastic, true)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right } do
		texture(w, WALLPAPER, face, 12.5, tint)
	end
	return w
end

local function light(parent, cf, color, brightness)
	local tube = part(parent, Vector3.new(6, 0.6, 2.4), cf, Color3.fromRGB(236, 232, 214), Enum.Material.Neon)
	local l = Instance.new("PointLight")
	l.Range = 22
	l.Brightness = brightness or 1.3
	l.Color = color or Color3.fromRGB(255, 246, 200)
	l.Shadows = false
	l.Parent = tube
	return tube
end

local function sound(parent, name, volume, speed)
	local t = sounds:FindFirstChild(name)
	if not t then
		return
	end
	local s = t:Clone()
	s.Volume = volume
	s.PlaybackSpeed = speed or 1
	s.Looped = true
	s.RollOffMaxDistance = 120
	s.Parent = parent
	s:Play()
	return s
end

----------------------------------------------------------------------
-- The places
----------------------------------------------------------------------

-- A corridor of closed doors. The lights get worse the further you go.
local function buildCorridor(model)
	local W, H, L = 12, 16, 220
	local origin = ZONE_ORIGIN
	local floor = part(model, Vector3.new(W + 4, 1, L + 4), origin * CFrame.new(0, -0.5, L / 2), Color3.fromRGB(162, 142, 78), Enum.Material.Plastic, true)
	texture(floor, CARPET, Enum.NormalId.Top, 6, Color3.new(0.97, 0.89, 0))
	local ceiling = part(model, Vector3.new(W + 4, 1, L + 4), origin * CFrame.new(0, H + 0.5, L / 2), Color3.fromRGB(150, 132, 92), Enum.Material.SmoothPlastic, true)
	texture(ceiling, CEILING, Enum.NormalId.Bottom, 25)
	local tint = Color3.new(0.95, 0.9, 0.82)
	wall(model, Vector3.new(2, H, L), origin * CFrame.new(-W / 2 - 1, H / 2, L / 2), tint)
	wall(model, Vector3.new(2, H, L), origin * CFrame.new(W / 2 + 1, H / 2, L / 2), tint)
	wall(model, Vector3.new(W + 4, H, 2), origin * CFrame.new(0, H / 2, -1), tint)
	wall(model, Vector3.new(W + 4, H, 2), origin * CFrame.new(0, H / 2, L + 1), tint)
	local tubes = {}
	for z = 10, L - 10, 20 do
		local t = light(model, origin * CFrame.new(0, H - 0.35, z), nil, 1.3 * (1 - z / L * 0.7))
		table.insert(tubes, t)
		for _, side in { -1, 1 } do
			local cf = origin * CFrame.new(side * (W / 2 - 0.1), 0, z + 6) * CFrame.Angles(0, math.rad(side * 90), 0)
			part(model, Vector3.new(4, 8.2, 0.25), cf * CFrame.new(0, 4.1, 0), Color3.fromRGB(120 + rng:NextInteger(-10, 10), 94, 66), Enum.Material.Wood, true)
		end
	end
	sound(floor, "Lullaby", 0.25, 0.62)
	return origin * CFrame.new(0, 3.5, 5), origin.Position + Vector3.new(0, 0, L - 2), tubes
end

-- An office floor where every screen says your name.
local function buildOffice(model)
	local W, H, L = 70, 16, 90
	local origin = ZONE_ORIGIN * CFrame.new(400, 0, 0)
	local floor = part(model, Vector3.new(W + 4, 1, L + 4), origin * CFrame.new(0, -0.5, L / 2), Color3.fromRGB(150, 140, 110), Enum.Material.Plastic, true)
	texture(floor, CARPET, Enum.NormalId.Top, 6, Color3.new(0.8, 0.82, 0.7))
	local ceiling = part(model, Vector3.new(W + 4, 1, L + 4), origin * CFrame.new(0, H + 0.5, L / 2), Color3.fromRGB(150, 132, 92), Enum.Material.SmoothPlastic, true)
	texture(ceiling, CEILING, Enum.NormalId.Bottom, 25)
	local tint = Color3.new(0.85, 0.92, 0.85)
	wall(model, Vector3.new(2, H, L), origin * CFrame.new(-W / 2 - 1, H / 2, L / 2), tint)
	wall(model, Vector3.new(2, H, L), origin * CFrame.new(W / 2 + 1, H / 2, L / 2), tint)
	wall(model, Vector3.new(W + 4, H, 2), origin * CFrame.new(0, H / 2, -1), tint)
	wall(model, Vector3.new(W + 4, H, 2), origin * CFrame.new(0, H / 2, L + 1), tint)
	for x = -W / 2 + 12, W / 2 - 12, 20 do
		for z = 14, L - 18, 14 do
			light(model, origin * CFrame.new(x, H - 0.35, z), Color3.fromRGB(225, 255, 230), 0.9)
			local desk = origin * CFrame.new(x, 0, z)
			part(model, Vector3.new(6, 0.3, 3), desk * CFrame.new(0, 2.9, 0), Color3.fromRGB(140, 130, 110), Enum.Material.Wood, true)
			part(model, Vector3.new(6.4, 4.5, 0.3), desk * CFrame.new(0, 2.25, 1.8), Color3.fromRGB(110, 116, 120), Enum.Material.Fabric, true)
			local screen = part(model, Vector3.new(1.8, 1.4, 0.1), desk * CFrame.new(0, 3.9, 0.6), Color3.fromRGB(10, 22, 12), Enum.Material.SmoothPlastic)
			part(model, Vector3.new(2.2, 1.8, 1.6), desk * CFrame.new(0, 3.9, 1.4), Color3.fromRGB(168, 160, 136), Enum.Material.SmoothPlastic)
			local gui = Instance.new("SurfaceGui")
			gui.Face = Enum.NormalId.Front
			gui.LightInfluence = 0
			gui.Brightness = 1.2
			gui.Parent = screen
			local t = Instance.new("TextLabel")
			t.BackgroundTransparency = 1
			t.Size = UDim2.fromScale(1, 1)
			t.TextScaled = true
			t.FontFace = Font.fromEnum(Enum.Font.Code)
			t.TextColor3 = Color3.fromRGB(120, 255, 140)
			t.Text = string.upper(player.DisplayName)
			t.Parent = gui
		end
	end
	sound(floor, "Typing", 0.3, 0.8)
	return origin * CFrame.new(0, 3.5, 5), origin.Position + Vector3.new(0, 0, L - 2), {}
end

local BUILDERS = { buildCorridor, buildOffice }

----------------------------------------------------------------------
-- The doorway, going in, coming back
----------------------------------------------------------------------

local function cleanupDoorway()
	if doorway then
		doorway.model:Destroy()
		doorway = nil
	end
	if state == "offered" then
		state = "idle"
	end
end

-- A dark doorway; at is on the floor, facing is the way it faces.
local function exitDoor(model, at, facing)
	local cf = CFrame.lookAt(at, at + facing)
	part(model, Vector3.new(0.45, 8.6, 0.6), cf * CFrame.new(-2.3, 4.3, 0), Color3.fromRGB(96, 74, 50), Enum.Material.Wood, true)
	part(model, Vector3.new(0.45, 8.6, 0.6), cf * CFrame.new(2.3, 4.3, 0), Color3.fromRGB(96, 74, 50), Enum.Material.Wood, true)
	part(model, Vector3.new(5.05, 0.45, 0.6), cf * CFrame.new(0, 8.6, 0), Color3.fromRGB(96, 74, 50), Enum.Material.Wood, true)
	part(model, Vector3.new(4.2, 8.2, 0.2), cf * CFrame.new(0, 4.1, 0.2), Color3.new(0, 0, 0), Enum.Material.Neon)
end

local function leaveZone(reason)
	if not zone then
		return
	end
	local z = zone
	zone = nil
	local character = player.Character
	if character and alive() then
		character:PivotTo(z.returnCf)
	end
	z.model:Destroy()
	state = "idle"
	lastZone = os.clock()
	workspace.CurrentCamera:SetAttribute("PhantomActive", nil)
	workspace.CurrentCamera:SetAttribute("VHSGlitch", os.clock())
	workspace.CurrentCamera:SetAttribute("VHSRewind", os.clock())
	cleanupDoorway()
end

local function enterZone()
	local r = root()
	if not r or not doorway then
		return
	end
	local model = Instance.new("Model")
	model.Name = "PhantomZone"
	local build = BUILDERS[rng:NextInteger(1, #BUILDERS)]
	local entry, exitPoint = build(model)
	-- the way back: right behind where you arrive, and a door at the far end
	local entryFloor = entry.Position - Vector3.new(0, 3.5, 0)
	exitDoor(model, entryFloor - entry.LookVector * 3.6, entry.LookVector)
	exitDoor(model, exitPoint, -entry.LookVector)
	model.Parent = workspace
	local returnCf = CFrame.lookAt(doorway.center + doorway.normal * 3.5, doorway.center + doorway.normal * 10)
	zone = { model = model, entry = entry, exitPoint = exitPoint, backPoint = entry.Position - entry.LookVector * 3, entered = os.clock(), returnCf = returnCf + Vector3.new(0, 3.5 - (doorway.center.Y - doorway.floorY), 0) }
	state = "inside"
	doorway.model:Destroy()
	doorway = nil
	workspace.CurrentCamera:SetAttribute("PhantomActive", true)
	workspace.CurrentCamera:SetAttribute("VHSGlitch", os.clock())
	player.Character:PivotTo(entry)
end

-- A doorway in a wall a little way ahead of you.
local function offerDoorway()
	local r = root()
	local map = workspace:FindFirstChild("Map")
	if not r or not map then
		return false
	end
	rayParams.FilterDescendantsInstances = { map }
	local camera = workspace.CurrentCamera
	local look = camera.CFrame.LookVector * Vector3.new(1, 0, 1)
	if look.Magnitude < 0.1 then
		return false
	end
	look = look.Unit
	local origin = r.Position + Vector3.new(0, 1.5, 0)
	for _ = 1, 14 do
		local dir = CFrame.Angles(0, math.rad(rng:NextNumber(-25, 25)), 0):VectorToWorldSpace(look)
		local hit = workspace:Raycast(origin, dir * 70, rayParams)
		if hit and hit.Distance > 16 and math.abs(hit.Normal.Y) < 0.1 and hit.Instance.Size.Y > 10 then
			local normal = Vector3.new(hit.Normal.X, 0, hit.Normal.Z).Unit
			local along = Vector3.new(-normal.Z, 0, normal.X)
			local down = workspace:Raycast(hit.Position + normal * 1.5, Vector3.new(0, -20, 0), rayParams)
			if down then
				local floorY = down.Position.Y
				local base = Vector3.new(hit.Position.X, floorY, hit.Position.Z)
				local flat = true
				for _, sOff in { -3, 0, 3 } do
					for _, h in { 2, 8 } do
						local probe = workspace:Raycast(base + Vector3.new(0, h, 0) + normal + along * sOff, -normal * 2, rayParams)
						if not probe or math.abs(probe.Distance - 1) > 0.25 then
							flat = false
						end
					end
				end
				if flat then
					local cf = CFrame.lookAt(base + normal * 0.08, base + normal * 10)
					local model = Instance.new("Model")
					model.Name = "PhantomDoorway"
					local frame = Color3.fromRGB(110, 92, 60)
					part(model, Vector3.new(0.6, 9, 0.5), cf * CFrame.new(-2.6, 4.5, 0), frame, Enum.Material.Wood)
					part(model, Vector3.new(0.6, 9, 0.5), cf * CFrame.new(2.6, 4.5, 0), frame, Enum.Material.Wood)
					part(model, Vector3.new(5.8, 0.6, 0.5), cf * CFrame.new(0, 9, 0), frame, Enum.Material.Wood)
					part(model, Vector3.new(4.6, 8.7, 0.05), cf * CFrame.new(0, 4.35, 0.05), Color3.new(0, 0, 0), Enum.Material.Neon)
					model.Parent = workspace
					doorway = { model = model, center = base + Vector3.new(0, 4, 0), floorY = floorY, normal = normal, born = os.clock() }
					state = "offered"
					return true
				end
			end
		end
	end
	return false
end

local function eligible()
	local sanity = level0:GetAttribute("Sanity") or 100
	local start = level0:GetAttribute("LevelStart")
	local r = root()
	if not r or not alive() or (sanity < 75 and sanity > 30) then
		return false
	end
	if typeof(start) ~= "number" or workspace:GetServerTimeNow() - start < 45 then
		return false
	end
	if r.Position.Y > 100 or player.Character:GetAttribute("Hidden") then
		return false -- not from inside another room or a locker
	end
	if (workspace.CurrentCamera:GetAttribute("VHSInterference") or 0) > 0.2 then
		return false -- not with the monster nearby
	end
	return os.clock() - lastZone > 480
end

player.CharacterAdded:Connect(function()
	if zone then
		zone.model:Destroy()
		zone = nil
		workspace.CurrentCamera:SetAttribute("PhantomActive", nil)
	end
	cleanupDoorway()
	state = "idle"
end)

RunService.Heartbeat:Connect(function()
	local now = os.clock()
	local r = root()
	if state == "idle" then
		if player:GetAttribute("PhantomTest") then
			player:SetAttribute("PhantomTest", nil)
			offerDoorway()
		elseif now >= nextCheck then
			nextCheck = now + 15
			if eligible() and rng:NextNumber() < 0.15 then
				offerDoorway()
			end
		end
	elseif state == "offered" and doorway then
		if not r then
			cleanupDoorway()
			return
		end
		local d = (r.Position - doorway.center) * Vector3.new(1, 0, 1)
		local toWall = (r.Position - doorway.center):Dot(doorway.normal)
		-- walked into it
		if d.Magnitude < 3.2 and toWall < 2.6 then
			enterZone()
		elseif d.Magnitude > 100 or now - doorway.born > 45 then
			cleanupDoorway()
		end
	elseif state == "inside" and zone then
		if not r or not alive() then
			leaveZone("dead")
			return
		end
		local p = r.Position
		local toExit = Vector2.new(p.X - zone.exitPoint.X, p.Z - zone.exitPoint.Z).Magnitude
		local toBack = Vector2.new(p.X - zone.backPoint.X, p.Z - zone.backPoint.Z).Magnitude
		if toExit < 3 or toBack < 2.2 or now - zone.entered > MAX_TIME or p.Y < 250 then
			leaveZone("done")
		end
	end
end)
