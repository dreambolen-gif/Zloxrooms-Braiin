-- Level 0 atmosphere (server): the strange things that happen to everyone at once.
--   * Announcements over speakers that aren't there (Remotes.PA), every few minutes.
--   * Rare level-wide events, synchronised through attributes on ReplicatedStorage.Level0:
--       EventSilence = server time it ends: the hum and the music just stop
--       EventWave    = "startTime,x,z": a wave of dying lights sweeps out from somewhere
--       EventTimeSkip = server time: every clock jumps, the camcorder loses minutes
--     and while one runs, "Distortion" (server time it ends) makes hallucinations - false
--     teammates especially - more likely.
--   * The Observer: rarely, a still figure far down the hall. It never moves toward anyone, can't
--     be touched and does nothing (Level0Observer draws it). Usually only one player sees it; with
--     company, about a third of sightings are shared.
-- The director here keeps optional events out of the way of what matters: nothing starts during
-- the exit motor, a chase, a blackout or the moments before one, and each big event is followed
-- by a quiet stretch (DirectorQuietUntil, which personal episodes respect too).
-- Testing: set ReplicatedStorage.Level0's "ForceEvent" attribute to PA / Silence / Wave / TimeSkip
-- / Observer. Forced events ignore the director.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local level0 = ReplicatedStorage:WaitForChild("Level0")
local Lore = require(level0:WaitForChild("Lore"))
local remotes = level0:WaitForChild("Remotes")
local pa = remotes:WaitForChild("PA")
local observerRemote = remotes:WaitForChild("Observer")
local Placement = require(script.Parent:WaitForChild("Level0World"):WaitForChild("Placement"))
local rng = Random.new()

local QUIET_AFTER_EVENT = 50 -- seconds of nothing after a big moment
local OBSERVER_MIN, OBSERVER_MAX = 45, 88 -- studs away

local function serverNow()
	return workspace:GetServerTimeNow()
end

local function minutesIn()
	local start = level0:GetAttribute("LevelStart")
	return if typeof(start) == "number" then math.max(1, math.floor((serverNow() - start) / 60)) else 1
end

local PA_GAP = 45 -- seconds between any two PA speech lines (all kinds)
local lastPA = -math.huge

local function circuitLive()
	local state = level0:GetAttribute("ExitState")
	return state == "POWERED" or state == "OPENING" or state == "OPEN"
end

-- Small wall cabinets share the existing world builder's sockets and never occupy walkable floor.
task.spawn(function()
	while not level0:GetAttribute("WorldBuilt") do level0:GetAttributeChangedSignal("WorldBuilt"):Wait() end
	local world = workspace:WaitForChild("Level0World")
	local Kit = require(script.Parent.Level0World.PropKit)
	local folder = Instance.new("Folder")
	folder.Name = "PASpeakers"
	folder.Parent = world
	local function speaker(at)
		local cabinet = Kit.model("PublicAddress", folder)
		local face = Kit.part(cabinet, Vector3.new(2.1, 1.45, .38), at, Color3.fromRGB(151,143,120), Enum.Material.Metal)
		face.Name = "Speaker"
		CollectionService:AddTag(face, "Level0PASpeaker")
		for row = -2, 2 do
			Kit.part(cabinet, Vector3.new(1.55,.07,.05), at * CFrame.new(0,row*.19,-.21), Color3.fromRGB(58,54,43), Enum.Material.Metal)
		end
	end
	for _ = 1, 9 do
		local socket = Placement.wallSpot({width=3, depth=1, height=10, front=4, clear=5, tries=20})
		if socket then speaker(socket * CFrame.new(0,8.5,0)) end
		task.wait()
	end
end)

local function paReady()
	return circuitLive() and serverNow() - lastPA >= PA_GAP
end

local function announce()
	local players = Players:GetPlayers()
	if #players == 0 or not paReady() then
		return
	end
	lastPA = serverNow()
	local line = Lore.PA[rng:NextInteger(1, #Lore.PA)]
	local text = Lore.fill(line, {
		PLAYER = string.upper(players[rng:NextInteger(1, #players)].DisplayName),
		MINUTES = tostring(minutesIn() * (if rng:NextNumber() < 0.3 then rng:NextInteger(7, 60) else 1)),
		TIME = string.format("%d:%02d", rng:NextInteger(1, 12), rng:NextInteger(0, 59)),
		MSECTOR = level0:GetAttribute("MaintenanceSector") or "??",
	})
	pa:FireAllClients(text)
end

-- What's going on that an optional event shouldn't talk over? nil = nothing.
-- ignore: optional set of reasons ({warning = true, blackout = true}) that shouldn't count here.
local function busyWith(ignore)
	if (level0:GetAttribute("LongBlackoutUntil") or 0) > workspace:GetServerTimeNow() then return true end
	local state = level0:GetAttribute("ExitState")
	if state == "OPENING" or state == "OPEN" then
		return "motor"
	end
	for _, monster in CollectionService:GetTagged("ScrapMonster") do
		local mood = monster:GetAttribute("State")
		if mood == "Chase" or mood == "Spot" then
			return "chase"
		end
	end
	local now = serverNow()
	local start, length = level0:GetAttribute("BlackoutStart"), level0:GetAttribute("BlackoutLength")
	if typeof(start) == "number" and typeof(length) == "number" and now > start - 2 and now < start + length + 6 and not (ignore and ignore.blackout) then
		return "blackout"
	end
	local warning = level0:GetAttribute("PowerWarning")
	if typeof(warning) == "number" and warning > now and warning - now < 12 and not (ignore and ignore.warning) then
		return "warning"
	end
	if (level0:GetAttribute("DirectorQuietUntil") or 0) > now and not (ignore and ignore.quiet) then
		return "quiet"
	end
	return nil
end

local events = game.ServerStorage:WaitForChild("Level0Events")
local microphone = Instance.new("BindableFunction")
microphone.Name = "MicrophoneBroadcast"
microphone.OnInvoke = function(text)
	if not paReady() or busyWith() then return false end
	lastPA = serverNow()
	pa:FireAllClients(text)
	return true
end
microphone.Parent = events

local function quietFor(seconds)
	level0:SetAttribute("DirectorQuietUntil", serverNow() + seconds)
end

-- One pending private echo per player. Only accepted interactions feed this memory.
local memories = {}
local visits = {}
local echo = remotes:WaitForChild("ResidualEcho")
local soundsFor = {phone="PhoneRing", hide="DoorCreak", terminal="Typing", anomaly="Footsteps", maintenance="Footsteps"}
events.Objective.Event:Connect(function(kind, player)
	local sound = soundsFor[kind]
	local character = player and player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not sound or not root then return end
	local sector = Lore.sector(root.Position)
	local history = visits[player]
	if not history then history = {sectors={}, hides=0, nextAt=0} visits[player]=history end
	local n = math.min(3, (history.sectors[sector] or 0) + 1)
	history.sectors[sector] = n
	if kind=="hide" then history.hides=math.min(3,history.hides+1) end
	if memories[player] or os.clock()<history.nextAt or busyWith() then return end
	local familiar = (kind=="hide" and history.hides==3) or n==3
	if not familiar and rng:NextNumber()>.25 then return end
	local token = {} memories[player]=token
	local at = root.Position
	history.nextAt = os.clock()+110
	task.delay(rng:NextNumber(7,14),function()
		if memories[player]~=token then return end
		memories[player]=nil
		local hum = character:FindFirstChildOfClass("Humanoid")
		if player.Character~=character or not hum or hum.Health<=0 or not root.Parent or busyWith() then return end
		if character:GetAttribute("Hidden") then return end
		local d=(root.Position-at).Magnitude
		if d>=12 and d<=95 then echo:FireClient(player,sound,at,familiar) end
	end)
end)
Players.PlayerRemoving:Connect(function(player) memories[player]=nil visits[player]=nil end)
events.LevelRestart.Event:Connect(function()
	table.clear(memories)
	table.clear(visits)
end)

local function distortion(seconds)
	level0:SetAttribute("Distortion", serverNow() + seconds)
end

local EVENTS = {}
function EVENTS.PA()
	if not busyWith() then announce() end
end
function EVENTS.Silence()
	level0:SetAttribute("EventSilence", serverNow() + rng:NextNumber(16, 26))
	distortion(30)
end
function EVENTS.Wave()
	-- from somewhere in the level, toward everyone
	local x, z = rng:NextNumber(0, 1250), rng:NextNumber(-350, 950)
	level0:SetAttribute("EventWave", string.format("%.2f,%.1f,%.1f", serverNow() + 0.5, x, z))
	distortion(25)
end
function EVENTS.TimeSkip()
	level0:SetAttribute("EventTimeSkip", serverNow())
	distortion(35)
	task.delay(2.5, function()
		if not busyWith({quiet = true}) then announce() end
	end)
end

----------------------------------------------------------------------
-- The Observer
----------------------------------------------------------------------

local sightParams = RaycastParams.new()
sightParams.FilterType = Enum.RaycastFilterType.Include
sightParams.RespectCanCollide = true

local function peopleInTheLevel()
	local out = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if humanoid and root and humanoid.Health > 0 and root.Position.Y < 100 and not character:GetAttribute("Hidden") then
			table.insert(out, { player = player, root = root })
		end
	end
	return out
end

-- A spot on the floor far along someone's line of sight, roughly where they're heading.
local function observerSpot(root, people)
	sightParams.FilterDescendantsInstances = { workspace:FindFirstChild("Map"), workspace:FindFirstChild("Level0World") }
	local eye = root.Position + Vector3.new(0, 1.8, 0)
	local facing = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	if facing.Magnitude < 0.2 then
		return nil
	end
	for _ = 1, 14 do
		local dir = (CFrame.Angles(0, math.rad(rng:NextNumber(-30, 30)), 0) * facing).Unit
		local distance = rng:NextNumber(OBSERVER_MIN, OBSERVER_MAX)
		if not workspace:Raycast(eye, dir * distance, sightParams) then
			local at = eye + dir * distance
			local floor = Placement.walkable(at.X, at.Z) and Placement.floorAt(at.X, at.Z)
			if floor and Placement.boxClear(CFrame.new(floor + Vector3.new(0, 3.2, 0)), Vector3.new(2.4, 5.4, 2.4)) then
				local clear = true
				for _, other in people do
					if (other.root.Position - floor).Magnitude < 34 then
						clear = false
						break
					end
				end
				if clear then
					return floor
				end
			end
		end
	end
	return nil
end

local function stageObserver()
	local people = peopleInTheLevel()
	if #people == 0 then
		return false
	end
	local who = people[rng:NextInteger(1, #people)]
	local spot = observerSpot(who.root, people)
	if not spot then
		return false
	end
	local seconds = rng:NextNumber(6, 11)
	if #people > 1 and rng:NextNumber() < 0.35 then
		observerRemote:FireAllClients("appear", spot, seconds)
	else
		observerRemote:FireClient(who.player, "appear", spot, seconds)
	end
	return true
end

function EVENTS.Observer()
	stageObserver()
end

level0:GetAttributeChangedSignal("ForceEvent"):Connect(function()
	local name = level0:GetAttribute("ForceEvent")
	if typeof(name) == "string" and EVENTS[name] then
		level0:SetAttribute("ForceEvent", nil)
		if (level0:GetAttribute("LongBlackoutUntil") or 0) <= workspace:GetServerTimeNow() then EVENTS[name]() end
	end
end)

task.spawn(function()
	task.wait(rng:NextNumber(150, 240))
	while true do
		if #Players:GetPlayers() > 0 then
			local waited = 0
			while busyWith() and waited < 60 do -- hold the announcement for a clear moment
				task.wait(5)
				waited += 5
			end
			if not busyWith() and paReady() then
				announce()
			end
		end
		task.wait(rng:NextNumber(240, 480))
	end
end)

task.spawn(function()
	task.wait(rng:NextNumber(240, 420))
	while true do
		if #Players:GetPlayers() > 0 and not busyWith() and rng:NextNumber() < 0.65 then
			local pool = { "Silence", "Wave", "Wave", "TimeSkip" }
			EVENTS[pool[rng:NextInteger(1, #pool)]]()
			quietFor(QUIET_AFTER_EVENT)
		end
		task.wait(rng:NextNumber(300, 600))
	end
end)

task.spawn(function()
	task.wait(rng:NextNumber(200, 320))
	while true do
		if #Players:GetPlayers() > 0 and not busyWith() and rng:NextNumber() < 0.55 and stageObserver() then
			quietFor(QUIET_AFTER_EVENT / 2)
		end
		task.wait(rng:NextNumber(220, 460))
	end
end)

----------------------------------------------------------------------
-- Power-related PA, and the one that is only for you
-- (never the door code, never the exit, never directions: lines live in Lore)
----------------------------------------------------------------------

local function pick(list)
	return list[rng:NextInteger(1, #list)]
end

-- 1. A power warning is raised: sometimes the building says so. It may talk over the "warning"
--    window (that is the point) but not over a motor, a chase, a blackout or a quiet stretch.
level0:GetAttributeChangedSignal("PowerWarning"):Connect(function()
	local warning = level0:GetAttribute("PowerWarning")
	if typeof(warning) ~= "number" or warning <= serverNow() or rng:NextNumber() > 0.4 then
		return
	end
	if #Players:GetPlayers() == 0 or not paReady() or busyWith({ warning = true }) then
		return
	end
	lastPA = serverNow()
	pa:FireAllClients(pick(Lore.PowerNotices))
end)

-- 2. A few seconds after a blackout ends, sometimes a crackly line.
local blackoutToken = 0
local function watchBlackout()
	local start, length = level0:GetAttribute("BlackoutStart"), level0:GetAttribute("BlackoutLength")
	if typeof(start) ~= "number" or typeof(length) ~= "number" then
		return
	end
	local wait = start + length - serverNow()
	if wait < -1 then
		return
	end
	blackoutToken += 1
	local mine = blackoutToken
	task.delay(math.max(wait, 0) + rng:NextNumber(3, 6), function()
		if mine ~= blackoutToken or rng:NextNumber() > 0.3 then
			return
		end
		-- a new blackout may have begun meanwhile: busyWith({warning = true}) still catches that
		local s, l = level0:GetAttribute("BlackoutStart"), level0:GetAttribute("BlackoutLength")
		if typeof(s) == "number" and typeof(l) == "number" and serverNow() < s + l then
			return
		end
		if #Players:GetPlayers() == 0 or not paReady() or busyWith({ blackout = true, warning = true }) then
			return
		end
		lastPA = serverNow()
		pa:FireAllClients(pick(Lore.PowerBack))
	end)
end
level0:GetAttributeChangedSignal("BlackoutStart"):Connect(function()
	task.defer(watchBlackout) -- let BlackoutLength settle if it is set in the same step
end)

-- 3. Rarely, to one person only, when Sanity is low: something impossible about a nearby room.
local lowSanityNext = {} -- [Player] = earliest server time for their next line
task.spawn(function()
	while true do
		task.wait(rng:NextNumber(15, 30))
		local sanity = level0:GetAttribute("Sanity")
		if typeof(sanity) == "number" and sanity <= 35 and rng:NextNumber() < 0.12 and paReady() and not busyWith() then
			local now = serverNow()
			local options = {}
			for _, person in peopleInTheLevel() do
				if now >= (lowSanityNext[person.player] or 0) then
					table.insert(options, person.player)
				end
			end
			if #options > 0 then
				local player = options[rng:NextInteger(1, #options)]
				lowSanityNext[player] = now + rng:NextNumber(240, 360)
				lastPA = now
				pa:FireClient(player, pick(Lore.LowSanityPA))
			end
		end
	end
end)

Players.PlayerRemoving:Connect(function(player)
	lowSanityNext[player] = nil
end)
