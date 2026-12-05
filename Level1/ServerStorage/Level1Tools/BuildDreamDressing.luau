-- V18.2: set dressing and small discoveries for the dream spaces, kept apart from the shells so either
-- can be rebuilt on its own. Each dimension gets a "Dressing" model (replaced on every run).
-- Run after BuildPoolrooms / BuildDreamsV2:
--   require(ServerStorage.Level1Tools.BuildDreamDressing:Clone())(workspace.Level1.Dimensions)
local ServerStorage = game:GetService("ServerStorage")
local Kit = require(ServerStorage.Level1Tools.BuildKit:Clone())

local CHROME = Color3.fromRGB(196, 200, 204)
local WHITE = Color3.fromRGB(240, 240, 236)
local HAND = Font.new("rbxasset://fonts/families/PermanentMarker.json")

local function dressing(dim)
	local old = dim:FindFirstChild("Dressing")
	if old then
		old:Destroy()
	end
	return Kit.model(dim, "Dressing")
end

local function rareFind(parent, id, cf, size, color, objectText)
	local p = Kit.part(parent, "RareFind_" .. id, size, cf, color, Enum.Material.SmoothPlastic, { collide = false, attrs = { L1RareFind = id } })
	local pr = Kit.prompt(p, "Pick up", objectText, 0.3, 8)
	pr:SetAttribute("MarketAction", "RareFind")
	pr:SetAttribute("FindId", id)
	return p
end

-- text written straight onto a surface (pos is on the face, `facing` is the way the text looks)
local function scrawl(parent, text, pos, facing, w, h, color, font)
	local p = Kit.part(parent, "Scrawl", Vector3.new(w, h, 0.05), CFrame.lookAt(pos, pos + facing), Color3.new(), nil, { transparency = 1, collide = false, query = false, touch = false })
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 1
	gui.Parent = p
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.TextScaled = true
	t.TextWrapped = true
	t.Text = text
	t.TextColor3 = color or Color3.fromRGB(60, 30, 20)
	t.TextTransparency = 0.1
	t.FontFace = font or HAND
	t.Parent = gui
	return p
end

-- a wire shopping cart (basket, handle, wheels), pivoted at its base
local function cart(parent, cf)
	local m = Kit.model(parent, "KostcoCart")
	local o = { collide = false }
	local function panel(size, off)
		local p = Kit.part(m, "Mesh", size, cf * off, CHROME, Enum.Material.DiamondPlate, o)
		p.Transparency = 0.35
		p.Reflectance = 0.2
	end
	panel(Vector3.new(2.6, 0.1, 4.2), CFrame.new(0, 1.6, 0))
	panel(Vector3.new(0.1, 1.8, 4.2), CFrame.new(-1.3, 2.5, 0))
	panel(Vector3.new(0.1, 1.8, 4.2), CFrame.new(1.3, 2.5, 0))
	panel(Vector3.new(2.6, 1.8, 0.1), CFrame.new(0, 2.5, -2.1))
	panel(Vector3.new(2.6, 1.8, 0.1), CFrame.new(0, 2.5, 2.1))
	local h = Kit.part(m, "Handle", Vector3.new(2.8, 0.18, 0.18), cf * CFrame.new(0, 3.6, 2.5) * CFrame.Angles(0, 0, 0), Color3.fromRGB(200, 30, 30), Enum.Material.SmoothPlastic, { collide = false, shape = Enum.PartType.Cylinder })
	for _, x in { -1.1, 1.1 } do
		for _, z in { -1.8, 1.8 } do
			Kit.part(m, "Wheel", Vector3.new(0.25, 0.55, 0.55), cf * CFrame.new(x, 0.28, z), Color3.fromRGB(30, 30, 30), Enum.Material.Rubber, { collide = false, shape = Enum.PartType.Cylinder })
		end
		Kit.part(m, "Leg", Vector3.new(0.12, 1.4, 0.12), cf * CFrame.new(x, 0.9, -1.8), CHROME, Enum.Material.Metal, o)
		Kit.part(m, "Leg", Vector3.new(0.12, 1.4, 0.12), cf * CFrame.new(x, 0.9, 1.8), CHROME, Enum.Material.Metal, o)
	end
	m.WorldPivot = cf
	return m
end

----------------------------------------------------------------------
local function poolrooms(dim)
	local d = dressing(dim)
	local O = Vector3.new(3000, Kit.F, 400)
	local function V(x, y, z) return O + Vector3.new(x, y, z) end
	-- a Kostco cart, half sunk in the lane, tipped on its side
	cart(d, CFrame.new(V(3, -3.9, 14)) * CFrame.Angles(0, math.rad(25), math.rad(-28)))
	-- the lifeguard's chair, empty
	local chair = Kit.model(d, "LifeguardChair")
	local base = V(18, 0, -34)
	for _, x in { -1.4, 1.4 } do
		for _, z in { -1.2, 1.2 } do
			Kit.part(chair, "Leg", Vector3.new(0.35, 7, 0.35), CFrame.new(base + Vector3.new(x, 3.5, z)) * CFrame.Angles(math.rad(z * 3), 0, math.rad(-x * 3)), WHITE, Enum.Material.SmoothPlastic)
		end
	end
	for y = 1.4, 5.6, 1.4 do
		Kit.part(chair, "Rung", Vector3.new(3, 0.2, 0.25), CFrame.new(base + Vector3.new(0, y, 1.3)), WHITE, Enum.Material.SmoothPlastic)
	end
	Kit.part(chair, "Seat", Vector3.new(3.4, 0.3, 2.8), CFrame.new(base + Vector3.new(0, 7.1, 0)), WHITE, Enum.Material.SmoothPlastic)
	Kit.part(chair, "Back", Vector3.new(3.4, 2.4, 0.25), CFrame.new(base + Vector3.new(0, 8.4, -1.3)) * CFrame.Angles(math.rad(-10), 0, 0), WHITE, Enum.Material.SmoothPlastic)
	Kit.part(chair, "Float", Vector3.new(0.5, 2.2, 2.2), CFrame.new(base + Vector3.new(1.8, 5.2, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(220, 50, 40), Enum.Material.SmoothPlastic, { shape = Enum.PartType.Cylinder })
	-- a bench with folded towels, and the wet floor sign nobody reads
	Kit.box(d, "Bench", V(-24, 0, -92), V(-16, 1.6, -89.6), Color3.fromRGB(176, 140, 100), Enum.Material.Wood)
	for i, c in { Color3.fromRGB(250, 250, 246), Color3.fromRGB(120, 196, 200), Color3.fromRGB(250, 250, 246) } do
		Kit.box(d, "Towel", V(-23 + i * 1.8, 1.6, -91.6), V(-21.6 + i * 1.8, 1.6 + 0.35 * i * 0.5 + 0.3, -90), c, Enum.Material.Fabric, { collide = false })
	end
	local signPos = V(-6, 0, -86)
	for _, s in { -1, 1 } do
		-- each leaf of the A-frame leans in at the top; its Front face points out and stays upright
		local pos = signPos + Vector3.new(0, 1.25, s * 0.35)
		local out = Vector3.new(0, math.sin(math.rad(12)), s * math.cos(math.rad(12)))
		local leaf = Kit.part(d, "WetFloorSign", Vector3.new(1.6, 2.6, 0.08), CFrame.lookAt(pos, pos + out, Vector3.yAxis), Color3.fromRGB(240, 200, 30), Enum.Material.SmoothPlastic, { collide = false })
		local g = Instance.new("SurfaceGui")
		g.Face = Enum.NormalId.Front
		g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		g.PixelsPerStud = 50
		g.Parent = leaf
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 0.4)
		t.Position = UDim2.fromScale(0, 0.3)
		t.BackgroundTransparency = 1
		t.TextScaled = true
		t.Text = "CAUTION\nWET FLOOR"
		t.TextColor3 = Color3.fromRGB(20, 20, 20)
		t.FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
		t.Parent = g
	end
end

----------------------------------------------------------------------
local function gridHall(dim)
	local d = dressing(dim)
	local O = Vector3.new(3000, Kit.F, 800)
	local function cell(side, k, j) -- centre of a coffer's floor
		return O + Vector3.new(side * 14.5, 8 * j + 0.8, -110 + 8 * k + 4)
	end
	local function facingHall(side)
		return CFrame.Angles(0, if side < 0 then -math.pi / 2 else math.pi / 2, 0)
	end
	-- things kept in the coffers, as if someone tried to live in them
	cart(d, CFrame.new(cell(-1, 5, 0)) * facingHall(-1))
	do
		local p = cell(1, 9, 0)
		Kit.part(d, "ChairSeat", Vector3.new(2, 0.25, 2), CFrame.new(p + Vector3.new(0, 1.8, 0)), Color3.fromRGB(200, 60, 40), Enum.Material.SmoothPlastic)
		Kit.part(d, "ChairBack", Vector3.new(0.25, 2.2, 2), CFrame.new(p + Vector3.new(0.9, 3, 0)), Color3.fromRGB(200, 60, 40), Enum.Material.SmoothPlastic)
		for _, x in { -0.8, 0.8 } do
			for _, z in { -0.8, 0.8 } do
				Kit.part(d, "ChairLeg", Vector3.new(0.15, 1.8, 0.15), CFrame.new(p + Vector3.new(x, 0.9, z)), Color3.fromRGB(40, 40, 44), Enum.Material.Metal)
			end
		end
	end
	for i = 0, 2 do
		local p = cell(-1, 14, 0)
		Kit.box(d, "Box", p + Vector3.new(-1.2, i * 1.6, -1.6 + (i % 2) * 0.4), p + Vector3.new(1.2, i * 1.6 + 1.6, 0.8 + (i % 2) * 0.4), Color3.fromRGB(176, 136, 92), Enum.Material.Cardboard)
	end
	do
		-- a vending machine, still lit, in a coffer on the floor
		local p = cell(1, 18, 0)
		Kit.box(d, "VendingBody", p + Vector3.new(-0.6, 0, -1.6), p + Vector3.new(1.6, 5.6, 1.6), Color3.fromRGB(150, 24, 30), Enum.Material.SmoothPlastic)
		local front = Kit.box(d, "VendingFront", p + Vector3.new(-0.7, 1.2, -1.3), p + Vector3.new(-0.6, 5.2, 1.3), Color3.fromRGB(255, 236, 200), Enum.Material.Neon, { collide = false })
		local l = Instance.new("PointLight")
		l.Range = 10
		l.Brightness = 1.2
		l.Color = Color3.fromRGB(255, 220, 180)
		l.Parent = front
	end
	-- two lamps, high up, as if someone lives there
	for _, c in { { -1, 20, 4 }, { 1, 11, 7 } } do
		local p = cell(c[1], c[2], c[3])
		Kit.box(d, "Table", p + Vector3.new(-1, 0, -1), p + Vector3.new(1, 1.8, 1), Color3.fromRGB(120, 92, 66), Enum.Material.Wood)
		local shade = Kit.part(d, "LampShade", Vector3.new(0.9, 0.7, 0.9), CFrame.new(p + Vector3.new(0, 2.6, 0)), Color3.fromRGB(255, 220, 160), Enum.Material.Neon, { collide = false })
		local l = Instance.new("PointLight")
		l.Range = 12
		l.Brightness = 1.4
		l.Color = Color3.fromRGB(255, 196, 130)
		l.Shadows = true
		l.Parent = shade
		Kit.part(d, "LampStem", Vector3.new(0.12, 0.6, 0.12), CFrame.new(p + Vector3.new(0, 2.05, 0)), Color3.fromRGB(40, 40, 40), Enum.Material.Metal, { collide = false })
	end
end

----------------------------------------------------------------------
local function level4(dim)
	local d = dressing(dim)
	local O = Vector3.new(3000, Kit.F, 1200)
	local W, L = 50, 36
	local function V(x, y, z) return O + Vector3.new(x, y, z) end
	-- the whiteboard: the Waiting Room keeps its notes here
	Kit.box(d, "WhiteboardFrame", V(-27.3, 3.1, -L + 0.05), V(-12.7, 7.4, -L + 0.3), Color3.fromRGB(160, 162, 166), Enum.Material.Metal)
	local board = Kit.box(d, "Whiteboard", V(-27, 3.3, -L + 0.3), V(-13, 7.2, -L + 0.36), WHITE, Enum.Material.SmoothPlastic)
	board.Reflectance = 0.08
	scrawl(d, "L-1 \"KOSTCO\" - CATALOGUED\nmembers retained: 39 (40?)\nHOST stable. outages rising.\nDO NOT FEED THE MACHINE\n\nnext: L-2 via pipes", V(-20, 5.25, -L + 0.4), Vector3.new(0, 0, 1), 13.4, 3.6, Color3.fromRGB(30, 60, 150))
	-- paper everywhere, as if a desk was emptied in a hurry
	local rng = Random.new(77)
	for i = 1, 22 do
		local x, z = rng:NextNumber(-44, 44), rng:NextNumber(-30, 30)
		Kit.part(d, "Paper", Vector3.new(0.9, 0.02, 1.2), CFrame.new(V(x, 0.02, z)) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0), WHITE, Enum.Material.SmoothPlastic, { collide = false, query = false, touch = false, shadow = false })
	end
	-- a printer that is still printing something
	Kit.box(d, "PrinterStand", V(28, 0, 18), V(31, 2.6, 21), Color3.fromRGB(70, 72, 76), Enum.Material.SmoothPlastic)
	Kit.box(d, "Printer", V(28.2, 2.6, 18.2), V(30.8, 3.8, 20.8), Color3.fromRGB(220, 220, 214), Enum.Material.SmoothPlastic)
	Kit.box(d, "PrinterLight", V(30.5, 3.5, 18.3), V(30.7, 3.65, 18.5), Color3.fromRGB(80, 255, 120), Enum.Material.Neon, { collide = false, attrs = { Blink = true } })
	Kit.part(d, "PrintOut", Vector3.new(1.2, 0.02, 1.6), CFrame.new(V(29.5, 3.82, 17.6)) * CFrame.Angles(math.rad(-20), 0, 0), WHITE, Enum.Material.SmoothPlastic, { collide = false })
	-- the ticket
	rareFind(d, "WaitingTicket", CFrame.new(V(-0.4, 0.05, -L + 3.6)) * CFrame.Angles(0, 0.4, 0), Vector3.new(0.5, 0.03, 0.9), Color3.fromRGB(250, 236, 200), "A ticket")
end

----------------------------------------------------------------------
local function fakeLevel0(dim)
	local d = dressing(dim)
	local O = Vector3.new(3000, Kit.F, 0)
	local S, H = 132, 9
	local function V(x, y, z) return O + Vector3.new(x, y, z) end
	-- marker on the outer walls: someone left directions
	scrawl(d, "KOSTCO EXIT\nNORTH-EAST\nFOLLOW THE HUM  ->", V(-60, 5, -S / 2 + 0.55), Vector3.new(0, 0, 1), 7, 3.2, Color3.fromRGB(70, 34, 20))
	scrawl(d, "<- not this way", V(-S / 2 + 0.55, 4.5, -40), Vector3.new(1, 0, 0), 6, 1.6, Color3.fromRGB(70, 34, 20))
	scrawl(d, "K WAS HERE\nIIII IIII IIII", V(S / 2 - 0.55, 5, 20), Vector3.new(-1, 0, 0), 5, 2.4, Color3.fromRGB(70, 34, 20))
	scrawl(d, "almost.", V(40, 4.5, S / 2 - 0.55), Vector3.new(0, 0, -1), 4, 1.4, Color3.fromRGB(70, 34, 20))
	-- missing ceiling tiles, dark above, wires hanging out
	local rng = Random.new(13)
	for i = 1, 7 do
		local x = rng:NextInteger(-14, 14) * 4 + 2
		local z = rng:NextInteger(-14, 14) * 4 + 2
		Kit.part(d, "MissingTile", Vector3.new(3.8, 0.06, 3.8), CFrame.new(V(x, H - 0.09, z)), Color3.fromRGB(8, 7, 6), Enum.Material.SmoothPlastic, { collide = false, query = false, shadow = false })
		for w = 1, 2 do
			local len = rng:NextNumber(1, 2.6)
			Kit.part(d, "Wire", Vector3.new(0.08, len, 0.08), CFrame.new(V(x + rng:NextNumber(-1, 1), H - len / 2, z + rng:NextNumber(-1, 1))) * CFrame.Angles(rng:NextNumber(-0.2, 0.2), 0, rng:NextNumber(-0.2, 0.2)), Color3.fromRGB(30, 30, 30), Enum.Material.SmoothPlastic, { collide = false, query = false })
		end
		local clearParams = OverlapParams.new()
		clearParams.FilterType = Enum.RaycastFilterType.Include
		clearParams.FilterDescendantsInstances = { dim:FindFirstChild("Maze"), dim:FindFirstChild("Shell") }
		local tileCF = CFrame.new(V(x + 1, 0.15, z + 1.4))
		local blocked = #workspace:GetPartBoundsInBox(tileCF + Vector3.new(0, 1, 0), Vector3.new(4.6, 1.2, 4.6), clearParams) > 0
		if i % 2 == 0 and not blocked then
			Kit.part(d, "FallenTile", Vector3.new(3.8, 0.2, 3.8), CFrame.new(V(x + 1, 0.15, z + 1.4)) * CFrame.Angles(0, rng:NextNumber(0, 1.5), math.rad(8)), Color3.fromRGB(214, 206, 170), Enum.Material.Plaster, { collide = false })
		end
	end
	-- a water stain spreading on the ceiling
	Kit.part(d, "CeilingStain", Vector3.new(7, 0.04, 5), CFrame.new(V(-14, H - 0.07, 10)), Color3.fromRGB(150, 128, 70), Enum.Material.Plaster, { collide = false, query = false, shadow = false })
	rareFind(d, "Level0Receipt", CFrame.new(V(26, 0.03, -22)) * CFrame.Angles(0, 1.1, 0), Vector3.new(0.6, 0.02, 1.3), Color3.fromRGB(244, 240, 228), "A receipt")
end

return function(folder)
	local map = { Dim_Poolrooms = poolrooms, Dim_GridHall = gridHall, Dim_Level4 = level4, Dim_FakeLevel0 = fakeLevel0 }
	for name, fn in map do
		local dim = folder:FindFirstChild(name)
		if dim then
			fn(dim)
			task.wait()
		end
	end
	return folder
end
