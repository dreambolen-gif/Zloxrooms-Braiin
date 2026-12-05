-- Run manually from the Free Roam Studio Edit command bar with require(module).install().
-- The five model assets must be readable by the experience. Leaves saving to the owner.
local Installer = {}
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local InsertService = game:GetService("InsertService")

local function importMeshes(spec)
	local raw = InsertService:LoadAsset(spec.id)
	local target = Instance.new("Model")
	target.Name = spec.name
	target:SetAttribute("SourceModelAssetId", tostring(spec.id))
	for _, part in raw:GetDescendants() do
		if part:IsA("MeshPart") then
			assert(part:FindFirstChildOfClass("SurfaceAppearance"), spec.name .. " is missing its PBR material")
			local cf = part.CFrame
			part.Size *= spec.scale
			part.CFrame = cf.Rotation + cf.Position * spec.scale
			part.PivotOffset = CFrame.identity
			part.Anchored = true
			part.CanCollide, part.CanTouch, part.CanQuery, part.CastShadow = false, false, false, false
			part.Color = Color3.new(1, 1, 1)
			part.Parent = target
		end
	end
	raw:Destroy()
	return target
end

local function fitBed(bed)
	local frame = assert(bed:FindFirstChildWhichIsA("MeshPart"))
	assert(math.abs(frame.Size.Y - 3.46) < .02)
	frame.Name = "BedFrame"
	frame.CFrame = CFrame.new(0, 1.73, 0)
	frame.PivotOffset = CFrame.new(0, -1.73, 0)
	bed.PrimaryPart = frame
	local socket = Instance.new("Attachment")
	socket.Name = "TeddySupport"
	socket.Position = Vector3.new(0, .57, -2.6)
	socket.Parent = frame
	local proxies = {
		{"Collision_Mattress", Vector3.new(0, 1.71, 0), Vector3.new(3.4, .58, 7.2)},
		{"Collision_Head", Vector3.new(0, 1.73, -3.7), Vector3.new(3.74, 3.46, .14)},
		{"Collision_Foot", Vector3.new(0, 1.13, 3.7), Vector3.new(3.74, 2.26, .14)},
		{"Support_Pillow", Vector3.new(0, 2.15, -2.6), Vector3.new(.84, .30, .6)},
	}
	for _, def in proxies do
		local part = Instance.new("Part")
		part.Name, part.Position, part.Size = def[1], def[2], def[3]
		part.Anchored, part.CanCollide, part.CanQuery = true, true, true
		part.Transparency, part.CastShadow, part.CanTouch = 1, false, false
		part:SetAttribute("CollisionProxy", true)
		part.Parent = bed
	end
end

local function fit(spec, model, original)
	if spec.name == "AsylumBed" then
		fitBed(model)
	elseif spec.name == "EntityWaiter" then
		for _, part in model:GetChildren() do
			part.Name = if part.Name:find("Head") then "Head" else "Body"
			part.CastShadow = true
		end
		assert(model:FindFirstChild("Head") and model:FindFirstChild("Body") and #model:GetChildren() == 2)
		local cf, size = model:GetBoundingBox()
		assert(math.abs(size.Y - 9.64) < .05)
		model.WorldPivot = CFrame.new(0, cf.Y - size.Y / 2, 0)
	elseif spec.name == "AcousticCeiling" then
		assert(#model:GetChildren() == 16)
		for _, part in model:GetChildren() do
			local w, d = part.Name:match("^L0Acoustic(%d)x(%d)$")
			assert(w and math.abs(part.Size.X - tonumber(w) * 12) < .01 and math.abs(part.Size.Z - tonumber(d) * 12) < .01)
			part.SurfaceAppearance.Color = Color3.fromRGB(184, 178, 161)
		end
	elseif spec.name == "L0TrofferPair" then
		assert(model:FindFirstChild("Body") and model:FindFirstChild("Lamp"))
		model.WorldPivot = CFrame.identity
		model.Lamp.Material = Enum.Material.Neon
	elseif spec.name == "L0WallCap" then
		local reference = assert(original and original:FindFirstChild("WallCap"), "Original wall cap needed for kit-relative transform")
		local part = assert(model:FindFirstChildWhichIsA("MeshPart"))
		local pivot = original:GetPivot()
		part.Name, part.Size, part.CFrame, part.PivotOffset = "WallCap", reference.Size, reference.CFrame, reference.PivotOffset
		part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = reference.CanCollide, reference.CanQuery, reference.CanTouch, reference.CastShadow
		if original.PrimaryPart == reference then model.PrimaryPart = part else model.WorldPivot = pivot end
	end
end

function Installer.install()
	assert(RunService:IsStudio() and not RunService:IsRunning() and game.PlaceId == 70651096295101, "Open Free Roam in Studio Edit")
	local kit = assert(ServerStorage:FindFirstChild("FreeRunPropKit"))
	local modules = assert(kit:FindFirstChild("Modules"))
	local specs = {
		{name="AsylumBed", parent=kit.Asylum, id=92835008070071, scale=1},
		{name="EntityWaiter", parent=modules, id=130126887266221, scale=1/.28},
		{name="AcousticCeiling", parent=modules, id=112472518504656, scale=1/.28},
		{name="L0TrofferPair", parent=modules, id=77776612782287, scale=1/.28},
		{name="L0WallCap", parent=modules, id=101941737753351, scale=1},
	}
	local archive = ServerStorage:FindFirstChild("Archive_FreeRoam_PreQuality")
	local staged = {}
	for _, spec in specs do
		local old = spec.parent:FindFirstChild(spec.name)
		if old and old:GetAttribute("SourceModelAssetId") == tostring(spec.id) then continue end
		assert(not (old and archive and archive:FindFirstChild(spec.name)), "Inspect existing archive for " .. spec.name)
		local model = importMeshes(spec)
		fit(spec, model, old or (archive and archive:FindFirstChild(spec.name)))
		table.insert(staged, {old=old, model=model, parent=spec.parent})
	end
	if #staged > 0 and not archive then
		archive = Instance.new("Folder")
		archive.Name = "Archive_FreeRoam_PreQuality"
		archive.Parent = ServerStorage
	end
	for _, item in staged do
		if item.old then item.old.Parent = archive end
		item.model.Parent = item.parent
	end
	kit.L0Baseboard.Color = Color3.fromRGB(120, 110, 78)
	local legacy = workspace:FindFirstChild("VOLUMIKA")
	if legacy and legacy:FindFirstChild("Settings") then legacy.Settings:SetAttribute("Enabled", false) end
	return #staged
end

return Installer
