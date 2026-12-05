-- The Facility Archive's server side. Articles live in ServerStorage; a client only ever receives
-- what its player has unlocked. Unlocks come from the Level 0 journal, which this script reads and
-- never writes, so nothing a client sends can award a discovery.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Data = require(ServerStorage:WaitForChild("LobbyWikiData"))
local remotes = ReplicatedStorage:WaitForChild("Lobby"):WaitForChild("Remotes")

local remote = remotes:FindFirstChild("Wiki")
if not remote then
	remote = Instance.new("RemoteFunction")
	remote.Name = "Wiki"
	remote.Parent = remotes
end

local MAX_QUERY = 40
local RATE_WINDOW, RATE_LIMIT = 5, 24

local byId = {}
for _, entry in Data.Entries do
	byId[entry.id] = entry
end

local journal = nil
pcall(function()
	journal = DataStoreService:GetDataStore("Level0Journal_v1")
end)

local states = {} -- [player] = { found = set, count = n, loaded = bool, times = {} }

local function loadFound(player, state)
	if not journal then
		state.loaded = true
		return
	end
	for attempt = 1, 3 do
		local ok, value = pcall(function()
			return journal:GetAsync("u_" .. player.UserId)
		end)
		if ok then
			if type(value) == "table" and type(value.found) == "table" then
				for _, id in value.found do
					if type(id) == "string" and #id <= 16 and not state.found[id] then
						state.found[id] = true
						state.count += 1
					end
				end
			end
			break
		end
		task.wait(attempt)
	end
	state.loaded = true
end

local function stateOf(player)
	local state = states[player]
	if not state then
		state = { found = {}, count = 0, loaded = false, times = {} }
		states[player] = state
		task.spawn(loadFound, player, state)
	end
	return state
end

Players.PlayerAdded:Connect(stateOf)
for _, player in Players:GetPlayers() do
	stateOf(player)
end
Players.PlayerRemoving:Connect(function(player)
	states[player] = nil
end)

local function unlocked(entry, state)
	local need = entry.need
	if not need then
		return true
	end
	if need.sealed then
		return false
	end
	if need.found and state.count < need.found then
		return false
	end
	for _, id in need.ids or {} do
		if not state.found[id] then
			return false
		end
	end
	return true
end

local function rowFor(entry, state)
	if unlocked(entry, state) then
		return {
			id = entry.id,
			title = entry.title,
			category = entry.category,
			status = entry.status,
			summary = entry.summary,
			discovered = entry.spoiler == true,
		}
	end
	return { title = "[SEALED RECORD]", category = entry.category, status = "sealed", summary = entry.hint or "Not yet recovered.", locked = true }
end

local function index(state)
	local rows, open, sealed = {}, 0, 0
	for _, entry in Data.Entries do
		table.insert(rows, rowFor(entry, state))
		if entry.need then
			if unlocked(entry, state) then
				open += 1
			else
				sealed += 1
			end
		end
	end
	return { ok = true, categories = Data.Categories, rows = rows, found = state.count, unsealed = open, sealed = sealed, loaded = state.loaded }
end

local function article(entry, state)
	if not entry or not unlocked(entry, state) then
		return { ok = false }
	end
	local related = {}
	for _, id in entry.related or {} do
		local other = byId[id]
		if other and unlocked(other, state) then
			table.insert(related, { id = other.id, title = other.title })
		end
	end
	return { ok = true, id = entry.id, title = entry.title, category = entry.category, status = entry.status, text = entry.text, sources = entry.sources, updated = entry.updated, related = related }
end

local function search(query, state)
	local clean = string.lower(query):gsub("[^%w%s%-:]", " "):sub(1, MAX_QUERY)
	local words = {}
	for word in clean:gmatch("[%w%-:]+") do
		table.insert(words, word)
		if #words >= 5 then
			break
		end
	end
	if #words == 0 then
		return { ok = true, rows = {} }
	end
	local scored = {}
	for _, entry in Data.Entries do
		if unlocked(entry, state) then
			local title, body = string.lower(entry.title), string.lower(entry.summary .. " " .. entry.text)
			local score = 0
			for _, word in words do
				if title:find(word, 1, true) then
					score += 5
				elseif body:find(word, 1, true) then
					score += 1
				else
					score = -1
					break
				end
			end
			if score > 0 then
				table.insert(scored, { score = score, row = rowFor(entry, state) })
			end
		end
	end
	table.sort(scored, function(a, b)
		return a.score > b.score
	end)
	local rows = {}
	for i = 1, math.min(#scored, 18) do
		rows[i] = scored[i].row
	end
	return { ok = true, rows = rows }
end

remote.OnServerInvoke = function(player, action, value)
	local state = stateOf(player)
	local now = os.clock()
	local times = state.times
	while times[1] and now - times[1] > RATE_WINDOW do
		table.remove(times, 1)
	end
	if #times >= RATE_LIMIT then
		return { ok = false, busy = true }
	end
	table.insert(times, now)

	-- Studio test only: answer as a brand-new player with no discoveries
	if RunService:IsStudio() and player:GetAttribute("WikiTestFresh") == true then
		state = { found = {}, count = 0, loaded = true, times = times }
	end

	if action == "index" then
		local waited = os.clock()
		while not state.loaded and os.clock() - waited < 4 do
			task.wait(0.1)
		end
		return index(state)
	elseif action == "entry" and type(value) == "string" and #value <= 32 then
		return article(byId[value], state)
	elseif action == "search" and type(value) == "string" and #value <= MAX_QUERY * 2 then
		return search(value, state)
	end
	return { ok = false }
end
