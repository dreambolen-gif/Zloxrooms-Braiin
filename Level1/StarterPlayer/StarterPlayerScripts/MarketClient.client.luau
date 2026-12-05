-- Market (client), Level 1: everything about MustacheSheepp0's market that isn't the story itself
-- (StoryClient does the story: tasks, dialog, the store lights and mood, the cutscene, the chase).
--
-- * Reading things: documents and notes, receipts from the registers, the freezers, odd products.
--   Every new one counts towards your DISCOVERIES. All of this is yours alone.
-- * The PA: MarketDirector's announcements as camcorder subtitles with a two-tone chime.
-- * The market reacting to the story (everyone sees the same, since it follows the shared phase):
--   the vending machine's hum, clunks and glow go from "normal" to "awake"; the sad noob and Sad
--   Bacon go quiet and strange; the security cameras start following you; the carts all turn to
--   face the vending machine and creep towards it when you aren't looking; posters and photos change.
-- * Rare market events: MarketDirector picks the shared ones (shown here from ReplicatedStorage.
--   Market's attributes); your own hallucinations are rolled here. See Market.Data.Events.
-- * The security room: swipe the staff keycard, watch the cameras (Q / E to switch, X to leave) and
--   read the night log, which knows what's coming next. The cameras show things that aren't there.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local story = ReplicatedStorage:WaitForChild("Story")
local market = ReplicatedStorage:WaitForChild("Market")
local Data = require(market:WaitForChild("Data"))
local soundFolder = story:WaitForChild("Sounds")
local refs = story:WaitForChild("Refs", 30)
local extras = workspace:WaitForChild("MarketExtras", 60)
if not extras then
	warn("[Market] MarketExtras is missing")
	return
end

local MONO = Font.new("rbxasset://fonts/families/Inconsolata.json", Enum.FontWeight.Bold)
local HAND = Font.new("rbxasset://fonts/families/IndieFlower.json")
local GOTHAM = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
local TYPEWRITER = MONO
pcall(function()
	TYPEWRITER = Font.fromEnum(Enum.Font.SpecialElite)
end)
local OSD = Color3.fromRGB(242, 242, 232)
local AMBER = Color3.fromRGB(255, 176, 64)
local RED = Color3.fromRGB(235, 44, 40)
local STATIC_IMAGE = "rbxassetid://111170376588693"
local SMOOTH = Enum.Material.SmoothPlastic
local F = 3.17
local VEND_POS = Vector3.new(153, 8, -110.5) -- the vending machine
local VEND_FRONT = Vector3.new(153, 7.5, -106.6)
local FAKE_ORIGIN = Vector3.new(0, 600, 0) -- the room camera 13 shows (it isn't in the store)
local PRODUCT_COLORS = {
	Color3.fromRGB(190, 30, 36), Color3.fromRGB(230, 170, 40), Color3.fromRGB(60, 120, 200), Color3.fromRGB(80, 150, 90),
	Color3.fromRGB(236, 230, 200), Color3.fromRGB(140, 60, 150), Color3.fromRGB(240, 120, 40), Color3.fromRGB(40, 40, 44),
}

local rng = Random.new()
local clamp, sin, exp = math.clamp, math.sin, math.exp

local function serverNow()
	return workspace:GetServerTimeNow()
end
local function phase()
	return story:GetAttribute("Phase") or "Start"
end
local function phaseIndex()
	return Data.PhaseIndex[phase()] or 1
end
local function phaseTime()
	return serverNow() - (story:GetAttribute("PhaseAt") or serverNow())
end
local function camera()
	return workspace.CurrentCamera
end
local function approach(current, target, rate, dt)
	return current + (target - current) * (1 - exp(-rate * dt))
end
local function myRoot()
	local c = player.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	local r = c and c:FindFirstChild("HumanoidRootPart")
	if h and r and h.Health > 0 then
		return r, h
	end
	return nil
end
local function npcModel(key)
	local ref = refs and refs:FindFirstChild(key)
	local m = ref and ref.Value
	if m and m.Parent == workspace then
		return m
	end
	return nil
end

----------------------------------------------------------------------
-- Sound and local props
----------------------------------------------------------------------

local function play(name, props, at)
	local template = soundFolder:FindFirstChild(name)
	if not template then
		return nil
	end
	local s = template:Clone()
	s.Looped = false
	if props then
		for k, v in props do
			s[k] = v
		end
	end
	local holder = nil
	if at then
		holder = Instance.new("Attachment")
		holder.Parent = workspace.Terrain
		holder.WorldPosition = at
		s.Parent = holder
	else
		s.Parent = SoundService
	end
	s:Play()
	task.delay(14, function()
		if holder then
			holder:Destroy()
		else
			s:Destroy()
		end
	end)
	return s
end
local function blip(name, props, at, length)
	local s = play(name, props, at)
	task.delay(length, function()
		if s then
			s:Stop()
		end
	end)
end
local function loopAt(name, at, props)
	local template = soundFolder:FindFirstChild(name)
	if not template then
		return nil
	end
	local holder = Instance.new("Attachment")
	holder.Parent = workspace.Terrain
	holder.WorldPosition = at
	local s = template:Clone()
	s.Looped = true
	s.Volume = 0
	if props then
		for k, v in props do
			s[k] = v
		end
	end
	s.Parent = holder
	s:Play()
	return s, holder
end

local localFolder = Instance.new("Folder")
localFolder.Name = "MarketLocal" -- things only you see
localFolder.Parent = workspace
local function lpart(size, cf, color, material, extra, parent)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or SMOOTH
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if extra then
		for k, v in extra do
			p[k] = v
		end
	end
	p.Parent = parent or localFolder
	return p
end
local function labelSurface(p, face, text, color, bg)
	local g = Instance.new("SurfaceGui")
	g.Face = face
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = 50
	g.Parent = p
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = if bg then 0 else 1
	t.BackgroundColor3 = bg or Color3.new()
	t.TextScaled = true
	t.TextWrapped = true
	t.FontFace = GOTHAM
	t.TextColor3 = color
	t.Text = text
	t.Parent = g
	return t
end
local function points(name, attr)
	local list = {}
	local folder = extras:FindFirstChild("Points")
	if folder then
		for _, p in folder:GetChildren() do
			if p.Name == name then
				table.insert(list, p)
			end
		end
	end
	table.sort(list, function(a, b)
		return (a:GetAttribute(attr) or 0) < (b:GetAttribute(attr) or 0)
	end)
	return list
end
local function onScreen(pos, range)
	local v, visible = camera():WorldToViewportPoint(pos)
	return visible and v.Z > 0 and v.Z < (range or 140)
end
local function hideModel(model)
	local saved = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Decal") then
			saved[d] = d.LocalTransparencyModifier
			d.LocalTransparencyModifier = 1
		end
	end
	return function()
		for d, v in saved do
			if d.Parent then
				d.LocalTransparencyModifier = v
			end
		end
	end
end
local function stillCopy(template)
	-- a lifeless copy of an NPC: anchored, no name tag, nothing to bump into
	local m = template:Clone()
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		elseif d:IsA("Humanoid") then
			d.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		elseif d:IsA("BaseScript") or d:IsA("ProximityPrompt") then
			d:Destroy()
		end
	end
	return m
end
local function standAt(model, floorPos, facing)
	local cf, size = model:GetBoundingBox()
	local above = model:GetPivot().Position.Y - (cf.Position.Y - size.Y / 2)
	local at = floorPos + Vector3.new(0, above, 0)
	model:PivotTo(CFrame.lookAt(at, Vector3.new(facing.X, at.Y, facing.Z)))
end
local function figure(at, facing, parent)
	-- something tall and black that isn't really there
	local m = Instance.new("Model")
	m.Name = "Figure"
	local base = CFrame.lookAt(at, Vector3.new(facing.X, at.Y, facing.Z))
	local BLACK = Color3.fromRGB(6, 6, 8)
	lpart(Vector3.new(2, 2.6, 1), base * CFrame.new(0, 3.4, 0), BLACK, SMOOTH, nil, m)
	lpart(Vector3.new(1.2, 1.25, 1.2), base * CFrame.new(0, 5.4, 0), BLACK, SMOOTH, nil, m)
	lpart(Vector3.new(0.6, 3.2, 0.6), base * CFrame.new(-1.3, 2.9, 0) * CFrame.Angles(0, 0, 0.06), BLACK, SMOOTH, nil, m)
	lpart(Vector3.new(0.6, 3.2, 0.6), base * CFrame.new(1.3, 2.9, 0) * CFrame.Angles(0, 0, -0.06), BLACK, SMOOTH, nil, m)
	lpart(Vector3.new(0.8, 2.2, 0.8), base * CFrame.new(-0.5, 1.1, 0), BLACK, SMOOTH, nil, m)
	lpart(Vector3.new(0.8, 2.2, 0.8), base * CFrame.new(0.5, 1.1, 0), BLACK, SMOOTH, nil, m)
	lpart(Vector3.new(0.16, 0.1, 0.05), base * CFrame.new(-0.25, 5.55, -0.61), Color3.new(1, 1, 1), Enum.Material.Neon, nil, m)
	lpart(Vector3.new(0.16, 0.1, 0.05), base * CFrame.new(0.25, 5.55, -0.61), Color3.new(1, 1, 1), Enum.Material.Neon, nil, m)
	m.Parent = parent or localFolder
	return m
end

----------------------------------------------------------------------
-- Camcorder-style text (as StoryClient and LivesClient)
----------------------------------------------------------------------

local OSD_LAYERS = {
	{ color = Color3.fromRGB(255, 50, 50), offset = 2, transparency = 0.55, z = 5 },
	{ color = Color3.fromRGB(50, 255, 255), offset = -2, transparency = 0.62, z = 5 },
	{ color = OSD, offset = 0, transparency = 0.05, z = 6 },
}
local function osdText(parent, anchor, position, size, alignment)
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = anchor
	holder.Position = position
	holder.Size = size
	holder.ZIndex = 5
	holder.Parent = parent
	local item = { holder = holder, layers = {}, main = nil, text = "" }
	for _, spec in OSD_LAYERS do
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.FontFace = MONO
		label.TextScaled = true
		label.TextColor3 = spec.color
		label.TextTransparency = spec.transparency
		label.TextStrokeTransparency = if spec.offset == 0 then 0.8 else 1
		label.TextXAlignment = alignment
		label.Size = UDim2.fromScale(1, 1)
		label.Position = UDim2.fromOffset(spec.offset, 0)
		label.ZIndex = spec.z
		label.Text = ""
		label.Parent = holder
		table.insert(item.layers, { label = label, base = spec.transparency, main = spec.offset == 0 })
		if spec.offset == 0 then
			item.main = label
		end
	end
	return item
end
local function setOsd(item, text, color)
	if item.text ~= text then
		item.text = text
		for _, layer in item.layers do
			layer.label.Text = text
		end
	end
	if color and item.main.TextColor3 ~= color then
		item.main.TextColor3 = color
	end
end
local function osdAlpha(item, alpha)
	for _, layer in item.layers do
		layer.label.TextTransparency = 1 - (1 - layer.base) * alpha
		layer.label.TextStrokeTransparency = if layer.main then 1 - 0.2 * alpha else 1
	end
end
local function screen(name, order)
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = order
	gui.Parent = playerGui
	return gui
end

local hud = screen("MarketHUD", 15)
local paTag = osdText(hud, Vector2.new(0.5, 0), UDim2.fromScale(0.5, 0.05), UDim2.fromScale(0.2, 0.022), Enum.TextXAlignment.Center)
local paLine = osdText(hud, Vector2.new(0.5, 0), UDim2.fromScale(0.5, 0.076), UDim2.fromScale(0.64, 0.03), Enum.TextXAlignment.Center)
local toastTitle = osdText(hud, Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.7), UDim2.fromScale(0.5, 0.036), Enum.TextXAlignment.Center)
local toastSub = osdText(hud, Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.738), UDim2.fromScale(0.5, 0.024), Enum.TextXAlignment.Center)
for _, item in { paTag, paLine, toastTitle, toastSub } do
	osdAlpha(item, 0)
end

local toastToken = nil
local function toast(title, sub, color)
	local token = {}
	toastToken = token
	setOsd(toastTitle, title, color or OSD)
	setOsd(toastSub, sub or "")
	task.spawn(function()
		osdAlpha(toastTitle, 1)
		osdAlpha(toastSub, 1)
		task.wait(2.4)
		for k = 1, 20 do
			if toastToken ~= token then
				return
			end
			osdAlpha(toastTitle, 1 - k / 20)
			osdAlpha(toastSub, 1 - k / 20)
			task.wait(0.04)
		end
	end)
end

----------------------------------------------------------------------
-- The PA
----------------------------------------------------------------------

local GLITCH = { "#", "%", "?", "_", "/", "0", "$" }
local function glitch(s)
	local chars = string.split(s, "")
	for _ = 1, math.min(3, #chars) do
		local i = rng:NextInteger(1, #chars)
		if chars[i] ~= " " then
			chars[i] = GLITCH[rng:NextInteger(1, #GLITCH)]
		end
	end
	return table.concat(chars)
end

local function chime()
	play("Blip", { Volume = 0.35, PlaybackSpeed = 1.25 })
	task.delay(0.32, function()
		play("Blip", { Volume = 0.35, PlaybackSpeed = 0.94 })
	end)
end

local paToken = nil
local function showPA(text, style, withChime)
	text = string.gsub(text, "{name}", player.DisplayName)
	if withChime ~= false then
		chime()
	end
	if style == "distorted" then
		blip("Static", { Volume = 0.16 }, nil, 1.6)
	end
	local token = {}
	paToken = token
	task.spawn(function()
		setOsd(paTag, "\u{25B8} KOSTCO PA", if style == "normal" then AMBER else RED)
		setOsd(paLine, "")
		osdAlpha(paTag, 1)
		osdAlpha(paLine, 1)
		task.wait(0.7)
		for i = 1, #text do
			if paToken ~= token then
				return
			end
			local shown = string.sub(text, 1, i)
			if style == "distorted" and rng:NextNumber() < 0.35 then
				shown = glitch(shown)
			end
			setOsd(paLine, shown)
			task.wait(0.03)
		end
		setOsd(paLine, text)
		task.wait(3.5 + #text * 0.025)
		for k = 1, 20 do
			if paToken ~= token then
				return
			end
			osdAlpha(paLine, 1 - k / 20)
			osdAlpha(paTag, 1 - k / 20)
			task.wait(0.04)
		end
	end)
end

market:GetAttributeChangedSignal("AnnounceAt"):Connect(function()
	if player:GetAttribute("InDimension") then
		return -- V18: the store's PA doesn't reach the dream spaces
	end
	local at = market:GetAttribute("AnnounceAt")
	local text = market:GetAttribute("AnnounceText")
	if typeof(at) == "number" and typeof(text) == "string" and serverNow() - at < 5 and phaseIndex() < 7 then
		showPA(text, market:GetAttribute("AnnounceStyle") or "normal")
	end
end)

----------------------------------------------------------------------
-- Reading things (documents, receipts, freezers, products)
----------------------------------------------------------------------

local STYLES = {
	paper = { bg = Color3.fromRGB(236, 230, 212), fg = Color3.fromRGB(40, 34, 30), font = TYPEWRITER, width = 0.36 },
	note = { bg = Color3.fromRGB(246, 240, 214), fg = Color3.fromRGB(70, 36, 36), font = HAND, width = 0.34 },
	card = { bg = Color3.fromRGB(190, 32, 40), fg = Color3.fromRGB(255, 245, 240), font = GOTHAM, width = 0.32 },
	screen = { bg = Color3.fromRGB(6, 16, 12), fg = Color3.fromRGB(120, 255, 170), font = MONO, width = 0.4 },
	receipt = { bg = Color3.fromRGB(250, 250, 244), fg = Color3.fromRGB(28, 28, 28), font = MONO, width = 0.27 },
	product = { bg = Color3.fromRGB(240, 236, 226), fg = Color3.fromRGB(30, 30, 30), font = GOTHAM, width = 0.32 },
}

local readerGui = screen("MarketReader", 35)
readerGui.Enabled = false
local shade = Instance.new("TextButton")
shade.Size = UDim2.fromScale(1, 1)
shade.BackgroundColor3 = Color3.new(0, 0, 0)
shade.BackgroundTransparency = 0.45
shade.AutoButtonColor = false
shade.Modal = true -- frees the mouse in first person while you read
shade.Text = ""
shade.Parent = readerGui
local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.48)
panel.Size = UDim2.fromScale(0.36, 0.68)
panel.BorderSizePixel = 0
panel.Parent = readerGui
do
	local limit = Instance.new("UISizeConstraint")
	limit.MinSize = Vector2.new(300, 380)
	limit.MaxSize = Vector2.new(580, 760)
	limit.Parent = panel
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = panel
end
local panelStroke = Instance.new("UIStroke")
panelStroke.Thickness = 2
panelStroke.Transparency = 0.4
panelStroke.Parent = panel
local function readerLabel(pos, size, xAlign)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Position = pos
	t.Size = size
	t.TextScaled = true
	t.TextWrapped = true
	t.TextXAlignment = xAlign
	t.TextYAlignment = Enum.TextYAlignment.Top
	t.Parent = panel
	return t
end
local titleLabel = readerLabel(UDim2.fromScale(0.07, 0.035), UDim2.fromScale(0.86, 0.07), Enum.TextXAlignment.Center)
local bodyLabel = readerLabel(UDim2.fromScale(0.07, 0.13), UDim2.fromScale(0.86, 0.76), Enum.TextXAlignment.Left)
local footLabel = readerLabel(UDim2.fromScale(0.07, 0.92), UDim2.fromScale(0.86, 0.045), Enum.TextXAlignment.Center)
do
	local c = Instance.new("UITextSizeConstraint")
	c.MaxTextSize = 21
	c.MinTextSize = 8
	c.Parent = bodyLabel
end

local discovered = {}
local discoveredCount = 0
local docOpenedAt = 0

local function showDoc(doc)
	local style = STYLES[doc.kind] or STYLES.paper
	panel.BackgroundColor3 = style.bg
	panelStroke.Color = style.fg
	panel.Size = UDim2.fromScale(style.width, 0.68)
	for _, t in { titleLabel, bodyLabel, footLabel } do
		t.TextColor3 = style.fg
		t.FontFace = style.font
	end
	footLabel.FontFace = MONO
	titleLabel.Text = doc.title or ""
	bodyLabel.Text = doc.body or ""
	footLabel.Text = string.format("click to put it down   \u{00B7}   DISCOVERIES %d / %d", discoveredCount, Data.Discoverable)
	readerGui.Enabled = true
	docOpenedAt = os.clock()
	play("Paper", { Volume = 0.5, PlaybackSpeed = rng:NextNumber(0.9, 1.15) })
end
local openFreezerAt = nil -- while a freezer is open: its door shuts when you put the panel away
local fogged = nil -- { part, transparency, color }: the freezer glass that misted up when you opened it
local function unfog()
	if fogged and fogged.part.Parent then
		TweenService:Create(fogged.part, TweenInfo.new(2.5, Enum.EasingStyle.Sine), { Transparency = fogged.transparency, Color = fogged.color }):Play()
	end
	fogged = nil
end
local function closeDoc()
	if readerGui.Enabled and openFreezerAt then
		play("Clang", { Volume = 0.3, PlaybackSpeed = 0.55, RollOffMaxDistance = 40 }, openFreezerAt)
		unfog()
	end
	openFreezerAt = nil
	readerGui.Enabled = false
end
shade.Activated:Connect(closeDoc)

local function showDocId(id)
	local doc = Data.Docs[id]
	if not doc then
		return
	end
	local body = doc.body
	if id == "UnusualReceipt" then
		-- the server fills in where the staff key was lost this run
		local spot = story:GetAttribute("LockerKeySpot")
		if spot then
			body = string.gsub(body, "%[SPOT%]", spot)
		end
	end
	local new = not discovered[id]
	if new then
		discovered[id] = true
		discoveredCount += 1
	end
	showDoc({ kind = doc.kind, title = doc.title, body = body, collectible = doc.collectible })
	if new then
		toast(if doc.collectible then "RARE FIND" else "DISCOVERY", string.format("%d of %d found", discoveredCount, Data.Discoverable), if doc.collectible then AMBER else OSD)
	end
end

-- receipts
local ghostRegister = nil -- the register an EmptyCheckout event is using
local function receiptText(index)
	local pi = phaseIndex()
	local R = Data.Receipt
	local lines = { "KOSTCO WHOLESALE #0013", string.format("REG %d     14 MAR 1971  03:14", index or 1), string.rep("-", 30) }
	if ghostRegister and ghostRegister == index then
		table.insert(lines, "CUSTOMER: (nobody)")
		table.insert(lines, "1 x " .. string.upper(player.DisplayName) .. " .... RESERVED")
		table.insert(lines, "1 x SHOPPING TIME .... EXPIRED")
	else
		local pool = table.clone(R.items)
		for _ = 1, rng:NextInteger(3, 5) do
			local item = table.remove(pool, rng:NextInteger(1, #pool))
			table.insert(lines, item .. string.rep(".", math.max(2, 24 - #item)) .. " 0.00")
		end
		if pi >= 3 then
			table.insert(lines, R.odd[rng:NextInteger(1, #R.odd)])
		end
		if pi >= 5 then
			table.insert(lines, R.hostile[rng:NextInteger(1, #R.hostile)])
		end
	end
	local character = player.Character
	if character and character:FindFirstChild("ShoppingBasket") and not (ghostRegister and ghostRegister == index) then
		-- you brought a basket: it was full of things you don't remember picking up
		for _ = 1, rng:NextInteger(3, 5) do
			local item = R.items[rng:NextInteger(1, #R.items)]
			table.insert(lines, item .. string.rep(".", math.max(2, 24 - #item)) .. " 0.00")
		end
		table.insert(lines, "BASKET ................. KEEP IT")
	end
	table.insert(lines, string.rep("-", 30))
	table.insert(lines, "MEMBER DISCOUNT ........ -100%")
	table.insert(lines, "TOTAL .................. $0.00")
	table.insert(lines, "")
	local spot = market:GetAttribute("KeycardSpot")
	if spot then
		table.insert(lines, "LOST & FOUND: 1 x STAFF KEYCARD")
		table.insert(lines, "  " .. spot)
		table.insert(lines, "")
	end
	table.insert(lines, R.footers[phase()] or "PLEASE COME AGAIN")
	return table.concat(lines, "\n")
end
local function useRegister(index, host)
	local at = host.Position
	for k = 1, rng:NextInteger(3, 6) do
		task.delay(k * 0.2, function()
			play("Blip", { Volume = 0.45, PlaybackSpeed = 1.6, RollOffMaxDistance = 60 }, at)
		end)
	end
	task.delay(1.3, function()
		play("Paper", { Volume = 0.6, PlaybackSpeed = 1.4, RollOffMaxDistance = 40 }, at)
		showDoc({ kind = "receipt", title = "RECEIPT", body = receiptText(index) })
	end)
end

local glassCache = {}
local function freezerGlass(host)
	local binding = host:FindFirstChild("FreezerGlass")
	if binding and binding:IsA("ObjectValue") and binding.Value and binding.Value:IsA("BasePart") then
		return binding.Value
	end
	-- the glass front of the freezer (or fridge) this prompt belongs to
	if glassCache[host] ~= nil then
		return glassCache[host] or nil
	end
	local found = false
	local kostco = workspace:FindFirstChild("Working Studios\u{2122} Kostco Wholesale")
	if kostco then
		for _, m in kostco:GetChildren() do
			if m:IsA("Model") and (m.Name == "Freezer" or m.Name == "Small fridge") then
				local cf = m:GetBoundingBox()
				if (cf.Position - host.Position).Magnitude < 1 then
					for _, p in m:GetChildren() do
						if p:IsA("BasePart") and p.Material == Enum.Material.Glass then
							found = p
							break
						end
					end
					break
				end
			end
		end
	end
	glassCache[host] = found
	return found or nil
end

local function openFreezer(index, host)
	local at = host.Position
	local glass = freezerGlass(host)
	if glass then
		unfog()
		fogged = { part = glass, transparency = glass.Transparency, color = glass.Color }
		TweenService:Create(glass, TweenInfo.new(0.4), { Transparency = 0.12, Color = Color3.fromRGB(225, 238, 245) }):Play()
	end
	-- cold air rolls out, and the light inside flickers on
	local holder = lpart(Vector3.new(0.2, 0.2, 0.2), CFrame.new(at), Color3.new(), SMOOTH, { Transparency = 1, CastShadow = false })
	local glow = Instance.new("PointLight")
	glow.Range = 10
	glow.Brightness = 1.4
	glow.Color = Color3.fromRGB(200, 230, 255)
	glow.Parent = holder
	local frost = Instance.new("ParticleEmitter")
	frost.Texture = "rbxasset://textures/particles/smoke_main.dds"
	frost.Color = ColorSequence.new(Color3.fromRGB(225, 240, 255))
	frost.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
	frost.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 3.5) })
	frost.Lifetime = NumberRange.new(1.2, 2)
	frost.Speed = NumberRange.new(1, 3)
	frost.SpreadAngle = Vector2.new(60, 60)
	frost.Acceleration = Vector3.new(0, -1.5, 0)
	frost.Rate = 0
	frost.Parent = holder
	frost:Emit(14)
	task.delay(3, function()
		holder:Destroy()
	end)
	play("Creak", { Volume = 0.45, PlaybackSpeed = 1.5, RollOffMaxDistance = 50 }, at)
	play("Whoosh", { Volume = 0.2, PlaybackSpeed = 0.5, RollOffMaxDistance = 40 }, at)
	if not discovered.FrozenAlmondWater and rng:NextNumber() < 0.05 then
		showDocId("FrozenAlmondWater")
		openFreezerAt = at
		return
	end
	local body
	if rng:NextNumber() < 0.05 + 0.05 * math.max(0, phaseIndex() - 2) then
		body = Data.Freezer.strange[rng:NextInteger(1, #Data.Freezer.strange)]
		if string.find(body, "breathing") then
			task.delay(0.9, function()
				play("Breath", { Volume = 0.7, RollOffMaxDistance = 30 }, at)
			end)
		end
	else
		body = Data.Freezer.normal[rng:NextInteger(1, #Data.Freezer.normal)]
	end
	showDoc({ kind = "product", title = "FREEZER " .. tostring(index or ""), body = body })
	openFreezerAt = at
end

local function showProduct(index)
	local def = Data.WrongProducts[index]
	if def then
		showDoc({ kind = "product", title = def.name, body = def.label .. "\n\n(It wasn't here a minute ago.)" })
	end
end

----------------------------------------------------------------------
-- Security cameras (the props in the store, and the feeds)
----------------------------------------------------------------------

local cams = {} -- [model] = state
local function loadCams()
	local folder = extras:FindFirstChild("CCTV")
	if not folder then
		return
	end
	for _, m in folder:GetChildren() do
		if not cams[m] then
			local body, lens, led = m:FindFirstChild("Body"), m:FindFirstChild("Lens"), m:FindFirstChild("LED")
			if body and lens and led then
				cams[m] = {
					body = body, lens = lens, led = led, home = body.CFrame, now = body.CFrame,
					lensRel = body.CFrame:ToObjectSpace(lens.CFrame), ledRel = body.CFrame:ToObjectSpace(led.CFrame),
					feed = lens.CFrame, label = m:GetAttribute("Label") or m.Name, target = m:GetAttribute("Target"), order = m:GetAttribute("Order") or 99,
				}
			end
		end
	end
end

local aisle13OnCameras = rng:NextNumber() < 0.5 -- some nights camera 13 is there, some nights it isn't
local current = nil -- the shared market event being shown (set further down)

local function buildFeeds()
	loadCams()
	local list = {}
	for _, c in cams do
		table.insert(list, { label = c.label, cf = c.feed, target = c.target, order = c.order })
	end
	table.sort(list, function(a, b)
		return a.order < b.order
	end)
	if phaseIndex() >= 3 and (aisle13OnCameras or (current and current.id == "MissingAisle")) then
		table.insert(list, { label = "CAM 13  AISLE 13", fake = true, order = 13 })
	end
	return list
end

local fakeRoom = nil
local function buildFakeRoom()
	if fakeRoom then
		return
	end
	fakeRoom = Instance.new("Model")
	fakeRoom.Name = "Aisle13Feed"
	local o = FAKE_ORIGIN
	local WALLC = Color3.fromRGB(58, 56, 50)
	lpart(Vector3.new(16, 1, 64), CFrame.new(o + Vector3.new(0, -0.5, 30)), Color3.fromRGB(120, 116, 100), Enum.Material.Concrete, nil, fakeRoom)
	lpart(Vector3.new(16, 1, 64), CFrame.new(o + Vector3.new(0, 14, 30)), Color3.fromRGB(30, 30, 30), SMOOTH, nil, fakeRoom)
	lpart(Vector3.new(1, 15, 64), CFrame.new(o + Vector3.new(-8, 7, 30)), WALLC, Enum.Material.Concrete, nil, fakeRoom)
	lpart(Vector3.new(1, 15, 64), CFrame.new(o + Vector3.new(8, 7, 30)), WALLC, Enum.Material.Concrete, nil, fakeRoom)
	lpart(Vector3.new(16, 15, 1), CFrame.new(o + Vector3.new(0, 7, 62)), WALLC, Enum.Material.Concrete, nil, fakeRoom)
	lpart(Vector3.new(16, 15, 1), CFrame.new(o + Vector3.new(0, 7, -2.5)), WALLC, Enum.Material.Concrete, nil, fakeRoom)
	local r = Random.new(13)
	for _, side in { -1, 1 } do
		for level = 0, 3 do
			lpart(Vector3.new(3, 0.25, 58), CFrame.new(o + Vector3.new(side * 5.5, 0.8 + level * 3, 32)), Color3.fromRGB(200, 120, 40), Enum.Material.Metal, nil, fakeRoom)
			for k = 1, 9 do
				if r:NextNumber() < 0.55 then
					local h = r:NextNumber(1, 2.2)
					lpart(Vector3.new(1.3, h, 1.5), CFrame.new(o + Vector3.new(side * 5.5, 0.95 + level * 3 + h / 2, 4 + k * 6 + r:NextNumber(-1.5, 1.5))), PRODUCT_COLORS[r:NextInteger(1, #PRODUCT_COLORS)], SMOOTH, nil, fakeRoom)
				end
			end
		end
	end
	local lamp = lpart(Vector3.new(3, 0.2, 0.6), CFrame.new(o + Vector3.new(0, 13.3, 50)), Color3.fromRGB(255, 120, 100), Enum.Material.Neon, nil, fakeRoom)
	local light = Instance.new("PointLight")
	light.Name = "Lamp"
	light.Range = 30
	light.Brightness = 1.4
	light.Color = Color3.fromRGB(255, 110, 90)
	light.Shadows = true
	light.Parent = lamp
	figure(o + Vector3.new(0.6, 0, 56), o + Vector3.new(0, 0, 0), fakeRoom)
	fakeRoom.Parent = localFolder
end

-- what the feeds show that isn't there
local anomaly = nil
local function clearAnomaly()
	if anomaly then
		local undo = anomaly
		anomaly = nil
		pcall(undo)
	end
end
local function rollAnomaly(feed)
	clearAnomaly()
	if feed.fake then
		return
	end
	local pi = phaseIndex()
	local isVending = string.find(feed.label, "VENDING") ~= nil
	local chance = ({ 0.06, 0.1, 0.22, 0, 0.32, 0.4 })[pi] or 0
	if isVending and pi >= 5 then
		chance = 1 -- "look at camera 5 after the lights go out"
	end
	if rng:NextNumber() >= chance then
		return
	end
	local options = { "figure" }
	if isVending then
		table.insert(options, "vending")
	end
	if pi >= 3 and feed.target then -- after the sad noob's warning, people go missing on camera
		for _, key in { "Host", "Noob", "Bacon" } do
			local m = npcModel(key)
			if m and (m:GetPivot().Position - feed.target).Magnitude < 45 then
				table.insert(options, "missing:" .. key)
			end
		end
		table.insert(options, "noob")
	end
	local pick = if isVending and pi >= 5 then "vending" else options[rng:NextInteger(1, #options)]
	local made, undos = {}, {}
	local camPos = feed.cf.Position
	local target = feed.target or (feed.cf * CFrame.new(0, -10, -20)).Position
	local floorAt = Vector3.new(target.X + rng:NextNumber(-6, 6), F, target.Z + rng:NextNumber(-6, 6))
	if pick == "figure" then
		table.insert(made, figure(floorAt, camPos))
	elseif pick == "vending" then
		local machine = workspace:FindFirstChild("Vending Machine")
		if pi >= 5 then
			-- on camera the machine has a mouth
			local maw = lpart(Vector3.new(4.6, 6.5, 0.2), CFrame.new(VEND_FRONT + Vector3.new(0, 0, -1.2)), Color3.fromRGB(8, 0, 0), SMOOTH)
			local glow = Instance.new("PointLight")
			glow.Range = 16
			glow.Brightness = 2.5
			glow.Color = Color3.fromRGB(255, 40, 30)
			glow.Parent = maw
			for _, dx in { -0.9, 0.9 } do
				table.insert(made, lpart(Vector3.new(0.35, 0.2, 0.1), CFrame.new(VEND_FRONT + Vector3.new(dx, 3.8, -1.05)), Color3.fromRGB(255, 30, 20), Enum.Material.Neon))
			end
			table.insert(made, maw)
		elseif machine then
			table.insert(undos, hideModel(machine)) -- before that: on camera it simply isn't there
		end
	elseif string.sub(pick, 1, 8) == "missing:" then
		local m = npcModel(string.sub(pick, 9))
		if m then
			table.insert(undos, hideModel(m))
		end
	elseif pick == "noob" then
		local actors = story:FindFirstChild("Actors")
		local template = actors and actors:FindFirstChild("Sad noob")
		if template then
			local copy = stillCopy(template)
			standAt(copy, floorAt, camPos)
			copy.Parent = localFolder
			table.insert(made, copy)
			local real = npcModel("Noob")
			if real then
				table.insert(undos, hideModel(real))
			end
		end
	end
	anomaly = function()
		for _, inst in made do
			inst:Destroy()
		end
		for _, undo in undos do
			undo()
		end
	end
end

local cctvGui = screen("MarketCCTV", 40)
cctvGui.Enabled = false
local tint = Instance.new("Frame")
tint.Size = UDim2.fromScale(1, 1)
tint.BorderSizePixel = 0
tint.BackgroundColor3 = Color3.fromRGB(16, 40, 26)
tint.BackgroundTransparency = 0.86
tint.Parent = cctvGui
local grain = Instance.new("ImageLabel")
grain.Image = STATIC_IMAGE
grain.ScaleType = Enum.ScaleType.Tile
grain.TileSize = UDim2.fromOffset(256, 96)
grain.Size = UDim2.new(1, 256, 1, 96)
grain.BackgroundTransparency = 1
grain.ImageTransparency = 0.9
grain.Parent = cctvGui
local switchFlash = Instance.new("ImageLabel")
switchFlash.Image = STATIC_IMAGE
switchFlash.ScaleType = Enum.ScaleType.Tile
switchFlash.TileSize = UDim2.fromOffset(256, 96)
switchFlash.Size = UDim2.fromScale(1, 1)
switchFlash.BackgroundColor3 = Color3.new(0, 0, 0)
switchFlash.BackgroundTransparency = 1
switchFlash.ImageTransparency = 1
switchFlash.ZIndex = 8
switchFlash.Parent = cctvGui
-- top left, under the camcorder's own REC (its corners, the PA and the task list stay clear)
local camLabel = osdText(cctvGui, Vector2.zero, UDim2.fromScale(0.04, 0.14), UDim2.fromScale(0.44, 0.04), Enum.TextXAlignment.Left)
local recLabel = osdText(cctvGui, Vector2.zero, UDim2.fromScale(0.04, 0.188), UDim2.fromScale(0.1, 0.028), Enum.TextXAlignment.Left)
local timeLabel = osdText(cctvGui, Vector2.zero, UDim2.fromScale(0.15, 0.188), UDim2.fromScale(0.33, 0.028), Enum.TextXAlignment.Left)
local motionLabel = osdText(cctvGui, Vector2.zero, UDim2.fromScale(0.04, 0.226), UDim2.fromScale(0.36, 0.026), Enum.TextXAlignment.Left)
local hintLabel = osdText(cctvGui, Vector2.new(0.5, 1), UDim2.fromScale(0.5, 0.86), UDim2.fromScale(0.5, 0.026), Enum.TextXAlignment.Center)
setOsd(hintLabel, "Q / E  switch camera      X  leave")
local function cctvButton(text, x)
	local b = Instance.new("TextButton")
	b.AnchorPoint = Vector2.new(0.5, 1)
	b.Position = UDim2.fromScale(x, 0.8)
	b.Size = UDim2.fromOffset(56, 56)
	b.BackgroundColor3 = Color3.new(0, 0, 0)
	b.BackgroundTransparency = 0.45
	b.FontFace = MONO
	b.Text = text
	b.TextScaled = true
	b.TextColor3 = OSD
	b.ZIndex = 9
	b.Parent = cctvGui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = b
	return b
end
local prevButton = cctvButton("<", 0.2)
local nextButton = cctvButton(">", 0.8)
local leaveButton = cctvButton("X", 0.5)
leaveButton.Modal = true -- frees the mouse in first person while you watch
local grade = Instance.new("ColorCorrectionEffect")
grade.Name = "MarketCCTVGrade"
grade.Enabled = false
grade.Saturation = -0.75
grade.Contrast = 0.25
grade.TintColor = Color3.fromRGB(215, 255, 225)
grade.Parent = Lighting

local cctv = { active = false, index = 1, feeds = {}, monitor = nil, t0 = 0, fov = 70 }

local function feedCFrame(feed)
	if feed.fake then
		if current and current.id == "MissingAisle" then
			-- the aisle is in the store right now, and camera 13 is pointing straight down it
			local a = Data.Aisle13
			return CFrame.lookAt(a.origin + Vector3.new(0, 13, -7), a.origin + Vector3.new(0, 3, a.length * 0.6))
		end
		return CFrame.lookAt(FAKE_ORIGIN + Vector3.new(0, 10, -1.5), FAKE_ORIGIN + Vector3.new(0, 3.5, 45))
	end
	return feed.cf
end

local function showFeed(i)
	if #cctv.feeds == 0 then
		return
	end
	cctv.index = ((i - 1) % #cctv.feeds) + 1
	local feed = cctv.feeds[cctv.index]
	setOsd(camLabel, feed.label)
	switchFlash.BackgroundTransparency = 0
	switchFlash.ImageTransparency = 0.3
	blip("Static", { Volume = 0.16 }, nil, 0.22)
	task.delay(0.16, function()
		switchFlash.BackgroundTransparency = 1
		switchFlash.ImageTransparency = 1
	end)
	if feed.fake then
		buildFakeRoom()
	end
	rollAnomaly(feed)
end

local exitCCTV
local function cctvStep()
	local feed = cctv.feeds[cctv.index]
	local root = myRoot()
	if not feed or not root or not cctv.monitor or not cctv.monitor.Parent or (root.Position - cctv.monitor.Position).Magnitude > 10 or phaseIndex() >= 7 then
		exitCCTV(phaseIndex() >= 7)
		return
	end
	local cam = camera()
	local t = os.clock() - cctv.t0
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = feedCFrame(feed) * CFrame.Angles(0, sin(t * 0.2) * 0.12, 0)
	cam.FieldOfView = 80
	setOsd(recLabel, if (t % 1.2) < 0.7 then "\u{25CF} REC" else "  REC", RED)
	setOsd(timeLabel, string.format("03:14:%02d AM   14-03-1971", math.floor(serverNow()) % 60))
	local motion = current and current.where and feed.target and (current.where - feed.target).Magnitude < 55
	if feed.fake and current and current.id == "MissingAisle" then
		motion = true
	end
	setOsd(motionLabel, if motion and (t % 0.8) < 0.5 then "MOTION DETECTED" else "", AMBER)
	grain.Position = UDim2.fromOffset(-rng:NextInteger(0, 255), -rng:NextInteger(0, 95))
	if fakeRoom then
		local lamp = fakeRoom:FindFirstChild("Lamp", true)
		if lamp then
			lamp.Brightness = if rng:NextNumber() < 0.06 then 0 else 1.4
		end
	end
end

local function enterCCTV(monitor)
	if cctv.active or phaseIndex() >= 7 then
		return
	end
	closeDoc()
	cctv.feeds = buildFeeds()
	if #cctv.feeds == 0 then
		toast("NO SIGNAL")
		return
	end
	cctv.active = true
	cctv.monitor = monitor
	cctv.t0 = os.clock()
	cctv.fov = camera().FieldOfView
	cctvGui.Enabled = true
	grade.Enabled = true
	showFeed(cctv.index)
	RunService:BindToRenderStep("MarketCCTV", Enum.RenderPriority.Camera.Value + 10, cctvStep)
end

exitCCTV = function(keepCamera)
	if not cctv.active then
		return
	end
	cctv.active = false
	RunService:UnbindFromRenderStep("MarketCCTV")
	clearAnomaly()
	cctvGui.Enabled = false
	grade.Enabled = false
	local cam = camera()
	cam.FieldOfView = cctv.fov
	if not keepCamera then
		cam.CameraType = Enum.CameraType.Custom
		local _, humanoid = myRoot()
		if humanoid then
			cam.CameraSubject = humanoid
		end
	end
end

prevButton.Activated:Connect(function()
	showFeed(cctv.index - 1)
end)
nextButton.Activated:Connect(function()
	showFeed(cctv.index + 1)
end)
leaveButton.Activated:Connect(function()
	exitCCTV(false)
end)

-- the night log knows what's coming
local LOG_NOTES = {
	Start = { "03:02  all quiet. the manager says hello.", "03:09  the sad one in aisle 6 is talking about leaving again." },
	MetHost = { "03:05  new member at customer service. the manager is very pleased.", "03:09  the sad one in aisle 6 is talking about leaving again." },
	Warned = { "03:11  camera 05 keeps rebooting.", "03:12  aisle 13 is on the floor plan again. there is no aisle 13." },
	Confronting = { "03:13  he knows." },
	Confronted = { "03:14  lights out. again.", "03:14  camera 05: the machine is looking back." },
	NoteRead = { "03:14  the machine is awake.", "03:14  it has your name." },
}
local function showLog()
	local now = serverNow()
	local pi = phaseIndex()
	loadCams()
	local camCount = 0
	for _ in cams do
		camCount += 1
	end
	local lines = {
		"KOSTCO WHOLESALE #0013 - NIGHT SECURITY",
		"SHIFT 03:14 - 03:14",
		"",
		string.format("MEMBERS IN STORE ...... %d%s", #Players:GetPlayers(), if pi >= 3 then " (+1)" else ""),
		"STAFF ON SHIFT ........ " .. (if pi >= 5 then "0" else "1 (MANAGER)"),
		string.format("CAMERAS ONLINE ........ %d%s", camCount, if pi >= 3 then " (+1)" else ""),
		"",
	}
	for _, note in LOG_NOTES[phase()] or {} do
		table.insert(lines, note)
	 end
	table.insert(lines, "")
	if current and Data.EventPreview[current.id] then
		table.insert(lines, "NOW:  " .. Data.EventPreview[current.id] .. " - SEE CAMERAS")
	end
	local nextId, nextAt = market:GetAttribute("NextEvent"), market:GetAttribute("NextEventAt")
	if typeof(nextId) == "string" and typeof(nextAt) == "number" and Data.EventPreview[nextId] then
		local mins = (nextAt - now) / 60
		table.insert(lines, string.format("SCHEDULED (%s):  %s", if mins < 1 then "UNDER 1 MIN" else string.format("IN %d MIN", math.floor(mins + 0.5)), Data.EventPreview[nextId]))
	end
	local spot = market:GetAttribute("KeycardSpot")
	if spot then
		table.insert(lines, "LOST & FOUND: STAFF KEYCARD - " .. spot)
	end
	showDoc({ kind = "screen", title = "SECURITY LOG", body = table.concat(lines, "\n") })
end

----------------------------------------------------------------------
-- Prompts
----------------------------------------------------------------------

ProximityPromptService.PromptTriggered:Connect(function(prompt, who)
	if who ~= player or cctv.active then
		return -- (while you watch the cameras, E switches camera)
	end
	local docId = prompt:GetAttribute("MarketDoc")
	if docId then
		showDocId(docId)
		return
	end
	local action = prompt:GetAttribute("MarketAction")
	local host = prompt.Parent
	if not action or not host or not host:IsA("BasePart") then
		return
	end
	if action == "Register" then
		useRegister(prompt:GetAttribute("RegisterIndex"), host)
	elseif action == "Freezer" then
		openFreezer(prompt:GetAttribute("FreezerIndex"), host)
	elseif action == "SecurityDoor" then
		if player:GetAttribute("Keycard") then
			play("Blip", { Volume = 0.6, PlaybackSpeed = 2, RollOffMaxDistance = 40 }, host.Position)
		else
			blip("Buzz", { Volume = 0.5, PlaybackSpeed = 1.6, RollOffMaxDistance = 30 }, host.Position, 0.45)
			toast("LOCKED", "STAFF KEYCARD REQUIRED", RED)
		end
	elseif action == "Keycard" then
		play("Blip", { Volume = 0.5, PlaybackSpeed = 1.4 })
		toast("STAFF KEYCARD", "it opens the security room", AMBER)
	elseif action == "KeyPickup" then
		play("Blip", { Volume = 0.5, PlaybackSpeed = 1.4 })
		toast(prompt:GetAttribute("KeyLabel") or "KEY", prompt:GetAttribute("KeyHint") or "", AMBER)
	elseif action == "SlideDoor" then
		local keyAttr = host:GetAttribute("KeyAttribute")
		if keyAttr and not host:GetAttribute("Unlocked") and not player:GetAttribute(keyAttr) then
			blip("Buzz", { Volume = 0.5, PlaybackSpeed = 1.6, RollOffMaxDistance = 30 }, host.Position, 0.45)
			toast("LOCKED", (host:GetAttribute("KeyName") or "KEY") .. " REQUIRED", RED)
		end
	elseif action == "CCTV" then
		enterCCTV(host)
	elseif action == "SecurityLog" then
		showLog()
	elseif action == "Product" then
		showProduct(prompt:GetAttribute("ProductIndex"))
	elseif action == "Basket" then
		local character = player.Character
		if character and (character:FindFirstChild("ShoppingBasket") or player.Backpack:FindFirstChild("ShoppingBasket")) then
			toast("ONE BASKET EACH", "you already have one")
		else
			play("Creak", { Volume = 0.3, PlaybackSpeed = 1.8, RollOffMaxDistance = 30 }, host.Position)
			toast("SHOPPING BASKET", "take whatever you like. it's all free.", AMBER)
		end
	elseif action == "Breaker" then
		toast("BREAKER C", "somewhere in the store, something goes dark", AMBER)
	elseif action == "RareFind" then
		showDocId(prompt:GetAttribute("FindId"))
		host.Transparency = 1
		prompt.Enabled = false
	end
end)

UserInputService.InputBegan:Connect(function(input)
	local key = input.KeyCode
	if cctv.active then
		if key == Enum.KeyCode.Q or key == Enum.KeyCode.Left or key == Enum.KeyCode.ButtonL1 then
			showFeed(cctv.index - 1)
		elseif key == Enum.KeyCode.E or key == Enum.KeyCode.Right or key == Enum.KeyCode.ButtonR1 then
			showFeed(cctv.index + 1)
		elseif key == Enum.KeyCode.X or key == Enum.KeyCode.Backspace or key == Enum.KeyCode.ButtonB then
			exitCCTV(false)
		end
		return
	end
	if readerGui.Enabled and os.clock() - docOpenedAt > 0.35 and (key == Enum.KeyCode.E or key == Enum.KeyCode.Backspace or key == Enum.KeyCode.ButtonB) then
		closeDoc()
	end
end)

----------------------------------------------------------------------
-- Shared market events (MarketDirector picks them; this shows them)
----------------------------------------------------------------------

local handlers = {}

local function stopCurrent()
	if not current then
		return
	end
	local ctx = current
	current = nil
	ctx.alive = false
	if ctx.id == "EmptyCheckout" then
		ghostRegister = nil
	end
	for _, fn in ctx.cleanup do
		pcall(fn)
	end
end

local function syncEvent()
	local id, at, ends = market:GetAttribute("EventId"), market:GetAttribute("EventAt"), market:GetAttribute("EventEnds")
	if typeof(id) ~= "string" or typeof(at) ~= "number" or typeof(ends) ~= "number" or serverNow() >= ends or phaseIndex() >= 7 then
		stopCurrent()
		return
	end
	if current and current.at == at then
		return
	end
	stopCurrent()
	local seed = market:GetAttribute("EventSeed") or 1
	local ctx = {
		id = id, at = at, ends = ends, seed = seed, rng = Random.new(seed), alive = true, cleanup = {},
		spot = Data.Spots[market:GetAttribute("EventSpot") or 1] or Data.Spots[1],
		late = serverNow() - at > 2.5, -- joined (or streamed in) after it began: skip the build-up
	}
	current = ctx
	local handler = handlers[id]
	if handler then
		task.spawn(handler, ctx)
	end
end
market:GetAttributeChangedSignal("EventAt"):Connect(function()
	task.defer(syncEvent)
end)
market:GetAttributeChangedSignal("EventId"):Connect(function()
	task.defer(syncEvent)
end)

handlers.EmptyCheckout = function(ctx)
	local regs = points("RegisterPoint", "RegisterIndex")
	if #regs == 0 then
		return
	end
	local host = regs[ctx.seed % #regs + 1]
	ghostRegister = host:GetAttribute("RegisterIndex")
	ctx.where = host.Position
	local board = Instance.new("BillboardGui")
	board.Size = UDim2.fromOffset(190, 54)
	board.StudsOffsetWorldSpace = Vector3.new(0, 2.4, 0)
	board.MaxDistance = 90
	board.LightInfluence = 0
	board.Adornee = host
	board.Parent = playerGui
	table.insert(ctx.cleanup, function()
		board:Destroy()
	end)
	local screenText = Instance.new("TextLabel")
	screenText.Size = UDim2.fromScale(1, 1)
	screenText.BackgroundColor3 = Color3.fromRGB(4, 14, 8)
	screenText.BackgroundTransparency = 0.15
	screenText.TextColor3 = Color3.fromRGB(120, 255, 160)
	screenText.FontFace = MONO
	screenText.TextScaled = true
	screenText.Parent = board
	local lines = { "ITEM ........ 0.00", "ITEM ........ 0.00", "ITEM ........ 0.00", "CUSTOMER: " .. (if phaseIndex() >= 5 then "YOU" else "???"), "TOTAL  $0.00", "THANK YOU FOR STAYING" }
	if ctx.late then
		screenText.Text = lines[#lines]
		return
	end
	for _, line in lines do
		if not ctx.alive then
			return
		end
		screenText.Text = line
		play("Blip", { Volume = 0.55, PlaybackSpeed = 1.6, RollOffMaxDistance = 70 }, host.Position)
		task.wait(ctx.rng:NextNumber(0.8, 1.7))
	end
	if ctx.alive then
		play("Paper", { Volume = 0.6, PlaybackSpeed = 1.2, RollOffMaxDistance = 50 }, host.Position)
	end
end

handlers.FallingProduct = function(ctx)
	local base = ctx.spot.pos
	ctx.where = base
	local r = ctx.rng
	local start = if ctx.late then base + Vector3.new(r:NextNumber(-1.5, 1.5), 0.75, r:NextNumber(-1.5, 1.5)) else base + Vector3.new(r:NextNumber(-1.5, 1.5), 9, r:NextNumber(-1.5, 1.5))
	local box = lpart(Vector3.new(1.1, 1.5, 0.7), CFrame.new(start) * CFrame.Angles(r:NextNumber(0, 3), r:NextNumber(0, 3), 0), PRODUCT_COLORS[r:NextInteger(1, #PRODUCT_COLORS)], SMOOTH, { CanCollide = true })
	table.insert(ctx.cleanup, function()
		box:Destroy()
	end)
	if not ctx.late then
		box.Anchored = false
		task.delay(0.6, function()
			if ctx.alive then
				play("Clang", { Volume = 0.4, PlaybackSpeed = 1.8, RollOffMaxDistance = 80 }, base)
			end
		end)
	end
end

handlers.WrongProduct = function(ctx)
	local index = ctx.seed % #Data.WrongProducts + 1
	local def = Data.WrongProducts[index]
	local pos = ctx.spot.pos + Vector3.new(ctx.rng:NextNumber(-1, 1), 0.85, ctx.rng:NextNumber(-1, 1))
	ctx.where = pos
	local box = lpart(Vector3.new(1.2, 1.7, 0.8), CFrame.new(pos) * CFrame.Angles(0, ctx.rng:NextNumber(0, math.pi * 2), 0), def.color, SMOOTH, { CanCollide = true, CanQuery = true })
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		labelSurface(box, face, def.name, Color3.new(1, 1, 1))
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Inspect"
	prompt.ObjectText = def.name
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0.2
	prompt:SetAttribute("MarketAction", "Product")
	prompt:SetAttribute("ProductIndex", index)
	prompt.Parent = box
	table.insert(ctx.cleanup, function()
		box:Destroy()
	end)
end

handlers.AbandonedCart = function(ctx)
	local folder = extras:FindFirstChild("Carts")
	local template = nil
	for _, m in (if folder then folder:GetChildren() else {}) do
		if m:IsA("Model") and m.PrimaryPart and not m:GetAttribute("HeldBy") then
			template = m
			break
		end
	end
	if not template then
		return
	end
	local cart = template:Clone()
	for _, d in cart:GetDescendants() do
		if d:IsA("ProximityPrompt") or d:IsA("WeldConstraint") or d:IsA("Sound") then
			d:Destroy() -- a still copy: nothing to push, attached to nobody
		elseif d:IsA("BasePart") then
			d.Anchored = true
		end
	end
	local pos = ctx.spot.pos
	ctx.where = pos
	local yaw = ctx.rng:NextNumber(0, math.pi * 2)
	if ctx.rng:NextNumber() < 0.45 then
		cart:PivotTo(CFrame.new(pos + Vector3.new(0, 1.45, 0)) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(0, 0, math.rad(90))) -- on its side
	else
		cart:PivotTo(CFrame.new(pos + Vector3.new(0, 1.6, 0)) * CFrame.Angles(0, yaw, 0))
	end
	cart.Parent = localFolder
	table.insert(ctx.cleanup, function()
		cart:Destroy()
	end)
	if not ctx.late then
		play("Creak", { Volume = 0.55, PlaybackSpeed = 1.5, RollOffMaxDistance = 70 }, pos)
	end
end

handlers.UnusualFridge = function(ctx)
	local list = points("FreezerPoint", "FreezerIndex")
	if #list == 0 then
		return
	end
	local host = list[ctx.seed % #list + 1]
	local at = host.Position
	ctx.where = at
	local holder = lpart(Vector3.new(0.2, 0.2, 0.2), CFrame.new(at), Color3.new(), SMOOTH, { Transparency = 1, CastShadow = false })
	local light = Instance.new("PointLight")
	light.Range = 12
	light.Color = Color3.fromRGB(170, 210, 255)
	light.Brightness = 0
	light.Parent = holder
	table.insert(ctx.cleanup, function()
		holder:Destroy()
	end)
	if not ctx.late then
		for _, delay in { 1.2, 2.3, 3.1 } do
			task.delay(delay, function()
				if ctx.alive then
					play("Knock", { Volume = 1, PlaybackSpeed = 0.75, RollOffMaxDistance = 60 }, at)
				end
			end)
		end
		if phaseIndex() >= 5 then
			task.delay(6, function()
				if ctx.alive then
					play("Whisper", { Volume = 0.6, PlaybackSpeed = 0.7, RollOffMaxDistance = 30 }, at)
				end
			end)
		end
	end
	while ctx.alive do
		light.Brightness = if ctx.rng:NextNumber() < 0.35 then 0 else ctx.rng:NextNumber(0.6, 1.6)
		task.wait(ctx.rng:NextNumber(0.05, 0.25))
	end
end

handlers.PowerFailure = function(ctx)
	-- StoryClient cuts the ceiling lights in the zone; this adds the emergency lighting
	local center = market:GetAttribute("PowerCutCenter")
	if typeof(center) ~= "Vector3" then
		return
	end
	local radius = market:GetAttribute("PowerCutRadius") or 40
	local where = Vector3.new(center.X, F + 2, center.Z)
	ctx.where = where
	if not ctx.late then
		play("PowerDown", { Volume = 1, PlaybackSpeed = 0.9, RollOffMaxDistance = 260 }, where)
	end
	local lamps = {}
	for i = 1, 3 do
		local a = i / 3 * math.pi * 2 + ctx.seed
		local holder = lpart(Vector3.new(0.5, 0.5, 0.5), CFrame.new(center.X + math.cos(a) * radius * 0.45, F + 14, center.Z + math.sin(a) * radius * 0.45), Color3.new(), SMOOTH, { Transparency = 1, CastShadow = false })
		local light = Instance.new("PointLight")
		light.Range = 34
		light.Brightness = 0
		light.Color = Color3.fromRGB(255, 50, 40)
		light.Shadows = true
		light.Parent = holder
		table.insert(lamps, light)
		table.insert(ctx.cleanup, function()
			holder:Destroy()
		end)
	end
	table.insert(ctx.cleanup, function()
		play("Flicker", { Volume = 0.6, RollOffMaxDistance = 200 }, where) -- the power fights its way back
	end)
	if not ctx.late then
		task.wait(1.6)
	end
	while ctx.alive do
		local k = 0.5 + 0.5 * sin(os.clock() * 2.2)
		for _, light in lamps do
			light.Brightness = 0.5 + 1.3 * k
		end
		task.wait(0.05)
	end
end

handlers.SilentAnnouncement = function(ctx)
	if ctx.late then
		return
	end
	chime()
	task.wait(0.8)
	local noise = play("Static", { Volume = 0.2 })
	local breath = play("Breath", { Volume = 0.55, PlaybackSpeed = 0.85 })
	showPA("[ the speakers crackle. someone breathes into the microphone. ]", "silent", false)
	task.wait(6)
	for _, s in { noise, breath } do
		if s then
			s:Stop()
		end
	end
end

handlers.FrozenEmployee = function(ctx)
	-- MustacheSheepp0, somewhere he shouldn't be, completely still. Gone when you get close.
	local actors = story:FindFirstChild("Actors")
	local template = actors and actors:FindFirstChild("MustacheSheepp0")
	if not template then
		return
	end
	local copy = stillCopy(template)
	local pos = ctx.spot.pos
	ctx.where = pos
	local yaw = ctx.rng:NextNumber(0, math.pi * 2)
	standAt(copy, pos, pos + Vector3.new(math.sin(yaw), 0, math.cos(yaw)))
	copy.Parent = localFolder
	table.insert(ctx.cleanup, function()
		copy:Destroy()
	end)
	while ctx.alive and copy.Parent do
		local root = myRoot()
		if root and (root.Position - pos).Magnitude < 12 then
			blip("Static", { Volume = 0.15 }, nil, 0.3)
			copy:Destroy()
			return
		end
		task.wait(0.2)
	end
end

handlers.MissingAisle = function(ctx)
	local a = Data.Aisle13
	local o, L = a.origin, a.length
	local model = Instance.new("Model")
	model.Name = "Aisle13"
	local center = o + Vector3.new(0, 4, L / 2)
	ctx.where = center
	lpart(Vector3.new(12, 0.1, L), CFrame.new(o + Vector3.new(0, 0.06, L / 2)), Color3.fromRGB(140, 136, 118), Enum.Material.Concrete, nil, model)
	for _, side in { -1, 1 } do
		local x = o.X + side * 5
		lpart(Vector3.new(0.6, 12, L), CFrame.new(x + side * 1.3, F + 6, o.Z + L / 2), Color3.fromRGB(60, 64, 70), Enum.Material.Metal, { CanCollide = true }, model)
		for level = 0, 3 do
			local y = F + 0.6 + level * 2.8
			lpart(Vector3.new(2.4, 0.2, L), CFrame.new(x, y, o.Z + L / 2), Color3.fromRGB(200, 120, 40), Enum.Material.Metal, { CanCollide = true }, model)
			for k = 1, 7 do
				if ctx.rng:NextNumber() < 0.7 then
					local h = ctx.rng:NextNumber(1, 1.9)
					local z = o.Z + (k - 0.5) * (L / 7) + ctx.rng:NextNumber(-1.5, 1.5)
					lpart(Vector3.new(1.2, h, 1.4), CFrame.new(x, y + 0.1 + h / 2, z), PRODUCT_COLORS[ctx.rng:NextInteger(1, #PRODUCT_COLORS)], SMOOTH, nil, model)
				end
			end
		end
	end
	lpart(Vector3.new(12, 12, 1), CFrame.new(o + Vector3.new(0, 6, L + 0.5)), Color3.fromRGB(40, 40, 40), Enum.Material.Concrete, { CanCollide = true }, model)
	local sign = lpart(Vector3.new(8, 1.8, 0.2), CFrame.new(o + Vector3.new(0, 12.5, -0.5)), Color3.fromRGB(196, 30, 36), SMOOTH, nil, model)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		labelSurface(sign, face, "AISLE 13", Color3.new(1, 1, 1))
	end
	local lamp = lpart(Vector3.new(2.4, 0.2, 0.5), CFrame.new(o + Vector3.new(0, 11, L - 3)), Color3.fromRGB(255, 120, 100), Enum.Material.Neon, nil, model)
	local light = Instance.new("PointLight")
	light.Range = 24
	light.Brightness = 1.3
	light.Color = Color3.fromRGB(255, 100, 80)
	light.Shadows = true
	light.Parent = lamp
	if not discovered.Aisle13Water then
		local bottle = lpart(Vector3.new(0.9, 0.45, 0.45), CFrame.new(o + Vector3.new(0, 0.6, L - 2)) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(236, 230, 200), Enum.Material.Glass, { Shape = Enum.PartType.Cylinder, Transparency = 0.2 }, model)
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Take"
		prompt.ObjectText = "Almond water"
		prompt.MaxActivationDistance = 7
		prompt.RequiresLineOfSight = false
		prompt.HoldDuration = 0.3
		prompt:SetAttribute("MarketAction", "RareFind")
		prompt:SetAttribute("FindId", "Aisle13Water")
		prompt.Parent = bottle
	end
	model.Parent = localFolder
	local drone, holder = loopAt("Drone", center, { Volume = 0.35, RollOffMaxDistance = 60, PlaybackSpeed = 0.8 })
	table.insert(ctx.cleanup, function()
		model:Destroy()
		if holder then
			holder:Destroy()
		end
	end)
	if not ctx.late then
		play("MetalBoom", { Volume = 0.35, PlaybackSpeed = 0.6, RollOffMaxDistance = 160 }, center)
	end
	while ctx.alive do
		light.Brightness = if ctx.rng:NextNumber() < 0.07 then 0 else 1.3
		task.wait(0.08)
	end
	if drone then
		drone:Stop()
	end
end

----------------------------------------------------------------------
-- Your own (only you notice these)
----------------------------------------------------------------------

local localNext = os.clock() + rng:NextNumber(90, 150)
local localLast = {}
local function runLocal(id)
	localLast[id] = os.clock()
	local cam = camera().CFrame
	if id == "Footsteps" then
		for i = 1, 6 do
			task.delay(i * 0.48, function()
				local c = camera().CFrame
				play("Footstep", { Volume = 0.9, PlaybackSpeed = rng:NextNumber(0.85, 1), RollOffMaxDistance = 40 }, (c * CFrame.new(if i % 2 == 0 then 0.6 else -0.6, -4, 13 - i * 1.6)).Position)
			end)
		end
	elseif id == "Whisper" then
		play("Whisper", { Volume = 0.6, PlaybackSpeed = rng:NextNumber(0.75, 0.95), RollOffMaxDistance = 25 }, (cam * CFrame.new(rng:NextNumber(-2.5, 2.5), 0.5, 2.5)).Position)
	elseif id == "PhantomBeep" then
		local best, bestD = nil, math.huge
		for _, p in points("RegisterPoint", "RegisterIndex") do
			local d = (p.Position - cam.Position).Magnitude
			if d < bestD then
				best, bestD = p, d
			end
		end
		if best then
			play("Blip", { Volume = 0.5, PlaybackSpeed = 1.6, RollOffMaxDistance = 90 }, best.Position)
			task.delay(0.5, function()
				play("Blip", { Volume = 0.5, PlaybackSpeed = 1.6, RollOffMaxDistance = 90 }, best.Position)
			end)
		end
	elseif id == "NamedAnnouncement" then
		showPA("{name}, please come to the vending machine. Your membership is ready.", "normal")
	end
end
local function rollLocal(ph)
	local pool, total = {}, 0
	for _, def in Data.Events do
		if def.scope == "local" and def.phases[ph] and (not localLast[def.id] or os.clock() - localLast[def.id] > def.cooldown) then
			local w = def.weight * def.phases[ph]
			total += w
			table.insert(pool, { id = def.id, w = w })
		end
	end
	local r = rng:NextNumber() * total
	for _, e in pool do
		r -= e.w
		if r <= 0 then
			return e.id
		end
	end
	return nil
end

----------------------------------------------------------------------
-- The market reacting to the story
----------------------------------------------------------------------

-- the vending machine: normal, then noticeable, then wrong, then awake
local vendHum = loopAt("Buzz", VEND_POS, { PlaybackSpeed = 0.5, RollOffMinDistance = 8, RollOffMaxDistance = 75 })
local vendGlow = Instance.new("PointLight")
vendGlow.Range = 14
vendGlow.Brightness = 0
vendGlow.Color = Color3.fromRGB(210, 225, 255)
vendGlow.Parent = lpart(Vector3.new(0.3, 0.3, 0.3), CFrame.new(VEND_FRONT + Vector3.new(0, 0, 1.2)), Color3.new(), SMOOTH, { Transparency = 1, CastShadow = false })
local vendNextNoise = os.clock() + 25
local function updateVending(now, dt)
	local ph = phase()
	local pi = phaseIndex()
	local t = phaseTime()
	local vol, speed, glow, color = 0.1, 0.5, 0.5, Color3.fromRGB(210, 225, 255)
	if ph == "Warned" then
		vol, glow = 0.16, 0.45
	elseif ph == "Confronting" then
		vol, glow = 0.16 + 0.1 * clamp(t / 14, 0, 1), 0.4
	elseif ph == "Confronted" then
		vol, glow, color = 0.3, if rng:NextNumber() < 0.08 then 0 else 0.35, Color3.fromRGB(170, 200, 255)
	elseif ph == "NoteRead" then
		local breath = 0.5 + 0.5 * sin(now * 1.3)
		vol, speed, glow = 0.42 + 0.2 * breath, 0.44 + 0.08 * breath, 0.6 + 0.9 * breath
		color = Color3.fromRGB(255, 214, 200):Lerp(Color3.fromRGB(255, 120, 110), breath)
	elseif pi >= 7 then
		vol, glow = 0, 0 -- the cutscene and the chase take it from here
	end
	if vendHum then
		vendHum.Volume = approach(vendHum.Volume, vol, 2, dt)
		vendHum.PlaybackSpeed = speed
	end
	vendGlow.Brightness = approach(vendGlow.Brightness, glow, 6, dt)
	vendGlow.Color = color
	if pi >= 3 and pi <= 6 and now >= vendNextNoise then
		vendNextNoise = now + (if pi >= 6 then rng:NextNumber(6, 12) elseif pi >= 5 then rng:NextNumber(10, 20) else rng:NextNumber(22, 40))
		local pick = rng:NextInteger(1, if pi >= 5 then 3 else 2)
		if pick == 1 then
			play("Clang", { Volume = 0.35, PlaybackSpeed = rng:NextNumber(0.6, 0.8), RollOffMaxDistance = 80 }, VEND_POS)
		elseif pick == 2 then
			play("Knock", { Volume = 0.5, PlaybackSpeed = rng:NextNumber(0.5, 0.7), RollOffMaxDistance = 70 }, VEND_POS)
		else
			play("Growl", { Volume = 0.3, PlaybackSpeed = 0.5, RollOffMaxDistance = 60 }, VEND_POS)
		end
	end
end

-- the sad noob and Sad Bacon (StoryClient looks after MustacheSheepp0)
local moods = { Noob = { yaw = 0, pitch = 0, seed = 1.7 }, Bacon = { yaw = 0, pitch = 0, seed = 4.1 } }
local function lookYaw(neck, point)
	local d = neck.Part0.CFrame:PointToObjectSpace(point)
	return clamp(math.atan2(-d.X, -d.Z), -1.2, 1.2)
end
local function updateNpcs(now, dt)
	local ph = phase()
	for key, st in moods do
		local model = npcModel(key)
		local neck = model and model:FindFirstChild("Neck", true)
		if neck and neck:IsA("Motor6D") and neck.Part0 then
			if st.neck ~= neck then
				st.neck, st.c0 = neck, neck.C0
			end
			local yaw, pitch, rate = st.yaw, st.pitch, 2.5
			if ph == "Start" or ph == "MetHost" then
				-- looking around the shop
				yaw = sin(now * 0.21 + st.seed) * 0.55 + sin(now * 0.07 + st.seed * 2) * 0.3
				pitch = sin(now * 0.33 + st.seed) * 0.06
			elseif ph == "Warned" then
				-- withdrawn
				yaw, pitch = sin(now * 0.12 + st.seed) * 0.25, -0.32
			elseif ph == "Confronting" then
				rate = 0 -- frozen where they were
			elseif ph == "Confronted" or ph == "NoteRead" then
				if key == "Bacon" then
					yaw, pitch = lookYaw(neck, VEND_POS), -0.05 -- staring at the machine
				else
					yaw, pitch, rate = sin(now * 9) * 0.05, -0.45, 6 -- head down, trembling
				end
			end
			st.yaw = approach(st.yaw, yaw, rate, dt)
			st.pitch = approach(st.pitch, pitch, rate, dt)
			neck.C0 = CFrame.new(st.c0.Position) * CFrame.Angles(st.pitch, st.yaw, 0) * st.c0.Rotation
		end
	end
end

-- the security cameras start following you once he's dropped the act
local function updateCams(dt)
	loadCams()
	local pi = phaseIndex()
	local root = myRoot()
	local blinkOn = (os.clock() % 1.2) < 0.6
	for m, c in cams do
		if not m.Parent then
			cams[m] = nil
		else
			local want = c.home
			if (pi == 5 or pi == 6) and root and (root.Position - c.home.Position).Magnitude < 120 then
				want = CFrame.lookAt(c.home.Position, root.Position + Vector3.new(0, 1.5, 0))
			end
			c.now = c.now:Lerp(want, 1 - exp(-dt * 3))
			c.body.CFrame = c.now
			c.lens.CFrame = c.now * c.lensRel
			c.led.CFrame = c.now * c.ledRel
			c.led.Transparency = if pi >= 5 or blinkOn then 0 else 0.8
		end
	end
end

-- the carts turn to face the vending machine, and creep towards it while you aren't looking
local carts = {}
local function updateCarts()
	local folder = extras:FindFirstChild("Carts")
	if not folder then
		return
	end
	local pi = phaseIndex()
	local t = phaseTime()
	for _, m in folder:GetChildren() do
		if m:GetAttribute("HeldBy") or m:GetAttribute("Moved") then
			carts[m] = nil -- someone has pushed this one; it stays where they left it
			continue
		end
		local st = carts[m]
		if not st and m:IsA("Model") and m.PrimaryPart then
			st = { home = m:GetPivot(), now = m:GetPivot() }
			carts[m] = st
		end
		if st then
			local want = st.home
			if pi >= 5 and pi <= 7 then
				local pos = st.home.Position
				local face = Vector3.new(VEND_POS.X, pos.Y, VEND_POS.Z)
				if pi >= 6 then
					local dir = face - pos
					local dist = math.max(0, math.min(t * 0.06, 7, dir.Magnitude - 12))
					-- V18: never slide through a shelf on the way
					if dist > 0 then
						local params = RaycastParams.new()
						params.FilterType = Enum.RaycastFilterType.Exclude
						params.FilterDescendantsInstances = { m, folder }
						local hit = workspace:Raycast(pos + Vector3.new(0, 1.5, 0), dir.Unit * (dist + 2.6), params)
						if hit then
							dist = math.max(0, math.min(dist, hit.Distance - 2.6))
						end
					end
					pos += dir.Unit * dist
				end
				want = CFrame.lookAt(pos, Vector3.new(VEND_POS.X, pos.Y, VEND_POS.Z))
				-- turning in place mustn't swing its nose into a shelf either
				local bbCF, size = m:GetBoundingBox()
				local offset = m:GetPivot():ToObjectSpace(bbCF)
				local box = OverlapParams.new()
				box.FilterType = Enum.RaycastFilterType.Exclude
				box.FilterDescendantsInstances = { m, folder, workspace.Terrain }
				-- (lifted off the floor so the floor itself never counts)
				local blockers = workspace:GetPartBoundsInBox(want * offset + Vector3.new(0, size.Y * 0.2, 0), Vector3.new(size.X * 0.85, size.Y * 0.5, size.Z * 0.85), box)
				for _, b in blockers do
					if b.CanCollide or b.Transparency < 1 then -- shelves are visible meshes with invisible collision proxies
						want = st.home
						break
					end
				end
			end
			local moved = (want.Position - st.now.Position).Magnitude > 0.05 or (want.LookVector - st.now.LookVector).Magnitude > 0.01
			if moved and not onScreen(st.now.Position, 160) and not onScreen(want.Position, 160) then
				st.now = want
				m:PivotTo(want)
			end
		end
	end
end

-- the security room: its tired light, the clock, the monitors, the board and the poster
local nextLampFlick, lampFlickUntil = 0, 0
local function updateRoom(now)
	local room = extras:FindFirstChild("SecurityRoom")
	if not room then
		return
	end
	local pi = phaseIndex()
	local lamp = room:FindFirstChild("SecurityLight")
	local light = lamp and lamp:FindFirstChildOfClass("PointLight")
	if light then
		if now >= nextLampFlick then
			nextLampFlick = now + rng:NextNumber(4, 14) / (1 + pi * 0.3)
			lampFlickUntil = now + rng:NextNumber(0.1, 0.5)
		end
		local off = now < lampFlickUntil and rng:NextNumber() < 0.6
		light.Brightness = if off then 0.05 else 0.9
		lamp.Material = if off then SMOOTH else Enum.Material.Neon
	end
	local clock = room:FindFirstChild("WallClock")
	local clockText = clock and clock:FindFirstChild("Time", true)
	if clockText then
		clockText.Text = if (now % 1) < 0.5 then "03:14" else "03 14"
	end
	loadCams()
	local labels = {}
	for _, c in cams do
		table.insert(labels, c.label)
	end
	table.sort(labels)
	for i = 1, 5 do
		local monitor = room:FindFirstChild("Monitor" .. i)
		local label = monitor and monitor:FindFirstChild("Label", true)
		if label then
			local text
			if i == 1 then
				text = "NIGHT LOG\n> " .. (if (now % 1) < 0.5 then "_" else " ")
			elseif i == 2 then
				text = "CAMERAS\n" .. #labels .. " ONLINE"
			elseif #labels > 0 then
				text = labels[(math.floor(now / 4) + i) % #labels + 1] .. "\n\u{25CF} REC"
			else
				text = "NO SIGNAL"
			end
			if i == 5 and pi >= 5 and rng:NextNumber() < 0.08 then
				text = "I SEE YOU"
			elseif i == 4 and pi >= 3 and (math.floor(now / 4) % 5 == 0) then
				text = "CAM 13  AISLE 13\n\u{25CF} REC"
			end
			label.Text = text
		end
	end
	-- the people in the photos
	local board = room:FindFirstChild("NoticeBoard")
	if board then
		for i = 1, 3 do
			local photo = board:FindFirstChild("Photo" .. i, true)
			if photo then
				local face, caption = photo:FindFirstChild("Face"), photo:FindFirstChild("Caption")
				if face then
					face.Text = if pi >= 5 then ":)" else "?"
				end
				if caption and i == 3 then
					caption.Text = if pi >= 6 then string.upper(player.DisplayName) else "M. SHEEPP0"
				end
			end
		end
		local dates = board:FindFirstChild("Dates", true)
		if dates then
			dates.Text = if pi >= 5 then "JAN 1971 - ... - TODAY - FOREVER" else "JAN 1971 - FEB 1971 - MAR 1971 - ..."
		end
	end
	local poster = room:FindFirstChild("MissingPoster")
	local posterFace = poster and poster:FindFirstChild("Face", true)
	if posterFace then
		posterFace.Text = if pi >= 6 then "" elseif pi >= 5 then ":)" else ":("
	end
end

-- the rest of the store: the hanging ads, the produce, the staff room TV, the maintenance room's
-- hum and knocking pipes, and the wheels of a cart someone is pushing
local adBase, produceBase, rattles = {}, {}, {}
local adFlashPart, adFlashUntil = nil, 0
local maintHum = nil
local nextPipeKnock = os.clock() + 20
local MAINT_PANELS = Vector3.new(-21, F + 5, 78)
local MAINT_PIPES = Vector3.new(-9.6, F + 7.5, 69)
local function updateDressing(now)
	local pi = phaseIndex()
	local stage = if pi >= 5 then 3 elseif pi >= 3 then 2 else 1
	local ads = extras:FindFirstChild("Ads")
	if ads then
		-- just after you've met him, now and then one of them says the wrong thing for a moment
		if pi == 2 and now > adFlashUntil and rng:NextNumber() < 0.01 then
			local list = ads:GetChildren()
			local pick = list[rng:NextInteger(1, math.max(1, #list))]
			if pick and pick:IsA("BasePart") and onScreen(pick.Position, 120) then
				adFlashPart, adFlashUntil = pick, now + 0.35
			end
		end
		for _, ad in ads:GetChildren() do
			local texts = Data.Ads[ad:GetAttribute("AdIndex") or 0]
			if texts and ad:IsA("BasePart") then
				local want = texts[if ad == adFlashPart and now < adFlashUntil then 2 else stage]
				for _, gui in ad:GetChildren() do
					local label = gui:FindFirstChild("AdText")
					if label and label.Text ~= want then
						label.Text = want
					end
				end
				adBase[ad] = adBase[ad] or ad.Color
				local color = if stage == 3 then Color3.fromRGB(46, 8, 10) else adBase[ad]
				if ad.Color ~= color then
					ad.Color = color
				end
			end
		end
	end
	local produce = extras:FindFirstChild("Produce")
	if produce then
		for _, p in produce:GetChildren() do
			if p:IsA("BasePart") and p:GetAttribute("Produce") then
				produceBase[p] = produceBase[p] or p.Color
				local want = if stage == 3 then produceBase[p]:Lerp(Color3.fromRGB(70, 62, 46), 0.75) elseif stage == 2 then produceBase[p]:Lerp(Color3.fromRGB(110, 100, 80), 0.25) else produceBase[p]
				if p.Color ~= want then
					p.Color = want
				end
			end
		end
	end
	local breakRoom = extras:FindFirstChild("BreakRoom")
	local tv = breakRoom and breakRoom:FindFirstChild("TV")
	local static = tv and tv:FindFirstChild("Static", true)
	if static then
		static.TileSize = UDim2.fromOffset(rng:NextInteger(100, 170), rng:NextInteger(36, 64))
	end
	if extras:FindFirstChild("Maintenance") then
		if not maintHum then
			maintHum = loopAt("Buzz", MAINT_PANELS, { Volume = 0.2, PlaybackSpeed = 1.15, RollOffMinDistance = 4, RollOffMaxDistance = 34 })
		end
		local root = myRoot()
		if pi <= 6 and root and (root.Position - MAINT_PIPES).Magnitude < 30 and now >= nextPipeKnock then
			nextPipeKnock = now + (if pi >= 5 then rng:NextNumber(8, 16) else rng:NextNumber(18, 35))
			for k = 1, rng:NextInteger(2, 4) do
				task.delay(k * 0.35, function()
					play("Knock", { Volume = 0.55, PlaybackSpeed = rng:NextNumber(0.8, 1.1), RollOffMaxDistance = 40 }, MAINT_PIPES + Vector3.new(0, 0, rng:NextNumber(-8, 8)))
				end)
			end
		end
	end
	local cartFolder = extras:FindFirstChild("Carts")
	if cartFolder then
		for _, cart in cartFolder:GetChildren() do
			local base = cart:IsA("Model") and cart.PrimaryPart
			if base then
				local s = rattles[cart]
				if not s then
					local template = soundFolder:FindFirstChild("Rumble")
					if template then
						s = template:Clone()
						s.Name = "CartRattle"
						s.Looped = true
						s.Volume = 0
						s.PlaybackSpeed = 2.2
						s.RollOffMaxDistance = 60
						s.Parent = base
						s:Play()
						rattles[cart] = s
					end
				end
				if s then
					local speed = if cart:GetAttribute("HeldBy") then base.AssemblyLinearVelocity.Magnitude else 0
					s.Volume = clamp(speed / 16, 0, 1) * 0.35
				end
			end
		end
	end
end

-- the tunnel during the chase: the beacons before the exit flash, and the pipes knock and groan
local tunnelBeacons = {}
local nextTunnelNoise = 0
local function updateTunnel(now)
	if phase() ~= "Chase" then
		return
	end
	local root = myRoot()
	if not root or root.Position.Y > -250 then
		return
	end
	if #tunnelBeacons == 0 then
		local tunnel = workspace:FindFirstChild("PlumbingTunnel")
		local dressing = tunnel and tunnel:FindFirstChild("Story")
		if dressing then
			for _, b in dressing:GetChildren() do
				if b:GetAttribute("Beacon") then
					table.insert(tunnelBeacons, b)
				end
			end
		end
	end
	local on = (now % 0.8) < 0.4
	for i, b in tunnelBeacons do
		local lit = if i % 2 == 0 then on else not on
		b.Material = if lit then Enum.Material.Neon else SMOOTH
		local light = b:FindFirstChildOfClass("PointLight")
		if light then
			light.Enabled = lit
		end
	end
	if now >= nextTunnelNoise then
		nextTunnelNoise = now + rng:NextNumber(4, 9)
		local pick = rng:NextInteger(1, 3)
		local name = if pick == 1 then "Knock" elseif pick == 2 then "Clang" else "Creak"
		play(name, { Volume = rng:NextNumber(0.3, 0.5), PlaybackSpeed = rng:NextNumber(0.55, 0.85), RollOffMaxDistance = 90 }, root.Position + Vector3.new(rng:NextNumber(-40, 40), 4, rng:NextNumber(-6, 6)))
	end
end

----------------------------------------------------------------------
-- Every frame / every so often
----------------------------------------------------------------------

-- the EXIT: out through the doors... and back in at aisle 1
player:GetAttributeChangedSignal("ExitLoopAt"):Connect(function()
	local at = player:GetAttribute("ExitLoopAt")
	if typeof(at) ~= "number" or serverNow() - at > 3 then
		return
	end
	camera():SetAttribute("VHSGlitch", os.clock())
	blip("Static", { Volume = 0.25 }, nil, 0.5)
	play("Whoosh", { Volume = 0.4, PlaybackSpeed = 0.7 })
	local loops = player:GetAttribute("ExitLoops") or 1
	if loops <= 1 then
		toast("AISLE 1", "the exit doors lead back to aisle 1", AMBER)
	elseif loops == 2 then
		toast("AISLE 1", "again.", AMBER)
	else
		toast("THERE IS ONE EXIT", "and it isn't that one", RED)
	end
end)

story:GetAttributeChangedSignal("Phase"):Connect(function()
	if phaseIndex() >= 7 then
		-- the cutscene takes the camera; don't fight it
		exitCCTV(true)
		closeDoc()
		stopCurrent()
	end
end)

local fast, slow, tick = 0, 0, 0
RunService.Heartbeat:Connect(function(dt)
	local now = os.clock()
	updateVending(now, dt)
	fast += dt
	if fast >= 1 / 20 then
		updateNpcs(now, fast)
		updateCams(fast)
		fast = 0
	end
	slow += dt
	if slow >= 0.25 then
		slow = 0
		updateCarts()
		updateRoom(now)
		updateDressing(now)
		updateTunnel(now)
	end
	tick += dt
	if tick >= 1 then
		tick = 0
		if current and serverNow() >= current.ends then
			stopCurrent()
		end
		-- the keycard is no use to you twice
		if player:GetAttribute("Keycard") then
			local card = extras:FindFirstChild("StaffKeycard")
			local prompt = card and card:FindFirstChildOfClass("ProximityPrompt")
			if prompt and prompt.Enabled then
				prompt.Enabled = false
			end
		end
		-- your own hallucinations
		if now >= localNext then
			local gap = Data.LocalGap[phase()]
			if gap and myRoot() then
				local id = rollLocal(phase())
				if id then
					runLocal(id)
				end
				localNext = now + rng:NextNumber(gap[1], gap[2])
			else
				localNext = now + 10
			end
		end
	end
end)

task.defer(syncEvent) -- an event may already be going on when you arrive

-- V18: Level1Client (blackout, NPCs, dreams, departments) shows its notes and toasts through here,
-- so everything you read looks the same and counts towards DISCOVERIES.
do
	local bridge = Instance.new("BindableEvent")
	bridge.Name = "MarketUIBridge"
	bridge.Event:Connect(function(kind, a, b, c)
		if kind == "toast" then
			toast(a, b, if c == "red" then RED elseif c == "amber" then AMBER else c)
		elseif kind == "doc" then
			showDocId(a)
		elseif kind == "rawdoc" then
			showDoc(a)
		end
	end)
	bridge.Parent = script.Parent
end
