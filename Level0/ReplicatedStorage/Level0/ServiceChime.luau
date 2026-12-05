-- The held service chime. Original eight-note phrase, played on Roblox's bundled short ping.
local notes = {0,-5,-2,2, 0,-7,-5,-2}
local lengths = {1.25,.65,.9,1.8, .9,.65,1.3,2.8}
return function(sound)
	local base = sound.PlaybackSpeed * .58
	sound.SoundId = "rbxasset://sounds/electronicpingshort.wav"
	sound.Looped = false
	task.spawn(function()
		local i = 1
		while sound.Parent do
			sound.PlaybackSpeed = base * 2 ^ (notes[i]/12)
			sound.TimePosition = 0
			sound:Play()
			task.wait(lengths[i])
			i = i % #notes + 1
		end
	end)
end