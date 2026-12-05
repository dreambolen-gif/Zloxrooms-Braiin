-- SITE-0 Field Operations Console (owner only). Every command is re-checked on the server.
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local player = Players.LocalPlayer
local remote = ReplicatedStorage:WaitForChild("Level0Entities"):WaitForChild("OwnerCommand")
local level0 = ReplicatedStorage:WaitForChild("Level0")

local C = {
	bg = Color3.fromRGB(15, 17, 16), panel = Color3.fromRGB(23, 26, 24), card = Color3.fromRGB(30, 34, 31),
	btn = Color3.fromRGB(40, 45, 41), hover = Color3.fromRGB(52, 58, 53), line = Color3.fromRGB(62, 66, 57),
	brass = Color3.fromRGB(206, 164, 86), teal = Color3.fromRGB(88, 204, 170), red = Color3.fromRGB(214, 88, 72),
	text = Color3.fromRGB(230, 226, 210), dim = Color3.fromRGB(140, 138, 124),
}
local SANS, SANSB, MONO = Enum.Font.Gotham, Enum.Font.GothamBold, Enum.Font.Code

local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in props do o[k] = v end
	o.Parent = parent
	return o
end
local function corner(o, r) new("UICorner", { CornerRadius = UDim.new(0, r or 6) }, o) end
local function stroke(o, color, t) return new("UIStroke", { Color = color or C.line, Thickness = t or 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, o) end
local function pad(o, a) new("UIPadding", { PaddingLeft = UDim.new(0, a), PaddingRight = UDim.new(0, a), PaddingTop = UDim.new(0, a), PaddingBottom = UDim.new(0, a) }, o) end

-- one panel only: clear any stuck copy left behind by an older/reloaded panel script
local playerGui = player:WaitForChild("PlayerGui")
for _, old in playerGui:GetChildren() do
	if old.Name == "OwnerPanel" and old:IsA("ScreenGui") then old:Destroy() end
end
UIS.MouseBehavior = Enum.MouseBehavior.Default
local gui = new("ScreenGui", { Name = "OwnerPanel", ResetOnSpawn = false, DisplayOrder = 500, IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, playerGui)
-- if this script is ever removed, take the panel with it instead of leaving it frozen on screen
script.Destroying:Connect(function() gui:Destroy() end)

local tab = new("TextButton", { Name = "Toggle", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 64), Size = UDim2.fromOffset(132, 34), BackgroundColor3 = C.bg, AutoButtonColor = false, Text = "", }, gui)
corner(tab, 6); stroke(tab, C.brass)
new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Font = SANSB, TextSize = 13, TextColor3 = C.brass, Text = "SITE-0 OPS  ·  F2" }, tab)

-- A Modal button frees the mouse in first person; the render step below keeps it free.
local root = new("TextButton", { Name = "Panel", Text = "", AutoButtonColor = false, Modal = true, Visible = false, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52), Size = UDim2.fromOffset(700, 470), BackgroundColor3 = C.bg }, gui)
corner(root, 10); stroke(root, C.line)
local scale = new("UIScale", {}, root)
local function rescale()
	local v = workspace.CurrentCamera.ViewportSize
	scale.Scale = math.clamp(math.min(v.X / 760, v.Y / 520), 0.55, 1.15)
end
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
rescale()

-- header
local header = new("Frame", { Size = UDim2.new(1, 0, 0, 58), BackgroundColor3 = C.panel }, root)
corner(header, 10)
new("Frame", { Position = UDim2.new(0, 0, 1, -10), Size = UDim2.new(1, 0, 0, 10), BackgroundColor3 = C.panel, BorderSizePixel = 0 }, header)
new("Frame", { Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = C.line, BorderSizePixel = 0 }, header)
local badge = new("Frame", { Position = UDim2.fromOffset(14, 11), Size = UDim2.fromOffset(36, 36), BackgroundColor3 = C.brass }, header)
corner(badge, 6)
new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Font = SANSB, TextSize = 15, TextColor3 = C.bg, Text = "S0" }, badge)
new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(60, 10), Size = UDim2.fromOffset(400, 20), Font = SANSB, TextSize = 16, TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left, Text = "FIELD OPERATIONS CONSOLE" }, header)
new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(60, 31), Size = UDim2.fromOffset(420, 16), Font = SANS, TextSize = 12, TextColor3 = C.dim, TextXAlignment = Enum.TextXAlignment.Left, Text = "Backrooms Research Division  ·  Level 0 deployment  ·  Director access" }, header)
local chip = new("Frame", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -54, 0.5, 0), Size = UDim2.fromOffset(112, 24), BackgroundColor3 = C.bg }, header)
corner(chip, 12); stroke(chip, C.teal)
new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Font = SANSB, TextSize = 11, TextColor3 = C.teal, Text = "● CLEARANCE 5" }, chip)
local close = new("TextButton", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.fromOffset(28, 28), BackgroundColor3 = C.btn, AutoButtonColor = false, Font = SANSB, TextSize = 14, TextColor3 = C.dim, Text = "X" }, header)
corner(close, 6)

-- sidebar
local side = new("Frame", { Position = UDim2.fromOffset(0, 59), Size = UDim2.new(0, 168, 1, -59 - 34), BackgroundColor3 = C.panel, BorderSizePixel = 0 }, root)
new("Frame", { Position = UDim2.fromOffset(168, 59), Size = UDim2.new(0, 1, 1, -93), BackgroundColor3 = C.line, BorderSizePixel = 0 }, root)
pad(side, 10)
new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, side)

local content = new("Frame", { Position = UDim2.fromOffset(169, 59), Size = UDim2.new(1, -169, 1, -59 - 34), BackgroundTransparency = 1, ClipsDescendants = true }, root)

-- footer log
local footer = new("Frame", { Position = UDim2.new(0, 0, 1, -34), Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = C.panel }, root)
corner(footer, 10)
new("Frame", { Size = UDim2.new(1, 0, 0, 10), BackgroundColor3 = C.panel, BorderSizePixel = 0 }, footer)
new("Frame", { Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = C.line, BorderSizePixel = 0 }, footer)
local dot = new("Frame", { Position = UDim2.fromOffset(14, 13), Size = UDim2.fromOffset(8, 8), BackgroundColor3 = C.teal }, footer)
corner(dot, 4)
local status = new("TextLabel", { Name = "Status", BackgroundTransparency = 1, Position = UDim2.fromOffset(30, 0), Size = UDim2.new(1, -150, 1, 0), Font = MONO, TextSize = 13, TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Text = "> CONSOLE READY" }, footer)
local clock = new("TextLabel", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 0), Size = UDim2.fromOffset(130, 34), Font = MONO, TextSize = 12, TextColor3 = C.dim, TextXAlignment = Enum.TextXAlignment.Right, Text = "" }, footer)
task.spawn(function()
	while gui.Parent do
		clock.Text = os.date("!%H:%M:%S") .. " UTC"
		task.wait(1)
	end
end)

local function say(ok, text)
	dot.BackgroundColor3 = if ok then C.teal else C.red
	status.TextColor3 = if ok then C.text else C.red
	status.Text = "> " .. tostring(text or (ok and "done" or "failed")):upper()
end

-- building blocks
local function hoverable(b, base, over)
	b.MouseEnter:Connect(function() TweenService:Create(b, TweenInfo.new(0.12), { BackgroundColor3 = over }):Play() end)
	b.MouseLeave:Connect(function() TweenService:Create(b, TweenInfo.new(0.12), { BackgroundColor3 = base }):Play() end)
end
local function actionButton(parent, label, tone, fn)
	local base = if tone == "red" then Color3.fromRGB(70, 34, 30) elseif tone == "teal" then Color3.fromRGB(28, 66, 56) else C.btn
	local over = if tone == "red" then Color3.fromRGB(96, 42, 36) elseif tone == "teal" then Color3.fromRGB(36, 88, 74) else C.hover
	local b = new("TextButton", { BackgroundColor3 = base, AutoButtonColor = false, Font = SANS, TextSize = 13, TextColor3 = C.text, Text = label, TextTruncate = Enum.TextTruncate.AtEnd }, parent)
	corner(b, 6)
	stroke(b, if tone == "red" then C.red elseif tone == "teal" then C.teal else C.line).Transparency = if tone then 0.35 else 0.4
	hoverable(b, base, over)
	b.Activated:Connect(function() task.spawn(fn, b) end)
	return b
end
local function run(...)
	local args = { ... }
	return function()
		say(true, "transmitting " .. tostring(args[2] or args[1]) .. "...")
		local ok, a, c = pcall(function() return remote:InvokeServer(table.unpack(args)) end)
		if ok then say(a, c) else say(false, a) end
	end
end

local pages, navs = {}, {}
local function page(name, glyph, order)
	local p = new("ScrollingFrame", { Name = name, Visible = false, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4, ScrollBarImageColor3 = C.brass, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new() }, content)
	pad(p, 14)
	new("UIListLayout", { Padding = UDim.new(0, 12), SortOrder = Enum.SortOrder.LayoutOrder }, p)
	local n = new("TextButton", { LayoutOrder = order, Size = UDim2.new(1, 0, 0, 38), BackgroundColor3 = C.panel, AutoButtonColor = false, Text = "" }, side)
	corner(n, 6)
	local bar = new("Frame", { Position = UDim2.fromOffset(0, 8), Size = UDim2.fromOffset(3, 22), BackgroundColor3 = C.teal, Visible = false }, n)
	corner(bar, 2)
	local lbl = new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -14, 1, 0), Font = SANS, TextSize = 14, TextColor3 = C.dim, TextXAlignment = Enum.TextXAlignment.Left, Text = glyph .. "   " .. name }, n)
	pages[name] = p
	navs[name] = { button = n, bar = bar, label = lbl }
	n.Activated:Connect(function()
		for k, v in pages do
			v.Visible = k == name
			navs[k].bar.Visible = k == name
			navs[k].label.TextColor3 = if k == name then C.text else C.dim
			navs[k].label.Font = if k == name then SANSB else SANS
			navs[k].button.BackgroundColor3 = if k == name then C.card else C.panel
		end
	end)
	return p
end
local cardOrder = 0
local function card(parent, title, subtitle)
	cardOrder += 1
	local f = new("Frame", { LayoutOrder = cardOrder, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = C.card }, parent)
	corner(f, 8); stroke(f, C.line).Transparency = 0.3
	pad(f, 12)
	new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, f)
	local head = new("Frame", { LayoutOrder = 0, Size = UDim2.new(1, 0, 0, if subtitle then 34 else 18), BackgroundTransparency = 1 }, f)
	new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 18), Font = SANSB, TextSize = 14, TextColor3 = C.brass, TextXAlignment = Enum.TextXAlignment.Left, Text = title }, head)
	if subtitle then
		new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 19), Size = UDim2.new(1, 0, 0, 15), Font = SANS, TextSize = 11, TextColor3 = C.dim, TextXAlignment = Enum.TextXAlignment.Left, Text = subtitle }, head)
	end
	return f
end
local rowOrder = 0
local function grid(parent, cols, height)
	rowOrder += 1
	local g = new("Frame", { LayoutOrder = rowOrder, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, parent)
	new("UIGridLayout", { CellSize = UDim2.new(1 / cols, -6, 0, height or 32), CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.LayoutOrder }, g)
	return g
end
local function segmented(parent, label, options, onPick)
	rowOrder += 1
	local row = new("Frame", { LayoutOrder = rowOrder, Size = UDim2.new(1, 0, 0, 30), BackgroundTransparency = 1 }, parent)
	new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.new(0, 90, 1, 0), Font = SANS, TextSize = 12, TextColor3 = C.dim, TextXAlignment = Enum.TextXAlignment.Left, Text = label }, row)
	local track = new("Frame", { Position = UDim2.fromOffset(92, 0), Size = UDim2.new(1, -92, 1, 0), BackgroundColor3 = C.bg }, row)
	corner(track, 6); stroke(track, C.line).Transparency = 0.4
	pad(track, 3)
	new("UIGridLayout", { CellSize = UDim2.new(1 / #options, -3, 1, 0), CellPadding = UDim2.fromOffset(3, 0), SortOrder = Enum.SortOrder.LayoutOrder }, track)
	local buttons = {}
	local function pick(i)
		for j, b in buttons do
			b.BackgroundColor3 = if j == i then Color3.fromRGB(28, 66, 56) else C.bg
			b.TextColor3 = if j == i then C.teal else C.dim
			b.Font = if j == i then SANSB else SANS
		end
		onPick(options[i][2])
	end
	for i, o in options do
		local b = new("TextButton", { LayoutOrder = i, AutoButtonColor = false, BackgroundColor3 = C.bg, Font = SANS, TextSize = 12, TextColor3 = C.dim, Text = o[1] }, track)
		corner(b, 4)
		buttons[i] = b
		b.Activated:Connect(function() pick(i) end)
	end
	pick(1)
end

-- ENTITIES
local entities = page("Entities", "◈", 1)
local size, near = "normal", true
local w = card(entities, "BLACK WANDERER", "Specimen W-1 · one active at a time · spawns facing you")
segmented(w, "Size class", { { "NORMAL", "normal" }, { "TALL", "tall" }, { "ROOM", "room" } }, function(v) size = v end)
segmented(w, "Deploy", { { "NEAR ME", true }, { "NATURAL", false } }, function(v) near = v end)
local g = grid(w, 2, 34)
for _, row in { { "Passive  ·  30% scare", "passive" }, { "Disappearing", "vanish" }, { "Weeping angel", "angel" }, { "Hostile", "hostile", "red" } } do
	actionButton(g, row[1], row[3], function()
		run("wanderer", row[2], size, near)()
	end)
end
actionButton(grid(w, 1, 30), "Recall Wanderer", nil, run("wanderer", "clear"))
local m = card(entities, "MIMIC WANDERER", "Wears a teammate's face · absorbs on contact")
g = grid(m, 2, 34)
actionButton(g, "Deploy mimic", "teal", run("flag", "mimic"))
actionButton(g, "Force attack", "red", run("mimicAttack"))

-- HALLUCINATIONS
local hall = page("Hallucinations", "◐", 2)
local everyone = false
local hc = card(hall, "PERCEPTION EVENTS", "Only me plays on your screen · everyone affects the whole server")
segmented(hc, "Target", { { "ONLY ME", false }, { "EVERYONE", true } }, function(v) everyone = v end)
actionButton(grid(hc, 1, 34), "Phantom maze  ·  whole map turns into a maze", "teal", function()
	if everyone then
		run("troll", "ALL", "phantommaze")()
	else
		player:SetAttribute("PhantomMazeTest", true)
		say(true, "phantom maze · local")
	end
end)
actionButton(grid(hc, 1, 34), "Weeping rooms  ·  walls shift when you look away (30 s)", "teal", function()
	if everyone then
		run("troll", "ALL", "weepingrooms")()
	else
		player:SetAttribute("WeepingRoomsTest", true)
		say(true, "weeping rooms · local")
	end
end)
local count = 0
g = grid(hc, 3, 30)
for _, kind in { "WallSmile", "SmileCluster", "Watcher", "Follower", "Peeker", "Crawler", "Shadow", "FakeExit", "WallText", "LightOut", "Whisper", "Footsteps", "Knock", "Scream", "Growl", "FakeChase", "Face", "DistantFigure", "DoorwayCrosser", "BehindYou", "MovedObject", "PhantomDoor", "OwnDouble", "FalseBlackout", "MissingTeammate", "WallShift", "DistantLightsOut", "Distortion", "EmptyRoomSound", "FalseTeammate" } do
	local label = kind:gsub("(%l)(%u)", "%1 %2")
	actionButton(g, label, if kind:find("Smile") then "teal" else nil, function()
		if everyone then
			run("hallucination", kind)()
		else
			count += 1
			level0:SetAttribute("DebugHallucination", kind .. "#local" .. count)
			say(true, label .. " · local")
		end
	end)
end

-- FACILITY
local fac = page("Facility", "▣", 3)
local power = card(fac, "POWER GRID", "Site-wide · affects every player")
g = grid(power, 3, 34)
actionButton(g, "Blackout", "red", run("flag", "blackout"))
actionButton(g, "Long blackout", "red", run("flag", "longblackout"))
actionButton(g, "Restore power", "teal", run("flag", "power"))
actionButton(g, "Start exit motor", nil, run("flag", "motor"))
local ev = card(fac, "SITE EVENTS")
g = grid(ev, 3, 34)
actionButton(g, "Sanity episode", nil, run("episode"))
for _, e in { { "PA announcement", "PA" }, { "Silence", "Silence" }, { "Wave", "Wave" }, { "Time skip", "TimeSkip" }, { "Observer", "Observer" } } do
	actionButton(g, e[1], nil, run("atmosphere", e[2]))
end

-- PERSONNEL
local per = page("Personnel", "◉", 4)
local san = card(per, "SANITY CONTROL", "Shared by the whole server")
g = grid(san, 4, 34)
actionButton(g, "−25", nil, run("sanity", -25))
actionButton(g, "+25", nil, run("sanity", 25))
actionButton(g, "Drain to 0", "red", run("sanity", -100))
actionButton(g, "Restore", "teal", run("sanity", 100))
local life = card(per, "OPERATIVE")
g = grid(life, 2, 34)
actionButton(g, "Issue me a life", "teal", run("life"))
actionButton(g, "Freeze / release Scrap", nil, run("freezeScrap"))

-- DIRECTOR (targets, asylum, morphs, invisibility, tracking)
local dir = page("Director", "◆", 0)
local target = "ALL"
local tc = card(dir, "TARGET", "Effects below go to this person · ALL means everyone except you")
local tg = grid(tc, 1, 34)
local targetButton
targetButton = actionButton(tg, "TARGET:  ALL PLAYERS  >", "teal", function()
	local others = { "ALL" }
	for _, p in Players:GetPlayers() do
		if p ~= player then table.insert(others, p.Name) end
	end
	table.insert(others, "ME")
	local idx = table.find(others, target) or 0
	target = others[idx % #others + 1]
	targetButton.Text = "TARGET:  " .. (if target == "ALL" then "ALL PLAYERS" elseif target == "ME" then "MYSELF" else target:upper()) .. "  >"
	say(true, "target: " .. target)
end)
local function troll(kind, arg)
	return function() run("troll", target, kind, arg)() end
end

local asy = card(dir, "ASYLUM WARD", "Blender-built ward far outside the map · 75 s stay or leave by the door")
g = grid(asy, 3, 34)
actionButton(g, "Commit target", "red", troll("asylum"))
actionButton(g, "Release target", "teal", troll("unasylum"))
actionButton(g, "Release everyone", nil, run("asylumAll", "return"))

local xm = card(dir, "THE TREE", "Noclip under the turning Christmas tree · wakes after 60 s or by the door")
g = grid(xm, 2, 34)
actionButton(g, "Noclip target", "red", troll("xmas"))
actionButton(g, "Wake target", "teal", troll("xmasreturn"))

local secret = card(dir, "SECRET ROOMS", "Explore the room and find its exit door")
g = grid(secret, 2, 34)
actionButton(g, "Visit Skylight Court", "teal", run("secret", "ME", "SkylightCourt"))
actionButton(g, "Visit Empty Office", "teal", run("secret", "ME", "EmptyOffice"))
actionButton(g, "Send target to a room", nil, function() run("secret", target, "random")() end)
actionButton(g, "Place a stray door", nil, run("secret", "ME", "door"))
actionButton(g, "Return me", nil, run("secret", "ME", "returnToMap"))
actionButton(g, "Return target", nil, function() run("secret", target, "returnToMap")() end)

local wr = card(dir, "WEEPING ROOMS", "Target's hallways shift whenever they look away · 30 s · only they see it")
g = grid(wr, 2, 34)
actionButton(g, "Start on target", "teal", troll("weepingrooms"))
actionButton(g, "Stop on target", nil, troll("weepingstop"))

local tr = card(dir, "PSYCHOLOGICAL OPERATIONS", "Plays only on the target's screen")
g = grid(tr, 3, 32)
actionButton(g, "Jumpscare", "red", troll("jumpscare"))
actionButton(g, "Phantom room", "teal", troll("phantom"))
actionButton(g, "Phantom maze", "teal", troll("phantommaze"))
actionButton(g, "Sanity episode", nil, troll("episode"))
for _, h in { { "Knock on door", "Knock" }, { "Phantom door", "PhantomDoor" }, { "Lights out", "LightOut" }, { "Far lights die", "DistantLightsOut" }, { "Whisper", "Whisper" }, { "Behind you", "BehindYou" }, { "Footsteps", "Footsteps" }, { "Scream", "Scream" }, { "Wall smile", "WallSmile" }, { "Fake chase", "FakeChase" }, { "False blackout", "FalseBlackout" }, { "Their double", "OwnDouble" } } do
	actionButton(g, h[1], nil, troll("halluc", h[2]))
end

local mu = card(dir, "AUDIO", "Loops on the target for up to 75 s")
g = grid(mu, 3, 32)
for _, m2 in { { "Level music", "Music" }, { "Chase music", "ChaseMusic" }, { "Drone", "Drone" }, { "Heartbeat", "Heartbeat" }, { "Whispers", "WhisperLoop" }, { "Breathing", "EerieBreath" } } do
	actionButton(g, m2[1], nil, troll("music", m2[2]))
end
actionButton(grid(mu, 1, 30), "Stop audio", "teal", troll("stopmusic"))

local me = card(dir, "DIRECTOR (YOU)", "Morph touch scares anyone within 6 studs")
g = grid(me, 3, 34)
actionButton(g, "Become Wanderer", nil, run("morph", "wanderer"))
actionButton(g, "Become tall Wanderer", nil, run("morph", "tallWanderer"))
actionButton(g, "Become Scrap", nil, run("morph", "scrap"))
actionButton(g, "Return to human", "teal", run("morph", "none"))
actionButton(g, "Toggle invisible", nil, run("invisible"))
actionButton(g, "Touch: scare / kill", "red", run("lethal"))

local cameraCard = card(dir, "DIRECTOR CAMERA", "Watch your own morph or follow the active Wanderer")
local cameraGrid = grid(cameraCard, 2, 34)
local selfCameraButton, wandererCameraButton
local toggleCamera = require(script:WaitForChild("DirectorCamera")).attach(player, function(mode)
	if not selfCameraButton or not wandererCameraButton then return end
	selfCameraButton.Text = if mode == "self" then "Third person: ON" else "Third person: OFF"
	wandererCameraButton.Text = if mode == "wanderer" then "Following Wanderer" else "Watch Wanderer"
end)
selfCameraButton = actionButton(cameraGrid, "Third person: OFF", "teal", function()
	toggleCamera("self")
end)
wandererCameraButton = actionButton(cameraGrid, "Watch Wanderer", nil, function()
	local wasFollowing = wandererCameraButton.Text == "Following Wanderer"
	if not toggleCamera("wanderer") and not wasFollowing then say(false, "Spawn a Wanderer first") end
end)

-- player tracking (only on your screen)
local tracking, trackFolder = false, nil
local function clearTracking()
	if trackFolder then trackFolder:Destroy() trackFolder = nil end
end
local function buildTracking()
	clearTracking()
	trackFolder = Instance.new("Folder")
	trackFolder.Name = "OwnerTracking"
	trackFolder.Parent = workspace.CurrentCamera
	for _, p in Players:GetPlayers() do
		if p ~= player and p.Character then
			local hl = Instance.new("Highlight")
			hl.Adornee = p.Character
			hl.FillColor = C.teal
			hl.FillTransparency = 0.75
			hl.OutlineColor = C.teal
			hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			hl.Parent = trackFolder
			local head = p.Character:FindFirstChild("Head")
			if head then
				local bb = Instance.new("BillboardGui")
				bb.Adornee = head
				bb.AlwaysOnTop = true
				bb.Size = UDim2.fromOffset(160, 34)
				bb.StudsOffset = Vector3.new(0, 2.6, 0)
				bb.Parent = trackFolder
				local t = new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Font = MONO, TextSize = 13, TextColor3 = C.teal, TextStrokeTransparency = 0.4, Text = p.Name }, bb)
				t:SetAttribute("Who", p.Name)
			end
		end
	end
end
local tk = card(dir, "PERSONNEL TRACKING", "Outlines every player through walls · only you see it")
g = grid(tk, 1, 32)
local trackButton
trackButton = actionButton(g, "Tracking: OFF", nil, function()
	tracking = not tracking
	trackButton.Text = if tracking then "Tracking: ON" else "Tracking: OFF"
	if tracking then buildTracking() else clearTracking() end
	say(true, "tracking " .. (if tracking then "on" else "off"))
end)
task.spawn(function()
	while gui.Parent do
		task.wait(2)
		if tracking then buildTracking() end
	end
end)
task.spawn(function()
	while gui.Parent do
		task.wait(0.4)
		if trackFolder then
			local me = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			for _, t in trackFolder:GetDescendants() do
				if t:IsA("TextLabel") then
					local who = Players:FindFirstChild(t:GetAttribute("Who") or "")
					local r = who and who.Character and who.Character:FindFirstChild("HumanoidRootPart")
					if me and r then t.Text = string.format("%s  ·  %dm", who.Name, math.floor((r.Position - me.Position).Magnitude / 3.57)) end
				end
			end
		end
	end
end)

navs.Entities.button:FindFirstChildWhichIsA("TextLabel")
for _, v in pages do v.Visible = false end
pages.Director.Visible = true
navs.Director.bar.Visible = true
navs.Director.label.TextColor3 = C.text
navs.Director.label.Font = SANSB
navs.Director.button.BackgroundColor3 = C.card

-- open / close
local function setOpen(open)
	root.Visible = open
	if open then
		root.Size = UDim2.fromOffset(700, 440)
		TweenService:Create(root, TweenInfo.new(0.16, Enum.EasingStyle.Quad), { Size = UDim2.fromOffset(700, 470) }):Play()
		RunService:BindToRenderStep("OwnerPanelMouse", Enum.RenderPriority.Last.Value + 5, function()
			UIS.MouseBehavior = Enum.MouseBehavior.Default
			UIS.MouseIconEnabled = true
		end)
	else
		RunService:UnbindFromRenderStep("OwnerPanelMouse")
		UIS.MouseBehavior = Enum.MouseBehavior.LockCenter
	end
end
tab.Activated:Connect(function() setOpen(not root.Visible) end)
close.Activated:Connect(function() setOpen(false) end)
UIS.InputBegan:Connect(function(input, typing)
	if not typing and input.KeyCode == Enum.KeyCode.F2 then setOpen(not root.Visible) end
end)

-- drag by the header
local dragging, dragStart, startPos
header.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging, dragStart, startPos = true, input.Position, root.Position
	end
end)
UIS.InputChanged:Connect(function(input)
	if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		local d = input.Position - dragStart
		root.Position = startPos + UDim2.fromOffset(d.X, d.Y)
	end
end)
UIS.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then dragging = false end
end)
