--[[ Made by coolcapidog
Channel ->> https://www.youtube.com/c/coolcapidog
If you don't know how to use it, you can watch the video on my channel.
]]

local TextLabel = script.Parent:WaitForChild("Frame"):WaitForChild("TextLabel")
script.Value.Value.Enabled = false

function SoundEffect()
	local Sound = Instance.new("Sound",workspace)
	Sound.Name = "TextSound"
	Sound.SoundId = "http://www.roblox.com/asset/?id=3333976425"
	Sound.PlaybackSpeed = 1
	Sound.Volume = 1
	Sound:Play()
	coroutine.resume(coroutine.create(function()
		wait(1)
		Sound:Destroy()
	end))
end

function setText(word)
	local Text = word
	for i = 1, #Text do
		TextLabel.Text = string.sub(Text, 1, i)
		SoundEffect()
		wait(0.04)
	end
end

setText("Don't Trust Zlox Fruits I've been locked here for 15 Years") --Your text here.
wait(3)
setText("This is Zlox's World He controls everything!")
wait(3)
setText("You can find the letter and get out of here.")
wait(3)
setText("But There are bad things that happen once U leave this place most have never returned to the ZloxRooms")
script.Value.Value.Enabled = true
script.Destroyer:FireServer()