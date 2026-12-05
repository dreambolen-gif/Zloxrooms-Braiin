-- LobbyClient: the Site-0 dispatch hall and observation rooms on the client.
-- Server state arrives on ReplicatedStorage.Lobby.Remotes.Update; requests go out on .Action.
-- The server validates everything; this script only presents state and sends intentions.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local CollectionService = game:GetService("CollectionService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local camera = workspace.CurrentCamera

local Lobby = ReplicatedStorage:WaitForChild("Lobby")
local UI = require(Lobby:WaitForChild("UI"))
local Config = require(Lobby:WaitForChild("Config"))
local Terminals = require(Lobby:WaitForChild("Terminals"))
local Displays = require(Lobby:WaitForChild("Displays"))
local Ambience = require(Lobby:WaitForChild("Ambience"))
local Intro = require(Lobby:WaitForChild("Intro"))
local Remotes = Lobby:WaitForChild("Remotes")
local ActionRemote = Remotes:WaitForChild("Action")
local UpdateRemote = Remotes:WaitForChild("Update")
local C = UI.C

if not game:IsLoaded() then
	game.Loaded:Wait()
end
local mode = workspace:GetAttribute("LobbyMode")
while not mode do
	workspace:GetAttributeChangedSignal("LobbyMode"):Wait()
	mode = workspace:GetAttribute("LobbyMode")
end
workspace:WaitForChild(if mode == "Room" then "ObservationRoom" else "Site0Lobby", 15)

local arrival = nil
pcall(function()
	arrival = TeleportService:GetLocalPlayerTeleportData()
end)
if type(arrival) ~= "table" then
	arrival = nil
end

player.CameraMaxZoomDistance = 22

local state = {
	intro = false,
	transferring = false,
	launching = false,
	terminal = false,
	hudReady = false,
}

local ctx
local toast
local refreshHud

ctx = {
	mode = mode,
	data = { listings = nil, party = nil },
	send = function(action, payload)
		ActionRemote:FireServer(action, payload)
	end,
	blocked = function()
		return state.intro or state.transferring or state.launching
	end,
	onTerminal = function(open)
		state.terminal = open
		Ambience.setPAPosition(if open then "terminal" else "bottom")
		refreshHud()
	end,
	notify = function(text, tone)
		toast(text, tone)
	end,
}

----------------------------------------------------------------------
-- HUD
----------------------------------------------------------------------

local hud = Instance.new("ScreenGui")
hud.Name = "LobbyHUD"
hud.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
hud.ResetOnSpawn = false
hud.DisplayOrder = 10
hud.Enabled = false
hud.Parent = playerGui
local hudScale = Instance.new("UIScale")
hudScale.Parent = hud
local function rescale()
	hudScale.Scale = math.clamp(camera.ViewportSize.Y / 760, 0.72, 1.25)
end
rescale()
camera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)

-- notices
local toastHolder = UI.frame(hud, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 8), Size = UDim2.fromOffset(560, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 })
local toastLayout = Instance.new("UIListLayout")
toastLayout.Padding = UDim.new(0, 6)
toastLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
toastLayout.SortOrder = Enum.SortOrder.LayoutOrder
toastLayout.Parent = toastHolder
local toastCount = 0

function toast(text, tone)
	if type(text) ~= "string" or text == "" then
		return
	end
	toastCount += 1
	local color = if tone == "error" then C.red elseif tone == "join" then C.green else C.amber
	local frame = UI.frame(toastHolder, { Size = UDim2.fromOffset(560, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Color3.fromRGB(6, 10, 9), BackgroundTransparency = 0.12, LayoutOrder = toastCount })
	UI.stroke(frame, color, 1.5)
	UI.corner(frame, 4)
	UI.pad(frame, 10)
	local label = UI.label(frame, text, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, TextSize = 18, FontFace = UI.MonoBold, TextColor3 = color, TextXAlignment = Enum.TextXAlignment.Center })
	local frames = {}
	for _, child in toastHolder:GetChildren() do
		if child:IsA("Frame") then
			table.insert(frames, child)
		end
	end
	table.sort(frames, function(a, b)
		return a.LayoutOrder < b.LayoutOrder
	end)
	while #frames > 3 do
		table.remove(frames, 1):Destroy()
	end
	UI.play("Beep", 0.14, if tone == "error" then 0.7 else 1.35)
	task.delay(5, function()
		if frame.Parent then
			UI.tween(frame, 0.4, { BackgroundTransparency = 1 })
			UI.tween(label, 0.4, { TextTransparency = 1 })
			task.wait(0.45)
			frame:Destroy()
		end
	end)
end

-- location / hint (top left)
local location = UI.frame(hud, { Position = UDim2.fromOffset(14, 10), Size = UDim2.fromOffset(440, 66), BackgroundTransparency = 1 })
UI.label(location, if mode == "Room" then "SITE-0  //  OBSERVATION WING" else "SITE-0  //  DISPATCH HALL", { Size = UDim2.fromOffset(440, 24), FontFace = UI.MonoBold, TextSize = 20, TextColor3 = C.amber, TextStrokeTransparency = 0.5 })
local hint = UI.label(location, "Walk up to any DISPATCH TERMINAL to form or join an expedition.", { Position = UDim2.fromOffset(0, 26), Size = UDim2.fromOffset(440, 40), TextWrapped = true, TextSize = 16, TextColor3 = C.white, TextStrokeTransparency = 0.5, TextYAlignment = Enum.TextYAlignment.Top })

-- crew panel (observation room)
local crewPanel = UI.frame(hud, { Position = UDim2.fromOffset(14, 10), Size = UDim2.fromOffset(330, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Color3.fromRGB(6, 10, 9), BackgroundTransparency = 0.2, Visible = false })
UI.corner(crewPanel, 4)
UI.pad(crewPanel, 12)
UI.stroke(crewPanel, Color3.fromRGB(70, 56, 20), 1.5)
local crewLayout = Instance.new("UIListLayout")
crewLayout.Padding = UDim.new(0, 2)
crewLayout.SortOrder = Enum.SortOrder.LayoutOrder
crewLayout.Parent = crewPanel

-- actions (right side; big enough for touch)
local actions = UI.frame(hud, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.45, 0), Size = UDim2.fromOffset(210, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Visible = false })
local actionsLayout = Instance.new("UIListLayout")
actionsLayout.Padding = UDim.new(0, 10)
actionsLayout.SortOrder = Enum.SortOrder.LayoutOrder
actionsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
actionsLayout.Parent = actions

-- countdown banner
local banner = UI.frame(hud, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 8), Size = UDim2.fromOffset(460, 92), BackgroundColor3 = Color3.fromRGB(32, 6, 4), BackgroundTransparency = 0.1, Visible = false })
UI.stroke(banner, C.red, 2)
UI.corner(banner, 4)
local bannerTitle = UI.label(banner, "", { Position = UDim2.fromOffset(0, 6), Size = UDim2.new(1, 0, 0, 26), FontFace = UI.MonoBold, TextSize = 20, TextColor3 = C.red, TextXAlignment = Enum.TextXAlignment.Center })
local bannerCount = UI.label(banner, "", { Position = UDim2.fromOffset(0, 30), Size = UDim2.new(1, 0, 0, 46), FontFace = UI.MonoBold, TextSize = 44, TextColor3 = C.white, TextXAlignment = Enum.TextXAlignment.Center })
local bannerBar = UI.frame(banner, { Position = UDim2.new(0, 10, 1, -10), Size = UDim2.new(1, -20, 0, 4), BackgroundColor3 = Color3.fromRGB(70, 20, 16) })
local bannerFill = UI.frame(bannerBar, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.red })

-- leave confirmation
local confirm = UI.frame(hud, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(460, 220), BackgroundColor3 = C.bg, Visible = false, ZIndex = 5 })
UI.stroke(confirm, C.amber, 2)
UI.corner(confirm, 6)
UI.label(confirm, "LEAVE EXPEDITION?", { Position = UDim2.fromOffset(24, 14), Size = UDim2.fromOffset(412, 36), FontFace = UI.MonoBold, TextSize = 26, TextColor3 = C.amber })
local confirmText = UI.label(confirm, "", { Position = UDim2.fromOffset(24, 56), Size = UDim2.fromOffset(412, 70), TextWrapped = true, TextSize = 18, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = C.white })
UI.button(confirm, "STAY", { position = UDim2.fromOffset(24, 140), size = UDim2.fromOffset(190, 60), textSize = 22 }, function()
	confirm.Visible = false
end)
UI.button(confirm, "LEAVE", { position = UDim2.fromOffset(246, 140), size = UDim2.fromOffset(190, 60), textSize = 22, textColor = C.red, strokeColor = C.red }, function()
	confirm.Visible = false
	ctx.send("leave")
end)

local function myMember(party)
	if not party then
		return nil
	end
	for _, m in party.members do
		if m.userId == player.UserId then
			return m
		end
	end
	return nil
end

local function counts(party)
	local ready, need = 0, 0
	for _, m in party.members do
		if not m.leader then
			need += 1
			if m.ready then
				ready += 1
			end
		end
	end
	return ready, need
end

local function hudButton(text, order, opts, onClick)
	opts = opts or {}
	opts.size = UDim2.fromOffset(210, 56)
	opts.textSize = opts.textSize or 20
	opts.color = opts.color or Color3.fromRGB(8, 14, 12)
	local b = UI.button(actions, text, opts, onClick)
	b.LayoutOrder = order
	b.BackgroundTransparency = 0.1
	UI.corner(b, 4)
	return b
end

local function renderRoomHud()
	UI.clear(crewPanel)
	UI.clear(actions)
	local party = ctx.data.party
	if not party then
		return
	end
	local me = myMember(party)
	local dest = Config.destination(party.dest)
	local ready, need = counts(party)
	UI.label(crewPanel, "EXPEDITION " .. party.callsign, { Size = UDim2.new(1, 0, 0, 26), FontFace = UI.MonoBold, TextSize = 21, TextColor3 = C.amber, LayoutOrder = 1 })
	UI.label(crewPanel, ("%s  ·  ROOM %s  ·  CREW %d/%d"):format(dest and dest.number or "?", party.room, #party.members, party.max), { Size = UDim2.new(1, 0, 0, 22), TextSize = 15, TextColor3 = C.dim, LayoutOrder = 2 })
	UI.frame(crewPanel, { Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = Color3.fromRGB(70, 56, 20), LayoutOrder = 3 })
	for i, m in party.members do
		local row = UI.frame(crewPanel, { Size = UDim2.new(1, 0, 0, 24), BackgroundTransparency = 1, LayoutOrder = 10 + i })
		local color = if m.leader then C.gold elseif m.ready then C.green else C.red
		UI.label(row, (if m.leader then "* " elseif m.ready then "+ " else "- ") .. m.display .. (if m.userId == player.UserId then " (you)" else ""), { Size = UDim2.new(1, -100, 1, 0), TextSize = 17, FontFace = UI.MonoBold, TextColor3 = if m.userId == player.UserId then C.white else C.text, TextTruncate = Enum.TextTruncate.AtEnd })
		UI.label(row, if m.leader then "LEADER" elseif m.ready then "READY" else "NOT READY", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0, 100, 1, 0), TextXAlignment = Enum.TextXAlignment.Right, TextSize = 15, FontFace = UI.MonoBold, TextColor3 = color })
	end
	if not me then
		UI.label(crewPanel, "You are not on this crew's manifest.", { Size = UDim2.new(1, 0, 0, 24), TextSize = 15, TextColor3 = C.red, LayoutOrder = 50 })
		return
	end
	local amLeader = party.leaderId == player.UserId
	local hintText = if amLeader
		then (if party.status == "WAITING" then (if ready == need then "Your crew is ready. Start the transfer." else "Waiting for your crew to get ready.") else "")
		else (if party.status == "WAITING" then (if me.ready then "Ready. Waiting for the leader." else "Mark yourself READY at the console.") else "")
	if hintText ~= "" then
		UI.label(crewPanel, hintText, { Size = UDim2.new(1, 0, 0, 22), TextSize = 14, TextColor3 = C.dim, LayoutOrder = 60, TextWrapped = true })
	end
	if party.status == "WAITING" then
		if amLeader then
			hudButton(if ready == need then "START TRANSFER" else ("CREW READY " .. ready .. "/" .. need), 1, { textColor = C.amber, strokeColor = C.amber, enabled = ready == need }, function()
				ctx.send("start")
			end)
		else
			hudButton(if me.ready then "READY  (CANCEL)" else "MARK READY", 1, { textColor = if me.ready then C.green else C.text, strokeColor = if me.ready then C.green else C.line }, function()
				ctx.send("ready", { value = not me.ready })
			end)
		end
		hudButton("LEAVE EXPEDITION", 2, { textColor = C.red, strokeColor = Color3.fromRGB(130, 44, 38), textSize = 18 }, function()
			confirmText.Text = "Leave " .. party.callsign .. " and return to the dispatch hall?" .. (if amLeader and #party.members > 1 then " Leadership passes to the longest-serving member." else "")
			confirm.Visible = true
		end)
	elseif party.status == "COUNTDOWN" then
		if amLeader then
			hudButton("ABORT TRANSFER", 1, { textColor = C.red, strokeColor = C.red }, function()
				ctx.send("cancel")
			end)
		else
			hudButton("NOT READY", 1, { textColor = C.red, strokeColor = C.red }, function()
				ctx.send("ready", { value = false })
			end)
		end
		hudButton("LEAVE EXPEDITION", 2, { textColor = C.red, strokeColor = Color3.fromRGB(130, 44, 38), textSize = 18 }, function()
			confirmText.Text = "Leave " .. party.callsign .. " and return to the dispatch hall? The countdown will be cancelled."
			confirm.Visible = true
		end)
	end
end

function refreshHud()
	hud.Enabled = state.hudReady and not state.intro
	local show = not state.launching and not state.transferring
	local room = mode == "Room"
	location.Visible = show and not state.terminal and not room
	crewPanel.Visible = show and not state.terminal and room and ctx.data.party ~= nil
	actions.Visible = show and not state.terminal and room and ctx.data.party ~= nil
	if state.terminal then
		confirm.Visible = false
	end
	local party = ctx.data.party
	banner.Visible = show and room and party ~= nil and party.status == "COUNTDOWN"
	toastHolder.Position = UDim2.new(0.5, 0, 0, if banner.Visible then 108 else 8)
end

----------------------------------------------------------------------
-- Departure console (observation room): its prompt text follows your role
----------------------------------------------------------------------

local consoleButton = CollectionService:GetTagged("ReadyButton")[1]
local consolePrompt = consoleButton and consoleButton:FindFirstChild("ReadyPrompt")
local function updateConsole()
	if not consolePrompt then
		return
	end
	local party = ctx.data.party
	local me = myMember(party)
	if not party or not me or party.status == "LAUNCHING" then
		consolePrompt.Enabled = false
		return
	end
	consolePrompt.Enabled = true
	local ready, need = counts(party)
	if party.leaderId == player.UserId then
		consolePrompt.ActionText = if party.status == "COUNTDOWN" then "Abort transfer" else "Start transfer"
		consolePrompt.ObjectText = ("Departure console (%d/%d ready)"):format(ready, need)
		consoleButton.Color = if ready == need then Color3.fromRGB(80, 255, 120) else Color3.fromRGB(255, 60, 50)
	else
		consolePrompt.ActionText = if me.ready then "Cancel ready" else "Mark ready"
		consolePrompt.ObjectText = "Departure console"
		consoleButton.Color = if me.ready then Color3.fromRGB(80, 255, 120) else Color3.fromRGB(255, 60, 50)
	end
end

----------------------------------------------------------------------
-- Transfer screen (also handed to the teleport so it stays up during the load)
----------------------------------------------------------------------

local transferGui = nil

local function buildTransferGui(text, sub)
	local gui = Instance.new("ScreenGui")
	gui.Name = "TransferScreen"
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 100
	gui.ResetOnSpawn = false
	local bg = UI.frame(gui, { Name = "Background", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0) })
	UI.label(bg, "SITE-0 TRANSFER SYSTEM", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42), Size = UDim2.fromOffset(800, 30), FontFace = UI.MonoBold, TextSize = 22, TextColor3 = C.amber, TextXAlignment = Enum.TextXAlignment.Center })
	UI.label(bg, text, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(1000, 60), FontFace = UI.Display, TextSize = 34, TextColor3 = C.white, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = true })
	UI.label(bg, sub or "", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.58), Size = UDim2.fromOffset(900, 30), FontFace = UI.Mono, TextSize = 20, TextColor3 = C.dim, TextXAlignment = Enum.TextXAlignment.Center })
	local bar = UI.frame(bg, { Name = "Bar", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.65), Size = UDim2.fromOffset(360, 4), BackgroundColor3 = Color3.fromRGB(40, 38, 32) })
	UI.frame(bar, { Name = "Fill", Size = UDim2.fromScale(0.25, 1), BackgroundColor3 = C.amber })
	return gui
end

local function showTransfer(text, sub)
	if transferGui then
		transferGui:Destroy()
	end
	transferGui = buildTransferGui(text, sub)
	local bg = transferGui.Background
	bg.BackgroundTransparency = 1
	for _, d in bg:GetDescendants() do
		if d:IsA("TextLabel") then
			d.TextTransparency = 1
			UI.tween(d, 0.6, { TextTransparency = 0 })
		end
	end
	transferGui.Parent = playerGui
	UI.tween(bg, 0.5, { BackgroundTransparency = 0 })
	local fill = bg.Bar.Fill
	task.spawn(function()
		local gui = transferGui
		while gui and gui.Parent do
			fill.Position = UDim2.fromScale((os.clock() * 0.5) % 1 * 0.75, 0)
			task.wait()
		end
	end)
	pcall(function()
		TeleportService:SetTeleportGui(buildTransferGui(text, sub))
	end)
end

local function hideTransfer()
	local gui = transferGui
	transferGui = nil
	if not gui then
		return
	end
	local bg = gui:FindFirstChild("Background")
	if bg then
		UI.tween(bg, 0.5, { BackgroundTransparency = 1 })
		for _, d in bg:GetDescendants() do
			if d:IsA("TextLabel") then
				UI.tween(d, 0.4, { TextTransparency = 1 })
			elseif d:IsA("Frame") then
				UI.tween(d, 0.4, { BackgroundTransparency = 1 })
			end
		end
	end
	task.delay(0.6, gui.Destroy, gui)
end

----------------------------------------------------------------------
-- Launch (observation room): door opens, lights go red, transfer screen
----------------------------------------------------------------------

local launchCameraActive = false

local function onLaunch(data)
	if data.state == "started" then
		state.launching = true
		Terminals.close(true)
		confirm.Visible = false
		refreshHud()
		Ambience.launch(data)
		local music = workspace:FindFirstChild("Liminal Space Creepy Music")
		if music and music:IsA("Sound") then
			UI.tween(music, 1, { Volume = 0.03 })
		end
		-- watch the door
		local door = workspace:FindFirstChild("ObservationRoom") and workspace.ObservationRoom:FindFirstChild("TransferDoor")
		if door then
			launchCameraActive = true
			camera.CameraType = Enum.CameraType.Scriptable
			local from = camera.CFrame
			local to = CFrame.lookAt(Vector3.new(500, 306.5, 4), Vector3.new(500, 305.5, -22))
			UI.tween(camera, 1.2, { CFrame = to }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
			task.delay(1.3, function()
				if launchCameraActive then
					UI.tween(camera, 2, { CFrame = to + Vector3.new(0, -0.3, -6) }, Enum.EasingStyle.Sine, Enum.EasingDirection.In)
				end
			end)
			local _ = from
		end
		task.delay(2.9, function()
			if state.launching then
				local flash = Instance.new("ScreenGui")
				flash.IgnoreGuiInset = true
				flash.DisplayOrder = 99
				flash.Parent = playerGui
				local f = UI.frame(flash, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(255, 236, 170), BackgroundTransparency = 1 })
				UI.tween(f, 0.25, { BackgroundTransparency = 0 })
				task.wait(0.3)
				showTransfer("ENTERING " .. (data.number or "THE LEVEL"), "Stay together. Stay quiet. Find the exit.")
				task.wait(0.6)
				flash:Destroy()
			end
		end)
	elseif data.state == "failed" then
		state.launching = false
		launchCameraActive = false
		hideTransfer()
		Ambience.revertLaunch()
		camera.CameraType = Enum.CameraType.Custom
		local music = workspace:FindFirstChild("Liminal Space Creepy Music")
		if music and music:IsA("Sound") then
			UI.tween(music, 2, { Volume = 0.18 })
		end
		toast(data.message or "Transfer failed.", "error")
		refreshHud()
	end
end

----------------------------------------------------------------------
-- Server updates
----------------------------------------------------------------------

local firstParty = true
local readySignal = false
local lastListingSig = nil

-- Only redraw the dispatch screens when the list actually changed (a redraw mid-click eats the click).
local function listingSignature(data)
	local parts = { tostring(data.ok), tostring(data.personnel), type(data.expedition) == "table" and tostring(data.expedition.callsign) or "-" }
	if type(data.departure) == "table" then
		table.insert(parts, tostring(data.departure.callsign) .. tostring(data.departure.dest))
	end
	for _, p in (type(data.parties) == "table" and data.parties or {}) do
		table.insert(parts, table.concat({ tostring(p.id), tostring(p.count), tostring(p.max), tostring(p.status), tostring(p.access), tostring(p.block), tostring(p.rejoin), tostring(p.leader), table.concat(type(p.names) == "table" and p.names or {}, ",") }, "|"))
	end
	return table.concat(parts, ";")
end

UpdateRemote.OnClientEvent:Connect(function(kind, data)
	if type(data) ~= "table" then
		return
	end
	if kind == "listings" then
		data.receivedAt = os.clock()
		if type(data.parties) ~= "table" then
			data.parties = {}
		end
		ctx.data.listings = data
		local signature = listingSignature(data)
		if signature ~= lastListingSig then
			lastListingSig = signature
			Terminals.refresh("listings")
			Displays.refresh("listings")
		end
	elseif kind == "party" then
		local previous = ctx.data.party
		ctx.data.party = data
		Terminals.refresh("party")
		Displays.refresh("party")
		Ambience.partyChanged(previous, data)
		renderRoomHud()
		updateConsole()
		refreshHud()
		local music = workspace:FindFirstChild("Liminal Space Creepy Music")
		if music and music:IsA("Sound") and not state.launching then
			UI.tween(music, 1.5, { Volume = if data.status == "COUNTDOWN" then 0.05 else 0.18 })
		end
		if firstParty then
			firstParty = false
			readySignal = true
			playerGui:SetAttribute("LobbyReady", true)
			local dest = Config.destination(data.dest)
			task.delay(1.2, function()
				Ambience.pa(("Welcome to observation room %s, expedition %s. Destination: %s. Report your readiness at the departure console."):format(data.room, data.callsign, dest and dest.number or "unknown"), "room")
			end)
		end
	elseif kind == "notice" then
		toast(data.text, data.tone)
	elseif kind == "result" then
		if not Terminals.result(data) and data.message then
			toast(data.message, if data.ok then "info" else "error")
		end
	elseif kind == "pa" then
		Ambience.pa(data.text, data.tone)
	elseif kind == "transfer" then
		Terminals.transfer(data)
		if data.stage == "transferring" then
			state.transferring = true
			refreshHud()
			task.delay(0.4, showTransfer, data.text or "TRANSFERRING", "Your crew's observation room is sealed and waiting.")
		elseif data.stage == "returning" then
			state.transferring = true
			Terminals.close(true)
			confirm.Visible = false
			refreshHud()
			showTransfer(data.text or "RETURNING TO THE DISPATCH HALL", "Please stand by.")
		elseif data.stage == "failed" then
			state.transferring = false
			hideTransfer()
			refreshHud()
		end
	elseif kind == "countdown" then
		Ambience.countdown(data)
		if data.state == "aborted" and data.reason then
			toast("Transfer aborted: " .. data.reason, "error")
		end
	elseif kind == "launch" then
		onLaunch(data)
	end
end)

----------------------------------------------------------------------
-- Start up
----------------------------------------------------------------------

Ambience.init(ctx)
Displays.init(ctx)
Terminals.init(ctx)

RunService.Heartbeat:Connect(function()
	local party = ctx.data.party
	if banner.Visible and party and party.countdownEnds then
		local left = math.max(0, party.countdownEnds - workspace:GetServerTimeNow())
		local dest = Config.destination(party.dest)
		bannerTitle.Text = "TRANSFER TO " .. (dest and dest.number or "?") .. " IN"
		bannerCount.Text = tostring(math.ceil(left))
		bannerFill.Size = UDim2.fromScale(math.clamp(left / Config.CountdownSeconds, 0, 1), 1)
	end
end)

player.CharacterAdded:Connect(function()
	if state.launching then
		return
	end
	task.wait()
	if camera.CameraType == Enum.CameraType.Scriptable and not Terminals.isOpen() and not state.intro then
		camera.CameraType = Enum.CameraType.Custom
	end
end)

if mode == "Room" then
	ctx.send("state")
else
	ctx.send("listings")
end

-- the regular loading screen goes first (it's copied into PlayerGui when the character spawns)
if not player.Character then
	player.CharacterAdded:Wait()
end
local loading = playerGui:FindFirstChild("LoadingScreen") or playerGui:WaitForChild("LoadingScreen", 6)
local waitStart = os.clock()
while loading and loading.Parent and loading.Enabled and os.clock() - waitStart < 30 do
	task.wait(0.1)
end

local skipIntro = arrival ~= nil or (RunService:IsStudio() and workspace:GetAttribute("LobbySkipIntro") == true)
if mode == "Lobby" and not skipIntro then
	state.intro = true
	refreshHud()
	local ok, err = pcall(Intro.play, ctx, Ambience)
	if not ok then
		warn("[LobbyClient] intro failed: " .. tostring(err))
		camera.CameraType = Enum.CameraType.Custom
		pcall(function()
			require(player.PlayerScripts:WaitForChild("PlayerModule")):GetControls():Enable()
		end)
	end
	state.intro = false
else
	local music = workspace:FindFirstChild("Liminal Space Creepy Music")
	if music and music:IsA("Sound") then
		music.Volume = if mode == "Room" then 0.18 else 0.22
	end
end

state.hudReady = true
refreshHud()
if mode == "Lobby" then
	playerGui:SetAttribute("LobbyReady", true)
	if arrival and type(arrival.notice) == "string" then
		toast(string.sub(arrival.notice, 1, 120), "info")
	end
	task.delay(40, function()
		UI.tween(hint, 1.5, { TextTransparency = 1, TextStrokeTransparency = 1 })
	end)
else
	task.delay(8, function()
		if not readySignal then
			playerGui:SetAttribute("LobbyReady", true)
		end
	end)
end
