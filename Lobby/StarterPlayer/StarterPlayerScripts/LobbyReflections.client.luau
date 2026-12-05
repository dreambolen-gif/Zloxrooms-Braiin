-- Real floor reflections for the Dispatch Hall. Roblox has no reflection shader, so this builds a
-- mirrored copy of the room under the floor, on this client only, and lets the glossy floor show
-- it faintly. The copy can't be touched, has no prompts or tags, and is skipped on low settings.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local FLOOR_Y = 300
local FLOOR_SEE_THROUGH = 0.12 -- enough to read as polish; more makes the tiles look like glass
local SHADE = 0.34

local function allowed()
	if player:GetAttribute("LobbyReducedFX") then
		return false
	end
	local level = UserSettings():GetService("UserGameSettings").SavedQualityLevel.Value
	local touchOnly = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	return not touchOnly and (level == 0 or level >= 7)
end

local function mirrored(cf)
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
	return CFrame.new(x, 2 * FLOOR_Y - y, z, r00, -r01, r02, -r10, r11, -r12, r20, -r21, r22)
end

local function reflects(part, area)
	local wall = part:GetAttribute("Surface") == "wall" or part:GetAttribute("MirrorKeep") == true -- replaced by a kit mesh, but still reflected
	if (part.Transparency > 0.6 and not wall) or part:FindFirstAncestor("Cinematic") or part:FindFirstAncestor("FloorTiles") or part:FindFirstAncestor("WallKit") or part:FindFirstAncestor("PropKit") or part:GetAttribute("Surface") == "floor" then
		return false
	end
	if part.Position.Y < FLOOR_Y + 0.2 or part.Size.Magnitude < 1.6 then
		return false
	end
	return part:IsDescendantOf(area)
end

local floors, slabs, mirror = {}, {}, nil

local function build(area)
	mirror = Instance.new("Folder")
	mirror.Name = "LobbyMirror"
	local count = 0
	for _, part in area:GetDescendants() do
		if part:IsA("BasePart") and reflects(part, area) then
			local copy = part:Clone()
			copy:ClearAllChildren()
			for _, tag in CollectionService:GetTags(copy) do
				CollectionService:RemoveTag(copy, tag)
			end
			for name in copy:GetAttributes() do
				copy:SetAttribute(name, nil)
			end
			copy.Anchored, copy.CanCollide, copy.CanQuery, copy.CanTouch, copy.CastShadow = true, false, false, false, false
			copy.CFrame = mirrored(part.CFrame)
			copy.Transparency = 0
			if part.Material ~= Enum.Material.Neon then
				-- self-lit at a fraction of its colour: reads as a soft reflection and needs no extra lights
				copy.MaterialVariant = ""
				copy.Material = Enum.Material.Neon
				copy.Color = Color3.new(part.Color.R * SHADE, part.Color.G * SHADE, part.Color.B * SHADE)
			else
				copy.Color = Color3.new(part.Color.R * 0.72, part.Color.G * 0.72, part.Color.B * 0.72)
			end
			copy.Parent = mirror
			count += 1
			if count % 150 == 0 then
				task.wait()
			end
		end
	end
	mirror.Parent = workspace
	return count
end

local function setFloors(on)
	for _, part in floors do
		part.Transparency = if on then FLOOR_SEE_THROUGH else 0
	end
	for _, part in slabs do -- the solid slab under the tiles still collides; it just stops hiding the mirror
		part.Transparency = if on then 1 else 0
	end
	if mirror then
		mirror.Parent = if on then workspace else nil
	end
end

task.wait(3) -- hall or room mode has been chosen
local area = workspace:FindFirstChild("Site0Lobby")
if not area then
	return
end
for _, part in area:GetDescendants() do
	if part:IsA("BasePart") then
		if CollectionService:HasTag(part, "LobbyGlossFloor") then
			table.insert(floors, part)
		elseif part:GetAttribute("Surface") == "floor" and math.min(part.Size.X, part.Size.Y, part.Size.Z) >= 0.9 then
			table.insert(slabs, part)
		end
	end
end
local tooSlow = false
local on = allowed()
if on then
	player:SetAttribute("LobbyMirrorParts", build(area))
	setFloors(true)
	-- if this computer can't hold a smooth frame rate, drop the reflections and keep the game fluid
	if not RunService:IsStudio() then
		task.spawn(function()
			task.wait(6)
			local frames, started, focused = 0, os.clock(), true
			local blur = UserInputService.WindowFocusReleased:Connect(function()
				focused = false
			end)
			local count = RunService.RenderStepped:Connect(function()
				frames += 1
			end)
			task.wait(6)
			count:Disconnect()
			blur:Disconnect()
			if focused and frames / (os.clock() - started) < 38 then
				tooSlow = true
				setFloors(false)
			end
		end)
	end
end
player:GetAttributeChangedSignal("LobbyReducedFX"):Connect(function()
	local want = allowed() and not tooSlow
	if want and not mirror then
		build(area)
	end
	setFloors(want)
end)
