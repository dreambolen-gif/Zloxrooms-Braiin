-- Lives (server)
--
-- Every player gets Config.StartingLives (8). Each death costs exactly one life: deaths are
-- counted once per character, so one death can never take two lives. With lives left you
-- respawn after Players.RespawnTime; with none you become a spectator. If everyone is out of
-- lives the tape ends: after Config.GameOverDelay seconds the whole level restarts (lives,
-- sanity, blackouts and the monster all reset).
-- Outrunning the monster Config.EscapesForLife times earns a life back (at most one per
-- Config.LifeRewardCooldown, never above Config.MaxLives). Other systems can award a life with
-- ServerStorage.Level0Events.GrantLife:Fire(player, reason).
-- Lives are remembered per UserId for the server's lifetime, so leaving and rejoining doesn't
-- reset them. Clients read the player attributes Lives / MaxLives / Spectating and
-- ReplicatedStorage.Level0's GameOverAt / RestartAt.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local level0 = ReplicatedStorage:WaitForChild("Level0")
local Config = require(level0:WaitForChild("Config"))
local noticeRemote = level0:WaitForChild("Remotes"):WaitForChild("Notice")
local events = ServerStorage:WaitForChild("Level0Events")

Players.CharacterAutoLoads = false

local records = {} -- [userId] = { lives, escapes, lastReward }
local deathHandled = setmetatable({}, { __mode = "k" }) -- [character] = true
local pending = {} -- [Player] = true while a respawn is scheduled
local gameOver = false
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local StoryTransfer = require(script.Parent:WaitForChild("StoryTransfer"))

local dispatch = Instance.new("RemoteEvent")
dispatch.Name = "ReturnToDispatch"
local returning = {}
local function dispatchFailed(player)
	returning[player] = nil
	if player.Parent == Players then
		noticeRemote:FireClient(player, "Exit", "TRANSFER FAILED", "You can stay for the rewind.", 3)
		dispatch:FireClient(player, "Return failed")
	end
end
dispatch.OnServerEvent:Connect(function(player)
	if returning[player] or not gameOver then return end
	if RunService:IsStudio() then
		dispatch:FireClient(player, "Studio preview")
		return
	end
	returning[player] = true
	local ok = pcall(StoryTransfer.dispatch, TeleportService, function() return Instance.new("TeleportOptions") end, Config.DispatchPlaceId, player)
	if not ok then dispatchFailed(player) end
end)
TeleportService.TeleportInitFailed:Connect(function(player, _, _, placeId)
	if placeId == Config.DispatchPlaceId and returning[player] then dispatchFailed(player) end
end)
Players.PlayerRemoving:Connect(function(player) returning[player] = nil end)
dispatch.Parent = level0:WaitForChild("Remotes")

local function serverNow()
	return workspace:GetServerTimeNow()
end

local function record(player)
	local r = records[player.UserId]
	if not r then
		r = { lives = Config.StartingLives, escapes = 0, lastReward = -math.huge }
		records[player.UserId] = r
	end
	return r
end

local function publish(player)
	local r = record(player)
	player:SetAttribute("MaxLives", Config.MaxLives)
	player:SetAttribute("Lives", r.lives)
	player:SetAttribute("Spectating", r.lives <= 0)
end

local function notify(player, kind, title, sub)
	if player.Parent then
		noticeRemote:FireClient(player, kind, title, sub)
	end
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
		r.lives = Config.StartingLives
		r.escapes = 0
		r.lastReward = -math.huge
	end
	gameOver = false
	level0:SetAttribute("GameOverAt", nil)
	level0:SetAttribute("RestartAt", serverNow())
	events.LevelRestart:Fire()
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
	level0:SetAttribute("GameOverAt", serverNow())
	task.delay(Config.GameOverDelay, restartLevel)
end

local function onDied(player, character)
	if deathHandled[character] then
		return
	end
	deathHandled[character] = true
	local r = record(player)
	r.lives = math.max(0, r.lives - 1)
	publish(player)
	events.PlayerDied:Fire(player, r.lives)
	if r.lives > 0 then
		pending[player] = true
		task.delay(Players.RespawnTime, function()
			-- (an admin command may have respawned them already)
			if pending[player] and (player.Character == character or player.Character == nil) then
				spawnPlayer(player)
			end
			pending[player] = nil
		end)
	else
		notify(player, "OutOfLives")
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
end

Players.PlayerAdded:Connect(onPlayer)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayer, player)
end
Players.PlayerRemoving:Connect(function(player)
	pending[player] = nil
	task.defer(checkGameOver) -- the ones still here may all be out of lives
end)

-- Safety net: a character that vanished without dying (fell out of the world, removed by
-- something) gets a free respawn; one that died without the event being seen loses its life.
task.spawn(function()
	while true do
		task.wait(2)
		if not gameOver then
			for _, player in Players:GetPlayers() do
				if not pending[player] and record(player).lives > 0 then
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

-- Outrunning the monster
events.Escaped.Event:Connect(function(player, seconds)
	if typeof(player) ~= "Instance" or not player:IsA("Player") or not player.Parent then
		return
	end
	local r = record(player)
	r.escapes += 1
	if r.escapes % Config.EscapesForLife == 0 and r.lives > 0 and r.lives < Config.MaxLives and os.clock() - r.lastReward > Config.LifeRewardCooldown then
		r.lives += 1
		r.lastReward = os.clock()
		publish(player)
		notify(player, "LifeGained", "+1 LIFE", "you've outrun it " .. r.escapes .. " times")
	else
		notify(player, "Escaped", "IT LOST YOU", if seconds and seconds > 12 then "keep moving. quietly." else "keep moving.")
	end
end)

-- Rewards from objectives and discoveries. Returns true only if a life was really added, so a
-- reward that must not be wasted (the spare tape) can ask first with TryGrantLife:Invoke.
local function grantLife(player, reason)
	if typeof(player) ~= "Instance" or not player:IsA("Player") or not player.Parent then
		return false
	end
	local r = record(player)
	if r.lives > 0 and r.lives < Config.MaxLives then
		r.lives += 1
		publish(player)
		notify(player, "LifeGained", "+1 LIFE", if typeof(reason) == "string" then reason else nil)
		return true
	end
	return false
end
events.GrantLife.Event:Connect(grantLife)
local tryGrantLife = events:FindFirstChild("TryGrantLife")
if tryGrantLife and tryGrantLife:IsA("BindableFunction") then
	tryGrantLife.OnInvoke = grantLife
end
