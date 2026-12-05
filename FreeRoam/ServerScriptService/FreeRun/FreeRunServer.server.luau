--!strict
-- Free Run Unlimited server: one authoritative run per server (the Lobby reserves one server per crew).
-- v2: one continuous endless maze (Maze.luau), streamed in chunks around every player.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local TweenService = game:GetService("TweenService")

local FR = RS:WaitForChild("FreeRun")
local Config = require(FR.Config)
local Hash = require(FR.Hash)
local Maze = require(FR.Maze)
local Symbols = require(FR.Symbols)
local Builder = require(script.Parent.Builder)
local Director = require(script.Parent.Director)

local CHUNK = Maze.CHUNK

---------------------------------------------------------------- remotes
local remotes = RS:FindFirstChild("FreeRunRemotes") or Instance.new("Folder")
remotes.Name = "FreeRunRemotes"
local function remote(name: string): RemoteEvent
	local r = remotes:FindFirstChild(name) :: RemoteEvent? or Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = remotes
	return r
end
local ActionRemote, UpdateRemote, PingRemote = remote("Action"), remote("Update"), remote("Ping")
remotes.Parent = RS

local worldRoot = workspace:FindFirstChild("FreeRunWorld") or Instance.new("Folder")
worldRoot.Name = "FreeRunWorld"
worldRoot.Parent = workspace

---------------------------------------------------------------- run state
type Rally = { pos: Vector3, label: string }
local Run = {
	seed = 0, crew = "", started = 0,
	relays = {} :: { [string]: boolean },
	relaySlots = {} :: { [string]: { number } },
	revealed = {} :: { [string]: boolean },
	discoveries = {} :: { any },
	discovered = {} :: { [string]: boolean },
	rally = nil :: Rally?,
	votes = {} :: { [Player]: string },
	regroups = {} :: { [string]: { pos: Vector3, label: string, from: string, t: number } },
	callsign = "",
}

local function broadcast(msg: any) UpdateRemote:FireAllClients(msg) end
local function tell(p: Player, msg: any) UpdateRemote:FireClient(p, msg) end
local function toast(text: string, kind: string?) broadcast({ type = "toast", text = text, kind = kind or "info" }) end

local function charPos(p: Player): Vector3?
	local c = p.Character
	local hrp = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
	return hrp and hrp.Position
end

local function addLog(kind: string, title: string, detail: string, who: string?)
	local entry = { kind = kind, title = title, detail = detail, by = who or "", t = math.floor(os.clock() - Run.started), n = #Run.discoveries + 1 }
	table.insert(Run.discoveries, entry)
	broadcast({ type = "log", entry = entry })
	return entry
end

---------------------------------------------------------------- chunk streaming
type Active = { model: Model, needed: number, cx: number, cz: number }
local active: { [string]: Active } = {}
local activeCount = 0

local chunkFolder: Folder -- the client scans FreeRunWorld/<folder>/<chunk models>
local function resetFolder()
	worldRoot:ClearAllChildren()
	chunkFolder = Instance.new("Folder")
	chunkFolder.Name = "Chunks"
	chunkFolder.Parent = worldRoot
end
resetFolder()

local function setSlotText(slot: BasePart, text: string)
	local g = slot:FindFirstChildOfClass("SurfaceGui")
	local t = g and g:FindFirstChildOfClass("TextLabel")
	if t then t.Text = text end
end

local onRelaySlot, onRelayEngage, onStation -- forward declarations

local function decorate(entry: Active)
	local m = entry.model
	-- Ordinary hall chunks contain no server prompts. Avoid walking their entire prop hierarchy.
	local interactive = m:GetAttribute("Station") or m:GetAttribute("Relay")
	local descendants = if interactive then m:GetDescendants() else {}
	for _, d in ipairs(descendants) do
		if not d:IsA("BasePart") then continue end
		if d.Name == "SurveyConsole" then
			local pp = Instance.new("ProximityPrompt")
			pp.ActionText, pp.ObjectText = "Open survey console", tostring(d:GetAttribute("Station"))
			pp.MaxActivationDistance, pp.RequiresLineOfSight = 10, false
			pp.Parent = d
			pp.Triggered:Connect(function(p) onStation(p, m) end)
		elseif string.sub(d.Name, 1, 9) == "RelaySlot" then
			local id, i = d:GetAttribute("RelayId") :: string, d:GetAttribute("Slot") :: number
			local slots = Run.relaySlots[id]
			setSlotText(d, if Run.relays[id] then "OK" elseif slots then Symbols.label(slots[i]) else "?")
			local pp = Instance.new("ProximityPrompt")
			pp.ActionText, pp.ObjectText = "Cycle symbol", "Relay slot " .. i
			-- slots sit 4 studs apart: 4.5 keeps only the slot you face in range, so E never cycles a neighbour
			pp.MaxActivationDistance, pp.RequiresLineOfSight, pp.KeyboardKeyCode = 4.5, false, Enum.KeyCode.E
			pp.Parent = d
			pp.Triggered:Connect(function(p) onRelaySlot(p, id, i) end)
		elseif d.Name == "RelayPanel" then
			local id = d:GetAttribute("RelayId") :: string
			local pp = Instance.new("ProximityPrompt")
			pp.ActionText, pp.ObjectText = "Engage relay", "Trace the Relay"
			pp.HoldDuration, pp.MaxActivationDistance, pp.RequiresLineOfSight, pp.KeyboardKeyCode = .6, 9, false, Enum.KeyCode.F
			pp.Parent = d
			pp.Triggered:Connect(function(p) onRelayEngage(p, id, d) end)
		elseif d.Name == "RelayDisplay" and Run.relays[m:GetAttribute("Relay") :: string] then
			setSlotText(d, "RELAY ENGAGED")
		end
	end
	-- the hum that leads to an anomaly: same world position for everyone
	local apos = m:GetAttribute("AnomalyPos") :: Vector3?
	if apos then
		local emitter = Instance.new("Part")
		emitter.Name, emitter.Anchored, emitter.CanCollide, emitter.CanQuery, emitter.Transparency = "HumEmitter", true, false, false, 1
		emitter.Size = Vector3.new(1, 1, 1)
		emitter.Position = apos + Vector3.new(0, 3, 0)
		for i, spec in ipairs({ { Config.Sounds.AirHum, .55, .9 }, { Config.Sounds.Hum, .8, .6 } }) do
			local snd = Instance.new("Sound")
			snd.Name = "AnomalyHum" .. i
			snd.SoundId = "rbxassetid://" .. spec[1]
			snd.PlaybackSpeed, snd.Volume, snd.Looped = spec[2], spec[3], true
			snd.RollOffMode = Enum.RollOffMode.InverseTapered
			snd.RollOffMinDistance, snd.RollOffMaxDistance = 18, 320
			snd:SetAttribute("Group", "Effects")
			snd.Parent = emitter
			snd.TimePosition = Hash.hash(Run.seed, entry.cx, entry.cz * 8 + i, 300) * 20
			snd:Play()
		end
		emitter.Parent = m
	end
end

local function build(cx: number, cz: number)
	local key = Maze.key(cx, cz)
	local ok, model = pcall(Builder.buildChunk, Run.seed, cx, cz, Run)
	if not ok then
		warn(("[FreeRun] build failed %s: %s"):format(key, tostring(model)))
		return
	end
	local entry: Active = { model = model, needed = os.clock(), cx = cx, cz = cz }
	model.Parent = chunkFolder
	active[key] = entry
	activeCount += 1
	decorate(entry)
end

local function unload(key: string)
	local e = active[key]
	if not e then return end
	e.model:Destroy()
	active[key] = nil
	activeCount -= 1
end

type Want = { cx: number, cz: number, dist: number }
local function wantsAround(pos: Vector3, radius: number, out: { [string]: Want }, maxDistance: number?)
	local pcx, pcz = Maze.chunkAt(pos.X, pos.Z)
	for cx = pcx - radius, pcx + radius do
		for cz = pcz - radius, pcz + radius do
			local key = Maze.key(cx, cz)
			local dx = math.max(0, math.abs((cx + .5) * CHUNK - pos.X) - CHUNK / 2)
			local dz = math.max(0, math.abs((cz + .5) * CHUNK - pos.Z) - CHUNK / 2)
			local dist = math.sqrt(dx * dx + dz * dz)
			if maxDistance and dist > maxDistance then continue end
			local prev = out[key]
			if not prev or dist < prev.dist then out[key] = { cx = cx, cz = cz, dist = dist } end
		end
	end
end

-- Synchronously build what a spawn point needs before a player arrives there.
local function buildAround(pos: Vector3, radius: number)
	local want = {}
	wantsAround(pos, radius, want)
	for key, w in pairs(want) do
		if not active[key] then build(w.cx, w.cz) end
		if active[key] then active[key].needed = os.clock() end
	end
end

local function streamStep()
	local now = os.clock()
	local want: { [string]: Want } = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local pos = charPos(p)
		if pos then wantsAround(pos, Config.LOAD_RADIUS, want, Config.PREFETCH_STUDS) end
	end
	if Run.rally then wantsAround(Run.rally.pos, 0, want) end
	local missing = {}
	for key, w in pairs(want) do
		local e = active[key]
		if e then e.needed = now else table.insert(missing, w) end
	end
	table.sort(missing, function(x, y) return x.dist < y.dist end)
	local built = 0
	local started = os.clock()
	for _, w in ipairs(missing) do
		if built >= Config.BUILD_PER_STEP then break end
		-- Always finish a chunk. Defer the next one if generation already used a frame.
		if built > 0 and os.clock() - started >= 1 / 120 then break end
		if activeCount >= Config.MAX_ACTIVE_BLOCKS and w.dist > 0 then break end -- budget: keep only the chunks players stand in
		build(w.cx, w.cz)
		built += 1
	end
	for key, e in pairs(active) do
		if now - e.needed > Config.UNLOAD_GRACE then unload(key) end
	end
end

---------------------------------------------------------------- rally / stations
local function setRally(pos: Vector3, label: string, who: string?)
	if Run.rally and Run.rally.label == label then return end
	Run.rally = { pos = pos, label = label }
	broadcast({ type = "rally", label = label, pos = pos })
	if not Run.discovered["station:" .. label] then
		Run.discovered["station:" .. label] = true
		addLog("station", "Reached " .. label, "Rally point. Late or caught crew return here.", who)
	end
end

local function nearStation(pos: Vector3, radius: number): Model?
	for _, e in pairs(active) do
		local sp = e.model:GetAttribute("StationPos") :: Vector3?
		if sp and (sp - pos).Magnitude < radius then return e.model end
	end
	return nil
end

local function regionAt(pos: Vector3): string
	local cx, cz = Maze.chunkAt(pos.X, pos.Z)
	return Maze.region(Run.seed, cx, cz)
end

local function summary()
	local n = 0
	for _ in pairs(Run.votes) do n += 1 end
	return {
		seed = Run.seed, callsign = Run.callsign, rally = Run.rally and Run.rally.label or "", log = Run.discoveries,
		crew = #Players:GetPlayers(), votes = n,
		region = Run.rally and Maze.RECIPES[regionAt(Run.rally.pos)].label or "",
	}
end

onStation = function(p: Player, m: Model)
	local pos = charPos(p)
	local sp = m:GetAttribute("StationPos") :: Vector3
	if not pos or not sp or (pos - sp).Magnitude > 30 then return end
	setRally(sp, tostring(m:GetAttribute("Station")), p.Name)
	tell(p, { type = "station", summary = summary(), label = m:GetAttribute("Station") })
end

---------------------------------------------------------------- Trace the Relay
local function eachPart(fn: (BasePart, Active) -> ())
	for _, e in pairs(active) do
		for _, x in ipairs(e.model:GetDescendants()) do
			if x:IsA("BasePart") then fn(x, e) end
		end
	end
end

onRelaySlot = function(_p: Player, id: string, i: number)
	if Run.relays[id] or i < 1 or i > 3 then return end
	local slots = Run.relaySlots[id] or { 0, 0, 0 }
	Run.relaySlots[id] = slots
	slots[i] = slots[i] % #Symbols.LIST + 1
	eachPart(function(d)
		if d:GetAttribute("RelayId") == id and d:GetAttribute("Slot") == i then setSlotText(d, Symbols.label(slots[i])) end
	end)
end

onRelayEngage = function(p: Player, id: string, panel: BasePart)
	if Run.relays[id] then return end
	local pos = charPos(p)
	if not pos or (pos - panel.Position).Magnitude > 12 then return end
	local rs = Maze.relaySeed(Run.seed, id)
	if not rs then return end
	local code = Symbols.codeFor(rs)
	local slots = Run.relaySlots[id] or { 0, 0, 0 }
	if slots[1] == code[1] and slots[2] == code[2] and slots[3] == code[3] then
		Run.relays[id] = true -- validated once on the server; the whole party gets the result
		eachPart(function(x, e)
			if x:GetAttribute("ShutterId") == id then
				if x.Name == "Shutter" then
					x.CanCollide = false
					local rise = (x:GetAttribute("Rise") :: number?) or (Config.CEILING - 1)
					TweenService:Create(x, TweenInfo.new(2.5, Enum.EasingStyle.Quad), { Position = x.Position + Vector3.new(0, rise, 0) }):Play()
				elseif x.Name == "ShutterLamp" then
					x.Color = Config.Colors.Green
					local l = x:FindFirstChildOfClass("PointLight")
					if l then l.Color = Config.Colors.Green end
				end
			elseif x:GetAttribute("RelayId") == id and x:GetAttribute("Slot") then
				setSlotText(x, "OK")
			elseif x.Name == "RelayDisplay" and e.model:GetAttribute("Relay") == id then
				setSlotText(x, "RELAY ENGAGED")
			end
		end)
		broadcast({ type = "cue", cue = "relay_open", pos = panel.Position, text = "Relay engaged: the service shutter is opening." })
		addLog("relay", "Relay traced", "Service shutter open: a shortcut through the utilities block.", p.Name)
	else
		broadcast({ type = "cue", cue = "relay_wrong", pos = panel.Position, text = "Relay rejected: the pattern does not match." })
	end
end

---------------------------------------------------------------- discoveries (regions, anomalies, packs)
-- Survey fragment: stations and relays within two chunks of an anomaly.
local function fragmentMarkers(pos: Vector3)
	local list = {}
	local pcx, pcz = Maze.chunkAt(pos.X, pos.Z)
	for cx = pcx - 2, pcx + 2 do
		for cz = pcz - 2, pcz + 2 do
			local c = Maze.chunk(Run.seed, cx, cz)
			local sp = Maze.stationPos(Run.seed, cx, cz)
			if sp then table.insert(list, { pos = sp + Vector3.new(0, 4, 0), label = "STATION", kind = "station" }) end
			if c.relay then
				table.insert(list, { pos = Maze.roomCenter(c, c.relay.room) + Vector3.new(0, 6, 0), label = if Run.relays[c.relay.id] then "RELAY (ENGAGED)" else "RELAY", kind = "relay" })
			end
		end
	end
	return list
end

local lastRegion: { [Player]: string } = {}
local function discoveryStep()
	for _, p in ipairs(Players:GetPlayers()) do
		local pos = charPos(p)
		if not pos then continue end
		local cx, cz = Maze.chunkAt(pos.X, pos.Z)
		local region = Maze.region(Run.seed, cx, cz)
		if lastRegion[p] ~= region then
			lastRegion[p] = region
			local label = Maze.RECIPES[region].label
			p:SetAttribute("FreeRunRegion", label)
			if region ~= "backrooms" and not Run.discovered["region:" .. region] then
				Run.discovered["region:" .. region] = true
				addLog("landmark", "Entered " .. label, ("First contact with a %s sector, chunk %d,%d."):format(label, cx, cz), p.Name)
			end
		end
		local key = Maze.key(cx, cz)
		local e = active[key]
		if not e then continue end
		local m = e.model
		local apos = m:GetAttribute("AnomalyPos") :: Vector3?
		if apos and (pos - apos).Magnitude < 20 and not Run.discovered["anomaly:" .. key] then
			Run.discovered["anomaly:" .. key] = true
			addLog("annex", "Anomaly: " .. tostring(m:GetAttribute("Anomaly")), ("Followed the hum to chunk %d,%d. A survey fragment marks nearby stations and relays."):format(cx, cz), p.Name)
			broadcast({ type = "markers", list = fragmentMarkers(pos), ttl = 150 })
			broadcast({ type = "cue", cue = "discovery", pos = pos, text = "Survey fragment found: stations marked for the crew." })
		end
		local rpos = m:GetAttribute("RevealedPos") :: Vector3?
		if rpos and (pos - rpos).Magnitude < 12 and not Run.discovered["pack:" .. key] then
			Run.discovered["pack:" .. key] = true
			addLog("pack", "Abandoned expedition pack", "Behind a sealed door that opened on its own. The tag is unreadable.", p.Name)
		end
		-- auto-register stations when walking past (no compulsory interaction)
		local st = nearStation(pos, 32)
		if st then setRally(st:GetAttribute("StationPos") :: Vector3, tostring(st:GetAttribute("Station")), p.Name) end
	end
end

---------------------------------------------------------------- spawning
local function startPos(): (Vector3, string)
	return Maze.stationPos(Run.seed, 0, 0) :: Vector3, "CENTRAL HUB" -- chunk 0,0 is always the hub, which always has a station
end

-- Face the longest open line of sight, so nobody spawns staring at wallpaper.
local function openDir(pos: Vector3, ignore: { Instance }): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local best, bestD = Vector3.xAxis, -1
	for k = 0, 15 do
		local a = k * math.pi / 8
		local d = Vector3.new(math.cos(a), 0, math.sin(a))
		local hit = workspace:Raycast(pos + Vector3.new(0, 2, 0), d * 200, params)
		local dist = if hit then hit.Distance else 200
		if dist > bestD then best, bestD = d, dist end
	end
	return best
end

local function place(p: Player, pos: Vector3)
	buildAround(pos, 1)
	pcall(function() p:RequestStreamAroundAsync(pos, 5) end)
	local c = p.Character
	if c then
		local ignore = {}
		for _, q in ipairs(Players:GetPlayers()) do if q.Character then table.insert(ignore, q.Character) end end
		c:PivotTo(CFrame.lookAt(pos, pos + openDir(pos, ignore)))
		local hrp = c:FindFirstChild("HumanoidRootPart") :: BasePart?
		if hrp then hrp.AssemblyLinearVelocity = Vector3.zero end
	end
end

local lastPing: { [Player]: number } = {}
local lastAction: { [Player]: number } = {}
local lastRegroup: { [Player]: number } = {}
local REGROUP_COOLDOWN, REGROUP_TTL = 10, 60

local function recoverStep()
	for _, p in ipairs(Players:GetPlayers()) do
		local pos = charPos(p)
		-- fell out of the world (should not happen): recover to rally
		if pos and pos.Y < -60 and Run.rally then place(p, Run.rally.pos) end
	end
end

local function spawnPoint(): Vector3
	if Run.rally then return Run.rally.pos end
	return (startPos())
end

---------------------------------------------------------------- run lifecycle
local function newRun(seed: number)
	for key in pairs(active) do unload(key) end
	resetFolder()
	Maze.clearCache()
	Run.seed = seed
	Run.started = os.clock()
	Run.relays, Run.relaySlots, Run.revealed = {}, {}, {}
	Run.discoveries, Run.discovered, Run.votes, Run.regroups = {}, {}, {}, {}
	table.clear(lastRegion)
	local pos, label = startPos()
	Run.rally = { pos = pos, label = label }
	workspace:SetAttribute("FreeRunSeed", seed)
	addLog("run", "Expedition " .. Run.callsign .. " entered Free Run", ("Seed %d. Start: the Central Hub."):format(seed))
	Director.reset(seed)
	for _, p in ipairs(Players:GetPlayers()) do task.spawn(place, p, pos) end
	broadcast({ type = "run", summary = summary() })
end

local function randomSeed(): number
	return Random.new():NextInteger(1, 2 ^ 31 - 1)
end

-- TeleportData passes through the client: validate types and ranges, and work without it (direct joins).
local function readJoin(p: Player): { seed: number?, partyId: string?, callsign: string? }
	local out = {}
	local ok, data = pcall(function() return p:GetJoinData().TeleportData end)
	if ok and type(data) == "table" then
		local seed = (data :: any).seed
		if type(seed) == "number" and seed == math.floor(seed) and seed >= 0 and seed <= 0xffffffff then out.seed = seed end
		local pid = (data :: any).partyId
		if type(pid) == "string" and #pid <= 64 then out.partyId = pid end
		local cs = (data :: any).callsign
		if type(cs) == "string" and #cs <= 24 and string.match(cs, "^[%w%-]+$") then out.callsign = cs end
	end
	return out
end

local runStarted = false
local function ensureRun(p: Player)
	if runStarted then return end
	runStarted = true
	local j = readJoin(p)
	Run.callsign = j.callsign or ("SURVEY-%02d"):format(Random.new():NextInteger(1, 99))
	local seedAttr = workspace:GetAttribute("FreeRunDebugSeed")
	newRun(if RunService:IsStudio() and type(seedAttr) == "number" then seedAttr else j.seed or randomSeed())
end

local function onPlayer(p: Player)
	ensureRun(p)
	p.CharacterAdded:Connect(function(c)
		local hum = c:WaitForChild("Humanoid") :: Humanoid
		hum.WalkSpeed = Config.WALK_SPEED
		c:WaitForChild("HumanoidRootPart")
		place(p, spawnPoint())
	end)
	task.defer(function()
		tell(p, { type = "run", summary = summary() })
		for _, entry in ipairs(Run.discoveries) do tell(p, { type = "log", entry = entry }) end
		if #Players:GetPlayers() > 1 then toast(p.DisplayName .. " joined the expedition at " .. (Run.rally and Run.rally.label or "the start") .. ".") end
	end)
	if p.Character then task.spawn(place, p, spawnPoint()) end
end
Players.PlayerAdded:Connect(onPlayer)
for _, p in ipairs(Players:GetPlayers()) do task.spawn(onPlayer, p) end

local returning: { [Player]: boolean } = {}
local function returnFailed(p: Player, message: string)
	returning[p] = nil
	if p.Parent == Players then
		tell(p, { type = "toast", kind = "warn", text = "Return to the Lobby failed: " .. message })
	end
end
TeleportService.TeleportInitFailed:Connect(function(p, _, message, placeId)
	if placeId == Config.LOBBY_PLACE_ID and returning[p] then returnFailed(p, message) end
end)
Players.PlayerRemoving:Connect(function(p)
	returning[p] = nil
	Run.votes[p] = nil
	lastPing[p], lastAction[p], lastRegroup[p], lastRegion[p] = nil, nil, nil, nil
	task.defer(function()
		if #Players:GetPlayers() > 0 then toast(p.DisplayName .. " lost signal. Their place is kept; they can rejoin at the latest station.", "warn") end
	end)
end)

---------------------------------------------------------------- pings
local PING_KINDS = { here = true, danger = true, regroup = true }
PingRemote.OnServerEvent:Connect(function(p, kind, pos, target)
	if type(kind) ~= "string" or not PING_KINDS[kind] or typeof(pos) ~= "Vector3" then return end
	if pos ~= pos or pos.Magnitude > 1e7 then return end
	local now = os.clock()
	if (lastPing[p] or 0) + Config.PING_COOLDOWN > now then return end
	local cp = charPos(p)
	if not cp or (cp - pos).Magnitude > Config.PING_RANGE then return end
	lastPing[p] = now
	local text = nil
	if typeof(target) == "Instance" and target:IsA("BasePart") and target:IsDescendantOf(worldRoot) then
		local sym = target:GetAttribute("RelaySymbols")
		if type(sym) == "string" and (target.Position - cp).Magnitude < 30 then text = sym end
	end
	broadcast({ type = "ping", kind = kind, pos = pos, from = p.DisplayName, text = text })
end)

---------------------------------------------------------------- station actions
local function restart(choice: string)
	local seed = if choice == "same" then Run.seed else randomSeed()
	toast(if choice == "same" then "Restarting the same seed together." else "Starting a fresh seed together.")
	newRun(seed)
end

local function tallyVotes()
	local players = #Players:GetPlayers()
	local counts = { same = 0, fresh = 0 }
	for pl, v in pairs(Run.votes) do if pl.Parent and counts[v] then counts[v] += 1 end end
	broadcast({ type = "votes", same = counts.same, fresh = counts.fresh, crew = players })
	for choice, n in pairs(counts) do
		if n > players / 2 then Run.votes = {}; restart(choice); return end
	end
end

ActionRemote.OnServerEvent:Connect(function(p, msg)
	if type(msg) ~= "table" or type(msg.type) ~= "string" then return end
	local now = os.clock()
	if (lastAction[p] or 0) + .25 > now then return end
	lastAction[p] = now
	local pos = charPos(p)
	if msg.type == "log" then
		tell(p, { type = "station", summary = summary(), label = nil })
	elseif msg.type == "vote" and (msg.choice == "same" or msg.choice == "fresh" or msg.choice == "cancel") then
		if not pos or not nearStation(pos, 40) then return tell(p, { type = "toast", kind = "warn", text = "Votes are cast at a station." }) end
		Run.votes[p] = if msg.choice == "cancel" then nil else msg.choice
		tallyVotes()
	elseif msg.type == "regroup" then
		local st = pos and nearStation(pos, 40)
		if not st then return tell(p, { type = "toast", kind = "warn", text = "Request a regroup from a station." }) end
		if (lastRegroup[p] or 0) + REGROUP_COOLDOWN > now then return tell(p, { type = "toast", kind = "warn", text = "Regroup request already sent. Wait a few seconds." }) end
		lastRegroup[p] = now
		for k, r in pairs(Run.regroups) do if now - r.t > REGROUP_TTL then Run.regroups[k] = nil end end
		local id = Hash.hash(Run.seed, math.floor(now * 10), p.UserId % 100000, 400) .. ""
		Run.regroups[id] = { pos = st:GetAttribute("StationPos") :: Vector3, label = tostring(st:GetAttribute("Station")), from = p.DisplayName, t = now }
		for _, other in ipairs(Players:GetPlayers()) do
			if other ~= p then tell(other, { type = "regroupRequest", id = id, from = p.DisplayName, label = Run.regroups[id].label }) end
		end
		tell(p, { type = "toast", text = "Regroup request sent. Friends choose whether to join you." })
	elseif msg.type == "regroupAccept" and type(msg.id) == "string" then
		local r = Run.regroups[msg.id]
		if r and now - r.t < REGROUP_TTL then
			place(p, r.pos + Vector3.new(math.random(-4, 4), 0, math.random(-4, 4)))
			toast(p.DisplayName .. " regrouped at " .. r.label .. ".")
		end
	elseif msg.type == "leave" then
		if RunService:IsStudio() then return tell(p, { type = "toast", kind = "warn", text = "End session teleports to the Lobby in a live server (not in Studio)." }) end
		if returning[p] then return end
		returning[p] = true
		task.spawn(function()
			local ok, err = pcall(function()
				local options = Instance.new("TeleportOptions")
				options:SetTeleportData({ kind = "freeRoamEnded", serverId = game.PrivateServerId })
				TeleportService:TeleportAsync(Config.LOBBY_PLACE_ID, { p }, options)
			end)
			if not ok then returnFailed(p, tostring(err)) end
		end)
	end
end)

---------------------------------------------------------------- director hooks + main loop
Director.init({
	run = Run, active = active, broadcast = broadcast, tell = tell, addLog = addLog, toast = toast,
	charPos = charPos, nearStation = nearStation, place = place,
	rebuild = function(key: string)
		local e = active[key]
		if e then
			unload(key)
			build(e.cx, e.cz)
		end
	end,
	worldRoot = worldRoot,
})

local acc = { stream = 0, disc = 0, dir = 0 }
RunService.Heartbeat:Connect(function(dt)
	if not runStarted then return end
	acc.stream += dt; acc.disc += dt; acc.dir += dt
	if acc.stream >= .25 then acc.stream = 0; streamStep(); recoverStep() end
	if acc.disc >= .5 then acc.disc = 0; discoveryStep() end
	if acc.dir >= Config.DIRECTOR_TICK then local t = acc.dir; acc.dir = 0; Director.step(t) end
	Director.entityStep(dt)
end)

-- Studio/test hooks (read-only state + forced events), never exposed to clients.
local debug = Instance.new("BindableFunction")
debug.Name = "FreeRunDebug"
debug.OnInvoke = function(cmd: string, arg: any)
	if cmd == "state" then
		local n = 0
		for _ in pairs(active) do n += 1 end
		return { seed = Run.seed, active = n, counted = activeCount, rally = Run.rally and Run.rally.label, log = #Run.discoveries, relays = Run.relays }
	elseif cmd == "event" then return Director.force(arg)
	elseif cmd == "restart" then restart(arg or "fresh"); return Run.seed
	elseif cmd == "findRelay" then
		-- nearest relay room centre within 6 chunks of the first player
		local p = Players:GetPlayers()[1]
		local pos = charPos(p) :: Vector3
		local pcx, pcz = Maze.chunkAt(pos.X, pos.Z)
		local best, bd = nil, math.huge
		for cx = pcx - 6, pcx + 6 do
			for cz = pcz - 6, pcz + 6 do
				local c = Maze.chunk(Run.seed, cx, cz)
				if c.relay then
					local rc = Maze.roomCenter(c, c.relay.room)
					if (rc - pos).Magnitude < bd then best, bd = rc, (rc - pos).Magnitude end
				end
			end
		end
		return best
	elseif cmd == "teleport" then local p = Players:GetPlayers()[1]; place(p, arg); return true
	elseif cmd == "run" then return Run
	end
	return nil
end
debug.Parent = script
