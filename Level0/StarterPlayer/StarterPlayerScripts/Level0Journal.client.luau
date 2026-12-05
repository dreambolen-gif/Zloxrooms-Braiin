-- Level 0 journal and screens (client)
--   * Terminals: an in-world desktop on the abandoned computers. The lower the sanity, the
--     less you can trust what's on the screen.
--   * Phone calls: what you hear when you answer a ringing phone.
--   * Discoveries: notes, documents, photographs, cassettes and odd objects open in a reader
--     and go into your journal (things you've already found vanish from your world).
--   * Journal (J / gamepad Select / the JOURNAL touch button): this run's finds, your all-time
--     collection, and the optional objectives.
--   * The maintenance keypad, and the view from inside a locker (E / Space / LEAVE to get out).
-- Everything here is display only; the server decides what you found and what it says.

local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
if player:GetAttribute("ReducedEffects") == nil then
	player:SetAttribute("ReducedEffects", game:GetService("GuiService").ReducedMotionEnabled)
end
local playerGui = player:WaitForChild("PlayerGui")
local level0 = ReplicatedStorage:WaitForChild("Level0")
local Lore = require(level0:WaitForChild("Lore"))
local TouchLayout = require(level0:WaitForChild("TouchLayout"))
local remotes = level0:WaitForChild("Remotes")
local sounds = level0:WaitForChild("Sounds")

local OSD_FONT = Font.new("rbxasset://fonts/families/Inconsolata.json", Enum.FontWeight.Bold)
local CODE_FONT = Font.fromEnum(Enum.Font.Code)
local TYPE_FONT = Font.fromEnum(Enum.Font.SpecialElite)
local HAND_FONT = Font.fromEnum(Enum.Font.IndieFlower)
local OSD = Color3.fromRGB(242, 242, 232)
local GREEN = Color3.fromRGB(120, 255, 140)
local AMBER = Color3.fromRGB(255, 176, 64)
local DIM = Color3.fromRGB(150, 150, 140)

local rng = Random.new()
local joinedAt = os.clock()

local function play(name, volume, speed)
	local t = sounds:FindFirstChild(name)
	if t then
		local s = t:Clone()
		s.Volume = volume or s.Volume
		s.PlaybackSpeed = speed or 1
		s.Parent = SoundService
		s:Play()
		task.delay(8, function()
			s:Destroy()
		end)
	end
end

local function new(class, props, parent)
	local inst = Instance.new(class)
	for k, v in props do
		inst[k] = v
	end
	inst.Parent = parent
	return inst
end

local gui = new("ScreenGui", { Name = "Level0Journal", IgnoreGuiInset = true, ResetOnSpawn = false, DisplayOrder = 30, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, playerGui)

local function sizeFor(w, h)
	local viewport = workspace.CurrentCamera.ViewportSize
	return UDim2.fromOffset(math.min(w, viewport.X * 0.94), math.min(h, viewport.Y * 0.86))
end

local function panel(name, color)
	local frame = new("Frame", {
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		BackgroundColor3 = color or Color3.fromRGB(8, 10, 8),
		BackgroundTransparency = 0.04,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 10,
	}, gui)
	new("UICorner", { CornerRadius = UDim.new(0, 6) }, frame)
	new("UIStroke", { Color = OSD, Transparency = 0.6, Thickness = 1.5 }, frame)
	-- frees the mouse from first person while the panel is open
	new("TextButton", { Name = "Modal", Modal = true, BackgroundTransparency = 1, Text = "", Size = UDim2.fromScale(0, 0) }, frame)
	return frame
end

local function closeButton(parent, onClick)
	local b = new("TextButton", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 8),
		Size = UDim2.fromOffset(40, 32),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.3,
		FontFace = OSD_FONT,
		Text = "X",
		TextSize = 20,
		TextColor3 = OSD,
		ZIndex = 14,
	}, parent)
	new("UICorner", { CornerRadius = UDim.new(0, 4) }, b)
	b.Activated:Connect(onClick)
	return b
end

local function textSize(frame)
	return math.clamp(math.floor(frame.AbsoluteSize.Y / 24), 13, 20)
end

local Desktop = require(script:WaitForChild("Workstation"))
local releaseDesktop
local objectivesText
local openPanel = nil
local panelWidth, panelHeight
local openedAt = nil -- where you were standing when a terminal / call opened
local function closeAll()
	player:SetAttribute("ReadingTerminal", nil)
	if releaseDesktop then
		releaseDesktop()
		releaseDesktop = nil
	end
	openedAt = nil
	for _, child in gui:GetChildren() do
		if child:IsA("Frame") and child:GetAttribute("Modal") then
			child.Visible = false
		end
	end
	openPanel = nil
	panelWidth, panelHeight = nil, nil
end

local function show(frame, w, h)
	closeAll()
	panelWidth, panelHeight = w, h
	frame.Size = sizeFor(w, h)
	frame.Visible = true
	frame:SetAttribute("Modal", true)
	openPanel = frame
end

-- Escape / B / Backspace closes whatever is open.
UserInputService.InputBegan:Connect(function(input, processed)
	if processed or not openPanel then
		return
	end
	if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.ButtonB or input.KeyCode == Enum.KeyCode.Backspace then
		closeAll()
	end
end)

----------------------------------------------------------------------
-- Terminal
----------------------------------------------------------------------

local term = panel("Terminal", Color3.fromRGB(4, 12, 6))
term:SetAttribute("Modal", true)
local termHeader = new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 10), Size = UDim2.new(1, -70, 0, 22), FontFace = CODE_FONT, TextColor3 = GREEN, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 12 }, term)
local fileList = new("ScrollingFrame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(10, 40), Size = UDim2.new(0.34, -14, 1, -50), ScrollBarThickness = 4, ScrollBarImageColor3 = GREEN, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, BorderSizePixel = 0, ZIndex = 12 }, term)
new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, fileList)
local fileBody = new("ScrollingFrame", { BackgroundColor3 = Color3.fromRGB(0, 0, 0), BackgroundTransparency = 0.4, Position = UDim2.new(0.34, 0, 0, 40), Size = UDim2.new(0.66, -10, 1, -50), ScrollBarThickness = 4, ScrollBarImageColor3 = GREEN, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, BorderSizePixel = 0, ZIndex = 12 }, term)
local fileText = new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(8, 6), Size = UDim2.new(1, -16, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, FontFace = CODE_FONT, TextColor3 = GREEN, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = "", ZIndex = 13 }, fileBody)
closeButton(term, closeAll)
local scan = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 15 }, term)
for y = 0, 60 do
	new("Frame", { BorderSizePixel = 0, BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.82, Position = UDim2.fromScale(0, y / 60), Size = UDim2.new(1, 0, 0, 1), ZIndex = 15 }, scan)
end

local typing = nil
local GLYPHS = { "#", "%", "@", "?", "\u{2588}", "\u{2593}", "\u{2591}", "&" }
local CREEP = { "it's behind you", "STOP READING", "you were here before", "turn around", "it can hear the keys", "{PLAYER} {PLAYER} {PLAYER}" }

local function vars()
	local minutes = math.floor((os.clock() - joinedAt) / 60)
	local start = level0:GetAttribute("LevelStart")
	if typeof(start) == "number" then
		minutes = math.floor((workspace:GetServerTimeNow() - start) / 60)
	end
	return { PLAYER = player.DisplayName, MINUTES = tostring(math.max(1, minutes)), TIME = DateTime.now():FormatLocalTime("h:mm", "en-us") }
end

-- The lower the sanity, the less trustworthy the screen.
local function corrupt(text)
	local sanity = level0:GetAttribute("Sanity") or 100
	if sanity >= 40 then
		return text
	end
	local rate = (40 - sanity) / 40 * 0.12
	local out = {}
	for _, ch in string.split(text, "") do
		if ch ~= "\n" and ch ~= " " and rng:NextNumber() < rate then
			table.insert(out, GLYPHS[rng:NextInteger(1, #GLYPHS)])
		else
			table.insert(out, ch)
		end
	end
	local result = table.concat(out)
	if sanity < 15 then
		local lines = string.split(result, "\n")
		table.insert(lines, rng:NextInteger(1, #lines + 1), string.upper(CREEP[rng:NextInteger(1, #CREEP)]))
		result = table.concat(lines, "\n")
	end
	return Lore.fill(result, vars())
end

local function typeInto(label, text, speed)
	local token = {}
	typing = token
	label.Text = ""
	task.spawn(function()
		local shown = 0
		while shown < #text do
			if typing ~= token then
				return
			end
			shown = math.min(#text, shown + (speed or 6))
			label.Text = string.sub(text, 1, shown)
			task.wait(1 / 60)
		end
	end)
end

local function openTerminal(data)
	closeAll()
	if typeof(data.screen) ~= "Instance" or not data.screen:IsA("BasePart") then return end
	if (level0:GetAttribute("Sanity") or 100) <= 0.5 and rng:NextNumber() < 0.45 then
		table.insert(data.files, {name="for_you.txt", text="hello {PLAYER}\n\ni can see you reading this.\n\ndon't turn around yet."})
	end
	releaseDesktop = Desktop.open(data, gui, {
		close = closeAll,
		file = function(file)
			play("Typing", 0.25)
			local text = Lore.fill(file.text, vars())
			return if file.critical then text else corrupt(text)
		end,
		tasks = function()
			local text = objectivesText()
			return (text:gsub("<[^>]+>", ""))
		end,
	})
	if releaseDesktop then
		player:SetAttribute("ReadingTerminal", true)
		openPanel = term
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		openedAt = root and root.Position
		play("Typing", 0.4)
	end
end

local function openCall(text, header)
	show(term, 560, 300)
	player:SetAttribute("ReadingTerminal", true)
	local character = player.Character
	openedAt = character and character:FindFirstChild("HumanoidRootPart") and character.HumanoidRootPart.Position
	for _, child in fileList:GetChildren() do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	termHeader.Text = header or "INCOMING CALL  -  LINE 0"
	fileText.TextSize = textSize(term) + 1
	typeInto(fileText, Lore.fill(text, vars()), 2)
	play("Flicker", 0.6, 0.6)
end

remotes.Terminal.OnClientEvent:Connect(function(data)
	if typeof(data) ~= "table" then
		return
	end
	if data.phone then
		openCall(tostring(data.phone), if typeof(data.header) == "string" then data.header else nil)
	else
		openTerminal(data)
	end
end)

----------------------------------------------------------------------
-- Discoveries and the journal
----------------------------------------------------------------------

local found = { all = {}, run = {} }
local reader = panel("Reader", Color3.fromRGB(222, 214, 190))
local readerKind = new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(18, 12), Size = UDim2.new(1, -80, 0, 18), FontFace = OSD_FONT, TextSize = 14, TextColor3 = Color3.fromRGB(110, 90, 60), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 12 }, reader)
local readerTitle = new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(18, 32), Size = UDim2.new(1, -80, 0, 30), FontFace = TYPE_FONT, TextSize = 24, TextColor3 = Color3.fromRGB(30, 26, 20), TextXAlignment = Enum.TextXAlignment.Left, TextScaled = true, ZIndex = 12 }, reader)
local readerBody = new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(18, 72), Size = UDim2.new(1, -36, 1, -110), FontFace = TYPE_FONT, TextColor3 = Color3.fromRGB(40, 34, 26), TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 12 }, reader)
local readerFoot = new("TextLabel", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 18, 1, -10), Size = UDim2.new(1, -36, 0, 18), FontFace = OSD_FONT, TextSize = 14, TextColor3 = Color3.fromRGB(120, 60, 40), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 12 }, reader)
local readerClose = closeButton(reader, closeAll)
readerClose.BackgroundColor3 = Color3.fromRGB(60, 50, 40)

local KIND_NAMES = { NOTE = "NOTE", DOCUMENT = "DOCUMENT", PHOTO = "PHOTOGRAPH", RECORDING = "CASSETTE TRANSCRIPT", OBJECT = "ODD OBJECT" }

local function openEntry(id, info)
	local entry = Lore.Entries[id]
	if not entry then
		return
	end
	show(reader, 560, 400)
	readerKind.Text = (KIND_NAMES[entry.kind] or "FOUND") .. "  -  " .. (Lore.Sets[entry.set] or "")
	readerTitle.Text = entry.title
	readerBody.FontFace = if entry.kind == "NOTE" then HAND_FONT else TYPE_FONT
	readerBody.TextSize = textSize(reader) + (if entry.kind == "NOTE" then 3 else 0)
	readerBody.Text = Lore.fill(entry.text, vars())
	local foot = {}
	if info and info.sharedBy then
		table.insert(foot, string.upper(info.sharedBy) .. " FOUND THIS")
	end
	if info and info.new then
		table.insert(foot, "NEW - ADDED TO YOUR JOURNAL")
	end
	readerFoot.Text = table.concat(foot, "   ")
end

-- things you've already found are gone from your copy of the world
local function hideFound()
	for _, model in CollectionService:GetTagged("Level0Collectible") do
		local id = model:GetAttribute("EntryId")
		if id and found.run[id] then
			model:Destroy()
		end
	end
end
CollectionService:GetInstanceAddedSignal("Level0Collectible"):Connect(function(model)
	task.defer(function()
		local id = model:GetAttribute("EntryId")
		if id and found.run[id] then
			model:Destroy()
		end
	end)
end)

local refreshJournal -- forward

remotes.Journal.OnClientEvent:Connect(function(kind, a, b)
	if kind == "sync" and typeof(a) == "table" then
		found.all, found.run = {}, {}
		for _, id in a.all or {} do
			found.all[id] = true
		end
		for _, id in a.run or {} do
			found.run[id] = true
		end
		hideFound()
		if refreshJournal then
			refreshJournal()
		end
	elseif kind == "found" and typeof(a) == "string" then
		found.all[a] = true
		found.run[a] = true
		play("Flicker", 0.4, 1.4)
		openEntry(a, b)
		hideFound()
		if refreshJournal then
			refreshJournal()
		end
	elseif kind == "paper" and typeof(a) == "table" then
		-- a loose page (the copier): read it here, it doesn't go in the journal
		play("Typing", 0.3, 1.2)
		show(reader, 560, 400)
		readerKind.Text = tostring(a.kind or "PHOTOCOPY")
		readerTitle.Text = tostring(a.title or "")
		readerBody.FontFace = TYPE_FONT
		readerBody.TextSize = textSize(reader)
		readerBody.Text = Lore.fill(tostring(a.text or ""), vars())
		readerFoot.Text = tostring(a.foot or "")
	end
end)

local journal = panel("Journal", Color3.fromRGB(16, 15, 12))
local jTitle = new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(16, 10), Size = UDim2.new(1, -80, 0, 26), FontFace = OSD_FONT, TextSize = 22, TextColor3 = OSD, TextXAlignment = Enum.TextXAlignment.Left, Text = "JOURNAL", ZIndex = 12 }, journal)
closeButton(journal, closeAll)
local effectsButton = new("TextButton", {
	Name = "ReducedEffectsToggle", Position = UDim2.new(0.42, 6, 1, -50),
	Size = UDim2.new(0.58, -18, 0, 44), BackgroundColor3 = Color3.fromRGB(48, 47, 37),
	FontFace = OSD_FONT, TextSize = 16, TextColor3 = OSD, Selectable = true, ZIndex = 13,
}, journal)
local function refreshEffectsButton()
	effectsButton.Text = if player:GetAttribute("ReducedEffects") then "Reduced effects: ON" else "Reduced effects: OFF"
end
refreshEffectsButton()
player:GetAttributeChangedSignal("ReducedEffects"):Connect(refreshEffectsButton)
effectsButton.Activated:Connect(function()
	player:SetAttribute("ReducedEffects", not player:GetAttribute("ReducedEffects"))
end)
local jObjectives = new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(16, 42), Size = UDim2.new(1, -32, 0, 70), FontFace = OSD_FONT, TextSize = 15, TextColor3 = OSD, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, RichText = true, ZIndex = 12 }, journal)
local jList = new("ScrollingFrame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 118), Size = UDim2.new(0.42, -12, 1, -128), ScrollBarThickness = 4, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, BorderSizePixel = 0, ZIndex = 12 }, journal)
new("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder }, jList)
local jText = new("TextLabel", { BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.5, Position = UDim2.new(0.42, 6, 0, 118), Size = UDim2.new(0.58, -18, 1, -174), FontFace = TYPE_FONT, TextColor3 = Color3.fromRGB(220, 214, 196), TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = "", ZIndex = 12 }, journal)
new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 6) }, jText)

objectivesText = function()
	local raw = level0:GetAttribute("Objectives")
	local ok, list = pcall(function()
		return HttpService:JSONDecode(raw)
	end)
	if not ok or typeof(list) ~= "table" or #list == 0 then
		return "OBJECTIVES: none yet", {}
	end
	local lines = { "OPTIONAL OBJECTIVES (each restores sanity; all three earn a life):" }
	for _, o in list do
		table.insert(lines, (if o.done then "<font color=\"#7CFF8C\">[X] " else "[ ] ") .. tostring(o.text) .. (if o.done then "</font>" else ""))
	end
	return table.concat(lines, "\n"), list
end

function refreshJournal()
	jObjectives.Text = (objectivesText())
	local total, have, run = #Lore.Order, 0, 0
	for _ in found.all do
		have += 1
	end
	for _ in found.run do
		run += 1
	end
	jTitle.Text = string.format("JOURNAL   this run %d   all time %d/%d", run, have, total)
	for _, child in jList:GetChildren() do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	for i, id in Lore.Order do
		local entry = Lore.Entries[id]
		local known = found.all[id]
		local b = new("TextButton", {
			LayoutOrder = i,
			Size = UDim2.new(1, -6, 0, 24),
			BackgroundColor3 = if found.run[id] then Color3.fromRGB(46, 42, 30) else Color3.fromRGB(26, 25, 22),
			BackgroundTransparency = 0.1,
			FontFace = OSD_FONT,
			TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextColor3 = if known then OSD else DIM,
			Text = if known then (if found.run[id] then "* " else "  ") .. entry.title else "  ??????",
			ZIndex = 13,
		}, jList)
		new("UIPadding", { PaddingLeft = UDim.new(0, 6) }, b)
		b.Activated:Connect(function()
			jText.TextSize = textSize(journal)
			if known then
				jText.FontFace = if entry.kind == "NOTE" then HAND_FONT else TYPE_FONT
				jText.Text = entry.title .. "\n\n" .. Lore.fill(entry.text, vars())
			else
				jText.FontFace = TYPE_FONT
				jText.Text = "You haven't found this yet. (" .. (Lore.Sets[entry.set] or "") .. ")"
			end
		end)
	end
end

local function toggleJournal()
	if openPanel == journal then
		closeAll()
		return
	end
	refreshJournal()
	show(journal, 700, 470)
	jText.Text = "Pick something from the list.\n\n* = found this run"
	jText.TextSize = textSize(journal)
end

ContextActionService:BindAction("Level0Journal", function(_, state)
	if state == Enum.UserInputState.Begin then
		toggleJournal()
	end
	return Enum.ContextActionResult.Sink
end, false, Enum.KeyCode.J, Enum.KeyCode.ButtonSelect)

-- touch button
local touchGui = new("ScreenGui", { Name = "JournalHUD", ResetOnSpawn = false, DisplayOrder = 4 }, playerGui)
local jButton = new("TextButton", { Name = "JournalButton", AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.45, Text = "", Visible = false, AutoButtonColor = false }, touchGui)
new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, jButton)
new("UIStroke", { Color = OSD, Transparency = 0.35, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, jButton)
new("TextLabel", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.78, 0.3), FontFace = OSD_FONT, Text = "JOURNAL", TextScaled = true, TextColor3 = OSD }, jButton)
jButton.Activated:Connect(toggleJournal)

-- Objectives flash up on the camcorder readout when they change.
local overlay = playerGui:WaitForChild("VHSOverlay", 10)
local picture = overlay and overlay:FindFirstChild("Picture") or gui
local objHud = new("TextLabel", { Name = "Objectives", BackgroundTransparency = 1, Position = UDim2.fromScale(0.085, 0.248), Size = UDim2.fromScale(0.6, 0.14), FontFace = OSD_FONT, TextColor3 = OSD, TextStrokeTransparency = 0.7, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, RichText = true, TextTransparency = 1, ZIndex = 5 }, picture)
local objShownAt = -math.huge
level0:GetAttributeChangedSignal("Objectives"):Connect(function()
	objShownAt = os.clock()
	if openPanel == journal then
		refreshJournal()
	end
end)

----------------------------------------------------------------------
-- Maintenance keypad
----------------------------------------------------------------------

local keypad = panel("Keypad", Color3.fromRGB(30, 32, 30))
local keyDisplay = new("TextLabel", { BackgroundColor3 = Color3.fromRGB(10, 20, 12), Position = UDim2.new(0.1, 0, 0, 44), Size = UDim2.new(0.8, 0, 0, 46), FontFace = CODE_FONT, TextSize = 30, TextColor3 = GREEN, Text = "____", ZIndex = 12 }, keypad)
new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 10), Size = UDim2.new(1, -70, 0, 24), FontFace = OSD_FONT, TextSize = 18, TextColor3 = OSD, TextXAlignment = Enum.TextXAlignment.Left, Text = "MAINTENANCE ACCESS", ZIndex = 12 }, keypad)
closeButton(keypad, closeAll)
local entered = ""
local keypadDoor = nil
local grid = new("Frame", { BackgroundTransparency = 1, Position = UDim2.new(0.1, 0, 0, 100), Size = UDim2.new(0.8, 0, 1, -112), ZIndex = 12 }, keypad)
new("UIGridLayout", { CellSize = UDim2.new(1 / 3, -6, 0.25, -6), CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.LayoutOrder }, grid)
local function pressKey(k)
	play("Flicker", 0.3, 2)
	if k == "C" then
		entered = ""
	elseif k == "OK" then
		if #entered == 4 and keypadDoor then
			remotes.Keypad:FireServer(keypadDoor, entered)
		end
		entered = ""
	elseif #entered < 4 then
		entered ..= k
	end
	keyDisplay.Text = entered .. string.rep("_", 4 - #entered)
end
for i, k in { "1", "2", "3", "4", "5", "6", "7", "8", "9", "C", "0", "OK" } do
	local b = new("TextButton", { LayoutOrder = i, BackgroundColor3 = Color3.fromRGB(70, 72, 68), FontFace = OSD_FONT, TextScaled = true, Text = k, TextColor3 = OSD, ZIndex = 13 }, grid)
	new("UICorner", { CornerRadius = UDim.new(0, 6) }, b)
	b.Activated:Connect(function()
		pressKey(k)
	end)
end
UserInputService.InputBegan:Connect(function(input, processed)
	if processed or openPanel ~= keypad then
		return
	end
	local name = input.KeyCode.Name
	local digits = { Zero = "0", One = "1", Two = "2", Three = "3", Four = "4", Five = "5", Six = "6", Seven = "7", Eight = "8", Nine = "9" }
	local d = digits[name] or digits[string.gsub(name, "Keypad", "")]
	if d then
		pressKey(d)
	elseif input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.KeypadEnter then
		pressKey("OK")
	end
end)
-- the keypad prompt (on a door tagged "Level0Keypad") opens this locally
local ProximityPromptService = game:GetService("ProximityPromptService")
ProximityPromptService.PromptTriggered:Connect(function(prompt, who)
	if who ~= player then
		return
	end
	local door = prompt.Parent and prompt.Parent:FindFirstAncestorWhichIsA("Model")
	if prompt.Name == "KeypadPrompt" and door then
		keypadDoor = door
		entered = ""
		keyDisplay.Text = "____"
		show(keypad, 300, 380)
	end
end)

----------------------------------------------------------------------
-- Inside a locker
----------------------------------------------------------------------

local lockerGui = new("ScreenGui", { Name = "LockerView", IgnoreGuiInset = true, ResetOnSpawn = false, DisplayOrder = 20, Enabled = false }, playerGui)
for i = 0, 7 do
	-- dark metal between the vent slits
	new("Frame", { BorderSizePixel = 0, BackgroundColor3 = Color3.fromRGB(8, 9, 8), BackgroundTransparency = 0.02, Position = UDim2.fromScale(0, i / 8), Size = UDim2.new(1, 0, 1 / 8, -14) }, lockerGui)
end
new("TextLabel", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 0.97), Size = UDim2.fromScale(0.6, 0.035), FontFace = OSD_FONT, TextScaled = true, TextColor3 = OSD, TextTransparency = 0.3, Text = "HIDING  -  [E] / [SPACE] LEAVE  -  STAY QUIET" }, lockerGui)
local leaveButton = new("TextButton", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.86), Size = UDim2.fromOffset(150, 52), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.3, FontFace = OSD_FONT, TextScaled = true, Text = "LEAVE", TextColor3 = OSD, Modal = true }, lockerGui)
new("UICorner", { CornerRadius = UDim.new(0, 8) }, leaveButton)
leaveButton.Activated:Connect(function()
	remotes.Hide:FireServer("leave")
end)
local hiddenDoor = nil

local function updateLocker()
	local character = player.Character
	local hidden = character ~= nil and character:GetAttribute("Hidden") == true
	if hidden ~= lockerGui.Enabled then
		lockerGui.Enabled = hidden
		if hidden then
			ContextActionService:BindActionAtPriority("Level0LeaveLocker", function(_, state)
				if state == Enum.UserInputState.Begin then
					remotes.Hide:FireServer("leave")
				end
				return Enum.ContextActionResult.Sink
			end, false, 3000, Enum.KeyCode.E, Enum.KeyCode.Space, Enum.KeyCode.ButtonA)
			for _, locker in CollectionService:GetTagged("Level0Locker") do
				if locker:GetAttribute("Occupant") == player.UserId then
					-- the visible door is the Blender mesh; the LockerDoor part is invisible collision
					hiddenDoor = locker:FindFirstChild("BlenderDoor") or locker:FindFirstChild("LockerDoor")
					if hiddenDoor then
						hiddenDoor.LocalTransparencyModifier = 0.85
					end
				end
			end
		else
			ContextActionService:UnbindAction("Level0LeaveLocker")
			if hiddenDoor then
				hiddenDoor.LocalTransparencyModifier = 0
				hiddenDoor = nil
			end
		end
	end
end

----------------------------------------------------------------------
-- Every frame
----------------------------------------------------------------------

player.CharacterRemoving:Connect(closeAll)
level0:GetAttributeChangedSignal("LevelStart"):Connect(closeAll)
local lastViewport = Vector2.zero
RunService.RenderStepped:Connect(function()
	local camera = workspace.CurrentCamera
	-- never keep a panel up while the monster is right on top of you
	if openPanel and (camera:GetAttribute("VHSInterference") or 0) > 0.7 then
		closeAll()
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local alive = humanoid ~= nil and humanoid.Health > 0
	if openPanel and not alive and openPanel ~= journal then
		closeAll()
	end
	-- walking away from a terminal closes it
	if openPanel == term and openedAt and character and character:FindFirstChild("HumanoidRootPart") then
		if (character.HumanoidRootPart.Position - openedAt).Magnitude > 14 then
			closeAll()
		end
	end
	jButton.Visible = UserInputService.TouchEnabled and not openPanel
	if camera.ViewportSize ~= lastViewport then
		if openPanel and panelWidth and panelHeight then
			openPanel.Size = sizeFor(panelWidth, panelHeight)
		end
		lastViewport = camera.ViewportSize
		local position, size = TouchLayout.slot(3, 0.8)
		jButton.Position = position
		jButton.Size = size
	end
	-- objectives on the readout for a few seconds after they change
	local k = os.clock() - objShownAt
	if k < 9 then
		local text = objectivesText()
		objHud.Text = text
		objHud.TextSize = math.clamp(math.floor(camera.ViewportSize.Y / 46), 11, 18)
		objHud.TextTransparency = if k < 8 then 0.1 else 0.1 + (k - 8)
	elseif objHud.TextTransparency < 1 then
		objHud.TextTransparency = 1
	end
	updateLocker()
end)
