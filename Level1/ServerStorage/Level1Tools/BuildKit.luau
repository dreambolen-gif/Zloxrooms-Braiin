-- V18 build kit: small helpers the Level 1 builders use to make clean, consistently named,
-- anchored geometry. Edit-time only (run the builders from the command bar / MCP).
local CollectionService = game:GetService("CollectionService")

local Kit = {}
Kit.F = 3.17 -- market floor

Kit.C = {
	Wall = Color3.fromRGB(214, 206, 188),
	WallDirty = Color3.fromRGB(176, 168, 148),
	Trim = Color3.fromRGB(150, 30, 30),
	Steel = Color3.fromRGB(150, 154, 158),
	DarkSteel = Color3.fromRGB(62, 64, 68),
	Locker = Color3.fromRGB(84, 104, 120),
	Floor = Color3.fromRGB(196, 190, 176),
	Concrete = Color3.fromRGB(128, 124, 116),
	Ceiling = Color3.fromRGB(206, 204, 196),
	LightWarm = Color3.fromRGB(255, 244, 222),
	LightCold = Color3.fromRGB(214, 236, 255),
	Emergency = Color3.fromRGB(255, 70, 40),
	Cardboard = Color3.fromRGB(176, 136, 92),
	Pharmacy = Color3.fromRGB(46, 140, 96),
	Electronics = Color3.fromRGB(40, 90, 170),
	Frost = Color3.fromRGB(214, 232, 240),
	Yellow = Color3.fromRGB(226, 186, 40),
}

function Kit.folder(parent, name)
	local f = parent:FindFirstChild(name)
	if not f then
		f = Instance.new("Folder")
		f.Name = name
		f.Parent = parent
	end
	return f
end

function Kit.model(parent, name)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

-- part(parent, name, size, cframe, color, material, opts)
function Kit.part(parent, name, size, cf, color, material, opts)
	local p = Instance.new((opts and opts.class) or "Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = if typeof(cf) == "Vector3" then CFrame.new(cf) else cf
	p.Color = color or Kit.C.Wall
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if opts then
		if opts.variant then p.MaterialVariant = opts.variant end
		if opts.collide == false then p.CanCollide = false end
		if opts.query == false then p.CanQuery = false end
		if opts.touch == false then p.CanTouch = false end
		if opts.shadow == false then p.CastShadow = false end
		if opts.transparency then p.Transparency = opts.transparency end
		if opts.reflectance then p.Reflectance = opts.reflectance end
		if opts.shape then p.Shape = opts.shape end
		if opts.attrs then
			for k, v in opts.attrs do p:SetAttribute(k, v) end
		end
		if opts.tags then
			for _, t in opts.tags do CollectionService:AddTag(p, t) end
		end
	end
	p.Parent = parent
	return p
end

-- an axis-aligned box from two corners (min, max)
function Kit.box(parent, name, a, b, color, material, opts)
	local mn, mx = a:Min(b), a:Max(b)
	return Kit.part(parent, name, mx - mn, CFrame.new((mn + mx) / 2), color, material, opts)
end

-- a wall along X or Z between two floor points, with optional door gaps { {from, to, height} } measured along the wall
function Kit.wall(parent, name, p0, p1, height, thick, color, gaps, opts)
	local dir = (p1 - p0)
	local len = dir.Magnitude
	local unit = dir.Unit
	local alongX = math.abs(unit.X) > 0.5
	local y0 = p0.Y
	gaps = gaps or {}
	table.sort(gaps, function(g1, g2) return g1[1] < g2[1] end)
	local segs = {}
	local cursor = 0
	for _, g in gaps do
		if g[1] > cursor then table.insert(segs, { cursor, g[1], 0, height }) end
		local gh = g[3] or 9
		if gh < height then table.insert(segs, { g[1], g[2], gh, height }) end -- lintel
		cursor = g[2]
	end
	if cursor < len then table.insert(segs, { cursor, len, 0, height }) end
	local parts = {}
	for i, s in segs do
		local a = p0 + unit * s[1]
		local b = p0 + unit * s[2]
		local mid = (a + b) / 2
		local h = s[4] - s[3]
		local size = if alongX then Vector3.new(s[2] - s[1], h, thick) else Vector3.new(thick, h, s[2] - s[1])
		local p = Kit.part(parent, name, size, CFrame.new(mid.X, y0 + s[3] + h / 2, mid.Z), color or Kit.C.Wall, Enum.Material.Brick, opts or { variant = "Kostco V13 Painted CMU" })
		table.insert(parts, p)
	end
	return parts
end

-- a ceiling light the story's light system knows about (flicker / power cuts / blackouts)
function Kit.storeLight(parent, pos, color, range, brightness, long)
	local p = Kit.part(parent, "StoreLight", if long then Vector3.new(6, 0.25, 1) else Vector3.new(2.4, 0.2, 2.4), CFrame.new(pos), color or Kit.C.LightWarm, Enum.Material.Neon, { collide = false, shadow = false, query = false, touch = false, attrs = { KostcoStoreLight = true } })
	local l = Instance.new("PointLight")
	l.Range = range or 22
	l.Brightness = brightness or 1.2
	l.Color = color or Kit.C.LightWarm
	l.Shadows = true
	l.Parent = p
	local housing = Kit.part(parent, "LightHousing", p.Size + Vector3.new(0.4, 0.3, 0.4), CFrame.new(pos + Vector3.new(0, 0.25, 0)), Kit.C.Steel, Enum.Material.Metal, { collide = false, query = false, touch = false })
	return p, housing
end

-- red emergency lamp: dark until the blackout system turns it on
function Kit.emergencyLight(parent, pos, facing)
	local cf = CFrame.lookAt(pos, pos + (facing or Vector3.new(0, -1, 0)))
	local box = Kit.part(parent, "EmergencyLight", Vector3.new(1.6, 0.8, 0.6), cf, Color3.fromRGB(60, 20, 18), Enum.Material.SmoothPlastic, { collide = false, query = false, touch = false, shadow = false, tags = { "EmergencyLight" } })
	local l = Instance.new("SpotLight")
	l.Angle = 110
	l.Range = 26
	l.Brightness = 0
	l.Color = Kit.C.Emergency
	l.Face = Enum.NormalId.Front
	l.Enabled = false
	l.Parent = box
	return box
end

-- a sign with text on one face
function Kit.sign(parent, name, size, cf, text, bg, fg, face, font)
	local p = Kit.part(parent, name, size, cf, bg or Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, { collide = false, query = false, touch = false })
	local gui = Instance.new("SurfaceGui")
	gui.Face = face or Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0.6
	gui.Parent = p
	local t = Instance.new("TextLabel")
	t.Name = "Text"
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Text = text
	t.TextScaled = true
	t.TextColor3 = fg or Color3.new(0.1, 0.1, 0.1)
	t.FontFace = font or Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
	t.Parent = gui
	return p
end

-- a readable lore document (uses Market.Data.Docs[docId] through MarketClient)
function Kit.doc(parent, docId, cf, kind, objectText)
	local size = if kind == "card" then Vector3.new(0.6, 0.04, 0.9) elseif kind == "screen" then Vector3.new(1.6, 1.1, 0.15) else Vector3.new(1.1, 0.04, 1.5)
	local p = Kit.part(parent, "Doc_" .. docId, size, cf, if kind == "screen" then Color3.fromRGB(20, 30, 24) else Color3.fromRGB(236, 232, 214), if kind == "screen" then Enum.Material.Neon else Enum.Material.SmoothPlastic, { collide = false, shadow = false, attrs = { LoreDoc = docId } , tags = { "LoreDoc" } })
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Read"
	prompt.ObjectText = objectText or "Paper"
	prompt.MaxActivationDistance = 7
	prompt.HoldDuration = 0.15
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("MarketDoc", docId)
	prompt.Parent = p
	return p
end

function Kit.prompt(part, action, object, hold, dist)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = action
	prompt.ObjectText = object or ""
	prompt.HoldDuration = hold or 0.2
	prompt.MaxActivationDistance = dist or 7
	prompt.RequiresLineOfSight = false
	prompt.Parent = part
	return prompt
end

-- a simple shelf unit along X (frame + 4 shelves + random product blocks)
function Kit.shelf(parent, cf, length, depth, height, palette, rng, emptyChance)
	local m = Kit.model(parent, "Shelf")
	local st = Kit.C.Steel
	Kit.part(m, "Back", Vector3.new(length, height, 0.3), cf * CFrame.new(0, height / 2, -depth / 2 + 0.15), Kit.C.WallDirty, Enum.Material.SmoothPlastic, { variant = "Kostco V17 Pegboard" })
	for _, sx in { -1, 1 } do
		Kit.part(m, "Upright", Vector3.new(0.3, height, depth), cf * CFrame.new(sx * (length / 2 - 0.15), height / 2, 0), st, Enum.Material.SmoothPlastic)
	end
	local levels = 4
	for i = 0, levels - 1 do
		local y = 0.4 + i * (height - 0.8) / levels
		Kit.part(m, "Shelf", Vector3.new(length - 0.6, 0.2, depth), cf * CFrame.new(0, y, 0), st, Enum.Material.SmoothPlastic)
		local x = -length / 2 + 0.6
		while x < length / 2 - 0.8 do
			local w = rng:NextNumber(0.7, 1.4)
			if rng:NextNumber() > (emptyChance or 0.2) then
				local h = rng:NextNumber(0.8, math.min(2.2, (height - 0.8) / levels - 0.4))
				local col = palette[rng:NextInteger(1, #palette)]
				Kit.part(m, "Product", Vector3.new(w * 0.9, h, depth * 0.7), cf * CFrame.new(x + w / 2, y + 0.1 + h / 2, 0.05) * CFrame.Angles(0, rng:NextNumber(-0.06, 0.06), 0), col, Enum.Material.SmoothPlastic, { collide = false, shadow = false, query = false, touch = false })
			end
			x += w
		end
	end
	return m
end

return Kit
