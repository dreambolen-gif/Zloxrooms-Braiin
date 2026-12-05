-- Random scary sounds around the market, but only once MustacheSheepp0 has dropped the act
-- (before that the market should feel empty and calm, not scary).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local story = ReplicatedStorage:WaitForChild("Story")

-- there is a Script and a Folder both called RandomSounds; we want the folder
local soundFolder
for _, child in workspace:GetChildren() do
	if child.Name == "RandomSounds" and child:IsA("Folder") then
		soundFolder = child
	end
end
if not soundFolder then
	return
end

local SCARY = { Confronted = true, NoteRead = true }
while true do
	task.wait(math.random(10, 20))
	if SCARY[story:GetAttribute("Phase")] then
		local sounds = soundFolder:GetChildren()
		if #sounds > 0 then
			local sound = sounds[math.random(1, #sounds)]
			if sound:IsA("Sound") then
				sound.Volume = 0.35
				sound:Play()
			end
		end
	end
end
