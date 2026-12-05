-- Run manually in Free Roam Studio Edit. Returns the number of templates installed.
local Installer = {}
function Installer.install()
	assert(game.PlaceId == 70651096295101 and game:GetService("RunService"):IsStudio() and not game:GetService("RunService"):IsRunning())
	local modules = game.ServerStorage.FreeRunPropKit.Modules
	local specs = {
		{name="MedicalExamCouch",id=104345570578383,scale=1,boxes={{Vector3.new(-0.0179,1.09,0.1422),Vector3.new(2.76,2.18,4.35),0},{Vector3.new(-0.0179,2.17,1.2022),Vector3.new(3.1,0.38,3.9),0},{Vector3.new(-0.0179,2.88,-1.9278),Vector3.new(3.07,1.22,2.44),0}}},
		{name="MedicalPrivacyScreen",id=118537992974504,scale=1,boxes={{Vector3.new(0,3.1,-0.556),Vector3.new(2.06,5.1,0.16),0},{Vector3.new(-1.98,3.1,-0.196),Vector3.new(2.03,5.1,0.16),20.75},{Vector3.new(1.98,3.1,-0.196),Vector3.new(2.03,5.1,0.16),-20.75}}},
		{name="MedicalVitalsCart",id=109295691609134,scale=1,boxes={{Vector3.new(0,1.34,0),Vector3.new(2.05,2.68,1.43),0},{Vector3.new(0,3.54,0),Vector3.new(1.71,1.55,0.68),0}}},
		{name="MallStorefrontBay",id=124546885491426,scale=1/.28,boxes={}},
		{name="ResearchObservationBay",id=72928465643059,scale=1/.28,boxes={}}
	}
	local staged = {}
	for _, spec in specs do
		local old = modules:FindFirstChild(spec.name)
		if old then
			assert(old:GetAttribute("SourceModelAssetId") == tostring(spec.id), "Unexpected existing asset " .. spec.name)
			continue
		end
		local source = game:GetService("InsertService"):LoadAsset(spec.id)
		local m = Instance.new("Model")
		m.Name = spec.name
		m:SetAttribute("SourceModelAssetId", tostring(spec.id))
		-- Roblox imports the glTF scene facing +Z. Keep local -Z toward the aisle.
		local facing = CFrame.Angles(0,math.pi,0)
		for _, p in source:GetDescendants() do
			if not p:IsA("MeshPart") then continue end
			local cf = p.CFrame
			p.Size *= spec.scale
			p.CFrame = facing * (cf.Rotation + cf.Position * spec.scale)
			p.PivotOffset = CFrame.identity
			local mat = assert(p:FindFirstChildOfClass("SurfaceAppearance"))
			p.Color = Color3.new(1,1,1)
			p.Anchored, p.CanTouch, p.CanQuery, p.CanCollide = true, false, false, false
			local glass = p.Name:find("Glass") or p.Name:find("Glazing")
			p.CastShadow = spec.name ~= "MallStorefrontBay" and not glass
			if glass then mat.AlphaMode = Enum.AlphaMode.Transparency end
			p.Parent = m
		end
		source:Destroy()
		assert(m:FindFirstChildWhichIsA("MeshPart"), "Missing visual mesh")
		for i, box in spec.boxes do
			local proxy = Instance.new("Part")
			proxy.Name = "EquipmentSupport" .. i
			proxy.CFrame = CFrame.new(box[1]) * CFrame.Angles(0,math.rad(box[3]),0)
			proxy.Size, proxy.Transparency = box[2], 1
			proxy.Anchored, proxy.CanCollide, proxy.CanQuery = true,true,true
			proxy.CanTouch, proxy.CastShadow = false,false
			proxy:SetAttribute("CollisionProxy", true)
			proxy.Parent = m
		end
		if spec.name == "ResearchObservationBay" then
			for _, name in {"ResearchRecorder", "ResearchConsole"} do
				local visual = m:FindFirstChild(name)
				assert(visual and visual:IsA("MeshPart"))
				visual.CanCollide, visual.CanQuery = true, true
			end
		end
		m.WorldPivot = CFrame.identity
		table.insert(staged,m)
	end
	for _,m in staged do m.Parent=modules end
	return #staged
end
return Installer
