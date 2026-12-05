-- Free Run Unlimited client: movement, pings, HUD/panels, local events, audio manager.
-- Server protocol: FreeRunServer.server.luau (Update types: ping toast cue log station votes run rally
-- regroupRequest markers event caught; Action types: regroup vote regroupAccept leave).
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")
local Lighting = game:GetService("Lighting")
local Debris = game:GetService("Debris")

local FR = RS:WaitForChild("FreeRun")
local Config = require(FR.Config)
local remotes = RS:WaitForChild("FreeRunRemotes")
local ActionRemote = remotes:WaitForChild("Action") :: RemoteEvent
local UpdateRemote = remotes:WaitForChild("Update") :: RemoteEvent
local PingRemote = remotes:WaitForChild("Ping") :: RemoteEvent

local C = Config.Colors
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local fxRng = Random.new() -- audio/effects only; never shared with anything deterministic
local FONT, TITLE = Enum.Font.Code, Enum.Font.Michroma
local STEP_ID = "rbxasset://sounds/action_footsteps_plastic.mp3"
local AMBER_LIGHT = Color3.fromRGB(255, 150, 60)

---------------------------------------------------------------- helpers
local function new(class: string, props: { [string]: any }, parent: Instance?): any
	local i = Instance.new(class)
	for k, v in props do i[k] = v end
	i.Parent = parent
	return i
end

local function stroke(parent: Instance, color: Color3, thickness: number?)
	return new("UIStroke", { Color = color, Thickness = thickness or 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, parent)
end

local function hex(c: Color3): string
	return string.format("#%02X%02X%02X", math.floor(c.R * 255 + .5), math.floor(c.G * 255 + .5), math.floor(c.B * 255 + .5))
end

local function esc(s: any): string
	return (string.gsub(tostring(s), "[&<>\"']", { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;", ["'"] = "&apos;" }))
end

local function sid(key: string): string return "rbxassetid://" .. Config.Sounds[key] end

local function group(name: string): SoundGroup
	local g = SoundService:FindFirstChild(name) or Instance.new("SoundGroup")
	g.Name = name
	g.Parent = SoundService
	return g :: SoundGroup
end
local ambGroup, fxGroup = group("FR_Ambience"), group("FR_Effects")

local localFolder = new("Folder", { Name = "FR_Local" }, workspace)

local function tempPart(pos: Vector3, life: number): Part
	local p = new("Part", {
		Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, Transparency = 1,
		Size = Vector3.one * 0.2, Position = pos,
	}, localFolder)
	Debris:AddItem(p, life)
	return p
end

local function playSound(parent: Instance, id: string, vol: number, speed: number?, grp: SoundGroup, maxDist: number?): Sound
	local s = new("Sound", { SoundId = id, Volume = vol, PlaybackSpeed = speed or 1, RollOffMaxDistance = maxDist or 120, SoundGroup = grp }, parent)
	s.Ended:Once(function() s:Destroy() end)
	Debris:AddItem(s, 15) -- Ended does not fire if the clip fails to load
	s:Play()
	return s
end

local function playCueAt(pos: Vector3, id: string, vol: number, speed: number?, life: number?, maxDist: number?): Sound
	local p = tempPart(pos, (life or 10) + 2)
	return playSound(p, id, vol, speed, fxGroup, maxDist)
end

---------------------------------------------------------------- state
local reducedFlicker = false
player:SetAttribute("ReducedFlicker", false)
local currentZone = "office"
local stamina, exhausted, sprintHeld, touchSprint = 1, false, false, false
local sprintGamepad: Enum.UserInputType? = nil
local logEntries: { any } = {}

---------------------------------------------------------------- UI root
local gui = new("ScreenGui", { Name = "FreeRunUI", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 20, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, playerGui)

-- VHS grain: oversized so random offsets never reveal an edge
local grainGui = new("ScreenGui", { Name = "FreeRunGrain", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 1 }, playerGui)
local grain = new("ImageLabel", {
	BackgroundTransparency = 1, Image = Config.Assets.Grain, ImageTransparency = .93, ScaleType = Enum.ScaleType.Tile,
	TileSize = UDim2.fromOffset(256, 256), Size = UDim2.new(1, 256, 1, 256), Position = UDim2.fromOffset(-128, -128),
	Active = false, ZIndex = 1,
}, grainGui)
task.spawn(function()
	while true do
		grain.Position = UDim2.fromOffset(-fxRng:NextInteger(0, 256), -fxRng:NextInteger(0, 256))
		task.wait(.1)
	end
end)

local hudSector = new("TextLabel", {
	BackgroundTransparency = 1, Font = FONT, TextSize = 16, TextColor3 = C.Dim, TextXAlignment = Enum.TextXAlignment.Left,
	Position = UDim2.fromOffset(14, 62), Size = UDim2.fromOffset(300, 20), Text = "SECTOR 0 · OFFICE",
}, gui)

-- stamina bar + caption strip (bottom centre)
local staminaBack = new("Frame", {
	AnchorPoint = Vector2.new(.5, 1), Position = UDim2.new(.5, 0, 1, -22), Size = UDim2.fromOffset(260, 10),
	BackgroundColor3 = C.Background, BackgroundTransparency = .2,
}, gui)
stroke(staminaBack, C.Line)
local staminaFill = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.Green, BorderSizePixel = 0 }, staminaBack)

local capLabel = new("TextLabel", {
	AnchorPoint = Vector2.new(.5, 1), Position = UDim2.new(.5, 0, 1, -44), Size = UDim2.new(.8, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundColor3 = C.Background, BackgroundTransparency = .35, Font = FONT, TextSize = 20, TextColor3 = C.Text,
	TextWrapped = true, Visible = false, Text = "",
}, gui)
new("UISizeConstraint", { MaxSize = Vector2.new(640, 200) }, capLabel)
new("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4), PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }, capLabel)

local capToken = 0
local function caption(text: string, secs: number?)
	capToken += 1
	local mine = capToken
	capLabel.Text, capLabel.Visible = text, true
	task.delay(secs or 4, function()
		if capToken == mine then capLabel.Visible = false end
	end)
end

-- toasts (top centre)
local toastHolder = new("Frame", { AnchorPoint = Vector2.new(.5, 0), Position = UDim2.new(.5, 0, 0, 12), Size = UDim2.fromOffset(380, 10), BackgroundTransparency = 1 }, gui)
new("UIListLayout", { Padding = UDim.new(0, 6), HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }, toastHolder)

local toastSeq = 0
local function toast(text: string, kind: string?)
	toastSeq += 1
	local f = new("Frame", {
		LayoutOrder = toastSeq, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = C.Panel, BackgroundTransparency = .1,
	}, toastHolder)
	stroke(f, if kind == "warn" then C.Amber else C.Line, if kind == "warn" then 2 else 1)
	new("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6), PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }, f)
	new("TextLabel", {
		Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Font = FONT, TextSize = 16,
		TextColor3 = if kind == "warn" then C.Amber else C.Text, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, Text = text,
	}, f)
	local kids = toastHolder:GetChildren()
	for i = 1, #kids - 6 do
		local k = kids[i]
		if k:IsA("Frame") then k:Destroy() end
	end
	Debris:AddItem(f, 5)
end

-- black fade (caught) + title card
local blackout = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(), BackgroundTransparency = 1, ZIndex = 100, Active = false }, gui)

local card = new("Frame", { AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .4), Size = UDim2.fromOffset(600, 90), BackgroundTransparency = 1, Visible = false, ZIndex = 50 }, gui)
local cardTitle = new("TextLabel", { Size = UDim2.new(1, 0, 0, 44), BackgroundTransparency = 1, Font = TITLE, TextSize = 24, TextColor3 = C.Amber, Text = "" }, card)
local cardSub = new("TextLabel", { Position = UDim2.fromOffset(0, 48), Size = UDim2.new(1, 0, 0, 30), BackgroundTransparency = 1, Font = FONT, TextSize = 20, TextColor3 = C.Text, Text = "" }, card)
local cardToken = 0
local function showCard(title: string, sub: string)
	cardToken += 1
	local mine = cardToken
	cardTitle.Text, cardSub.Text = title, sub
	cardTitle.TextTransparency, cardSub.TextTransparency = 0, 0
	card.Visible = true
	task.delay(2.5, function()
		if cardToken ~= mine then return end
		local ti = TweenInfo.new(.5)
		TweenService:Create(cardTitle, ti, { TextTransparency = 1 }):Play()
		TweenService:Create(cardSub, ti, { TextTransparency = 1 }):Play()
		task.delay(.5, function() if cardToken == mine then card.Visible = false end end)
	end)
end

-- taps arrow: orbits screen centre pointing toward the sound
local tapArrow = new("TextLabel", {
	AnchorPoint = Vector2.new(.5, .5), Size = UDim2.fromOffset(40, 40), BackgroundTransparency = 1, Font = TITLE, TextSize = 28,
	TextColor3 = C.Amber, TextStrokeTransparency = .4, Text = "▲", Visible = false,
}, gui)
local tapTarget: Vector3?, tapUntil = nil, 0

---------------------------------------------------------------- buttons / panels
local function button(parent: Instance, txt: string, color: Color3?, cb: () -> (), props: { [string]: any }?): TextButton
	local b = new("TextButton", {
		Text = txt, Font = FONT, TextSize = 18, TextColor3 = color or C.Text, BackgroundColor3 = C.Background,
		Size = UDim2.new(1, 0, 0, 48), BorderSizePixel = 0,
	}, nil)
	for k, v in props or {} do b[k] = v end
	stroke(b, color or C.Line, 1)
	b.Activated:Connect(cb)
	b.Parent = parent
	return b
end

type Panel = { frame: Frame, modal: TextButton }
local panels: { Panel } = {}

local function makePanel(name: string, maxW: number, maxH: number, scaleH: number): Panel
	local f = new("Frame", {
		Name = name, AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .5), Size = UDim2.fromScale(.92, scaleH),
		BackgroundColor3 = C.Panel, BorderSizePixel = 0, Visible = false, ZIndex = 10,
	}, gui)
	new("UISizeConstraint", { MaxSize = Vector2.new(maxW, maxH) }, f)
	stroke(f, C.Line, 2)
	-- Modal button lets first-person release the cursor while the panel is up
	local m = new("TextButton", { Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Modal = false, ZIndex = 0, AutoButtonColor = false }, f)
	local p = { frame = f, modal = m }
	table.insert(panels, p)
	return p
end

local function anyPanelOpen(): boolean
	for _, p in panels do
		if p.frame.Visible then return true end
	end
	return false
end

local function refreshMouse()
	if anyPanelOpen() then
		UIS.MouseBehavior = Enum.MouseBehavior.Default
		UIS.MouseIconEnabled = true
	else
		UIS.MouseBehavior = Enum.MouseBehavior.LockCenter
	end
end

local function setOpen(p: Panel, on: boolean)
	p.frame.Visible = on
	p.modal.Modal = on
	refreshMouse()
end

---------------------------------------------------------------- survey log list
local logHosts: { Frame } = {}

local function renderLogs()
	for _, host in logHosts do
		for _, c in host:GetChildren() do
			if c:IsA("TextLabel") then c:Destroy() end
		end
		local count = #logEntries
		if count == 0 then
			new("TextLabel", { Size = UDim2.new(1, 0, 0, 24), BackgroundTransparency = 1, Font = FONT, TextSize = 16, TextColor3 = C.Dim, Text = "NO ENTRIES", TextXAlignment = Enum.TextXAlignment.Left }, host)
		end
		for i = count, math.max(1, count - 79), -1 do
			local e = logEntries[i]
			local t = tonumber(e.t) or 0
			new("TextLabel", {
				LayoutOrder = count - i, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
				Font = FONT, TextSize = 16, TextColor3 = C.Text, RichText = true, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left,
				Text = string.format('<font color="%s">[%02d:%02d] %s</font>\n%s  <font color="%s">- %s</font>', hex(C.Amber), t // 60, t % 60, esc(e.title), esc(e.detail), hex(C.Dim), esc(e.by)),
			}, host)
		end
	end
end

local function newLogHost(parent: Instance): Frame
	local host = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, parent)
	new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, host)
	table.insert(logHosts, host)
	return host
end

local function scroller(parent: Instance, pos: UDim2, size: UDim2): ScrollingFrame
	local s = new("ScrollingFrame", {
		Position = pos, Size = size, BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 8, ScrollBarImageColor3 = C.Line,
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y,
	}, parent)
	new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, s)
	return s
end

local function header(parent: Instance, txt: string): TextLabel
	return new("TextLabel", { Size = UDim2.new(1, -16, 0, 44), Position = UDim2.fromOffset(8, 4), BackgroundTransparency = 1, Font = TITLE, TextSize = 20, TextColor3 = C.Amber, TextXAlignment = Enum.TextXAlignment.Left, Text = txt, ZIndex = 11 }, parent)
end

-- log panel (key L / LOG button)
local logPanel = makePanel("LogPanel", 560, 560, .8)
header(logPanel.frame, "SURVEY LOG")
local logScroll = scroller(logPanel.frame, UDim2.fromOffset(8, 52), UDim2.new(1, -16, 1, -116))
newLogHost(logScroll)
button(logPanel.frame, "CLOSE", C.Amber, function() setOpen(logPanel, false) end, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(.5, 4, 1, -8), Size = UDim2.new(.5, -12, 0, 48) })

---------------------------------------------------------------- lore terminals (CRTs left running, see Dressing.terminal)
local Lore = require(FR:WaitForChild("Lore"))
local TERM_GREEN = Color3.fromRGB(120, 255, 140)
local termPanel = makePanel("TerminalPanel", 640, 520, .8)
termPanel.frame.BackgroundColor3 = Color3.fromRGB(6, 12, 8)
local termHeader = header(termPanel.frame, "")
termHeader.Font, termHeader.TextColor3, termHeader.TextSize = Enum.Font.Code, TERM_GREEN, 16
local termScroll = scroller(termPanel.frame, UDim2.fromOffset(12, 52), UDim2.new(1, -24, 1, -116))
button(termPanel.frame, "LOG OFF", TERM_GREEN, function() setOpen(termPanel, false) end, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 8, 1, -8), Size = UDim2.new(1, -16, 0, 48) })
local termToken = 0

local function openTerminal(id: number)
	local log = Lore[id]
	if not log then return end
	termToken += 1
	local mine = termToken
	for _, c in termScroll:GetChildren() do if c:IsA("TextLabel") then c:Destroy() end end
	termHeader.Text = log.header
	setOpen(termPanel, true)
	playSound(SoundService, sid("Typing"), .4, 1, fxGroup)
	task.spawn(function() -- lines arrive one by one, like a relay catching up
		for i, line in log.lines do
			if termToken ~= mine or not termPanel.frame.Visible then return end
			local who, msg = string.match(line, "^<([^>]+)>%s*(.*)$")
			new("TextLabel", {
				LayoutOrder = i, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
				Font = Enum.Font.Code, TextSize = 17, TextColor3 = TERM_GREEN, RichText = true, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left,
				Text = if who then string.format('<font color="#E8D58A">&lt;%s&gt;</font> %s', esc(who), esc(msg)) else esc(line),
			}, termScroll)
			task.wait(.35)
		end
	end)
end

game:GetService("ProximityPromptService").PromptTriggered:Connect(function(prompt: ProximityPrompt)
	local id = prompt:GetAttribute("LoreLog")
	if type(id) == "number" then openTerminal(id) end
end)

---------------------------------------------------------------- station panel
local stationPanel = makePanel("StationPanel", 620, 700, .92)
local stationHeader = header(stationPanel.frame, "SURVEY LOG")
local stationBody = scroller(stationPanel.frame, UDim2.fromOffset(8, 52), UDim2.new(1, -16, 1, -60))

local mapPanel = makePanel("SurveyMapPanel", 680, 630, .92)
local mapReturn: Panel? = nil
local function closeMap()
	setOpen(mapPanel, false)
	if mapReturn then setOpen(mapReturn, true) end
	mapReturn = nil
end
local survey = require(FR:WaitForChild("SurveyMap")).new(mapPanel.frame, closeMap)
local function openMap(origin: Panel?)
	if origin then setOpen(origin, false) end
	mapReturn = origin
	setOpen(mapPanel, true)
	survey.open()
end
button(logPanel.frame, "MAP [M]", C.Green, function() openMap(logPanel) end, {
	AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 8, 1, -8), Size = UDim2.new(.5, -12, 0, 48),
})

local stationData = { callsign = "-", seed = "-", region = "-", rally = "-", crew = 1, votes = 0, voteText = "" }
local stationInfo = new("TextLabel", {
	LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Font = FONT, TextSize = 18,
	TextColor3 = C.Text, RichText = true, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, Text = "",
}, stationBody)

local function renderStation()
	local d = stationData
	local function line(k: string, v: any) return string.format('<font color="%s">%-9s</font> %s', hex(C.Dim), k, esc(v)) end
	local votes = if d.voteText ~= "" then d.voteText else string.format("%d/%d cast", d.votes, d.crew)
	stationInfo.Text = table.concat({
		line("CALLSIGN", d.callsign), line("SEED", d.seed), line("REGION", d.region), line("RALLY", d.rally),
		line("CREW", d.crew), line("VOTES", votes),
	}, "\n")
end

local function act(msg: { [string]: any }) ActionRemote:FireServer(msg) end

local function stationButton(order: number, txt: string, color: Color3?, cb: () -> ()): TextButton
	return button(stationBody, txt, color, cb, { LayoutOrder = order })
end
stationButton(0, "SURVEY MAP [M]", C.Green, function() openMap(stationPanel) end)
stationButton(2, "CONTINUE", C.Green, function() setOpen(stationPanel, false) end)
stationButton(3, "REQUEST REGROUP", C.Amber, function() act({ type = "regroup" }) end)
stationButton(4, "SAME SEED", C.Text, function() act({ type = "vote", choice = "same" }) end)
stationButton(5, "FRESH SEED", C.Text, function() act({ type = "vote", choice = "fresh" }) end)
stationButton(6, "CANCEL VOTE", C.Dim, function() act({ type = "vote", choice = "cancel" }) end)
local leaveArmed = 0
local leaveBtn: TextButton
leaveBtn = stationButton(7, "END SESSION", C.Red, function()
	if leaveArmed > 0 then
		leaveArmed = 0
		leaveBtn.Text = "END SESSION"
		act({ type = "leave" })
		return
	end
	leaveArmed = os.clock()
	leaveBtn.Text = "TAP AGAIN TO CONFIRM"
	local mine = leaveArmed
	task.delay(4, function()
		if leaveArmed == mine then leaveArmed = 0; leaveBtn.Text = "END SESSION" end
	end)
end)

-- settings
new("TextLabel", { LayoutOrder = 8, Size = UDim2.new(1, 0, 0, 28), BackgroundTransparency = 1, Font = TITLE, TextSize = 16, TextColor3 = C.Amber, TextXAlignment = Enum.TextXAlignment.Left, Text = "SETTINGS" }, stationBody)

local function stepRow(order: number, name: string, grp: SoundGroup)
	local row = new("Frame", { LayoutOrder = order, Size = UDim2.new(1, 0, 0, 48), BackgroundTransparency = 1 }, stationBody)
	new("TextLabel", { Size = UDim2.new(.5, 0, 1, 0), BackgroundTransparency = 1, Font = FONT, TextSize = 18, TextColor3 = C.Text, TextXAlignment = Enum.TextXAlignment.Left, Text = name }, row)
	local val = new("TextLabel", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -64, 0, 0), Size = UDim2.new(0, 56, 1, 0), BackgroundTransparency = 1, Font = FONT, TextSize = 18, TextColor3 = C.Green, Text = "" }, row)
	local function set(v: number)
		grp.Volume = math.clamp(math.round(v * 10) / 10, 0, 1)
		val.Text = string.format("%d%%", math.round(grp.Volume * 100))
	end
	set(grp.Volume)
	button(row, "-", C.Text, function() set(grp.Volume - .1) end, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -120, 0, 0), Size = UDim2.fromOffset(52, 48) })
	button(row, "+", C.Text, function() set(grp.Volume + .1) end, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.fromOffset(52, 48) })
end
stepRow(9, "Ambience volume", ambGroup)
stepRow(10, "Effects volume", fxGroup)
local flickerBtn: TextButton
flickerBtn = stationButton(11, "Reduced flicker: OFF", C.Text, function()
	reducedFlicker = not reducedFlicker
	player:SetAttribute("ReducedFlicker", reducedFlicker)
	flickerBtn.Text = "Reduced flicker: " .. (if reducedFlicker then "ON" else "OFF")
end)

new("TextLabel", { LayoutOrder = 12, Size = UDim2.new(1, 0, 0, 28), BackgroundTransparency = 1, Font = TITLE, TextSize = 16, TextColor3 = C.Amber, TextXAlignment = Enum.TextXAlignment.Left, Text = "LOG" }, stationBody)
local stationLogHost = newLogHost(stationBody)
stationLogHost.LayoutOrder = 13

---------------------------------------------------------------- regroup request modal
local regroupPanel = makePanel("RegroupPanel", 440, 220, .4)
regroupPanel.frame.AutomaticSize = Enum.AutomaticSize.None
local regroupText = new("TextLabel", {
	Position = UDim2.fromOffset(12, 12), Size = UDim2.new(1, -24, 1, -90), BackgroundTransparency = 1, Font = FONT, TextSize = 20, TextColor3 = C.Text,
	TextWrapped = true, Text = "", ZIndex = 11,
}, regroupPanel.frame)
local regroupToken = 0
local regroupId = ""
local function closeRegroup()
	regroupToken += 1
	setOpen(regroupPanel, false)
end
button(regroupPanel.frame, "JOIN", C.Green, function()
	act({ type = "regroupAccept", id = regroupId })
	closeRegroup()
end, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 12, 1, -12), Size = UDim2.new(.5, -18, 0, 52), ZIndex = 11 })
button(regroupPanel.frame, "STAY", C.Amber, closeRegroup, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -12, 1, -12), Size = UDim2.new(.5, -18, 0, 52), ZIndex = 11 })

local function closeAllPanels()
	mapReturn = nil
	setOpen(mapPanel, false)
	setOpen(logPanel, false)
	setOpen(stationPanel, false)
	closeRegroup()
end

---------------------------------------------------------------- touch + shortcut buttons
local touch = UIS.TouchEnabled

local function toggleLog()
	if mapPanel.frame.Visible then closeMap(); return end
	if stationPanel.frame.Visible then return end
	setOpen(logPanel, not logPanel.frame.Visible)
end
button(gui, "LOG [L]", C.Dim, toggleLog, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 62), Size = UDim2.fromOffset(96, 40), TextSize = 16 })

local sprintBtn = button(gui, "SPRINT", C.Text, function()
	touchSprint = not touchSprint
end, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 16, 1, -190), Size = UDim2.fromOffset(120, 56), Visible = touch })

local sendPing -- forward declaration
local PING_DEFS = {
	here = { "●", "HERE", C.Green, "Beep" },
	danger = { "▲", "DANGER", C.Red, "Static" },
	regroup = { "◆", "REGROUP", C.Amber, "Chime" },
}
do
	local order = { "here", "danger", "regroup" }
	for i, kind in ipairs(order) do
		local def = PING_DEFS[kind]
		button(gui, def[1] .. " " .. def[2], def[3], function() sendPing(kind) end, {
			AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -16, 1, -190 - (3 - i) * 62), Size = UDim2.fromOffset(150, 54), Visible = touch,
		})
	end
end

---------------------------------------------------------------- world billboards (pings + markers)
local tracked: { any } = {}

local function addBillboard(pos: Vector3, color: Color3, life: number, build: (number) -> string): Part
	local part = tempPart(pos, life + 2)
	local g = new("BillboardGui", { Size = UDim2.fromOffset(160, 70), AlwaysOnTop = true, MaxDistance = math.huge, Adornee = part }, part)
	local label = new("TextLabel", {
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Font = FONT, TextSize = 15, TextColor3 = color, TextWrapped = true,
		TextStrokeTransparency = .4, TextStrokeColor3 = C.Background, Text = "",
	}, g)
	table.insert(tracked, { part = part, label = label, build = build, t0 = os.clock(), life = life, d = -1 })
	return part
end

local function updateBillboards(now: number)
	local cam = workspace.CurrentCamera
	if not cam then return end
	local camPos = cam.CFrame.Position
	for i = #tracked, 1, -1 do
		local e = tracked[i]
		local age = now - e.t0
		if not e.part.Parent or age >= e.life then
			e.part:Destroy()
			table.remove(tracked, i)
			continue
		end
		local d = math.floor((e.part.Position - camPos).Magnitude / 2 + .5)
		if d ~= e.d then
			e.d = d
			e.label.Text = e.build(d)
		end
		local fade = math.clamp(e.life - age, 0, 1) -- last second
		e.label.TextTransparency = 1 - fade
		e.label.TextStrokeTransparency = 1 - fade * .6
	end
end

local markerParts: { Part } = {}
local function clearMarkers()
	for _, p in markerParts do p:Destroy() end -- tracker prunes entries whose part is gone
	markerParts = {}
end

---------------------------------------------------------------- pings
local lastPing = 0
sendPing = function(kind: string)
	local now = os.clock()
	local cam, ch = workspace.CurrentCamera, player.Character
	if not cam or not ch or now - lastPing < Config.PING_COOLDOWN then return end
	lastPing = now
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { ch, localFolder }
	local origin, dir = cam.CFrame.Position, cam.CFrame.LookVector
	local hit = workspace:Raycast(origin, dir * 600, params)
	local pos = if hit then hit.Position else origin + dir * 60
	PingRemote:FireServer(kind, pos, if hit then hit.Instance else nil)
end

---------------------------------------------------------------- audio: zone detection + beds
local TINTS = {
	office = Color3.fromRGB(178, 168, 146), seam = Color3.fromRGB(178, 168, 146), reservoir = Color3.fromRGB(170, 200, 205),
	hub = Color3.fromRGB(190, 200, 196), school = Color3.fromRGB(200, 200, 190), relay = Color3.fromRGB(150, 180, 170),
	medical = Color3.fromRGB(183, 196, 186), research = Color3.fromRGB(148, 169, 179), mall = Color3.fromRGB(198, 186, 171),
	service = Color3.fromRGB(183, 187, 177),
}
local CARPET = { office = true, seam = true, service = true, hub = true }
-- per-region colour grade (ColorCorrection tint, saturation) and haze density: warm Level 0, cool utilities, green-cyan filtration
local GRADES = {
	office = { Color3.fromRGB(255, 249, 236), -.14, .11 }, seam = { Color3.fromRGB(255, 249, 236), -.14, .11 },
	hub = { Color3.fromRGB(255, 244, 226), -.08, .1 }, school = { Color3.fromRGB(246, 248, 240), -.12, .09 },
	reservoir = { Color3.fromRGB(226, 248, 244), -.14, .16 }, relay = { Color3.fromRGB(222, 234, 255), -.2, .2 },
	medical = { Color3.fromRGB(244, 249, 242), -.15, .08 }, research = { Color3.fromRGB(230, 240, 249), -.16, .09 },
	mall = { Color3.fromRGB(249, 241, 229), -.12, .085 },
	service = { Color3.fromRGB(248, 249, 241), -.16, .085 },
}

local function themeBelow(from: Vector3, ignore: Instance, dist: number): string?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { ignore, localFolder }
	local hit = workspace:Raycast(from, Vector3.new(0, -dist, 0), params)
	if not hit then return nil end
	local surface: Instance? = hit.Instance
	while surface and surface ~= workspace do
		local theme = surface:GetAttribute("Theme")
		if type(theme) == "string" and TINTS[theme] then return theme end
		surface = surface.Parent
	end
	return "office"
end

local BED_SPECS = {
	office = { { "AirHum", .35, 1.0 }, { "Buzz", .06, .9 }, { "Hum", .18, 1 } },
	service = { { "AirHum", .27, .94 }, { "Buzz", .035, .86 } },
	reservoir = { { "MachineRoom", .3, .7 }, { "AirHum", .18, 1.3 } },
	mall = { { "AirHum", .3, .85 }, { "MachineRoom", .12, 1.1 } },
	school = { { "AirHum", .3, .95 } },
	relay = { { "MachineRoom", .3, 1 } },
}
local DRIFT_PERIOD = { 37, 53, 71 }
local layers: { [string]: { any } } = {}
local allBeds: { any } = {}
for theme, specs in BED_SPECS do
	local list = {}
	for i, spec in specs do
		local s = new("Sound", {
			Name = "Bed_" .. theme .. i, SoundId = sid(spec[1]), Volume = 0, PlaybackSpeed = spec[3], Looped = true, SoundGroup = ambGroup,
		}, SoundService)
		local bed = { sound = s, base = spec[2], period = DRIFT_PERIOD[i], gain = 0, list = list }
		table.insert(list, bed)
		table.insert(allBeds, bed)
		task.spawn(function()
			if not s.IsLoaded then s.Loaded:Wait() end
			s.TimePosition = fxRng:NextNumber() * s.TimeLength
			s:Play()
		end)
	end
	layers[theme] = list
end
layers.seam = layers.office -- same clips, no restart when crossing office <-> seam
layers.hub = layers.mall
layers.medical = layers.school
layers.research = layers.relay

local duck, duckTarget = 1, 1
local nextDip = os.clock() + fxRng:NextNumber(90, 180)
local dipEnd = 0

local function updateBeds(dt: number, now: number)
	if duckTarget == 1 and now >= nextDip then
		duckTarget, dipEnd = .3, now + 8
	elseif duckTarget < 1 and now >= dipEnd then
		duckTarget, nextDip = 1, now + fxRng:NextNumber(90, 180)
	end
	duck += math.clamp(duckTarget - duck, -dt, dt) * 1.5
	local active = layers[currentZone]
	for _, b in allBeds do
		local target = if b.list == active then 1 else 0
		b.gain += math.clamp(target - b.gain, -dt / 3, dt / 3) -- 3 s crossfade
		b.sound.Volume = b.base * b.gain * duck * (.8 + .2 * math.sin(now * 2 * math.pi / b.period))
	end
end

---------------------------------------------------------------- audio: footsteps for every character
local stepState = setmetatable({}, { __mode = "k" })

local function muteRunning(hrp: BasePart)
	local function mute(s: Instance)
		if s:IsA("Sound") and s.Name == "Running" then
			s.Volume = 0
			s:GetPropertyChangedSignal("Volume"):Connect(function() if s.Volume ~= 0 then s.Volume = 0 end end)
		end
	end
	for _, c in hrp:GetChildren() do mute(c) end
	hrp.ChildAdded:Connect(mute)
end

local function makeStepState(hrp: BasePart)
	local st = { pool = {}, eq = {}, i = 1, nextT = 0 }
	for n = 1, 4 do
		local s = new("Sound", { Name = "FR_Step" .. n, SoundId = STEP_ID, RollOffMaxDistance = 80, SoundGroup = fxGroup }, hrp)
		st.eq[n] = new("EqualizerSoundEffect", { HighGain = -18, MidGain = -4, Enabled = false }, s)
		st.pool[n] = s
	end
	muteRunning(hrp)
	stepState[hrp] = st
	return st
end

local function updateFootsteps(now: number)
	for _, pl in Players:GetPlayers() do
		local ch = pl.Character
		local hrp = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		if not hrp or not hum then continue end
		local st = stepState[hrp] or makeStepState(hrp)
		local v = hrp.AssemblyLinearVelocity
		local sp = Vector3.new(v.X, 0, v.Z).Magnitude
		if sp > 2 and hum.FloorMaterial ~= Enum.Material.Air then
			if now >= st.nextT then
				st.nextT = now + (if sp <= 13 then .5 else .32)
				local theme = themeBelow(hrp.Position, ch :: Instance, 12) or "office"
				local carpet = CARPET[theme] == true
				local mult = if carpet then .8 elseif theme == "relay" then 1 else 1.15
				local n = st.i
				st.i = n % 4 + 1
				local s = st.pool[n]
				st.eq[n].Enabled = carpet
				s.PlaybackSpeed = fxRng:NextNumber(.85, 1.1) * mult
				s.Volume = fxRng:NextNumber(.3, .45)
				s.TimePosition = 0
				s:Play()
			end
		else
			st.nextT = 0
		end
	end
end

---------------------------------------------------------------- audio: anomalies + zone tint + HUD
local nextAnomaly = os.clock() + fxRng:NextNumber(120, 300)
local function maybeAnomaly(now: number, hrp: BasePart?)
	if now < nextAnomaly then return end
	nextAnomaly = now + fxRng:NextNumber(120, 300)
	if not hrp then return end
	local a = fxRng:NextNumber(0, math.pi * 2)
	local pos = hrp.Position + Vector3.new(math.cos(a), 0, math.sin(a)) * fxRng:NextNumber(70, 120)
	local p = tempPart(pos, 20)
	local knock = fxRng:NextNumber() < .5
	playSound(p, if knock then sid("Knock") else sid("Whisper"), .35, if knock then .8 else 1, ambGroup, 250)
end

local function updateHud(hrp: BasePart?)
	hudSector.Text = string.upper(tostring(player:GetAttribute("FreeRunRegion") or "Level 0"))
end

local function setZone(theme: string, hrp: BasePart?)
	if theme ~= currentZone then
		currentZone = theme
		local atm = Lighting:FindFirstChildOfClass("Atmosphere")
		local g = GRADES[theme] or GRADES.office
		if atm then TweenService:Create(atm, TweenInfo.new(4), { Color = TINTS[theme], Density = g[3] }):Play() end
		local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
		if cc then TweenService:Create(cc, TweenInfo.new(4), { TintColor = g[1], Saturation = g[2] }):Play() end
	end
	updateHud(hrp)
end

---------------------------------------------------------------- lights + events
local lightOrig: { [Instance]: { [string]: any } } = {}
local lightBusy: { [Instance]: number } = {}

local function grab(inst: Instance)
	if not lightBusy[inst] then
		lightBusy[inst] = 0
		lightOrig[inst] = if inst:IsA("Light") then { Enabled = inst.Enabled, Brightness = inst.Brightness, Color = inst.Color } else { Color = (inst :: BasePart).Color, Material = (inst :: BasePart).Material }
	end
	lightBusy[inst] += 1
end

local function release(inst: Instance)
	lightBusy[inst] -= 1
	if lightBusy[inst] <= 0 then
		local o = lightOrig[inst]
		lightBusy[inst], lightOrig[inst] = nil, nil
		pcall(function() for k, v in o do (inst :: any)[k] = v end end) -- exact originals
	end
end

local function nearbyLights(pos: Vector3, radius: number, withPanels: boolean): { Instance }
	local out = {}
	local root = workspace:FindFirstChild("FreeRunWorld")
	if not root then return out end
	for _, sector in root:GetChildren() do
		for _, m in sector:GetChildren() do
			-- skip blocks whose floor is out of reach: only scan the few blocks around the event
			local f = m:FindFirstChild("Floor")
			if f and f:IsA("BasePart") then
				local rel = f.CFrame:PointToObjectSpace(pos)
				if math.abs(rel.X) > f.Size.X / 2 + radius or math.abs(rel.Z) > f.Size.Z / 2 + radius then continue end
			end
			for _, d in m:GetDescendants() do
				if d:IsA("Light") then
					local p = d.Parent
					if p and p:IsA("BasePart") and (p.Position - pos).Magnitude <= radius then table.insert(out, d) end
				elseif withPanels and d:IsA("BasePart") and d.Name == "LightPanel" and (d.Position - pos).Magnitude <= radius then
					table.insert(out, d)
				end
			end
		end
	end
	return out
end

local EVENTS = {}

EVENTS.flicker = function(pos: Vector3, dur: number)
	local lights = nearbyLights(pos, 45, false)
	for _, l in lights do grab(l) end
	local reduced = reducedFlicker
	task.spawn(function()
		if reduced then
			for _, l in lights do
				local o = lightOrig[l]
				if o then pcall(function() (l :: any).Brightness = o.Brightness * .4 end) end
			end
			task.wait(dur)
		else
			local t0 = os.clock()
			while os.clock() - t0 < dur do
				for _, l in lights do pcall(function() (l :: any).Enabled = fxRng:NextNumber() > .5 end) end
				task.wait(fxRng:NextNumber(.05, .14))
			end
		end
		for _, l in lights do release(l) end
	end)
end

EVENTS.amber = function(pos: Vector3, dur: number)
	local items = nearbyLights(pos, 70, true)
	for _, inst in items do grab(inst) end
	for _, inst in items do
		local o = lightOrig[inst]
		if not o then continue end
		local goal: { [string]: any } = { Color = AMBER_LIGHT }
		if o.Brightness then goal.Brightness = o.Brightness * .45 end
		pcall(function() TweenService:Create(inst, TweenInfo.new(2), goal):Play() end)
		task.delay(2 + dur, function()
			pcall(function() TweenService:Create(inst, TweenInfo.new(3), o):Play() end)
			task.delay(3, function() release(inst) end)
		end)
	end
	caption("[the lights drop to amber]")
end

-- Blackout: every fixture in range dies, red emergency lamps come on at a few of them, then power returns.
local EMERGENCY = Color3.fromRGB(255, 40, 30)
-- The fill light goes with the power, or a blackout only dims the fixtures. Overlapping outages share one saved state.
local blackoutDepth, savedFill = 0, {} :: { [string]: any }
local function fillDown()
	blackoutDepth += 1
	if blackoutDepth > 1 then return end
	savedFill = { Ambient = Lighting.Ambient, OutdoorAmbient = Lighting.OutdoorAmbient, ExposureCompensation = Lighting.ExposureCompensation }
	TweenService:Create(Lighting, TweenInfo.new(.5), { Ambient = Color3.fromRGB(9, 8, 7), OutdoorAmbient = Color3.fromRGB(9, 8, 7), ExposureCompensation = -.5 }):Play()
end
local function fillUp()
	blackoutDepth -= 1
	if blackoutDepth > 0 then return end
	TweenService:Create(Lighting, TweenInfo.new(1.5), savedFill):Play()
end
EVENTS.blackout = function(pos: Vector3, dur: number, _dir: any, msg: any)
	fillDown()
	local items = nearbyLights(pos, math.clamp(tonumber(msg and msg.radius) or 90, 30, 200), true)
	local emergency = {}
	for _, inst in items do grab(inst) end
	for _, inst in items do
		pcall(function()
			if inst:IsA("Light") then
				(inst :: Light).Enabled = false
			else
				local p = inst :: BasePart
				p.Color, p.Material = Color3.fromRGB(70, 68, 62), Enum.Material.SmoothPlastic
				if #emergency < 6 and fxRng:NextNumber() < .2 then
					local e = Instance.new("Part")
					e.Name, e.Anchored, e.CanCollide, e.CanQuery, e.CanTouch, e.CastShadow = "EmergencyLamp", true, false, false, false, false
					e.Size, e.Material, e.Color = Vector3.new(1.6, .4, .8), Enum.Material.Neon, EMERGENCY
					e.CFrame = p.CFrame - Vector3.new(0, .4, 0)
					local l = Instance.new("SurfaceLight")
					l.Face, l.Color, l.Brightness, l.Range, l.Angle, l.Shadows = Enum.NormalId.Bottom, EMERGENCY, .9, 26, 160, false
					l.Parent = e
					e.Parent = localFolder
					table.insert(emergency, e)
				end
			end
		end)
	end
	playCueAt(pos, sid("PowerDown"), .7, .8, 6, 300)
	caption("[power fails. emergency lighting]")
	task.delay(dur, function()
		for _, e in emergency do e:Destroy() end
		for _, inst in items do release(inst) end
		fillUp()
		caption("[the hum comes back]")
	end)
end

EVENTS.steps = function(pos: Vector3, dur: number, dir: Vector3?)
	local d = if dir and dir.Magnitude > 0 then dir.Unit else Vector3.xAxis
	local part = tempPart(pos, dur + 3)
	caption("[footsteps keep going]")
	task.spawn(function()
		local t0, i = os.clock(), 0
		while os.clock() - t0 < dur and part.Parent do
			part.Position = pos + d * 1.6 * i
			playSound(part, STEP_ID, .55, fxRng:NextNumber(.9, 1.05), fxGroup, 80)
			i += 1
			task.wait(.45)
		end
	end)
end

EVENTS.taps = function(pos: Vector3)
	local part = tempPart(pos, 6)
	playSound(part, sid("Knock"), .8, 1.7, fxGroup, 160)
	task.delay(.22, function() playSound(part, sid("Knock"), .8, 1.7, fxGroup, 160) end)
	caption("[two dry taps]")
	tapTarget, tapUntil = pos, os.clock() + 3
end

-- A Mimic woke up in the dark: it calls a crewmate's name once.
EVENTS.whisper = function(pos: Vector3, _dur: number, _dir: any, msg: any)
	playCueAt(pos, sid("Whisper"), .9, .85, 4, 90)
	local name = msg and type(msg.name) == "string" and msg.name or "someone"
	caption(string.format("[a voice in the dark says \"%s?\"]", name), 4)
end

-- The Observer: a still figure far down a sightline. Gone when you get close or after its time; never hurts.
EVENTS.observer = function(pos: Vector3, dur: number, _dir: any, msg: any)
	local look = msg and typeof(msg.look) == "Vector3" and msg.look.Magnitude > 0 and msg.look.Unit or Vector3.xAxis
	local m = Instance.new("Model")
	m.Name = "Observer"
	local base = CFrame.lookAt(pos, pos + look)
	local function piece(size: Vector3, off: Vector3, ball: boolean?)
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Size, p.Color, p.Material = size, Color3.fromRGB(10, 10, 10), Enum.Material.SmoothPlastic
		if ball then p.Shape = Enum.PartType.Ball end
		p.CFrame = base * CFrame.new(off)
		p.Parent = m
	end
	piece(Vector3.new(1.6, 4.6, .7), Vector3.new(0, 3.3, 0))
	piece(Vector3.one * 1.15, Vector3.new(0, 6.2, 0), true)
	piece(Vector3.new(.45, 3.4, .45), Vector3.new(-1.05, 3.6, 0))
	piece(Vector3.new(.45, 3.4, .45), Vector3.new(1.05, 3.6, 0))
	m.Parent = localFolder
	local t0 = os.clock()
	task.spawn(function()
		while m.Parent and os.clock() - t0 < dur do
			local cam = workspace.CurrentCamera
			if cam and (cam.CFrame.Position - pos).Magnitude < 30 then break end
			task.wait(.2)
		end
		if m.Parent then
			playCueAt(pos + Vector3.new(0, 4, 0), sid("Static"), .35, 1, 2, 60)
			m:Destroy()
		end
	end)
end

EVENTS.shutter = function(pos: Vector3)
	playCueAt(pos, sid("PowerDown"), .6, 1, 6, 200)
	caption("[a shutter grinds open nearby]")
end

local function updateTapArrow(now: number)
	local cam = workspace.CurrentCamera
	if not tapTarget or now > tapUntil or not cam then
		tapArrow.Visible = false
		return
	end
	local rel = tapTarget - cam.CFrame.Position
	local a = math.atan2(rel:Dot(cam.CFrame.RightVector), rel:Dot(cam.CFrame.LookVector))
	tapArrow.Visible = true
	tapArrow.Rotation = math.deg(a)
	tapArrow.Position = UDim2.new(.5, math.sin(a) * 110, .5, -math.cos(a) * 110)
end

---------------------------------------------------------------- update handlers
local handlers: { [string]: (any) -> () } = {}

handlers.ping = function(msg)
	local def = PING_DEFS[msg.kind]
	if not def or typeof(msg.pos) ~= "Vector3" then return end
	local from = tostring(msg.from or "")
	local extra = if type(msg.text) == "string" and msg.text ~= "" then "\n" .. msg.text else ""
	local head = def[1] .. " " .. def[2]
	local part = addBillboard(msg.pos, def[3], Config.PING_LIFETIME, function(d)
		return string.format("%s\n%s · %d m%s", head, from, d, extra)
	end)
	local cues = { here = { "Beep", .6 }, danger = { "Static", .6 }, regroup = { "Chime", .6 } }
	local cue = cues[msg.kind]
	local s = playSound(part, sid(cue[1]), cue[2], 1, fxGroup, 160)
	if msg.kind == "danger" then task.delay(.6, function() if s.Parent then s:Stop() end end) end
end

handlers.toast = function(msg)
	if type(msg.text) == "string" then toast(msg.text, msg.kind) end
end

handlers.cue = function(msg)
	if type(msg.text) == "string" then caption(msg.text) end
	if typeof(msg.pos) ~= "Vector3" then return end
	local pos = msg.pos
	if msg.cue == "relay_open" then
		playCueAt(pos, sid("Chime"), .6, 1, 6, 200)
		playCueAt(pos, sid("Boom"), .3, 1, 6, 200)
	elseif msg.cue == "relay_wrong" then
		local s = playCueAt(pos, sid("Buzz"), .6, 1, 3, 120)
		task.delay(.5, function() if s.Parent then s:Stop() end end)
	elseif msg.cue == "discovery" then
		playCueAt(pos, sid("Chime"), .6, 1, 6, 200)
	end
end

local function addLogEntry(e: any)
	if type(e) ~= "table" then return end
	for _, old in logEntries do
		if old.n == e.n then return end
	end
	table.insert(logEntries, e)
	local s = tostring(e.title)
	renderLogs()
	toast("LOG: " .. s)
end

handlers.log = function(msg) addLogEntry(msg.entry) end

local function noteSummary(sum: any)
	if type(sum) ~= "table" then return end
	stationData.callsign = tostring(sum.callsign or "-")
	stationData.seed = tostring(sum.seed or "-")
	stationData.region = tostring(sum.region or "-")
	stationData.rally = tostring(sum.rally or "-")
	stationData.crew = tonumber(sum.crew) or 1
	stationData.votes = tonumber(sum.votes) or 0
	stationData.voteText = ""
end

handlers.station = function(msg)
	mapReturn = nil
	setOpen(mapPanel, false)
	noteSummary(msg.summary)
	if type(msg.summary) == "table" and type(msg.summary.log) == "table" then
		-- authoritative copy: replace so a late joiner or a missed entry still shows everything
		logEntries = {}
		for _, e in msg.summary.log do table.insert(logEntries, e) end
		renderLogs()
	end
	stationHeader.Text = if type(msg.label) == "string" and msg.label ~= "" then msg.label else "SURVEY LOG"
	renderStation()
	setOpen(logPanel, false)
	setOpen(stationPanel, true)
end

handlers.votes = function(msg)
	local same, fresh, crew = tonumber(msg.same) or 0, tonumber(msg.fresh) or 0, tonumber(msg.crew) or 1
	stationData.crew = crew
	stationData.voteText = string.format("SAME %d/%d · FRESH %d/%d", same, crew, fresh, crew)
	renderStation()
	toast(string.format("Vote: same %d/%d, fresh %d/%d", same, crew, fresh, crew))
end

handlers.run = function(msg)
	survey.reset(if type(msg.summary) == "table" then tonumber(msg.summary.seed) else nil)
	noteSummary(msg.summary)
	logEntries = {}
	renderLogs()
	renderStation()
	clearMarkers()
	local sum = msg.summary
	if type(sum) == "table" then
		showCard("EXPEDITION " .. tostring(sum.callsign), "FREE RUN — SEED " .. tostring(sum.seed))
	end
end

handlers.rally = function(msg)
	if type(msg.label) ~= "string" then return end
	stationData.rally = msg.label
	toast("Rally point: " .. msg.label)
end

handlers.regroupRequest = function(msg)
	regroupToken += 1
	local mine = regroupToken
	regroupId = tostring(msg.id)
	regroupText.Text = string.format("%s asks the crew to regroup at %s.", tostring(msg.from), tostring(msg.label))
	setOpen(regroupPanel, true)
	task.delay(30, function()
		if regroupToken == mine then closeRegroup() end
	end)
end

local MARKER_STYLE = { exit = { "■ ", C.Text }, relay = { "◆ ", C.Amber }, station = { "✚ ", C.Green } }
handlers.markers = function(msg)
	if type(msg.list) ~= "table" then return end
	clearMarkers()
	local ttl = tonumber(msg.ttl) or 60
	for _, m in msg.list do
		if typeof(m.pos) ~= "Vector3" then continue end
		local style = MARKER_STYLE[m.kind] or MARKER_STYLE.exit
		local head = style[1] .. tostring(m.label)
		table.insert(markerParts, addBillboard(m.pos, style[2], ttl, function(d) return string.format("%s\n%d m", head, d) end))
	end
end

handlers.event = function(msg)
	local fn = EVENTS[msg.kind]
	if not fn or typeof(msg.pos) ~= "Vector3" then return end
	fn(msg.pos, tonumber(msg.dur) or 4, msg.dir, msg)
end

handlers.caught = function()
	TweenService:Create(blackout, TweenInfo.new(.4), { BackgroundTransparency = 0 }):Play()
	caption("[something took you back]", 3)
	task.delay(2, function()
		TweenService:Create(blackout, TweenInfo.new(.6), { BackgroundTransparency = 1 }):Play()
	end)
end

UpdateRemote.OnClientEvent:Connect(function(msg)
	if type(msg) ~= "table" or type(msg.type) ~= "string" then return end
	local h = handlers[msg.type]
	if not h then return end
	local ok, err = pcall(h, msg)
	if not ok then warn("[FreeRunClient] " .. msg.type .. ": " .. tostring(err)) end
end)

---------------------------------------------------------------- input
UIS.InputBegan:Connect(function(input, gp)
	local k = input.KeyCode
	if k == Enum.KeyCode.LeftShift then sprintHeld = true end
	if gp then return end
	if k == Enum.KeyCode.ButtonL3 then sprintGamepad = input.UserInputType end
	if k == Enum.KeyCode.Z then sendPing("here")
	elseif k == Enum.KeyCode.X then sendPing("danger")
	elseif k == Enum.KeyCode.C then sendPing("regroup")
	elseif k == Enum.KeyCode.L then toggleLog()
	elseif k == Enum.KeyCode.M then
		if mapPanel.frame.Visible then closeMap()
		elseif stationPanel.frame.Visible then openMap(stationPanel)
		elseif logPanel.frame.Visible then openMap(logPanel)
		elseif not anyPanelOpen() then openMap(nil) end
	elseif (k == Enum.KeyCode.Backspace or k == Enum.KeyCode.ButtonB) and mapPanel.frame.Visible then closeMap()
	elseif (k == Enum.KeyCode.Backspace or k == Enum.KeyCode.ButtonB) and anyPanelOpen() then closeAllPanels()
	end
end)
UIS.InputEnded:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.LeftShift then sprintHeld = false end
	if input.KeyCode == Enum.KeyCode.ButtonL3 and input.UserInputType == sprintGamepad then sprintGamepad = nil end
end)
UIS.GamepadDisconnected:Connect(function(gamepad)
	if sprintGamepad == gamepad then sprintGamepad = nil end
end)
UIS.WindowFocusReleased:Connect(function()
	sprintHeld, sprintGamepad = false, nil
end)

---------------------------------------------------------------- movement + main loop
local function onCharacter()
	player.CameraMode = Enum.CameraMode.LockFirstPerson
	stamina, exhausted, touchSprint = 1, false, false
end
player.CameraMode = Enum.CameraMode.LockFirstPerson
player.CharacterAdded:Connect(onCharacter)

local function updateMovement(dt: number)
	local ch = player.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	if not hum then return end
	local want = sprintHeld or touchSprint or sprintGamepad ~= nil
	if not want then exhausted = false end -- empty tank needs a release + re-press
	local sprinting = want and not exhausted and stamina > 0 and hum.MoveDirection.Magnitude > .1
	if sprinting then
		stamina -= dt / Config.STAMINA_SECONDS
		if stamina <= 0 then stamina, exhausted, touchSprint = 0, true, false end
	else
		stamina = math.min(1, stamina + dt / Config.STAMINA_REFILL_SECONDS)
	end
	local speed = if sprinting then Config.SPRINT_SPEED else Config.WALK_SPEED
	if hum.WalkSpeed ~= speed then hum.WalkSpeed = speed end
	staminaFill.Size = UDim2.fromScale(stamina, 1)
	staminaFill.BackgroundColor3 = if exhausted then C.Red elseif stamina < .3 then C.Amber else C.Green
	sprintBtn.BackgroundColor3 = if touchSprint then C.Line else C.Background
end

local zoneAcc = 0
RunService.Heartbeat:Connect(function(dt)
	local now = os.clock()
	updateMovement(dt)
	updateBillboards(now)
	updateBeds(dt, now)
	updateFootsteps(now)
	updateTapArrow(now)

	local ch = player.Character
	local hrp = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
	maybeAnomaly(now, hrp)
	zoneAcc += dt
	if zoneAcc >= .5 and hrp and ch then
		zoneAcc = 0
		survey.sample(workspace:GetAttribute("FreeRunSeed"), hrp.Position)
		setZone(themeBelow(hrp.Position, ch, 20) or currentZone, hrp)
	end
end)

RunService.RenderStepped:Connect(function()
	if anyPanelOpen() then UIS.MouseBehavior = Enum.MouseBehavior.Default end
end)

---------------------------------------------------------------- Effects group tagging
local function tagSound(inst: Instance)
	if inst:IsA("Sound") and inst:GetAttribute("Group") == "Effects" then inst.SoundGroup = fxGroup end
end
workspace.DescendantAdded:Connect(tagSound)
task.spawn(function()
	for _, d in workspace:GetDescendants() do tagSound(d) end
end)

renderLogs()
renderStation()

---------------------------------------------------------------- light budget: far fixtures off, shadows only close by
-- The little desk, basin and waypoint point lights used to stay on across all streamed chunks.
-- The visible lamp meshes still mark the route beyond the local lighting budget.
local touchOnly = UIS.TouchEnabled and not UIS.KeyboardEnabled
local fixtureRadius = if touchOnly then 108 else 150
local accentRadius = if touchOnly then 72 else 96
local shadowRadius = if touchOnly then 44 else 64
local maxShadows = if touchOnly then 2 else 4
type Fixture = { part: BasePart, enabled: boolean, shadow: boolean, radius: number }
local fixtures: { [Light]: Fixture } = {}

local function updateFixture(light: Light, fixture: Fixture, eye: Vector3): number
	local offset = fixture.part.Position - eye
	local distanceSquared = offset:Dot(offset)
	if not lightBusy[light] then
		local enabled = fixture.enabled and distanceSquared < fixture.radius * fixture.radius
		if light.Enabled ~= enabled then light.Enabled = enabled end
	end
	return distanceSquared
end

local function trackLight(light: Instance)
	if not light:IsA("Light") or fixtures[light] then return end
	local part = light.Parent
	if not part or not part:IsA("BasePart") then return end
	local fixture = { part = part, enabled = light.Enabled, shadow = light.Shadows,
		radius = if light:IsA("PointLight") then accentRadius else fixtureRadius }
	fixtures[light] = fixture
	-- Cull on arrival so a streamed chunk never switches all its shadows on for a polling interval.
	light.Shadows = false
	local camera = workspace.CurrentCamera
	if camera then updateFixture(light, fixture, camera.CFrame.Position) end
end
task.spawn(function()
	local chunks = workspace:WaitForChild("FreeRunWorld"):WaitForChild("Chunks")
	chunks.DescendantAdded:Connect(trackLight)
	chunks.DescendantRemoving:Connect(function(inst)
		if not inst:IsA("Light") then return end
		local fixture = fixtures[inst]
		if fixture then
			if not lightBusy[inst] then inst.Enabled = fixture.enabled end
			inst.Shadows = fixture.shadow
			fixtures[inst] = nil
		end
	end)
	for _, d in chunks:GetDescendants() do trackLight(d) end
	local candidates = {}
	while true do
		local cam = workspace.CurrentCamera
		if cam then
			local eye = cam.CFrame.Position
			table.clear(candidates)
			for light, fixture in fixtures do
				local distance = updateFixture(light, fixture, eye)
				if fixture.shadow and light.Enabled and distance < shadowRadius * shadowRadius then
					table.insert(candidates, { light = light, distance = distance, position = fixture.part.Position })
				elseif light.Shadows then
					light.Shadows = false
				end
			end
			table.sort(candidates, function(a, b)
				if a.distance ~= b.distance then return a.distance < b.distance end
				if a.position.X ~= b.position.X then return a.position.X < b.position.X end
				return a.position.Z < b.position.Z
			end)
			for index, item in candidates do
				local enabled = index <= maxShadows
				if item.light.Shadows ~= enabled then item.light.Shadows = enabled end
			end
		end
		task.wait(.5)
	end
end)
