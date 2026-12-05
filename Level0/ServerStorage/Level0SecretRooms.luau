local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")

local Rooms = {}
local rng = Random.new()
local visits = {}
local installed = {}
local nextVisit = {}
local activeDoor
local STAY_COOLDOWN = 240

local origins = {
	SkylightCourt = Vector3.new(-12000, 288, 200),
	EmptyOffice = Vector3.new(-12700, 288, 200),
}
local roomIds = { "SkylightCourt", "EmptyOffice" }

local function rootOf(p)
	local character = p.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and humanoid and humanoid.Health > 0 then return root, character, humanoid end
end

local function insideMainMap(pos)
	return pos.Y > -8 and pos.Y < 40 and pos.X > -150 and pos.X < 1600 and pos.Z > -600 and pos.Z < 1250
end

local function canEnter(p, force)
	local root, character, humanoid = rootOf(p)
	if not root or not insideMainMap(root.Position) or visits[p] or character:GetAttribute("Hidden")
		or p:GetAttribute("InXmasRoom") or p:GetAttribute("XmasNoclip") == "in"
		or p:GetAttribute("Spectating") then return nil end
	if not force and (nextVisit[p] or 0) > os.clock() then return nil end
	return root, character, humanoid
end

local function makeHelper(name, size, cframe, parent, collidable)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.Transparency = 1
	part.CanCollide = collidable
	part.CanTouch = false
	part.CanQuery = collidable
	part.CastShadow = false
	part.Parent = parent
	return part
end

local function mapReturn(p, saved)
	local map = workspace:FindFirstChild("Map")
	if not map then return saved end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { map }
	params.RespectCanCollide = true
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = { p.Character, workspace:FindFirstChild("Level0SecretRooms") }
	overlap.RespectCanCollide = true
	for _, delta in { Vector3.zero, Vector3.xAxis * 4, -Vector3.xAxis * 4, Vector3.zAxis * 4, -Vector3.zAxis * 4 } do
		local point = saved.Position + delta
		local floor = workspace:Raycast(point + Vector3.yAxis, -Vector3.yAxis * 9, params)
		if floor then
			local candidate = floor.Position + Vector3.yAxis * 3.35
			local blocking = workspace:GetPartBoundsInBox(CFrame.new(candidate), Vector3.new(2.3, 4.0, 2.3), overlap)
			if #blocking == 0 then return CFrame.new(candidate) * saved.Rotation end
		end
	end
	local spawn = workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	return if spawn then spawn.CFrame + Vector3.yAxis * (spawn.Size.Y / 2 + 3) else saved
end

local function release(p, visit)
	if visits[p] ~= visit then return end
	visits[p] = nil
	p:SetAttribute("SecretRoom", nil)
	p:SetAttribute("SecretRoomTravel", nil)
end

local function finish(p, bypass)
	local visit = visits[p]
	if not visit or visit.leaving or not visit.arrived then return false, "No active room visit" end
	local root, character = rootOf(p)
	if not root or character ~= visit.character then
		release(p, visit)
		return false, "Visit ended"
	end
	if not bypass and (root.Position - visit.room.exit.Position).Magnitude > 11 then
		return false, "Too far from the door"
	end
	visit.leaving = true
	p:SetAttribute("SecretRoomTravel", "out")
	task.delay(0.45, function()
		if visits[p] ~= visit then return end
		local current, currentCharacter = rootOf(p)
		if current and currentCharacter == visit.character then
			current.CFrame = mapReturn(p, visit.back)
			current.AssemblyLinearVelocity = Vector3.zero
			current.AssemblyAngularVelocity = Vector3.zero
		end
		release(p, visit)
	end)
	return true, "Returning to Level 0"
end

local function loadRoom(id)
	local cached = installed[id]
	if cached then return cached end
	local templates = ServerStorage:FindFirstChild("Level0SecretRoomKit")
	local template = templates and templates:FindFirstChild(id)
	local origin = origins[id]
	if not template or not origin then return nil end
	local live = workspace:FindFirstChild("Level0SecretRooms")
	if not live then
		live = Instance.new("Folder")
		live.Name = "Level0SecretRooms"
		live.Parent = workspace
	end
	local model = template:Clone()
	model:PivotTo(CFrame.new(origin))
	local entry = model:FindFirstChild("Arrival")
	local exit = model:FindFirstChild("Exit")
	local prompt = exit and exit:FindFirstChildWhichIsA("ProximityPrompt")
	if not entry or not prompt then model:Destroy() return nil end
	prompt.Triggered:Connect(function(p)
		local visit = visits[p]
		if visit and visit.room.model == model then finish(p, false) end
	end)
	cached = { id = id, model = model, entry = entry, exit = exit, origin = origin }
	installed[id] = cached
	model.Parent = live
	return cached
end

function Rooms.Enter(p, id, travel, force)
	local root, character = canEnter(p, force)
	if not root then return false, "Player must be in Level 0" end
	if id == "random" then
		local kit = ServerStorage:FindFirstChild("Level0SecretRoomKit")
		local available = {}
		for _, key in roomIds do
			if kit and kit:FindFirstChild(key) then table.insert(available, key) end
		end
		if #available == 0 then return false, "Room models are unavailable" end
		id = available[rng:NextInteger(1, #available)]
	end
	local room = loadRoom(id)
	if not room then return false, "Room models are unavailable" end

	local visit = { back = root.CFrame, character = character, room = room }
	visits[p] = visit
	nextVisit[p] = os.clock() + STAY_COOLDOWN
	p:SetAttribute("SecretRoomTravel", travel)
	task.delay(if travel == "fall" then 0.85 else 0.48, function()
		if visits[p] ~= visit then return end
		local current, currentCharacter = rootOf(p)
		if not current or currentCharacter ~= character or not insideMainMap(current.Position) then
			release(p, visit)
			return
		end
		current.CFrame = room.entry.CFrame
		current.AssemblyLinearVelocity = Vector3.zero
		current.AssemblyAngularVelocity = Vector3.zero
		visit.arrived = true
		p:SetAttribute("SecretRoom", id)
		p:SetAttribute("SecretRoomTravel", nil)
	end)
	return true, id
end

function Rooms.Return(p)
	return finish(p, true)
end

function Rooms.PlaceDoor(p, force)
	if activeDoor and activeDoor.Parent then return false, "A stray door is already openable" end
	local root = canEnter(p, force)
	local map = workspace:FindFirstChild("Map")
	local kit = ServerStorage:FindFirstChild("Level0PropKit")
	local source = kit and kit:FindFirstChild("L0Door")
	local templates = ServerStorage:FindFirstChild("Level0SecretRoomKit")
	if not root or not map or not source or not source:IsA("BasePart") or not templates or #templates:GetChildren() == 0 then
		return false, "No suitable place or room"
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { map }
	params.RespectCanCollide = true
	local spot
	for i = 1, 12 do
		local angle = i * math.pi / 6
		local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local position = root.Position + Vector3.yAxis * 1
		local hit = workspace:Raycast(position, dir * 33, params)
		if hit and hit.Distance >= 6 and math.abs(hit.Normal.Y) < 0.1 and hit.Instance.Size.Y > 10 then
			local floor = workspace:Raycast(hit.Position + hit.Normal * 2, -Vector3.yAxis * 8, params)
			local clear = floor and not workspace:Raycast(hit.Position + hit.Normal * 0.9, hit.Normal * 4, params)
			if clear then
				spot = CFrame.lookAt(Vector3.new(hit.Position.X, floor.Position.Y + source.Size.Y / 2, hit.Position.Z),
					Vector3.new(hit.Position.X, floor.Position.Y + source.Size.Y / 2, hit.Position.Z) + hit.Normal)
				break
			end
		end
	end
	if not spot then return false, "No clear wall nearby" end
	local door = source:Clone()
	door.Name = "StrayDoor"
	door.Anchored, door.CanCollide, door.CanQuery, door.CanTouch = true, false, false, false
	door.CFrame = spot * CFrame.new(0, 0, -source.Size.Z / 2 - 0.05)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Open"
	prompt.ObjectText = "Unmarked door"
	prompt.HoldDuration = 0.35
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = true
	prompt.Parent = door
	prompt.Triggered:Connect(function(player)
		local r = canEnter(player, player == p and force)
		if not r or (r.Position - door.Position).Magnitude > 11 or activeDoor ~= door then return end
		local ok = Rooms.Enter(player, "random", "door", player == p and force)
		if ok then door:Destroy() activeDoor = nil end
	end)
	activeDoor = door
	door.Parent = workspace
	task.delay(90, function()
		if activeDoor == door then activeDoor = nil door:Destroy() end
	end)
	return true, "Unmarked door nearby"
end

Players.PlayerRemoving:Connect(function(p)
	visits[p] = nil
	nextVisit[p] = nil
end)

task.spawn(function()
	while true do
		task.wait(0.8)
		for p, visit in visits do
			local root, character = rootOf(p)
			if not root or character ~= visit.character then
				release(p, visit)
			elseif visit.arrived and not visit.leaving then
				local delta = root.Position - visit.room.origin
				if delta.Y < -11 or math.abs(delta.X) > 150 or math.abs(delta.Z) > 115 then
					finish(p, true)
				end
			end
		end
	end
end)

return Rooms
