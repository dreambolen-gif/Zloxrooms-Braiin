local tool = script.Parent
enabled = true
Times = 0
ToRegen = 20

script.Parent.Activated:connect(function()
	if enabled == false then
		return
	end
	enabled = false
	tool.GripForward = Vector3.new(.995, -.0995, -0)
	tool.GripPos = Vector3.new(.3, -.8, 1.55)
	tool.GripRight = Vector3.new(0, 0, 1)
	tool.GripUp = Vector3.new(0.0995, .995, 0)
	tool.Handle.Sound:Play()
	wait(0.8)
	local char = tool.Parent
	if char then
	local player = game.Players:GetPlayerFromCharacter(char)
	if player.PlayerGui:FindFirstChild("Hunger") then
		local x = player.PlayerGui.Hunger
		if x.Hunger.Value < 100 then
			x.Hunger.Value = 100
		end
	end
	tool.GripForward = Vector3.new(-.989, 0, .149)
	tool.GripPos = Vector3.new(.55, -.1, -.1)
	tool.GripRight = Vector3.new(-.149, 0, -.989)
	tool.GripUp = Vector3.new(0,1,0)
	Times = Times + 1
	enabled = true
	end
end)

while wait(1) do
	if Times == 1 then
	local hum = tool.Parent:WaitForChild("Humanoid")
	if hum then
		hum.Health = hum.Health + ToRegen
		ToRegen = 0
	end
	elseif Times == 3 then
	if script.Parent then
		script.Parent:remove()
	end
	end
end
