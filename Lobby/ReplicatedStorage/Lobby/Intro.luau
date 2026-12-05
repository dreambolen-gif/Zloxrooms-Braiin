-- The short, skippable arrival intro for the dispatch hall (client only; nobody else sees it).
-- A few slow camera shots of Site-0 with captions, the PA, the security monitors and the
-- incident that started it all, then the title, then control is handed to the player.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")

local Lobby = script.Parent
local UI = require(Lobby:WaitForChild("UI"))
local C = UI.C

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local Intro = {}

local function ease(t)
	return t * t * (3 - 2 * t)
end

local SHOTS = {
	{
		duration = 5.2,
		from = CFrame.lookAt(Vector3.new(4, 307.5, -10), Vector3.new(7, 305.5, -58)),
		to = CFrame.lookAt(Vector3.new(5, 307, -20.5), Vector3.new(7, 305, -58)),
		kicker = "SUBLEVEL 4  //  03:14",
		caption = "SPECIMEN CHAMBER 0-A",
		sub = "A sealed fragment of LEVEL 0, recovered intact.",
		figure = Vector3.new(19, 300, -55), -- clear of the window post for this whole camera move
	},
	{
		duration = 4.4,
		from = CFrame.lookAt(Vector3.new(22, 305.2, 18.6), Vector3.new(22, 304.3, 23.3)),
		to = CFrame.lookAt(Vector3.new(22, 305, 20.3), Vector3.new(22, 304.2, 23.3)),
		kicker = "SECURITY STATION",
		caption = "INCIDENT 0-117",
		sub = "Containment failure. Fourteen researchers unaccounted for.",
		sound = { "Static", 0.18, 0.9 },
	},
	{
		duration = 5.6,
		from = CFrame.lookAt(Vector3.new(-26, 315, 21), Vector3.new(0, 305, -2)),
		to = CFrame.lookAt(Vector3.new(-9, 314, 24), Vector3.new(2, 305, -4)),
		kicker = "DISPATCH HALL",
		caption = "EXPEDITIONS DEPART DAILY",
		sub = "Every crew is sealed in its own observation room before transfer.",
		pa = "Attention. All expedition crews report to dispatch. Form your crew at any terminal.",
	},
	{
		duration = 4.8,
		from = CFrame.lookAt(Vector3.new(0, 306.5, 36), Vector3.new(0, 304.5, 74)),
		to = CFrame.lookAt(Vector3.new(0, 305.5, 46), Vector3.new(0, 304.5, 74)),
		kicker = "ARRIVALS",
		caption = "PERSONNEL: {NAME}",
		sub = "Clearance: field researcher.  Status: expendable.",
		sound = { "Chime", 0.25, 1.25 },
	},
}

function Intro.play(ctx, Ambience)
	local playerGui = player:WaitForChild("PlayerGui")
	local gui = Instance.new("ScreenGui")
	gui.Name = "SiteIntro"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 50
	gui.Parent = playerGui
	local scale = Instance.new("UIScale")
	scale.Scale = math.clamp(camera.ViewportSize.Y / 800, 0.65, 1.35)
	scale.Parent = gui

	local black = UI.frame(gui, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), ZIndex = 10 })
	for _, spec in { { 90, UDim2.fromScale(1, 0.3), UDim2.fromScale(0, 0) }, { 270, UDim2.fromScale(1, 0.4), UDim2.fromScale(0, 0.6) } } do
		local shade = UI.frame(gui, { Size = spec[2], Position = spec[3], BackgroundColor3 = Color3.new(0, 0, 0), ZIndex = 2 })
		local g = Instance.new("UIGradient")
		g.Rotation = spec[1]
		g.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) })
		g.Parent = shade
	end
	local captionBox = UI.frame(gui, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 56, 1, -70), Size = UDim2.fromOffset(820, 130), BackgroundTransparency = 1, ZIndex = 5 })
	local kicker = UI.label(captionBox, "", { Size = UDim2.fromOffset(820, 26), FontFace = UI.MonoBold, TextSize = 20, TextColor3 = C.amber, ZIndex = 5 })
	local caption = UI.label(captionBox, "", { Position = UDim2.fromOffset(0, 28), Size = UDim2.fromOffset(820, 50), FontFace = UI.Display, TextSize = 38, TextColor3 = C.white, ZIndex = 5, TextStrokeTransparency = 0.6 })
	local sub = UI.label(captionBox, "", { Position = UDim2.fromOffset(0, 82), Size = UDim2.fromOffset(820, 30), FontFace = UI.Mono, TextSize = 22, TextColor3 = Color3.fromRGB(210, 214, 206), ZIndex = 5 })
	local rec = UI.label(gui, "", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -56, 0, 78), Size = UDim2.fromOffset(500, 28), FontFace = UI.MonoBold, TextSize = 20, TextColor3 = C.white, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 5 })

	local skip = UI.button(gui, "SKIP INTRO  >>", {
		anchor = Vector2.new(1, 1),
		position = UDim2.new(1, -36, 1, -36),
		size = UDim2.fromOffset(210, 56),
		textSize = 22,
		color = Color3.fromRGB(8, 10, 9),
		textColor = C.white,
		strokeColor = Color3.fromRGB(120, 124, 118),
		zindex = 20,
	})
	skip.BackgroundTransparency = 0.25

	local finished = false
	local skipped = false
	local function doSkip()
		if not skipped and not finished then
			skipped = true
		end
	end
	skip.Activated:Connect(doSkip)
	ContextActionService:BindActionAtPriority("LobbySkipIntro", function(_, state)
		if state == Enum.UserInputState.Begin then
			doSkip()
		end
		return Enum.ContextActionResult.Sink
	end, false, 4000, Enum.KeyCode.Space, Enum.KeyCode.Return, Enum.KeyCode.ButtonA, Enum.KeyCode.ButtonStart)

	-- freeze the player while the camera is away
	local controls = nil
	pcall(function()
		controls = require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule")):GetControls()
	end)
	if controls then
		controls:Disable()
	end
	local music = workspace:FindFirstChild("Liminal Space Creepy Music")
	if music and music:IsA("Sound") then
		music.Volume = 0.08
	end
	local savedFov = camera.FieldOfView
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = 60

	local name = string.upper(player.DisplayName)
	local function waitOrSkip(seconds)
		local t0 = os.clock()
		while os.clock() - t0 < seconds do
			if skipped then
				return false
			end
			RunService.RenderStepped:Wait()
		end
		return true
	end

	if Ambience then
		Ambience.setPAPosition("top")
	end
	UI.play("Boom", 0.25, 0.5)
	local ok = waitOrSkip(0.6)
	for index, shot in SHOTS do
		if not ok then
			break
		end
		camera.CFrame = shot.from
		if shot.figure and Ambience then
			Ambience.showFigure(shot.figure)
		end
		UI.tween(black, if index == 1 then 1.2 else 0.35, { BackgroundTransparency = 1 })
		kicker.Text = shot.kicker
		UI.type(caption, string.gsub(shot.caption, "{NAME}", name), 26)
		UI.type(sub, shot.sub, 48)
		rec.Text = ("CAM %02d   REC   %s"):format(index * 3 + 1, DateTime.now():FormatLocalTime("HH:mm:ss", "en-us"))
		if shot.sound then
			UI.play(shot.sound[1], shot.sound[2], shot.sound[3])
		end
		if shot.pa and Ambience then
			Ambience.pa(shot.pa, "room")
		end
		local t0 = os.clock()
		while os.clock() - t0 < shot.duration do
			if skipped then
				ok = false
				break
			end
			local k = ease(math.clamp((os.clock() - t0) / shot.duration, 0, 1))
			camera.CFrame = shot.from:Lerp(shot.to, k)
			if index == 1 and k > 0.92 and Ambience then -- it finishes turning and holds the stare first
				Ambience.hideFigure()
			end
			RunService.RenderStepped:Wait()
		end
		if ok then
			UI.tween(black, 0.3, { BackgroundTransparency = 0 }).Completed:Wait()
		end
	end
	if Ambience then
		Ambience.hideFigure()
	end

	-- title card
	captionBox.Visible = false
	rec.Visible = false
	if ok then
		black.BackgroundTransparency = 0
		local title = UI.label(gui, "THE ZLOXROOMS", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.46), Size = UDim2.fromOffset(900, 90), FontFace = UI.Display, TextSize = 72, TextColor3 = C.white, TextXAlignment = Enum.TextXAlignment.Center, TextTransparency = 1, ZIndex = 12 })
		local tag = UI.label(gui, "SITE-0  //  BACKROOMS RESEARCH DIVISION", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.56), Size = UDim2.fromOffset(900, 30), FontFace = UI.MonoBold, TextSize = 22, TextColor3 = C.amber, TextXAlignment = Enum.TextXAlignment.Center, TextTransparency = 1, ZIndex = 12 })
		UI.play("Boom", 0.3, 0.7)
		UI.tween(title, 1, { TextTransparency = 0 })
		UI.tween(tag, 1.4, { TextTransparency = 0 })
		task.spawn(function()
			for _ = 1, 3 do
				task.wait(math.random() * 0.6 + 0.3)
				title.TextTransparency = 0.6
				task.wait(0.05)
				title.TextTransparency = 0
			end
		end)
		waitOrSkip(2.8)
		UI.tween(title, 0.5, { TextTransparency = 1 })
		UI.tween(tag, 0.5, { TextTransparency = 1 })
		waitOrSkip(0.5)
	else
		UI.tween(black, 0.25, { BackgroundTransparency = 0 }).Completed:Wait()
	end

	-- hand control back
	finished = true
	if Ambience then
		Ambience.setPAPosition("bottom")
	end
	ContextActionService:UnbindAction("LobbySkipIntro")
	skip.Visible = false
	camera.CameraType = Enum.CameraType.Custom
	camera.FieldOfView = savedFov
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root then
		camera.CFrame = CFrame.lookAt(root.Position + root.CFrame.LookVector * -9 + Vector3.new(0, 4, 0), root.Position + Vector3.new(0, 1.5, 0))
	end
	if controls then
		controls:Enable()
	end
	if music and music:IsA("Sound") then
		UI.tween(music, 4, { Volume = 0.22 })
	end
	UI.tween(black, 1, { BackgroundTransparency = 1 }).Completed:Wait()
	gui:Destroy()
end

return Intro
