local TweenService = game:GetService("TweenService")
local ContentProvider = game:GetService("ContentProvider")

local config = require(script.Parent.SETTINGS)
local loading = script.Parent:WaitForChild("LoadingScreen")
local content = loading:WaitForChild("Content")
local title = content:WaitForChild("Title")
local subtitle = content:WaitForChild("Subtitle")
local barBack = content:WaitForChild("BarBack")
local barFill = barBack:WaitForChild("BarFill")
local hint = loading:WaitForChild("Hint")
local flicker = loading:WaitForChild("FlickerOverlay")

-- Setup text from config
title.Text = string.upper(config.title)
subtitle.Text = string.upper(config.loading)
hint.Text = string.lower(config.hint)
loading.Visible = true

-- Fluorescent light flicker effect
local flickerRunning = true
task.spawn(function()
	local rng = Random.new()
	while flickerRunning do
		task.wait(rng:NextNumber(1.5, 5))
		if not flickerRunning then break end
		for _ = 1, rng:NextInteger(2, 4) do
			flicker.BackgroundTransparency = 0.45
			title.TextTransparency = 0.4
			task.wait(rng:NextNumber(0.03, 0.09))
			flicker.BackgroundTransparency = 1
			title.TextTransparency = 0
			task.wait(rng:NextNumber(0.03, 0.12))
		end
	end
end)

-- Gather a sample of assets to preload so the progress bar reflects real loading
local assetsToLoad = {}
for _, inst in ipairs(game:GetDescendants()) do
	if #assetsToLoad >= 40 then break end
	if inst:IsA("Texture") or inst:IsA("Decal") or inst:IsA("Sound") then
		table.insert(assetsToLoad, inst)
	end
end

local total = math.max(#assetsToLoad, 1)
local loaded = 0

local function updateBar()
	local progress = math.clamp(loaded / total, 0.05, 1)
	TweenService:Create(barFill, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = UDim2.new(progress, 0, 1, 0),
	}):Play()
end

updateBar()

local preloadDone = false
task.spawn(function()
	if #assetsToLoad > 0 then
		ContentProvider:PreloadAsync(assetsToLoad, function()
			loaded += 1
			updateBar()
		end)
	end
	preloadDone = true
end)

-- Wait until the game and assets are loaded (with a minimum display time)
local startTime = os.clock()
local minTime = config.minDisplayTime or 3
while not (game:IsLoaded() and preloadDone) do
	task.wait(0.1)
end
while os.clock() - startTime < minTime do
	task.wait(0.1)
end

-- Finish up
loaded = total
updateBar()
task.wait(0.4)

flickerRunning = false
flicker.BackgroundTransparency = 1
title.TextTransparency = 0
subtitle.Text = string.upper(config.completed)

task.wait(config.waitTime or 1.5)

local fadeTime = config.fadeOutAnimTime or 0.8
local function fadeOut(obj)
	if obj:IsA("Frame") then
		TweenService:Create(obj, TweenInfo.new(fadeTime), { BackgroundTransparency = 1 }):Play()
	elseif obj:IsA("TextLabel") then
		TweenService:Create(obj, TweenInfo.new(fadeTime), { TextTransparency = 1 }):Play()
	elseif obj:IsA("UIStroke") then
		TweenService:Create(obj, TweenInfo.new(fadeTime), { Transparency = 1 }):Play()
	end
end

fadeOut(loading)
for _, descendant in ipairs(loading:GetDescendants()) do
	fadeOut(descendant)
end

task.wait(fadeTime + 0.5)
script.Parent:Destroy()
