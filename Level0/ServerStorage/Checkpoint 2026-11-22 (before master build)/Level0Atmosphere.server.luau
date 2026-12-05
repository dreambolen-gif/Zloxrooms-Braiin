-- Level 0 atmosphere (server): the strange things that happen to everyone at once.
--   * Announcements over speakers that aren't there (Remotes.PA), every few minutes.
--   * Rare level-wide events, synchronised through attributes on ReplicatedStorage.Level0:
--       EventSilence = server time it ends: the hum and the music just stop
--       EventWave    = "startTime,x,z": a wave of dying lights sweeps out from somewhere
--       EventTimeSkip = server time: every clock jumps, the camcorder loses minutes
--     and while one runs, "Distortion" (server time it ends) makes hallucinations - false
--     teammates especially - more likely.
-- Testing: set ReplicatedStorage.Level0's "ForceEvent" attribute to PA / Silence / Wave / TimeSkip.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local level0 = ReplicatedStorage:WaitForChild("Level0")
local Lore = require(level0:WaitForChild("Lore"))
local pa = level0:WaitForChild("Remotes"):WaitForChild("PA")
local rng = Random.new()

local function serverNow()
	return workspace:GetServerTimeNow()
end

local function minutesIn()
	local start = level0:GetAttribute("LevelStart")
	return if typeof(start) == "number" then math.max(1, math.floor((serverNow() - start) / 60)) else 1
end

local function announce()
	local players = Players:GetPlayers()
	if #players == 0 then
		return
	end
	local line = Lore.PA[rng:NextInteger(1, #Lore.PA)]
	local text = Lore.fill(line, {
		PLAYER = string.upper(players[rng:NextInteger(1, #players)].DisplayName),
		MINUTES = tostring(minutesIn() * (if rng:NextNumber() < 0.3 then rng:NextInteger(7, 60) else 1)),
		TIME = string.format("%d:%02d", rng:NextInteger(1, 12), rng:NextInteger(0, 59)),
		MSECTOR = level0:GetAttribute("MaintenanceSector") or "??",
	})
	pa:FireAllClients(text)
end

local function distortion(seconds)
	level0:SetAttribute("Distortion", serverNow() + seconds)
end

local EVENTS = {}
function EVENTS.PA()
	announce()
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
	task.delay(2.5, announce)
end

level0:GetAttributeChangedSignal("ForceEvent"):Connect(function()
	local name = level0:GetAttribute("ForceEvent")
	if typeof(name) == "string" and EVENTS[name] then
		level0:SetAttribute("ForceEvent", nil)
		EVENTS[name]()
	end
end)

task.spawn(function()
	task.wait(rng:NextNumber(150, 240))
	while true do
		if #Players:GetPlayers() > 0 then
			announce()
		end
		task.wait(rng:NextNumber(240, 480))
	end
end)

task.spawn(function()
	task.wait(rng:NextNumber(240, 420))
	while true do
		if #Players:GetPlayers() > 0 and rng:NextNumber() < 0.65 then
			local pool = { "Silence", "Wave", "Wave", "TimeSkip" }
			EVENTS[pool[rng:NextInteger(1, #pool)]]()
		end
		task.wait(rng:NextNumber(300, 600))
	end
end)
