-- LobbyServer: the Site-0 dispatch lobby and the private party waiting rooms.
--
-- This place runs in one of two modes:
--   Lobby (public servers)   The dispatch hall. Players browse expeditions (parties) and form new
--                            ones at the dispatch terminals.
--   Room  (reserved servers) One private observation room per party. Every party gets its own
--                            reserved server of this same place, so parties are separated by Roblox
--                            itself (different servers), never by hiding groups from each other.
--
-- Cross-server discovery (MemoryStore):
--   Site0Parties_v1       partyId -> listing. Written by the lobby that forms the party, then kept
--                         fresh by the party's room every few seconds; it expires by itself if the
--                         room dies. Holds the reserved-server access code, which never leaves the
--                         servers (clients only ever see party ids).
--   Site0PartyServers_v1  privateServerId -> party record, so a room knows who formed it and how.
-- Departures are announced to every lobby over MessagingService ("Site0Dispatch_v1").
--
-- The room server is the authority for its party: leader, members, ready states, destination,
-- settings, countdown and launch. Every request from a client is validated here.
--
-- Studio testing: set workspace attribute LobbyDebugMode = "WaitingRoom" before Play to run the
-- room mode locally. Studio can't host reserved servers (it hands back no private server id), so
-- the hall <-> room teleports are simulated in Studio. The launch teleport from a room to Level 0
-- is real in Studio when workspace attribute LobbyDebugTeleport = true (set it during a playtest).
-- ServerStorage.LobbyDebug (Studio only) can add test members to check multiplayer rules.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local MessagingService = game:GetService("MessagingService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local CollectionService = game:GetService("CollectionService")

local LobbyFolder = ReplicatedStorage:WaitForChild("Lobby")
local Config = require(LobbyFolder:WaitForChild("Config"))
local Remotes = LobbyFolder:WaitForChild("Remotes")
local ActionRemote = Remotes:WaitForChild("Action")
local UpdateRemote = Remotes:WaitForChild("Update")

local IS_STUDIO = RunService:IsStudio()
local RESERVED = game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0
local DEBUG_ROOM = IS_STUDIO and workspace:GetAttribute("LobbyDebugMode") == "WaitingRoom"
local MODE = if RESERVED or DEBUG_ROOM then "Room" else "Lobby"
workspace:SetAttribute("LobbyMode", MODE)

local ACCESS = { OPEN = true, FRIENDS = true, CLOSED = true }
local TOPIC = "Site0Dispatch_v1"

-- Keep only the area this server uses (the other one is never sent to clients).
do
	local drop = workspace:FindFirstChild(if MODE == "Room" then "Site0Lobby" else "ObservationRoom")
	if drop then
		drop:Destroy()
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			task.defer(player.LoadCharacter, player)
		end
	end
end

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------

local function now()
	return os.time()
end

local function send(player, kind, data)
	if player and player.Parent == Players then
		UpdateRemote:FireClient(player, kind, data)
	end
end

local function broadcast(kind, data)
	UpdateRemote:FireAllClients(kind, data)
end

local function notice(player, text, tone)
	send(player, "notice", { text = text, tone = tone or "info" })
end

local function reply(player, action, ok, message)
	send(player, "result", { action = action, ok = ok, message = message })
end

local function int(n, lo, hi)
	if type(n) ~= "number" or n ~= n or n % 1 ~= 0 or n < lo or n > hi then
		return nil
	end
	return n
end

local function str(s, maxLength)
	if type(s) ~= "string" or #s == 0 or #s > maxLength then
		return nil
	end
	return s
end

-- Token bucket: ~4 requests a second, bursts of 10.
local buckets = {}
local function allow(player)
	local t = os.clock()
	local b = buckets[player]
	if not b then
		b = { tokens = 10, at = t }
		buckets[player] = b
	end
	b.tokens = math.min(10, b.tokens + (t - b.at) * 4)
	b.at = t
	if b.tokens < 1 then
		return false
	end
	b.tokens -= 1
	return true
end

local listingMap, serverMap, expeditionMap
do
	local ok, err = pcall(function()
		listingMap = MemoryStoreService:GetSortedMap("Site0Parties_v1")
		serverMap = MemoryStoreService:GetSortedMap("Site0PartyServers_v1")
		expeditionMap = MemoryStoreService:GetHashMap(Config.ExpeditionMap)
	end)
	if not ok then
		warn("[LobbyServer] MemoryStore unavailable: " .. tostring(err))
	end
end

local function attempt(tries, fn, ...)
	local lastError
	for i = 1, tries do
		local ok, a, b = pcall(fn, ...)
		if ok then
			return true, a, b
		end
		lastError = a
		if i < tries then
			task.wait(0.4 * i)
		end
	end
	warn("[LobbyServer] " .. tostring(lastError))
	return false, lastError
end

-- Studio can't host reserved servers, so teleports are simulated there unless a test turns them on.
local function simulateTeleports()
	return IS_STUDIO and workspace:GetAttribute("LobbyDebugTeleport") ~= true
end

----------------------------------------------------------------------
-- Teleports with retries
----------------------------------------------------------------------

local pendingTeleports = {}

-- onFail(player, message) runs for every player whose teleport finally fails, either right away
-- or later through TeleportInitFailed (after up to 3 tries with the same options, so a retried
-- player still lands in the same reserved server as the rest of the group).
local function teleport(list, placeId, accessCode, data, onFail)
	local options = Instance.new("TeleportOptions")
	if accessCode then
		options.ReservedServerAccessCode = accessCode
	end
	if data then
		options:SetTeleportData(data)
	end
	for _, player in list do
		pendingTeleports[player] = { placeId = placeId, options = options, tries = 1, onFail = onFail }
	end
	local ok, err = attempt(2, TeleportService.TeleportAsync, TeleportService, placeId, list, options)
	if not ok then
		for _, player in list do
			pendingTeleports[player] = nil
			if onFail then
				task.spawn(onFail, player, tostring(err))
			end
		end
	end
	return ok, err
end

local RETRYABLE = {
	[Enum.TeleportResult.Failure] = true,
	[Enum.TeleportResult.Flooded] = true,
	[Enum.TeleportResult.GameFull] = true,
}

TeleportService.TeleportInitFailed:Connect(function(player, teleportResult, message)
	local job = pendingTeleports[player]
	if not job or teleportResult == Enum.TeleportResult.IsTeleporting then
		return
	end
	if RETRYABLE[teleportResult] and job.tries < 3 then
		job.tries += 1
		task.wait(1.5 * job.tries)
		if player.Parent ~= Players or pendingTeleports[player] ~= job then
			return
		end
		local ok, err = pcall(TeleportService.TeleportAsync, TeleportService, job.placeId, { player }, job.options)
		if ok then
			return
		end
		message = tostring(err)
	end
	pendingTeleports[player] = nil
	if job.onFail then
		job.onFail(player, message)
	end
end)

Players.PlayerRemoving:Connect(function(player)
	pendingTeleports[player] = nil
	buckets[player] = nil
end)

local handlers = {}

ActionRemote.OnServerEvent:Connect(function(player, action, payload)
	if type(action) ~= "string" or #action > 24 then
		return
	end
	if payload ~= nil and type(payload) ~= "table" then
		return
	end
	if not allow(player) then
		return
	end
	local handler = handlers[action]
	if handler then
		handler(player, payload or {})
	end
end)

local debugHook = nil
if IS_STUDIO then
	debugHook = Instance.new("BindableFunction")
	debugHook.Name = "LobbyDebug"
	debugHook.Parent = ServerStorage
end

----------------------------------------------------------------------
-- LOBBY MODE: browse, form and join expeditions
----------------------------------------------------------------------

if MODE == "Lobby" then
	local cache = {}
	local cacheOk = listingMap ~= nil
	local busy = {}
	local lastCreate = {}
	local friendCache = {}
	local lastDeparture = nil
	local rng = Random.new()

	local CALLSIGNS = {
		"KESTREL", "LANTERN", "MORROW", "VESPER", "HALCYON", "TALLOW", "CINDER", "OSPREY", "WREN",
		"LYNX", "ORCHID", "COBALT", "DRIFT", "EMBER", "FATHOM", "HOLLOW", "IVORY", "JUNIPER",
		"MERIDIAN", "NOMAD", "PILGRIM", "QUARRY", "RAVEN", "SABLE", "THISTLE", "UMBRA", "VIGIL",
		"WARDEN", "YARROW", "ZENITH", "BRAMBLE", "CAIRN", "DUSK", "GANNET", "HERON", "MAGPIE",
	}

	local function parse(key, v)
		if type(v) ~= "table" or type(v.code) ~= "string" then
			return nil
		end
		local dest = Config.destination(v.dest)
		if not dest or type(v.updated) ~= "number" or now() - v.updated > Config.ListingTTL + 5 then
			return nil
		end
		local names = {}
		if type(v.names) == "table" then
			for i, name in v.names do
				if type(name) == "string" and i <= Config.MaxMaxSize then
					table.insert(names, string.sub(name, 1, 32))
				end
			end
		end
		return {
			id = key,
			callsign = string.sub(tostring(v.callsign or "UNKNOWN"), 1, 24),
			leader = string.sub(tostring(v.leader or "?"), 1, 32),
			leaderId = tonumber(v.leaderId) or 0,
			count = tonumber(v.count) or 0,
			max = tonumber(v.max) or Config.DefaultMaxSize,
			dest = dest.key,
			access = if ACCESS[v.access] then v.access else "OPEN",
			status = if type(v.status) == "string" then v.status else "WAITING",
			names = names,
			code = v.code,
			created = tonumber(v.created) or now(),
			kicked = if type(v.kicked) == "table" then v.kicked else {},
			rejoin = if type(v.rejoin) == "table" then v.rejoin else {},
		}
	end

	local function isFriend(player, userId)
		if userId <= 0 or userId == player.UserId then
			return userId == player.UserId
		end
		friendCache[player] = friendCache[player] or {}
		local entry = friendCache[player][userId]
		if entry and os.clock() - entry.at < 90 then
			return entry.value
		end
		local ok, value = pcall(player.IsFriendsWith, player, userId)
		value = ok and value == true
		friendCache[player][userId] = { value = value, at = os.clock() }
		return value
	end

	-- Why this player can't join that party (nil when they can).
	local function joinBlock(player, l)
		local uid = player.UserId
		if table.find(l.kicked, uid) then
			return "REMOVED", "You were removed from that expedition by its leader."
		end
		if l.status == "COUNTDOWN" or l.status == "LAUNCHING" then
			return "DEPARTING", "That expedition is already departing."
		end
		if l.status == "CLOSED" then
			return "DISBANDED", "That expedition has been disbanded."
		end
		if l.count >= l.max then
			return "FULL", "That expedition is full."
		end
		local dest = Config.destination(l.dest)
		if not dest or not dest.available then
			return "UNAVAILABLE", "That expedition's destination is not available."
		end
		if table.find(l.rejoin, uid) then
			return nil
		end
		if l.access == "CLOSED" then
			return "CLOSED", "That expedition is closed to new members."
		end
		if l.access == "FRIENDS" and not isFriend(player, l.leaderId) then
			return "FRIENDS ONLY", "Only friends of the leader can join that expedition."
		end
		return nil
	end

	local function publicList(player)
		local list = {}
		for _, l in cache do
			local block = joinBlock(player, l)
			table.insert(list, {
				id = l.id,
				callsign = l.callsign,
				leader = l.leader,
				count = l.count,
				max = l.max,
				dest = l.dest,
				access = l.access,
				status = l.status,
				names = l.names,
				created = l.created,
				block = block,
				rejoin = block == nil and table.find(l.rejoin, player.UserId) ~= nil,
			})
		end
		return list
	end

	-- The expedition this player dropped out of, if its route is still open (read once per visit).
	-- Studio: workspace attribute LobbyDebugExpedition = "CALLSIGN" fakes one to test the banner.
	local expeditionCache = setmetatable({}, { __mode = "k" })
	local ExpeditionArrival = require(script.Parent:WaitForChild("ExpeditionArrival"))
	local function expeditionOf(player)
		local rec = expeditionCache[player]
		if rec == nil then
			local fake = IS_STUDIO and workspace:GetAttribute("LobbyDebugExpedition")
			if type(fake) == "string" then
				rec = { placeId = Config.FreeRoam.placeId, code = "studio", callsign = fake, dest = Config.FreeRoam.key, seed = 1847 }
			elseif expeditionMap then
				local ok, v = pcall(function()
					local join = if IS_STUDIO then nil else player:GetJoinData()
					return ExpeditionArrival.read(expeditionMap, tostring(player.UserId), join, game.GameId, Config.FreeRoam.placeId)
				end)
				if not ok then
					return nil -- try again on the next push
				end
				local valid = type(v) == "table" and type(v.code) == "string" and type(v.placeId) == "number" and type(v.callsign) == "string"
				rec = if valid then v else false
			else
				rec = false
			end
			expeditionCache[player] = rec
		end
		return rec or nil
	end

	local function pushListings(player)
		task.spawn(function()
			local exp = expeditionOf(player)
			local dest = exp and Config.destination(exp.dest)
			send(player, "listings", {
				expedition = if exp then { callsign = exp.callsign, dest = if dest then dest.number else "?" } else nil,
				parties = publicList(player),
				ok = cacheOk,
				personnel = #Players:GetPlayers(),
				departure = lastDeparture,
				at = now(),
			})
		end)
	end

	local function fetch()
		if not listingMap then
			cacheOk = false
			return
		end
		local ok, items = pcall(listingMap.GetRangeAsync, listingMap, Enum.SortDirection.Ascending, 200)
		if not ok then
			cacheOk = false
			warn("[LobbyServer] listing read failed: " .. tostring(items))
			return
		end
		cacheOk = true
		local list = {}
		for _, item in items do
			local l = parse(item.key, item.value)
			if l then
				table.insert(list, l)
			end
		end
		table.sort(list, function(a, b)
			local openA = (a.status == "WAITING" or a.status == "FORMING") and a.count < a.max
			local openB = (b.status == "WAITING" or b.status == "FORMING") and b.count < b.max
			if openA ~= openB then
				return openA
			end
			return a.created > b.created
		end)
		cache = list
	end

	local function makeCallsign()
		for _ = 1, 25 do
			local candidate = CALLSIGNS[rng:NextInteger(1, #CALLSIGNS)] .. "-" .. string.format("%02d", rng:NextInteger(1, 99))
			local taken = false
			for _, l in cache do
				if l.callsign == candidate then
					taken = true
					break
				end
			end
			if not taken then
				return candidate
			end
		end
		return "SITE-" .. rng:NextInteger(100, 999)
	end

	handlers.listings = function(player)
		pushListings(player)
	end

	handlers.rejoinExpedition = function(player)
		local rec = expeditionOf(player)
		if not rec then
			return reply(player, "rejoinExpedition", false, "That expedition's route has closed.")
		end
		if simulateTeleports() then
			return reply(player, "rejoinExpedition", false, "STUDIO TEST: the transfer back to expedition " .. rec.callsign .. " was skipped.")
		end
		local data = { fromLobby = true, rejoin = true, partyId = rec.partyId, callsign = rec.callsign, seed = rec.seed }
		teleport({ player }, rec.placeId, rec.code, data, function(p, message)
			reply(p, "rejoinExpedition", false, "The route to " .. rec.callsign .. " failed (" .. tostring(message) .. ").")
		end)
	end

	handlers.create = function(player, payload)
		if busy[player] then
			return reply(player, "create", false, "A request is already in progress.")
		end
		local last = lastCreate[player]
		if last and os.clock() - last < Config.CreateCooldown then
			local wait = math.ceil(Config.CreateCooldown - (os.clock() - last))
			return reply(player, "create", false, "Dispatch is processing. Try again in " .. wait .. " s.")
		end
		local dest = Config.destination(str(payload.destination, 32) or "")
		local maxSize = int(payload.maxSize, Config.MinMaxSize, Config.MaxMaxSize)
		local access = if type(payload.access) == "string" and ACCESS[payload.access] then payload.access else nil
		if not dest then
			return reply(player, "create", false, "Unknown destination.")
		end
		if not dest.available then
			return reply(player, "create", false, dest.lockedReason or "That destination is locked.")
		end
		if not maxSize or not access then
			return reply(player, "create", false, "Invalid expedition settings.")
		end
		if not listingMap or not serverMap then
			return reply(player, "create", false, "Dispatch network offline. Try again shortly.")
		end

		busy[player] = true
		lastCreate[player] = os.clock()
		send(player, "transfer", { stage = "reserving", text = "RESERVING A PRIVATE OBSERVATION ROOM" })

		local okReserve, code, privateId = pcall(TeleportService.ReserveServer, TeleportService, game.PlaceId)
		if okReserve and IS_STUDIO and type(code) == "string" and (type(privateId) ~= "string" or privateId == "") then
			-- Studio hands back an access code without a private server id
			privateId = "studio-" .. HttpService:GenerateGUID(false)
		end
		if not okReserve or type(code) ~= "string" or type(privateId) ~= "string" or privateId == "" then
			if IS_STUDIO then
				-- Studio may not be allowed to reserve servers; carry on so the rest can be tested.
				warn("[LobbyServer] ReserveServer failed in Studio (" .. tostring(code) .. "); using a test room")
				code, privateId = "studio-test", "studio-" .. HttpService:GenerateGUID(false)
			else
				busy[player] = nil
				send(player, "transfer", { stage = "failed" })
				return reply(player, "create", false, "Could not reserve an observation room. Try again.")
			end
		end

		local partyId = string.lower(string.sub(string.gsub(HttpService:GenerateGUID(false), "-", ""), 1, 12))
		local callsign = makeCallsign()
		local created = now()
		local record = {
			id = partyId,
			callsign = callsign,
			leaderId = player.UserId,
			leader = player.DisplayName,
			dest = dest.key,
			max = maxSize,
			access = access,
			code = code,
			created = created,
		}
		if not attempt(3, serverMap.SetAsync, serverMap, privateId, record, 6 * 3600) then
			busy[player] = nil
			send(player, "transfer", { stage = "failed" })
			return reply(player, "create", false, "Dispatch network error. Try again.")
		end
		attempt(2, listingMap.SetAsync, listingMap, partyId, {
			callsign = callsign,
			leader = player.DisplayName,
			leaderId = player.UserId,
			count = 1,
			max = maxSize,
			dest = dest.key,
			access = access,
			status = "FORMING",
			names = { player.DisplayName },
			code = code,
			created = created,
			updated = now(),
			kicked = {},
			rejoin = {},
		}, Config.ListingTTL)

		local function failed(p, message)
			busy[p] = nil
			task.spawn(function()
				pcall(listingMap.RemoveAsync, listingMap, partyId)
				pcall(serverMap.RemoveAsync, serverMap, privateId)
			end)
			send(p, "transfer", { stage = "failed" })
			reply(p, "create", false, "Transfer failed: " .. tostring(message))
		end

		if simulateTeleports() then
			busy[player] = nil
			task.spawn(pcall, serverMap.RemoveAsync, serverMap, privateId)
			send(player, "transfer", { stage = "failed" })
			reply(player, "create", true, "STUDIO TEST: room reserved for " .. callsign .. ". Teleport skipped - Studio can't host reserved rooms (test rooms with LobbyDebugMode).")
			fetch()
			pushListings(player)
			return
		end
		send(player, "transfer", { stage = "transferring", text = "TRANSFERRING TO OBSERVATION ROOM", callsign = callsign })
		task.wait(0.6)
		if player.Parent ~= Players then
			busy[player] = nil
			return
		end
		teleport({ player }, game.PlaceId, code, { kind = "party", partyId = partyId, intent = "create" }, failed)
	end

	handlers.join = function(player, payload)
		if busy[player] then
			return reply(player, "join", false, "A request is already in progress.")
		end
		local partyId = str(payload.partyId, 40)
		if not partyId then
			return reply(player, "join", false, "Unknown expedition.")
		end
		if not listingMap then
			return reply(player, "join", false, "Dispatch network offline.")
		end
		busy[player] = true
		send(player, "transfer", { stage = "checking", text = "REQUESTING CLEARANCE" })
		local ok, value = attempt(2, listingMap.GetAsync, listingMap, partyId)
		local l = ok and parse(partyId, value)
		if not l then
			busy[player] = nil
			send(player, "transfer", { stage = "failed" })
			return reply(player, "join", false, if ok then "That expedition no longer exists." else "Dispatch network error. Try again.")
		end
		local block, message = joinBlock(player, l)
		if block then
			busy[player] = nil
			send(player, "transfer", { stage = "failed" })
			return reply(player, "join", false, message)
		end
		if simulateTeleports() then
			busy[player] = nil
			send(player, "transfer", { stage = "failed" })
			return reply(player, "join", true, "STUDIO TEST: clearance granted for " .. l.callsign .. ". Teleport skipped.")
		end
		send(player, "transfer", { stage = "transferring", text = "TRANSFERRING TO " .. l.callsign, callsign = l.callsign })
		task.wait(0.6)
		if player.Parent ~= Players then
			busy[player] = nil
			return
		end
		teleport({ player }, game.PlaceId, l.code, { kind = "party", partyId = l.id, intent = "join" }, function(p, msg)
			busy[p] = nil
			send(p, "transfer", { stage = "failed" })
			reply(p, "join", false, "Transfer failed: " .. tostring(msg))
		end)
	end

	Players.PlayerAdded:Connect(function(player)
		task.delay(2, pushListings, player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		busy[player] = nil
		lastCreate[player] = nil
		friendCache[player] = nil
	end)

	task.spawn(function()
		while true do
			fetch()
			for _, player in Players:GetPlayers() do
				pushListings(player)
			end
			task.wait(4)
		end
	end)

	-- departures from every room, announced over the PA in every lobby
	task.spawn(function()
		local ok, err = pcall(MessagingService.SubscribeAsync, MessagingService, TOPIC, function(message)
			local data = message.Data
			if type(data) ~= "table" or data.t ~= "departed" then
				return
			end
			local dest = Config.destination(data.dest)
			if not dest then
				return
			end
			local callsign = string.sub(tostring(data.callsign), 1, 24)
			local count = math.clamp(tonumber(data.count) or 1, 1, Config.MaxMaxSize)
			lastDeparture = { callsign = callsign, dest = dest.number, at = now() }
			broadcast("pa", {
				text = ("Expedition %s has entered %s. %d %s transferred. Good luck."):format(callsign, dest.number, count, if count == 1 then "researcher" else "researchers"),
				tone = "departure",
			})
		end)
		if not ok then
			warn("[LobbyServer] dispatch channel unavailable: " .. tostring(err))
		end
	end)

	-- facility announcements (everyone in the hall hears the same ones)
	local LINES = {
		"Attention all personnel. Expedition crews must remain together at all times beyond the transfer doors.",
		"Reminder: almond water is available at every cooler. Hydrate before transfer.",
		"Maintenance notice. The hum in the dispatch hall is within acceptable limits. Do not report the hum.",
		"Specimen Chamber zero-A remains sealed. Do not tap on the glass.",
		"If you hear your name called from inside the specimen chamber, do not answer.",
		"Dispatch reminds all crews: the exit is never where you left it.",
		"Lost personnel are not to be searched for. Lost personnel are not lost. They are elsewhere.",
		"Attention. Camera nine is showing a corridor we have not built. Please disregard camera nine.",
		"Records Archive is open for briefing materials. Please return all case files to their drawers.",
		"Reminder: sprinting makes noise. Noise is heard. Plan accordingly.",
	}
	task.spawn(function()
		local last = nil
		while true do
			task.wait(rng:NextNumber(85, 160))
			if #Players:GetPlayers() > 0 then
				local pick
				repeat
					pick = rng:NextInteger(1, #LINES)
				until pick ~= last or #LINES == 1
				last = pick
				broadcast("pa", { text = LINES[pick], tone = "ambient" })
			end
		end
	end)

	if debugHook then
		debugHook.OnInvoke = function(command)
			if command == "listings" then
				fetch()
				local list = {}
				for _, l in cache do
					table.insert(list, { id = l.id, callsign = l.callsign, leader = l.leader, count = l.count, max = l.max, dest = l.dest, access = l.access, status = l.status })
				end
				return HttpService:JSONEncode({ ok = cacheOk, parties = list })
			end
			return "unknown command"
		end
	end

----------------------------------------------------------------------
-- ROOM MODE: one party per reserved server
----------------------------------------------------------------------

else
	local party = nil
	local roomState = "LOADING" -- LOADING / OPEN / CLOSED
	local members = {}
	local seq = 0
	local kicked, rejoin = {}, {}
	local outsiders = {} -- Studio only: players who "left" while teleports are simulated
	local status = "WAITING" -- WAITING / COUNTDOWN / LAUNCHING
	local countdownEnds = nil
	local countdownToken = 0
	local leaving = {} -- userId -> why, while this server is teleporting them out
	local startedAt = os.clock()
	local leaderArrived = false
	local everHadMembers = false
	local listingDirty, lastListing = true, 0
	local dirty = false
	local rng = Random.new()

	local function memberCount()
		local n = 0
		for _ in members do
			n += 1
		end
		return n
	end

	local function sortedMembers()
		local list = {}
		for _, m in members do
			table.insert(list, m)
		end
		table.sort(list, function(a, b)
			return a.seq < b.seq
		end)
		return list
	end

	local function leaderMember()
		return party and party.leaderId and members[party.leaderId]
	end

	local function isLeader(player)
		return party ~= nil and party.leaderId == player.UserId and members[player.UserId] ~= nil
	end

	local function allReady()
		for uid, m in members do
			if uid ~= party.leaderId and not m.ready then
				return false
			end
		end
		return true
	end

	local function snapshot()
		local list = {}
		for _, m in sortedMembers() do
			table.insert(list, {
				userId = m.userId,
				name = m.name,
				display = m.display,
				ready = m.ready,
				leader = m.userId == party.leaderId,
				bot = m.bot,
				joined = m.joined,
			})
		end
		return {
			id = party.id,
			callsign = party.callsign,
			room = party.room,
			dest = party.dest,
			max = party.max,
			access = party.access,
			status = status,
			countdownEnds = countdownEnds,
			leaderId = party.leaderId,
			members = list,
			listed = party.code ~= nil,
		}
	end

	local function changed()
		listingDirty = true
		if dirty then
			return
		end
		dirty = true
		task.defer(function()
			dirty = false
			if party then
				broadcast("party", snapshot())
			end
		end)
	end

	local function pa(text, tone)
		broadcast("pa", { text = text, tone = tone or "room" })
	end

	local function writeListing()
		if not party or not party.code or not listingMap or DEBUG_ROOM then
			listingDirty = false
			return
		end
		listingDirty = false
		lastListing = os.clock()
		if roomState == "CLOSED" then
			pcall(listingMap.RemoveAsync, listingMap, party.id)
			return
		end
		local leader = leaderMember()
		local names, kickedList, rejoinList = {}, {}, {}
		for _, m in sortedMembers() do
			table.insert(names, m.display)
		end
		for uid in kicked do
			table.insert(kickedList, uid)
		end
		for uid, t in rejoin do
			if now() - t < 300 then
				table.insert(rejoinList, uid)
			else
				rejoin[uid] = nil
			end
		end
		local count = memberCount()
		local ok, err = pcall(listingMap.SetAsync, listingMap, party.id, {
			callsign = party.callsign,
			leader = if leader then leader.display else (party.leaderName or "?"),
			leaderId = party.leaderId or 0,
			count = count,
			max = party.max,
			dest = party.dest,
			access = party.access,
			status = if status == "WAITING" then (if count == 0 then "FORMING" else "WAITING") else status,
			names = names,
			code = party.code,
			created = party.created,
			updated = now(),
			kicked = kickedList,
			rejoin = rejoinList,
		}, Config.ListingTTL)
		if not ok then
			listingDirty = true
			warn("[LobbyServer] listing refresh failed: " .. tostring(err))
		end
	end

	local function closeRoom()
		if roomState == "CLOSED" then
			return
		end
		roomState = "CLOSED"
		task.spawn(function()
			if party and party.code and listingMap and not DEBUG_ROOM then
				pcall(listingMap.RemoveAsync, listingMap, party.id)
			end
			if serverMap and RESERVED then
				pcall(serverMap.RemoveAsync, serverMap, game.PrivateServerId)
			end
		end)
	end

	local function cancelCountdown(reason)
		if status ~= "COUNTDOWN" then
			return
		end
		status = "WAITING"
		countdownEnds = nil
		countdownToken += 1
		broadcast("countdown", { state = "aborted", reason = reason })
		pa("Transfer aborted. " .. reason, "abort")
		changed()
	end

	local function promoteNext()
		local best = nil
		for _, m in members do
			if not best or m.seq < best.seq then
				best = m
			end
		end
		party.leaderId = best and best.userId or nil
		if best then
			best.ready = false
			leaderArrived = true
			pa(best.display .. " is now the expedition leader.", "room")
		end
	end

	local function ensureLeader()
		if not party or (party.leaderId and members[party.leaderId]) or memberCount() == 0 then
			return
		end
		-- whoever formed the party gets a short grace period to arrive
		if not leaderArrived and party.leaderId and os.clock() - startedAt < 30 then
			return
		end
		promoteNext()
		changed()
	end

	local function removeMember(uid, why)
		local m = members[uid]
		if not m then
			return
		end
		members[uid] = nil
		if why == "disconnected" then
			rejoin[uid] = now()
		end
		if why ~= "launch" then
			local verb = if why == "kicked" then " was removed from the expedition."
				elseif why == "disconnected" then " lost connection."
				else " left the expedition."
			broadcast("notice", { text = m.display .. verb, tone = "info" })
			if party.leaderId == uid then
				promoteNext()
			end
			if status == "COUNTDOWN" then
				cancelCountdown(m.display .. (if why == "disconnected" then " lost connection." else " left the expedition."))
			end
		end
		changed()
		if memberCount() == 0 then
			closeRoom()
		end
	end

	local function addMember(player)
		local uid = player.UserId
		seq += 1
		members[uid] = {
			userId = uid,
			player = player,
			name = player.Name,
			display = player.DisplayName,
			seq = seq,
			ready = false,
			joined = now(),
		}
		rejoin[uid] = nil
		outsiders[uid] = nil
		everHadMembers = true
		if roomState == "CLOSED" then
			roomState = "OPEN"
		end
		if party.leaderId == nil then
			party.leaderId = uid
		end
		if party.leaderId == uid then
			leaderArrived = true
		end
		if status == "COUNTDOWN" then
			cancelCountdown(player.DisplayName .. " joined the expedition.")
		end
		broadcast("notice", { text = player.DisplayName .. " entered the observation room.", tone = "join" })
		changed()
		ensureLeader()
	end

	-- Sends a player back to the dispatch hall (main lobby) with a message.
	local function sendBack(player, text)
		local uid = player.UserId
		leaving[uid] = "rejected"
		if simulateTeleports() then
			leaving[uid] = nil
			outsiders[uid] = true
			notice(player, "STUDIO TEST: " .. text .. " (teleport to the dispatch hall skipped)", "error")
			if party then
				send(player, "party", snapshot())
			end
			return
		end
		send(player, "transfer", { stage = "returning", text = "RETURNING TO THE DISPATCH HALL" })
		task.wait(0.5)
		teleport({ player }, Config.LobbyPlaceId, nil, { kind = "return", notice = text }, function(p)
			if p.Parent == Players then
				p:Kick(text)
			end
		end)
	end

	local function admit(player)
		while roomState == "LOADING" do
			task.wait(0.25)
		end
		if player.Parent ~= Players then
			return
		end
		local uid = player.UserId
		if not party then
			return sendBack(player, "That expedition could not be found.")
		end
		if members[uid] then
			return
		end
		if roomState == "CLOSED" and everHadMembers then
			return sendBack(player, "That expedition has been disbanded.")
		end
		if kicked[uid] then
			return sendBack(player, "You were removed from that expedition.")
		end
		if status == "LAUNCHING" then
			return sendBack(player, "That expedition has already departed.")
		end
		if memberCount() >= party.max then
			return sendBack(player, "That expedition is full.")
		end
		addMember(player)
		send(player, "party", snapshot())
	end

	-- Leaving (voluntarily or kicked): back to the main lobby.
	local function leave(player, why, text)
		local uid = player.UserId
		if not members[uid] then
			return
		end
		if status == "LAUNCHING" then
			return reply(player, "leave", false, "The transfer is already under way.")
		end
		leaving[uid] = why
		removeMember(uid, why)
		if simulateTeleports() then
			leaving[uid] = nil
			outsiders[uid] = true
			notice(player, "STUDIO TEST: " .. text .. " (teleport to the dispatch hall skipped)", "info")
			send(player, "party", snapshot())
			return
		end
		send(player, "transfer", { stage = "returning", text = "RETURNING TO THE DISPATCH HALL" })
		task.wait(0.5)
		teleport({ player }, Config.LobbyPlaceId, nil, { kind = "return", notice = text }, function(p, message)
			leaving[p.UserId] = nil
			if p.Parent ~= Players then
				return
			end
			send(p, "transfer", { stage = "failed" })
			if why == "kicked" then
				p:Kick(text)
			elseif status ~= "LAUNCHING" and memberCount() < party.max then
				addMember(p)
				notice(p, "Could not reach the dispatch hall (" .. tostring(message) .. "). You are back with the expedition.", "error")
			else
				p:Kick("Could not return to the dispatch hall. Please rejoin the game.")
			end
		end)
	end

	local function launch(token)
		if token ~= countdownToken or status ~= "COUNTDOWN" then
			return
		end
		local dest = Config.destination(party.dest)
		if not leaderMember() then
			return cancelCountdown("The expedition has no leader.")
		end
		if not allReady() then
			return cancelCountdown("Not every member is ready.")
		end
		if not dest or not dest.available then
			return cancelCountdown("The destination is unavailable.")
		end
		status = "LAUNCHING"
		countdownEnds = nil
		changed()
		task.spawn(writeListing) -- LAUNCHING: lobbies stop sending anyone here

		broadcast("launch", { state = "started", dest = dest.key, number = dest.number, name = dest.name })
		pa("Transfer to " .. dest.number .. " in progress. Good luck, " .. party.callsign .. ".", "launch")
		task.wait(3.4)

		-- whoever is still here after the door sequence goes through together
		local travellers = {}
		for _, m in sortedMembers() do
			if not m.bot and m.player and m.player.Parent == Players then
				table.insert(travellers, m.player)
			end
		end

		local function revert(message)
			if status ~= "LAUNCHING" then
				return
			end
			status = "WAITING"
			for _, m in members do
				m.ready = false
			end
			broadcast("launch", { state = "failed", message = message })
			pa("Transfer failed. " .. message, "abort")
			changed()
		end

		if #travellers == 0 then
			return revert("No personnel to transfer.")
		end
		if simulateTeleports() then
			return revert("STUDIO TEST: the teleport to " .. dest.number .. " was skipped.")
		end
		local okReserve, code, reservedId = pcall(TeleportService.ReserveServer, TeleportService, dest.placeId)
		if not okReserve or type(code) ~= "string" then
			return revert("Could not open a route to " .. dest.number .. ".")
		end
		for _, p in travellers do
			leaving[p.UserId] = "launch"
		end
		local seed = if dest.rejoinable then Random.new():NextInteger(0, 2 ^ 31 - 1) else nil -- a rejoin that reopens the server rebuilds the same world
		local data = { fromLobby = true, partyId = party.id, callsign = party.callsign, seed = seed }
		local ok = teleport(travellers, dest.placeId, code, data, function(p, message)
			leaving[p.UserId] = nil
			if p.Parent ~= Players then
				return
			end
			notice(p, "Your transfer failed (" .. tostring(message) .. ").", "error")
			-- once nobody else is still on the way out, the room goes back to waiting
			local stillGoing = false
			for uid in members do
				if leaving[uid] == "launch" then
					stillGoing = true
				end
			end
			if not stillGoing then
				revert("The route collapsed. Ready up and try again.")
			end
		end)
		if ok and dest.rejoinable and expeditionMap then
			local rec = { placeId = dest.placeId, serverId = reservedId, code = code, callsign = party.callsign, dest = dest.key, seed = seed, partyId = party.id }
			for _, p in travellers do
				task.spawn(pcall, expeditionMap.SetAsync, expeditionMap, tostring(p.UserId), rec, Config.ExpeditionRejoinSeconds)
			end
		end
		if ok then
			pcall(MessagingService.PublishAsync, MessagingService, TOPIC, {
				t = "departed",
				callsign = party.callsign,
				dest = dest.key,
				count = #travellers,
			})
		end
	end

	-- Requests ------------------------------------------------------

	local function deny(player, action, message)
		reply(player, action, false, message)
	end

	handlers.state = function(player)
		if party then
			send(player, "party", snapshot())
		end
	end

	handlers.ready = function(player, payload)
		local m = members[player.UserId]
		if not m or not party or party.leaderId == player.UserId or status == "LAUNCHING" then
			return
		end
		local value = payload.value
		if type(value) ~= "boolean" then
			value = not m.ready
		end
		if m.ready == value then
			return
		end
		m.ready = value
		if not value and status == "COUNTDOWN" then
			cancelCountdown(m.display .. " is no longer ready.")
		end
		changed()
	end

	handlers.start = function(player)
		if not isLeader(player) then
			return deny(player, "start", "Only the leader can start the transfer.")
		end
		if roomState ~= "OPEN" or status ~= "WAITING" then
			return deny(player, "start", "A transfer is already in progress.")
		end
		if not allReady() then
			return deny(player, "start", "Every member must be READY first.")
		end
		local dest = Config.destination(party.dest)
		if not dest or not dest.available then
			return deny(player, "start", "That destination is unavailable.")
		end
		status = "COUNTDOWN"
		countdownToken += 1
		local token = countdownToken
		countdownEnds = workspace:GetServerTimeNow() + Config.CountdownSeconds
		broadcast("countdown", { state = "started", ends = countdownEnds })
		pa(("Transfer sequence initiated. %s in %d seconds. Stand clear of the transfer door."):format(dest.number, Config.CountdownSeconds), "countdown")
		changed()
		task.spawn(writeListing)
		task.delay(Config.CountdownSeconds, launch, token)
	end

	handlers.cancel = function(player)
		if not isLeader(player) then
			return deny(player, "cancel", "Only the leader can abort the transfer.")
		end
		if status ~= "COUNTDOWN" then
			return
		end
		cancelCountdown("Cancelled by the leader.")
	end

	handlers.leave = function(player)
		leave(player, "left", "You left the expedition.")
	end

	handlers.kick = function(player, payload)
		if not isLeader(player) then
			return deny(player, "kick", "Only the leader can remove members.")
		end
		if status ~= "WAITING" then
			return deny(player, "kick", "Not while a transfer is under way.")
		end
		local target = int(payload.userId, -1e15, 1e15)
		local m = target and members[target]
		if not m or target == player.UserId then
			return deny(player, "kick", "That member is no longer here.")
		end
		kicked[target] = true
		if m.bot then
			removeMember(target, "kicked")
		else
			leave(m.player, "kicked", "You were removed from the expedition by its leader.")
		end
	end

	handlers.promote = function(player, payload)
		if not isLeader(player) then
			return deny(player, "promote", "Only the leader can hand over leadership.")
		end
		if status ~= "WAITING" then
			return deny(player, "promote", "Not while a transfer is under way.")
		end
		local target = int(payload.userId, -1e15, 1e15)
		local m = target and members[target]
		if not m or target == player.UserId then
			return deny(player, "promote", "That member is no longer here.")
		end
		party.leaderId = target
		m.ready = false
		pa(m.display .. " is now the expedition leader.", "room")
		changed()
	end

	handlers.destination = function(player, payload)
		if not isLeader(player) then
			return deny(player, "destination", "Only the leader can change the destination.")
		end
		if status ~= "WAITING" then
			return deny(player, "destination", "Not while a transfer is under way.")
		end
		local dest = Config.destination(str(payload.key, 32) or "")
		if not dest then
			return deny(player, "destination", "Unknown destination.")
		end
		if not dest.available then
			return deny(player, "destination", dest.lockedReason or "That destination is locked.")
		end
		if dest.key == party.dest then
			return
		end
		party.dest = dest.key
		for _, m in members do
			m.ready = false
		end
		pa("Destination changed to " .. dest.number .. ". All members confirm readiness again.", "room")
		changed()
	end

	handlers.maxSize = function(player, payload)
		if not isLeader(player) then
			return deny(player, "maxSize", "Only the leader can change the crew limit.")
		end
		if status ~= "WAITING" then
			return deny(player, "maxSize", "Not while a transfer is under way.")
		end
		local low = math.max(Config.MinMaxSize, memberCount())
		local n = int(payload.max, low, Config.MaxMaxSize)
		if not n then
			return deny(player, "maxSize", ("The crew limit must be between %d and %d."):format(low, Config.MaxMaxSize))
		end
		party.max = n
		changed()
	end

	handlers.access = function(player, payload)
		if not isLeader(player) then
			return deny(player, "access", "Only the leader can change who may join.")
		end
		local mode = payload.access
		if type(mode) ~= "string" or not ACCESS[mode] then
			return deny(player, "access", "Unknown access mode.")
		end
		party.access = mode
		changed()
	end

	-- The departure console's button: members toggle READY, the leader starts / aborts.
	for _, button in CollectionService:GetTagged("ReadyButton") do
		local prompt = button:FindFirstChild("ReadyPrompt")
		if prompt then
			prompt.Triggered:Connect(function(player)
				if not allow(player) or not members[player.UserId] then
					return
				end
				if isLeader(player) then
					if status == "COUNTDOWN" then
						handlers.cancel(player)
					elseif status == "WAITING" then
						handlers.start(player)
					end
				else
					handlers.ready(player, {})
				end
			end)
		end
	end

	-- Players ------------------------------------------------------

	Players.PlayerAdded:Connect(admit)
	for _, player in Players:GetPlayers() do
		task.spawn(admit, player)
	end

	Players.PlayerRemoving:Connect(function(player)
		local uid = player.UserId
		local why = leaving[uid]
		leaving[uid] = nil
		outsiders[uid] = nil
		if members[uid] then
			removeMember(uid, if why == "launch" then "launch" else "disconnected")
		end
	end)

	-- Load this room's party ----------------------------------------

	task.spawn(function()
		if DEBUG_ROOM then
			party = {
				id = "debug" .. string.lower(string.sub(string.gsub(HttpService:GenerateGUID(false), "-", ""), 1, 7)),
				callsign = "KESTREL-07",
				leaderId = nil,
				dest = Config.DefaultDestination,
				max = Config.DefaultMaxSize,
				access = "OPEN",
				code = nil,
				created = now(),
			}
		else
			local record, unreachable = nil, true
			if serverMap then
				for i = 1, 5 do
					local ok, v = pcall(serverMap.GetAsync, serverMap, game.PrivateServerId)
					if ok then
						record, unreachable = v, false
						break
					end
					task.wait(i)
				end
			end
			if type(record) == "table" and Config.destination(record.dest) then
				party = {
					id = tostring(record.id),
					callsign = string.sub(tostring(record.callsign), 1, 24),
					leaderId = tonumber(record.leaderId),
					leaderName = tostring(record.leader or "?"),
					dest = record.dest,
					max = math.clamp(tonumber(record.max) or Config.DefaultMaxSize, Config.MinMaxSize, Config.MaxMaxSize),
					access = if ACCESS[record.access] then record.access else "OPEN",
					code = if type(record.code) == "string" then record.code else nil,
					created = tonumber(record.created) or now(),
				}
			elseif unreachable then
				-- MemoryStore can't be reached: run as an unlisted private room for whoever is here.
				warn("[LobbyServer] party record unreachable; running an unlisted room")
				party = {
					id = string.lower(string.sub(string.gsub(game.PrivateServerId, "-", ""), 1, 12)),
					callsign = "SITE-" .. rng:NextInteger(100, 999),
					leaderId = nil,
					dest = Config.DefaultDestination,
					max = Config.DefaultMaxSize,
					access = "CLOSED",
					code = nil,
					created = now(),
				}
			end
		end
		if party then
			party.room = string.format("OR-%02d", ((tonumber(string.sub(party.id, -2), 16) or 6) % 24) + 1)
			roomState = "OPEN"
			changed()
		else
			roomState = "CLOSED"
		end
	end)

	-- Housekeeping: leadership hand-over, listing refresh, abandoned rooms.
	task.spawn(function()
		while true do
			task.wait(1)
			if party and roomState == "OPEN" then
				ensureLeader()
				if (listingDirty and os.clock() - lastListing > 1.5) or os.clock() - lastListing > Config.ListingRefresh then
					writeListing()
				end
				if not everHadMembers and os.clock() - startedAt > 120 then
					closeRoom()
				end
			end
		end
	end)

	-- the occasional line over the room's speakers
	local ROOM_LINES = {
		"Observation room crews: transfer doors are one-way. Confirm your crew before departure.",
		"Reminder: the departure console accepts readiness reports from every crew member.",
		"Personnel are advised that Level zero does not end. Locate the exit. Do not look for the end.",
		"Camera feeds in this room are delayed. Anything you see has already happened.",
		"Please do not wave at the monitors. Something waves back.",
	}
	task.spawn(function()
		while true do
			task.wait(rng:NextNumber(100, 190))
			if status == "WAITING" and memberCount() > 0 then
				pa(ROOM_LINES[rng:NextInteger(1, #ROOM_LINES)], "ambient")
			end
		end
	end)

	game:BindToClose(function()
		if party and party.code and listingMap and not DEBUG_ROOM then
			pcall(listingMap.RemoveAsync, listingMap, party.id)
		end
		if serverMap and RESERVED then
			pcall(serverMap.RemoveAsync, serverMap, game.PrivateServerId)
		end
	end)

	if debugHook then
		debugHook.OnInvoke = function(command, a, b)
			if command == "state" then
				return HttpService:JSONEncode(if party then snapshot() else { party = false })
			elseif command == "addBot" then
				if not party or memberCount() >= party.max then
					return "full"
				end
				seq += 1
				local uid = -seq
				members[uid] = { userId = uid, bot = true, name = tostring(a or ("TestMember" .. seq)), display = tostring(a or ("Test Member " .. seq)), seq = seq, ready = false, joined = now() }
				everHadMembers = true
				if status == "COUNTDOWN" then
					cancelCountdown(members[uid].display .. " joined the expedition.")
				end
				broadcast("notice", { text = members[uid].display .. " entered the observation room.", tone = "join" })
				changed()
				return uid
			elseif command == "botReady" then
				local m = members[a]
				if not m then
					return "no member"
				end
				m.ready = b == true
				if not m.ready and status == "COUNTDOWN" then
					cancelCountdown(m.display .. " is no longer ready.")
				end
				changed()
				return "ok"
			elseif command == "botLeave" then
				if not members[a] then
					return "no member"
				end
				removeMember(a, "disconnected")
				return "ok"
			elseif command == "botLeader" then
				if not members[a] then
					return "no member"
				end
				party.leaderId = a
				changed()
				return "ok"
			elseif command == "rejoin" then
				local player = Players:GetPlayerByUserId(a)
				if player and not members[a] then
					addMember(player)
					send(player, "party", snapshot())
					return "ok"
				end
				return "not an outsider"
			end
			return "unknown command"
		end
	end
end
