-- Discoveries, the journal, and optional objectives (server)
--
-- Journal: every note, document, photograph, cassette or odd object you pick up goes in your
-- journal (J, or the JOURNAL button on touch screens). Teammates within SHARE_RADIUS studs of
-- the find get it too, so exploring together pays off. The all-time journal is saved
-- (DataStore "Level0Journal_v1", merged, never overwritten), so rare finds carry over between
-- runs; "this run" starts over when the tape is rewound. LIFE_FOR_FINDS finds in one run earn a
-- life (once per run).
-- Objectives: three optional ones per run, picked from Lore.Objectives. Each one completed
-- restores some sanity for everyone; all three gives everyone still standing a life.
-- Other server scripts report progress with Level0Events.Objective:Fire(kind, player).
-- Clients read ReplicatedStorage.Level0's "Objectives" attribute (JSON) and Remotes.Journal.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local level0 = ReplicatedStorage:WaitForChild("Level0")
local Lore = require(level0:WaitForChild("Lore"))
local remotes = level0:WaitForChild("Remotes")
local events = ServerStorage:WaitForChild("Level0Events")

local SHARE_RADIUS = 40
local LIFE_FOR_FINDS = 5
local OBJECTIVE_SANITY = 12

local store = nil
pcall(function()
	store = DataStoreService:GetDataStore("Level0Journal_v1")
end)

local journals = {} -- [Player] = { all, run, dirty, lifeGiven, loaded }
local teamFound = {} -- [entryId] = true (this run, anyone)

local function serverNow()
	return workspace:GetServerTimeNow()
end

local function list(set)
	local out = {}
	for id in set do
		table.insert(out, id)
	end
	return out
end

local function sync(player)
	local j = journals[player]
	if j then
		remotes.Journal:FireClient(player, "sync", { all = list(j.all), run = list(j.run), total = #Lore.Order })
	end
end

----------------------------------------------------------------------
-- Saving
----------------------------------------------------------------------

local function key(player)
	return "u_" .. player.UserId
end

local function load(player)
	local j = journals[player]
	if not store or not j then
		return
	end
	for attempt = 1, 3 do
		local ok, data = pcall(function()
			return store:GetAsync(key(player))
		end)
		if ok then
			if typeof(data) == "table" and typeof(data.found) == "table" then
				for _, id in data.found do
					if Lore.Entries[id] then
						j.all[id] = true
					end
				end
			end
			j.loaded = true
			sync(player)
			return
		end
		task.wait(attempt * 1.5)
	end
	warn("[Level0Discovery] couldn't load the journal for " .. player.Name .. " (playing on without it)")
end

local function save(player)
	local j = journals[player]
	if not store or not j or not j.dirty then
		return
	end
	local found = list(j.all)
	local ok, err = pcall(function()
		store:UpdateAsync(key(player), function(old)
			local merged = {}
			if typeof(old) == "table" and typeof(old.found) == "table" then
				for _, id in old.found do
					if typeof(id) == "string" then
						merged[id] = true
					end
				end
			end
			for _, id in found do
				merged[id] = true
			end
			return { v = 1, found = list(merged) }
		end)
	end)
	if ok then
		j.dirty = false
	elseif not RunService:IsStudio() then
		warn("[Level0Discovery] journal save failed for " .. player.Name .. ": " .. tostring(err))
	end
end

Players.PlayerAdded:Connect(function(player)
	journals[player] = { all = {}, run = {}, dirty = false, lifeGiven = false, loaded = false }
	task.spawn(load, player)
	task.delay(3, sync, player)
end)
for _, player in Players:GetPlayers() do
	journals[player] = { all = {}, run = {}, dirty = false, lifeGiven = false, loaded = false }
	task.spawn(load, player)
end
Players.PlayerRemoving:Connect(function(player)
	save(player)
	journals[player] = nil
end)
game:BindToClose(function()
	local pending = 0
	for player in journals do
		pending += 1
		task.spawn(function()
			save(player)
			pending -= 1
		end)
	end
	local started = os.clock()
	while pending > 0 and os.clock() - started < 20 do
		task.wait(0.2)
	end
end)
task.spawn(function()
	while true do
		task.wait(90)
		for player in journals do
			task.spawn(save, player)
		end
	end
end)

----------------------------------------------------------------------
-- Objectives
----------------------------------------------------------------------

local POOL = { "terminal", "documents", "maintenance", "anomaly", "phone", "blackout", "escape", "water", "together" }
local active = {}
local rng = Random.new()

local function publish()
	level0:SetAttribute("Objectives", HttpService:JSONEncode(active))
end

local function pick()
	local candidates = {}
	for _, id in POOL do
		if id ~= "together" or #Players:GetPlayers() >= 2 then
			if id ~= "maintenance" or level0:GetAttribute("MaintenanceSector") then
				table.insert(candidates, id)
			end
		end
	end
	for i = #candidates, 2, -1 do
		local j = rng:NextInteger(1, i)
		candidates[i], candidates[j] = candidates[j], candidates[i]
	end
	active = {}
	for i = 1, math.min(3, #candidates) do
		table.insert(active, { id = candidates[i], text = Lore.Objectives[candidates[i]], done = false })
	end
	publish()
end

local function livingPlayers()
	local out = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if humanoid and root and humanoid.Health > 0 then
			table.insert(out, { player = player, root = root })
		end
	end
	return out
end

local function complete(kind)
	for _, o in active do
		if o.id == kind and not o.done then
			o.done = true
			publish()
			remotes.Notice:FireAllClients("Objective", "OBJECTIVE COMPLETE", string.lower(o.text), 3)
			events.SanityDelta:Fire(OBJECTIVE_SANITY)
			local all = true
			for _, other in active do
				if not other.done then
					all = false
				end
			end
			if all then
				remotes.Notice:FireAllClients("Objective", "ALL OBJECTIVES COMPLETE", "everyone still standing earns a life", 3.5)
				for _, living in livingPlayers() do
					events.GrantLife:Fire(living.player, "all objectives complete")
				end
			end
			return
		end
	end
end

events.Objective.Event:Connect(function(kind)
	if typeof(kind) == "string" then
		complete(kind)
	end
end)
events.Escaped.Event:Connect(function()
	complete("escape")
end)

-- Survive a blackout: one ends with nobody caught while the lights were out.
local lastDeath = -math.huge
events.PlayerDied.Event:Connect(function()
	lastDeath = serverNow()
end)
task.spawn(function()
	local handled = nil
	while true do
		task.wait(1)
		local start, length = level0:GetAttribute("BlackoutStart"), level0:GetAttribute("BlackoutLength")
		if typeof(start) == "number" and typeof(length) == "number" and start ~= handled and serverNow() > start + length then
			handled = start
			if lastDeath < start and #livingPlayers() > 0 then
				complete("blackout")
			end
		end
	end
end)

-- Stay together: every living player within 45 studs of the group for 30 seconds.
task.spawn(function()
	local together = 0
	while true do
		task.wait(1)
		local living = livingPlayers()
		if #living >= 2 then
			local center = Vector3.zero
			for _, l in living do
				center += l.root.Position
			end
			center /= #living
			local close = true
			for _, l in living do
				if (l.root.Position - center).Magnitude > 45 then
					close = false
				end
			end
			together = if close then together + 1 else 0
			if together >= 30 then
				complete("together")
				together = 0
			end
		else
			together = 0
		end
	end
end)

----------------------------------------------------------------------
-- Finding things
----------------------------------------------------------------------

local function give(player, id, sharedBy)
	local j = journals[player]
	if not j then
		return false
	end
	local newRun = not j.run[id]
	local newAll = not j.all[id]
	j.run[id] = true
	if newAll then
		j.all[id] = true
		j.dirty = true
	end
	remotes.Journal:FireClient(player, "found", id, { new = newAll, newRun = newRun, sharedBy = sharedBy })
	if newRun and not j.lifeGiven then
		local count = 0
		for _ in j.run do
			count += 1
		end
		if count >= LIFE_FOR_FINDS then
			j.lifeGiven = true
			events.GrantLife:Fire(player, LIFE_FOR_FINDS .. " discoveries pieced together")
		end
	end
	return newRun
end

events.Discovered.Event:Connect(function(player, id, position)
	if typeof(id) ~= "string" or not Lore.Entries[id] or not journals[player] then
		return
	end
	give(player, id, nil)
	if typeof(position) == "Vector3" then
		for _, living in livingPlayers() do
			if living.player ~= player and (living.root.Position - position).Magnitude <= SHARE_RADIUS then
				give(living.player, id, player.DisplayName)
			end
		end
	end
	if not teamFound[id] then
		teamFound[id] = true
		if Lore.Entries[id].kind == "NOTE" then events.SanityDelta:Fire(3) end
		local count = 0
		for _ in teamFound do
			count += 1
		end
		if count >= 3 then
			complete("documents")
		end
	end
end)

-- Other server scripts can ask whether someone has found something this run (the ROOM 0 door).
events.HasFound.OnInvoke = function(player, id)
	local j = journals[player]
	return j ~= nil and j.run[id] == true
end

-- "Stay together" needs two people. If the group shrinks to one before it's done, swap it for
-- something a lone survivor can still do, so the all-objectives reward never becomes impossible.
local function soloCheck(leaving)
	local present = 0
	for _, other in Players:GetPlayers() do
		if other ~= leaving and (other:GetAttribute("Lives") or 1) > 0 then
			present += 1
		end
	end
	if present >= 2 then
		return
	end
	for index, o in active do
		if o.id == "together" and not o.done then
			local candidates = {}
			for _, id in POOL do
				local taken = id == "together" or (id == "maintenance" and not level0:GetAttribute("MaintenanceSector"))
				for _, other in active do
					if other.id == id then
						taken = true
					end
				end
				if not taken then
					table.insert(candidates, id)
				end
			end
			if #candidates > 0 then
				local id = candidates[rng:NextInteger(1, #candidates)]
				active[index] = { id = id, text = Lore.Objectives[id], done = false }
				publish()
				if present > 0 then
					remotes.Notice:FireAllClients("Objective", "OBJECTIVE CHANGED", string.lower(Lore.Objectives[id]), 3)
				end
			end
			return
		end
	end
end
Players.PlayerRemoving:Connect(soloCheck)
events.PlayerDied.Event:Connect(function()
	task.defer(soloCheck) -- someone out of lives can't stay together with anyone either
end)

-- A rewound tape starts a new run: new objectives, an empty "this run" page.
events.LevelRestart.Event:Connect(function()
	table.clear(teamFound)
	for player, j in journals do
		j.run = {}
		j.lifeGiven = false
		sync(player)
	end
	pick()
end)

task.delay(4, pick) -- after the world (and the maintenance room) exists
