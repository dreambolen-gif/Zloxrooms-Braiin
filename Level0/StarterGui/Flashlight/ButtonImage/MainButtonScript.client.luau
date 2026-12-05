local TweenService = game:GetService("TweenService")
local TweenSpeed = 0.5
local TweenFunction = TweenInfo.new(TweenSpeed, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0)

local Template = script.Parent
--repeat wait() until game.Players.LocalPlayer

player = game.Players.LocalPlayer
character = player.Character

UserInputService = game:GetService("UserInputService")
TweenService = game:GetService("TweenService")

crouchTweenInfo = TweenInfo.new(.2,Enum.EasingStyle.Quad,Enum.EasingDirection.Out)

isCrouching = true

crouchKeyCode = Enum.KeyCode.LeftControl
function crouch() 
	local humanoid = character:FindFirstChild("Humanoid")
	local goal = {}

	if humanoid then
		if isCrouching == false then
			goal.CameraOffset = Vector3.new(0,0,0)	
		elseif isCrouching == true then
			goal.CameraOffset = Vector3.new(0,-2,0)	
		end
	end	

	local crouchTween = TweenService:Create(humanoid,crouchTweenInfo,goal)
	crouchTween:Play()
end

Template.MouseButton1Click:Connect(function()
	if script.Parent.ImageColor3 == Color3.fromRGB(255, 255, 255) then
		local mouse = game.Players.LocalPlayer:GetMouse()

			local player = game.Players.LocalPlayer
			local playerChar = player.Character
			local playerLight = playerChar.Head:FindFirstChild("Light")

			if playerLight then
				playerLight:Destroy()
			else
				local  light = Instance.new("SurfaceLight",playerChar:FindFirstChild("Head"))
			light.Name = "Light" -- Edit your light
			light.Range = 35
			light.Angle = 47
			light.Shadows = true
			light.Brightness = 1.7
			script.Sound:Play()
		end
	else	
		-- end --
	end
	
	
end)




