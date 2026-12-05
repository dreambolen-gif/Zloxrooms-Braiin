-- Receives owner-console effects aimed at this player (hallucinations and music).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local level0 = ReplicatedStorage:WaitForChild("Level0")
local sounds = level0:WaitForChild("Sounds")
local troll = ReplicatedStorage:WaitForChild("Level0Entities"):WaitForChild("Troll")
local MUSIC = { Music = true, ChaseMusic = true, Drone = true, Heartbeat = true, WhisperLoop = true, EerieBreath = true }
local playing, n = nil, 0
troll.OnClientEvent:Connect(function(kind, arg)
	if kind == "halluc" and typeof(arg) == "string" then
		n += 1
		level0:SetAttribute("DebugHallucination", arg .. "#troll" .. n)
	elseif kind == "music" and MUSIC[arg] and sounds:FindFirstChild(arg) then
		if playing then playing:Destroy() end
		playing = sounds[arg]:Clone()
		playing.Looped = true
		playing.Volume = 0.8
		playing.Parent = SoundService
		playing:Play()
		local mine = playing
		task.delay(75, function() if playing == mine then mine:Destroy(); playing = nil end end)
	elseif kind == "stopmusic" and playing then
		playing:Destroy()
		playing = nil
	end
end)
