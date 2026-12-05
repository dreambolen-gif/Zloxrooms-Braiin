-- Plays the ambient liminal music globally when the game starts,
-- and keeps it playing for every player that spawns in.

local Players = game:GetService("Players")

local function getMusic()
	return workspace:FindFirstChild("Liminal Space Creepy Music")
end

local function startMusic()
	local music = getMusic()
	if music and music:IsA("Sound") and not music.Playing then
		music:Play()
	end
end

-- Start the music as soon as the game is running
startMusic()

-- Also (re)start it whenever a player spawns, so late joiners
-- and respawns always have the ambience playing
local function onCharacterAdded(character)
	task.defer(startMusic)
end

local function onPlayerAdded(player)
	player.CharacterAdded:Connect(onCharacterAdded)
	if player.Character then
		onCharacterAdded(player.Character)
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in ipairs(Players:GetPlayers()) do
	onPlayerAdded(player)
end

-- Safety net: if the sound ever stops without being destroyed, restart it
while true do
	local music = getMusic()
	if not music then break end -- sound was removed; stop watching
	if not music.Playing then
		startMusic()
	end
	task.wait(2)
end