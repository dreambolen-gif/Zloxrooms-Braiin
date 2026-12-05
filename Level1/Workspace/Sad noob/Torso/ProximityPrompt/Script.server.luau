--[[ Made by coolcapidog
Channel ->> https://www.youtube.com/c/coolcapidog
If you don't know how to use it, you can watch the video on my channel.
]]
if script.Parent.ObjectText == "" then
	script.Parent.ObjectText = script.Parent.Parent.Parent.Name
end

script.Parent.Triggered:Connect(function(player)
	if player.PlayerGui:FindFirstChild("TalkGui") then return end
	local TalkGui = script:WaitForChild("TalkGui"):Clone()
	TalkGui.CharacterName.Text = script.Parent.Parent.Parent.Name
	TalkGui.LocalScript.Value.Value = script.Parent
	TalkGui.Parent = player.PlayerGui
end)