local light = script.Parent.Parent.Parent.Part.PointLight
local sound = script.flicker

while true do
	wait(20)
	light.Brightness = 0
	sound:Play()
	wait(1)
	light.Brightness = 1.6
	wait(0.5)
	light.Brightness = 0
	sound:Play()
	wait(0.1)
	light.Brightness = 0.5
	wait(0.1)
	light.Brightness = 0
	sound:Play()
	wait(0.7)
	light.Brightness = 1.6
end