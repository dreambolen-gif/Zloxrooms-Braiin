-- Editor-only build kit used to construct the Site-0 lobby and the observation room in Studio.
-- Nothing requires this at runtime; it's kept so the facility can be rebuilt or extended.

local CollectionService = game:GetService("CollectionService")
local K = {}

K.WALLPAPER = "rbxassetid://9457505111"
K.CARPET = "rbxassetid://1192119235"
K.CEILING = "rbxassetid://451274317"

K.C = {
	concrete = Color3.fromRGB(146, 148, 143),
	concreteDark = Color3.fromRGB(92, 96, 93),
	metal = Color3.fromRGB(78, 82, 80),
	metalLight = Color3.fromRGB(150, 154, 151),
	floor = Color3.fromRGB(98, 100, 96),
	ceiling = Color3.fromRGB(58, 60, 59),
	hazard = Color3.fromRGB(226, 182, 36),
	black = Color3.fromRGB(22, 22, 22),
	green = Color3.fromRGB(110, 255, 150),
	amber = Color3.fromRGB(255, 176, 64),
	red = Color3.fromRGB(255, 58, 48),
	desk = Color3.fromRGB(122, 116, 104),
	deskTop = Color3.fromRGB(70, 72, 70),
	beige = Color3.fromRGB(176, 168, 144),
	paper = Color3.fromRGB(196, 192, 176),
	wood = Color3.fromRGB(112, 84, 58),
	fabric = Color3.fromRGB(58, 66, 80),
	wall0 = Color3.fromRGB(162, 142, 78),
	light = Color3.fromRGB(228, 240, 255),
}
local C = K.C

function K.A(x, y, z)
	return CFrame.Angles(math.rad(x or 0), math.rad(y or 0), math.rad(z or 0))
end
local A = K.A

function K.model(name, parent)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

-- opts: name, transparency, reflectance, shape, collide (default true), shadow, query, massless
function K.part(parent, size, cf, color, material, opts)
	opts = opts or {}
	local p = Instance.new("Part")
	p.Name = opts.name or "Part"
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color or C.concrete
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = opts.collide ~= false
	p.CanTouch = false
	p.CanQuery = opts.collide ~= false or opts.query == true
	p.CastShadow = opts.shadow ~= false
	if opts.shape then
		p.Shape = opts.shape
	end
	if opts.transparency then
		p.Transparency = opts.transparency
	end
	if opts.reflectance then
		p.Reflectance = opts.reflectance
	end
	p.Parent = parent
	return p
end
local part = K.part

function K.cyl(parent, length, diameter, cf, color, material, opts)
	opts = opts or {}
	opts.shape = Enum.PartType.Cylinder
	return part(parent, Vector3.new(length, diameter, diameter), cf, color, material, opts)
end

function K.texture(p, id, face, tile, color, transparency)
	local t = Instance.new("Texture")
	t.Texture = id
	t.Face = face
	t.StudsPerTileU = tile
	t.StudsPerTileV = tile
	t.Color3 = color or Color3.new(1, 1, 1)
	t.Transparency = transparency or 0
	t.Parent = p
	return t
end

-- A SurfaceGui with one label. opts: font, color, bg, bgTransparency, ppm, light (LightInfluence),
-- align, scaled (default true), size (TextSize when not scaled), name, brightness, rich
function K.text(p, face, text, opts)
	opts = opts or {}
	local gui = Instance.new("SurfaceGui")
	gui.Name = opts.guiName or "Label"
	gui.Face = face or Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = opts.ppm or 50
	gui.LightInfluence = opts.light or 1
	gui.Brightness = opts.brightness or 1
	gui.MaxDistance = opts.maxDistance or 160
	gui.Parent = p
	local bg = Instance.new("Frame")
	bg.Name = "Background"
	bg.Size = UDim2.fromScale(1, 1)
	bg.BorderSizePixel = 0
	bg.BackgroundColor3 = opts.bg or Color3.new(0, 0, 0)
	bg.BackgroundTransparency = opts.bgTransparency or (if opts.bg then 0 else 1)
	bg.Parent = gui
	local label = Instance.new("TextLabel")
	label.Name = opts.name or "Text"
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, -(opts.pad or 8) * 2, 1, -(opts.pad or 8) * 2)
	label.Position = UDim2.fromOffset(opts.pad or 8, opts.pad or 8)
	label.Text = text
	label.RichText = opts.rich == true
	label.TextScaled = opts.scaled ~= false
	if opts.size then
		label.TextSize = opts.size
	end
	label.TextWrapped = true
	label.FontFace = opts.font or Font.fromEnum(Enum.Font.Michroma)
	label.TextColor3 = opts.color or Color3.fromRGB(230, 230, 220)
	label.TextXAlignment = opts.align or Enum.TextXAlignment.Center
	label.TextYAlignment = opts.valign or Enum.TextYAlignment.Center
	label.Parent = bg
	return gui, label
end

function K.tag(inst, tag)
	CollectionService:AddTag(inst, tag)
	return inst
end

----------------------------------------------------------------------
-- Structure
----------------------------------------------------------------------

-- A wall segment between two points on the floor (a, b in world space, same Y = floor),
-- from y0 to y1 above that floor.
function K.wall(parent, a, b, y0, y1, thickness, color, material)
	local mid = (a + b) / 2
	local length = (b - a).Magnitude
	local cf = CFrame.lookAt(mid, b) * CFrame.new(0, (y0 + y1) / 2, 0)
	return part(parent, Vector3.new(thickness or 2, y1 - y0, length), cf, color or C.concrete, material or Enum.Material.Concrete)
end

-- A fluorescent strip fixture hanging just under the ceiling. cf: centre of the fixture.
function K.fixture(parent, cf, opts)
	opts = opts or {}
	local m = K.model("LightFixture", parent)
	part(m, Vector3.new(8.4, 0.35, 1.8), cf, C.metalLight, Enum.Material.Metal, { name = "Housing" })
	local tube = part(m, Vector3.new(7.8, 0.12, 1.2), cf * CFrame.new(0, -0.2, 0), opts.tube or Color3.fromRGB(236, 244, 255), Enum.Material.Neon, { name = "Tube", collide = false, shadow = false })
	local light = Instance.new("SurfaceLight")
	light.Face = Enum.NormalId.Bottom
	light.Angle = 120
	light.Range = opts.range or 22
	light.Brightness = opts.brightness or 1.4
	light.Color = opts.color or C.light
	light.Shadows = opts.shadows == true
	light.Parent = tube
	for _, x in { -3.6, 3.6 } do
		part(m, Vector3.new(0.08, opts.hang or 0.6, 0.08), cf * CFrame.new(x, (opts.hang or 0.6) / 2 + 0.17, 0), C.black, Enum.Material.Metal, { collide = false, shadow = false })
	end
	if opts.flicker then
		K.tag(tube, "FlickerLight")
	end
	if opts.dead then
		tube.Material = Enum.Material.SmoothPlastic
		tube.Color = Color3.fromRGB(120, 124, 126)
		light.Enabled = false
	end
	return m, tube
end

function K.hazardStripes(parent, cf, length, width, thick)
	local m = K.model("HazardStripes", parent)
	part(m, Vector3.new(length, thick or 0.04, width), cf, C.black, Enum.Material.SmoothPlastic, { collide = false, shadow = false })
	local n = math.floor(length / (width * 1.2))
	for i = 0, n - 1 do
		local x = -length / 2 + (i + 0.5) * (length / n)
		part(m, Vector3.new(width * 0.5, (thick or 0.04) + 0.01, width * 1.25), cf * CFrame.new(x, 0, 0) * A(0, 45, 0), C.hazard, Enum.Material.SmoothPlastic, { collide = false, shadow = false })
	end
	return m
end

-- Flat sign panel on a wall (cf: centre, LookVector out of the wall).
function K.sign(parent, cf, size, text, opts)
	opts = opts or {}
	local p = part(parent, Vector3.new(size.X, size.Y, 0.15), cf, opts.panel or C.black, opts.material or Enum.Material.SmoothPlastic, { name = opts.name or "Sign", collide = false })
	local _, label = K.text(p, Enum.NormalId.Front, text, {
		font = opts.font,
		color = opts.color,
		bg = opts.bg,
		ppm = opts.ppm or 40,
		light = opts.light,
		brightness = opts.brightness,
		pad = opts.pad,
		align = opts.align,
		rich = opts.rich,
	})
	return p, label
end

function K.poster(parent, cf, size, title, body, opts)
	opts = opts or {}
	local p = part(parent, Vector3.new(size.X, size.Y, 0.05), cf, opts.paper or Color3.fromRGB(206, 200, 182), Enum.Material.SmoothPlastic, { name = "Poster", collide = false })
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 60
	gui.LightInfluence = 1
	gui.Parent = p
	local band = Instance.new("Frame")
	band.Size = UDim2.fromScale(1, 0.22)
	band.BorderSizePixel = 0
	band.BackgroundColor3 = opts.band or Color3.fromRGB(160, 40, 30)
	band.Parent = gui
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.new(1, -16, 1, -8)
	t.Position = UDim2.fromOffset(8, 4)
	t.TextScaled = true
	t.Text = title
	t.FontFace = Font.fromEnum(Enum.Font.Michroma)
	t.TextColor3 = Color3.fromRGB(245, 240, 225)
	t.Parent = band
	local b = Instance.new("TextLabel")
	b.BackgroundTransparency = 1
	b.Position = UDim2.fromScale(0.07, 0.27)
	b.Size = UDim2.fromScale(0.86, 0.68)
	b.TextScaled = true
	b.TextWrapped = true
	b.Text = body
	b.FontFace = Font.fromEnum(Enum.Font.SpecialElite)
	b.TextColor3 = Color3.fromRGB(34, 32, 28)
	b.TextXAlignment = Enum.TextXAlignment.Left
	b.TextYAlignment = Enum.TextYAlignment.Top
	b.Parent = gui
	return p
end

function K.pipe(parent, a, b, diameter, color)
	local length = (b - a).Magnitude
	local cf = CFrame.lookAt((a + b) / 2, b) * A(0, 90, 0)
	return K.cyl(parent, length, diameter or 0.8, cf, color or Color3.fromRGB(110, 104, 92), Enum.Material.Metal, { collide = false })
end

----------------------------------------------------------------------
-- Furniture (cf on the floor; -Z / LookVector = the side that faces the room / the user)
----------------------------------------------------------------------

function K.desk(parent, cf, w, d)
	w, d = w or 6.5, d or 3.2
	local m = K.model("Desk", parent)
	part(m, Vector3.new(w, 0.28, d), cf * CFrame.new(0, 3.0, 0), C.deskTop, Enum.Material.SmoothPlastic)
	part(m, Vector3.new(w - 0.4, 2.2, 0.15), cf * CFrame.new(0, 1.8, d / 2 - 0.2), C.desk, Enum.Material.Metal)
	for _, x in { -w / 2 + 0.25, w / 2 - 0.25 } do
		part(m, Vector3.new(0.25, 2.9, d - 0.3), cf * CFrame.new(x, 1.45, 0), C.desk, Enum.Material.Metal)
	end
	part(m, Vector3.new(1.4, 2.6, d - 0.4), cf * CFrame.new(w / 2 - 1.1, 1.4, 0), C.desk, Enum.Material.Metal)
	for i = 0, 2 do
		part(m, Vector3.new(1.3, 0.75, 0.05), cf * CFrame.new(w / 2 - 1.1, 0.55 + i * 0.85, -d / 2 + 0.17), C.metalLight, Enum.Material.Metal, { collide = false })
	end
	return m, cf * CFrame.new(0, 3.14, 0)
end

function K.chair(parent, cf, tipped)
	local m = K.model("Chair", parent)
	local base = cf
	if tipped then
		base = cf * CFrame.new(0, 0.9, 0) * A(-86, 0, 0) * CFrame.new(0, -0.9, 0) * CFrame.new(0, 0, -1)
	end
	part(m, Vector3.new(1.9, 0.3, 1.9), base * CFrame.new(0, 1.6, 0), C.fabric, Enum.Material.Fabric, { collide = not tipped })
	part(m, Vector3.new(1.9, 2.0, 0.28), base * CFrame.new(0, 2.8, 0.85) * A(-8, 0, 0), C.fabric, Enum.Material.Fabric, { collide = not tipped })
	part(m, Vector3.new(0.22, 1.35, 0.22), base * CFrame.new(0, 0.8, 0), C.black, Enum.Material.Metal, { collide = false })
	part(m, Vector3.new(2.1, 0.14, 0.28), base * CFrame.new(0, 0.18, 0), C.black, Enum.Material.Metal, { collide = false })
	part(m, Vector3.new(0.28, 0.14, 2.1), base * CFrame.new(0, 0.18, 0), C.black, Enum.Material.Metal, { collide = false })
	return m
end

function K.cabinet(parent, cf, open)
	local m = K.model("FilingCabinet", parent)
	part(m, Vector3.new(1.9, 4.6, 2.3), cf * CFrame.new(0, 2.3, 0), Color3.fromRGB(120, 126, 122), Enum.Material.Metal)
	for i = 0, 3 do
		local y = 0.65 + i * 1.12
		if open and i == 2 then
			part(m, Vector3.new(1.7, 0.95, 1.5), cf * CFrame.new(0, y, -1.75), Color3.fromRGB(120, 126, 122), Enum.Material.Metal, { collide = false })
			part(m, Vector3.new(1.4, 0.8, 1.2), cf * CFrame.new(0, y + 0.12, -1.75), C.paper, Enum.Material.SmoothPlastic, { collide = false })
		else
			part(m, Vector3.new(1.75, 1, 0.06), cf * CFrame.new(0, y, -1.17), Color3.fromRGB(108, 114, 110), Enum.Material.Metal, { collide = false })
			part(m, Vector3.new(0.6, 0.12, 0.12), cf * CFrame.new(0, y + 0.2, -1.24), C.black, Enum.Material.Metal, { collide = false })
		end
	end
	return m
end

function K.shelf(parent, cf, w, h, rng)
	local m = K.model("Shelving", parent)
	w, h = w or 8, h or 9
	for _, x in { -w / 2 + 0.15, w / 2 - 0.15 } do
		part(m, Vector3.new(0.3, h, 2.4), cf * CFrame.new(x, h / 2, 0), Color3.fromRGB(84, 90, 88), Enum.Material.Metal)
	end
	local levels = math.floor(h / 2.2)
	for i = 0, levels do
		local y = 0.4 + i * 2.2
		part(m, Vector3.new(w, 0.15, 2.4), cf * CFrame.new(0, y, 0), Color3.fromRGB(96, 102, 100), Enum.Material.Metal)
		if i < levels then
			local x = -w / 2 + 0.6
			while x < w / 2 - 1 do
				local bw = rng:NextNumber(0.9, 1.8)
				local bh = rng:NextNumber(0.9, 1.7)
				if rng:NextNumber() < 0.75 then
					local color = if rng:NextNumber() < 0.6 then Color3.fromRGB(160, 124, 82) else Color3.fromRGB(rng:NextInteger(40, 120), rng:NextInteger(40, 90), rng:NextInteger(40, 90))
					part(m, Vector3.new(bw, bh, rng:NextNumber(1.2, 2)), cf * CFrame.new(x + bw / 2, y + 0.08 + bh / 2, rng:NextNumber(-0.2, 0.2)), color, if color.R > 0.55 then Enum.Material.Cardboard else Enum.Material.SmoothPlastic, { collide = false })
				end
				x += bw + rng:NextNumber(0.1, 0.4)
			end
		end
	end
	return m
end

function K.box(parent, cf, size, collide)
	local m = K.model("Crate", parent)
	part(m, size, cf * CFrame.new(0, size.Y / 2, 0), Color3.fromRGB(150, 116, 74), Enum.Material.Cardboard, { collide = collide })
	part(m, Vector3.new(size.X * 0.22, 0.03, size.Z + 0.02), cf * CFrame.new(0, size.Y + 0.01, 0), Color3.fromRGB(190, 166, 120), Enum.Material.SmoothPlastic, { collide = false, shadow = false })
	return m
end

function K.papers(parent, cf, n, radius, rng)
	local m = K.model("Papers", parent)
	for _ = 1, n do
		part(m, Vector3.new(0.85, 0.02, 1.15), cf * CFrame.new(rng:NextNumber(-radius, radius), rng:NextNumber(0.02, 0.05), rng:NextNumber(-radius, radius)) * A(0, rng:NextNumber(0, 360), 0), C.paper:Lerp(Color3.fromRGB(176, 166, 136), rng:NextNumber()), Enum.Material.SmoothPlastic, { collide = false, shadow = false })
	end
	return m
end

function K.mug(parent, cf)
	return K.cyl(parent, 0.5, 0.42, cf * CFrame.new(0, 0.25, 0) * A(0, 0, 90), Color3.fromRGB(200, 196, 186), Enum.Material.SmoothPlastic, { collide = false })
end

-- An old CRT monitor. Returns the model and its screen (screen Front face = the cf's LookVector).
function K.crt(parent, cf, opts)
	opts = opts or {}
	local s = opts.scale or 1
	local m = K.model(opts.name or "Monitor", parent)
	local body = opts.body or C.beige
	part(m, Vector3.new(2.6 * s, 2.25 * s, 2.3 * s), cf * CFrame.new(0, 1.15 * s, 0.3 * s), body, Enum.Material.SmoothPlastic)
	part(m, Vector3.new(1.7 * s, 1.5 * s, 1.0 * s), cf * CFrame.new(0, 1.05 * s, 1.6 * s), body, Enum.Material.SmoothPlastic, { collide = false })
	part(m, Vector3.new(2.6 * s, 0.22 * s, 0.25 * s), cf * CFrame.new(0, 2.16 * s, -0.86 * s), body:Lerp(Color3.new(0, 0, 0), 0.1), Enum.Material.SmoothPlastic, { collide = false })
	part(m, Vector3.new(2.6 * s, 0.22 * s, 0.25 * s), cf * CFrame.new(0, 0.13 * s, -0.86 * s), body:Lerp(Color3.new(0, 0, 0), 0.1), Enum.Material.SmoothPlastic, { collide = false })
	local screen = part(m, Vector3.new(2.15 * s, 1.62 * s, 0.05), cf * CFrame.new(0, 1.15 * s, -0.86 * s), Color3.fromRGB(8, 14, 10), Enum.Material.SmoothPlastic, { name = "Screen", collide = false, query = true, shadow = false })
	local led = part(m, Vector3.new(0.12 * s, 0.12 * s, 0.05), cf * CFrame.new(1.05 * s, 0.13 * s, -1.0 * s), C.green, Enum.Material.Neon, { name = "PowerLed", collide = false, shadow = false })
	return m, screen, led
end

-- A dispatch terminal: desk + CRT + keyboard. kind = "lobby" or "party". Returns the screen.
function K.terminal(parent, cf, id, kind)
	local m = K.model("Terminal" .. id, parent)
	local _, top = K.desk(m, cf, 6, 3.2)
	local _, screen = K.crt(m, top * CFrame.new(0, 0, 0.25), { name = "Monitor" })
	part(m, Vector3.new(2.5, 0.14, 0.85), top * CFrame.new(0, 0.07, -1.0) * A(4, 0, 0), C.beige, Enum.Material.SmoothPlastic, { collide = false })
	for i = 0, 3 do
		part(m, Vector3.new(2.3, 0.04, 0.12), top * CFrame.new(0, 0.15, -0.72 - i * 0.17) * A(4, 0, 0), Color3.fromRGB(150, 144, 124), Enum.Material.SmoothPlastic, { collide = false, shadow = false })
	end
	part(m, Vector3.new(0.35, 0.12, 0.55), top * CFrame.new(1.7, 0.06, -0.9), C.beige, Enum.Material.SmoothPlastic, { collide = false })
	screen:SetAttribute("TerminalId", id)
	screen:SetAttribute("Kind", kind)
	K.tag(screen, "LobbyTerminal")
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "UsePrompt"
	prompt.ActionText = if kind == "party" then "Open console" else "Use terminal"
	prompt.ObjectText = if kind == "party" then "Party console" else "Dispatch terminal"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = screen
	return screen, m, top
end

-- A security camera on a wall bracket, looking along the cf's LookVector (pitched down a bit).
function K.secCamera(parent, cf)
	local m = K.model("SecurityCamera", parent)
	part(m, Vector3.new(0.5, 0.5, 1.2), cf * CFrame.new(0, 0, 0.6), C.metal, Enum.Material.Metal, { collide = false })
	local body = cf * CFrame.new(0, -0.6, -0.6) * A(-18, 0, 0)
	part(m, Vector3.new(1.0, 0.9, 2.0), body, Color3.fromRGB(196, 198, 194), Enum.Material.SmoothPlastic, { collide = false })
	part(m, Vector3.new(1.2, 0.12, 2.3), body * CFrame.new(0, 0.5, -0.15), Color3.fromRGB(170, 172, 168), Enum.Material.SmoothPlastic, { collide = false })
	K.cyl(m, 0.3, 0.6, body * CFrame.new(0, 0, -1.1) * A(0, 90, 0), C.black, Enum.Material.Glass, { collide = false })
	local led = part(m, Vector3.new(0.1, 0.1, 0.1), body * CFrame.new(0.32, 0.25, -1.0), C.red, Enum.Material.Neon, { name = "Led", collide = false, shadow = false, shape = Enum.PartType.Ball })
	K.tag(led, "BlinkLED")
	return m
end

-- An emergency beacon: a red (or amber) lamp in a cage. cf: on the wall, LookVector out.
function K.beacon(parent, cf, color, tagName)
	local m = K.model("Beacon", parent)
	part(m, Vector3.new(0.9, 0.3, 0.9), cf * CFrame.new(0, -0.15, 0.2), C.metal, Enum.Material.Metal, { collide = false })
	local lamp = K.cyl(m, 0.9, 0.75, cf * CFrame.new(0, 0.3, 0.2) * A(0, 0, 90), color or C.red, Enum.Material.Neon, { name = "Lamp", collide = false, shadow = false, transparency = 0.15 })
	local light = Instance.new("PointLight")
	light.Color = color or C.red
	light.Range = 12
	light.Brightness = 0.9
	light.Shadows = false
	light.Parent = lamp
	K.tag(lamp, tagName or "Beacon")
	return m, lamp
end

-- A heavy sealed door in a wall, with a keycard reader. cf: floor centre of the doorway at the wall
-- surface, LookVector out into the room.
function K.sealedDoor(parent, cf, label, opts)
	opts = opts or {}
	local m = K.model("SealedDoor", parent)
	local w, h = opts.width or 6, opts.height or 9
	part(m, Vector3.new(w + 1.6, h + 0.8, 0.6), cf * CFrame.new(0, (h + 0.8) / 2, 0.1), C.metal, Enum.Material.Metal)
	local leaf = part(m, Vector3.new(w, h, 0.4), cf * CFrame.new(0, h / 2, -0.25), opts.color or Color3.fromRGB(120, 128, 124), Enum.Material.DiamondPlate, { name = "Leaf" })
	part(m, Vector3.new(0.08, h, 0.45), cf * CFrame.new(0, h / 2, -0.27), C.black, Enum.Material.Metal, { collide = false })
	part(m, Vector3.new(w, 0.5, 0.42), cf * CFrame.new(0, h - 0.6, -0.27), C.hazard, Enum.Material.SmoothPlastic, { collide = false })
	part(m, Vector3.new(1.4, 1.0, 0.06), cf * CFrame.new(-w / 4, h * 0.62, -0.47), Color3.fromRGB(30, 36, 34), Enum.Material.Glass, { collide = false, transparency = 0.1 })
	if label then
		K.sign(m, cf * CFrame.new(0, h + 1.6, -0.1), Vector2.new(w + 1, 1.1), label, { color = Color3.fromRGB(236, 230, 210), panel = Color3.fromRGB(40, 42, 40), ppm = 40 })
	end
	local reader = part(m, Vector3.new(0.8, 1.2, 0.3), cf * CFrame.new(w / 2 + 1.4, 4, -0.15), Color3.fromRGB(40, 42, 40), Enum.Material.SmoothPlastic, { name = "Reader" })
	local led = part(m, Vector3.new(0.18, 0.18, 0.05), cf * CFrame.new(w / 2 + 1.4, 4.35, -0.32), C.red, Enum.Material.Neon, { name = "ReaderLed", collide = false, shadow = false })
	local slot = part(m, Vector3.new(0.5, 0.06, 0.05), cf * CFrame.new(w / 2 + 1.4, 3.9, -0.32), C.black, Enum.Material.SmoothPlastic, { collide = false, shadow = false })
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "KeycardPrompt"
	prompt.ActionText = "Swipe keycard"
	prompt.ObjectText = label or "Restricted door"
	prompt.HoldDuration = 0.3
	prompt.MaxActivationDistance = 6
	prompt.RequiresLineOfSight = false
	prompt.Parent = reader
	K.tag(reader, "KeycardReader")
	return m, leaf
end

function K.locker(parent, cf)
	local m = K.model("Locker", parent)
	local c = Color3.fromRGB(86, 102, 112)
	part(m, Vector3.new(2.2, 7, 2.2), cf * CFrame.new(0, 3.5, 0), c, Enum.Material.Metal)
	part(m, Vector3.new(2.0, 6.7, 0.06), cf * CFrame.new(0, 3.5, -1.12), c:Lerp(Color3.new(1, 1, 1), 0.06), Enum.Material.Metal, { collide = false })
	for i = 0, 3 do
		part(m, Vector3.new(1.2, 0.08, 0.04), cf * CFrame.new(0, 6.2 - i * 0.25, -1.16), C.black, Enum.Material.SmoothPlastic, { collide = false, shadow = false })
	end
	part(m, Vector3.new(0.1, 0.5, 0.1), cf * CFrame.new(0.75, 3.6, -1.2), C.black, Enum.Material.Metal, { collide = false })
	return m
end

function K.cooler(parent, cf, label)
	local m = K.model("AlmondWaterCooler", parent)
	part(m, Vector3.new(1.6, 3.2, 1.6), cf * CFrame.new(0, 1.6, 0), Color3.fromRGB(222, 220, 212), Enum.Material.SmoothPlastic)
	K.cyl(m, 1.8, 1.3, cf * CFrame.new(0, 4.1, 0) * A(0, 0, 90), Color3.fromRGB(236, 226, 200), Enum.Material.Glass, { transparency = 0.4, collide = false })
	part(m, Vector3.new(0.3, 0.2, 0.3), cf * CFrame.new(0, 2.4, -0.85), Color3.fromRGB(60, 120, 220), Enum.Material.SmoothPlastic, { collide = false })
	if label then
		local tag = part(m, Vector3.new(1.3, 0.5, 0.04), cf * CFrame.new(0, 1.6, -0.82), Color3.fromRGB(240, 238, 230), Enum.Material.SmoothPlastic, { collide = false })
		K.text(tag, Enum.NormalId.Front, label, { font = Font.fromEnum(Enum.Font.GothamBold), color = Color3.fromRGB(46, 84, 170), ppm = 120 })
	end
	return m
end

function K.whiteboard(parent, cf, text, size)
	size = size or Vector2.new(9, 4.5)
	local m = K.model("Whiteboard", parent)
	part(m, Vector3.new(size.X + 0.4, size.Y + 0.4, 0.2), cf * CFrame.new(0, 0, 0.05), Color3.fromRGB(160, 164, 164), Enum.Material.Metal, { collide = false })
	local board = part(m, Vector3.new(size.X, size.Y, 0.08), cf * CFrame.new(0, 0, -0.06), Color3.fromRGB(232, 234, 230), Enum.Material.SmoothPlastic, { collide = false })
	K.text(board, Enum.NormalId.Front, text, { font = Font.fromEnum(Enum.Font.PermanentMarker), color = Color3.fromRGB(30, 40, 90), ppm = 40, align = Enum.TextXAlignment.Left, valign = Enum.TextYAlignment.Top, pad = 14 })
	part(m, Vector3.new(size.X * 0.6, 0.15, 0.4), cf * CFrame.new(0, -size.Y / 2 - 0.2, -0.2), Color3.fromRGB(160, 164, 164), Enum.Material.Metal, { collide = false })
	return m
end

-- A decorative "camera feed" monitor: the client draws a Level 0-style camcorder feed on it.
-- mode: "feed" (a scene), "static", "nosignal", "broken"; scene: "level0" / "dark" / "chamber"
function K.decorMonitor(parent, cf, label, location, mode, scene, scale)
	local m, screen = K.crt(parent, cf, { name = "FeedMonitor", scale = scale or 1, body = Color3.fromRGB(70, 74, 72) })
	screen:SetAttribute("CamLabel", label)
	screen:SetAttribute("Location", location)
	screen:SetAttribute("Mode", mode or "feed")
	screen:SetAttribute("Scene", scene or "level0")
	K.tag(screen, "DecorMonitor")
	return m, screen
end

return K
