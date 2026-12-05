-- V17 tailored suit layer for MustacheSheepp0 (Phase I/II). Parts are CostumeStyle="Suit" with a CostumeWeld,
-- so MustacheCostume.setStage/morph show them in Phases I-II and burn them away in Phase III.
-- Re-run: require(this)(workspace.MustacheSheepp0, params) in the command bar. Destroys and rebuilds V17Suit parts only.
return function(m, P)
	P = P or {}
	local folder = m.KostcoCostume
	for _, p in folder:GetChildren() do if p:GetAttribute("V17Suit") then p:Destroy() end end
	local JACKET = P.jacket or Color3.fromRGB(28, 28, 32)
	local TROUS = P.trousers or Color3.fromRGB(23, 23, 27)
	local SHIRT = Color3.fromRGB(12, 12, 14)
	local LAPEL = P.lapel or Color3.fromRGB(46, 46, 52)
	local TIE = Color3.fromRGB(8, 8, 10)
	local GLOVE = Color3.fromRGB(15, 15, 17)
	local NECK = Color3.fromRGB(18, 18, 20)
	local count = 0
	local function add(limbName, name, shape, size, localCF, color, mat, style)
		local limb = m[limbName]
		local p = Instance.new(shape == "Wedge" and "WedgePart" or "Part")
		if shape ~= "Wedge" then p.Shape = Enum.PartType[shape] end
		p.Name = name; p.Size = size; p.Color = color; p.Material = mat or Enum.Material.Fabric
		p.CanCollide = false; p.CanQuery = false; p.CanTouch = false; p.Massless = true; p.Anchored = false
		p.TopSurface = Enum.SurfaceType.Smooth; p.BottomSurface = Enum.SurfaceType.Smooth
		p.CFrame = limb.CFrame * localCF
		p:SetAttribute("CostumeStyle", style or "Suit"); p:SetAttribute("V17Suit", true)
		local w = Instance.new("Weld"); w.Name = "CostumeWeld"; w.Part0 = limb; w.Part1 = p; w.C0 = localCF; w.Parent = p
		p.Parent = folder
		count += 1
		return p
	end
	local function seg(limbName, name, a, b, diam, extA, extB, color, mat, noCaps)
		local dir = (b - a).Unit
		a = a - dir * extA; b = b + dir * extB
		local mid = (a + b) / 2
		add(limbName, name, "Cylinder", Vector3.new((b - a).Magnitude, diam, diam), CFrame.lookAt(mid, mid + dir) * CFrame.Angles(0, math.rad(90), 0), color, mat)
		if not noCaps then
			add(limbName, name .. " cap", "Ball", Vector3.one * diam, CFrame.new(a), color, mat)
			add(limbName, name .. " cap", "Ball", Vector3.one * diam, CFrame.new(b), color, mat)
		end
	end
	local function slab(limbName, name, w, h, d, pos, color, mat)
		local core = math.max(w - d, 0.05)
		add(limbName, name, "Block", Vector3.new(core, h, d), CFrame.new(pos), color, mat)
		for _, s in { -1, 1 } do
			add(limbName, name .. " side", "Cylinder", Vector3.new(h, d, d), CFrame.new(pos + Vector3.new(s * core / 2, 0, 0)) * CFrame.Angles(0, 0, math.rad(90)), color, mat)
		end
	end
	local function att(limb, n) return m[limb][n].Position end

	-- torso: V-taper from squared shoulders to a suppressed waist
	slab("UpperTorso", "V17 Jacket shoulders", 2.02, 0.32, 1.08, Vector3.new(0, 0.9, 0.08), JACKET)
	slab("UpperTorso", "V17 Jacket chest", 1.96, 0.95, 1.30, Vector3.new(0, 0.38, 0.02), JACKET)
	slab("UpperTorso", "V17 Jacket waist", 1.56, 1.35, 1.18, Vector3.new(0, -0.72, 0.04), JACKET)
	local ls, rs = att("UpperTorso", "LeftShoulderRigAttachment"), att("UpperTorso", "RightShoulderRigAttachment")
	seg("UpperTorso", "V17 Shoulder roll", ls + Vector3.new(-0.1, 0.33, -0.1), rs + Vector3.new(0.1, 0.33, -0.1), 0.56, 0, 0, JACKET)
	local nk = att("UpperTorso", "NeckRigAttachment")
	seg("UpperTorso", "V17 Neck", Vector3.new(0, 1.05, 0.12), nk + Vector3.new(0, 0.1, 0), 0.42, 0, 0, NECK, Enum.Material.SmoothPlastic)
	add("UpperTorso", "V17 Shirt collar", "Cylinder", Vector3.new(0.16, 0.48, 0.48), CFrame.new(0, 1.2, 0.1) * CFrame.Angles(0, 0, math.rad(90)), SHIRT, Enum.Material.SmoothPlastic)
	add("UpperTorso", "V17 Jacket collar", "Cylinder", Vector3.new(0.14, 0.6, 0.6), CFrame.new(0, 1.1, 0.16) * CFrame.Angles(0, 0, math.rad(90)), JACKET)

	local zf = -0.655
	add("UpperTorso", "V17 Shirt front", "Block", Vector3.new(0.44, 1.0, 0.02), CFrame.new(0, 0.7, zf - 0.005), SHIRT, Enum.Material.SmoothPlastic)
	for _, s in { -1, 1 } do
		local top = Vector3.new(s * 0.34, 1.08, zf - 0.02); local bot = Vector3.new(s * 0.04, 0.12, zf - 0.02)
		local mid = (top + bot) / 2
		local ang = math.atan2(top.X - bot.X, top.Y - bot.Y)
		add("UpperTorso", "V17 Lapel", "Block", Vector3.new(0.25, (top - bot).Magnitude, 0.025), CFrame.new(mid) * CFrame.Angles(0, 0, -ang), LAPEL)
		add("UpperTorso", "V17 Lapel peak", "Block", Vector3.new(0.2, 0.1, 0.025), CFrame.new(s * 0.48, 0.92, zf - 0.025) * CFrame.Angles(0, 0, math.rad(-s * 25)), LAPEL)
		add("UpperTorso", "V17 Flap pocket", "Block", Vector3.new(0.4, 0.09, 0.03), CFrame.new(s * 0.44, -0.78, zf + 0.02), LAPEL)
		add("UpperTorso", "V17 Side seam", "Block", Vector3.new(0.02, 1.2, 0.02), CFrame.new(s * 0.78, -0.7, 0.04), LAPEL)
	end
	add("UpperTorso", "V17 Tie knot", "Block", Vector3.new(0.13, 0.13, 0.05), CFrame.new(0, 1.04, zf - 0.035), TIE, Enum.Material.SmoothPlastic)
	add("UpperTorso", "V17 Tie", "Block", Vector3.new(0.13, 0.95, 0.03), CFrame.new(0, 0.58, zf - 0.03), TIE, Enum.Material.SmoothPlastic)
	for _, y in { -0.05, -0.45 } do
		add("UpperTorso", "V17 Button", "Cylinder", Vector3.new(0.03, 0.07, 0.07), CFrame.new(0, y, -0.62) * CFrame.Angles(0, math.rad(90), 0), LAPEL, Enum.Material.SmoothPlastic)
	end
	add("UpperTorso", "V17 Breast pocket", "Block", Vector3.new(0.3, 0.05, 0.025), CFrame.new(-0.5, 0.42, zf - 0.02), LAPEL)

	slab("LowerTorso", "V17 Jacket skirt", 1.62, 0.9, 1.2, Vector3.new(0, -0.15, -0.03), JACKET)
	slab("LowerTorso", "V17 Trouser seat", 1.42, 0.6, 1.0, Vector3.new(0, -0.4, -0.05), TROUS)

	for _, S in { "Left", "Right" } do
		local hs = S == "Left" and -1 or 1
		seg(S .. "UpperArm", "V17 Sleeve upper", att(S .. "UpperArm", S .. "ShoulderRigAttachment"), att(S .. "UpperArm", S .. "ElbowRigAttachment"), 0.56, -0.02, 0.0, JACKET)
		seg(S .. "LowerArm", "V17 Sleeve lower", att(S .. "LowerArm", S .. "ElbowRigAttachment"), att(S .. "LowerArm", S .. "WristRigAttachment"), 0.48, 0.0, -0.1, JACKET)
		seg(S .. "UpperLeg", "V17 Trouser thigh", att(S .. "UpperLeg", S .. "HipRigAttachment"), att(S .. "UpperLeg", S .. "KneeRigAttachment"), 0.62, 0.0, 0.0, TROUS)
		seg(S .. "LowerLeg", "V17 Trouser leg", att(S .. "LowerLeg", S .. "KneeRigAttachment"), att(S .. "LowerLeg", S .. "AnkleRigAttachment"), 0.52, 0.0, -0.12, TROUS)
		add(S .. "Hand", "V17 Glove palm", "Block", Vector3.new(0.18, 0.44, 0.38), CFrame.new(0, 0.12, 0), GLOVE, Enum.Material.SmoothPlastic)
		for i, z in { -0.14, -0.047, 0.047, 0.14 } do
			local L = ({ 0.4, 0.48, 0.46, 0.36 })[i]
			local top = Vector3.new(0, -0.08, z)
			local tip = top + Vector3.new(hs * 0.07, -L, 0)
			add(S .. "Hand", "V17 Glove finger", "Cylinder", Vector3.new(L, 0.09, 0.09), CFrame.lookAt((top + tip) / 2, tip) * CFrame.Angles(0, math.rad(90), 0), GLOVE, Enum.Material.SmoothPlastic)
		end
		local tb = Vector3.new(hs * 0.07, 0.06, -0.18); local tt = tb + Vector3.new(hs * 0.1, -0.28, -0.1)
		add(S .. "Hand", "V17 Glove thumb", "Cylinder", Vector3.new((tt - tb).Magnitude, 0.1, 0.1), CFrame.lookAt((tb + tt) / 2, tt) * CFrame.Angles(0, math.rad(90), 0), GLOVE, Enum.Material.SmoothPlastic)
		local w = att(S .. "LowerArm", S .. "WristRigAttachment")
		add(S .. "LowerArm", "V17 Shirt cuff", "Cylinder", Vector3.new(0.06, 0.44, 0.44), CFrame.new(w + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, 0, math.rad(90)), SHIRT, Enum.Material.SmoothPlastic)
	end
	-- PHASE II damage (CostumeStyle "Agitated": hidden in Phase I, shown in Phase II, burned away in Phase III)
	local RIP = Color3.fromRGB(46, 10, 12)
	local rng = Random.new(1702)
	for i = 0, 13 do
		local a = (i / 14) * math.pi * 2 + rng:NextNumber(-0.12, 0.12)
		local rx, rz = 0.84, 0.6
		local x, z = math.sin(a) * rx, -math.cos(a) * rz - 0.03
		local len = rng:NextNumber(0.22, 0.62)
		local cf = CFrame.new(x, -0.6 - len / 2, z) * CFrame.Angles(0, -a, 0) * CFrame.Angles(rng:NextNumber(-0.25, 0.25), 0, rng:NextNumber(-0.2, 0.2))
		add("LowerTorso", "V17 Torn jacket strip", "Wedge", Vector3.new(0.04, len, rng:NextNumber(0.12, 0.24)), cf * CFrame.Angles(math.pi, 0, 0), JACKET, Enum.Material.Fabric, "Agitated")
	end
	for _, S in { "Left", "Right" } do
		local w = att(S .. "LowerArm", S .. "WristRigAttachment")
		for i = 0, 5 do
			local a = i / 6 * math.pi * 2
			local len = rng:NextNumber(0.15, 0.32)
			add(S .. "LowerArm", "V17 Frayed cuff strip", "Wedge", Vector3.new(0.03, len, 0.1),
				CFrame.new(w + Vector3.new(math.sin(a) * 0.24, 0.05 - len / 2, math.cos(a) * 0.24)) * CFrame.Angles(0, a, 0) * CFrame.Angles(math.pi, 0, 0), JACKET, Enum.Material.Fabric, "Agitated")
		end
	end
	-- ripped left shoulder and a split down the right lapel, showing the dark red lining
	add("UpperTorso", "V17 Shoulder rip", "Block", Vector3.new(0.5, 0.18, 0.03), CFrame.new(-0.62, 0.82, -0.6) * CFrame.Angles(0, 0, math.rad(-18)), RIP, Enum.Material.Fabric, "Agitated")
	add("UpperTorso", "V17 Lapel split", "Block", Vector3.new(0.06, 0.55, 0.03), CFrame.new(0.3, 0.2, -0.685) * CFrame.Angles(0, 0, math.rad(12)), RIP, Enum.Material.Fabric, "Agitated")
	add("UpperTorso", "V17 Loose tie", "Block", Vector3.new(0.13, 0.5, 0.03), CFrame.new(0.1, 0.25, -0.69) * CFrame.Angles(0, 0, math.rad(16)), TIE, Enum.Material.SmoothPlastic, "Agitated")
	return count
end
