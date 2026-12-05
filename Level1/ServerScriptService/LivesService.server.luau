-- Lives (server), Level 1. Same rules as Level 0's LivesService.
--
-- Players arrive from Level 0 with their remaining lives in the join data
-- (TeleportData = { fromLevel = 0, lives = { [tostring(userId)] = n } }) and start with that many,
-- clamped 0..MAX_LIVES (MAX_LIVES when it's missing or invalid, e.g. joining directly).
-- Each death costs exactly one life (counted once per character). With lives left you respawn
-- after Players.RespawnTime (StoryDirector still sends you back into the tunnel during the chase);
-- with none you spectate. If everyone is out, the tape ends: after GAME_OVER_DELAY seconds everyone
-- gets MAX_LIVES back and respawns (the story carries on where it was).
-- Lives are remembered per UserId for the server's lifetime, so rejoining doesn't reset them.
-- Clients read the player attributes Lives / MaxLives / Spectating and ReplicatedStorage.Story's
-- LivesGameOverAt / LivesRestartAt (LivesClient shows them).
-- Studio testing: give this script a number attribute StudioArrivingLives to fake the lives a
-- player arrives with from Level 0 (ignored outside Studio).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local MAX_LIVES = 8
local GAME_OVER_DELAY = 12
local ARRIVAL_GRACE = 15 -- a group teleport can take a while to all arrive

local story = ReplicatedStorage:WaitForChild("Story")

Players.CharacterAutoLoads = false

local records = {} -- [userId] = { lives }
local deathHandled = setmetatable({}, { __mode = "k" }) -- [character] = true
local pending = {} -- [Player] = true while a respawn is scheduled
local gameOver = false

local function serverNow()
	return workspace:GetServerTimeNow()
end

-- The lives this player brought from Level 0.
local function arrivingLives(player)
	local data
	local studioLives = script:GetAttribute("StudioArrivingLives")
	if RunService:IsStudio() and typeof(studioLives) == "number" then
		data = { fromLevel = 0, lives = { [tostring(player.UserId)] = studioLives } }
	else
		local ok, join = pcall(function()
			return player:GetJoinData()
		end)
		if not ok or typeof(join) ~= "table" then
			return MAX_LIVES
		end
		-- only teleports from inside this game carry lives
		if join.SourceGameId ~= nil and join.SourceGameId ~= game.GameId then
			return MAX_LIVES
		end
		data = join.TeleportData
	end
	local lives = nil
	if typeof(data) == "table" and typeof(data.lives) == "table" then
		lives = data.lives[tostring(player.UserId)]
		if lives == nil then
			lives = data.lives[player.UserId]
		end
	end
	if typeof(lives) ~= "number" or lives ~= lives then
		return MAX_LIVES
	end
	return math.clamp(math.floor(lives + 0.5), 0, MAX_LIVES)
end

local function record(player)
	local r = records[player.UserId]
	if not r then
		r = { lives = arrivingLives(player) }
		records[player.UserId] = r
	end
	return r
end

local function publish(player)
	local r = record(player)
	player:SetAttribute("MaxLives", MAX_LIVES)
	player:SetAttribute("Lives", r.lives)
	player:SetAttribute("Spectating", r.lives <= 0)
end

local function spawnPlayer(player)
	pending[player] = nil
	if gameOver or not player.Parent then
		return
	end
	if record(player).lives <= 0 then
		publish(player)
		return
	end
	local ok, err = pcall(function()
		player:LoadCharacter()
	end)
	if not ok then
		warn("[Lives] LoadCharacter failed for " .. player.Name .. ": " .. tostring(err))
	end
end

local function restartLevel()
	for _, r in records do
		r.lives = MAX_LIVES
	end
	gameOver = false
	story:SetAttribute("LivesGameOverAt", nil)
	story:SetAttribute("LivesRestartAt", serverNow())
	for _, player in Players:GetPlayers() do
		publish(player)
		spawnPlayer(player)
	end
end

local function checkGameOver()
	if gameOver then
		return
	end
	local players = Players:GetPlayers()
	if #players == 0 then
		return
	end
	for _, player in players do
		if record(player).lives > 0 then
			return
		end
	end
	gameOver = true
	story:SetAttribute("LivesGameOverAt", serverNow())
	task.delay(GAME_OVER_DELAY, restartLevel)
end

local function onDied(player, character)
	if deathHandled[character] then
		return
	end
	deathHandled[character] = true
	local r = record(player)
	r.lives = math.max(0, r.lives - 1)
	publish(player)
	if r.lives > 0 then
		pending[player] = true
		task.delay(Players.RespawnTime, function()
			if pending[player] and (player.Character == character or player.Character == nil) then
				spawnPlayer(player)
			end
			pending[player] = nil
		end)
	else
		checkGameOver()
	end
end

local function onCharacter(player, character)
	pending[player] = nil
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid then
		return
	end
	humanoid.Died:Connect(function()
		onDied(player, character)
	end)
end

local function onPlayer(player)
	publish(player)
	player.CharacterAdded:Connect(function(character)
		onCharacter(player, character)
	end)
	if player.Character then
		task.spawn(onCharacter, player, player.Character)
	else
		spawnPlayer(player)
	end
	if record(player).lives <= 0 then
		-- arrived out of lives: spectate; if nobody who's still coming has any, the tape ends
		task.delay(ARRIVAL_GRACE, checkGameOver)
	end
end

Players.PlayerAdded:Connect(onPlayer)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayer, player)
end
Players.PlayerRemoving:Connect(function(player)
	pending[player] = nil
	task.defer(checkGameOver) -- the ones still here may all be out of lives
end)

-- Safety net: a character that vanished without dying gets a free respawn; one that died
-- without the event being seen loses its life.
task.spawn(function()
	while true do
		task.wait(2)
		if not gameOver then
			for _, player in Players:GetPlayers() do
				if not pending[player] and record(player).lives > 0 and not player:GetAttribute("Escaped") then
					local character = player.Character
					local humanoid = character and character:FindFirstChildOfClass("Humanoid")
					if character and humanoid and humanoid.Health <= 0 then
						onDied(player, character)
					elseif not character or not character.Parent or not character:FindFirstChild("HumanoidRootPart") then
						spawnPlayer(player)
					end
				end
			end
		end
	end
end)
