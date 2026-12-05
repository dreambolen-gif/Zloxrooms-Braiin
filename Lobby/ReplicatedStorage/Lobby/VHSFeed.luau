-- Decorative camera feeds for the Site-0 lobby and observation rooms (client).
--
-- Same camcorder look as Level 0's VHS camera - film grain, scanlines, a soft vignette, a blinking
-- REC, tape speed, clock / date and a running timecode with red/cyan colour bleed, and the
-- occasional tracking slip - but WITHOUT the black side borders, and drawn on monitor screens.
--
-- These are decoration only. The "footage" is a tiny scene built inside a ViewportFrame (a Level 0
-- hallway, the specimen chamber, Level 1's shop floor, a facility corridor). They never look at
-- real players, never show anyone's position and don't touch Level 0's camera or any gameplay.
--
--   local feed = VHSFeed.new(frame, { label = "CAM 01", location = "LEVEL 0 / C-04",
--                                     mode = "feed" | "static" | "nosignal" | "broken",
--                                     scene = "level0" | "chamber" | "store" | "facility" | "static",
--                                     readout = true, seed = 7 })
--   feed:update(now, dt)   -- ~10-15 times a second while visible
--   feed:destroy()

local VHSFeed = {}
VHSFeed.__index = VHSFeed

local GRAIN = "rbxassetid://133071901810248"
local STATIC = "rbxassetid://111170376588693"
local WALLPAPER = "rbxassetid://9457505111"
local CARPET = "rbxassetid://1192119235"
local CEILING = "rbxassetid://451274317"
local FONT = Font.new("rbxasset://fonts/families/Inconsolata.json", Enum.FontWeight.Bold)
local OSD = Color3.fromRGB(242, 242, 232)

local function part(parent, size, cf, color, material, transparency)
	local p = Instance.new("Part")
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Transparency = transparency or 0
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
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

local function figure(parent)
	local m = Instance.new("Model")
	m.Name = "Figure"
	local black = Color3.fromRGB(8, 8, 8)
	part(m, Vector3.new(1.2, 1.4, 1.1), CFrame.new(0, 10.6, 0), black)
	part(m, Vector3.new(2.2, 4.2, 1.1), CFrame.new(0, 7.7, 0), black)
	part(m, Vector3.new(0.6, 6, 0.6), CFrame.new(-1.5, 6.5, 0), black)
	part(m, Vector3.new(0.6, 6, 0.6), CFrame.new(1.5, 6.5, 0), black)
	part(m, Vector3.new(0.8, 5.6, 0.8), CFrame.new(-0.5, 2.8, 0), black)
	part(m, Vector3.new(0.8, 5.6, 0.8), CFrame.new(0.5, 2.8, 0), black)
	m.PrimaryPart = m:GetChildren()[2]
	m.Parent = parent
	return m
end

-- Scenes: each returns { model, cameras = {CFrame...}, path = {from, to}, ambient, light, dir }
local SCENES = {}

function SCENES.level0(world, rng)
	local m = Instance.new("Model")
	local wall = Color3.fromRGB(162, 142, 78)
	local floor = part(m, Vector3.new(60, 1, 120), CFrame.new(0, -0.5, -50), wall)
	texture(floor, CARPET, Enum.NormalId.Top, 6, Color3.new(0.97, 0.89, 0))
	local ceil = part(m, Vector3.new(60, 1, 120), CFrame.new(0, 13.5, -50), Color3.fromRGB(150, 132, 92))
	texture(ceil, CEILING, Enum.NormalId.Bottom, 25)
	local junction = -rng:NextNumber(36, 60)
	local function w(size, cf)
		local p = part(m, size, cf, wall)
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right } do
			texture(p, WALLPAPER, face, 12.5, Color3.new(1, 0.94, 0.9))
		end
	end
	w(Vector3.new(2, 13, 110), CFrame.new(-7, 6.5, -45))
	w(Vector3.new(2, 13, (-junction) - 6 + 10), CFrame.new(7, 6.5, (junction + 6 + 10) / 2 - 5))
	w(Vector3.new(2, 13, 60), CFrame.new(7, 6.5, junction - 6 - 30))
	w(Vector3.new(30, 13, 2), CFrame.new(22, 6.5, junction - 7))
	w(Vector3.new(30, 13, 2), CFrame.new(22, 6.5, junction + 7))
	w(Vector3.new(14, 13, 2), CFrame.new(0, 6.5, -100))
	for z = -6, -96, -16 do
		part(m, Vector3.new(6, 0.4, 3), CFrame.new(0, 12.8, z), Color3.fromRGB(255, 250, 220), Enum.Material.Neon)
	end
	part(m, Vector3.new(6, 0.4, 3), CFrame.new(18, 12.8, junction), Color3.fromRGB(255, 250, 220), Enum.Material.Neon)
	m.Parent = world
	return {
		model = m,
		cameras = {
			CFrame.lookAt(Vector3.new(5.5, 11, 4), Vector3.new(-1, 3, -45)),
			CFrame.lookAt(Vector3.new(-5.5, 11.5, 2), Vector3.new(3, 2, -40)),
			CFrame.lookAt(Vector3.new(5, 12, junction + 12), Vector3.new(14, 2, junction - 2)),
		},
		path = { Vector3.new(-3, 0, junction), Vector3.new(26, 0, junction) },
		stand = Vector3.new(rng:NextNumber(-3, 3), 0, -92),
		ambient = Color3.fromRGB(190, 170, 110),
		light = Color3.fromRGB(255, 240, 190),
	}
end

function SCENES.chamber(world, rng)
	local info = SCENES.level0(world, rng)
	-- a chair in the middle of the hall, like the one behind the glass
	local m = info.model
	local wood = Color3.fromRGB(112, 84, 58)
	part(m, Vector3.new(1.8, 0.25, 1.8), CFrame.new(0, 1.7, -24), wood)
	part(m, Vector3.new(1.8, 1.8, 0.25), CFrame.new(0, 2.7, -23.2), wood)
	for _, x in { -0.75, 0.75 } do
		for _, z in { -24.75, -23.25 } do
			part(m, Vector3.new(0.2, 1.6, 0.2), CFrame.new(x, 0.8, z), wood)
		end
	end
	info.cameras = { CFrame.lookAt(Vector3.new(6, 12, 2), Vector3.new(0, 1, -26)) }
	info.stand = Vector3.new(-4, 0, -40)
	return info
end

function SCENES.store(world, rng)
	local m = Instance.new("Model")
	part(m, Vector3.new(90, 1, 90), CFrame.new(0, -0.5, -40), Color3.fromRGB(70, 72, 74))
	part(m, Vector3.new(90, 1, 90), CFrame.new(0, 16.5, -40), Color3.fromRGB(28, 28, 30))
	for row = -2, 2 do
		local x = row * 12
		part(m, Vector3.new(3, 7, 50), CFrame.new(x, 3.5, -45), Color3.fromRGB(90, 96, 104), Enum.Material.Metal)
		for k = 1, 9 do
			local z = -70 + k * 5
			for level = 0, 2 do
				if rng:NextNumber() < 0.8 then
					part(m, Vector3.new(3.4, 1.4, 4.6), CFrame.new(x, 1.2 + level * 2.2, z), Color3.fromHSV(rng:NextNumber(), rng:NextNumber(0.4, 0.8), rng:NextNumber(0.5, 0.9)))
				end
			end
		end
	end
	for k = 0, 3 do
		part(m, Vector3.new(6, 3.6, 2.4), CFrame.new(-24 + k * 12, 1.8, -10), Color3.fromRGB(150, 150, 146), Enum.Material.SmoothPlastic)
	end
	for _, spot in { { -20, -30 }, { 0, -50 }, { 20, -30 }, { 0, -20 } } do
		part(m, Vector3.new(8, 0.3, 2), CFrame.new(spot[1], 16, spot[2]), Color3.fromRGB(220, 235, 255), Enum.Material.Neon)
	end
	m.Parent = world
	return {
		model = m,
		cameras = { CFrame.lookAt(Vector3.new(-30, 14, 2), Vector3.new(0, 2, -40)), CFrame.lookAt(Vector3.new(28, 14, -2), Vector3.new(-4, 1, -45)) },
		path = { Vector3.new(-35, 0, -16), Vector3.new(35, 0, -16) },
		stand = Vector3.new(5, 0, -60),
		ambient = Color3.fromRGB(90, 96, 110),
		light = Color3.fromRGB(200, 215, 240),
	}
end

function SCENES.facility(world, rng)
	local m = Instance.new("Model")
	local concrete = Color3.fromRGB(140, 142, 138)
	part(m, Vector3.new(20, 1, 80), CFrame.new(0, -0.5, -35), Color3.fromRGB(90, 92, 88))
	part(m, Vector3.new(20, 1, 80), CFrame.new(0, 14.5, -35), Color3.fromRGB(56, 58, 57))
	part(m, Vector3.new(2, 14, 80), CFrame.new(-9, 7, -35), concrete, Enum.Material.Concrete)
	part(m, Vector3.new(2, 14, 80), CFrame.new(9, 7, -35), concrete, Enum.Material.Concrete)
	part(m, Vector3.new(20, 14, 2), CFrame.new(0, 7, -74), Color3.fromRGB(100, 106, 104), Enum.Material.Metal)
	for k = 0, 5 do
		part(m, Vector3.new(2, 7, 2), CFrame.new(7, 3.5, -10 - k * 2.3), Color3.fromRGB(86, 102, 112), Enum.Material.Metal)
	end
	for z = -8, -68, -15 do
		part(m, Vector3.new(7, 0.3, 1.2), CFrame.new(0, 13.6, z), Color3.fromRGB(236, 244, 255), Enum.Material.Neon)
	end
	m.Parent = world
	return {
		model = m,
		cameras = { CFrame.lookAt(Vector3.new(-6, 12.5, 2), Vector3.new(2, 2, -45)) },
		path = { Vector3.new(-6, 0, -50), Vector3.new(6, 0, -50) },
		stand = Vector3.new(0, 0, -66),
		ambient = Color3.fromRGB(130, 140, 150),
		light = Color3.fromRGB(220, 235, 255),
	}
end

----------------------------------------------------------------------
-- Overlay (the Level 0 camcorder look)
----------------------------------------------------------------------

local function readoutLabel(parent, anchor, position, size, alignment, z)
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = anchor
	holder.Position = position
	holder.Size = size
	holder.ZIndex = z
	holder.Parent = parent
	local layers = {}
	for _, spec in {
		{ color = Color3.fromRGB(255, 50, 50), offset = 1, transparency = 0.55 },
		{ color = Color3.fromRGB(50, 255, 255), offset = -1, transparency = 0.62 },
		{ color = OSD, offset = 0, transparency = 0.05 },
	} do
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.FontFace = FONT
		label.TextScaled = true
		label.TextColor3 = spec.color
		label.TextTransparency = spec.transparency
		label.TextStrokeTransparency = if spec.offset == 0 then 0.8 else 1
		label.TextXAlignment = alignment
		label.Size = UDim2.fromScale(1, 1)
		label.Position = UDim2.fromOffset(spec.offset, 0)
		label.ZIndex = z
		label.Text = ""
		label.Parent = holder
		table.insert(layers, label)
	end
	return { holder = holder, layers = layers, base = position, text = "" }
end

local function setText(item, text)
	if item.text ~= text then
		item.text = text
		for _, label in item.layers do
			label.Text = text
		end
	end
end

function VHSFeed.new(container, opts)
	opts = opts or {}
	local self = setmetatable({}, VHSFeed)
	self.rng = Random.new(opts.seed or math.random(1, 1e6))
	local rng = self.rng
	self.mode = opts.mode or "feed"
	self.label = opts.label or "CAM"
	self.location = opts.location or ""
	self.started = os.clock() - rng:NextNumber(0, 5000)
	self.weird = string.find(self.location, "?", 1, true) ~= nil

	local root = Instance.new("Frame")
	root.Name = "VHSFeed"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundColor3 = Color3.fromRGB(4, 6, 6)
	root.BorderSizePixel = 0
	root.ClipsDescendants = true
	root.Parent = container
	self.root = root

	-- the footage
	local sceneName = opts.scene or "level0"
	if sceneName ~= "static" and SCENES[sceneName] then
		local vp = Instance.new("ViewportFrame")
		vp.Name = "Footage"
		vp.Size = UDim2.fromScale(1, 1)
		vp.BackgroundColor3 = Color3.new(0, 0, 0)
		vp.BorderSizePixel = 0
		vp.ZIndex = 1
		vp.Parent = root
		local world = Instance.new("WorldModel")
		world.Parent = vp
		local info = SCENES[sceneName](world, rng)
		vp.Ambient = info.ambient
		vp.LightColor = info.light
		vp.LightDirection = Vector3.new(-0.3, -1, -0.25)
		local cam = Instance.new("Camera")
		cam.FieldOfView = 62
		cam.Parent = vp
		vp.CurrentCamera = cam
		self.baseCamera = info.cameras[rng:NextInteger(1, #info.cameras)]
		cam.CFrame = self.baseCamera
		self.cam = cam
		self.vp = vp
		self.world = world
		self.info = info
		self.pans = rng:NextNumber() < 0.5
		self.nextFigure = os.clock() + (if self.weird then rng:NextNumber(6, 20) else rng:NextNumber(25, 80))
	end

	-- static (for "static" / "nosignal" / glitches)
	local static = Instance.new("ImageLabel")
	static.Name = "Static"
	static.Image = STATIC
	static.ScaleType = Enum.ScaleType.Tile
	static.TileSize = UDim2.fromOffset(128, 48)
	static.Size = UDim2.new(1, 128, 1, 48)
	static.BackgroundTransparency = 1
	static.ImageTransparency = if self.mode == "static" then 0.05 else 1
	static.ZIndex = 3
	static.Parent = root
	self.static = static

	local grain = Instance.new("ImageLabel")
	grain.Image = GRAIN
	grain.ScaleType = Enum.ScaleType.Tile
	grain.TileSize = UDim2.fromOffset(110, 110)
	grain.Size = UDim2.new(1, 110, 1, 110)
	grain.BackgroundTransparency = 1
	grain.ImageTransparency = if self.mode == "broken" then 0.65 else 0.84
	grain.ZIndex = 4
	grain.Parent = root
	self.grain = grain

	local lines = Instance.new("Frame")
	lines.BackgroundTransparency = 1
	lines.Size = UDim2.fromScale(1, 1)
	lines.ZIndex = 5
	lines.Parent = root
	for k = 0, 39 do
		local line = Instance.new("Frame")
		line.BorderSizePixel = 0
		line.BackgroundColor3 = Color3.new(0, 0, 0)
		line.BackgroundTransparency = 0.8
		line.Position = UDim2.fromScale(0, k / 40)
		line.Size = UDim2.new(1, 0, 0, 1)
		line.ZIndex = 5
		line.Parent = lines
	end
	for _, spec in { { 90, UDim2.fromScale(1, 0.22), UDim2.fromScale(0, 0) }, { 270, UDim2.fromScale(1, 0.22), UDim2.fromScale(0, 0.78) }, { 0, UDim2.fromScale(0.18, 1), UDim2.fromScale(0, 0) }, { 180, UDim2.fromScale(0.18, 1), UDim2.fromScale(0.82, 0) } } do
		local edge = Instance.new("Frame")
		edge.BorderSizePixel = 0
		edge.BackgroundColor3 = Color3.new(0, 0, 0)
		edge.Size = spec[2]
		edge.Position = spec[3]
		edge.ZIndex = 5
		edge.Parent = root
		local g = Instance.new("UIGradient")
		g.Rotation = spec[1]
		g.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(0.5, 0.8), NumberSequenceKeypoint.new(1, 1) })
		g.Parent = edge
	end

	local band = Instance.new("ImageLabel")
	band.Image = STATIC
	band.ScaleType = Enum.ScaleType.Tile
	band.TileSize = UDim2.fromOffset(128, 24)
	band.BackgroundTransparency = 1
	band.Visible = false
	band.ZIndex = 6
	band.Parent = root
	self.band = band

	if self.mode == "nosignal" then
		local blue = Instance.new("Frame")
		blue.Size = UDim2.fromScale(1, 1)
		blue.BackgroundColor3 = Color3.fromRGB(14, 20, 70)
		blue.BorderSizePixel = 0
		blue.ZIndex = 2
		blue.Parent = root
		self.blue = blue
	end
	if self.mode == "broken" then
		for _ = 1, 5 do
			local crack = Instance.new("Frame")
			crack.BorderSizePixel = 0
			crack.BackgroundColor3 = Color3.fromRGB(230, 236, 236)
			crack.BackgroundTransparency = 0.35
			crack.AnchorPoint = Vector2.new(0.5, 0.5)
			crack.Position = UDim2.fromScale(0.62 + rng:NextNumber(-0.08, 0.08), 0.4 + rng:NextNumber(-0.08, 0.08))
			crack.Size = UDim2.new(rng:NextNumber(0.3, 0.7), 0, 0, 1)
			crack.Rotation = rng:NextNumber(0, 180)
			crack.ZIndex = 7
			crack.Parent = root
		end
	end

	-- the readout
	if opts.readout ~= false then
		self.rec = readoutLabel(root, Vector2.new(0, 0), UDim2.fromScale(0.09, 0.05), UDim2.fromScale(0.3, 0.1), Enum.TextXAlignment.Left, 8)
		self.speed = readoutLabel(root, Vector2.new(1, 0), UDim2.fromScale(0.95, 0.05), UDim2.fromScale(0.2, 0.1), Enum.TextXAlignment.Right, 8)
		self.cam = self.cam
		self.camLabel = readoutLabel(root, Vector2.new(0, 0), UDim2.fromScale(0.05, 0.16), UDim2.fromScale(0.5, 0.08), Enum.TextXAlignment.Left, 8)
		self.where = readoutLabel(root, Vector2.new(0, 1), UDim2.fromScale(0.05, 0.84), UDim2.fromScale(0.9, 0.08), Enum.TextXAlignment.Left, 8)
		self.clock = readoutLabel(root, Vector2.new(0, 1), UDim2.fromScale(0.05, 0.94), UDim2.fromScale(0.5, 0.08), Enum.TextXAlignment.Left, 8)
		self.code = readoutLabel(root, Vector2.new(1, 1), UDim2.fromScale(0.95, 0.94), UDim2.fromScale(0.4, 0.08), Enum.TextXAlignment.Right, 8)
		setText(self.speed, "SP")
		setText(self.camLabel, self.label)
		setText(self.where, self.location)
		local dot = Instance.new("TextLabel")
		dot.BackgroundTransparency = 1
		dot.FontFace = FONT
		dot.TextScaled = true
		dot.Text = "\u{25CF}"
		dot.TextColor3 = Color3.fromRGB(235, 30, 30)
		dot.AnchorPoint = Vector2.new(1, 0)
		dot.Position = UDim2.fromScale(0.085, 0.05)
		dot.Size = UDim2.fromScale(0.05, 0.1)
		dot.ZIndex = 8
		dot.Parent = root
		self.dot = dot
		if self.mode == "nosignal" or self.mode == "static" then
			local big = Instance.new("TextLabel")
			big.BackgroundTransparency = 1
			big.FontFace = FONT
			big.TextScaled = true
			big.Text = if self.mode == "nosignal" then "NO SIGNAL" else "SIGNAL UNSTABLE"
			big.TextColor3 = OSD
			big.AnchorPoint = Vector2.new(0.5, 0.5)
			big.Position = UDim2.fromScale(0.5, 0.5)
			big.Size = UDim2.fromScale(0.7, 0.16)
			big.ZIndex = 8
			big.Parent = root
			self.big = big
		end
	end
	self.nextGlitch = os.clock() + rng:NextNumber(4, 16)
	self.nextGrain = 0
	return self
end

function VHSFeed:showFigure(now)
	local info = self.info
	if not info or self.figure then
		return
	end
	local rng = self.rng
	self.figure = figure(self.world)
	if rng:NextNumber() < 0.55 and info.path then
		local a, b = info.path[1], info.path[2]
		if rng:NextNumber() < 0.5 then
			a, b = b, a
		end
		self.figureMove = { a = a, b = b, start = now, duration = rng:NextNumber(3, 6) }
		self.figure:PivotTo(CFrame.lookAt(a, b))
	else
		local p = info.stand or info.path[1]
		self.figureMove = { a = p, b = p, start = now, duration = rng:NextNumber(2.5, 4.5) }
		self.figure:PivotTo(CFrame.lookAt(p, self.cam.CFrame.Position * Vector3.new(1, 0, 1)))
	end
end

function VHSFeed:update(now, dt)
	local rng = self.rng
	-- grain at ~15 fps
	if now >= self.nextGrain then
		self.nextGrain = now + 1 / 15
		self.grain.Position = UDim2.fromOffset(-rng:NextInteger(0, 109), -rng:NextInteger(0, 109))
		if self.mode == "static" or (self.static.ImageTransparency < 0.99) then
			self.static.Position = UDim2.fromOffset(-rng:NextInteger(0, 127), -rng:NextInteger(0, 47))
		end
	end
	-- the camera: still, or slowly panning like a security camera
	if self.cam and self.baseCamera then
		local yaw = if self.pans then math.sin((now - self.started) * 0.12) * 0.32 else 0
		local jitter = if self.mode == "broken" then rng:NextNumber(-0.01, 0.01) else 0
		self.cam.CFrame = self.baseCamera * CFrame.Angles(jitter, yaw, 0)
		-- sometimes something walks through the shot, or just stands there
		if self.figure then
			local move = self.figureMove
			local k = (now - move.start) / move.duration
			if k >= 1 then
				self.figure:Destroy()
				self.figure = nil
				self.nextFigure = now + (if self.weird then rng:NextNumber(10, 30) else rng:NextNumber(40, 120))
			elseif move.a ~= move.b then
				local p = move.a:Lerp(move.b, k)
				self.figure:PivotTo(CFrame.lookAt(p, move.b))
			end
		elseif now >= self.nextFigure and self.mode ~= "nosignal" then
			self:showFigure(now)
		end
	end
	-- tracking slips (and the odd burst of static)
	if not self.glitch and now >= self.nextGlitch then
		self.glitch = { start = now, duration = rng:NextNumber(0.3, 0.8), height = rng:NextNumber(0.05, 0.14) }
		self.nextGlitch = now + (if self.mode == "broken" then rng:NextNumber(1, 4) else rng:NextNumber(6, 22))
	end
	if self.glitch then
		local k = (now - self.glitch.start) / self.glitch.duration
		if k >= 1 then
			self.glitch = nil
			self.band.Visible = false
		else
			self.band.Visible = true
			self.band.Size = UDim2.new(1, 128, self.glitch.height, 0)
			self.band.Position = UDim2.new(0, -rng:NextInteger(0, 127), 1 - k * (1 + self.glitch.height), 0)
			self.band.ImageTransparency = 0.3 + rng:NextNumber() * 0.3
		end
	end
	if self.mode == "static" then
		-- now and then the picture almost comes back
		local through = (now % 9) < 0.35
		self.static.ImageTransparency = if through then 0.55 else 0.05
	elseif self.mode == "nosignal" then
		local burst = (now % 13) < 0.25
		self.static.ImageTransparency = if burst then 0.2 else 1
		if self.blue then
			self.blue.Visible = not burst
		end
	elseif self.mode == "broken" then
		local dark = (now % 5.3) < 0.4 or rng:NextNumber() < 0.02
		self.static.ImageTransparency = if dark then 0.15 else 0.9
		if self.vp then
			self.vp.Position = UDim2.fromScale(0, if rng:NextNumber() < 0.08 then rng:NextNumber(-0.1, 0.1) else 0)
		end
	end
	-- readout
	if self.dot then
		self.dot.Visible = (now % 1) < 0.6
		setText(self.rec, "REC")
		local stamp = DateTime.now()
		setText(self.clock, stamp:FormatLocalTime("A h:mm", "en-us"))
		local elapsed = math.floor(now - self.started)
		setText(self.code, string.format("%d:%02d:%02d", elapsed // 3600, (elapsed // 60) % 60, elapsed % 60))
		local shift = if self.glitch then rng:NextInteger(-3, 3) else 0
		for _, item in { self.rec, self.speed, self.camLabel, self.where, self.clock, self.code } do
			item.holder.Position = item.base + UDim2.fromOffset(shift, 0)
		end
	end
end

function VHSFeed:destroy()
	if self.root then
		self.root:Destroy()
		self.root = nil
	end
end

return VHSFeed
