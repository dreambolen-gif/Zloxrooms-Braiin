-- Wall screens, decorative camera monitors and crew name tags (client).
--   Dispatch hall:     the four expedition boards on the dispatch island.
--   Observation room:  the party display over the transfer door, the room sign and crew name tags.
--   Both:              DecorMonitor screens show decorative VHS camera feeds (see VHSFeed).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local UserInputService = game:GetService("UserInputService")

local Lobby = script.Parent
local UI = require(Lobby:WaitForChild("UI"))
local Config = require(Lobby:WaitForChild("Config"))
local VHSFeed = require(Lobby:WaitForChild("VHSFeed"))
local C = UI.C
local RIGHT, CENTER = Enum.TextXAlignment.Right, Enum.TextXAlignment.Center

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local Displays = {}
local ctx = nil
local boards, partyScreens, signs, feeds = {}, {}, {}, {}
local tags = {}

local BOARD_BG = Color3.fromRGB(8, 7, 4)
local BOARD_BAR = Color3.fromRGB(30, 23, 6)

local function surface(part, canvas, name, brightness)
	local gui = Instance.new("SurfaceGui")
	gui.Name = name
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = canvas
	gui.LightInfluence = 0
	gui.Brightness = brightness or 1.2
	gui.MaxDistance = 160
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Adornee = part
	gui.Parent = player:WaitForChild("PlayerGui")
	local root = UI.frame(gui, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = BOARD_BG, ClipsDescendants = true })
	return gui, root
end

local function boardStatus(p)
	if p.status == "COUNTDOWN" or p.status == "LAUNCHING" then
		return "DEPARTING", C.red
	elseif p.status == "FORMING" then
		return "FORMING", C.amber
	elseif p.count >= p.max then
		return "FULL", C.amber
	elseif p.access == "CLOSED" then
		return "CLOSED", C.dim
	elseif p.access == "FRIENDS" then
		return "FRIENDS", C.amber
	end
	return "BOARDING", C.green
end

----------------------------------------------------------------------
-- Expedition boards (dispatch hall)
----------------------------------------------------------------------

local function renderBoard(b)
	UI.clear(b.content)
	local root = b.content
	local listings = ctx.data.listings
	local parties = listings and listings.parties or {}
	local header = UI.frame(root, { Size = UDim2.new(1, 0, 0, 72), BackgroundColor3 = BOARD_BAR })
	UI.label(header, "SITE-0 DISPATCH  -  EXPEDITIONS", { Position = UDim2.fromOffset(26, 0), Size = UDim2.fromOffset(760, 72), FontFace = UI.MonoBold, TextSize = 40, TextColor3 = C.amber })
	b.clock = UI.label(header, UI.clock(), { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -26, 0, 0), Size = UDim2.fromOffset(220, 72), TextXAlignment = RIGHT, FontFace = UI.MonoBold, TextSize = 40, TextColor3 = C.amber })
	local cols = { { "CALLSIGN", 26 }, { "LEADER", 276 }, { "CREW", 556 }, { "DESTINATION", 666 }, { "STATUS", 1006, RIGHT } }
	for _, col in cols do
		UI.label(root, col[1], { AnchorPoint = if col[3] then Vector2.new(1, 0) else Vector2.zero, Position = UDim2.fromOffset(col[2], 80), Size = UDim2.fromOffset(240, 34), TextSize = 26, TextColor3 = C.dim, TextXAlignment = col[3] or Enum.TextXAlignment.Left })
	end
	UI.frame(root, { Position = UDim2.fromOffset(20, 116), Size = UDim2.new(1, -40, 0, 2), BackgroundColor3 = Color3.fromRGB(70, 56, 20) })
	if listings and not listings.ok then
		UI.label(root, "DISPATCH NETWORK OFFLINE", { Position = UDim2.fromOffset(0, 190), Size = UDim2.new(1, 0, 0, 70), FontFace = UI.MonoBold, TextSize = 54, TextColor3 = C.red, TextXAlignment = CENTER })
	elseif #parties == 0 then
		UI.label(root, "NO ACTIVE EXPEDITIONS", { Position = UDim2.fromOffset(0, 170), Size = UDim2.new(1, 0, 0, 70), FontFace = UI.MonoBold, TextSize = 56, TextColor3 = C.amber, TextXAlignment = CENTER })
		UI.label(root, "FORM A CREW AT ANY DISPATCH TERMINAL", { Position = UDim2.fromOffset(0, 250), Size = UDim2.new(1, 0, 0, 50), TextSize = 36, TextColor3 = C.dim, TextXAlignment = CENTER })
	else
		local perPage = 5
		local pageCount = math.ceil(#parties / perPage)
		b.page = ((b.page or 1) - 1) % pageCount + 1
		for i = 1, perPage do
			local p = parties[(b.page - 1) * perPage + i]
			if not p then
				break
			end
			local y = 124 + (i - 1) * 58
			local dest = Config.destination(p.dest)
			local status, color = boardStatus(p)
			UI.label(root, p.callsign, { Position = UDim2.fromOffset(26, y), Size = UDim2.fromOffset(240, 54), FontFace = UI.MonoBold, TextSize = 36, TextColor3 = C.amber })
			UI.label(root, p.leader, { Position = UDim2.fromOffset(276, y), Size = UDim2.fromOffset(270, 54), TextSize = 34, TextColor3 = C.amber, TextTruncate = Enum.TextTruncate.AtEnd })
			UI.label(root, ("%d/%d"):format(p.count, p.max), { Position = UDim2.fromOffset(556, y), Size = UDim2.fromOffset(100, 54), FontFace = UI.MonoBold, TextSize = 36, TextColor3 = C.amber })
			UI.label(root, dest and dest.number or "?", { Position = UDim2.fromOffset(666, y), Size = UDim2.fromOffset(200, 54), TextSize = 34, TextColor3 = C.amber })
			UI.label(root, status, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(1006, y), Size = UDim2.fromOffset(200, 54), FontFace = UI.MonoBold, TextSize = 34, TextColor3 = color, TextXAlignment = RIGHT })
		end
		if pageCount > 1 then
			UI.label(root, ("PAGE %d/%d"):format(b.page, pageCount), { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -26, 0, 412), Size = UDim2.fromOffset(200, 30), TextSize = 24, TextColor3 = C.dim, TextXAlignment = RIGHT })
		end
	end
	local tick = UI.frame(root, { Position = UDim2.new(0, 0, 1, -50), Size = UDim2.new(1, 0, 0, 50), BackgroundColor3 = BOARD_BAR, ClipsDescendants = true })
	local dep = listings and listings.departure
	local items = {
		"PERSONNEL ON SITE: " .. tostring(listings and listings.personnel or 1),
		"ACTIVE EXPEDITIONS: " .. #parties,
		if dep then ("LAST DEPARTURE: " .. dep.callsign .. " > " .. dep.dest) else "LAST DEPARTURE: NONE LOGGED",
		"FORM OR JOIN A CREW AT ANY DISPATCH TERMINAL",
		"SPECIMEN CHAMBER 0-A: SEALED",
		"ALMOND WATER AVAILABLE AT ALL COOLERS",
	}
	b.ticker = UI.label(tick, table.concat(items, "     ///     ") .. "     ///     ", { Position = UDim2.fromOffset(b.tickerX or 1032, 0), Size = UDim2.fromOffset(0, 50), AutomaticSize = Enum.AutomaticSize.X, TextSize = 30, TextColor3 = C.amber, FontFace = UI.MonoBold })
end

----------------------------------------------------------------------
-- Party display, room sign, name tags (observation room)
----------------------------------------------------------------------

local function renderPartyScreen(s)
	UI.clear(s.content)
	s.countdown = nil
	local root = s.content
	local party = ctx.data.party
	if not party then
		UI.label(root, "AWAITING CREW MANIFEST", { Size = UDim2.fromScale(1, 1), FontFace = UI.MonoBold, TextSize = 72, TextColor3 = C.amber, TextXAlignment = CENTER })
		return
	end
	local dest = Config.destination(party.dest)
	UI.label(root, "EXPEDITION", { Position = UDim2.fromOffset(40, 18), Size = UDim2.fromOffset(500, 40), TextSize = 34, TextColor3 = C.dim })
	UI.label(root, party.callsign, { Position = UDim2.fromOffset(36, 52), Size = UDim2.fromOffset(880, 110), FontFace = UI.MonoBold, TextSize = 104, TextColor3 = C.amber })
	UI.label(root, ("ROOM %s  -  DESTINATION %s"):format(party.room, if dest then (dest.number .. " / " .. dest.name) else "?"), { Position = UDim2.fromOffset(40, 166), Size = UDim2.fromOffset(900, 46), TextSize = 36, TextColor3 = C.text, TextTruncate = Enum.TextTruncate.AtEnd })
	local x = 40
	for _, m in party.members do
		local color = if m.leader then C.gold elseif m.ready then C.green else C.red
		local mark = if m.leader then "* " elseif m.ready then "+ " else "- "
		local l = UI.label(root, mark .. m.display, { Position = UDim2.fromOffset(x, 240), Size = UDim2.fromOffset(0, 50), AutomaticSize = Enum.AutomaticSize.X, FontFace = UI.MonoBold, TextSize = 36, TextColor3 = color })
		x += math.min(320, math.max(l.TextBounds.X, #(mark .. m.display) * 20) + 46)
		if x > 900 then
			break
		end
	end
	UI.frame(root, { Position = UDim2.fromOffset(950, 24), Size = UDim2.fromOffset(3, 312), BackgroundColor3 = Color3.fromRGB(70, 56, 20) })
	if party.status == "COUNTDOWN" then
		UI.label(root, "TRANSFER IN", { Position = UDim2.fromOffset(980, 20), Size = UDim2.fromOffset(500, 50), FontFace = UI.MonoBold, TextSize = 44, TextColor3 = C.red, TextXAlignment = CENTER })
		s.countdown = UI.label(root, "", { Position = UDim2.fromOffset(980, 70), Size = UDim2.fromOffset(500, 260), FontFace = UI.MonoBold, TextSize = 240, TextColor3 = C.red, TextXAlignment = CENTER })
	elseif party.status == "LAUNCHING" then
		UI.label(root, "TRANSFER\nIN PROGRESS", { Position = UDim2.fromOffset(980, 60), Size = UDim2.fromOffset(500, 240), FontFace = UI.MonoBold, TextSize = 64, TextColor3 = C.amber, TextXAlignment = CENTER })
	else
		local ready, need = 0, 0
		for _, m in party.members do
			if not m.leader then
				need += 1
				if m.ready then
					ready += 1
				end
			end
		end
		UI.label(root, ("CREW %d/%d"):format(#party.members, party.max), { Position = UDim2.fromOffset(980, 30), Size = UDim2.fromOffset(500, 80), FontFace = UI.MonoBold, TextSize = 70, TextColor3 = C.amber, TextXAlignment = CENTER })
		UI.label(root, ("%d/%d READY"):format(ready, need), { Position = UDim2.fromOffset(980, 120), Size = UDim2.fromOffset(500, 80), FontFace = UI.MonoBold, TextSize = 64, TextColor3 = if ready == need then C.green else C.amber, TextXAlignment = CENTER })
		UI.label(root, if ready == need then "AWAITING LEADER" else "AWAITING CREW", { Position = UDim2.fromOffset(980, 220), Size = UDim2.fromOffset(500, 60), TextSize = 42, TextColor3 = C.dim, TextXAlignment = CENTER })
	end
end

local function renderSign(s)
	UI.clear(s.content)
	local party = ctx.data.party
	UI.label(s.content, if party then ("OBSERVATION ROOM %s  -  EXPEDITION %s"):format(party.room, party.callsign) else "OBSERVATION ROOM", { Size = UDim2.fromScale(1, 1), FontFace = UI.MonoBold, TextSize = 64, TextColor3 = C.amber, TextXAlignment = CENTER })
end

local function updateTags()
	local party = ctx.data.party
	local seen = {}
	if party then
		for _, m in party.members do
			local p = if m.bot then nil else Players:GetPlayerByUserId(m.userId)
			local character = p and p.Character
			local head = character and character:FindFirstChild("Head")
			if head then
				seen[m.userId] = true
				local tag = tags[m.userId]
				if not tag or not tag.gui.Parent or tag.gui.Adornee ~= head then
					if tag then
						tag.gui:Destroy()
					end
					local gui = Instance.new("BillboardGui")
					gui.Name = "CrewTag"
					gui.Size = UDim2.fromOffset(220, 56)
					gui.StudsOffset = Vector3.new(0, 2.7, 0)
					gui.MaxDistance = 80
					gui.LightInfluence = 0
					gui.ResetOnSpawn = false
					gui.Adornee = head
					gui.Parent = player:WaitForChild("PlayerGui")
					local name = UI.label(gui, "", { Size = UDim2.new(1, 0, 0, 30), FontFace = UI.SansBold, TextSize = 22, TextXAlignment = CENTER, TextColor3 = C.white, TextStrokeTransparency = 0.4 })
					local state = UI.label(gui, "", { Position = UDim2.fromOffset(0, 28), Size = UDim2.new(1, 0, 0, 24), FontFace = UI.MonoBold, TextSize = 18, TextXAlignment = CENTER, TextStrokeTransparency = 0.5 })
					tag = { gui = gui, name = name, state = state }
					tags[m.userId] = tag
				end
				tag.name.Text = m.display
				tag.state.Text = if m.leader then "* LEADER" elseif m.ready then "READY" else "NOT READY"
				tag.state.TextColor3 = if m.leader then C.gold elseif m.ready then C.green else C.red
				tag.name.TextColor3 = if m.leader then C.gold else C.white
				local humanoid = character:FindFirstChildOfClass("Humanoid")
				if humanoid then
					humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
				end
			end
		end
	end
	for uid, tag in tags do
		if not seen[uid] then
			tag.gui:Destroy()
			tags[uid] = nil
		end
	end
end

----------------------------------------------------------------------

function Displays.refresh(what)
	if what == "listings" then
		for _, b in boards do
			renderBoard(b)
		end
	elseif what == "party" then
		for _, s in partyScreens do
			renderPartyScreen(s)
		end
		for _, s in signs do
			renderSign(s)
		end
		updateTags()
	end
end

function Displays.init(context)
	ctx = context
	for _, part in CollectionService:GetTagged("ExpeditionBoard") do
		local gui, root = surface(part, Vector2.new(1032, 492), "ExpeditionBoard", 1.25)
		local b = { gui = gui, content = root, page = 1 }
		table.insert(boards, b)
		renderBoard(b)
	end
	for _, part in CollectionService:GetTagged("PartyDisplay") do
		local gui, root = surface(part, Vector2.new(1500, 360), "PartyDisplay", 1.3)
		local s = { gui = gui, content = root }
		table.insert(partyScreens, s)
		renderPartyScreen(s)
	end
	for _, part in CollectionService:GetTagged("RoomSign") do
		for _, old in part:GetChildren() do
			if old:IsA("SurfaceGui") then
				old.Enabled = false
			end
		end
		local gui, root = surface(part, Vector2.new(1200, 160), "RoomSign", 1.1)
		root.BackgroundColor3 = Color3.fromRGB(12, 12, 10)
		local s = { gui = gui, content = root }
		table.insert(signs, s)
		renderSign(s)
	end
	for i, part in CollectionService:GetTagged("DecorMonitor") do
		local canvas = Vector2.new(math.floor(part.Size.X * 150), math.floor(part.Size.Y * 150))
		local gui, root = surface(part, canvas, "CameraFeed", 1.05)
		gui.MaxDistance = 80
		local feed = VHSFeed.new(root, {
			label = part:GetAttribute("CamLabel") or "CAM",
			location = part:GetAttribute("Location") or "",
			mode = part:GetAttribute("Mode") or "feed",
			scene = part:GetAttribute("Scene") or "level0",
			seed = i * 97 + 13,
		})
		table.insert(feeds, { feed = feed, part = part, nextAt = 0 })
	end

	Players.PlayerAdded:Connect(function(p)
		p.CharacterAdded:Connect(function()
			task.wait(0.5)
			updateTags()
		end)
	end)
	for _, p in Players:GetPlayers() do
		p.CharacterAdded:Connect(function()
			task.wait(0.5)
			updateTags()
		end)
	end

	local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	local feedStep = if touch then 1 / 8 else 1 / 14
	local feedRange = if touch then 36 else 52
	local lastSlow, lastTagCheck = 0, 0
	RunService.Heartbeat:Connect(function(dt)
		local t = os.clock()
		-- camera feeds near the player and in front of the camera
		local camCF = camera.CFrame
		for _, f in feeds do
			if t >= f.nextAt then
				f.nextAt = t + feedStep
				local delta = f.part.Position - camCF.Position
				local dist = delta.Magnitude
				if dist < feedRange and (dist < 6 or camCF.LookVector:Dot(delta / dist) > 0.15) then
					f.feed:update(t, feedStep)
				end
			end
		end
		-- ticker
		for _, b in boards do
			if b.ticker then
				local width = b.ticker.AbsoluteSize.X
				local x = (b.tickerX or 1032) - 90 * dt
				if width > 0 and x < -width then
					x = 1032
				end
				b.tickerX = x
				b.ticker.Position = UDim2.fromOffset(math.floor(x), 0)
			end
		end
		if t - lastSlow >= 0.2 then
			lastSlow = t
			local party = ctx.data.party
			local left = if party and party.countdownEnds then math.max(0, math.ceil(party.countdownEnds - workspace:GetServerTimeNow())) else 0
			for _, s in partyScreens do
				if s.countdown then
					s.countdown.Text = string.format("%02d", left)
				end
			end
			for _, b in boards do
				if b.clock then
					b.clock.Text = UI.clock()
				end
				-- page through long lists
				local parties = ctx.data.listings and ctx.data.listings.parties or {}
				if #parties > 5 and t - (b.pageAt or 0) > 6 then
					b.pageAt = t
					b.page = (b.page or 1) + 1
					renderBoard(b)
				end
			end
		end
		if ctx.mode == "Room" and t - lastTagCheck > 2 then
			lastTagCheck = t
			updateTags()
		end
	end)
end

return Displays
