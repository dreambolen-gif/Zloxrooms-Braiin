-- V18: the staff-only block along the East wing's back wall.
--   Pharmacy | Electronics | STAFF HALLWAY (z -94..-86) in front of: Lockers | Generator | Cold storage | Receiving
-- Run: require(ServerStorage.Level1Tools.BuildStaffBlock:Clone())(workspace.Level1)
local ServerStorage = game:GetService("ServerStorage")
local Kit = require(ServerStorage.Level1Tools.BuildKit:Clone())
local C = Kit.C

return function(root)
	local F = Kit.F
	local H = 12 -- wall height
	local TOP = F + H
	local Z_BACK, Z_HALL, Z_FRONT = -115.6, -94, -86
	local rng = Random.new(1813)
	local old = root:FindFirstChild("StaffBlock")
	if old then old:Destroy() end
	local block = Kit.model(root, "StaffBlock")
	block:SetAttribute("Builder", "Level1Tools.BuildStaffBlock")
	local shell = Kit.model(block, "Shell")
	local function v(x, z) return Vector3.new(x, F, z) end

	-- outer front wall (faces the shop floor), with the openings
	Kit.wall(shell, "FrontWall", v(238, Z_FRONT), v(530, Z_FRONT), H, 1, C.Wall, {
		{ 10, 32, 8.4 },   -- pharmacy counter window
		{ 38, 44, 9 },     -- pharmacy door
		{ 56, 84, 10 },    -- electronics cage front
		{ 94, 100, 9 },    -- STAFF ONLY
	})
	-- end walls and the back liner
	Kit.wall(shell, "WestWall", v(238, Z_BACK), v(238, Z_FRONT), H, 1)
	Kit.wall(shell, "EastWall", v(530, Z_BACK), v(530, Z_FRONT), H, 1, C.Wall, { { 21.6 - 0.1, 28.6, 9 } }) -- the employee exit at the hallway's end
	Kit.wall(shell, "BackWall", v(238, Z_BACK), v(530, Z_BACK), H, 1, C.WallDirty)
	-- dividers
	Kit.wall(shell, "Div_Pharmacy_Electronics", v(288, Z_BACK), v(288, Z_FRONT), H, 1)
	Kit.wall(shell, "Div_Electronics_Staff", v(328, Z_BACK), v(328, Z_FRONT), H, 1)
	Kit.wall(shell, "HallBackWall", v(328, Z_HALL), v(530, Z_HALL), H, 1, C.Wall, {
		{ 14, 20, 9 },     -- lockers
		{ 56, 62, 9 },     -- generator
		{ 102, 108, 9 },   -- cold storage
		{ 110, 122, 7.6 }, -- (cold storage frosted window, filled below)
		{ 150, 162, 10 },  -- receiving (double)
	})
	Kit.wall(shell, "Div_Lockers_Generator", v(370, Z_BACK), v(370, Z_HALL), H, 1)
	Kit.wall(shell, "Div_Generator_Cold", v(412, Z_BACK), v(412, Z_HALL), H, 1)
	Kit.wall(shell, "Div_Cold_Receiving", v(462, Z_BACK), v(462, Z_HALL), H, 1)
	-- frosted window sill + glass (the figure behind frosted glass lives here)
	Kit.box(shell, "ColdWindowSill", Vector3.new(438, F, Z_HALL - 0.5), Vector3.new(450, F + 3.4, Z_HALL + 0.5), C.Wall, Enum.Material.Brick, { variant = "Kostco V13 Painted CMU" })
	Kit.box(shell, "FrostedGlass", Vector3.new(438, F + 3.4, Z_HALL - 0.15), Vector3.new(450, F + 7.6, Z_HALL + 0.15), C.Frost, Enum.Material.Glass, { transparency = 0.35, tags = { "FrostedGlass" }, attrs = { WatcherSpot = true } })
	-- ceilings (lower than the hall outside: the staff block should feel cramped)
	Kit.box(shell, "Ceiling", Vector3.new(238, TOP, Z_BACK), Vector3.new(530, TOP + 0.5, Z_FRONT + 0.5), C.Ceiling, Enum.Material.SmoothPlastic, { variant = "Kostco V15 Perforated Panel" })
	-- floors (thin overlays so each room reads differently)
	local floors = Kit.model(block, "Floors")
	Kit.box(floors, "Floor_Pharmacy", Vector3.new(238.5, F - 0.1, Z_BACK + 0.5), Vector3.new(287.5, F + 0.02, Z_FRONT - 0.5), Color3.fromRGB(226, 224, 216), Enum.Material.Marble, { variant = "Kostco V17 Pale Ceramic" })
	Kit.box(floors, "Floor_Electronics", Vector3.new(288.5, F - 0.1, Z_BACK + 0.5), Vector3.new(327.5, F + 0.02, Z_FRONT - 0.5), Color3.fromRGB(70, 72, 78), Enum.Material.Carpet)
	Kit.box(floors, "Floor_StaffHall", Vector3.new(328.5, F - 0.1, Z_HALL + 0.5), Vector3.new(529.5, F + 0.02, Z_FRONT - 0.5), C.Concrete, Enum.Material.Concrete, { variant = "Kostco V14 Sealed Concrete" })
	Kit.box(floors, "Floor_Lockers", Vector3.new(328.5, F - 0.1, Z_BACK + 0.5), Vector3.new(369.5, F + 0.02, Z_HALL - 0.5), Color3.fromRGB(150, 146, 136), Enum.Material.Concrete, { variant = "Kostco V16 Cast Concrete" })
	Kit.box(floors, "Floor_Generator", Vector3.new(370.5, F - 0.1, Z_BACK + 0.5), Vector3.new(411.5, F + 0.02, Z_HALL - 0.5), Color3.fromRGB(96, 94, 90), Enum.Material.DiamondPlate)
	Kit.box(floors, "Floor_Cold", Vector3.new(412.5, F - 0.1, Z_BACK + 0.5), Vector3.new(461.5, F + 0.02, Z_HALL - 0.5), Color3.fromRGB(200, 210, 214), Enum.Material.Concrete, { variant = "Kostco V16 Wet Passage" })
	Kit.box(floors, "Floor_Receiving", Vector3.new(462.5, F - 0.1, Z_BACK + 0.5), Vector3.new(529.5, F + 0.02, Z_HALL - 0.5), C.Concrete, Enum.Material.Concrete, { variant = "Kostco V15 Damp Concrete" })
	-- trim: a red skirting stripe on the outside, like the rest of the store
	Kit.box(shell, "Skirting", Vector3.new(238, F, Z_FRONT + 0.5), Vector3.new(530, F + 0.9, Z_FRONT + 0.7), C.Trim, Enum.Material.SmoothPlastic, { collide = false })

	------------------------------------------------------------------
	-- Lights (story-aware) and emergency lamps
	------------------------------------------------------------------
	local lights = Kit.model(block, "Lights")
	local function lightRow(x0, x1, z, step, color, range, bright)
		local x = x0
		while x <= x1 do
			Kit.storeLight(lights, Vector3.new(x, TOP - 0.35, z), color, range, bright, true)
			x += step
		end
	end
	lightRow(248, 280, -100, 16, C.LightCold, 26, 1.1)
	lightRow(296, 320, -100, 24, C.LightCold, 24, 0.9)
	lightRow(336, 524, -90, 16, C.LightWarm, 18, 0.8)
	lightRow(340, 360, -105, 20, C.LightWarm, 20, 0.9)
	lightRow(382, 400, -105, 18, Color3.fromRGB(255, 226, 170), 20, 0.9)
	lightRow(424, 452, -105, 14, C.LightCold, 20, 0.8)
	lightRow(474, 518, -105, 22, C.LightWarm, 26, 1.0)
	local emer = Kit.model(block, "EmergencyLights")
	for _, x in { 340, 380, 420, 460, 500, 526 } do
		Kit.emergencyLight(emer, Vector3.new(x, TOP - 1.4, Z_HALL + 0.9), Vector3.new(0, -0.6, 1))
	end
	for _, p in { Vector3.new(262, TOP - 1.4, Z_BACK + 0.9), Vector3.new(308, TOP - 1.4, Z_BACK + 0.9), Vector3.new(349, TOP - 1.4, Z_BACK + 0.9), Vector3.new(391, TOP - 1.4, Z_BACK + 0.9), Vector3.new(437, TOP - 1.4, Z_BACK + 0.9), Vector3.new(506, TOP - 1.4, Z_BACK + 0.9) } do
		Kit.emergencyLight(emer, p, Vector3.new(0, -0.6, 1))
	end

	------------------------------------------------------------------
	-- Signs
	------------------------------------------------------------------
	local signs = Kit.model(block, "Signs")
	local outward = function(x, y) local p = Vector3.new(x, y, Z_FRONT + 0.62) return CFrame.lookAt(p, p + Vector3.new(0, 0, 1)) end
	Kit.sign(signs, "Sign_Pharmacy", Vector3.new(20, 2.4, 0.2), outward(259, F + 10.2), "PHARMACY", C.Pharmacy, Color3.new(1, 1, 1))
	Kit.sign(signs, "Sign_Electronics", Vector3.new(22, 2.4, 0.2), outward(308, F + 11), "ELECTRONICS & UTILITY", C.Electronics, Color3.new(1, 1, 1))
	Kit.sign(signs, "Sign_StaffOnly", Vector3.new(7, 1.3, 0.2), outward(335, F + 9.9), "STAFF ONLY", C.Trim, Color3.new(1, 1, 1))
	Kit.sign(signs, "Sign_RxHours", Vector3.new(4, 1.6, 0.2), outward(279, F + 6.8), "Rx HOURS\nMON-SUN  ALWAYS", Color3.new(1, 1, 1), C.Pharmacy)
	local inHall = function(x, y, z) local p = Vector3.new(x, y, z) return CFrame.lookAt(p, p + Vector3.new(0, 0, 1)) end
	Kit.sign(signs, "Sign_Lockers", Vector3.new(6, 1, 0.2), inHall(345, F + 9.6, Z_HALL + 0.62), "LOCKERS", Color3.fromRGB(236, 236, 228), C.DarkSteel)
	Kit.sign(signs, "Sign_Generator", Vector3.new(6, 1, 0.2), inHall(387, F + 9.6, Z_HALL + 0.62), "GENERATOR\nAUTHORISED ONLY", C.Yellow, Color3.new(0.1, 0.1, 0.1))
	Kit.sign(signs, "Sign_Cold", Vector3.new(6, 1, 0.2), inHall(433, F + 9.6, Z_HALL + 0.62), "COLD STORAGE -18C", C.Frost, Color3.fromRGB(30, 70, 120))
	Kit.sign(signs, "Sign_Receiving", Vector3.new(12, 1.2, 0.2), inHall(484, F + 10.5, Z_HALL + 0.62), "RECEIVING / DOCK 3", Color3.fromRGB(236, 236, 228), C.DarkSteel)
	do
		local p = Vector3.new(529.38, F + 10, -90)
		Kit.sign(signs, "Sign_EmployeeExit", Vector3.new(6.4, 1, 0.2), CFrame.lookAt(p, p + Vector3.new(-1, 0, 0)), "EMPLOYEE EXIT", Color3.fromRGB(30, 140, 60), Color3.new(1, 1, 1))
	end
	do
		local p = Vector3.new(342, F + 6, Z_FRONT - 0.62)
		Kit.sign(signs, "Sign_HallRules", Vector3.new(4, 3, 0.15), CFrame.lookAt(p, p + Vector3.new(0, 0, -1)), "STAFF REMINDERS\n1. smile\n2. do not run\n3. if the lights go out,\nstay where he can see you", Color3.fromRGB(240, 238, 226), Color3.fromRGB(40, 40, 40), nil, Font.fromEnum(Enum.Font.SpecialElite))
	end

	------------------------------------------------------------------
	-- Doors (Level1Director animates anything with L1Door)
	------------------------------------------------------------------
	local doors = Kit.model(block, "Doors")
	local function door(name, center, alongX, width, key, keyName, slideDir, extra)
		local size = if alongX then Vector3.new(width, 9, 0.4) else Vector3.new(0.4, 9, width)
		local p = Kit.part(doors, name, size, CFrame.new(center + Vector3.new(0, 4.5, 0)), C.DarkSteel, Enum.Material.Metal, { tags = { "L1Door" }, attrs = { L1Door = true, SlideOffset = slideDir * (width - 0.4) } })
		if key then
			p:SetAttribute("KeyAttribute", key)
			p:SetAttribute("KeyName", keyName)
		end
		if extra then for k, val in extra do p:SetAttribute(k, val) end end
		local window = Kit.part(doors, name .. "_Window", if alongX then Vector3.new(1.2, 1.6, 0.5) else Vector3.new(0.5, 1.6, 1.2), p.CFrame * CFrame.new(0, 2, 0), Color3.fromRGB(30, 34, 38), Enum.Material.Glass, { collide = false, transparency = 0.3, query = false })
		local weld = Instance.new("WeldConstraint") -- tweened together through the door's own CFrame below
		window.Anchored = true
		window:SetAttribute("FollowDoor", name)
		weld:Destroy()
		Kit.prompt(p, "Open", if keyName then keyName .. " door" else "Door", 0.2, 7)
		return p
	end
	door("Door_Pharmacy", v(279, Z_FRONT), true, 6, nil, nil, Vector3.new(-1, 0, 0))
	door("Door_StaffOnly", v(335, Z_FRONT), true, 6, nil, nil, Vector3.new(1, 0, 0))
	door("Door_Lockers", v(345, Z_HALL), true, 6, nil, nil, Vector3.new(1, 0, 0))
	door("Door_Generator", v(387, Z_HALL), true, 6, "GeneratorKey", "GENERATOR KEY", Vector3.new(1, 0, 0))
	door("Door_Cold", v(433, Z_HALL), true, 6, nil, nil, Vector3.new(-1, 0, 0), { Heavy = true })
	door("Door_EmployeeExit", v(530, -90.55), false, 6.9, "NeverOpens", "MANAGER'S KEY", Vector3.new(0, 0, -1), { BlackoutOnly = true })
	-- receiving: a roller shutter you duck under (Level1Director raises it during the objective)
	Kit.part(doors, "Shutter_Receiving", Vector3.new(12, 6.6, 0.3), CFrame.new(484, F + 10 - 3.3 + 0.1, Z_HALL), C.Steel, Enum.Material.CorrodedMetal, { tags = { "L1Shutter" }, attrs = { Lowered = 3.8, Raised = 10 } })

	------------------------------------------------------------------
	-- Rooms
	------------------------------------------------------------------
	local rooms = Kit.model(block, "Rooms")
	local RX = { Color3.fromRGB(236, 236, 230), Color3.fromRGB(70, 150, 110), Color3.fromRGB(200, 60, 60), Color3.fromRGB(70, 110, 190), Color3.fromRGB(240, 200, 80), Color3.fromRGB(180, 200, 220) }
	local ELEC = { Color3.fromRGB(30, 30, 34), Color3.fromRGB(60, 62, 70), Color3.fromRGB(200, 40, 40), Color3.fromRGB(230, 230, 230), Color3.fromRGB(40, 90, 170) }
	local BOX = { C.Cardboard, Color3.fromRGB(150, 116, 80), Color3.fromRGB(196, 160, 110) }

	-- PHARMACY
	do
		local m = Kit.model(rooms, "Pharmacy")
		m:SetAttribute("Department", "Pharmacy")
		Kit.box(m, "Counter", Vector3.new(248, F, Z_FRONT - 1.6), Vector3.new(270, F + 3.6, Z_FRONT + 1.2), Color3.fromRGB(236, 236, 228), Enum.Material.SmoothPlastic)
		Kit.box(m, "CounterTop", Vector3.new(247.8, F + 3.6, Z_FRONT - 1.8), Vector3.new(270.2, F + 3.85, Z_FRONT + 1.4), C.Pharmacy, Enum.Material.SmoothPlastic)
		-- the roller grille is two thirds down. Somebody was closing up.
		Kit.box(m, "Grille", Vector3.new(248, F + 6.0, Z_FRONT - 0.2), Vector3.new(270, F + 8.4, Z_FRONT + 0.2), C.Steel, Enum.Material.DiamondPlate, { transparency = 0.15 })
		for i = 0, 3 do
			Kit.shelf(m, CFrame.new(244 + i * 11, F, Z_BACK + 1.6), 9.5, 2.4, 8, RX, rng, 0.25)
		end
		for i = 0, 1 do
			Kit.shelf(m, CFrame.new(254 + i * 18, F, -104) * CFrame.Angles(0, math.pi, 0), 12, 2.2, 6.5, RX, rng, 0.35)
			Kit.shelf(m, CFrame.new(254 + i * 18, F, -106.4), 12, 2.2, 6.5, RX, rng, 0.35)
		end
		Kit.box(m, "BackDesk", Vector3.new(276, F, -97), Vector3.new(286, F + 3.2, -93), Color3.fromRGB(120, 92, 66), Enum.Material.Wood)
		Kit.box(m, "Monitor", Vector3.new(281, F + 3.2, -96.6), Vector3.new(283.4, F + 5, -96.4), Color3.fromRGB(20, 26, 22), Enum.Material.Neon, { collide = false, tags = { "GlitchScreen" } })
		Kit.box(m, "PillCounterTray", Vector3.new(277, F + 3.2, -95.2), Vector3.new(279.4, F + 3.4, -94), C.Steel)
		-- anchors for spawned objectives / docs
		Kit.part(m, "Anchor_GeneratorKey", Vector3.new(1, 1, 1), CFrame.new(278.5, F + 3.45, -94.6), Color3.new(), nil, { transparency = 1, collide = false, query = false, touch = false, attrs = { L1Anchor = "GeneratorKey" } })
		Kit.part(m, "Anchor_Fuse", Vector3.new(1, 1, 1), CFrame.new(244, F + 0.6, -100), Color3.new(), nil, { transparency = 1, collide = false, query = false, touch = false, attrs = { L1Anchor = "Fuse", Label = "PHARMACY" } })
		Kit.doc(m, "RxLog", CFrame.new(284, F + 3.25, -94.5) * CFrame.Angles(0, 0.3, 0), "paper", "Prescription log")
	end

	-- ELECTRONICS & UTILITY
	do
		local m = Kit.model(rooms, "Electronics")
		m:SetAttribute("Department", "Electronics")
		-- half-lowered security cage
		Kit.box(m, "CageGrate", Vector3.new(294, F + 6.2, Z_FRONT - 0.2), Vector3.new(322, F + 10, Z_FRONT + 0.2), C.Steel, Enum.Material.DiamondPlate, { transparency = 0.25 })
		-- TV wall: every screen shows the same thing (Level1Client decides what)
		for row = 0, 2 do
			for col = 0, 5 do
				local x = 289.6 + col * 6.2
				local y = F + 2.6 + row * 3.1
				local tv = Kit.part(m, "TV", Vector3.new(5.4, 2.8, 0.4), CFrame.new(x + 2.7, y, Z_BACK + 0.9), Color3.fromRGB(16, 16, 18), Enum.Material.SmoothPlastic)
				local screen = Kit.part(m, "TVScreen", Vector3.new(5, 2.4, 0.05), CFrame.lookAt(Vector3.new(x + 2.7, y, Z_BACK + 1.13), Vector3.new(x + 2.7, y, Z_BACK + 5)), Color3.fromRGB(40, 44, 48), Enum.Material.Neon, { collide = false, query = false, tags = { "TVScreen" }, attrs = { TVIndex = row * 6 + col + 1 } })
				local gui = Instance.new("SurfaceGui")
				gui.Face = Enum.NormalId.Front
				gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
				gui.PixelsPerStud = 30
				gui.LightInfluence = 0
				gui.Brightness = 1.4
				gui.Parent = screen
				local t = Instance.new("TextLabel")
				t.Name = "Text"
				t.Size = UDim2.fromScale(1, 1)
				t.BackgroundColor3 = Color3.fromRGB(14, 30, 60)
				t.TextColor3 = Color3.fromRGB(230, 230, 230)
				t.TextScaled = true
				t.FontFace = Font.new("rbxasset://fonts/families/Inconsolata.json", Enum.FontWeight.Bold)
				t.Text = "KOSTCO TV\nNO SIGNAL"
				t.Parent = gui
				tv:SetAttribute("Screen", true)
			end
		end
		Kit.shelf(m, CFrame.new(300, F, -100) * CFrame.Angles(0, math.pi / 2, 0), 12, 2.2, 6, ELEC, rng, 0.3)
		Kit.shelf(m, CFrame.new(316, F, -100) * CFrame.Angles(0, -math.pi / 2, 0), 12, 2.2, 6, ELEC, rng, 0.3)
		Kit.box(m, "RadioBench", Vector3.new(318, F, -92), Vector3.new(327, F + 3.2, -88), Color3.fromRGB(120, 92, 66), Enum.Material.Wood)
		local radio = Kit.part(m, "Radio", Vector3.new(2, 1.1, 1), CFrame.new(322, F + 3.75, -90), Color3.fromRGB(60, 54, 46), Enum.Material.SmoothPlastic, { attrs = { L1Radio = true } })
		Kit.prompt(radio, "Tune", "Shortwave radio", 0.4, 7)
		local term = Kit.part(m, "Terminal", Vector3.new(2.4, 1.8, 0.3), CFrame.lookAt(Vector3.new(325, F + 4.2, -91), Vector3.new(325, F + 4.2, -80)), Color3.fromRGB(20, 40, 24), Enum.Material.Neon, { attrs = { L1Terminal = "Stock" } })
		Kit.prompt(term, "Use", "Stock terminal", 0.3, 7)
		Kit.part(m, "Anchor_Fuse", Vector3.new(1, 1, 1), CFrame.new(300, F + 0.6, -108), Color3.new(), nil, { transparency = 1, collide = false, query = false, touch = false, attrs = { L1Anchor = "Fuse", Label = "ELECTRONICS" } })
	end

	-- STAFF HALLWAY dressing
	do
		local m = Kit.model(rooms, "StaffHallway")
		m:SetAttribute("Department", "StaffHallway")
		for _, x in { 360, 410, 470 } do
			Kit.box(m, "Pipe", Vector3.new(x - 20, TOP - 1.2, Z_HALL + 1), Vector3.new(x + 20, TOP - 0.7, Z_HALL + 1.5), Color3.fromRGB(120, 80, 60), Enum.Material.CorrodedMetal, { collide = false })
		end
		Kit.box(m, "Noticeboard", Vector3.new(364, F + 4, Z_FRONT - 0.7), Vector3.new(370, F + 8, Z_FRONT - 0.5), Color3.fromRGB(150, 110, 70), Enum.Material.Wood, { collide = false })
		Kit.doc(m, "HallMemo", CFrame.new(367, F + 6, Z_FRONT - 0.75) * CFrame.Angles(math.pi / 2, 0, 0), "paper", "Staff memo")
		Kit.box(m, "MopBucket", Vector3.new(450, F, -89), Vector3.new(452, F + 1.6, -87), C.Yellow, Enum.Material.SmoothPlastic)
		Kit.box(m, "WetFloorSign", Vector3.new(455, F, -90), Vector3.new(456.4, F + 2.6, -89.8), C.Yellow, Enum.Material.SmoothPlastic, { collide = false })
		local clock = Kit.sign(m, "Clock", Vector3.new(2, 2, 0.2), CFrame.lookAt(Vector3.new(400, F + 9.5, Z_FRONT - 0.62), Vector3.new(400, F + 9.5, Z_FRONT - 5)), "3:14", Color3.new(1, 1, 1), Color3.new(0.1, 0.1, 0.1))
		clock:SetAttribute("L1Clock", true)
		-- patrol route for the night staff NPCs
		for i, x in { 334, 380, 430, 480, 524, 480, 430, 380 } do
			Kit.part(m, "PatrolPoint", Vector3.new(1, 1, 1), CFrame.new(x, F + 0.5, -90), Color3.new(), nil, { transparency = 1, collide = false, query = false, touch = false, attrs = { PatrolRoute = "StaffHall", Order = i } })
		end
	end

	-- LOCKERS
	do
		local m = Kit.model(rooms, "Lockers")
		m:SetAttribute("Department", "Lockers")
		local n = 0
		for _, rowZ in { Z_BACK + 1, -100 } do
			for i = 0, 9 do
				n += 1
				local x = 331 + i * 2.6 + (if rowZ == -100 then 6 else 0)
				if rowZ == -100 and i > 6 then break end
				local facing = if rowZ == -100 then -1 else 1
				local cf = CFrame.new(x + 1.3, F + 3.6, rowZ + 0.9 * facing)
				local body = Kit.part(m, "Locker", Vector3.new(2.5, 7.2, 1.8), cf, C.Locker, Enum.Material.Metal, { attrs = { LockerNo = n } })
				local face = Kit.part(m, "LockerDoor", Vector3.new(2.3, 7, 0.1), cf * CFrame.new(0, 0, 0.92 * facing), C.Locker:Lerp(Color3.new(1, 1, 1), 0.08), Enum.Material.Metal, { collide = false })
				Kit.sign(m, "LockerNo", Vector3.new(0.8, 0.4, 0.05), CFrame.lookAt(cf.Position + Vector3.new(0, 2.6, 0.98 * facing), cf.Position + Vector3.new(0, 2.6, 5 * facing)), tostring(n), Color3.new(1, 1, 1), Color3.new(0, 0, 0))
				if n == 7 or n == 13 or n == 4 then
					local pr = Kit.prompt(face, "Open", "Locker " .. n, 0.4, 6)
					pr:SetAttribute("L1Locker", n)
				end
				if n == 13 then
					body:SetAttribute("FalseBack", true) -- Level1Client: crawl through it into the breach
				end
			end
		end
		Kit.box(m, "Bench", Vector3.new(334, F, -106.5), Vector3.new(354, F + 1.6, -105.3), Color3.fromRGB(120, 92, 66), Enum.Material.Wood)
		Kit.part(m, "Anchor_Fuse", Vector3.new(1, 1, 1), CFrame.new(366, F + 0.6, -110), Color3.new(), nil, { transparency = 1, collide = false, query = false, touch = false, attrs = { L1Anchor = "Fuse", Label = "LOCKERS" } })
	end

	-- GENERATOR
	do
		local m = Kit.model(rooms, "Generator")
		m:SetAttribute("Department", "Generator")
		Kit.box(m, "GeneratorBody", Vector3.new(376, F, -114), Vector3.new(398, F + 7, -104), Color3.fromRGB(70, 96, 70), Enum.Material.Metal)
		Kit.box(m, "GeneratorExhaust", Vector3.new(394, F + 7, -113), Vector3.new(397, TOP, -110), Color3.fromRGB(60, 60, 60), Enum.Material.CorrodedMetal)
		Kit.box(m, "HazardStripe", Vector3.new(374, F + 0.03, -102.6), Vector3.new(400, F + 0.06, -101.8), C.Yellow, Enum.Material.SmoothPlastic, { collide = false })
		local panel = Kit.part(m, "FusePanel", Vector3.new(0.6, 4, 5), CFrame.new(410.6, F + 4.6, -100), Color3.fromRGB(110, 114, 110), Enum.Material.Metal, { attrs = { L1FusePanel = true } })
		Kit.prompt(panel, "Insert fuse", "Fuse panel", 0.6, 7)
		for i = 1, 3 do
			Kit.part(m, "FuseSlot", Vector3.new(0.2, 0.9, 0.9), CFrame.new(410.2, F + 4.6, -101.5 + (i - 1) * 1.5), Color3.fromRGB(30, 30, 30), Enum.Material.SmoothPlastic, { collide = false, attrs = { FuseSlot = i } })
		end
		local lever = Kit.part(m, "RestartLever", Vector3.new(0.4, 2.2, 0.4), CFrame.new(410.6, F + 3, -95.5), Color3.fromRGB(200, 40, 40), Enum.Material.SmoothPlastic, { attrs = { L1Restart = true } })
		Kit.prompt(lever, "Pull", "Generator restart", 1.2, 7)
		Kit.sign(m, "Warn", Vector3.new(4, 2.4, 0.15), CFrame.lookAt(Vector3.new(386, F + 9.5, Z_HALL - 0.62), Vector3.new(386, F + 9.5, -110)), "DANGER\nHIGH VOLTAGE\nDO NOT RESTART DURING\nA LISTENING EVENT", C.Yellow, Color3.new(0.1, 0.1, 0.1))
		Kit.doc(m, "GeneratorManual", CFrame.new(404, F + 3.3, -112) * CFrame.Angles(0, -0.4, 0), "paper", "Generator manual")
		Kit.box(m, "Workbench", Vector3.new(400, F, -115), Vector3.new(410, F + 3.2, -111), Color3.fromRGB(120, 92, 66), Enum.Material.Wood)
	end

	-- COLD STORAGE
	do
		local m = Kit.model(rooms, "ColdStorage")
		m:SetAttribute("Department", "ColdStorage")
		for _, z in { -112, -104 } do
			for i = 0, 2 do
				local x = 418 + i * 14
				local rack = Kit.model(m, "FreezerRack")
				for lvl = 0, 3 do
					Kit.box(rack, "Tier", Vector3.new(x, F + 0.5 + lvl * 2.4, z - 1.4), Vector3.new(x + 11, F + 0.7 + lvl * 2.4, z + 1.4), C.Steel, Enum.Material.DiamondPlate)
					if rng:NextNumber() < 0.7 then
						Kit.box(rack, "Crate", Vector3.new(x + 0.5, F + 0.7 + lvl * 2.4, z - 1.2), Vector3.new(x + rng:NextNumber(4, 10), F + 0.7 + lvl * 2.4 + rng:NextNumber(1, 1.9), z + 1.2), C.Frost, Enum.Material.Ice, { collide = false })
					end
				end
				for _, px in { x, x + 11 } do
					Kit.box(rack, "Post", Vector3.new(px - 0.15, F, z - 1.4), Vector3.new(px + 0.15, F + 9.6, z + 1.4), C.Steel, Enum.Material.Metal)
				end
			end
		end
		-- hanging plastic strip curtain inside the door
		for i = 0, 5 do
			Kit.part(m, "StripCurtain", Vector3.new(0.9, 8.4, 0.05), CFrame.new(430.5 + i, F + 4.8, Z_HALL - 1.2), Color3.fromRGB(220, 236, 240), Enum.Material.Glass, { collide = false, transparency = 0.55, query = false, shadow = false })
		end
		Kit.part(m, "ColdFogVolume", Vector3.new(48, 11, 21), CFrame.new(437, F + 5.5, -105), Color3.new(), nil, { transparency = 1, collide = false, query = false, touch = false, attrs = { L1Zone = "ColdStorage" } })
		Kit.part(m, "WatcherSpot", Vector3.new(1, 1, 1), CFrame.new(444, F, -97.5), Color3.new(), nil, { transparency = 1, collide = false, query = false, touch = false, attrs = { L1Watcher = "FrostedGlass" } })
		Kit.part(m, "Anchor_Fuse", Vector3.new(1, 1, 1), CFrame.new(459, F + 0.6, -113), Color3.new(), nil, { transparency = 1, collide = false, query = false, touch = false, attrs = { L1Anchor = "Fuse", Label = "COLD STORAGE" } })
		Kit.doc(m, "FreezerTag", CFrame.new(447, F + 0.75, -103.5) * CFrame.Angles(0, 0.6, 0), "card", "Toe tag?")
	end

	-- RECEIVING
	do
		local m = Kit.model(rooms, "Receiving")
		m:SetAttribute("Department", "Receiving")
		Kit.box(m, "DockDoor", Vector3.new(482, F, Z_BACK + 0.4), Vector3.new(500, F + 11, Z_BACK + 0.9), C.Steel, Enum.Material.CorrodedMetal, { attrs = { L1DockDoor = true } })
		Kit.sign(m, "Dock3", Vector3.new(4, 1.4, 0.15), CFrame.lookAt(Vector3.new(491, F + 11.6, Z_BACK + 1), Vector3.new(491, F + 11.6, -90)), "DOCK 3", C.Yellow, Color3.new(0.1, 0.1, 0.1))
		Kit.box(m, "DockStripe", Vector3.new(480, F + 0.03, Z_BACK + 2), Vector3.new(502, F + 0.06, Z_BACK + 2.8), C.Yellow, Enum.Material.SmoothPlastic, { collide = false })
		for i = 0, 5 do
			local x = 466 + (i % 3) * 7
			local z = -110 + math.floor(i / 3) * 8
			local pal = Kit.model(m, "Pallet")
			Kit.box(pal, "Base", Vector3.new(x, F, z), Vector3.new(x + 4.4, F + 0.6, z + 4.4), Color3.fromRGB(150, 116, 74), Enum.Material.WoodPlanks)
			local h = rng:NextNumber(1.5, 5)
			Kit.box(pal, "Load", Vector3.new(x + 0.2, F + 0.6, z + 0.2), Vector3.new(x + 4.2, F + 0.6 + h, z + 4.2), BOX[rng:NextInteger(1, #BOX)], Enum.Material.Cardboard)
		end
		Kit.box(m, "Forklift", Vector3.new(508, F, -108), Vector3.new(514, F + 4.5, -100), C.Yellow, Enum.Material.SmoothPlastic)
		Kit.box(m, "ForkliftMast", Vector3.new(507.4, F, -107), Vector3.new(508, F + 8, -101), C.DarkSteel, Enum.Material.Metal)
		Kit.doc(m, "DeliveryLog", CFrame.new(520, F + 3.25, -97) * CFrame.Angles(0, 0.2, 0), "paper", "Delivery log")
		Kit.box(m, "Desk", Vector3.new(516, F, -99), Vector3.new(526, F + 3.2, -95), Color3.fromRGB(120, 92, 66), Enum.Material.Wood)
		Kit.part(m, "Anchor_Fuse", Vector3.new(1, 1, 1), CFrame.new(526, F + 0.6, -113), Color3.new(), nil, { transparency = 1, collide = false, query = false, touch = false, attrs = { L1Anchor = "Fuse", Label = "RECEIVING" } })
	end

	return block
end
