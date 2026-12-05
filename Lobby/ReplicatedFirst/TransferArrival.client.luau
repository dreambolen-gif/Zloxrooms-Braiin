-- Arriving from a Site-0 transfer (dispatch hall <-> observation room): keep the transfer screen
-- up while this server loads, instead of flashing the regular loading screen a second time.
-- LobbyClient sets PlayerGui attribute "LobbyReady" once the room / hall is ready to show.

local TeleportService = game:GetService("TeleportService")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local gui = TeleportService:GetArrivingTeleportGui()
if not gui then
	return
end

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
ReplicatedFirst:RemoveDefaultLoadingScreen()
gui.DisplayOrder = 1000
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = playerGui

local function hideLoading(child)
	if child.Name == "LoadingScreen" and child:IsA("ScreenGui") then
		child.Enabled = false
	end
end
local conn = playerGui.ChildAdded:Connect(hideLoading)
for _, child in playerGui:GetChildren() do
	hideLoading(child)
end

local started = os.clock()
while not playerGui:GetAttribute("LobbyReady") and os.clock() - started < 15 do
	task.wait(0.1)
end
task.wait(0.4)
conn:Disconnect()
local info = TweenInfo.new(0.8)
for _, d in gui:GetDescendants() do
	if d:IsA("Frame") then
		TweenService:Create(d, info, { BackgroundTransparency = 1 }):Play()
	elseif d:IsA("TextLabel") then
		TweenService:Create(d, info, { TextTransparency = 1 }):Play()
	end
end
task.wait(0.9)
gui:Destroy()
