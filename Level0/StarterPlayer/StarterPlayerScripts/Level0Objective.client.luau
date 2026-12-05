-- Level 0 objective line (client): one quiet line on the camcorder readout saying what the group
-- needs to do next. It only reads shared state from the server (ExitState and friends on
-- ReplicatedStorage.Level0, Unlocked on the maintenance keypad door), so it's right for someone
-- who joins late and after a rewound tape, and it never says which exit door is the real one.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local level0 = ReplicatedStorage:WaitForChild("Level0")

local FONT = Font.new("rbxasset://fonts/families/Inconsolata.json", Enum.FontWeight.Bold)
local OSD = Color3.fromRGB(242, 242, 232)
local AMBER = Color3.fromRGB(255, 176, 64)

local overlay = playerGui:WaitForChild("VHSOverlay", 20)
local picture = overlay and overlay:WaitForChild("Picture", 10)
if not picture then
	local fallback = Instance.new("ScreenGui")
	fallback.Name = "Level0ObjectiveHUD"
	fallback.IgnoreGuiInset = true
	fallback.ResetOnSpawn = false
	fallback.DisplayOrder = 3
	fallback.Parent = playerGui
	picture = Instance.new("Frame")
	picture.BackgroundTransparency = 1
	picture.Size = UDim2.fromScale(1, 1)
	picture.Parent = fallback
end

local holder = Instance.new("Frame")
holder.Name = "ObjectiveLine"
holder.BackgroundTransparency = 1
holder.Position = UDim2.fromScale(0.085, 0.205)
holder.Size = UDim2.fromScale(0.66, 0.03)
holder.ZIndex = 5
holder.Parent = picture

local layers = {}
for _, spec in { { Color3.fromRGB(255, 50, 50), 2, 0.6 }, { Color3.fromRGB(50, 255, 255), -2, 0.66 }, { OSD, 0, 0.08 } } do
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.FontFace = FONT
	label.TextScaled = true
	label.TextColor3 = spec[1]
	label.TextTransparency = spec[3]
	label.TextStrokeTransparency = if spec[2] == 0 then 0.8 else 1
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Size = UDim2.fromScale(1, 1)
	label.Position = UDim2.fromOffset(spec[2], 0)
	label.ZIndex = if spec[2] == 0 then 6 else 5
	label.Text = ""
	label.Parent = holder
	table.insert(layers, label)
end
local main = layers[3]

local function keypadOpen()
	for _, door in CollectionService:GetTagged("Level0Keypad") do
		if door:GetAttribute("Unlocked") == true then
			return true
		end
	end
	return false
end

-- The words, and a key that only changes when the objective itself does.
local function objective()
	local state = level0:GetAttribute("ExitState")
	if state == "OPENING" then
		local start, length = level0:GetAttribute("ExitMotorStart"), level0:GetAttribute("ExitMotorLength")
		local left = 0
		if typeof(start) == "number" and typeof(length) == "number" then
			left = math.max(0, math.ceil(length - (workspace:GetServerTimeNow() - start)))
		end
		return string.format("RELEASE RUNNING %02d  -  STAY ALIVE", left), "opening"
	elseif state == "OPEN" then
		return "THE DOOR IS OPEN  -  GET OUT", "open"
	elseif state == "POWERED" then
		return "POWER ON  -  FIND THE REAL EXIT. KNOCK FIRST.", "powered"
	elseif keypadOpen() then
		return "MAINTENANCE OPEN  -  THROW THE MAIN BREAKER", "breaker"
	end
	return "NO POWER  -  FIND THE MAINTENANCE CODE", "code"
end

local lastKey = nil
local highlightUntil = 0

local function refresh()
	holder.Visible = player:GetAttribute("SecretRoom") == nil
	local text, key = objective()
	if key ~= lastKey then
		lastKey = key
		highlightUntil = os.clock() + 3.5
	end
	for _, label in layers do
		if label.Text ~= text then
			label.Text = text
		end
	end
	local color = if os.clock() < highlightUntil or key == "opening" or key == "open" then AMBER else OSD
	if main.TextColor3 ~= color then
		main.TextColor3 = color
	end
end

while true do
	refresh()
	task.wait(0.25)
end
