-- (Disabled) Replaced by StarterPlayerScripts.SprintController (stamina + mobile RUN button).
--[[ Made by coolcapidog
Channel ->> https://www.youtube.com/c/coolcapidog
You can change the settings but you shouldn't change anything except settings.
]]

local NormalWalkSpeed = 16
local SprintSpeed = 25
local CameraEffect = true

local cas = game:GetService("ContextActionService")
local Leftc = Enum.KeyCode.LeftControl
local RightC = Enum.KeyCode.RightControl
local player = game:GetService("Players").LocalPlayer
local char = player.Character or player.CharacterAdded:Wait()
local Humanoid = char:WaitForChild("Humanoid")

local Camera = game.Workspace.CurrentCamera
local TweenService = game:GetService("TweenService")
local UIS = game:GetService("UserInputService")


--------------------------------------------------- Mobile Button

local function handleContext(name, state, input)
	if state == Enum.UserInputState.Begin then
		if CameraEffect == true then
			TweenService:Create(Camera, TweenInfo.new(0.5), {FieldOfView = 90}):Play()
		end
		Humanoid.WalkSpeed = SprintSpeed
	else
		if CameraEffect == true then
			TweenService:Create(Camera, TweenInfo.new(0.5), {FieldOfView = 70}):Play()
		end
		Humanoid.WalkSpeed = NormalWalkSpeed
	end
end

cas:BindAction("Sprint", handleContext, true, Leftc, RightC)
cas:SetPosition("Sprint", UDim2.new(.2, 0, .5, 0))
cas:SetTitle("Sprint", "Sprint")
local sprintButton = cas:GetButton("Sprint") -- only exists on touch screens
if sprintButton then
	sprintButton.Size = UDim2.new(.3, 0, .3, 0)
end