-- ServiceRooms: the ordinary rooms of Level 0, behind ordinary doors.
--
-- Real shared geometry in the annex (see Anomalies), reached through a door on a Level 0 wall.
-- Most of the floor stays empty yellow corridor; these are the places where somebody used to work:
--   Telephone Exchange  working extensions with real clues; one phone won't stay where it was
--   Copy Room           a copier that prints one useful or unsettling page per visit
--   Security Office     camera feeds of the doors that matter (Level0Surveillance on the client)
--   Locker Bay          real hiding lockers and a little water
--   Records             filing rows and documents for the journal
--   Break Room          the chairs rearrange themselves during blackouts
--   Conference Room     an agenda and a clock that don't stay the same
--   Null Hall           the hum fades as you walk in
--   Waiting Area        a long sightline; sometimes someone stands at the end of it
--   Room 214            two offices, almost identical
--   Listening Room      an empty office where the music stops when you walk in
--   PA Closet           a working announcement desk
-- Shared facts (code, exit, objectives) are never changed here. Anything a room says about them
-- comes straight from the live values, so it can't lie.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")

local Kit = require(script.Parent.PropKit)
local Placement = require(script.Parent.Placement)
local level0 = ReplicatedStorage:WaitForChild("Level0")
local Lore = require(level0:WaitForChild("Lore"))
local remotes = level0:WaitForChild("Remotes")
local events = ServerStorage:WaitForChild("Level0Events")

local A, part = Kit.A, Kit.part
local V, CF, rgb = Vector3.new, CFrame.new, Color3.fromRGB
local PLASTIC, METAL, WOOD, FABRIC, NEON, GLASS = Enum.Material.SmoothPlastic, Enum.Material.Metal, Enum.Material.Wood, Enum.Material.Fabric, Enum.Material.Neon, Enum.Material.Glass
local TYPE = Font.fromEnum(Enum.Font.SpecialElite)
local MONO = Font.fromEnum(Enum.Font.Code)
local HAND = Font.fromEnum(Enum.Font.IndieFlower)
local STENCIL = Font.fromEnum(Enum.Font.Michroma)
local CENTER = Enum.TextXAlignment.Center
local MIDDLE = Enum.TextYAlignment.Center

local BEIGE = rgb(176, 166, 138)
local PALE = rgb(138, 140, 130)
local DARK = rgb(46, 46, 42)
local PAPER = rgb(200, 194, 170)

local ServiceRooms = {}
ServiceRooms.rooms = {} -- [name] = { info = ..., shift = fn(count), reset = fn() }
ServiceRooms.NAMES = {
	PhoneExchange = "the telephone exchange", CopyRoom = "the copy room", SecurityOffice = "the camera office",
	LockerBay = "the locker bay", Records = "records", BreakRoom = "the break room", ConferenceRoom = "the conference room",
	NullHall = "the quiet hall", WaitingArea = "the waiting area", Room214 = "room 214", Room214B = "room 214", ListeningRoom = "the empty office",
	PACloset = "the PA closet", WetCloset = "the janitor's closet", PhoneCubicle = "the phone cubicle",
}

local CORE = { "PhoneExchange", "CopyRoom", "SecurityOffice", "LockerBay", "NullHall" }
local EXTRAS = {
	{ "Records", 0.75 }, { "BreakRoom", 0.7 }, { "ConferenceRoom", 0.6 }, { "WaitingArea", 0.65 },
	{ "Room214", 0.55 }, { "ListeningRoom", 0.5 }, { "PACloset", 0.6 },
}

local api -- Anomalies' building blocks (install)
local BUILD = {}

local ANNEX_X, ANNEX_Y, ROW_Z, STEP = 3400, 600, 1500, 150
local function originFor(index)
	return CF(ANNEX_X + index * STEP, ANNEX_Y, ROW_Z)
end

----------------------------------------------------------------------
-- Small pieces of furniture
----------------------------------------------------------------------

-- A flat printed thing on a wall or stand. cf's LookVector points out of it.
local function sign(parent, cf, w, h, text, o)
	o = o or {}
	local plate = part(parent, V(w, h, 0.06), cf, o.bg or rgb(186, 180, 156), o.material or PLASTIC, { shadow = false, name = o.name })
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = o.ppi or 44
	gui.LightInfluence = o.lit or 1
	gui.MaxDistance = o.range or 80
	gui.Parent = plate
	local t = Instance.new("TextLabel")
	t.Name = "Text"
	t.BackgroundTransparency = 1
	t.Position = UDim2.fromScale(0.05, 0.06)
	t.Size = UDim2.fromScale(0.9, 0.88)
	t.TextScaled = true
	t.TextWrapped = true
	t.TextXAlignment = o.align or Enum.TextXAlignment.Left
	t.TextYAlignment = o.valign or Enum.TextYAlignment.Top
	t.FontFace = o.font or TYPE
	t.TextColor3 = o.color or rgb(26, 23, 17)
	t.TextStrokeColor3 = t.TextColor3 -- thickens thin typewriter fonts so they survive the VHS filter
	t.TextStrokeTransparency = 0.72
	t.Text = text
	t.Parent = gui
	return t, plate
end

-- A desk lantern turned down, so it doesn't blow out a small room.
local function deskLamp(parent, cf, brightness)
	local m = Kit.lantern(cf, parent)
	for _, d in m:GetDescendants() do
		if d:IsA("PointLight") then
			d.Brightness = brightness or 0.4
			d.Range = 9
		end
	end
	return m
end

-- A ceiling tube, for rooms that place their own lights.
local function tube(parent, cf, brightness, range)
	local t = part(parent, V(6, 0.6, 2.4), cf, rgb(236, 232, 214), NEON)
	local light = Instance.new("PointLight")
	light.Range = range or 22
	light.Brightness = brightness or 0.85
	light.Color = rgb(255, 250, 190)
	light.Shadows = false
	light.Parent = t
	return t
end

-- A beige wall telephone with its handset and cord.
local function wallPhone(parent, cf, ext)
	local m = Kit.model("WallPhone", parent)
	local base = part(m, V(1.5, 2.1, 0.34), cf * CF(0, 0, -0.17), rgb(192, 180, 148), PLASTIC, { name = "Base", query = true })
	part(m, V(0.92, 1.05, 0.04), cf * CF(0.18, -0.2, -0.36), rgb(150, 142, 118), PLASTIC, { shadow = false })
	for row = 0, 3 do
		for col = 0, 2 do
			part(m, V(0.18, 0.16, 0.05), cf * CF(-0.07 + col * 0.25, 0.14 - row * 0.23, -0.39), rgb(68, 64, 56), PLASTIC, { shadow = false })
		end
	end
	part(m, V(0.34, 1.9, 0.34), cf * CF(-0.86, 0, -0.34), rgb(164, 152, 122), PLASTIC)
	part(m, V(0.05, 1.7, 0.05), cf * CF(-0.86, -1.75, -0.3), rgb(60, 56, 48), PLASTIC, { shadow = false })
	if ext then
		sign(m, cf * CF(0, 1.42, -0.03), 1.45, 0.46, tostring(ext), { bg = rgb(232, 226, 204), align = CENTER, valign = MIDDLE, font = MONO, ppi = 60 })
	end
	m.PrimaryPart = base
	return m, base
end

-- Metal shelving. cf is on the floor at its centre.
local function shelf(parent, cf, w, levels, rng)
	local m = Kit.model("Shelf", parent)
	local height = levels * 2.4 + 0.5
	for _, x in { -w / 2, w / 2 } do
		for _, z in { -0.95, 0.95 } do
			part(m, V(0.18, height, 0.18), cf * CF(x, height / 2, z), PALE, METAL, { collide = true })
		end
	end
	for l = 0, levels do
		part(m, V(w + 0.2, 0.14, 2.1), cf * CF(0, 0.45 + l * 2.4, 0), PALE, METAL, { collide = true })
		if l < levels then
			local x = -w / 2 + 1.1
			while x < w / 2 - 0.9 do
				if rng:NextNumber() < 0.7 then
					local size = V(rng:NextNumber(1.3, 1.8), rng:NextNumber(1.1, 1.7), 1.6)
					Kit.box(cf * CF(x, 0.52 + l * 2.4, rng:NextNumber(-0.1, 0.1)) * A(0, rng:NextNumber(-7, 7), 0), m, size, false)
				end
				x += rng:NextNumber(1.9, 2.5)
			end
		end
	end
	return m
end

-- A cubicle partition.
local function partition(parent, cf, length, height)
	local edge = rgb(87, 83, 70)
	local panel = part(parent, V(length, height, .34), cf * CF(0, height / 2, 0), rgb(116, 116, 100), PLASTIC, { collide = true })
	panel.Name = "Acoustic partition"
	for _, y in { .11, height - .07 } do
		part(parent, V(length + .04, .14, .4), cf * CF(0, y, 0), edge, PLASTIC)
	end
	for _, x in { -length / 2 + .045, 0, length / 2 - .045 } do
		part(parent, V(.09, height - .24, .385), cf * CF(x, height / 2, 0), edge, PLASTIC)
	end
end

-- An old CRT with its own screen text.
local function monitor(parent, cf, text)
	local m = Kit.model("CRT", parent)
	part(m, V(2.5, 2.2, 2.2), cf * CF(0, 1.1, 0.25), BEIGE, PLASTIC, { collide = true })
	part(m, V(1.2, 0.14, 1.2), cf * CF(0, 0.07, 0.2), rgb(150, 142, 118), PLASTIC)
	local screen = part(m, V(2.0, 1.55, 0.06), cf * CF(0, 1.16, -0.87), rgb(8, 14, 10), PLASTIC, { name = "Screen", query = true })
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.LightInfluence = 0
	gui.Brightness = 1.25
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 70
	gui.MaxDistance = 60
	gui.Parent = screen
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromOffset(6, 5)
	label.Size = UDim2.new(1, -12, 1, -10)
	label.FontFace = MONO
	label.TextColor3 = rgb(130, 255, 150)
	label.TextSize = 12
	label.TextWrapped = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.Text = text
	label.Parent = gui
	local glow = Instance.new("SurfaceLight")
	glow.Face = Enum.NormalId.Front
	glow.Color = rgb(120, 255, 150)
	glow.Brightness = 0.45
	glow.Range = 7
	glow.Angle = 100
	glow.Shadows = false
	glow.Parent = screen
	return m, screen, label
end

-- A worn patch on the carpet where something used to stand.
local function carpetMark(parent, cf, w, d, tint)
	return part(parent, V(w, 0.02, d), cf * CF(0, 0.03, 0), tint or rgb(186, 170, 112), PLASTIC, { transparency = 0.68, shadow = false, name = "CarpetMark" })
end

local function bench(parent, cf, length)
	part(parent, V(length, 0.3, 1.5), cf * CF(0, 1.75, 0), rgb(124, 96, 64), WOOD, { collide = true })
	for _, x in { -length / 2 + 0.6, length / 2 - 0.6 } do
		part(parent, V(0.3, 1.6, 1.3), cf * CF(x, 0.8, 0), PALE, METAL, { collide = true })
	end
end

-- A dead office plant in a pot.
local function deadPlant(parent, cf)
	Kit.cylinder(parent, 1.6, 1.6, cf, rgb(120, 92, 66), PLASTIC, { collide = true })
	for i = 1, 5 do
		local a = i * 72
		part(parent, V(0.09, 2.2, 0.09), cf * CF(0, 1.6, 0) * A(0, a, 18) * CF(0, 1.1, 0), rgb(86, 74, 44), PLASTIC, { shadow = false })
	end
end

-- One bottle of almond water on a surface. It's back a few minutes after someone drinks it, unless
-- `once` is set. Returns a function that takes it away.
local function waterBottle(parent, cf, once)
	local current = nil
	local function stock()
		local bottle = Kit.bottle(cf, parent)
		current = bottle
		local body = bottle:FindFirstChildWhichIsA("BasePart")
		local used = false
		local p = api.prompt(body, "Drink", "Almond Water", 0.4, 7)
		p.Triggered:Connect(function(player)
			if used or not api.living(player) then
				return
			end
			used = true
			bottle:Destroy()
			if current == bottle then
				current = nil
			end
			events.SanityDelta:Fire(14)
			events.Objective:Fire("water", player)
			if not once then
				task.delay(260, stock)
			end
		end)
	end
	stock()
	return function()
		if current then
			current:Destroy()
			current = nil
		end
	end
end

-- A journal entry that lives in one of these rooms.
local function fileDocument(ctx, id, cf)
	ctx.serviceDocs = ctx.serviceDocs or {}
	ctx.reservedEntries[id] = true
	table.insert(ctx.serviceDocs, { id = id, cf = cf })
end

-- A door between two rooms of the annex.
local function innerDoor(info, cf, label, target)
	local _, leaf = api.door(info.model, cf, { name = "InnerDoor", plate = label })
	local p = api.prompt(leaf, "Open", "Door", 0.25, 7)
	p.Triggered:Connect(function(player)
		local _, root = api.living(player)
		if root and (root.Position - leaf.Position).Magnitude < 10 then
			api.playSound(leaf, "DoorCreak", 0.7, 1)
			api.teleport(player, target())
		end
	end)
	return leaf
end

-- Per-person cooldown for anything with a prompt.
local function limiter(seconds)
	local last = {}
	Players.PlayerRemoving:Connect(function(player)
		last[player] = nil
	end)
	return function(player)
		local now = os.clock()
		if now - (last[player] or -math.huge) < seconds then
			return false
		end
		last[player] = now
		return true
	end
end

local function register(name, info, hooks)
	hooks = hooks or {}
	hooks.info = info
	ServiceRooms.rooms[name] = hooks
	return info
end

-- Live facts about the exit, for anything that talks about it.
local function exitFacts()
	local state = level0:GetAttribute("ExitState")
	local powered = state ~= nil and state ~= "SEALED"
	local clues = nil
	if powered and events:FindFirstChild("ExitClues") then
		local ok, result = pcall(function()
			return events.ExitClues:Invoke()
		end)
		clues = if ok then result else nil
	end
	return powered, clues
end

----------------------------------------------------------------------
-- Telephone Exchange
----------------------------------------------------------------------

local EXTENSIONS = {
	[101] = "Facilities recording. The maintenance panel is in sector {MSECTOR}. The current door code is {CODE}. This message repeats until someone fixes it.",
	[103] = "Records.\nWe have no file on you yet.\n[pages turning]\nWe have a file on you now.",
	[104] = "Security desk. If you need to see a door before you walk up to it, the camera office is on this floor. Trust the feeds marked LIVE. The recordings are old.",
	[106] = "Lost property. We are holding one shoe, four umbrellas, and a name badge in your handwriting. Please collect them before the next shift.",
}

function BUILD.PhoneExchange(ctx, index)
	local origin = originFor(index)
	local _, info = api.room(ctx, "PhoneExchange", origin, V(40, 13, 34), { fittedFluorescents = true, lights = 14, lightBrightness = 1.05 })
	api.roomDoor(ctx, info)
	local m, rng = info.model, Random.new(ctx.seed + 31)
	info.maxTime = 200
	sign(m, origin * CF(12, 6.6, -16.96) * A(0, 180, 0), 10, 6.2, "EXTENSION DIRECTORY\n101  FACILITIES\n102  ELECTRICAL\n103  RECORDS\n104  SECURITY\n105  (UNASSIGNED)\n106  LOST PROPERTY", { font = MONO })

	-- the switchboard on a low desk
	local _, top = Kit.desk(origin * CF(0, 0, 3), m)
	Kit.chair(origin * CF(0.4, 0, -0.8) * A(0, 180 + rng:NextNumber(-25, 25), 0), m, false)
	part(m, V(4.4, 1.8, 0.45), top * CF(0, 0.9, 0.75) * A(-12, 0, 0), rgb(84, 78, 62), WOOD)
	for row = 0, 2 do
		for col = 0, 9 do
			local lit = rng:NextNumber() < 0.24
			part(m, V(0.17, 0.17, 0.05), top * CF(-1.72 + col * 0.38, 0.46 + row * 0.44, 0.44) * A(-12, 0, 0), if lit then rgb(255, 188, 90) else rgb(60, 54, 40), if lit then NEON else PLASTIC, { shadow = false })
		end
	end
	Kit.papers(top * CF(-1.6, 0, -0.6), m, 3, 0.5, rng)
	partition(m, origin * CF(-11, 0, 5) * A(0, 90, 0), 15, 5)
	partition(m, origin * CF(11, 0, 5) * A(0, 90, 0), 15, 5)
	shelf(m, origin * CF(-17.6, 0, -9) * A(0, 90, 0), 8, 2, rng)
	Kit.stain(origin * CF(7, 0.03, -7), m, rng, true)

	local allow = limiter(1.2)
	local function pickUp(player, base, ext)
		local _, root = api.living(player)
		if not root or (root.Position - base.Position).Magnitude > 11 or not allow(player) then
			return
		end
		local text
		if ext == 102 then
			local powered, clues = exitFacts()
			if powered and clues then
				text = "Electrical. The exit circuit is live. Doors marked EXIT are in sectors " .. table.concat(clues.sectors, ", ") .. ". Knock before you touch a release. The real door gives your knocks back, evenly."
			else
				text = "Electrical. The exit circuit is dead. Nothing opens until someone throws the main breaker in Maintenance, sector {MSECTOR}."
			end
		elseif ext == 105 then
			local last = ctx.lastRoom and ctx.lastRoom(player)
			text = if last then "You left the light on in " .. last .. ". We turned it off for you." else "[a long pause]\nThis extension is not assigned.\n[someone on the line breathes out]"
		else
			text = EXTENSIONS[ext]
		end
		api.playSound(base, "LightSwitch", 0.4, 1.7)
		remotes.Terminal:FireClient(player, { phone = Lore.fill(text, ctx.vars), header = "EXTENSION " .. ext })
		events.Objective:Fire("phone", player)
	end
	for ext, cf in {
		[101] = origin * CF(-12, 4.6, 16.97), [102] = origin * CF(-4, 4.6, 16.97), [103] = origin * CF(4, 4.6, 16.97),
		[104] = origin * CF(12, 4.6, 16.97), [106] = origin * CF(-19.97, 4.6, 8) * A(0, -90, 0),
	} do
		local _, base = wallPhone(m, cf, ext)
		api.prompt(base, "Pick up", "Extension " .. ext, 0.25, 6).Triggered:Connect(function(player)
			pickUp(player, base, ext)
		end)
	end
	info.afterPortal = function()
		ctx.codeSources = (ctx.codeSources or 0) + 1 -- extension 101 always knows the code
	end

	-- Extension 105 doesn't stay on the same wall. Where it was, the wallpaper is cleaner.
	local socketA, socketB = origin * CF(19.97, 4.6, 9) * A(0, 90, 0), origin * CF(19.97, 4.6, -6) * A(0, 90, 0)
	local outlineA = part(m, V(1.7, 2.3, 0.02), socketA * CF(0, 0, -0.01), rgb(206, 190, 130), PLASTIC, { transparency = 1, shadow = false })
	local outlineB = part(m, V(1.7, 2.3, 0.02), socketB * CF(0, 0, -0.01), rgb(206, 190, 130), PLASTIC, { transparency = 0.55, shadow = false })
	local mover, moverBase = wallPhone(m, socketA, 105)
	api.prompt(moverBase, "Pick up", "Extension 105", 0.25, 6).Triggered:Connect(function(player)
		pickUp(player, moverBase, 105)
	end)
	local at = 1
	local function setSocket(which)
		at = which
		mover:PivotTo((if which == 1 then socketA else socketB) * CF(0, 0, -0.17))
		outlineA.Transparency = if which == 1 then 1 else 0.55
		outlineB.Transparency = if which == 2 then 1 else 0.55
	end
	register("PhoneExchange", info, {
		shift = function()
			setSocket(3 - at)
		end,
		reset = function()
			setSocket(1)
		end,
	})
	return info, { plate = "EXCHANGE", object = "Telephone exchange" }
end

----------------------------------------------------------------------
-- Copy Room
----------------------------------------------------------------------

function BUILD.CopyRoom(ctx, index)
	local origin = originFor(index)
	local _, info = api.room(ctx, "CopyRoom", origin, V(36, 12, 28), { fittedFluorescents = true, lights = 15, lightBrightness = 0.92 })
	api.roomDoor(ctx, info)
	local m, rng = info.model, Random.new(ctx.seed + 37)
	info.maxTime = 190

	-- the copier, against the far wall
	local cf = origin * CF(0, 0, 10.6)
	part(m, V(6.6, 3.4, 3.6), cf * CF(0, 1.7, 0), rgb(172, 166, 148), PLASTIC, { collide = true })
	part(m, V(6.7, 0.18, 3.7), cf * CF(0, 3.45, 0), rgb(122, 118, 106), PLASTIC)
	part(m, V(3.9, 0.04, 2.7), cf * CF(-1.0, 3.56, 0), rgb(36, 46, 44), GLASS, { transparency = 0.2 })
	local scanHome = cf * CF(-2.8, 3.61, 0)
	local scan = part(m, V(0.16, 0.05, 2.6), scanHome, rgb(190, 255, 215), NEON, { transparency = 1, name = "ScanBar" })
	part(m, V(4.1, 0.16, 2.9), cf * CF(-1.0, 4.75, 1.72) * A(68, 0, 0), rgb(160, 154, 136), PLASTIC)
	local panel = part(m, V(1.8, 0.16, 1.15), cf * CF(2.3, 3.64, -1.0) * A(-16, 0, 0), rgb(58, 58, 54), PLASTIC)
	local button = part(m, V(0.5, 0.12, 0.5), panel.CFrame * CF(0.48, 0.12, 0), rgb(70, 210, 100), NEON, { name = "StartButton", query = true })
	local idleColor, busyColor = button.Color, rgb(255, 150, 50)
	for i = 0, 3 do
		part(m, V(0.2, 0.08, 0.2), panel.CFrame * CF(-0.62 + i * 0.27, 0.1, -0.2), rgb(120, 118, 108), PLASTIC, { shadow = false })
	end
	local tray = part(m, V(2.5, 0.1, 2.4), cf * CF(4.6, 2.2, 0) * A(0, 0, -10), rgb(134, 130, 116), PLASTIC)
	local sheetIn, sheetOut = tray.CFrame * CF(-1.3, 0.08, 0), tray.CFrame * CF(0.25, 0.08, 0)
	local sheet = part(m, V(1.55, 0.03, 2.05), sheetIn, PAPER, PLASTIC, { transparency = 1, shadow = false, name = "OutputSheet" })

	-- the rest of the room
	Kit.table(origin * CF(-12, 0, 6) * A(0, 90, 0), m, 8, 4)
	local _, sideTop = Kit.table(origin * CF(12, 0, 2) * A(0, 90, 0), m, 8, 4)
	Kit.papers(origin * CF(-12, 2.95, 6), m, 6, 1.5, rng)
	Kit.papers(sideTop * CF(0.6, 0, 1.4), m, 3, 0.7, rng)
	Kit.phone(sideTop * CF(-0.4, 0, -1.4) * A(0, rng:NextNumber(-30, 30), 0), m)
	Kit.filingCabinet(origin * CF(-16.6, 0, 11.6) * A(0, -90, 0), m, false)
	Kit.filingCabinet(origin * CF(-16.6, 0, 8.8) * A(0, -90, 0), m, true)
	for i = 0, 3 do
		Kit.box(origin * CF(14.6, (i % 2) * 1.5, 11 - math.floor(i / 2) * 2.4) * A(0, rng:NextNumber(-12, 12), 0), m, V(2, 1.5, 1.9), i < 2)
	end
	sign(m, origin * CF(-17.96, 6.2, -2) * A(0, -90, 0), 6.5, 8, "REPROGRAPHICS\n\n1. Place original face down.\n2. Press START.\n3. Do not copy what is not there.\n4. If a page comes out without an original, do not read it.", { font = TYPE })
	Kit.bucket(origin * CF(5.9, 0, 7.8), m)
	for i = 1, 5 do
		Kit.paper(origin * CF(rng:NextNumber(4.6, 7.2), 0.02, rng:NextNumber(6.4, 9)) * A(0, rng:NextNumber(0, 360), 0), m)
	end
	local hum = api.loopSound(tray, "Machine", 0, 1.1, 60)

	local busy, printed, gaveHint, ghostPage = false, {}, {}, false
	local allow = limiter(1)
	local start = api.prompt(button, "Run copy", "Copier", 0.5, 8)
	local take = api.prompt(sheet, "Take page", "Copier tray", 0.3, 8)
	take.Enabled = false

	local function nextPage(player)
		local copies = Lore.Copies
		local n = (printed[player.UserId] or 0) + 1
		printed[player.UserId] = n
		if n > 4 then
			return { kind = "PHOTOCOPY", title = "Out of toner", text = "The page is blank, except for a faint grey rectangle where something was scanned." }
		end
		local roll = rng:NextNumber()
		if roll < 0.3 and not gaveHint[player.UserId] then
			local powered, clues = exitFacts()
			local fault = clues and (if rng:NextNumber() < 0.5 then clues.boardFault else clues.terminalFault)
			if powered and fault then
				gaveHint[player.UserId] = true
				return { kind = "PHOTOCOPY", title = "Inspection card (copy)", text = "EXIT RELEASE INSPECTION\nSector " .. fault .. ": open circuit. Unit is wired to nothing. Do not operate.\n\nSigned, and then signed again in the same hand.", foot = "THIS ONE LOOKS GENUINE" }
			end
		end
		local pool = if roll < 0.5 then copies.lore elseif roll < 0.72 then copies.wrong else copies.forms
		local doc = pool[rng:NextInteger(1, #pool)]
		return { kind = "PHOTOCOPY", title = doc.title, text = Lore.fill(doc.text, ctx.vars) }
	end

	local function runCopier(player)
		if busy or not allow(player) then
			return
		end
		local _, root = api.living(player)
		if not root or (root.Position - button.Position).Magnitude > 12 then
			return
		end
		busy = true
		start.Enabled = false
		take.Enabled = false
		ghostPage = false
		sheet.Transparency = 1
		sheet.CFrame = sheetIn
		button.Color = busyColor
		if hum then
			hum.Volume = 0.55
		end
		local front = info.portal and info.portal.front
		if front then
			events.Noise:Fire(front.Position, 34, player) -- the corridor outside can hear it
		end
		task.wait(1.1)
		scan.Transparency = 0
		scan.CFrame = scanHome
		local sweep = TweenService:Create(scan, TweenInfo.new(1.25, Enum.EasingStyle.Linear), { CFrame = scanHome * CF(3.6, 0, 0) })
		sweep:Play()
		sweep.Completed:Wait()
		scan.Transparency = 1
		scan.CFrame = scanHome
		sheet.Transparency = 0
		local feed = TweenService:Create(sheet, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = sheetOut })
		feed:Play()
		feed.Completed:Wait()
		if hum then
			hum.Volume = 0
		end
		button.Color = idleColor
		if player.Parent and api.living(player) then
			remotes.Journal:FireClient(player, "paper", nextPage(player))
		end
		task.delay(1.2, function()
			if not ghostPage then
				sheet.Transparency = 1
				sheet.CFrame = sheetIn
			end
		end)
		busy = false
		start.Enabled = true
	end
	start.Triggered:Connect(runCopier)
	-- during some blackouts a finished page is waiting on the tray, with no original
	take.Triggered:Connect(function(player)
		if not ghostPage or not allow(player) or not api.living(player) then
			return
		end
		ghostPage = false
		take.Enabled = false
		sheet.Transparency = 1
		sheet.CFrame = sheetIn
		local doc = Lore.Copies.wrong[rng:NextInteger(1, #Lore.Copies.wrong)]
		remotes.Journal:FireClient(player, "paper", { kind = "PHOTOCOPY", title = doc.title, text = Lore.fill(doc.text, ctx.vars), foot = "THERE WAS NO ORIGINAL" })
	end)
	register("CopyRoom", info, {
		shift = function()
			if not busy and not ghostPage and rng:NextNumber() < 0.5 then
				ghostPage = true
				sheet.CFrame = sheetOut
				sheet.Transparency = 0
				take.Enabled = true
			end
		end,
		reset = function()
			table.clear(printed)
			table.clear(gaveHint)
			ghostPage = false
			take.Enabled = false
			if not busy then
				sheet.Transparency = 1
				sheet.CFrame = sheetIn
			end
		end,
	})
	return info, { plate = "COPY", object = "Copy room" }
end

----------------------------------------------------------------------
-- Security Office
----------------------------------------------------------------------

local cameras = nil
local viewers = {} -- [Player] = console part

function ServiceRooms.liveCameraFeeds()
	return if next(viewers) then cameras else nil
end

local function monsterNear(point, radius)
	for _, model in CollectionService:GetTagged("ScrapMonster") do
		if model:IsA("Model") and model:IsDescendantOf(workspace) and (model:GetPivot().Position - point).Magnitude < radius then
			return true
		end
	end
	return false
end

-- Fixed cameras watching the doors that matter. A camera sits up and back from the door, pulled
-- in if there's a wall behind it.
local function buildCameras(ctx)
	local list = {}
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Map }
	local function add(label, at, outward)
		local target = at + V(0, 4, 0)
		local desired = (outward * 26 + V(0, 11, 0))
		local start = target + outward * 2
		local hit = workspace:Raycast(start, desired, params)
		local eye = if hit then hit.Position - desired.Unit * 1.5 else start + desired
		table.insert(list, { id = #list + 1, name = "CAM " .. (#list + 1), label = label, sector = Lore.sector(at), eye = eye, at = target, mode = "LIVE" })
	end
	if ctx.maintenance then
		local front = ctx.maintenance.portal.front
		add("MAINTENANCE ACCESS", front.Position - front.LookVector * 4 - V(0, 3.5, 0), front.LookVector)
	end
	local doors = { workspace:FindFirstChild("Exit Door") }
	local others = workspace:FindFirstChild("ExitCandidates")
	if others then
		for _, door in others:GetChildren() do
			if door:IsA("Model") then
				table.insert(doors, door)
			end
		end
	end
	for _, door in doors do
		local pivot = door:GetPivot()
		add("EXIT CORRIDOR", V(pivot.X, 0.5, pivot.Z), pivot.LookVector)
	end
	if #list > 0 then
		local first = list[1]
		table.insert(list, { id = #list + 1, name = "TAPE 7", label = "RECORDED - DO NOT RELY", sector = first.sector, eye = first.eye, at = first.at, mode = "RECORDED" })
	end
	return list
end

local function cameraStatus()
	local motion = {}
	for i, cam in cameras do
		motion[i] = cam.mode == "LIVE" and monsterNear(cam.at, 48)
	end
	return motion
end

local viewerLoop = false
local function runViewers()
	if viewerLoop then
		return
	end
	viewerLoop = true
	task.spawn(function()
		while next(viewers) do
			local motion = cameraStatus()
			for player, console in viewers do
				local _, root = api.living(player)
				if not root or (root.Position - console.Position).Magnitude > 16 then
					viewers[player] = nil
					remotes.Security:FireClient(player, "close")
				else
					remotes.Security:FireClient(player, "status", motion)
				end
			end
			task.wait(1)
		end
		viewerLoop = false
	end)
end

remotes:WaitForChild("Security").OnServerEvent:Connect(function(player, action)
	if action == "close" then
		viewers[player] = nil
	end
end)
Players.PlayerRemoving:Connect(function(player)
	viewers[player] = nil
end)

function BUILD.SecurityOffice(ctx, index)
	local origin = originFor(index)
	local _, info = api.room(ctx, "SecurityOffice", origin, V(42, 12, 32), { fittedFluorescents = true, lights = 17, lightBrightness = 0.72 })
	api.roomDoor(ctx, info)
	local m, rng = info.model, Random.new(ctx.seed + 41)
	info.maxTime = 260

	-- the long viewing desk
	local deskWood, deskDark = rgb(128, 106, 78), rgb(92, 78, 60)
	part(m, V(31, 0.36, 3.8), origin * CF(0, 3.0, 13.8), deskWood, WOOD, { collide = true })
	part(m, V(31, 2.8, 0.2), origin * CF(0, 1.4, 15.6), deskDark, WOOD, { collide = true })
	for _, x in { -15.2, 0, 15.2 } do
		part(m, V(0.3, 2.8, 3.6), origin * CF(x, 1.4, 13.8), deskDark, WOOD, { collide = true })
	end
	local labels = {}
	for i = 1, 4 do
		local _, _, label = monitor(m, origin * CF(-10.5 + (i - 1) * 7, 3.18, 14.4), "CAM " .. i .. "\n--")
		labels[i] = label
	end
	local console = part(m, V(6, 0.3, 1.7), origin * CF(0, 3.32, 12.75) * A(6, 0, 0), rgb(62, 62, 58), METAL, { name = "Console", query = true })
	for i = 0, 5 do
		part(m, V(0.42, 0.14, 0.42), console.CFrame * CF(-2.1 + i * 0.84, 0.18, 0.2), if i == 0 then rgb(90, 220, 110) else rgb(150, 146, 130), if i == 0 then NEON else PLASTIC, { shadow = false })
	end
	part(m, V(0.5, 0.5, 0.5), console.CFrame * CF(2.4, 0.3, -0.35), rgb(40, 40, 38), METAL, { shape = Enum.PartType.Ball })
	Kit.chair(origin * CF(0.5, 0, 9.3) * A(0, 180 + rng:NextNumber(-30, 30), 0), m, false)
	sign(m, origin * CF(0, 8.7, 15.96), 15, 4.4, "CAMERA SECTORS\nCAM 1  MAINTENANCE\nCAM 2-4  EXIT CORRIDORS\nROUTE SURVEYS: FILE DRAWERS\nTAPE 7 IS OLD. IT IS NOT NOW.", { font = MONO, bg = rgb(180, 176, 154) })
	local binder = part(m, V(1.2, 0.3, 1.6), origin * CF(11.5, 3.34, 12.8) * A(0, 24, 0), rgb(120, 40, 34), PLASTIC)
	part(m, V(0.7, 0.02, 0.7), binder.CFrame * CF(0, 0.16, 0), rgb(130, 100, 60), PLASTIC, { shadow = false })

	-- a glass partition and the tape shelf behind it
	part(m, V(0.25, 7.6, 15), origin * CF(-11, 3.8, -6), rgb(180, 200, 196), GLASS, { collide = true, transparency = 0.72 })
	part(m, V(0.4, 3, 15.4), origin * CF(-11, 1.5, -6), rgb(120, 112, 92), WOOD, { collide = true })
	shelf(m, origin * CF(-18.8, 0, -7) * A(0, 90, 0), 12, 3, rng)
	Kit.filingCabinet(origin * CF(19.4, 0, -10) * A(0, 90, 0), m, false)
	Kit.filingCabinet(origin * CF(19.4, 0, -7.2) * A(0, 90, 0), m, false)
	Kit.stain(origin * CF(6, 0.03, 2), m, rng, false)

	local allow = limiter(1)
	api.prompt(console, "Watch cameras", "Security console", 0.3, 8).Triggered:Connect(function(player)
		local _, root = api.living(player)
		if not root or (root.Position - console.Position).Magnitude > 13 or not allow(player) then
			return
		end
		cameras = cameras or buildCameras(ctx)
		viewers[player] = console
		api.playSound(console, "LightSwitch", 0.5, 1.4)
		remotes.Security:FireClient(player, "open", cameras, cameraStatus())
		runViewers()
	end)

	-- the desk monitors say what the cameras say, whenever someone is in the room
	task.spawn(function()
		while true do
			task.wait(2.5)
			if api.occupants(info) > 0 then
				cameras = cameras or buildCameras(ctx)
				local motion = cameraStatus()
				for i, label in labels do
					local cam = cameras[i]
					if cam then
						label.Text = cam.name .. " " .. cam.mode .. "\n" .. cam.label .. "\nSECTOR " .. cam.sector .. "\n" .. (if motion[i] then "!! MOTION !!" else "NO MOTION")
						label.TextColor3 = if motion[i] then rgb(255, 120, 100) else rgb(130, 255, 150)
					else
						label.Text = "NO SIGNAL"
					end
				end
			end
		end
	end)
	info.afterPortal = function(portal)
		if portal and portal.front then ctx.securitySurveyAt = portal.front.Position end
	end
	register("SecurityOffice", info)
	return info, { plate = "SECURITY", object = "Security office" }
end

----------------------------------------------------------------------
-- Locker Bay
----------------------------------------------------------------------

function BUILD.LockerBay(ctx, index)
	local origin = originFor(index)
	local _, info = api.room(ctx, "LockerBay", origin, V(46, 12, 30), { fittedFluorescents = true, lights = 16, lightBrightness = 0.95 })
	api.roomDoor(ctx, info)
	local m, rng = info.model, Random.new(ctx.seed + 43)
	info.maxTime = 200

	local NAMES = { "D. WEST", "M. OKAFOR", "K. LINDH", "A. VOSS", "R. PELL", "T. HANNA", "(NO NAME)", "J. MORROW" }
	local doors, records = {}, {}
	local function row(cf, count)
		for i = 1, count do
			local at = cf * CF((i - (count + 1) / 2) * 3, 0, 0)
			local locker, door, hide = Kit.locker(at, m)
			local tint = rng:NextNumber(-0.05, 0.08)
			for _, p in locker:GetChildren() do
				if p:IsA("BasePart") and p.Material == METAL then
					p.Color = p.Color:Lerp(if tint > 0 then rgb(150, 150, 120) else rgb(70, 76, 72), math.abs(tint) * 4)
				end
			end
			sign(locker, at * CF(0, 6.9, -1.31), 1.5, 0.34, NAMES[rng:NextInteger(1, #NAMES)], { bg = rgb(216, 210, 188), font = MONO, align = CENTER, valign = MIDDLE, ppi = 60 })
			table.insert(records, { model = locker, door = door, hide = hide, front = at * CF(0, 3.2, -3.4) })
			table.insert(doors, door)
		end
	end
	row(origin * CF(0, 0, 13.6), 7)
	row(origin * CF(-21.6, 0, 2.5) * A(0, -90, 0), 4)
	row(origin * CF(21.6, 0, 2.5) * A(0, 90, 0), 4)
	bench(m, origin * CF(0, 0, 2) * A(0, 90, 0), 12)
	Kit.shoe(origin * CF(2.6, 0, -3.5) * A(0, 40, 0), m)
	Kit.bucket(origin * CF(-17.5, 0, -11), m)
	Kit.backpack(origin * CF(0, 1.9, 5.2) * A(0, 150, 0), m)
	Kit.stain(origin * CF(-6, 0.03, 5), m, rng, true)
	sign(m, origin * CF(-14, 6.6, -14.96) * A(0, 180, 0), 9, 6, "STAFF ROTA\nDAY    WEST / OKAFOR\nNIGHT  LINDH / VOSS\nNIGHT  PELL\nNIGHT  (blank)\nNIGHT  (blank)\nno one has signed out since", { font = MONO })
	for x = 8, 18, 3.3 do
		part(m, V(0.16, 0.16, 0.7), origin * CF(x, 6.3, -14.65), PALE, METAL)
	end
	local coat = part(m, V(1.6, 3.5, 0.3), origin * CF(11.3, 4.6, -14.5) * A(0, 0, 3), rgb(82, 72, 60), FABRIC)
	coat.CanQuery = false
	waterBottle(m, origin * CF(0.15, 1.9, 0.6))
	info.afterPortal = function()
		for _, record in records do
			table.insert(ctx.lockers, record)
		end
	end

	-- Three of them aren't for hiding in: someone left something behind (a strip of tape marks
	-- them). Each can be searched once a run, by whoever gets there first.
	local stashes = {
		function(player)
			events.SanityDelta:Fire(10)
			events.Objective:Fire("water", player)
			remotes.Notice:FireClient(player, "Anomaly", "HALF A BOTTLE OF ALMOND WATER", "still cold", 2.4)
		end,
		function(player, door)
			events.Discovered:Fire(player, "x6", door.Position)
		end,
		function(player)
			remotes.Notice:FireClient(player, "Anomaly", "EMPTY", "a coat hanger, still swinging", 2.4)
		end,
	}
	local stashResets = {}
	local allowSearch = limiter(0.8)
	for _, open in stashes do
		local record = table.remove(records, rng:NextInteger(1, #records))
		local door = record.door
		part(record.model, V(1.1, 0.3, 0.03), door.CFrame * CF(0, 1.1, -0.075) * A(0, 0, rng:NextNumber(-5, 5)), rgb(222, 198, 104), PLASTIC, { shadow = false })
		local searched = false
		local p = api.prompt(door, "Search", "Locker", 0.6, 6)
		p.Triggered:Connect(function(player)
			local _, root = api.living(player)
			if searched or not root or (root.Position - door.Position).Magnitude > 9 or not allowSearch(player) then
				return
			end
			searched = true
			p.Enabled = false
			api.playSound(door, "MetalHit", 0.35, 1.4)
			open(player, door)
		end)
		table.insert(stashResets, function()
			searched = false
			p.Enabled = true
		end)
	end

	-- after a blackout, one of the doors gives a small metal click
	register("LockerBay", info, {
		shift = function()
			if #doors > 0 then
				api.playSound(doors[rng:NextInteger(1, #doors)], "MetalHit", 0.25, 1.5)
			end
		end,
		reset = function()
			for _, undo in stashResets do
				undo()
			end
		end,
	})
	return info, { plate = "LOCKERS", object = "Locker bay" }
end

----------------------------------------------------------------------
-- Records
----------------------------------------------------------------------

-- A run of filing cabinets as one solid block with drawers drawn on it (far fewer parts).
local function cabinetRun(parent, cf, count)
	local width = count * 2.2
	local line = rgb(70, 70, 62)
	part(parent, V(width, 5.2, 2.4), cf * CF(0, 2.6, 0), rgb(134, 132, 116), METAL, { collide = true })
	for d = 1, 3 do
		part(parent, V(width, 0.06, 0.05), cf * CF(0, d * 1.3, -1.22), line, PLASTIC, { shadow = false })
	end
	for i = 0, count do
		part(parent, V(0.06, 5.2, 0.05), cf * CF(-width / 2 + i * 2.2, 2.6, -1.22), line, PLASTIC, { shadow = false })
	end
	for i = 1, count do
		for d = 0, 3 do
			part(parent, V(0.7, 0.12, 0.08), cf * CF(-width / 2 + (i - 0.5) * 2.2, 0.65 + d * 1.3, -1.26), rgb(178, 176, 160), METAL, { shadow = false })
		end
	end
end

function BUILD.Records(ctx, index)
	local origin = originFor(index)
	local _, info = api.room(ctx, "Records", origin, V(45, 13, 40), { fittedFluorescents = true, lights = 15, lightBrightness = 0.88 })
	api.roomDoor(ctx, info)
	local m, rng = info.model, Random.new(ctx.seed + 47)
	info.maxTime = 200
	for _, x in { -14, 0, 14 } do
		cabinetRun(m, origin * CF(x - 1.25, 0, 4) * A(0, 90, 0), 5)
		cabinetRun(m, origin * CF(x + 1.25, 0, 4) * A(0, -90, 0), 5)
	end
	local _, top = Kit.desk(origin * CF(-15, 0, -15) * A(0, 180, 0), m)
	Kit.plainChair(origin * CF(-15, 0, -11.6) * A(0, rng:NextNumber(-30, 30), 0), m, false)
	Kit.papers(top * CF(-1.5, 0, 0), m, 5, 0.9, rng)
	deskLamp(m, top * CF(2, 0, 0.5))
	Kit.filingCabinet(origin * CF(21.0, 0, -15) * A(0, 90, 0), m, true)
	sign(m, origin * CF(0, 7.4, 19.96), 19, 7, "FLOOR DIRECTORY\nA-D  FACILITIES        E-H  ACCOUNTS\nI-L  (WITHDRAWN)      M-P  (WITHDRAWN)\nThis directory was correct at time of printing.\nIt has been printed many times.", { font = MONO })
	shelf(m, origin * CF(10, 0, -17.6), 14, 2, rng)
	Kit.stain(origin * CF(7.5, 0.03, 15.5), m, rng, false)
	info.afterPortal = function()
		ctx.serviceDocs = ctx.serviceDocs or {}
		for i, spot in { top * CF(0.3, 0, 0.5), origin * CF(-1.25, 5.22, 9), origin * CF(14, 5.22, -0.5) } do
			local id = "x" .. i
			ctx.reservedEntries[id] = true
			table.insert(ctx.serviceDocs, { id = id, cf = spot })
		end
	end

	-- one file box won't stay on the same shelf
	local boxSpots = { origin * CF(21.4, 0, 5), origin * CF(-21.2, 0, 8), origin * CF(21.4, 0, 13) }
	local box = Kit.box(boxSpots[1], m, V(2.2, 1.5, 1.8), false)
	local mark = carpetMark(m, CF(boxSpots[2].Position.X, origin.Y, boxSpots[2].Position.Z), 2.5, 2.1)
	local at = 1
	local function place(i)
		mark.CFrame = CF(boxSpots[at].X, origin.Y + 0.03, boxSpots[at].Z)
		box:PivotTo(box:GetPivot() + (boxSpots[i].Position - boxSpots[at].Position))
		at = i
	end
	register("Records", info, {
		shift = function()
			place(at % #boxSpots + 1)
		end,
		reset = function()
			place(1)
		end,
	})
	return info, { plate = "RECORDS", object = "Records" }
end

----------------------------------------------------------------------
-- Break Room
----------------------------------------------------------------------

function BUILD.BreakRoom(ctx, index)
	local origin = originFor(index)
	local _, info = api.room(ctx, "BreakRoom", origin, V(38, 11, 30), { fittedFluorescents = true, lights = 15, lightBrightness = 0.82 })
	api.roomDoor(ctx, info)
	local m, rng = info.model, Random.new(ctx.seed + 59)
	info.maxTime = 170
	local unit = rgb(186, 176, 146)
	local proxy = { collide = true, transparency = 1, shadow = false }
	part(m, V(20, 3, 2.6), origin * CF(-7, 1.5, 13.7), unit, PLASTIC, proxy)
	part(m, V(20.3, 0.16, 2.9), origin * CF(-7, 3.08, 13.6), unit, PLASTIC, proxy)
	part(m, V(20, 2.6, 1.4), origin * CF(-7, 7.4, 14.3), unit, PLASTIC, proxy)
	local diningMesh = require(game:GetService("ServerStorage").Level0DiningMeshes)
	diningMesh("Kitchen", m, origin)
	diningMesh("Microwave", m, origin * CF(-2, 3.16, 13.8))
	local _, vendPanel = Kit.vending(origin * CF(15, 0, 13.4), m)
	Kit.cooler(origin * CF(6.5, 0, 13.6), m)
	deadPlant(m, origin * CF(-17, 0, -12.5))
	sign(m, origin * CF(-18.96, 6, 4) * A(0, -90, 0), 4.2, 5, "OCTOBER\n\nS M T W T F S\n1 2 3 4 5 6 7\n8 9 10 11 12\n12 12 12 12\n12 12 12", { font = MONO, bg = rgb(226, 220, 196) })
	sign(m, origin * CF(18.96, 6, -2) * A(0, 90, 0), 5, 4, "SAFETY NOTICE\nThis room is inspected regularly.\nIf you see the inspector, do not get up.", { bg = rgb(190, 176, 130) })
	local tableFrame = origin * CF(0, 0, -1)
	local tableModel = Kit.diningTable(tableFrame, m, 7.5, 4.5, "Break table")
	Kit.plate(origin * CF(-1.4, 2.97, -1.5), m)
	part(m, V(0.9, 0.02, 0.9), origin * CF(1.6, 2.97, -0.2), rgb(120, 92, 56), PLASTIC, { transparency = 0.45, shadow = false })
	carpetMark(m, origin * CF(9, 0, 2), 6, 3.6)
	local chairs = {}
	for _, seat in { { -2, -1, 180 }, { 2, -1, 180 }, { -2, 1, 0 }, { 2, 1, 0 } } do
		local chair, home = Kit.tableSeat(tableModel, tableFrame, V(seat[1], 0, 0), V(0, 0, seat[2]), seat[3] + rng:NextNumber(-5, 5), m, -90)
		table.insert(chairs, { model = chair, home = home })
	end
	local turned = false
	local function face(on)
		turned = on
		for _, chair in chairs do
			chair.model:PivotTo(if on then tableFrame.Rotation * A(0, -90, 0) + chair.home.Position else chair.home)
		end
	end
	-- The machine says OUT OF ORDER. It still has one bottle in it, once a run, and it's loud.
	local vended, takeBottle = false, nil
	local allowVend = limiter(1.5)
	api.prompt(vendPanel, "Press a button", "Vending machine", 0.4, 7).Triggered:Connect(function(player)
		local _, root = api.living(player)
		if not root or (root.Position - vendPanel.Position).Magnitude > 11 or not allowVend(player) then
			return
		end
		api.playSound(vendPanel, "Machine", 0.6, 1.3)
		local front = info.portal and info.portal.front
		if front then
			events.Noise:Fire(front.Position, 20, player) -- the corridor outside can hear it
		end
		if vended then
			remotes.Notice:FireClient(player, "Anomaly", "IT HUMS, THEN NOTHING", "the coil turns over an empty slot", 2.2)
			return
		end
		vended = true
		remotes.Notice:FireClient(player, "Anomaly", "SOMETHING DROPS", "out of order, but not empty", 2.2)
		task.delay(0.9, function()
			if vended and not takeBottle then
				takeBottle = waterBottle(m, origin * CF(15, 0, 11.3), true)
			end
		end)
	end)
	info.afterPortal = function()
		fileDocument(ctx, "x4", origin * CF(-0.2, 2.95, 0.1))
	end
	register("BreakRoom", info, {
		shift = function(count)
			face(if turned then rng:NextNumber() < 0.3 else count >= 2 or rng:NextNumber() < 0.5)
		end,
		reset = function()
			face(false)
			vended = false
			if takeBottle then
				takeBottle()
				takeBottle = nil
			end
		end,
	})
	return info, { plate = "BREAK ROOM", object = "Break room" }
end

----------------------------------------------------------------------
-- Conference Room
----------------------------------------------------------------------

function BUILD.ConferenceRoom(ctx, index)
	local origin = originFor(index)
	local _, info = api.room(ctx, "ConferenceRoom", origin, V(42, 12, 34), { fittedFluorescents = true, lights = 14, lightBrightness = 0.8 })
	api.roomDoor(ctx, info)
	local m, rng = info.model, Random.new(ctx.seed + 61)
	info.maxTime = 170
	local wood = rgb(118, 90, 62)
	part(m, V(26, 0.4, 6.4), origin * CF(0, 2.95, 3), wood, WOOD, { collide = true })
	for _, x in { -11, 0, 11 } do
		part(m, V(1.4, 2.8, 3.4), origin * CF(x, 1.4, 3), rgb(84, 66, 48), WOOD, { collide = true })
	end
	part(m, V(3.2, 0.02, 2.4), origin * CF(7, 3.16, 2.6), rgb(90, 70, 46), PLASTIC, { transparency = 0.5, shadow = false })
	local chairs = {}
	for i = 0, 3 do
		for _, side in { -1, 1 } do
			local x = -9 + i * 6
			local home = origin * CF(x, 0, 3 + side * 5.2) * A(0, (if side > 0 then 0 else 180) + rng:NextNumber(-16, 16), 0)
			local chair = Kit.plainChair(home, m, true)
			chair.WorldPivot = home
			table.insert(chairs, { model = chair, home = home })
		end
	end
	local head = origin * CF(-15.4, 0, 3) * A(0, -90, 0)
	local headChair = Kit.plainChair(head, m, true)
	headChair.WorldPivot = head
	table.insert(chairs, { model = headChair, home = head })
	Kit.clock(origin * CF(0, 8.6, 16.9), m, "wrong", rng:NextNumber(0, 43200))
	local _, evac = sign(m, origin * CF(-20.96, 6.2, 4) * A(0, -90, 0), 9, 6.4, "EVACUATION PLAN\nYOU ARE HERE: [X]\n\nThis room: 42 ft.\nThis corridor: 42 ft.\nThis floor: 42 ft.\nNearest exit: see previous page.", { font = MONO, bg = rgb(214, 208, 184) })
	-- the printed route is nonsense, but someone has pencilled in what's true right now
	local allowRead = limiter(1)
	api.prompt(evac, "Read", "Evacuation plan", 0.25, 9).Triggered:Connect(function(player)
		local _, root = api.living(player)
		if not root or (root.Position - evac.Position).Magnitude > 13 or not allowRead(player) then
			return
		end
		local powered, clues = exitFacts()
		local body = if powered and clues
			then "YOU ARE HERE: [X]\n\nSomeone has gone over the printed route in pencil.\n\nDoors marked EXIT: sectors " .. table.concat(clues.sectors, ", ") .. ".\nOnly one of them is real. Knock first."
			else "YOU ARE HERE: [X]\n\nSomeone has gone over the printed route in pencil.\n\nNothing opens without power.\nMain breaker: MAINTENANCE, sector {MSECTOR}."
		remotes.Journal:FireClient(player, "paper", { kind = "WALL NOTICE", title = "Evacuation Plan", text = Lore.fill(body, ctx.vars), foot = "THE PENCIL IS RECENT" })
	end)
	info.afterPortal = function()
		fileDocument(ctx, "x5", origin * CF(-3, 3.15, 2.2))
	end
	local agendaOptions = {
		"AGENDA\n1. Headcount\n2. Carpet\n3. The hum\n4. Any other business",
		"AGENDA\n1. Headcount (again)\n2. Carpet\n3. Who moved the chairs\n4. Any other business",
		"AGENDA\n1. Headcount\n2. You\n3. The hum\n4. Please remain seated",
	}
	part(m, V(0.2, 5, 0.2), origin * CF(16, 2.5, -2), PALE, METAL, { collide = true })
	part(m, V(2.6, 0.2, 2.6), origin * CF(16, 0.1, -2), PALE, METAL)
	local agenda = sign(m, origin * CF(16, 5.8, -2.1) * A(0, 180, 0) * A(-8, 0, 0), 5, 3.6, agendaOptions[1], { bg = rgb(224, 218, 196) })
	agenda.Parent.Parent.CanQuery = false
	local shifted = 1
	register("ConferenceRoom", info, {
		shift = function()
			shifted = shifted % #agendaOptions + 1
			agenda.Text = agendaOptions[shifted]
			local doorway = (origin * CF(0, 0, -17)).Position
			for _, chair in chairs do
				local p = chair.home.Position
				chair.model:PivotTo(CFrame.lookAt(p, V(doorway.X, p.Y, doorway.Z)))
			end
		end,
		reset = function()
			shifted = 1
			agenda.Text = agendaOptions[1]
			for _, chair in chairs do
				chair.model:PivotTo(chair.home)
			end
		end,
	})
	return info, { plate = "CONFERENCE", object = "Conference room" }
end

----------------------------------------------------------------------
-- Null Hall: the hum fades as you walk in
----------------------------------------------------------------------

function BUILD.NullHall(ctx, index)
	local origin = originFor(index)
	local _, info = api.room(ctx, "NullHall", origin, V(16, 12, 110), { fittedFluorescents = true, lights = 18, lightBrightness = 1.0 })
	api.roomDoor(ctx, info)
	local m, rng = info.model, Random.new(ctx.seed + 67)
	info.maxTime = 170
	local carrier = part(m, V(1, 1, 1), origin * CF(0, 9, -48), BEIGE, PLASTIC, { transparency = 1, shadow = false })
	api.loopSound(carrier, "AirHum", 0.75, 1, 42) -- close to the door you hear it; deeper in, nothing
	carpetMark(m, origin * CF(0, 0, 24), 7, 18, rgb(196, 182, 124))
	local _, side = api.door(m, origin * CF(8, 0, 10) * A(0, 90, 0), { name = "SideDoor", plate = "118", color = rgb(132, 104, 72) })
	api.prompt(side, "Open", "Door", 0.35, 7).Triggered:Connect(function(player)
		api.playSound(side, "Knock", 0.4, 1.3)
		remotes.Notice:FireClient(player, "Anomaly", "LOCKED", "you can hear your own breathing better here", 2)
	end)
	local _, far = api.door(m, origin * CF(0, 0, 55) * A(0, 0, 0), { name = "FarDoor", plate = "EXIT?", color = rgb(108, 98, 80) })
	api.prompt(far, "Open", "Door", 0.35, 7).Triggered:Connect(function(player)
		api.playSound(far, "DoorCreak", 0.6, 0.8)
		remotes.Notice:FireClient(player, "Anomaly", "IT OPENS ONTO THE SAME HALL", "you are standing where you started", 2.6)
		api.leave(player, false)
	end)
	local clicker = part(m, V(1, 1, 1), origin * CF(0, 11, 34), BEIGE, PLASTIC, { transparency = 1, shadow = false })
	task.spawn(function()
		while true do
			task.wait(rng:NextNumber(14, 34))
			if api.occupants(info) > 0 then
				api.playSound(clicker, "Flicker", 0.32, rng:NextNumber(1.5, 1.9))
			end
		end
	end)
	-- a faint phone ringing far away, and (once per run per player) someone at the far end
	local farEnd = part(m, V(1, 1, 1), origin * CF(0, 6, 52), BEIGE, PLASTIC, { transparency = 1, shadow = false })
	local seenFar = {} -- [Player] = true, cleared on level restart
	local function hallLocal(player)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if not root then
			return nil
		end
		local rel = origin:PointToObjectSpace(root.Position)
		if math.abs(rel.X) < 8 and rel.Y > -3 and rel.Y < 12 and math.abs(rel.Z) < 55 then
			return rel
		end
		return nil
	end
	task.spawn(function()
		local nextRing = os.clock() + rng:NextNumber(45, 90)
		while true do
			task.wait(1)
			local anyone = false
			for _, player in Players:GetPlayers() do
				local rel = hallLocal(player)
				if rel then
					anyone = true
					if not seenFar[player] and rel.Z > 18 and rel.Z < 40 then
						seenFar[player] = true
						local floorAt = (origin * CF(0, 0, 50)).Position
						remotes.Observer:FireClient(player, "appear", floorAt, 5, true)
					end
				end
			end
			if os.clock() >= nextRing then
				if anyone then
					api.playSound(farEnd, "PhoneRing", 0.12, 0.9)
				end
				nextRing = os.clock() + rng:NextNumber(45, 90)
			end
		end
	end)
	info.model:SetAttribute("QuietHall", true)
	register("NullHall", info, {
		reset = function()
			table.clear(seenFar)
		end,
	})
	return info, { plate = "117-B", object = "Service corridor" }
end

----------------------------------------------------------------------
-- Waiting Area: a long sightline
----------------------------------------------------------------------

function BUILD.WaitingArea(ctx, index)
	local origin = originFor(index)
	local _, info = api.room(ctx, "WaitingArea", origin, V(26, 12, 86), { fittedFluorescents = true, lights = 1000 })
	api.roomDoor(ctx, info)
	local m, rng = info.model, Random.new(ctx.seed + 71)
	info.maxTime = 170
	-- lights only where there's a ceiling you can see: down the hall, then the waiting area
	for _, z in { -34, -18, -2 } do
		tube(m, origin * CF(0, 11.65, z) * A(0, 90, 0), 0.62, 18)
	end
	for _, spot in { { -7, 22 }, { 7, 22 }, { -7, 36 }, { 7, 36 } } do
		tube(m, origin * CF(spot[1], 11.65, spot[2]), 0.72, 20)
	end
	for _, side in { -1, 1 } do
		local block = part(m, V(7, 12, 57), origin * CF(side * 9.5, 6, -14.5), rgb(162, 142, 78), PLASTIC, { collide = true })
		Kit.wallpaper(block)
	end
	part(m, V(0.12, 4, 8), origin * CF(6.05, 5.6, -6), rgb(26, 28, 26), GLASS, { transparency = 0.15 })
	part(m, V(0.3, 4.4, 0.3), origin * CF(6.0, 5.6, -10.1), rgb(96, 84, 62), WOOD)
	part(m, V(0.3, 4.4, 0.3), origin * CF(6.0, 5.6, -1.9), rgb(96, 84, 62), WOOD)
	for _, y in { 3.5, 7.7 } do
		part(m, V(0.3, 0.3, 8.5), origin * CF(6.0, y, -6), rgb(96, 84, 62), WOOD)
	end
	Kit.plainChair(origin * CF(-10.5, 0, 34) * A(0, -90, 0), m, true)
	Kit.plainChair(origin * CF(-10.5, 0, 30.5) * A(0, -90, 0), m, true)
	Kit.plainChair(origin * CF(10.5, 0, 22) * A(0, 90 + rng:NextNumber(-20, 20), 0), m, true)
	deadPlant(m, origin * CF(10.8, 0, 40.6))
	sign(m, origin * CF(0, 7.6, 42.96), 12, 3.4, "PLEASE WAIT\nYOU WILL BE SEEN", { font = STENCIL, align = CENTER, valign = MIDDLE, bg = rgb(200, 192, 164) })
	Kit.papers(origin * CF(-9, 0, 26), m, 3, 1.2, rng)
	info.model:SetAttribute("ObserverSpot", (origin * CF(0, 3.2, 40)).Position)
	register("WaitingArea", info)
	return info, { plate = "WAITING", object = "Waiting area" }
end

----------------------------------------------------------------------
-- Room 214: two offices, almost identical
----------------------------------------------------------------------

local function adminOffice(ctx, at, name, second)
	local _, info = api.room(ctx, name, at, V(28, 11, 24), { fittedFluorescents = true, lights = 13, lightBrightness = 0.72 })
	local m = info.model
	local rng = Random.new(ctx.seed + 73) -- the same clutter in both
	info.maxTime = 170
	local deskCf = at * CF(-6, 0, 7)
	local _, top = Kit.desk(deskCf, m)
	Kit.plainChair(at * CF(-6, 0, 3.4) * A(0, 180, 0), m, false)
	Kit.papers(top * CF(-1.4, 0, 0.2), m, 3, 0.6, rng)
	Kit.phone(top * CF(1.8, 0, 0) * A(0, 20, 0), m)
	deskLamp(m, top * CF(0.2, 0, 0.7))
	Kit.filingCabinet(at * CF(-12.4, 0, 9.5) * A(0, -90, 0), m, false)
	sign(m, at * CF(5, 6.2, 11.96), 4.4, 5, if second then "NOVEMBER\n\nS M T W T F S\n1 2 3 4 5 6 7\n8 9 10 11 12" else "OCTOBER\n\nS M T W T F S\n1 2 3 4 5 6 7\n8 9 10 11 12", { font = MONO, bg = rgb(226, 220, 196) })
	sign(m, at * CF(0, 7.6, -11.96) * A(0, 180, 0), 3.2, 1, "ROOM 214", { font = STENCIL, align = CENTER, valign = MIDDLE })
	Kit.stain(at * CF(6, 0.03, -2), m, rng, false)
	return info -- the calendar is the one thing that differs between the two
end

function BUILD.Room214(ctx, index)
	local origin = originFor(index)
	local info = adminOffice(ctx, origin, "Room214", false)
	api.roomDoor(ctx, info)
	local twin = adminOffice(ctx, origin * CF(0, 0, 62), "Room214B", true)
	api.roomDoor(ctx, twin) -- its way back goes to the same corridor (see below)
	info.companion = twin.model
	local function way(from, to, x)
		innerDoor(from, from.origin * CF(x, 0, 12), "214", function()
			return to.entry
		end)
	end
	way(info, twin, 8)
	way(twin, info, 8)
	register("Room214", info)
	return info, { plate = "214", object = "Office" }
end

----------------------------------------------------------------------
-- Listening Room: an empty office (the music is on the client, at low sanity)
----------------------------------------------------------------------

function BUILD.ListeningRoom(ctx, index)
	local origin = originFor(index)
	local _, info = api.room(ctx, "ListeningRoom", origin, V(24, 11, 28), { fittedFluorescents = true, lights = 13, lightBrightness = 0.72 })
	api.roomDoor(ctx, info)
	local m, rng = info.model, Random.new(ctx.seed + 79)
	info.maxTime = 150
	local _, top = Kit.desk(origin * CF(-6, 0, 10), m)
	Kit.papers(top * CF(1, 0, 0), m, 2, 0.5, rng)
	Kit.filingCabinet(origin * CF(10.2, 0, 11) * A(0, 90, 0), m, false)
	part(m, V(2.8, 5.6, 2.8), origin * CF(10.2, 2.8, 11), rgb(190, 186, 166), FABRIC)
	carpetMark(m, origin * CF(0, 0, 2), 3.4, 3.4, rgb(200, 186, 130))
	local grille = part(m, V(3.2, 2.4, 0.12), origin * CF(0, 8.2, 13.92), rgb(88, 84, 72), METAL)
	for i = 0, 6 do
		part(m, V(2.8, 0.09, 0.04), grille.CFrame * CF(0, -0.95 + i * 0.32, -0.08), rgb(30, 30, 26), PLASTIC, { shadow = false })
	end
	info.model:SetAttribute("ListeningRoom", true)
	info.model:SetAttribute("GrillePosition", grille.Position)
	register("ListeningRoom", info)
	return info, { plate = "212", object = "Office" }
end

----------------------------------------------------------------------
-- PA Closet
----------------------------------------------------------------------

function BUILD.PACloset(ctx, index)
	local origin = originFor(index)
	local _, info = api.room(ctx, "PACloset", origin, V(24, 11, 22), { fittedFluorescents = true, lights = 13, concrete = true, wallColor = rgb(126, 124, 112), floorColor = rgb(104, 102, 94), ceilingColor = rgb(100, 98, 90), lightBrightness = 0.85, lightColor = rgb(255, 240, 205) })
	api.roomDoor(ctx, info, { color = rgb(96, 98, 92) })
	local m, rng = info.model, Random.new(ctx.seed + 83)
	info.maxTime = 150
	local rack = origin * CF(0, 0, 9.4)
	part(m, V(7, 6.4, 2.2), rack * CF(0, 3.2, 0), rgb(66, 66, 62), METAL, { collide = true })
	for row = 0, 2 do
		part(m, V(6.4, 1.5, 0.08), rack * CF(0, 1.4 + row * 1.9, -1.13), rgb(40, 40, 38), PLASTIC)
		for col = 0, 3 do
			part(m, V(0.5, 0.5, 0.26), rack * CF(-2.2 + col * 1.5, 1.4 + row * 1.9, -1.2) * A(0, 90, 0), rgb(190, 186, 170), METAL, { shape = Enum.PartType.Cylinder })
		end
		part(m, V(0.18, 0.18, 0.06), rack * CF(2.9, 1.9 + row * 1.9, -1.2), if row == 1 then rgb(255, 120, 70) else rgb(90, 40, 30), if row == 1 then NEON else PLASTIC, { shadow = false })
	end
	local _, top = Kit.desk(origin * CF(-6, 0, -1) * A(0, -90, 0), m)
	deskLamp(m, top * CF(1.6, 0, 0.4), 0.6)
	Kit.plainChair(origin * CF(-2.6, 0, -1) * A(0, 90 + rng:NextNumber(-20, 20), 0), m, false)
	local mic = part(m, V(0.9, 0.2, 0.9), top * CF(-0.2, 0.1, -0.1), rgb(46, 46, 44), METAL, { query = true, name = "Mic" })
	part(m, V(0.12, 1.3, 0.12), mic.CFrame * CF(0, 0.7, 0) * A(14, 0, 0), rgb(90, 90, 86), METAL)
	part(m, V(0.4, 0.5, 0.4), mic.CFrame * CF(0, 1.45, -0.16), rgb(30, 30, 28), METAL)
	sign(m, origin * CF(11.96, 6, 0) * A(0, 90, 0), 7, 6, "PUBLIC ADDRESS\nHold to speak.\nDo not read the old cards.\nIf the board speaks without you, log the time.", { bg = rgb(196, 190, 160) })
	Kit.papers(top * CF(-1.2, 0, 0.8), m, 3, 0.5, rng)
	local cooldownUntil, stale = 0, 1
	api.prompt(mic, "Make announcement", "PA microphone", 0.6, 7).Triggered:Connect(function(player)
		local _, root = api.living(player)
		if not root or (root.Position - mic.Position).Magnitude > 11 then
			return
		end
		if os.clock() < cooldownUntil then
			remotes.Notice:FireClient(player, "Anomaly", "THE AMPLIFIER IS WARMING UP", "give it a minute", 2)
			return
		end
		local powered = exitFacts()
		if not powered then
			remotes.Notice:FireClient(player,"Anomaly","AMPLIFIER HAS NO POWER","Main breaker in Maintenance, sector " .. (level0:GetAttribute("MaintenanceSector") or "?"),3)
			return
		end
		local line
		if rng:NextNumber() < 0.5 then
			line = if powered then "FACILITIES NOTICE. THE EXIT CIRCUIT IS LIVE. KNOCK BEFORE YOU OPERATE ANY RELEASE." else "FACILITIES NOTICE. THE EXIT CIRCUIT HAS NO POWER. MAIN BREAKER IS IN MAINTENANCE, SECTOR {MSECTOR}."
		else
			line = Lore.Broadcast[stale]
			stale = stale % #Lore.Broadcast + 1
		end
		local broadcast = events:FindFirstChild("MicrophoneBroadcast")
		if broadcast and broadcast:Invoke(Lore.fill(line, ctx.vars)) then
			cooldownUntil = os.clock() + 55
			api.playSound(mic, "Buzz", 0.5, 1.4)
		else
			remotes.Notice:FireClient(player,"Anomaly","CHANNEL BUSY","Try again when the line is quiet.",2)
		end
	end)
	register("PACloset", info)
	return info, { plate = "P.A.", object = "PA closet", color = rgb(96, 98, 92), material = METAL }
end

----------------------------------------------------------------------
-- Secret rooms: doors that weren't there before the blackout
----------------------------------------------------------------------
-- A door turns up on a hallway wall during a blackout's fade, where nobody can see it happen, and
-- stays until the next one. DORMANT > REVEALING > OPEN > CLOSING_PENDING > CLOSED. It only goes
-- away in a fade with nobody inside, so the way back always works and it never vanishes in view. One is open at a time, counting the
-- mailroom (Level0DeadLetter), and none appear while the exit motor is running.

local secrets = {}
local nextSecret = 0
local secretRng = Random.new()

local function secretOrigin(index)
	return CF(ANNEX_X + index * STEP, ANNEX_Y, 2100)
end

local function buildWetCloset(ctx, index)
	local origin = secretOrigin(index)
	local _, info = api.room(ctx, "WetCloset", origin, V(24, 11, 20), { fittedFluorescents = true, lights = 1000, floorColor = rgb(112, 100, 60), wallColor = rgb(146, 128, 74) })
	api.roomDoor(ctx, info)
	local m, rng = info.model, Random.new(ctx.seed + 89)
	info.maxTime = 120
	tube(m, origin * CF(0, 10.65, 1), 0.58, 20)
	part(m, V(11, 0.02, 7), origin * CF(3, 0.03, 1), rgb(58, 56, 40), PLASTIC, { transparency = 0.35, reflectance = 0.22, shadow = false })
	for _, spot in { { -7, -4 }, { 8, 3 }, { -3, 6 } } do
		Kit.stain(origin * CF(spot[1], 0.03, spot[2]), m, rng, true)
	end
	shelf(m, origin * CF(0, 0, 8.7), 14, 2, rng)
	Kit.bucket(origin * CF(-8, 0, 5.6), m)
	part(m, V(0.16, 6.4, 0.16), origin * CF(-9.7, 3.2, 8.2) * A(-9, 0, 7), rgb(150, 120, 80), WOOD)
	part(m, V(1.7, 0.5, 1.2), origin * CF(-9.3, 0.25, 7.7), rgb(176, 170, 146), FABRIC)
	Kit.wetFloorSign(origin * CF(6, 0, -4) * A(0, 30, 0), m)
	Kit.box(origin * CF(8.5, 0, 5.6), m, V(2.4, 1.5, 2.2), true)
	waterBottle(m, origin * CF(8.5, 1.53, 5.6))
	Kit.box(origin * CF(-2.2, 0, 5.4), m, V(2.6, 1.2, 2.1), true)
	fileDocument(ctx, "x7", origin * CF(-2.2, 1.23, 5.4))
	local carrier = part(m, V(1, 1, 1), origin * CF(3, 9, 2), BEIGE, PLASTIC, { transparency = 1, shadow = false })
	api.loopSound(carrier, "Drip", 0.35, 1, 26)
	return { info = info, plate = "JANITOR", object = "Closet", color = rgb(116, 108, 84), ctx = ctx, state = "DORMANT" }
end

local function buildPhoneCubicle(ctx, index)
	local origin = secretOrigin(index)
	local _, info = api.room(ctx, "PhoneCubicle", origin, V(18, 11, 16), { fittedFluorescents = true, lights = 1000 })
	api.roomDoor(ctx, info)
	local m, rng = info.model, Random.new(ctx.seed + 97)
	info.maxTime = 120
	tube(m, origin * CF(0, 10.65, 1), 0.55, 18)
	partition(m, origin * CF(-6.5, 0, 3.5) * A(0, 90, 0), 7.5, 5)
	partition(m, origin * CF(6.5, 0, 3.5) * A(0, 90, 0), 7.5, 5)
	local _, top = Kit.desk(origin * CF(0, 0, 5.9), m)
	Kit.plainChair(origin * CF(0.3, 0, 2.4) * A(0, 180 + rng:NextNumber(-20, 20), 0), m, false)
	Kit.papers(top * CF(-2.1, 0, 0.2), m, 2, 0.4, rng)
	local _, base = Kit.phone(top * CF(1.3, 0, 0) * A(0, 200, 0), m)
	sign(m, origin * CF(0, 6.6, 7.96), 6.4, 3.2, "EXTENSION 0\nIF IT RINGS, ANSWER IT.\nIF IT DOESN'T, LEAVE.", { font = MONO })
	local ring = api.loopSound(base, "PhoneRing", 0.7, 1, 46)
	if ring then
		ring:Stop()
	end
	local answer = api.prompt(base, "Answer", "Telephone", 0.2, 7)
	answer.Enabled = false
	local ringing, answered, token = false, false, 0
	local function stopRing()
		ringing = false
		token += 1
		answer.Enabled = false
		if ring then
			ring:Stop()
		end
	end
	-- it starts ringing as you walk in, and the hallway can hear it
	info.beforeEnter = function()
		if ringing or answered then
			return
		end
		ringing = true
		token += 1
		local mine = token
		answer.Enabled = true
		if ring then
			ring:Play()
		end
		local front = info.portal and info.portal.front
		if front then
			events.Noise:Fire(front.Position, 40, nil)
		end
		task.delay(24, function()
			if token == mine then
				stopRing()
			end
		end)
	end
	-- a true hint from the live values, never a different code or exit
	answer.Triggered:Connect(function(player)
		local _, root = api.living(player)
		if not ringing or not root or (root.Position - base.Position).Magnitude > 11 then
			return
		end
		answered = true
		stopRing()
		local powered, clues = exitFacts()
		local fault = powered and clues and (if rng:NextNumber() < 0.5 then clues.boardFault else clues.terminalFault)
		local line = if fault
			then ("Facilities. The release in sector %s is wired to nothing. Don't spend your thirty seconds on it."):format(fault)
			else "Facilities. The panel you want is in sector {MSECTOR}. Nothing opens until someone throws that breaker."
		remotes.Terminal:FireClient(player, { phone = Lore.fill(line, ctx.vars), header = "EXTENSION 0" })
		events.Objective:Fire("phone", player)
	end)
	return {
		info = info, plate = "EXT. 0", object = "Office", color = rgb(124, 112, 88), ctx = ctx, state = "DORMANT",
		refresh = function()
			answered = false
			stopRing()
		end,
	}
end

local function setSecretState(secret, state)
	secret.state = state
	if secret.portal then
		secret.portal.model:SetAttribute("State", state)
		secret.portal.prompt.Enabled = state == "OPEN"
	end
end

local function closeSecret(secret)
	if secret.portal then
		secret.portal.model:Destroy()
		secret.portal = nil
	end
	secret.info.portal = nil
	secret.state = "CLOSED"
end

local function openSecret(secret, living, seen)
	local ctx = secret.ctx
	local base = nil
	for _ = 1, 6 do
		local spot = Placement.wallSpot({ width = 6, depth = 0.8, height = 10, front = 10, clear = 16, tries = 16 })
		if spot and not Placement.promptNear(spot.Position + V(0, 3, 0), 14) and not seen({ spot.Position + V(0, 4.5, 0) }, living) then
			base = spot
			break
		end
	end
	if not base then
		return false
	end
	local face = base * CF(0, 0, 0.4)
	local model, leaf = api.door(ctx.props, face, { name = "SecretDoor", plate = secret.plate, color = secret.color })
	model:SetAttribute("Room", secret.info.model.Name)
	-- the wallpaper around it doesn't quite match, and the carpet in front is cleaner
	local border = rgb(206, 190, 130)
	for _, side in { -1, 1 } do
		part(model, V(0.5, 9.2, 0.04), face * CF(side * 2.8, 4.6, -0.02), border, PLASTIC, { transparency = 0.35, shadow = false })
	end
	part(model, V(6.1, 0.5, 0.04), face * CF(0, 9.2, -0.02), border, PLASTIC, { transparency = 0.35, shadow = false })
	carpetMark(model, face * CF(0, 0.02, -2.6), 5, 5)
	local portal = { model = model, leaf = leaf, room = secret.info, front = face * CF(0, 3.5, -5) }
	portal.prompt = api.prompt(leaf, "Open", secret.object, 0.35, 7, "DoorPrompt")
	portal.prompt.Triggered:Connect(function(player)
		if secret.state == "OPEN" then
			api.enter(player, portal)
		end
	end)
	secret.portal = portal
	secret.info.portal = portal
	secret.info.sector = Lore.sector(base.Position)
	setSecretState(secret, "REVEALING")
	task.delay(0.8, function()
		if secret.state == "REVEALING" then
			setSecretState(secret, "OPEN")
		end
	end)
	return true
end

local function secretsOnBlackout(count, living, seen)
	for _, secret in secrets do
		if (secret.state == "OPEN" or secret.state == "REVEALING") and secret.openedOn ~= count then
			setSecretState(secret, "CLOSING_PENDING")
		end
		if secret.state == "CLOSING_PENDING" and api.occupants(secret.info) == 0 and not seen({secret.portal.leaf.Position}, living) then
			closeSecret(secret)
		end
	end
	local exitState = level0:GetAttribute("ExitState")
	if #secrets == 0 or exitState == "OPENING" or exitState == "OPEN" then
		return
	end
	for _, secret in secrets do
		if secret.state ~= "DORMANT" and secret.state ~= "CLOSED" then
			return
		end
	end
	local world = workspace:FindFirstChild("Level0World")
	local office = world and world:FindFirstChild("DeadLetterOffice")
	local mailroom = office and office:FindFirstChild("DL17")
	local mailState = mailroom and mailroom:GetAttribute("State")
	if mailState == "OPEN" or mailState == "REVEALING" or mailState == "CLOSING_PENDING" then
		return
	end
	if secretRng:NextNumber() > 0.8 then
		return
	end
	nextSecret = nextSecret % #secrets + 1
	local secret = secrets[nextSecret]
	if secret.info.model.Name == "PhoneCubicle" and (level0:GetAttribute("Sanity") or 100) > 35 then return end
	if secret.refresh then
		secret.refresh()
	end
	if openSecret(secret, living, seen) then
		secret.openedOn = count
	end
end

events.LevelRestart.Event:Connect(function()
	for _, secret in secrets do
		if secret.portal then
			setSecretState(secret, "CLOSING_PENDING")
			if api.occupants(secret.info) == 0 then
				closeSecret(secret)
			end
		end
	end
end)

function ServiceRooms.buildSecrets(ctx)
	secretRng = Random.new(ctx.seed + 113)
	for index, build in { buildWetCloset, buildPhoneCubicle } do
		local ok, result = pcall(build, ctx, index)
		if ok then
			table.insert(secrets, result)
		else
			warn("[ServiceRooms] secret room failed: " .. tostring(result))
		end
	end
	return #secrets
end

----------------------------------------------------------------------
-- Wiring
----------------------------------------------------------------------

function ServiceRooms.install(blocks)
	api = blocks
	for name, build in BUILD do
		api.BUILDERS[name] = build
	end
	for key, display in ServiceRooms.NAMES do
		api.ROOM_NAMES[key] = display
	end
end

-- Which rooms this server gets: the working core, plus a varying handful.
function ServiceRooms.pick(rng, everything)
	local chosen = table.clone(CORE)
	for _, extra in EXTRAS do
		if everything or rng:NextNumber() < extra[2] then
			table.insert(chosen, extra[1])
		end
	end
	return chosen
end

-- Called once the rooms and terminals exist.
function ServiceRooms.placeDocuments(ctx, Interactables)
	for _, spot in ctx.serviceDocs or {} do
		Interactables.placeCollectible(ctx, spot.id, spot.cf)
	end
end

-- During a blackout: rooms nobody is standing in quietly change.
function ServiceRooms.onBlackout(count, living, seen)
	local changed = 0
	for _, room in ServiceRooms.rooms do
		if room.shift and api.occupants(room.info) == 0 then
			local ok, err = pcall(room.shift, count)
			if ok then
				changed += 1
			else
				warn("[ServiceRooms] shift failed: " .. tostring(err))
			end
		end
	end
	if living and seen then
		local ok, err = pcall(secretsOnBlackout, count, living, seen)
		if not ok then
			warn("[ServiceRooms] secret door failed: " .. tostring(err))
		end
	end
	return changed
end

events.LevelRestart.Event:Connect(function()
	for _, room in ServiceRooms.rooms do
		if room.reset then
			pcall(room.reset)
		end
	end
end)

return ServiceRooms
