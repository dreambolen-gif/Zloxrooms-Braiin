-- PropKit: Level 0 furniture and details built from plain parts (no external models, so
-- nothing can go missing or carry scripts). Every builder takes a CFrame on the floor whose
-- -Z (LookVector) points the way the prop faces, and returns a Model.
-- Big furniture collides (and blocks the monster's line of sight, so it's cover); small
-- clutter doesn't, so nobody gets snagged on a sheet of paper.

local CollectionService = game:GetService("CollectionService")

local Kit = {}

Kit.WALLPAPER = "rbxassetid://9457505111"
Kit.STATIC = "rbxassetid://111170376588693"

local C = {
	wood = Color3.fromRGB(116, 86, 58),
	deskTop = Color3.fromRGB(148, 124, 92),
	metal = Color3.fromRGB(126, 128, 124),
	darkMetal = Color3.fromRGB(58, 60, 58),
	beige = Color3.fromRGB(168, 160, 136),
	paper = Color3.fromRGB(190, 184, 164), -- (anything brighter glares under the tubes)
	cardboard = Color3.fromRGB(160, 122, 78),
	fabric = Color3.fromRGB(72, 80, 104),
	mattress = Color3.fromRGB(150, 142, 120),
	stain = Color3.fromRGB(70, 52, 30),
	wall = Color3.fromRGB(162, 142, 78),
	cork = Color3.fromRGB(104, 84, 52),
	locker = Color3.fromRGB(104, 112, 102),
}
Kit.Colors = C

local function A(x, y, z)
	return CFrame.Angles(math.rad(x or 0), math.rad(y or 0), math.rad(z or 0))
end
Kit.A = A

function Kit.model(name, parent)
	local m = Instance.new("Model")
	m.Name = name
	if parent then
		m.Parent = parent
	end
	return m
end

-- One part. opts: collide (default false), shape, transparency, name, reflectance, query
function Kit.part(model, size, cframe, color, material, opts)
	opts = opts or {}
	local p = Instance.new("Part")
	p.Name = opts.name or "Part"
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = opts.collide == true
	p.CanTouch = false
	p.CanQuery = opts.collide == true or opts.query == true
	p.CastShadow = opts.shadow ~= false and size.Magnitude > 1.2
	if opts.shape then
		p.Shape = opts.shape
	end
	if opts.transparency then
		p.Transparency = opts.transparency
	end
	if opts.reflectance then
		p.Reflectance = opts.reflectance
	end
	p.Parent = model
	return p
end
local part = Kit.part

local officeMeshes = game:GetService("ServerStorage"):WaitForChild("OfficeMeshes")
local function officeMesh(name, model, cf, size, keep)
 local mesh = officeMeshes[name]:Clone()
 for _, old in model:GetChildren() do
  if old:IsA("BasePart") and (not keep or not keep(old)) then
   old.Transparency = 1
   old.CastShadow = false
  end
 end
 mesh.Size = size
 mesh.CFrame = cf
 mesh.Parent = model
end

-- A vertical cylinder standing on its base (cylinders run along X).
function Kit.cylinder(model, height, diameter, cframe, color, material, opts)
	return part(model, Vector3.new(height, diameter, diameter), cframe * CFrame.new(0, height / 2, 0) * A(0, 0, 90), color, material, (function()
		local o = opts or {}
		o.shape = Enum.PartType.Cylinder
		return o
	end)())
end

-- A see-through carrier for writing / stains drawn on a wall (front face = the wall's normal).
function Kit.decalCarrier(parent, cframe, size)
	local p = Instance.new("Part")
	p.Name = "Detail"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = Vector3.new(size.X, size.Y, 0.05)
	p.CFrame = cframe
	p.Parent = parent
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 1
	gui.MaxDistance = 140
	gui.Parent = p
	return p, gui
end

function Kit.text(gui, text, font, color, transparency, rotation)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Text = text
	label.TextScaled = true
	label.FontFace = font
	label.TextColor3 = color
	label.TextTransparency = transparency or 0
	label.Rotation = rotation or 0
	label.Parent = gui
	return label
end

local function wallpaper(p, color, transparency)
	for _, face in Enum.NormalId:GetEnumItems() do
		if face ~= Enum.NormalId.Top and face ~= Enum.NormalId.Bottom then
			local t = Instance.new("Texture")
			t.Texture = Kit.WALLPAPER
			t.Face = face
			t.StudsPerTileU = 12.5
			t.StudsPerTileV = 12.5
			t.Color3 = color or Color3.new(1, 0.94, 0.9)
			t.Transparency = transparency or 0.15
			t.Parent = p
		end
	end
end
Kit.wallpaper = wallpaper

----------------------------------------------------------------------
-- Furniture
----------------------------------------------------------------------

function Kit.desk(cf, parent)
	local m = Kit.model("Desk", parent)
	part(m, Vector3.new(7, 0.3, 3.4), cf * CFrame.new(0, 2.9, 0), C.deskTop, Enum.Material.Wood, { collide = true })
	for _, x in { -3.25, 3.25 } do
		for _, z in { -1.45, 1.45 } do
			part(m, Vector3.new(0.25, 2.75, 0.25), cf * CFrame.new(x, 1.38, z), C.darkMetal, Enum.Material.Metal)
		end
	end
	part(m, Vector3.new(6.4, 1.7, 0.12), cf * CFrame.new(0, 1.9, 1.5), C.wood, Enum.Material.Wood, { collide = true })
	part(m, Vector3.new(1.6, 2.6, 3), cf * CFrame.new(2.4, 1.4, 0.1), C.wood, Enum.Material.Wood, { collide = true })
	for i = 0, 2 do
		part(m, Vector3.new(1.4, 0.7, 0.05), cf * CFrame.new(2.4, 0.55 + i * 0.85, -1.42), C.deskTop, Enum.Material.Wood)
	end
 officeMesh("Desk", m, cf*CFrame.new(0, 1.525, 0), Vector3.new(7, 3.05, 3.4))

	return m, cf * CFrame.new(0, 3.05, 0)
end

function Kit.chair(cf, parent, tipped)
	local m = Kit.model("Chair", parent)
	local base = cf
	if tipped then
		base = cf * CFrame.new(0, 0.9, 0) * A(-88, 0, 0) * CFrame.new(0, -0.9, 0) * CFrame.new(0, 0, -1)
	end
	part(m, Vector3.new(1.9, 0.35, 1.9), base * CFrame.new(0, 1.65, 0), C.fabric, Enum.Material.Fabric, { collide = not tipped })
	part(m, Vector3.new(1.9, 2.1, 0.3), base * CFrame.new(0, 2.9, 0.85) * A(-8, 0, 0), C.fabric, Enum.Material.Fabric, { collide = not tipped })
	part(m, Vector3.new(0.25, 1.4, 0.25), base * CFrame.new(0, 0.85, 0), C.darkMetal, Enum.Material.Metal)
	part(m, Vector3.new(2.2, 0.15, 0.3), base * CFrame.new(0, 0.2, 0), C.darkMetal, Enum.Material.Metal)
	part(m, Vector3.new(0.3, 0.15, 2.2), base * CFrame.new(0, 0.2, 0), C.darkMetal, Enum.Material.Metal)
 m:SetAttribute("Level0ChairFrame", base)
 CollectionService:AddTag(m, "Level0OfficeChair")

	return m
end

-- Wooden folding chair (stacks, rows, dinner).
function Kit.plainChair(cf, parent, collide)
	local m = Kit.model("PlainChair", parent)
	part(m, Vector3.new(1.7, 0.2, 1.7), cf * CFrame.new(0, 1.7, 0), C.wood, Enum.Material.Wood, { collide = collide })
	part(m, Vector3.new(1.7, 1.7, 0.2), cf * CFrame.new(0, 2.65, 0.75), C.wood, Enum.Material.Wood, { collide = collide })
	for _, x in { -0.72, 0.72 } do
		for _, z in { -0.72, 0.72 } do
			part(m, Vector3.new(0.18, 1.6, 0.18), cf * CFrame.new(x, 0.8, z), C.wood, Enum.Material.Wood)
		end
	end
	return m
end

function Kit.filingCabinet(cf, parent, drawerOpen)
	local m = Kit.model("FilingCabinet", parent)
	part(m, Vector3.new(1.9, 4.6, 2.3), cf * CFrame.new(0, 2.3, 0), C.metal, Enum.Material.Metal, { collide = true })
	for i = 0, 3 do
		local y = 0.65 + i * 1.12
		if drawerOpen and i == 2 then
			part(m, Vector3.new(1.7, 0.95, 1.6), cf * CFrame.new(0, y, -1.85), C.metal, Enum.Material.Metal)
			for k = 1, 3 do
				part(m, Vector3.new(1.4, 0.8, 0.03), cf * CFrame.new(0, y + 0.1, -1.4 - k * 0.3) * A(0, 0, math.random(-6, 6)), C.paper, Enum.Material.SmoothPlastic)
			end
		else
			part(m, Vector3.new(1.75, 1, 0.06), cf * CFrame.new(0, y, -1.17), C.metal:Lerp(Color3.new(0, 0, 0), 0.12), Enum.Material.Metal)
			part(m, Vector3.new(0.6, 0.12, 0.12), cf * CFrame.new(0, y + 0.2, -1.24), C.darkMetal, Enum.Material.Metal)
		end
	end
 if not drawerOpen then officeMesh("FilingCabinet",m,cf*CFrame.new(0,2.3,0),Vector3.new(1.9,4.6,2.44)) end
	return m
end

-- CRT terminal: returns the model and the screen part (the screen faces -Z).
function Kit.terminal(cf, parent)
	local m = Kit.model("Terminal", parent)
	part(m, Vector3.new(2.5, 2.2, 2.3), cf * CFrame.new(0, 1.1, 0.25), C.beige, Enum.Material.SmoothPlastic, { collide = true })
	part(m, Vector3.new(1.6, 1.4, 1), cf * CFrame.new(0, 1.0, 1.5), C.beige, Enum.Material.SmoothPlastic)
	local screen = part(m, Vector3.new(2.0, 1.55, 0.06), cf * CFrame.new(0, 1.2, -0.92), Color3.fromRGB(10, 22, 12), Enum.Material.SmoothPlastic, { name = "Screen", query = true })
	part(m, Vector3.new(2.4, 0.16, 0.55), cf * CFrame.new(0, 0.08, -1.40) * A(2, 0, 0), C.beige, Enum.Material.SmoothPlastic)
	part(m, Vector3.new(0.35, 0.12, 0.55), cf * CFrame.new(1.6, 0.06, -1.5), C.beige, Enum.Material.SmoothPlastic)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.LightInfluence = 0
	gui.Brightness = 1.3
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 70
	gui.MaxDistance = 60
	gui.Parent = screen
	local text = Instance.new("TextLabel")
	text.Name = "Text"
	text.BackgroundTransparency = 1
	text.Size = UDim2.new(1, -10, 1, -10)
	text.Position = UDim2.fromOffset(5, 5)
	text.FontFace = Font.fromEnum(Enum.Font.Code)
	text.TextColor3 = Color3.fromRGB(120, 255, 140)
	text.TextSize = 11
	text.TextWrapped = true
	text.TextXAlignment = Enum.TextXAlignment.Left
	text.TextYAlignment = Enum.TextYAlignment.Top
	text.Text = "C:\\>_"
	text.Parent = gui
	local glow = Instance.new("SurfaceLight")
	glow.Face = Enum.NormalId.Front
	glow.Color = Color3.fromRGB(110, 255, 140)
	glow.Brightness = 0.14
	glow.Range = 3.25
	glow.Angle = 100
	glow.Shadows = false
	glow.Parent = screen
 -- The CRT retains its existing screen and keyboard chassis. Raised keycaps
 -- follow the original keyboard pitch and leave the full typing area clear.
 local keyboard = cf * CFrame.new(0, .08, -1.40) * A(2, 0, 0)
 for row = 0, 3 do
  for column = 0, 11 do
   if row ~= 3 or column < 3 or column > 8 then
    local shade = if column > 9 or row == 0 then Color3.fromRGB(153,147,127) else Color3.fromRGB(197,188,157)
    part(m, Vector3.new(.153,.049,.092), keyboard * CFrame.new((column-5.5)*.182,.098,(row-1.5)*.113), shade, Enum.Material.SmoothPlastic, {shadow=false})
   end
  end
 end
 part(m, Vector3.new(1.05,.049,.092), keyboard * CFrame.new(0,.098,.169), Color3.fromRGB(170,161,137), Enum.Material.SmoothPlastic, {shadow=false})
 officeMesh("CRT", m, cf*CFrame.new(0, 1.125, .265), Vector3.new(2.68, 2.25, 2.795), function(old)
  return old == screen or old.Position.Y < cf.Position.Y + .26
 end)
 screen.CFrame = cf*CFrame.new(0, 1.125, -.96)
 screen.Size = Vector3.new(2.15,1.62,.05)

	return m, screen
end

function Kit.paper(cf, parent, color)
	local m = parent
	local sheet = part(m, Vector3.new(0.85, 0.02, 1.15), cf * CFrame.new(0, 0.03, 0), color or C.paper, Enum.Material.SmoothPlastic, { shadow = false })
 local gui=Instance.new("SurfaceGui")
 gui.Name="Office print" gui.Face=Enum.NormalId.Top gui.PixelsPerStud=104 gui.LightInfluence=1 gui.MaxDistance=18 gui.Parent=sheet
 local heading=Kit.text(gui,"SITE 0  /  INTERNAL",Font.fromEnum(Enum.Font.Code),Color3.fromRGB(43,48,44))
 heading.Position=UDim2.fromScale(.1,.12) heading.Size=UDim2.fromScale(.8,.12)
 for row=1,6 do
  local line=Instance.new("Frame") line.BorderSizePixel=0 line.BackgroundColor3=Color3.fromRGB(80,76,61)
  line.BackgroundTransparency=.36 line.Position=UDim2.fromScale(.12,.28+row*.075)
  line.Size=UDim2.fromScale(.76-(row%3)*.09,.012) line.Parent=gui
 end
 return sheet

end

function Kit.papers(cf, parent, count, radius, rng)
	local m = Kit.model("Papers", parent)
	for _ = 1, count do
		local offset = CFrame.new(rng:NextNumber(-radius, radius), rng:NextNumber(0, 0.03), rng:NextNumber(-radius, radius)) * A(rng:NextNumber(-2, 2), rng:NextNumber(0, 360), rng:NextNumber(-2, 2))
		Kit.paper(cf * offset, m, C.paper:Lerp(Color3.fromRGB(200, 186, 150), rng:NextNumber(0, 0.6)))
	end
	return m
end

function Kit.cone(cf, parent)
	local m = Kit.model("Cone", parent)
	part(m, Vector3.new(1.5, 0.15, 1.5), cf * CFrame.new(0, 0.08, 0), Color3.fromRGB(40, 40, 40), Enum.Material.Rubber)
	local orange = Color3.fromRGB(232, 108, 28)
	Kit.cylinder(m, 0.8, 1.1, cf * CFrame.new(0, 0.15, 0), orange, Enum.Material.Plastic)
	Kit.cylinder(m, 0.5, 0.82, cf * CFrame.new(0, 0.95, 0), Color3.fromRGB(235, 235, 230), Enum.Material.Plastic)
	Kit.cylinder(m, 0.75, 0.6, cf * CFrame.new(0, 1.45, 0), orange, Enum.Material.Plastic)
	Kit.cylinder(m, 0.3, 0.32, cf * CFrame.new(0, 2.2, 0), orange, Enum.Material.Plastic)
	return m
end

function Kit.wetFloorSign(cf, parent)
	local m = Kit.model("WetFloorSign", parent)
	local yellow = Color3.fromRGB(236, 198, 36)
	for _, s in { -1, 1 } do
		local panel = part(m, Vector3.new(1.5, 2.7, 0.08), cf * CFrame.new(0, 1.3, s * 0.32) * A(s * 13, 0, 0), yellow, Enum.Material.Plastic)
		local gui = Instance.new("SurfaceGui")
		gui.Face = if s < 0 then Enum.NormalId.Front else Enum.NormalId.Back
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 60
		gui.LightInfluence = 1
		gui.Parent = panel
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Size = UDim2.fromScale(0.9, 0.5)
		t.Position = UDim2.fromScale(0.05, 0.25)
		t.Text = "CAUTION\nWET FLOOR"
		t.TextScaled = true
		t.FontFace = Font.fromEnum(Enum.Font.GothamBlack)
		t.TextColor3 = Color3.fromRGB(20, 20, 20)
		t.Parent = gui
	end
	return m
end

function Kit.mattress(cf, parent, rng)
	local m = Kit.model("Mattress", parent)
	part(m, Vector3.new(4.2, 0.8, 7), cf * CFrame.new(0, 0.4, 0), C.mattress, Enum.Material.SmoothPlastic)
	part(m, Vector3.new(1.8, 0.5, 1.1), cf * CFrame.new(rng:NextNumber(-0.6, 0.6), 1.05, 2.6) * A(0, rng:NextNumber(-15, 15), 0), Color3.fromRGB(176, 170, 156), Enum.Material.SmoothPlastic)
	part(m, Vector3.new(2.2, 0.02, 1.8), cf * CFrame.new(rng:NextNumber(-0.8, 0.8), 0.81, rng:NextNumber(-2, 1)), C.stain, Enum.Material.SmoothPlastic, { transparency = 0.55, shadow = false })
	part(m, Vector3.new(3.6, 0.18, 3.4), cf * CFrame.new(0.3, 0.88, -1.4) * A(0, 8, 2), Color3.fromRGB(96, 104, 76), Enum.Material.Fabric)
	return m
end

function Kit.box(cf, parent, size, collide)
	local m = Kit.model("Box", parent)
	part(m, size, cf * CFrame.new(0, size.Y / 2, 0), C.cardboard, Enum.Material.Cardboard, { collide = collide })
	part(m, Vector3.new(size.X * 0.25, 0.03, size.Z + 0.02), cf * CFrame.new(0, size.Y + 0.01, 0), Color3.fromRGB(196, 170, 120), Enum.Material.SmoothPlastic, { shadow = false })
 officeMesh("CardboardBox",m,cf*CFrame.new(0,size.Y/2,0),size)
	return m
end

function Kit.bucket(cf, parent)
	local m = Kit.model("Bucket", parent)
	Kit.cylinder(m, 1.3, 1.25, cf, C.metal, Enum.Material.Metal)
	Kit.cylinder(m, 0.05, 1.1, cf * CFrame.new(0, 1.0, 0), Color3.fromRGB(70, 70, 54), Enum.Material.Glass, { transparency = 0.2, reflectance = 0.2 })
	return m
end

function Kit.teddy(cf, parent)
	local m = Kit.model("Teddy", parent)
	local fur = Color3.fromRGB(122, 86, 54)
	local ball = Enum.PartType.Ball
	part(m, Vector3.new(1.1, 1.1, 1.1), cf * CFrame.new(0, 0.6, 0), fur, Enum.Material.Fabric, { shape = ball })
	part(m, Vector3.new(0.85, 0.85, 0.85), cf * CFrame.new(0, 1.45, -0.05), fur, Enum.Material.Fabric, { shape = ball })
	for _, x in { -0.32, 0.32 } do
		part(m, Vector3.new(0.32, 0.32, 0.32), cf * CFrame.new(x, 1.82, 0), fur, Enum.Material.Fabric, { shape = ball })
		part(m, Vector3.new(0.4, 0.4, 0.4), cf * CFrame.new(x * 1.6, 0.75, -0.2), fur, Enum.Material.Fabric, { shape = ball })
		part(m, Vector3.new(0.42, 0.42, 0.42), cf * CFrame.new(x * 1.1, 0.2, -0.45), fur, Enum.Material.Fabric, { shape = ball })
	end
	part(m, Vector3.new(0.3, 0.25, 0.25), cf * CFrame.new(0, 1.38, -0.45), Color3.fromRGB(200, 170, 130), Enum.Material.Fabric)
	return m
end

-- An old television on a stool, showing static (screen tagged "StaticScreen" for clients).
function Kit.tv(cf, parent, hiss)
	local m = Kit.model("Television", parent)
	part(m, Vector3.new(1.8, 2.1, 1.8), cf * CFrame.new(0, 1.05, 0), C.wood, Enum.Material.Wood, { collide = true })
	part(m, Vector3.new(2.7, 2.2, 2.3), cf * CFrame.new(0, 3.2, 0.1), Color3.fromRGB(46, 42, 38), Enum.Material.SmoothPlastic, { collide = true })
	local screen = part(m, Vector3.new(2.15, 1.7, 0.05), cf * CFrame.new(0, 3.25, -1.06), Color3.fromRGB(20, 20, 22), Enum.Material.SmoothPlastic, { name = "Screen" })
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.LightInfluence = 0
	gui.Brightness = 1.1
	gui.ClipsDescendants = true
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 60
	gui.MaxDistance = 80
	gui.Parent = screen
	local static = Instance.new("ImageLabel")
	static.Name = "Static"
	static.BackgroundColor3 = Color3.new(0.1, 0.1, 0.1)
	static.Image = Kit.STATIC
	static.ScaleType = Enum.ScaleType.Tile
	static.TileSize = UDim2.fromOffset(128, 64)
	static.Size = UDim2.new(1, 128, 1, 64)
	static.ImageTransparency = 0.15
	static.Parent = gui
	CollectionService:AddTag(screen, "StaticScreen")
	local glow = Instance.new("SurfaceLight")
	glow.Face = Enum.NormalId.Front
	glow.Color = Color3.fromRGB(200, 210, 255)
	glow.Brightness = 0.8
	glow.Range = 10
	glow.Shadows = false
	glow.Parent = screen
	if hiss then
		local s = hiss:Clone()
		s.Looped = true
		s.Volume = 0.22
		s.RollOffMode = Enum.RollOffMode.InverseTapered
		s.RollOffMinDistance = 4
		s.RollOffMaxDistance = 40
		s.Parent = screen
		s.Playing = true
	end
	return m, screen
end

-- Wall clock. The hands are moved by each client (tag "Level0Clock", attribute Mode).
function Kit.clock(cf, parent, mode, offset)
	local m = Kit.model("Clock", parent)
	local face = part(m, Vector3.new(0.18, 2.3, 2.3), cf * A(0, 90, 0), Color3.fromRGB(236, 232, 220), Enum.Material.SmoothPlastic, { shape = Enum.PartType.Cylinder, name = "Face" })
	part(m, Vector3.new(0.14, 2.55, 2.55), cf * CFrame.new(0, 0, 0.04) * A(0, 90, 0), Color3.fromRGB(40, 36, 32), Enum.Material.SmoothPlastic, { shape = Enum.PartType.Cylinder })
	local dial = Instance.new("Part")
	dial.Name = "Dial"
	dial.Anchored = true
	dial.CanCollide = false
	dial.CanQuery = false
	dial.CanTouch = false
	dial.CastShadow = false
	dial.Transparency = 1
	dial.Size = Vector3.new(2.1, 2.1, 0.05)
	dial.CFrame = cf * CFrame.new(0, 0, -0.1)
	dial.Parent = m
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 60
	gui.LightInfluence = 1
	gui.Parent = dial
	for i = 1, 12 do
		local a = math.rad(i * 30)
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.AnchorPoint = Vector2.new(0.5, 0.5)
		t.Position = UDim2.fromScale(0.5 + math.sin(a) * 0.4, 0.5 - math.cos(a) * 0.4)
		t.Size = UDim2.fromScale(0.16, 0.16)
		t.Text = tostring(i)
		t.TextScaled = true
		t.FontFace = Font.fromEnum(Enum.Font.Garamond)
		t.TextColor3 = Color3.fromRGB(30, 28, 26)
		t.Parent = gui
	end
	local pivot = cf * CFrame.new(0, 0, -0.16)
	local hour = part(m, Vector3.new(0.12, 0.6, 0.04), pivot * CFrame.new(0, 0.3, 0), Color3.fromRGB(20, 20, 20), Enum.Material.SmoothPlastic, { name = "HourHand", shadow = false })
	local minute = part(m, Vector3.new(0.08, 0.9, 0.04), pivot * CFrame.new(0, 0.45, -0.02), Color3.fromRGB(20, 20, 20), Enum.Material.SmoothPlastic, { name = "MinuteHand", shadow = false })
	local second = part(m, Vector3.new(0.035, 0.95, 0.03), pivot * CFrame.new(0, 0.47, -0.04), Color3.fromRGB(170, 30, 24), Enum.Material.SmoothPlastic, { name = "SecondHand", shadow = false })
	hour:SetAttribute("Length", 0.6)
	minute:SetAttribute("Length", 0.9)
	second:SetAttribute("Length", 0.95)
	m:SetAttribute("Pivot", pivot)
	m:SetAttribute("Mode", mode or "normal")
	m:SetAttribute("Offset", offset or 0)
	m.PrimaryPart = face
	CollectionService:AddTag(m, "Level0Clock")
	return m
end

function Kit.phone(cf, parent)
	local m = Kit.model("Phone", parent)
	local black = Color3.fromRGB(26, 24, 22)
	local base = part(m, Vector3.new(1.3, 0.55, 1.5), cf * CFrame.new(0, 0.28, 0), black, Enum.Material.SmoothPlastic, { name = "Base", query = true })
	part(m, Vector3.new(0.9, 0.06, 0.9), cf * CFrame.new(0, 0.58, -0.15), Color3.fromRGB(220, 214, 200), Enum.Material.SmoothPlastic)
	part(m, Vector3.new(1.5, 0.28, 0.42), cf * CFrame.new(0, 0.72, 0.25), black, Enum.Material.SmoothPlastic, { name = "Handset" })
	part(m, Vector3.new(0.06, 0.06, 2.4), cf * CFrame.new(0.5, 0.05, 1.6) * A(0, 25, 0), black, Enum.Material.SmoothPlastic)
	m.PrimaryPart = base
	return m, base
end

function Kit.table(cf, parent, w, d)
	local m = Kit.model("Table", parent)
	w, d = w or 6, d or 3.6
	part(m, Vector3.new(w, 0.3, d), cf * CFrame.new(0, 2.8, 0), C.deskTop, Enum.Material.Wood, { collide = true })
	for _, x in { -w / 2 + 0.3, w / 2 - 0.3 } do
		for _, z in { -d / 2 + 0.3, d / 2 - 0.3 } do
			part(m, Vector3.new(0.3, 2.7, 0.3), cf * CFrame.new(x, 1.35, z), C.wood, Enum.Material.Wood)
		end
	end
	return m, cf * CFrame.new(0, 2.95, 0)
end

function Kit.plate(cf, parent)
	Kit.cylinder(parent, 0.06, 1.0, cf, Color3.fromRGB(240, 238, 232), Enum.Material.SmoothPlastic)
	Kit.cylinder(parent, 0.4, 0.35, cf * CFrame.new(0.75, 0, 0.3), Color3.fromRGB(230, 226, 214), Enum.Material.SmoothPlastic)
end

function Kit.ladder(cf, parent, height)
	local m = Kit.model("Ladder", parent)
	local grey = Color3.fromRGB(150, 150, 140)
	for _, x in { -0.8, 0.8 } do
		part(m, Vector3.new(0.18, height, 0.25), cf * CFrame.new(x, height / 2, 0), grey, Enum.Material.Metal)
	end
	for y = 1, height - 0.5, 1.2 do
		part(m, Vector3.new(1.6, 0.12, 0.2), cf * CFrame.new(0, y, 0), grey, Enum.Material.Metal)
	end
	return m
end

function Kit.umbrella(cf, parent)
	local m = Kit.model("Umbrella", parent)
	part(m, Vector3.new(0.08, 3.4, 0.08), cf * CFrame.new(0, 1.7, 0), Color3.fromRGB(30, 30, 30), Enum.Material.Metal)
	part(m, Vector3.new(0.4, 0.08, 0.08), cf * CFrame.new(0.15, 0.05, 0), Color3.fromRGB(80, 50, 30), Enum.Material.Wood)
	for i = 0, 7 do
		part(m, Vector3.new(0.05, 1.5, 2.2), cf * CFrame.new(0, 3.2, 0) * A(0, i * 45, 0) * CFrame.new(0, -0.3, -1) * A(-62, 0, 0), Color3.fromRGB(24, 24, 28), Enum.Material.Fabric)
	end
	return m
end

function Kit.lantern(cf, parent)
	local m = Kit.model("Lantern", parent)
	Kit.cylinder(m, 0.2, 0.9, cf, Color3.fromRGB(50, 52, 48), Enum.Material.Metal)
	local glass = Kit.cylinder(m, 0.9, 0.7, cf * CFrame.new(0, 0.2, 0), Color3.fromRGB(255, 196, 120), Enum.Material.Neon, { transparency = 0.25 })
	Kit.cylinder(m, 0.2, 0.9, cf * CFrame.new(0, 1.1, 0), Color3.fromRGB(50, 52, 48), Enum.Material.Metal)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 180, 110)
	light.Range = 13
	light.Brightness = 1.1
	light.Shadows = false
	light.Parent = glass
	return m
end

function Kit.vending(cf, parent)
	local m = Kit.model("VendingMachine", parent)
	part(m, Vector3.new(4, 7.2, 3), cf * CFrame.new(0, 3.6, 0), Color3.fromRGB(112, 30, 26), Enum.Material.Metal, { collide = true })
	local panel = part(m, Vector3.new(2.6, 5, 0.1), cf * CFrame.new(-0.5, 4.1, -1.52), Color3.fromRGB(210, 220, 200), Enum.Material.Neon, { transparency = 0.35 })
	for row = 0, 4 do
		part(m, Vector3.new(2.4, 0.08, 0.6), cf * CFrame.new(-0.5, 2.1 + row * 1.0, -1.25), C.darkMetal, Enum.Material.Metal)
	end
	part(m, Vector3.new(0.9, 2, 0.12), cf * CFrame.new(1.4, 4.4, -1.52), C.darkMetal, Enum.Material.Metal)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 50
	gui.LightInfluence = 0.3
	gui.Parent = panel
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 0.25)
	t.Position = UDim2.fromScale(0, 0.38)
	t.Text = "OUT OF ORDER"
	t.TextScaled = true
	t.Rotation = -8
	t.FontFace = Font.fromEnum(Enum.Font.PermanentMarker)
	t.TextColor3 = Color3.fromRGB(150, 20, 16)
	t.Parent = gui
	local light = Instance.new("SurfaceLight")
	light.Face = Enum.NormalId.Front
	light.Color = Color3.fromRGB(220, 235, 210)
	light.Brightness = 0.5
	light.Range = 9
	light.Shadows = false
	light.Parent = panel
	return m, panel
end

function Kit.cooler(cf, parent)
	local m = Kit.model("WaterCooler", parent)
	part(m, Vector3.new(1.6, 3.2, 1.6), cf * CFrame.new(0, 1.6, 0), Color3.fromRGB(226, 224, 216), Enum.Material.SmoothPlastic, { collide = true })
	Kit.cylinder(m, 1.8, 1.3, cf * CFrame.new(0, 3.2, 0), Color3.fromRGB(205, 230, 240), Enum.Material.Glass, { transparency = 0.45 })
	part(m, Vector3.new(0.3, 0.2, 0.3), cf * CFrame.new(0, 2.4, -0.85), Color3.fromRGB(60, 120, 220), Enum.Material.SmoothPlastic)
	return m
end

function Kit.tripod(cf, parent)
	local m = Kit.model("Tripod", parent)
	for i = 0, 2 do
		part(m, Vector3.new(0.1, 4.3, 0.1), cf * A(0, i * 120, 0) * CFrame.new(0, 2.1, 0.55) * A(-14, 0, 0), C.darkMetal, Enum.Material.Metal)
	end
	part(m, Vector3.new(1.1, 0.8, 1.6), cf * CFrame.new(0, 4.45, 0), Color3.fromRGB(28, 28, 30), Enum.Material.SmoothPlastic)
	Kit.cylinder(m, 0.6, 0.55, cf * CFrame.new(0, 4.45, -0.8) * A(-90, 0, 0) * CFrame.new(0, -0.3, 0), Color3.fromRGB(20, 20, 20), Enum.Material.Glass)
	local rec = part(m, Vector3.new(0.12, 0.12, 0.12), cf * CFrame.new(0.4, 4.9, -0.6), Color3.fromRGB(255, 30, 30), Enum.Material.Neon, { shape = Enum.PartType.Ball, name = "RecLight", shadow = false })
	CollectionService:AddTag(rec, "BlinkLight")
	return m
end

function Kit.door(cf, parent, color)
	local m = Kit.model("Door", parent)
	part(m, Vector3.new(4, 8.2, 0.3), cf * CFrame.new(0, 4.1, 0), color or Color3.fromRGB(150, 118, 80), Enum.Material.Wood, { collide = true })
	part(m, Vector3.new(0.3, 0.3, 0.3), cf * CFrame.new(1.5, 3.9, -0.25), Color3.fromRGB(190, 170, 110), Enum.Material.Metal, { shape = Enum.PartType.Ball })
 m:SetAttribute("Level0DecorativeDoor", true)

	return m
end

-- Grey locker. Returns the model, the door part and the spot a hiding player stands in.
function Kit.locker(cf, parent)
	local m = Kit.model("Locker", parent)
	local body = C.locker
	part(m, Vector3.new(2.8, 7.4, 0.15), cf * CFrame.new(0, 3.7, 1.2), body, Enum.Material.Metal, { collide = true })
	part(m, Vector3.new(0.15, 7.4, 2.5), cf * CFrame.new(-1.33, 3.7, 0), body, Enum.Material.Metal, { collide = true })
	part(m, Vector3.new(0.15, 7.4, 2.5), cf * CFrame.new(1.33, 3.7, 0), body, Enum.Material.Metal, { collide = true })
	part(m, Vector3.new(2.8, 0.15, 2.5), cf * CFrame.new(0, 7.35, 0), body, Enum.Material.Metal, { collide = true })
	part(m, Vector3.new(2.8, 0.2, 2.5), cf * CFrame.new(0, 0.1, 0), body, Enum.Material.Metal)
	local door = part(m, Vector3.new(2.6, 7.1, 0.12), cf * CFrame.new(0, 3.7, -1.2), body:Lerp(Color3.new(1, 1, 1), 0.06), Enum.Material.Metal, { collide = true, name = "LockerDoor" })
	for i = 0, 3 do
		part(m, Vector3.new(1.4, 0.1, 0.04), cf * CFrame.new(0, 6.1 - i * 0.28, -1.28), Color3.fromRGB(20, 22, 20), Enum.Material.SmoothPlastic, { shadow = false })
	end
	part(m, Vector3.new(0.12, 0.6, 0.12), cf * CFrame.new(1.0, 3.9, -1.3), C.darkMetal, Enum.Material.Metal)
	return m, door, cf * CFrame.new(0, 3.1, 0.2)
end

function Kit.backpack(cf, parent)
	local m = Kit.model("Backpack", parent)
	local green = Color3.fromRGB(64, 78, 52)
	part(m, Vector3.new(1.5, 1.9, 0.9), cf * CFrame.new(0, 0.9, 0) * A(-12, 0, 0), green, Enum.Material.Fabric)
	part(m, Vector3.new(1.3, 0.8, 0.4), cf * CFrame.new(0, 0.6, -0.6) * A(-12, 0, 0), green:Lerp(Color3.new(0, 0, 0), 0.15), Enum.Material.Fabric)
	return m
end

function Kit.shoe(cf, parent)
	local m = Kit.model("Shoe", parent)
	part(m, Vector3.new(0.55, 0.15, 1.2), cf * CFrame.new(0, 0.08, 0), Color3.fromRGB(230, 230, 228), Enum.Material.Rubber)
	part(m, Vector3.new(0.5, 0.35, 0.8), cf * CFrame.new(0, 0.32, 0.15), Color3.fromRGB(46, 60, 96), Enum.Material.Fabric)
	return m
end

function Kit.bottle(cf, parent)
	-- an empty almond water bottle (decoration only)
	local m = Kit.model("EmptyBottle", parent)
	Kit.cylinder(m, 1.1, 0.6, cf, Color3.fromRGB(238, 230, 210), Enum.Material.Glass, { transparency = 0.45 })
	Kit.cylinder(m, 0.16, 0.37, cf * CFrame.new(0, 1.1, 0), Color3.fromRGB(70, 110, 190), Enum.Material.SmoothPlastic)
	return m
end

function Kit.pillar(cf, parent, tint)
	local m = Kit.model("Pillar", parent)
	local p = part(m, Vector3.new(3.4, 26.1, 3.4), cf * CFrame.new(0, 13.05, 0), C.wall, Enum.Material.Plastic, { collide = true })
	wallpaper(p, tint)
	part(m, Vector3.new(3.7, 0.55, 3.7), cf * CFrame.new(0, 0.48, 0), C.cork, Enum.Material.SmoothPlastic, { collide = true })
	return m
end

----------------------------------------------------------------------
-- Ceiling and floor details (cf = the point on the ceiling / floor surface)
----------------------------------------------------------------------

function Kit.vent(cf, parent)
	local m = Kit.model("Vent", parent)
	part(m, Vector3.new(3.2, 0.08, 3.2), cf * CFrame.new(0, -0.05, 0), Color3.fromRGB(18, 18, 18), Enum.Material.SmoothPlastic, { shadow = false })
	part(m, Vector3.new(3.4, 0.1, 0.18), cf * CFrame.new(0, -0.1, 1.6), Color3.fromRGB(200, 196, 180), Enum.Material.Metal, { shadow = false })
	part(m, Vector3.new(3.4, 0.1, 0.18), cf * CFrame.new(0, -0.1, -1.6), Color3.fromRGB(200, 196, 180), Enum.Material.Metal, { shadow = false })
	for i = -3, 3 do
		part(m, Vector3.new(3.2, 0.06, 0.12), cf * CFrame.new(0, -0.12, i * 0.42) * A(30, 0, 0), Color3.fromRGB(190, 186, 170), Enum.Material.Metal, { shadow = false })
	end
	return m
end

function Kit.missingTile(cf, parent, rng)
	local m = Kit.model("MissingTile", parent)
	part(m, Vector3.new(4, 0.06, 4), cf * CFrame.new(0, -0.04, 0), Color3.new(0, 0, 0), Enum.Material.SmoothPlastic, { shadow = false })
	if rng:NextNumber() < 0.6 then
		for _ = 1, rng:NextInteger(1, 3) do
			local len = rng:NextNumber(1.5, 5)
			part(m, Vector3.new(0.08, len, 0.08), cf * CFrame.new(rng:NextNumber(-1.5, 1.5), -len / 2, rng:NextNumber(-1.5, 1.5)) * A(rng:NextNumber(-12, 12), 0, rng:NextNumber(-12, 12)), Color3.fromRGB(20, 20, 20), Enum.Material.SmoothPlastic, { shadow = false })
		end
	end
	return m
end

function Kit.hangingTile(cf, parent, rng)
	local m = Kit.model("HangingTile", parent)
	part(m, Vector3.new(4, 0.06, 4), cf * CFrame.new(0, -0.04, 0), Color3.new(0, 0, 0), Enum.Material.SmoothPlastic, { shadow = false })
	local angle = rng:NextNumber(28, 62)
	part(m, Vector3.new(4, 0.18, 4), cf * CFrame.new(0, -0.1, -2) * A(-angle, 0, 0) * CFrame.new(0, 0, 2), Color3.fromRGB(196, 186, 160), Enum.Material.SmoothPlastic)
	return m
end

function Kit.ceilingStain(cf, parent, rng)
	local d = rng:NextNumber(2.5, 6)
	return part(parent, Vector3.new(0.03, d, d * rng:NextNumber(0.7, 1.2)), cf * CFrame.new(0, -0.03, 0) * A(0, rng:NextNumber(0, 180), 90), C.stain, Enum.Material.SmoothPlastic, { shape = Enum.PartType.Cylinder, transparency = rng:NextNumber(0.55, 0.75), shadow = false })
end

-- A damp patch on the carpet: a few overlapping blotches.
function Kit.stain(cf, parent, rng, wet)
	local m = Kit.model(if wet then "WetPatch" else "Stain", parent)
	local color = if wet then Color3.fromRGB(58, 52, 30) else C.stain
	for _ = 1, rng:NextInteger(2, 4) do
		local d = rng:NextNumber(1.5, 5.5)
		part(m, Vector3.new(0.03, d, d * rng:NextNumber(0.6, 1.3)), cf * CFrame.new(rng:NextNumber(-1.6, 1.6), 0.02, rng:NextNumber(-1.6, 1.6)) * A(0, rng:NextNumber(0, 180), 90), color, Enum.Material.SmoothPlastic, {
			shape = Enum.PartType.Cylinder,
			transparency = rng:NextNumber(0.5, 0.75),
			reflectance = if wet then 0.12 else 0,
			shadow = false,
		})
	end
	return m
end

----------------------------------------------------------------------
-- Blender skins. The parts above keep collisions, prompts, screens and lights; these meshes are
-- what you see. Parts with a screen, glow or dial stay visible.
----------------------------------------------------------------------
local propKit = game:GetService("ServerStorage"):WaitForChild("Level0PropKit")

local function keepDefault(p)
	return p:FindFirstChildWhichIsA("SurfaceGui") ~= nil or p.Material == Enum.Material.Neon or p.Transparency >= 1 or CollectionService:HasTag(p, "BlinkLight")
end

-- Per-server asset theme: some servers re-colour the Blender props (lockers, doors, chairs...).
-- Rolled once from the world seed, so everyone in a server sees the same set.
local THEMES = {
	L0LockerBody = { Color3.fromRGB(196, 212, 230), Color3.fromRGB(232, 206, 168), Color3.fromRGB(168, 186, 150), Color3.fromRGB(150, 150, 156) },
	L0LockerDoor = "L0LockerBody",
	L0Door = { Color3.fromRGB(214, 196, 172), Color3.fromRGB(176, 150, 130), Color3.fromRGB(150, 160, 150), Color3.fromRGB(236, 230, 214) },
	L0PlainChair = { Color3.fromRGB(220, 200, 170), Color3.fromRGB(170, 190, 200), Color3.fromRGB(200, 170, 160) },
	L0Table = { Color3.fromRGB(220, 206, 180), Color3.fromRGB(180, 170, 150) },
	L0Vending = { Color3.fromRGB(230, 200, 200), Color3.fromRGB(200, 214, 236) },
	L0Cooler = { Color3.fromRGB(210, 226, 236), Color3.fromRGB(236, 226, 200) },
	L0Mattress = { Color3.fromRGB(226, 214, 186), Color3.fromRGB(196, 180, 150) },
	L0Cone = { Color3.fromRGB(255, 220, 200), Color3.fromRGB(236, 236, 160) },
}
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local themeRng, themePick = nil, {}
local function themeTint(name)
	if not themeRng then
		local seed = ReplicatedStorage:FindFirstChild("Level0") and ReplicatedStorage.Level0:GetAttribute("WorldSeed") or 0
		themeRng = Random.new(seed + 777)
		ReplicatedStorage.Level0:SetAttribute("AssetTheme", themeRng:NextNumber() < 0.6 and "varied" or "stock")
	end
	if ReplicatedStorage.Level0:GetAttribute("AssetTheme") ~= "varied" then return nil end
	local list = THEMES[name]
	if typeof(list) == "string" then name, list = list, THEMES[list] end
	if not list then return nil end
	if themePick[name] == nil then
		themePick[name] = if themeRng:NextNumber() < 0.75 then list[themeRng:NextInteger(1, #list)] else false
	end
	local c = themePick[name]
	if not c then return nil end
	-- a little wear from one prop to the next
	local h, s, v = c:ToHSV()
	return Color3.fromHSV(h, s, math.clamp(v * (0.92 + themeRng:NextNumber() * 0.12), 0, 1))
end

local function placeSkin(name, model, base, scale)
	local mesh = propKit[name]:Clone()
	local tint = themeTint(name)
	if tint then mesh.Color = tint end
	local c = mesh:GetAttribute("Center")
	if scale then
		mesh.Size *= scale
		c *= scale
	end
	mesh.CFrame = base * CFrame.new(c)
	mesh.CastShadow = mesh.Size.Magnitude > 2
	mesh.Name = "BlenderSkin"
	mesh.Parent = model
	return mesh
end

local function hideParts(model, keep)
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") and p.Name ~= "BlenderSkin" and not (keep or keepDefault)(p) then
			p.Transparency = 1
			p.CastShadow = false
		end
	end
end

local function skin(kitName, meshName, scaleFor, keep)
	local original = Kit[kitName]
	Kit[kitName] = function(cf, parent, ...)
		local a, b, c = original(cf, parent, ...)
		hideParts(a, keep)
		placeSkin(meshName, a, cf, scaleFor and scaleFor(...) or nil)
		return a, b, c
	end
end

local makeDiningChairProxy, makeDiningTableProxy = Kit.plainChair, Kit.table
local diningMesh = require(game:GetService("ServerStorage").Level0DiningMeshes)

function Kit.diningTable(cf, parent, width, depth, assetName)
	local model, top = makeDiningTableProxy(cf, parent, width, depth)
	hideParts(model)
	diningMesh(assetName, model, cf)
	return model, top
end

skin("plainChair", "L0PlainChair")

-- Fit the nearest chair edge outside the actual tabletop and its collision proxy.
-- Score both poses so moving the chair's pivot isn't necessary during a shift.
function Kit.tableSeat(tableModel, tableFrame, along, outward, yaw, parent, alternateYaw)
	local direction = tableFrame:VectorToWorldSpace(outward)
	local function halfExtent(part, pose)
		local size = part.Size
		return (math.abs(direction:Dot(pose.RightVector)) * size.X
			+ math.abs(direction:Dot(pose.UpVector)) * size.Y
			+ math.abs(direction:Dot(pose.LookVector)) * size.Z) / 2
	end
	local reach = 0
	for _, part in tableModel:GetDescendants() do
		if part:IsA("BasePart") then
			reach = math.max(reach, (part.Position - tableFrame.Position):Dot(direction) + halfExtent(part, part.CFrame))
		end
	end
	local pivot = tableFrame * CFrame.new(along) * A(0, yaw, 0)
	local chair = makeDiningChairProxy(pivot, nil, true)
	hideParts(chair)
	diningMesh("Dining chair", chair, pivot)
	chair.WorldPivot = pivot
	local clearance = 0
	for _, angle in {yaw, alternateYaw or yaw} do
		local pose = tableFrame * CFrame.new(along) * A(0, angle, 0)
		for _, part in chair:GetDescendants() do
			if part:IsA("BasePart") then
				local at = pose * pivot:ToObjectSpace(part.CFrame)
				clearance = math.max(clearance, (pose.Position - at.Position):Dot(direction) + halfExtent(part, at))
			end
		end
	end
	local home = pivot + direction * (reach + clearance + 0.18)
	chair:PivotTo(home)
	chair.Parent = parent
	return chair, home
end
skin("cone", "L0Cone")
skin("wetFloorSign", "L0WetSign")
skin("mattress", "L0Mattress")
skin("bucket", "L0Bucket")
skin("teddy", "L0Teddy")
skin("tv", "L0TV")
skin("phone", "L0Phone")
skin("umbrella", "L0Umbrella")
skin("lantern", "L0Lantern")
skin("vending", "L0Vending")
do
	local baseVending = Kit.vending
	function Kit.vending(cf, parent)
		local m, panel = baseVending(cf, parent)
		panel.Color = Color3.fromRGB(128, 136, 118)
		local light = panel:FindFirstChildWhichIsA("SurfaceLight")
		if light then light.Brightness = 0.3 end
		return m, panel
	end
end
skin("cooler", "L0Cooler")
skin("tripod", "L0Tripod")
skin("backpack", "L0Backpack")
skin("shoe", "L0Shoe")
skin("bottle", "L0Bottle")
skin("vent", "L0Vent")
skin("table", "L0Table", function(w, d)
	return Vector3.new((w or 6) / 6, 1, (d or 3.6) / 3.6)
end)
skin("ladder", "L0Ladder", function(height)
	return Vector3.new(1, (height or 8) / 8, 1)
end)
skin("clock", "L0ClockRim", nil, function(p)
	return not (math.abs(p.Size.X - 0.14) < 0.01 and math.abs(p.Size.Y - 2.55) < 0.01)
end)

-- A mesh that rides on a moving part (doors swing, lockers open).
-- The re-align is deferred: when the whole model moves (Model:PivotTo during a shift), the part's
-- CFrame signal fires mid-move, and snapping the mesh right then made PivotTo move it a second
-- time, leaving door meshes stranded away from their lockers/frames.
local function follow(mesh, part, offset)
	local pending = false
	local function align()
		pending = false
		if mesh.Parent and part.Parent then
			mesh.CFrame = part.CFrame * offset
		end
	end
	align()
	local conn = part:GetPropertyChangedSignal("CFrame"):Connect(function()
		if not pending then
			pending = true
			task.defer(align)
		end
	end)
	part.Destroying:Once(function()
		conn:Disconnect()
		mesh:Destroy()
	end)
end

local originalDoor = Kit.door
function Kit.door(cf, parent, color)
	local m = originalDoor(cf, parent, color)
	local slab
	for _, p in m:GetChildren() do
		if p:IsA("BasePart") and p.Size.Y > 6 then slab = p end
	end
	hideParts(m, function() return false end)
	local mesh = placeSkin("L0Door", m, slab.CFrame)
	if color then mesh.Color = Color3.new(1, 1, 1):Lerp(color, 0.35) end
	follow(mesh, slab, CFrame.new(mesh:GetAttribute("Center")))
	return m
end

local originalLocker = Kit.locker
function Kit.locker(cf, parent)
	local m, door, spot = originalLocker(cf, parent)
	hideParts(m, function() return false end)
	placeSkin("L0LockerBody", m, cf)
	local leaf = placeSkin("L0LockerDoor", m, door.CFrame)
	leaf.Name = "BlenderDoor"
	-- locker doors never swing, so the mesh simply rides along with the model when a bank moves
	leaf.CanCollide, leaf.CanQuery, leaf.CanTouch = false, false, false
	return m, door, spot
end

return Kit
