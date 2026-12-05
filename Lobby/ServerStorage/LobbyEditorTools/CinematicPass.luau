-- Editor tool: the Lobby's lighting and material pass. Safe to run again; it never touches scripts.
-- require(this).apply() rebuilds the look. Roblox has no custom shaders or ray tracing for
-- experiences, so this uses the Realistic lighting style, shadowed local lights, built-in PBR
-- materials, and additive Beams plus dust for the volumetric-looking shafts.

local Lighting = game:GetService("Lighting")
local CollectionService = game:GetService("CollectionService")

local Pass = {}

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

Pass.SURFACES = {
	wall = { color = rgb(198, 183, 148), material = Enum.Material.Plaster },
	wains = { color = rgb(88, 100, 86), material = Enum.Material.Plastic },
	ceiling = { color = rgb(166, 160, 142), material = Enum.Material.Plaster },
	floor = { color = rgb(104, 100, 86), material = Enum.Material.SmoothPlastic, reflectance = 0.04 },
	carpet = { color = rgb(92, 88, 66), material = Enum.Material.Fabric },
	border = { color = rgb(70, 74, 62), material = Enum.Material.SmoothPlastic },
	trim = { color = rgb(104, 106, 94), material = Enum.Material.Metal },
}

-- original material + colour -> surface. Only original values match, so hand-made props stay.
local ORIGINAL = {
	["Concrete 146,148,143"] = "wall",
	["SmoothPlastic 92,96,93"] = "wains",
	["SmoothPlastic 58,60,59"] = "ceiling",
	["SmoothPlastic 92,94,90"] = "floor",
	["SmoothPlastic 88,90,86"] = "floor",
	["SmoothPlastic 86,88,84"] = "floor",
	["SmoothPlastic 64,68,66"] = "carpet",
	["SmoothPlastic 70,72,68"] = "border",
	["Metal 78,82,80"] = "trim",
	["Metal 72,76,74"] = "trim",
}

local function key(part)
	local c = part.Color
	return ("%s %d,%d,%d"):format(part.Material.Name, math.round(c.R * 255), math.round(c.G * 255), math.round(c.B * 255))
end

function Pass.surfaces(root)
	local count = 0
	for _, part in root:GetDescendants() do
		if part:IsA("BasePart") and not part:FindFirstAncestor("Cinematic") then
			local name = part:GetAttribute("Surface") or ORIGINAL[key(part)]
			local surface = name and Pass.SURFACES[name]
			if surface then
				part:SetAttribute("Surface", name)
				part.Color = surface.color
				part.Material = surface.material
				part.Reflectance = surface.reflectance or 0
				count += 1
			end
		end
	end
	return count
end

function Pass.lighting()
	Lighting.LightingStyle = Enum.LightingStyle.Realistic
	Lighting.PrioritizeLightingQuality = true
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.16
	Lighting.Brightness = 0
	Lighting.ClockTime = 14
	Lighting.Ambient = rgb(46, 45, 42)
	Lighting.OutdoorAmbient = rgb(34, 33, 31)
	Lighting.EnvironmentDiffuseScale = 0.28
	Lighting.EnvironmentSpecularScale = 0.32
	Lighting.ExposureCompensation = 0
	local bloom = Lighting:FindFirstChild("Bloom")
	if bloom then
		bloom.Intensity, bloom.Size, bloom.Threshold = 0.2, 22, 2.1
	end
	local grade = Lighting:FindFirstChild("ColorCorrection")
	if grade then
		grade.Brightness, grade.Contrast, grade.Saturation = 0, 0.1, -0.04
		grade.TintColor = rgb(255, 250, 240)
	end
	local atmosphere = Lighting:FindFirstChild("Atmosphere")
	if atmosphere then
		atmosphere.Density, atmosphere.Haze, atmosphere.Glare, atmosphere.Offset = 0.05, 0.5, 0, 0.2
		atmosphere.Color, atmosphere.Decay = rgb(196, 186, 160), rgb(120, 108, 84)
	end
end

-- Ceiling fixtures throw light downward, so chairs and desks get real contact shadows.
function Pass.fixtures(root, settings)
	local index = 0
	for _, model in root:GetDescendants() do
		if model:IsA("Model") and model.Name == "LightFixture" then
			local tube = model:FindFirstChild("Tube")
			if tube then
				index += 1
				for _, old in tube:GetChildren() do
					if old:IsA("Light") then
						old:Destroy()
					end
				end
				local spot = Instance.new("SpotLight")
				spot.Name = "FixtureLight"
				spot.Face = Enum.NormalId.Bottom
				spot.Angle = settings.angle
				spot.Range = settings.range
				spot.Brightness = settings.brightness
				spot.Color = settings.color
				spot.Shadows = index % settings.shadowEvery == 0
				spot.Parent = tube
			end
		end
	end
	return index
end

-- Idle warning lamps stop washing the walls red; the spinning alarm has its own light.
function Pass.quietBeacons(root)
	for _, d in root:GetDescendants() do
		if d:IsA("PointLight") and d.Parent and d.Parent.Name == "Lamp" then
			d.Brightness, d.Range, d.Shadows = 0.1, 5, false
		end
	end
end

local function holder(root)
	local old = root:FindFirstChild("Cinematic")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "Cinematic"
	folder.Parent = root
	return folder
end

local function ghost(parent, name, cf, size)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = size or Vector3.one * 0.2
	part.CFrame = cf
	part.Parent = parent
	return part
end

-- A soft shaft: four additive camera-facing ribbons, narrow over wide, so the edges fall off.
function Pass.shaft(parent, from, to, width0, width1, color, strength)
	local anchor = ghost(parent, "Shaft", CFrame.new(from))
	CollectionService:AddTag(anchor, "LobbyShaft")
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Parent, a1.Parent = anchor, anchor
	a0.WorldPosition, a1.WorldPosition = from, to
	for layer = 1, 7 do
		local scale = 1 - (layer - 1) / 7
		local beam = Instance.new("Beam")
		beam.Attachment0, beam.Attachment1 = a0, a1
		beam.FaceCamera = true
		beam.Segments = 1
		beam.Width0, beam.Width1 = width0 * scale, width1 * scale
		beam.Color = ColorSequence.new(color)
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.Brightness = 2.2
		local a = 1 - strength
		beam.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, math.min(1, a + 0.045)),
			NumberSequenceKeypoint.new(0.15, a),
			NumberSequenceKeypoint.new(0.7, math.min(1, a + 0.025)),
			NumberSequenceKeypoint.new(1, 1),
		})
		beam.Parent = anchor
	end
	return anchor
end

function Pass.dust(parent, cf, size, rate, color)
	local box = ghost(parent, "Dust", cf, size)
	CollectionService:AddTag(box, "LobbyDust")
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	emitter.Shape = Enum.ParticleEmitterShape.Box
	emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	emitter.Rate = rate
	emitter.Lifetime = NumberRange.new(7, 12)
	emitter.Speed = NumberRange.new(0.05, 0.28)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Acceleration = Vector3.new(0, -0.012, 0)
	emitter.RotSpeed = NumberRange.new(-20, 20)
	emitter.Size = NumberSequence.new(0.07)
	emitter.Color = ColorSequence.new(color)
	emitter.LightEmission = 0.7
	emitter.LightInfluence = 0.35
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.25, 0.45),
		NumberSequenceKeypoint.new(0.75, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Parent = box
	return box
end

-- Soft bounce from walls and floor, so shadows stay deep without crushing to black.
function Pass.bounce(parent, at, range, brightness, color)
	local part = ghost(parent, "Bounce", CFrame.new(at))
	local light = Instance.new("PointLight")
	light.Range = range
	light.Brightness = brightness
	light.Color = color or rgb(238, 226, 196)
	light.Shadows = false
	light.Parent = part
	return part
end

function Pass.keyLight(parent, from, at, settings)
	local part = ghost(parent, "KeyLight", CFrame.lookAt(from, at))
	local spot = Instance.new("SpotLight")
	spot.Face = Enum.NormalId.Front
	spot.Angle = settings.angle
	spot.Range = settings.range
	spot.Brightness = settings.brightness
	spot.Color = settings.color
	spot.Shadows = true
	spot.Parent = part
	return part
end

function Pass.screenGlow(root, color)
	local count = 0
	for _, terminal in CollectionService:GetTagged("LobbyTerminal") do
		if terminal:IsDescendantOf(root) then
			local screen = if terminal.Name == "Screen" then terminal else terminal:FindFirstChild("Screen", true)
			if screen and screen:IsA("BasePart") then
				local old = screen:FindFirstChild("ScreenGlow")
				if old then
					old:Destroy()
				end
				local glow = Instance.new("SurfaceLight")
				glow.Name = "ScreenGlow"
				local surface = screen:FindFirstChildWhichIsA("SurfaceGui")
				glow.Face = if surface then surface.Face else Enum.NormalId.Front
				glow.Angle = 120
				glow.Range = 6
				glow.Brightness = 0.7
				glow.Color = color
				glow.Shadows = false
				glow.Parent = screen
				count += 1
			end
		end
	end
	return count
end

function Pass.hall()
	local root = workspace.Site0Lobby
	local folder = holder(root)
	local n = Pass.surfaces(root)
	Pass.quietBeacons(root)
	local fixtures = Pass.fixtures(root.DispatchHall, { angle = 140, range = 34, brightness = 0.62, color = rgb(232, 236, 226), shadowEvery = 2 })
	for _, at in { Vector3.new(-20, 311, 12), Vector3.new(20, 311, 12), Vector3.new(-20, 311, -14), Vector3.new(20, 311, -14) } do
		Pass.bounce(folder, at, 34, 0.22)
	end

	-- Level 0's light, leaking through the observation glass
	local glass = root.Shell:FindFirstChild("ObservationGlass")
	if glass then
		glass.CastShadow = false
	end
	local warm = rgb(255, 204, 118)
	local transom = Instance.new("Part")
	transom.Name = "WindowTransom"
	transom.Anchored = true
	transom.Size = Vector3.new(36, 0.34, 0.5)
	transom.CFrame = CFrame.new(0, 311.2, -27)
	transom.Color = Pass.SURFACES.trim.color
	transom.Material = Enum.Material.Metal
	transom.Parent = folder
	for _, x in { -12, 0, 12 } do
		local from = Vector3.new(x, 314.6, -42)
		local to = Vector3.new(x * 1.15, 300.15, 0)
		Pass.keyLight(folder, from, to, { angle = 34, range = 60, brightness = 15, color = warm })
		Pass.shaft(folder, from + (to - from) * (15.3 / 42), to, 8.5, 15, rgb(255, 208, 128), 0.095)
	end
	Pass.dust(folder, CFrame.new(0, 305.5, -13), Vector3.new(38, 11, 26), 9, rgb(255, 226, 170))
	local glows = Pass.screenGlow(root, rgb(130, 255, 190))

	-- arrival corridor: cold light spilling from the elevator seam
	fixtures += Pass.fixtures(root.ArrivalCorridor, { angle = 138, range = 28, brightness = 0.72, color = rgb(226, 234, 232), shadowEvery = 2 })
	Pass.bounce(folder, Vector3.new(0, 310, 52), 28, 0.2)
	local seamFrom, seamTo = Vector3.new(0, 311.5, 73.6), Vector3.new(0, 300.15, 56)
	Pass.keyLight(folder, seamFrom, seamTo, { angle = 42, range = 30, brightness = 5, color = rgb(198, 220, 232) })
	Pass.shaft(folder, seamFrom + (seamTo - seamFrom) * 0.08, seamTo, 3.5, 9, rgb(198, 220, 232), 0.07)
	Pass.dust(folder, CFrame.new(0, 305, 64), Vector3.new(11, 9, 18), 3, rgb(214, 228, 236))

	-- records archive: warm task light over the reading desk
	fixtures += Pass.fixtures(root.RecordsArchive, { angle = 140, range = 24, brightness = 0.5, color = rgb(255, 232, 196), shadowEvery = 2 })
	Pass.bounce(folder, Vector3.new(-43, 310, 0), 20, 0.16, rgb(255, 224, 176))
	local deskFrom, deskTo = Vector3.new(-43, 312.6, 6), Vector3.new(-41, 302.95, 8)
	Pass.keyLight(folder, deskFrom, deskTo, { angle = 48, range = 18, brightness = 3.2, color = rgb(255, 222, 168) })
	Pass.shaft(folder, deskFrom, deskTo, 2.2, 6, rgb(255, 222, 168), 0.06)
	Pass.dust(folder, CFrame.new(-42, 307.5, 7), Vector3.new(6, 9, 6), 1.5, rgb(255, 232, 190))
	return { surfaces = n, fixtures = fixtures, glows = glows }
end

function Pass.room()
	local root = workspace.ObservationRoom
	local folder = holder(root)
	local n = Pass.surfaces(root)
	Pass.quietBeacons(root)
	local carpet = Pass.SURFACES.carpet.color
	for _, part in root.Shell:GetChildren() do
		if part:IsA("BasePart") and part.Size.Y < 0.2 and part.Position.Y < 300.6 then
			part.Color = carpet:Lerp(Color3.new(0, 0, 0), 0.14) -- old floor grid becomes carpet seams
			part.Material = Enum.Material.Fabric
			part:SetAttribute("Surface", nil)
		end
	end
	local fixtures = Pass.fixtures(root, { angle = 140, range = 30, brightness = 0.66, color = rgb(232, 234, 222), shadowEvery = 2 })
	Pass.bounce(folder, Vector3.new(488, 311, 0), 30, 0.2)
	Pass.bounce(folder, Vector3.new(512, 311, 0), 30, 0.2)

	-- one ventilation grille, its slats striping the light across the carpet
	local center = CFrame.new(512, 313.6, 17.05)
	local metal = Pass.SURFACES.trim.color
	local function vent(size, cf)
		local part = Instance.new("Part")
		part.Name = "VentGrille"
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Size = size
		part.CFrame = cf
		part.Color = metal
		part.Material = Enum.Material.Metal
		part.Parent = folder
	end
	vent(Vector3.new(6, 0.2, 0.3), center * CFrame.new(0, 1.2, 0))
	vent(Vector3.new(6, 0.2, 0.3), center * CFrame.new(0, -1.2, 0))
	vent(Vector3.new(0.2, 2.6, 0.3), center * CFrame.new(-3, 0, 0))
	vent(Vector3.new(0.2, 2.6, 0.3), center * CFrame.new(3, 0, 0))
	for i = -2, 2 do
		vent(Vector3.new(5.8, 0.12, 0.34), center * CFrame.new(0, i * 0.42, 0) * CFrame.Angles(math.rad(35), 0, 0))
	end
	local from, to = Vector3.new(512, 313.8, 17.9), Vector3.new(507, 300.15, 3)
	Pass.keyLight(folder, from, to, { angle = 36, range = 26, brightness = 6, color = rgb(255, 216, 150) })
	Pass.shaft(folder, from + (to - from) * 0.06, to, 5, 9, rgb(255, 216, 150), 0.07)
	Pass.dust(folder, CFrame.new(509, 307, 10), Vector3.new(9, 12, 12), 2, rgb(255, 232, 190))
	local glows = Pass.screenGlow(root, rgb(130, 255, 190))
	return { surfaces = n, fixtures = fixtures, glows = glows }
end

function Pass.apply()
	Pass.lighting()
	return { hall = Pass.hall(), room = Pass.room() }
end

return Pass
