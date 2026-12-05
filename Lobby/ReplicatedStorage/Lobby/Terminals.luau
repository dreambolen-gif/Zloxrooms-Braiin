-- The physical computers: dispatch terminals in the hall, party consoles in the observation rooms.
-- Use a terminal's prompt and the camera glides to its monitor; the interface is drawn on the
-- monitor itself (a SurfaceGui adorned to the screen part), not as a flat overlay.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")

local Lobby = script.Parent
local UI = require(Lobby:WaitForChild("UI"))
local Config = require(Lobby:WaitForChild("Config"))
local VHSFeed = require(Lobby:WaitForChild("VHSFeed"))
local Wiki = require(Lobby:WaitForChild("Wiki"))
local C = UI.C

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local CANVAS = Vector2.new(860, 648)
local TERMINAL_FOV = 40
local LEFT, RIGHT, CENTER = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right, Enum.TextXAlignment.Center

local Terminals = {}
local ctx = nil
local terms = {}
local active = nil
local saved = nil
local hud, backButton, modal
local controls = nil
local normalFov = 70
local pages, overlays = {}, {}

local ACCESS_HELP = {
	OPEN = "Anyone in the dispatch hall can join.",
	FRIENDS = "Only friends of the leader can join.",
	CLOSED = "No new members. Current crew only.",
}

local DOCS = {
	{
		title = "INCIDENT 0-117",
		sub = "CONTAINMENT FAILURE",
		body = "LOCATION: SPECIMEN CHAMBER 0-A\nTIME: 03:14 (ALL CLOCKS)\n\nThe hum inside Chamber 0-A rose eleven decibels. The chamber lights shifted toward yellow. Fourteen researchers on the dispatch floor reported the smell of damp carpet.\n\nWhen the lights recovered, the chamber was empty. The fourteen were not on the dispatch floor. They were on the camera feeds, walking a hallway this facility does not have.\n\nPERSONNEL UNACCOUNTED FOR: 14\nFEEDS: STILL RECORDING",
	},
	{
		title = "PROTOCOL 4.2",
		sub = "EXPEDITION PROCEDURE",
		body = "1. Form a crew at any dispatch terminal. Do not enter a level alone if a crew is available.\n2. Each crew is held in its own observation room until every member reports READY.\n3. Only the expedition leader can authorise the transfer. Transfers are one-way.\n4. Inside Level 0: stay quiet, use your light sparingly, find the EXIT door.\n5. If something wearing your teammate's name walks toward you, look at it. Keep looking.",
	},
	{
		title = "FIELD NOTE",
		sub = "RESEARCHER [REDACTED]",
		body = "It hears you before it sees you. Sprinting is loud. Walking is quieter. Standing still in a locker is quietest.\n\nIt loses you when you break line of sight and keep moving. Three seconds, give or take. Then it starts guessing where you went.\n\nDon't let it guess right.",
	},
	{
		title = "MAINTENANCE LOG",
		sub = "SECTOR 4 LIGHTING",
		body = "Replaced tube 4-17 (flicker).\nReplaced tube 4-17 (flicker).\nReplaced tube 4-17 (flicker).\nReplaced tube 4-17 (flicker).\n\nNOTE: there is no tube 4-17. Sector 4 has sixteen tubes.\nNOTE: the hum stops while you count them.",
	},
	{
		title = "CAMERA 09",
		sub = "TRANSCRIPT",
		body = "[03:14:02] Corridor, yellow, empty.\n[03:14:09] Corridor, yellow, empty.\n[03:14:16] Corridor, yellow. Figure at the far end.\n[03:14:23] Corridor, yellow. Figure closer.\n[03:14:30] Figure is looking at the camera.\n[03:14:31] Camera 09 removed from rotation.\n\nDO NOT RESTORE CAMERA 09.",
	},
	{
		title = "NOTICE",
		sub = "ALMOND WATER",
		body = "Almond water rations are issued from every cooler on Sublevel 4.\n\nIt is the only liquid recovered from the levels that is safe to drink. If it tastes of anything other than almonds, stop drinking and report to medical immediately.\n\nIf medical is not where you left it, do not look for medical.",
	},
}

local function touchOnly()
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

local function promptHint(verb)
	if touchOnly() then
		return "> TAP " .. verb
	elseif UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled then
		return "> PRESS [X] TO " .. verb
	end
	return "> PRESS [E] TO " .. verb
end

local function destOf(key)
	return Config.destination(key)
end

local function partyCounts(party)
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

-- What the browser shows for a party, and whether it can be joined.
local function listingStatus(p)
	if p.rejoin then
		return "REJOIN", true, C.amber
	end
	if p.block then
		return p.block, false, if p.block == "FULL" or p.block == "DEPARTING" then C.amber else C.red
	end
	if p.status == "FORMING" then
		return "JOIN", true, C.green
	end
	return "JOIN", true, C.green
end

----------------------------------------------------------------------
-- Camera
----------------------------------------------------------------------

-- Where the camera sits so the monitor fills most of the screen (below the top bar).
local function viewFor(screen)
	local vp = camera.ViewportSize
	local inset = GuiService:GetGuiInset().Y
	local fill = if touchOnly() or vp.Y < 520 then 0.95 else 0.84
	local tanHalf = math.tan(math.rad(TERMINAL_FOV) / 2)
	local usable = math.max(0.5, (vp.Y - inset) / vp.Y)
	local aspect = vp.X / math.max(1, vp.Y)
	local h, w = screen.Size.Y, screen.Size.X
	local d = math.max((h / 2) / (tanHalf * fill * usable), (w / 2) / (tanHalf * aspect * fill))
	local worldPerPixel = (2 * d * tanHalf) / math.max(1, vp.Y)
	local up = screen.CFrame.UpVector
	local shift = up * (inset / 2) * worldPerPixel
	local pos = screen.Position + screen.CFrame.LookVector * (d + screen.Size.Z / 2) + shift
	return CFrame.lookAt(pos, screen.Position + shift, up)
end

local function setCharacterHidden(hidden)
	local character = player.Character
	if not character then
		return
	end
	for _, d in character:GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Decal") then
			d.LocalTransparencyModifier = if hidden then 1 else 0
		end
	end
end

----------------------------------------------------------------------
-- Rendering
----------------------------------------------------------------------

local render

local function go(term, page, data)
	term.page = page
	term.pageData = data or {}
	term.overlay = nil
	if term.feed then
		term.feed:destroy()
		term.feed = nil
	end
	render(term, true)
end

local function openOverlay(term, kind, data)
	term.overlay = { kind = kind, data = data or {} }
	render(term, false)
end

local function closeOverlay(term)
	term.overlay = nil
	render(term, false)
end

local function overlayPanel(parent, title, height, tone)
	local dim = Instance.new("TextButton")
	dim.Name = "Overlay"
	dim.Text = ""
	dim.AutoButtonColor = false
	dim.BorderSizePixel = 0
	dim.Size = UDim2.fromScale(1, 1)
	dim.BackgroundColor3 = Color3.new(0, 0, 0)
	dim.BackgroundTransparency = 0.25
	dim.ZIndex = 20
	dim.Selectable = false
	dim.Parent = parent
	local panel = UI.frame(dim, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(720, height or 340),
		BackgroundColor3 = C.bg,
	})
	local color = if tone == "error" then C.red elseif tone == "warn" then C.amber else C.text
	UI.stroke(panel, color, 3)
	UI.label(panel, title, { Position = UDim2.fromOffset(28, 16), Size = UDim2.fromOffset(664, 40), FontFace = UI.MonoBold, TextSize = 32, TextColor3 = color })
	UI.frame(panel, { Position = UDim2.fromOffset(28, 60), Size = UDim2.fromOffset(664, 2), BackgroundColor3 = C.line })
	return panel
end

local function backButton_(term, body, target)
	return UI.button(body, "< BACK", { position = UDim2.fromOffset(20, 12), size = UDim2.fromOffset(130, 48), textSize = 24 }, function()
		go(term, target or "menu")
	end)
end

local function pageTitle(body, text, x)
	return UI.label(body, text, { Position = UDim2.fromOffset(x or 170, 12), Size = UDim2.fromOffset(500, 48), FontFace = UI.MonoBold, TextSize = 32 })
end

-- Idle screens (nobody using the terminal) ---------------------------

local function renderIdle(term)
	local root = term.content
	term.live.clock = UI.label(root, UI.clock(), { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -36, 0, 30), Size = UDim2.fromOffset(200, 40), TextXAlignment = RIGHT, TextColor3 = C.dim, TextSize = 28 })
	if term.kind == "party" then
		local party = ctx.data.party
		UI.label(root, "PARTY CONTROL", { Position = UDim2.fromOffset(40, 30), Size = UDim2.fromOffset(560, 60), FontFace = UI.Display, TextSize = 40 })
		UI.label(root, if party then ("EXPEDITION " .. party.callsign .. "  ·  ROOM " .. party.room) else "LINKING...", { Position = UDim2.fromOffset(40, 92), Size = UDim2.fromOffset(780, 36), TextSize = 28, TextColor3 = C.dim })
		if party then
			local dest = destOf(party.dest)
			if party.status == "COUNTDOWN" then
				UI.label(root, "TRANSFER TO " .. (dest and dest.number or "?") .. " IN", { Position = UDim2.fromOffset(40, 180), Size = UDim2.fromOffset(780, 50), FontFace = UI.MonoBold, TextSize = 40, TextColor3 = C.red, TextXAlignment = CENTER })
				term.live.countdown = UI.label(root, "", { Position = UDim2.fromOffset(40, 230), Size = UDim2.fromOffset(780, 200), FontFace = UI.MonoBold, TextSize = 190, TextColor3 = C.red, TextXAlignment = CENTER })
				term.live.countdownFormat = "%02d"
			elseif party.status == "LAUNCHING" then
				UI.label(root, "TRANSFER IN PROGRESS", { Position = UDim2.fromOffset(40, 240), Size = UDim2.fromOffset(780, 80), FontFace = UI.MonoBold, TextSize = 56, TextColor3 = C.amber, TextXAlignment = CENTER })
				UI.label(root, "STAND CLEAR OF THE TRANSFER DOOR", { Position = UDim2.fromOffset(40, 320), Size = UDim2.fromOffset(780, 50), TextSize = 32, TextColor3 = C.amber, TextXAlignment = CENTER })
			else
				local ready, need = partyCounts(party)
				UI.label(root, ("CREW %d/%d"):format(#party.members, party.max), { Position = UDim2.fromOffset(40, 160), Size = UDim2.fromOffset(380, 56), FontFace = UI.MonoBold, TextSize = 46 })
				UI.label(root, ("%d/%d READY"):format(ready, need), { Position = UDim2.fromOffset(440, 160), Size = UDim2.fromOffset(380, 56), FontFace = UI.MonoBold, TextSize = 46, TextXAlignment = RIGHT, TextColor3 = if ready == need then C.green else C.amber })
				for i, m in party.members do
					if i > 8 then
						break
					end
					local col, row = (i - 1) % 2, (i - 1) // 2
					local mark = if m.leader then "* " elseif m.ready then "+ " else "- "
					UI.label(root, mark .. m.display, {
						Position = UDim2.fromOffset(40 + col * 400, 232 + row * 46),
						Size = UDim2.fromOffset(380, 42),
						TextSize = 30,
						TextTruncate = Enum.TextTruncate.AtEnd,
						TextColor3 = if m.leader then C.gold elseif m.ready then C.green else C.red,
					})
				end
				UI.label(root, "DESTINATION: " .. (dest and (dest.number .. " - " .. dest.name) or "?"), { Position = UDim2.fromOffset(40, 430), Size = UDim2.fromOffset(780, 44), TextSize = 30, TextColor3 = C.amber, TextTruncate = Enum.TextTruncate.AtEnd })
			end
		end
		term.live.cursorBase = promptHint("OPEN CONSOLE")
	elseif term.kind == "archive" then
		UI.label(root, "FACILITY ARCHIVE", { Position = UDim2.fromOffset(40, 30), Size = UDim2.fromOffset(640, 64), FontFace = UI.Display, TextSize = 40 })
		UI.label(root, ("RECORDS TERMINAL %02d  ·  SUBLEVEL 4"):format(term.id), { Position = UDim2.fromOffset(40, 96), Size = UDim2.fromOffset(780, 36), TextSize = 26, TextColor3 = C.dim })
		UI.frame(root, { Position = UDim2.fromOffset(40, 146), Size = UDim2.fromOffset(780, 2), BackgroundColor3 = C.line })
		UI.label(root, "Facility index, level records,\nentities, anomalies and incident files.\n\nDo not remove documents from this room.", { Position = UDim2.fromOffset(40, 176), Size = UDim2.fromOffset(780, 240), TextSize = 32, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
		term.live.cursorBase = promptHint("OPEN ARCHIVE")
	else
		local listings = ctx.data.listings
		local parties = listings and listings.parties or {}
		UI.label(root, "DISPATCH-OS", { Position = UDim2.fromOffset(40, 30), Size = UDim2.fromOffset(560, 64), FontFace = UI.Display, TextSize = 46 })
		UI.label(root, ("TERMINAL %02d  ·  SITE-0 DISPATCH WING"):format(term.id), { Position = UDim2.fromOffset(40, 96), Size = UDim2.fromOffset(780, 36), TextSize = 26, TextColor3 = C.dim })
		UI.frame(root, { Position = UDim2.fromOffset(40, 146), Size = UDim2.fromOffset(780, 2), BackgroundColor3 = C.line })
		if listings and not listings.ok then
			UI.label(root, "DISPATCH NETWORK OFFLINE", { Position = UDim2.fromOffset(40, 170), Size = UDim2.fromOffset(780, 48), FontFace = UI.MonoBold, TextSize = 36, TextColor3 = C.red })
		else
			UI.label(root, "ACTIVE EXPEDITIONS: " .. #parties, { Position = UDim2.fromOffset(40, 166), Size = UDim2.fromOffset(780, 48), FontFace = UI.MonoBold, TextSize = 36 })
			if #parties == 0 then
				UI.label(root, "No crews forming. Be the first.", { Position = UDim2.fromOffset(40, 226), Size = UDim2.fromOffset(780, 40), TextSize = 30, TextColor3 = C.dim })
			end
			for i = 1, math.min(5, #parties) do
				local p = parties[i]
				local dest = destOf(p.dest)
				local text, _, color = listingStatus(p)
				UI.label(root, ("%-11s %d/%d  %s"):format(p.callsign, p.count, p.max, dest and dest.number or "?"), { Position = UDim2.fromOffset(40, 222 + (i - 1) * 50), Size = UDim2.fromOffset(560, 44), TextSize = 30 })
				UI.label(root, if text == "JOIN" then "OPEN" else text, { Position = UDim2.fromOffset(600, 222 + (i - 1) * 50), Size = UDim2.fromOffset(220, 44), TextSize = 30, TextXAlignment = RIGHT, TextColor3 = color })
			end
		end
		term.live.cursorBase = promptHint("LOG IN")
	end
	term.live.cursor = UI.label(root, term.live.cursorBase, { Position = UDim2.fromOffset(40, 560), Size = UDim2.fromOffset(780, 48), FontFace = UI.MonoBold, TextSize = 32 })
end

-- App chrome + page --------------------------------------------------

function render(term, animate)
	term.live = {}
	UI.clear(term.content)
	if term ~= active then
		renderIdle(term)
		return
	end
	local party = ctx.data.party
	local header = UI.frame(term.content, { Size = UDim2.new(1, 0, 0, 56), BackgroundColor3 = C.bg2 })
	UI.frame(header, { Position = UDim2.new(0, 0, 1, -2), Size = UDim2.new(1, 0, 0, 2), BackgroundColor3 = C.line })
	local title = if term.kind == "party"
		then ("PARTY CONTROL // " .. (if party then party.callsign else "..."))
		elseif term.kind == "archive" then ("ARCHIVE-OS // RECORDS %02d"):format(term.id)
		else ("DISPATCH-OS // TERMINAL %02d"):format(term.id)
	UI.label(header, title, { Position = UDim2.fromOffset(20, 0), Size = UDim2.new(1, -330, 1, 0), FontFace = UI.MonoBold, TextSize = 26, TextTruncate = Enum.TextTruncate.AtEnd })
	term.live.clock = UI.label(header, UI.clock(), { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -176, 0, 0), Size = UDim2.fromOffset(130, 56), TextXAlignment = RIGHT, TextColor3 = C.dim, TextSize = 24 })
	UI.button(header, "LOG OFF", { position = UDim2.new(1, -162, 0, 8), size = UDim2.fromOffset(150, 40), textSize = 22, textColor = C.amber, strokeColor = C.amber }, function()
		Terminals.close()
	end)
	local footer = UI.frame(term.content, { Position = UDim2.new(0, 0, 1, -40), Size = UDim2.new(1, 0, 0, 40), BackgroundColor3 = C.bg2 })
	UI.label(footer, "USER: " .. string.upper(player.DisplayName) .. "  ·  CLEARANCE: FIELD RESEARCHER", { Position = UDim2.fromOffset(20, 0), Size = UDim2.new(1, -240, 1, 0), TextColor3 = C.dim, TextSize = 18, TextTruncate = Enum.TextTruncate.AtEnd })
	term.live.net = UI.label(footer, "", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -20, 0, 0), Size = UDim2.fromOffset(220, 40), TextXAlignment = RIGHT, TextColor3 = C.dim, TextSize = 18 })
	local body = UI.frame(term.content, { Name = "Body", Position = UDim2.fromOffset(0, 56), Size = UDim2.new(1, 0, 1, -96), BackgroundTransparency = 1, ClipsDescendants = true })
	local builder = pages[term.page] or pages.menu
	builder(term, body, animate)
	if term.overlay then
		local fn = overlays[term.overlay.kind]
		if fn then
			fn(term, term.content, term.overlay.data)
		end
	end
end

-- Pages: boot ---------------------------------------------------------

pages.boot = function(term, body)
	local lines = if term.kind == "party"
		then {
			"PARTY CONTROL 1.4  -  OBSERVATION WING",
			"LINKING TO DEPARTURE CONSOLE ... OK",
			"VERIFYING CREW MANIFEST ... OK",
		}
		elseif term.kind == "archive" then {
			"SITE-0 ARCHIVE-OS 1.9",
			"AUTHENTICATING " .. string.upper(player.DisplayName) .. " ... OK",
			"MOUNTING RECORDS ... OK",
		}
		else {
			"SITE-0 DISPATCH-OS 2.3.1",
			"(C) BACKROOMS RESEARCH DIVISION - SUBLEVEL 4",
			"",
			"AUTHENTICATING " .. string.upper(player.DisplayName) .. " ... OK",
			"CLEARANCE: FIELD RESEARCHER",
			"SYNCING EXPEDITION REGISTRY ...",
		}
	local label = UI.label(body, table.concat(lines, "\n"), { Position = UDim2.fromOffset(30, 24), Size = UDim2.fromOffset(800, 480), TextSize = 28, TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true })
	UI.type(label, label.Text, 140)
	UI.play("Typing", 0.18, 1.1)
end

-- Pages: dispatch menu -----------------------------------------------

local function confirmJoin(term, p)
	openOverlay(term, "confirmJoin", { party = p })
end

pages.menu = function(term, body)
	local listings = ctx.data.listings
	local parties = listings and listings.parties or {}
	local rejoinParty = nil
	for _, p in parties do
		if p.rejoin then
			rejoinParty = p
			break
		end
	end
	local expedition = not rejoinParty and listings and listings.expedition
	local y = 20
	if expedition then
		local banner = UI.frame(body, { Position = UDim2.fromOffset(24, y), Size = UDim2.fromOffset(812, 84), BackgroundColor3 = Color3.fromRGB(42, 30, 8) })
		UI.stroke(banner, C.amber, 2)
		UI.label(banner, "SIGNAL LOST: EXPEDITION " .. expedition.callsign, { Position = UDim2.fromOffset(18, 8), Size = UDim2.fromOffset(580, 34), TextColor3 = C.amber, FontFace = UI.MonoBold, TextSize = 26 })
		UI.label(banner, "Your route to " .. expedition.dest .. " is still open.", { Position = UDim2.fromOffset(18, 44), Size = UDim2.fromOffset(580, 30), TextColor3 = C.dim, TextSize = 22 })
		UI.button(banner, "REJOIN", { position = UDim2.fromOffset(620, 14), size = UDim2.fromOffset(176, 56), textColor = C.amber, strokeColor = C.amber }, function()
			openOverlay(term, "working", { text = "RE-ESTABLISHING ROUTE TO " .. expedition.callsign })
			ctx.send("rejoinExpedition")
		end)
		y += 100
	elseif rejoinParty then
		local banner = UI.frame(body, { Position = UDim2.fromOffset(24, y), Size = UDim2.fromOffset(812, 84), BackgroundColor3 = Color3.fromRGB(42, 30, 8) })
		UI.stroke(banner, C.amber, 2)
		UI.label(banner, "SIGNAL LOST: EXPEDITION " .. rejoinParty.callsign, { Position = UDim2.fromOffset(18, 8), Size = UDim2.fromOffset(580, 34), TextColor3 = C.amber, FontFace = UI.MonoBold, TextSize = 26 })
		UI.label(banner, "Your crew is still waiting for you.", { Position = UDim2.fromOffset(18, 44), Size = UDim2.fromOffset(580, 30), TextColor3 = C.dim, TextSize = 22 })
		UI.button(banner, "REJOIN", { position = UDim2.fromOffset(620, 14), size = UDim2.fromOffset(176, 56), textColor = C.amber, strokeColor = C.amber }, function()
			confirmJoin(term, rejoinParty)
		end)
		y += 100
	end
	local items = {
		{ "> ACTIVE EXPEDITIONS", "browser", "[" .. #parties .. "]" },
		{ "> FORM NEW EXPEDITION", "create" },
		{ "> FREE ROAM", "freeroam" },
		{ "> LEVEL DOSSIERS", "dossier" },
		{ "> INCIDENT ARCHIVE", "archive" },
		{ "> FACILITY ARCHIVE", "wiki" },
	}
	local h = math.min(102, math.floor((512 - y) / #items))
	for _, item in items do
		local b = UI.button(body, item[1], { position = UDim2.fromOffset(24, y), size = UDim2.fromOffset(500, h - 16), align = LEFT, textSize = 30 }, function()
			go(term, item[2])
		end)
		if item[3] then
			UI.label(b, item[3], { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -16, 0.5, 0), Size = UDim2.fromOffset(90, 34), TextXAlignment = RIGHT, TextColor3 = C.amber, FontFace = UI.MonoBold, TextSize = 30 })
		end
		y += h
	end
	local top = if rejoinParty or expedition then 120 else 20
	local panel = UI.frame(body, { Position = UDim2.fromOffset(548, top), Size = UDim2.fromOffset(288, 532 - top - 20), BackgroundColor3 = C.bg2 })
	UI.stroke(panel, C.line, 2)
	UI.label(panel, "DISPATCH STATUS", { Position = UDim2.fromOffset(16, 10), Size = UDim2.fromOffset(256, 34), FontFace = UI.MonoBold, TextSize = 24, TextColor3 = C.dim })
	local lines = {
		{ "EXPEDITIONS", tostring(#parties) },
		{ "ON SITE", tostring(listings and listings.personnel or 1) },
		{ "NETWORK", if listings and listings.ok == false then "OFFLINE" else "OK" },
	}
	for i, line in lines do
		UI.label(panel, line[1], { Position = UDim2.fromOffset(16, 46 + (i - 1) * 38), Size = UDim2.fromOffset(170, 34), TextSize = 22 })
		UI.label(panel, line[2], { Position = UDim2.fromOffset(150, 46 + (i - 1) * 38), Size = UDim2.fromOffset(122, 34), TextSize = 22, TextXAlignment = RIGHT, FontFace = UI.MonoBold, TextColor3 = if line[2] == "OFFLINE" then C.red else C.text })
	end
	local dep = listings and listings.departure
	UI.label(panel, "LAST DEPARTURE", { Position = UDim2.fromOffset(16, 172), Size = UDim2.fromOffset(256, 30), TextSize = 20, TextColor3 = C.dim })
	UI.label(panel, if dep then (dep.callsign .. " > " .. dep.dest) else "NONE LOGGED", { Position = UDim2.fromOffset(16, 202), Size = UDim2.fromOffset(256, 30), TextSize = 22, TextColor3 = C.amber, TextTruncate = Enum.TextTruncate.AtEnd })
	if dep and dep.at then
		UI.label(panel, UI.ago(os.time() - dep.at) .. " ago", { Position = UDim2.fromOffset(16, 230), Size = UDim2.fromOffset(256, 28), TextSize = 20, TextColor3 = C.dim })
	end
	UI.label(panel, "Crews depart from private observation rooms. Form a crew or join one to begin.", { Position = UDim2.fromOffset(16, 270), Size = UDim2.fromOffset(256, 200), TextSize = 20, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = C.dim })
end

-- Pages: party browser -----------------------------------------------

pages.browser = function(term, body)
	backButton_(term, body)
	pageTitle(body, "ACTIVE EXPEDITIONS")
	local listings = ctx.data.listings
	local parties = listings and listings.parties or {}
	term.live.sync = UI.label(body, "", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -24, 0, 12), Size = UDim2.fromOffset(200, 48), TextXAlignment = RIGHT, TextColor3 = C.dim, TextSize = 20 })
	if listings and not listings.ok then
		UI.label(body, "DISPATCH NETWORK OFFLINE - RETRYING", { Position = UDim2.fromOffset(24, 200), Size = UDim2.fromOffset(812, 48), FontFace = UI.MonoBold, TextSize = 32, TextColor3 = C.red, TextXAlignment = CENTER })
		return
	end
	if #parties == 0 then
		UI.label(body, "NO ACTIVE EXPEDITIONS", { Position = UDim2.fromOffset(24, 170), Size = UDim2.fromOffset(812, 50), FontFace = UI.MonoBold, TextSize = 36, TextXAlignment = CENTER })
		UI.label(body, "Nobody is forming a crew right now.", { Position = UDim2.fromOffset(24, 224), Size = UDim2.fromOffset(812, 36), TextSize = 26, TextColor3 = C.dim, TextXAlignment = CENTER })
		UI.button(body, "FORM NEW EXPEDITION", { position = UDim2.fromOffset(230, 300), size = UDim2.fromOffset(400, 80), textSize = 28, textColor = C.amber, strokeColor = C.amber }, function()
			go(term, "create")
		end)
		return
	end
	local perPage = 4
	local pageCount = math.max(1, math.ceil(#parties / perPage))
	local pageIndex = math.clamp(term.pageData.page or 1, 1, pageCount)
	term.pageData.page = pageIndex
	local cols = { { "CALLSIGN", 24 }, { "LEADER", 240 }, { "CREW", 430 }, { "DEST", 520 } }
	for _, col in cols do
		UI.label(body, col[1], { Position = UDim2.fromOffset(col[2], 66), Size = UDim2.fromOffset(180, 28), TextSize = 20, TextColor3 = C.dim })
	end
	for i = 1, perPage do
		local p = parties[(pageIndex - 1) * perPage + i]
		if not p then
			break
		end
		local y = 98 + (i - 1) * 92
		local row = UI.frame(body, { Position = UDim2.fromOffset(16, y), Size = UDim2.fromOffset(828, 84), BackgroundColor3 = C.bg2 })
		UI.stroke(row, C.bg3, 2)
		local dest = destOf(p.dest)
		UI.label(row, p.callsign, { Position = UDim2.fromOffset(8, 6), Size = UDim2.fromOffset(210, 38), FontFace = UI.MonoBold, TextSize = 28 })
		UI.label(row, table.concat(p.names or {}, ", "), { Position = UDim2.fromOffset(8, 44), Size = UDim2.fromOffset(480, 30), TextSize = 18, TextColor3 = C.dim, TextTruncate = Enum.TextTruncate.AtEnd })
		UI.label(row, p.leader, { Position = UDim2.fromOffset(224, 6), Size = UDim2.fromOffset(180, 38), TextSize = 24, TextTruncate = Enum.TextTruncate.AtEnd })
		UI.label(row, ("%d/%d"):format(p.count, p.max), { Position = UDim2.fromOffset(414, 6), Size = UDim2.fromOffset(80, 38), FontFace = UI.MonoBold, TextSize = 26, TextColor3 = if p.count >= p.max then C.amber else C.text })
		UI.label(row, dest and dest.number or "?", { Position = UDim2.fromOffset(504, 6), Size = UDim2.fromOffset(130, 38), TextSize = 24, TextColor3 = C.amber })
		local access = if p.access == "FRIENDS" then "FRIENDS" elseif p.access == "CLOSED" then "CLOSED" else "OPEN"
		UI.label(row, access .. (if p.status == "FORMING" then " · FORMING" elseif p.status == "COUNTDOWN" or p.status == "LAUNCHING" then " · DEPARTING" else ""), { Position = UDim2.fromOffset(504, 44), Size = UDim2.fromOffset(150, 30), TextSize = 18, TextColor3 = C.dim })
		local text, can, color = listingStatus(p)
		UI.button(row, text, { position = UDim2.fromOffset(660, 12), size = UDim2.fromOffset(156, 60), textSize = if #text > 8 then 18 else 26, enabled = can, textColor = color, strokeColor = color }, function()
			confirmJoin(term, p)
		end)
	end
	if pageCount > 1 then
		UI.button(body, "<", { position = UDim2.fromOffset(250, 474), size = UDim2.fromOffset(80, 52), enabled = pageIndex > 1 }, function()
			term.pageData.page = pageIndex - 1
			render(term)
		end)
		UI.label(body, ("PAGE %d/%d"):format(pageIndex, pageCount), { Position = UDim2.fromOffset(340, 474), Size = UDim2.fromOffset(180, 52), TextXAlignment = CENTER, TextSize = 24 })
		UI.button(body, ">", { position = UDim2.fromOffset(530, 474), size = UDim2.fromOffset(80, 52), enabled = pageIndex < pageCount }, function()
			term.pageData.page = pageIndex + 1
			render(term)
		end)
	end
end

-- Pages: form a new expedition ---------------------------------------

pages.create = function(term, body)
	backButton_(term, body)
	local data = term.pageData
	pageTitle(body, if data.freeRoam then "FREE ROAM // UNLIMITED" else "FORM NEW EXPEDITION")
	data.dest = data.dest or Config.DefaultDestination
	data.max = data.max or Config.DefaultMaxSize
	data.access = data.access or "OPEN"
	if data.freeRoam then
		UI.label(body, Config.FreeRoam.description, { Position = UDim2.fromOffset(24, 66), Size = UDim2.fromOffset(812, 180), TextSize = 19, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
	else
		UI.label(body, "DESTINATION", { Position = UDim2.fromOffset(24, 70), Size = UDim2.fromOffset(300, 28), TextSize = 22, TextColor3 = C.dim })
	end
	for i, dest in if data.freeRoam then {} else Config.Destinations do
		local w = math.floor((812 - (#Config.Destinations - 1) * 12) / #Config.Destinations)
		local x = 24 + (i - 1) * (w + 12)
		local selected = data.dest == dest.key
		local card = UI.button(body, "", {
			position = UDim2.fromOffset(x, 102),
			size = UDim2.fromOffset(w, 132),
			color = if selected then C.bg3 elseif dest.available then C.bg2 else C.bg,
			strokeColor = if selected then C.amber elseif dest.available then C.line else C.faint,
			sound = if dest.available then "Beep" else "Click",
		}, function()
			if dest.available then
				data.dest = dest.key
				render(term)
			else
				openOverlay(term, "message", { title = dest.number .. " - LOCKED", text = dest.lockedReason or "No route.", tone = "warn" })
			end
		end)
		UI.label(card, dest.number, { Position = UDim2.fromOffset(14, 8), Size = UDim2.fromOffset(w - 28, 40), TextScaled = true, FontFace = UI.MonoBold, TextSize = 32, TextColor3 = if dest.available then C.amber else C.faint })
		UI.label(card, dest.name, { Position = UDim2.fromOffset(14, 48), Size = UDim2.fromOffset(w - 28, 30), TextSize = 22, TextColor3 = if dest.available then C.text else C.faint, TextTruncate = Enum.TextTruncate.AtEnd })
		UI.label(card, if dest.available then ("THREAT: " .. dest.threat) else "LOCKED", { Position = UDim2.fromOffset(14, 84), Size = UDim2.fromOffset(w - 28, 30), TextSize = 20, TextColor3 = if dest.available then C.red else C.faint })
		if selected then
			UI.label(card, "SELECTED", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 108), Size = UDim2.fromOffset(110, 20), TextSize = 16, TextXAlignment = RIGHT, TextColor3 = C.amber })
		end
	end
	UI.label(body, "CREW LIMIT", { Position = UDim2.fromOffset(24, 252), Size = UDim2.fromOffset(300, 28), TextSize = 22, TextColor3 = C.dim })
	UI.button(body, "-", { position = UDim2.fromOffset(24, 284), size = UDim2.fromOffset(72, 64), textSize = 40, enabled = data.max > Config.MinMaxSize }, function()
		data.max = math.max(Config.MinMaxSize, data.max - 1)
		render(term)
	end)
	UI.label(body, tostring(data.max), { Position = UDim2.fromOffset(100, 284), Size = UDim2.fromOffset(90, 64), TextXAlignment = CENTER, FontFace = UI.MonoBold, TextSize = 44 })
	UI.button(body, "+", { position = UDim2.fromOffset(194, 284), size = UDim2.fromOffset(72, 64), textSize = 40, enabled = data.max < Config.MaxMaxSize }, function()
		data.max = math.min(Config.MaxMaxSize, data.max + 1)
		render(term)
	end)
	UI.label(body, "ACCESS", { Position = UDim2.fromOffset(310, 252), Size = UDim2.fromOffset(300, 28), TextSize = 22, TextColor3 = C.dim })
	for i, mode in { "OPEN", "FRIENDS", "CLOSED" } do
		local selected = data.access == mode
		UI.button(body, mode, {
			position = UDim2.fromOffset(310 + (i - 1) * 176, 284),
			size = UDim2.fromOffset(166, 64),
			textSize = 24,
			color = if selected then C.line else C.bg,
			textColor = if selected then C.white else C.dim,
			strokeColor = if selected then C.text else C.line,
		}, function()
			data.access = mode
			render(term)
		end)
	end
	UI.label(body, ACCESS_HELP[data.access], { Position = UDim2.fromOffset(310, 352), Size = UDim2.fromOffset(526, 30), TextSize = 20, TextColor3 = C.dim })
	UI.button(body, if data.freeRoam then "FORM FREE ROAM CREW & DEPLOY" else "FORM EXPEDITION & DEPLOY", { position = UDim2.fromOffset(24, 404), size = UDim2.fromOffset(812, 84), textSize = 32, color = Color3.fromRGB(46, 32, 8), textColor = C.amber, strokeColor = C.amber }, function()
		openOverlay(term, "working", { text = "RESERVING A PRIVATE OBSERVATION ROOM" })
		ctx.send("create", { destination = data.dest, maxSize = data.max, access = data.access })
	end)
	UI.label(body, "Your crew gets its own sealed observation room. You will be its leader.", { Position = UDim2.fromOffset(24, 494), Size = UDim2.fromOffset(812, 30), TextSize = 20, TextColor3 = C.dim, TextXAlignment = CENTER })
end

pages.freeroam = function(term, body, animate)
	term.pageData.freeRoam = true
	term.pageData.dest = Config.FreeRoam.key
	pages.create(term, body, animate)
end

-- Pages: level dossiers ------------------------------------------------

pages.dossier = function(term, body, animate)
	backButton_(term, body)
	pageTitle(body, "LEVEL DOSSIERS")
	local index = term.pageData.index or 1
	for i, dest in Config.Destinations do
		UI.button(body, dest.number, {
			position = UDim2.fromOffset(24, 76 + (i - 1) * 84),
			size = UDim2.fromOffset(220, 72),
			textSize = 26,
			color = if i == index then C.line else C.bg2,
			textColor = if i == index then C.white else (if dest.available then C.text else C.dim),
		}, function()
			term.pageData.index = i
			if term.feed then
				term.feed:destroy()
				term.feed = nil
			end
			render(term, true)
		end)
	end
	local dest = Config.Destinations[index]
	local feedFrame = UI.frame(body, { Position = UDim2.fromOffset(268, 76), Size = UDim2.fromOffset(300, 210), BackgroundColor3 = C.black, ClipsDescendants = true })
	UI.stroke(feedFrame, C.line, 2)
	if term.feed then
		term.feed:destroy()
	end
	term.feed = VHSFeed.new(feedFrame, {
		label = "ARCHIVE",
		location = dest.number,
		scene = dest.scene,
		mode = if dest.scene == "static" then "static" else "feed",
		seed = index * 31,
	})
	UI.label(body, dest.number, { Position = UDim2.fromOffset(588, 76), Size = UDim2.fromOffset(250, 44), FontFace = UI.MonoBold, TextSize = 36, TextColor3 = C.amber })
	UI.label(body, dest.name, { Position = UDim2.fromOffset(588, 120), Size = UDim2.fromOffset(250, 34), TextSize = 26, TextWrapped = true })
	UI.label(body, "THREAT: " .. dest.threat, { Position = UDim2.fromOffset(588, 160), Size = UDim2.fromOffset(250, 30), TextSize = 22, TextColor3 = C.red })
	UI.label(body, if dest.available then "ROUTE: OPEN" else "ROUTE: NONE", { Position = UDim2.fromOffset(588, 192), Size = UDim2.fromOffset(250, 30), TextSize = 22, TextColor3 = if dest.available then C.green else C.dim })
	local text = UI.label(body, dest.description .. (if dest.available then "" else "\n\n" .. (dest.lockedReason or "")), { Position = UDim2.fromOffset(268, 300), Size = UDim2.fromOffset(568, 220), TextSize = 22, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
	if animate then
		UI.type(text, text.Text, 220)
	end
end

-- Pages: incident archive ----------------------------------------------

pages.archive = function(term, body)
	backButton_(term, body)
	pageTitle(body, "INCIDENT ARCHIVE")
	for i, doc in DOCS do
		local col, row = (i - 1) % 2, (i - 1) // 2
		local b = UI.button(body, "", { position = UDim2.fromOffset(24 + col * 412, 78 + row * 140), size = UDim2.fromOffset(400, 126) }, function()
			go(term, "doc", { index = i })
		end)
		UI.label(b, doc.title, { Position = UDim2.fromOffset(18, 16), Size = UDim2.fromOffset(364, 40), FontFace = UI.MonoBold, TextSize = 30 })
		UI.label(b, doc.sub, { Position = UDim2.fromOffset(18, 60), Size = UDim2.fromOffset(364, 30), TextSize = 22, TextColor3 = C.dim })
		UI.label(b, ("FILE %03d"):format(100 + i * 17), { Position = UDim2.fromOffset(18, 90), Size = UDim2.fromOffset(364, 26), TextSize = 18, TextColor3 = C.faint })
	end
end

pages.doc = function(term, body, animate)
	local doc = DOCS[term.pageData.index or 1]
	backButton_(term, body, "archive")
	pageTitle(body, doc.title)
	UI.label(body, doc.sub, { Position = UDim2.fromOffset(24, 66), Size = UDim2.fromOffset(812, 30), TextSize = 22, TextColor3 = C.amber })
	local text = UI.label(body, doc.body, { Position = UDim2.fromOffset(24, 104), Size = UDim2.fromOffset(812, 430), TextSize = 24, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
	if animate then
		UI.type(text, doc.body, 260)
		UI.play("Typing", 0.15, 1.2)
	end
end

Wiki.install({ pages = pages, go = go, render = function(term, animate)
	render(term, animate)
end })

-- Pages: party console (observation room) -----------------------------

pages.party = function(term, body)
	local party = ctx.data.party
	if not party then
		UI.label(body, "LINKING TO PARTY CONTROL ...", { Position = UDim2.fromOffset(24, 200), Size = UDim2.fromOffset(812, 50), TextSize = 30, TextXAlignment = CENTER })
		return
	end
	local me = myMember(party)
	if not me then
		UI.label(body, "YOU ARE NOT ON THIS CREW'S MANIFEST.", { Position = UDim2.fromOffset(24, 200), Size = UDim2.fromOffset(812, 50), FontFace = UI.MonoBold, TextSize = 30, TextXAlignment = CENTER, TextColor3 = C.red })
		return
	end
	local amLeader = party.leaderId == player.UserId
	local waiting = party.status == "WAITING"
	local ready, need = partyCounts(party)

	local crew = UI.frame(body, { Position = UDim2.fromOffset(16, 12), Size = UDim2.fromOffset(484, 406), BackgroundColor3 = C.bg2 })
	UI.stroke(crew, C.line, 2)
	UI.label(crew, ("CREW %d/%d"):format(#party.members, party.max), { Position = UDim2.fromOffset(14, 4), Size = UDim2.fromOffset(240, 38), FontFace = UI.MonoBold, TextSize = 28 })
	UI.label(crew, ("%d/%d READY"):format(ready, need), { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 4), Size = UDim2.fromOffset(200, 38), TextXAlignment = RIGHT, FontFace = UI.MonoBold, TextSize = 24, TextColor3 = if ready == need then C.green else C.amber })
	for i, m in party.members do
		local y = 46 + (i - 1) * 44
		local canManage = amLeader and m.userId ~= player.UserId and waiting
		local row
		if canManage then
			row = UI.button(crew, "", { position = UDim2.fromOffset(8, y), size = UDim2.fromOffset(468, 40), color = C.bg2, strokeColor = C.bg3 }, function()
				openOverlay(term, "member", { userId = m.userId, display = m.display })
			end)
		else
			row = UI.frame(crew, { Position = UDim2.fromOffset(8, y), Size = UDim2.fromOffset(468, 40), BackgroundColor3 = C.bg2 })
		end
		local color = if m.leader then C.gold elseif m.ready then C.green else C.red
		UI.label(row, if m.leader then "*" elseif m.ready then "+" else "-", { Position = UDim2.fromOffset(8, 0), Size = UDim2.fromOffset(26, 40), TextColor3 = color, TextSize = 28, FontFace = UI.MonoBold, TextXAlignment = CENTER })
		UI.label(row, m.display .. (if m.userId == player.UserId then " (YOU)" else ""), { Position = UDim2.fromOffset(40, 0), Size = UDim2.fromOffset(280, 40), TextSize = 24, FontFace = UI.MonoBold, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = if m.userId == player.UserId then C.white else C.text })
		UI.label(row, if m.leader then "LEADER" elseif m.ready then "READY" else "NOT READY", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 0), Size = UDim2.fromOffset(130, 40), TextXAlignment = RIGHT, TextColor3 = color, FontFace = UI.MonoBold, TextSize = 22 })
	end
	for i = #party.members + 1, party.max do
		UI.label(crew, "  . . . open slot", { Position = UDim2.fromOffset(16, 46 + (i - 1) * 44), Size = UDim2.fromOffset(300, 40), TextColor3 = C.faint, TextSize = 20 })
	end
	if amLeader and waiting and #party.members > 1 then
		UI.label(crew, "Select a crew member to manage them.", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 14, 1, -6), Size = UDim2.fromOffset(456, 26), TextSize = 18, TextColor3 = C.dim })
	end

	local right = UI.frame(body, { Position = UDim2.fromOffset(512, 12), Size = UDim2.fromOffset(332, 406), BackgroundColor3 = C.bg2 })
	UI.stroke(right, C.line, 2)
	local dest = destOf(party.dest)
	UI.label(right, "DESTINATION", { Position = UDim2.fromOffset(16, 8), Size = UDim2.fromOffset(180, 28), TextColor3 = C.dim, TextSize = 20 })
	if amLeader then
		UI.button(right, "CHANGE", { position = UDim2.fromOffset(200, 8), size = UDim2.fromOffset(116, 40), textSize = 20, enabled = waiting }, function()
			openOverlay(term, "destination")
		end)
	end
	UI.label(right, dest and dest.number or "?", { Position = UDim2.fromOffset(16, 44), Size = UDim2.fromOffset(300, 42), FontFace = UI.MonoBold, TextSize = 36, TextColor3 = C.amber })
	UI.label(right, dest and dest.name or "", { Position = UDim2.fromOffset(16, 86), Size = UDim2.fromOffset(300, 28), TextSize = 22, TextTruncate = Enum.TextTruncate.AtEnd })
	UI.label(right, "THREAT: " .. (dest and dest.threat or "?"), { Position = UDim2.fromOffset(16, 114), Size = UDim2.fromOffset(300, 26), TextSize = 20, TextColor3 = C.red })
	UI.label(right, "CREW LIMIT", { Position = UDim2.fromOffset(16, 154), Size = UDim2.fromOffset(200, 28), TextColor3 = C.dim, TextSize = 20 })
	if amLeader then
		local low = math.max(Config.MinMaxSize, #party.members)
		UI.button(right, "-", { position = UDim2.fromOffset(16, 184), size = UDim2.fromOffset(70, 58), textSize = 36, enabled = waiting and party.max > low }, function()
			ctx.send("maxSize", { max = party.max - 1 })
		end)
		UI.label(right, tostring(party.max), { Position = UDim2.fromOffset(92, 184), Size = UDim2.fromOffset(80, 58), TextXAlignment = CENTER, FontFace = UI.MonoBold, TextSize = 40 })
		UI.button(right, "+", { position = UDim2.fromOffset(178, 184), size = UDim2.fromOffset(70, 58), textSize = 36, enabled = waiting and party.max < Config.MaxMaxSize }, function()
			ctx.send("maxSize", { max = party.max + 1 })
		end)
	else
		UI.label(right, party.max .. " MEMBERS", { Position = UDim2.fromOffset(16, 184), Size = UDim2.fromOffset(300, 50), FontFace = UI.MonoBold, TextSize = 30 })
	end
	UI.label(right, "ACCESS", { Position = UDim2.fromOffset(16, 254), Size = UDim2.fromOffset(200, 28), TextColor3 = C.dim, TextSize = 20 })
	if amLeader then
		for i, mode in { "OPEN", "FRIENDS", "CLOSED" } do
			local selected = party.access == mode
			UI.button(right, mode, {
				position = UDim2.fromOffset(16 + (i - 1) * 102, 284),
				size = UDim2.fromOffset(96, 52),
				textSize = 18,
				color = if selected then C.line else C.bg,
				textColor = if selected then C.white else C.dim,
				strokeColor = if selected then C.text else C.line,
			}, function()
				ctx.send("access", { access = mode })
			end)
		end
	else
		UI.label(right, party.access, { Position = UDim2.fromOffset(16, 284), Size = UDim2.fromOffset(300, 50), FontFace = UI.MonoBold, TextSize = 30 })
	end
	UI.label(right, ACCESS_HELP[party.access] or "", { Position = UDim2.fromOffset(16, 342), Size = UDim2.fromOffset(300, 56), TextSize = 18, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = C.dim })

	local bar = UI.frame(body, { Position = UDim2.fromOffset(16, 428), Size = UDim2.fromOffset(828, 96), BackgroundTransparency = 1 })
	if party.status == "WAITING" then
		if amLeader then
			local ok = ready == need
			UI.button(bar, if ok then "START TRANSFER" else ("WAITING FOR CREW  " .. ready .. "/" .. need), {
				size = UDim2.fromOffset(536, 92),
				textSize = 32,
				enabled = ok,
				color = Color3.fromRGB(52, 34, 8),
				textColor = C.amber,
				strokeColor = C.amber,
			}, function()
				ctx.send("start")
			end)
		else
			UI.button(bar, if me.ready then "READY  (TAP TO CANCEL)" else "MARK READY", {
				size = UDim2.fromOffset(536, 92),
				textSize = 32,
				color = if me.ready then Color3.fromRGB(14, 58, 30) else C.bg2,
				textColor = if me.ready then C.green else C.text,
				strokeColor = if me.ready then C.green else C.line,
			}, function()
				ctx.send("ready", { value = not me.ready })
			end)
		end
		UI.button(bar, "LEAVE EXPEDITION", { position = UDim2.fromOffset(548, 0), size = UDim2.fromOffset(280, 92), textSize = 24, textColor = C.red, strokeColor = Color3.fromRGB(130, 44, 38) }, function()
			openOverlay(term, "confirmLeave")
		end)
	elseif party.status == "COUNTDOWN" then
		term.live.countdown = UI.label(bar, "", { Size = UDim2.fromOffset(350, 92), FontFace = UI.MonoBold, TextSize = 40, TextColor3 = C.red, TextXAlignment = CENTER })
		term.live.countdownFormat = "TRANSFER IN %d"
		if amLeader then
			UI.button(bar, "ABORT", { position = UDim2.fromOffset(362, 0), size = UDim2.fromOffset(230, 92), textSize = 28, textColor = C.red, strokeColor = C.red }, function()
				ctx.send("cancel")
			end)
		else
			UI.button(bar, "NOT READY", { position = UDim2.fromOffset(362, 0), size = UDim2.fromOffset(230, 92), textSize = 26, textColor = C.red, strokeColor = C.red }, function()
				ctx.send("ready", { value = false })
			end)
		end
		UI.button(bar, "LEAVE", { position = UDim2.fromOffset(604, 0), size = UDim2.fromOffset(224, 92), textSize = 24, textColor = C.red, strokeColor = Color3.fromRGB(130, 44, 38) }, function()
			openOverlay(term, "confirmLeave")
		end)
	else
		UI.label(bar, "TRANSFER IN PROGRESS - STAND CLEAR", { Size = UDim2.fromOffset(828, 92), FontFace = UI.MonoBold, TextSize = 34, TextColor3 = C.amber, TextXAlignment = CENTER })
	end
end

-- Overlays -------------------------------------------------------------

overlays.message = function(term, root, data)
	local panel = overlayPanel(root, data.title or "NOTICE", 330, data.tone)
	UI.label(panel, data.text or "", { Position = UDim2.fromOffset(28, 76), Size = UDim2.fromOffset(664, 150), TextSize = 26, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
	UI.button(panel, "OK", { position = UDim2.fromOffset(250, 244), size = UDim2.fromOffset(220, 66) }, function()
		closeOverlay(term)
	end)
end

overlays.working = function(term, root, data)
	local panel = overlayPanel(root, "PLEASE WAIT", 260)
	local label = UI.label(panel, (data.text or "WORKING") .. " ...", { Position = UDim2.fromOffset(28, 90), Size = UDim2.fromOffset(664, 60), TextSize = 28, TextWrapped = true })
	term.live.working = label
	term.live.workingBase = data.text or "WORKING"
	local bar = UI.frame(panel, { Position = UDim2.fromOffset(28, 180), Size = UDim2.fromOffset(664, 20), BackgroundColor3 = C.bg2 })
	UI.stroke(bar, C.line, 2)
	term.live.workingBar = UI.frame(bar, { Size = UDim2.fromScale(0.1, 1), BackgroundColor3 = C.text })
end

overlays.confirmJoin = function(term, root, data)
	local p = data.party
	local dest = destOf(p.dest)
	local panel = overlayPanel(root, (if p.rejoin then "REJOIN " else "JOIN ") .. "EXPEDITION " .. p.callsign .. "?", 360)
	local lines = {
		"LEADER       " .. p.leader,
		("CREW         %d/%d"):format(p.count, p.max),
		"DESTINATION  " .. (dest and (dest.number .. " - " .. dest.name) or "?"),
	}
	UI.label(panel, table.concat(lines, "\n"), { Position = UDim2.fromOffset(28, 76), Size = UDim2.fromOffset(664, 120), TextSize = 26, TextYAlignment = Enum.TextYAlignment.Top })
	UI.label(panel, "You will be transferred to the crew's observation room.", { Position = UDim2.fromOffset(28, 200), Size = UDim2.fromOffset(664, 30), TextSize = 20, TextColor3 = C.dim })
	UI.button(panel, "CANCEL", { position = UDim2.fromOffset(28, 266), size = UDim2.fromOffset(250, 70) }, function()
		closeOverlay(term)
	end)
	UI.button(panel, "CONFIRM", { position = UDim2.fromOffset(442, 266), size = UDim2.fromOffset(250, 70), textColor = C.green, strokeColor = C.green }, function()
		openOverlay(term, "working", { text = "REQUESTING CLEARANCE FROM " .. p.callsign })
		ctx.send("join", { partyId = p.id })
	end)
end

overlays.confirmLeave = function(term, root)
	local party = ctx.data.party
	local panel = overlayPanel(root, "LEAVE EXPEDITION?", 330, "warn")
	UI.label(panel, "Leave " .. (party and party.callsign or "this expedition") .. " and return to the dispatch hall?" .. (if party and party.leaderId == player.UserId then "\nLeadership passes to the longest-serving member." else ""), { Position = UDim2.fromOffset(28, 76), Size = UDim2.fromOffset(664, 140), TextSize = 26, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
	UI.button(panel, "STAY", { position = UDim2.fromOffset(28, 238), size = UDim2.fromOffset(250, 70) }, function()
		closeOverlay(term)
	end)
	UI.button(panel, "LEAVE", { position = UDim2.fromOffset(442, 238), size = UDim2.fromOffset(250, 70), textColor = C.red, strokeColor = C.red }, function()
		openOverlay(term, "working", { text = "RETURNING TO THE DISPATCH HALL" })
		ctx.send("leave")
	end)
end

overlays.member = function(term, root, data)
	local panel = overlayPanel(root, "CREW MEMBER: " .. data.display, 360)
	UI.button(panel, "MAKE LEADER", { position = UDim2.fromOffset(28, 84), size = UDim2.fromOffset(664, 70), textColor = C.gold, strokeColor = C.gold }, function()
		closeOverlay(term)
		ctx.send("promote", { userId = data.userId })
	end)
	UI.button(panel, "REMOVE FROM EXPEDITION", { position = UDim2.fromOffset(28, 166), size = UDim2.fromOffset(664, 70), textColor = C.red, strokeColor = C.red }, function()
		openOverlay(term, "confirmKick", data)
	end)
	UI.button(panel, "CANCEL", { position = UDim2.fromOffset(28, 268), size = UDim2.fromOffset(664, 66) }, function()
		closeOverlay(term)
	end)
end

overlays.confirmKick = function(term, root, data)
	local panel = overlayPanel(root, "REMOVE " .. data.display .. "?", 330, "error")
	UI.label(panel, "They will be sent back to the dispatch hall and cannot rejoin this expedition.", { Position = UDim2.fromOffset(28, 76), Size = UDim2.fromOffset(664, 120), TextSize = 26, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
	UI.button(panel, "CANCEL", { position = UDim2.fromOffset(28, 238), size = UDim2.fromOffset(250, 70) }, function()
		closeOverlay(term)
	end)
	UI.button(panel, "REMOVE", { position = UDim2.fromOffset(442, 238), size = UDim2.fromOffset(250, 70), textColor = C.red, strokeColor = C.red }, function()
		closeOverlay(term)
		ctx.send("kick", { userId = data.userId })
	end)
end

overlays.destination = function(term, root)
	local party = ctx.data.party
	local panel = overlayPanel(root, "SELECT DESTINATION", 150 + #Config.Destinations * 96)
	for i, dest in Config.Destinations do
		local selected = party and party.dest == dest.key
		local b = UI.button(panel, "", {
			position = UDim2.fromOffset(28, 78 + (i - 1) * 96),
			size = UDim2.fromOffset(664, 86),
			color = if selected then C.bg3 else C.bg2,
			strokeColor = if selected then C.amber elseif dest.available then C.line else C.faint,
		}, function()
			if not dest.available then
				openOverlay(term, "message", { title = dest.number .. " - LOCKED", text = dest.lockedReason or "No route.", tone = "warn" })
				return
			end
			closeOverlay(term)
			ctx.send("destination", { key = dest.key })
		end)
		UI.label(b, dest.number .. "  " .. dest.name, { Position = UDim2.fromOffset(16, 6), Size = UDim2.fromOffset(630, 40), FontFace = UI.MonoBold, TextSize = 28, TextColor3 = if dest.available then C.amber else C.faint })
		UI.label(b, if dest.available then ("THREAT: " .. dest.threat .. (if selected then "   (CURRENT)" else "")) else ("LOCKED - " .. (dest.lockedReason or "")), { Position = UDim2.fromOffset(16, 46), Size = UDim2.fromOffset(630, 30), TextSize = 18, TextColor3 = if dest.available then C.dim else C.faint, TextTruncate = Enum.TextTruncate.AtEnd })
	end
	UI.button(panel, "CANCEL", { position = UDim2.fromOffset(235, 82 + #Config.Destinations * 96), size = UDim2.fromOffset(250, 56) }, function()
		closeOverlay(term)
	end)
end

----------------------------------------------------------------------
-- Opening and closing
----------------------------------------------------------------------

function Terminals.isOpen()
	return active ~= nil
end

function Terminals.open(term)
	if active or (ctx.blocked and ctx.blocked()) then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	active = term
	term.overlay = nil
	term.pageData = {}
	if camera.FieldOfView ~= TERMINAL_FOV and camera.CameraType ~= Enum.CameraType.Scriptable then
		normalFov = camera.FieldOfView
	end
	saved = { cframe = camera.CFrame, fov = normalFov }
	if controls then
		controls:Disable()
	end
	humanoid:Move(Vector3.zero)
	if term.prompt then
		term.prompt.Enabled = false
	end
	if term.floatLabel then
		term.floatLabel.Enabled = false
	end
	if ctx.onTerminal then
		ctx.onTerminal(true)
	end
	camera.CameraType = Enum.CameraType.Scriptable
	UI.tween(camera, 0.75, { CFrame = viewFor(term.screen), FieldOfView = TERMINAL_FOV }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	hud.Enabled = true
	local smallScreen = camera.ViewportSize.Y < 520
	backButton.Size = if smallScreen then UDim2.fromOffset(112, 40) else UDim2.fromOffset(150, 52)
	backButton.Position = if smallScreen then UDim2.new(0, 8, 1, -8) else UDim2.new(0, 16, 1, -16)
	backButton.TextSize = if smallScreen then 15 else 22
	UI.play("Click", 0.35, 0.9)
	term.page = "boot"
	Wiki.reset(term)
	render(term, true)
	if term.kind == "lobby" then
		ctx.send("listings")
	elseif term.kind == "party" then
		ctx.send("state")
	end
	task.delay(if term.kind == "lobby" then 1.6 else 0.9, function()
		if active == term and term.page == "boot" then
			go(term, if term.kind == "party" then "party" elseif term.kind == "archive" then "wiki" else "menu")
		end
	end)
	ContextActionService:BindActionAtPriority("LobbyTerminalBack", function(_, state)
		if UserInputService:GetFocusedTextBox() then
			return Enum.ContextActionResult.Pass -- typing in the archive search
		end
		if state == Enum.UserInputState.Begin then
			Terminals.back()
		end
		return Enum.ContextActionResult.Sink
	end, false, 3000, Enum.KeyCode.Backspace, Enum.KeyCode.ButtonB)
	ContextActionService:BindActionAtPriority("LobbyTerminalWalk", function(_, state)
		if UserInputService:GetFocusedTextBox() then
			return Enum.ContextActionResult.Pass
		end
		if state == Enum.UserInputState.Begin and not (term.overlay and term.overlay.kind == "working") then
			Terminals.close()
		end
		return Enum.ContextActionResult.Pass
	end, false, 3000, Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D, Enum.KeyCode.Up, Enum.KeyCode.Down, Enum.KeyCode.Space)
end

function Terminals.back()
	local term = active
	if not term then
		return
	end
	if term.overlay then
		if term.overlay.kind ~= "working" then
			closeOverlay(term)
		end
	elseif term.page == "doc" then
		go(term, "archive")
	elseif term.page == "wikiEntry" then
		Wiki.back(term)
	elseif term.page == "wiki" and term.kind == "archive" then
		Terminals.close()
	elseif term.page ~= "menu" and term.page ~= "party" and term.page ~= "boot" then
		go(term, if term.kind == "party" then "party" else "menu")
	else
		Terminals.close()
	end
end

function Terminals.close(instant)
	local term = active
	if not term then
		return
	end
	active = nil
	term.overlay = nil
	term.page = "idle"
	if term.feed then
		term.feed:destroy()
		term.feed = nil
	end
	render(term)
	ContextActionService:UnbindAction("LobbyTerminalBack")
	ContextActionService:UnbindAction("LobbyTerminalWalk")
	hud.Enabled = false
	local back = saved
	saved = nil
	local function finish()
		camera.CameraType = Enum.CameraType.Custom
		if back then
			camera.FieldOfView = back.fov
		end
		setCharacterHidden(false)
		if controls then
			controls:Enable()
		end
		if term.prompt then
			term.prompt.Enabled = true
		end
		if term.floatLabel then
			term.floatLabel.Enabled = true
		end
		if ctx.onTerminal then
			ctx.onTerminal(false)
		end
	end
	if instant or not back then
		finish()
		return
	end
	UI.play("Click", 0.25, 0.75)
	local tween = UI.tween(camera, 0.55, { CFrame = back.cframe, FieldOfView = back.fov }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	tween.Completed:Once(finish)
end

-- New data from the server: redraw idle screens, and the open page if it shows that data.
function Terminals.refresh(what)
	for _, term in terms do
		if term ~= active then
			render(term)
		elseif what == "party" and term.kind == "party" and term.page ~= "boot" then
			-- keep overlays the server hasn't answered yet; drop ones that no longer make sense
			if term.overlay and (term.overlay.kind == "member" or term.overlay.kind == "confirmKick") then
				local party = ctx.data.party
				local still = false
				for _, m in (party and party.members or {}) do
					if m.userId == term.overlay.data.userId then
						still = true
					end
				end
				if not still or not party or party.status ~= "WAITING" or party.leaderId ~= player.UserId then
					term.overlay = nil
				end
			end
			render(term)
		elseif what == "listings" and term.kind == "lobby" and (term.page == "browser" or term.page == "menu") then
			render(term)
		end
	end
end

-- A reply to a request (create / join / leave / leader actions).
function Terminals.result(data)
	local term = active
	if not term then
		return false
	end
	if term.overlay and term.overlay.kind == "working" then
		term.overlay = nil
	end
	if data.message then
		openOverlay(term, "message", { title = if data.ok then "NOTICE" else "REQUEST DENIED", text = data.message, tone = if data.ok then "info" else "error" })
	else
		render(term)
	end
	return true
end

-- Transfer progress from the server.
function Terminals.transfer(data)
	local term = active
	if not term then
		return
	end
	if data.stage == "failed" then
		if term.overlay and term.overlay.kind == "working" then
			term.overlay = nil
			render(term)
		end
	else
		openOverlay(term, "working", { text = data.text or "PLEASE WAIT" })
	end
end

----------------------------------------------------------------------
-- Setup
----------------------------------------------------------------------

local function hook(screen)
	for _, term in terms do
		if term.screen == screen then
			return
		end
	end
	local kind = screen:GetAttribute("Kind")
	if (ctx.mode == "Room") ~= (kind == "party") then
		return
	end
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Terminal_" .. screen:GetFullName()
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = CANVAS
	gui.LightInfluence = 0
	gui.Brightness = 1.15
	gui.MaxDistance = 90
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Active = true
	gui.Adornee = screen
	gui.Parent = player:WaitForChild("PlayerGui")
	local root = UI.frame(gui, { Name = "Root", Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.bg, ClipsDescendants = true })
	local content = UI.frame(root, { Name = "Content", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 })
	UI.crt(root, 54, 60)
	local term = {
		screen = screen,
		id = screen:GetAttribute("TerminalId") or (#terms + 1),
		kind = kind,
		gui = gui,
		root = root,
		content = content,
		page = "idle",
		pageData = {},
		live = {},
		prompt = screen:FindFirstChildWhichIsA("ProximityPrompt"),
	}
	if term.prompt then
		term.prompt.Triggered:Connect(function()
			Terminals.open(term)
		end)
	end
	table.insert(terms, term)
	render(term)
	local label = Instance.new("BillboardGui")
	label.Name = "TerminalLabel"
	label.Size = UDim2.fromOffset(200, 26)
	label.StudsOffsetWorldSpace = Vector3.new(0, 1.9, 0)
	label.MaxDistance = 15
	label.LightInfluence = 0
	label.ResetOnSpawn = false
	label.Adornee = screen
	label.Parent = gui.Parent
	local text = UI.label(label, if kind == "party" then "PARTY CONSOLE" elseif kind == "archive" then "FACILITY ARCHIVE" else ("DISPATCH TERMINAL %02d"):format(term.id), {
		Size = UDim2.fromScale(1, 1),
		FontFace = UI.MonoBold,
		TextSize = 15,
		TextColor3 = C.text,
		TextStrokeTransparency = 0.45,
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	term.floatLabel = label
	local _ = text
end

function Terminals.init(context)
	ctx = context
	task.spawn(function()
		local ok, module = pcall(function()
			return require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule"))
		end)
		if ok then
			controls = module:GetControls()
		end
	end)

	hud = Instance.new("ScreenGui")
	hud.Name = "TerminalControls"
	hud.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	hud.ResetOnSpawn = false
	hud.DisplayOrder = 20
	hud.Enabled = false
	hud.Parent = player:WaitForChild("PlayerGui")
	modal = Instance.new("TextButton")
	modal.Name = "FreeMouse"
	modal.Modal = true
	modal.BackgroundTransparency = 1
	modal.Text = ""
	modal.Size = UDim2.fromOffset(1, 1)
	modal.Parent = hud
	backButton = Instance.new("TextButton")
	backButton.Name = "Back"
	backButton.AnchorPoint = Vector2.new(0, 1)
	backButton.Position = UDim2.new(0, 16, 1, -16)
	backButton.Size = UDim2.fromOffset(150, 52)
	backButton.BackgroundColor3 = C.bg
	backButton.BackgroundTransparency = 0.1
	backButton.TextColor3 = C.amber
	backButton.FontFace = UI.MonoBold
	backButton.TextSize = 22
	backButton.Text = "< STEP AWAY"
	backButton.AutoButtonColor = true
	backButton.Parent = hud
	UI.stroke(backButton, C.amber, 2)
	UI.corner(backButton, 4)
	backButton.Activated:Connect(function()
		UI.play("Beep", 0.25, 1)
		Terminals.close()
	end)

	for _, screen in CollectionService:GetTagged("LobbyTerminal") do
		task.spawn(hook, screen)
	end
	CollectionService:GetInstanceAddedSignal("LobbyTerminal"):Connect(hook)

	-- live text: clocks, cursors, countdowns, sync age, working animation, dossier feed
	local lastTick, blink = 0, false
	RunService.RenderStepped:Connect(function(dt)
		if active then
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
			UserInputService.MouseIconEnabled = true
			setCharacterHidden(true)
			if active.feed then
				active.feed:update(os.clock(), dt)
			end
			local character = player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if not humanoid or humanoid.Health <= 0 then
				Terminals.close(true)
				return
			end
		end
		local t = os.clock()
		if t - lastTick < 0.1 then
			return
		end
		lastTick = t
		blink = (t % 1) < 0.55
		local party = ctx.data.party
		local left = if party and party.countdownEnds then math.max(0, math.ceil(party.countdownEnds - workspace:GetServerTimeNow())) else 0
		local listings = ctx.data.listings
		for _, term in terms do
			local live = term.live
			if live.clock then
				live.clock.Text = UI.clock()
			end
			if live.cursor and live.cursorBase then
				live.cursor.Text = live.cursorBase .. (if blink then "_" else " ")
			end
			if live.countdown then
				live.countdown.Text = string.format(live.countdownFormat or "%d", left)
			end
			if live.sync then
				live.sync.Text = if listings and listings.receivedAt then ("SYNC " .. UI.ago(t - listings.receivedAt) .. " AGO") else "SYNCING"
			end
			if live.net then
				live.net.Text = if listings and listings.ok == false then "NET: OFFLINE" else ("NET: OK  " .. (if blink then "*" else " "))
			end
			if live.working then
				local dots = string.rep(".", math.floor(t * 3) % 4)
				live.working.Text = live.workingBase .. " " .. dots
				if live.workingBar then
					live.workingBar.Position = UDim2.fromScale((t * 0.6) % 1 * 0.9, 0)
				end
			end
		end
	end)

	camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
		if active and camera.CameraType == Enum.CameraType.Scriptable then
			camera.CFrame = viewFor(active.screen)
		end
	end)
	player.CharacterRemoving:Connect(function()
		Terminals.close(true)
	end)
end

return Terminals
