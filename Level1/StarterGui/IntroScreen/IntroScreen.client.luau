-- Intro screen (client): the camcorder "tape menu" you see when you load in. Press play to start the
-- tape: a tracking glitch, the blur clears and the market fades in. Same on-screen style as the
-- camcorder overlay later on (scanlines, static, OSD text, a chromatic title).

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local gui = script.Parent
local FONT = Font.new("rbxasset://fonts/families/Inconsolata.json", Enum.FontWeight.Bold)
local OSD = Color3.fromRGB(242, 242, 232)
local DIM = Color3.fromRGB(160, 160, 150)
local STATIC_IMAGE = "rbxassetid://111170376588693"
local LEVEL = "LEVEL 1"
local TITLE = "THE MARKET"
local HINT = "talk to the people here and look for clues."
local rng = Random.new()

local story = ReplicatedStorage:WaitForChild("Story", 10)
local sounds = story and story:WaitForChild("Sounds", 10)
local function play(name, props)
	local template = sounds and sounds:FindFirstChild(name)
	if not template then
		return
	end
	local s = template:Clone()
	s.Looped = false
	for k, v in props do
		s[k] = v
	end
	s.Parent = SoundService
	s:Play()
	task.delay(8, function()
		s:Destroy()
	end)
end

local function frame(parent, props)
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	for k, v in props do
		f[k] = v
	end
	f.Parent = parent
	return f
end

local function capText(label, size)
	local cap = Instance.new("UITextSizeConstraint")
	cap.MaxTextSize = size
	cap.Parent = label
end

-- the dark behind everything, and everything else in one group so it fades out together
local back = frame(gui, { Name = "Back", BackgroundColor3 = Color3.fromRGB(5, 5, 6), BackgroundTransparency = 0.06, Size = UDim2.fromScale(1, 1) })
local screen = Instance.new("CanvasGroup")
screen.Name = "Screen"
screen.BackgroundTransparency = 1
screen.BorderSizePixel = 0
screen.Size = UDim2.fromScale(1, 1)
screen.Parent = gui

-- vignette
for _, rotation in { 0, 90, 180, 270 } do
	local edge = frame(screen, { BackgroundColor3 = Color3.new(0, 0, 0), Size = UDim2.fromScale(1, 1), ZIndex = 1 })
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = rotation
	gradient.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(0.3, 1), NumberSequenceKeypoint.new(1, 1) })
	gradient.Parent = edge
end

-- tape noise, scanlines and the slow rolling hum bar
local static = Instance.new("ImageLabel")
static.Image = STATIC_IMAGE
static.ScaleType = Enum.ScaleType.Tile
static.TileSize = UDim2.fromOffset(256, 96)
static.Size = UDim2.new(1, 256, 1, 96)
static.BackgroundTransparency = 1
static.ImageTransparency = 0.9
static.ZIndex = 2
static.Parent = screen
local lines = frame(screen, { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3 })
local function buildLines()
	lines:ClearAllChildren()
	for y = 0, gui.AbsoluteSize.Y, 3 do
		frame(lines, { BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.78, Size = UDim2.new(1, 0, 0, 1), Position = UDim2.fromOffset(0, y) })
	end
end
buildLines()
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(buildLines)
local hum = frame(screen, { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.965, Size = UDim2.fromScale(1, 0.14), ZIndex = 4 })

-- on-screen text; `chroma` adds the red/cyan fringe of a worn tape
local function osd(text, props, alignment, maxSize, chroma, color)
	local holder = frame(screen, { BackgroundTransparency = 1, ZIndex = 5 })
	for k, v in props do
		holder[k] = v
	end
	local specs = { { color = color or OSD, offset = 0, transparency = 0 } }
	if chroma then
		specs = {
			{ color = Color3.fromRGB(255, 46, 46), offset = -3, transparency = 0.45 },
			{ color = Color3.fromRGB(46, 255, 255), offset = 3, transparency = 0.55 },
			{ color = color or OSD, offset = 0, transparency = 0 },
		}
	end
	local layers = {}
	for i, spec in specs do
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.FontFace = FONT
		l.TextScaled = true
		l.Text = text
		l.TextColor3 = spec.color
		l.TextTransparency = spec.transparency
		l.TextStrokeTransparency = if spec.offset == 0 then 0.75 else 1
		l.TextXAlignment = alignment or Enum.TextXAlignment.Center
		l.Size = UDim2.fromScale(1, 1)
		l.Position = UDim2.fromOffset(spec.offset, 0)
		l.ZIndex = i
		l.Parent = holder
		capText(l, maxSize)
		layers[i] = { label = l, offset = spec.offset, transparency = spec.transparency }
	end
	return { holder = holder, layers = layers }
end
local function setText(item, text)
	for _, layer in item.layers do
		layer.label.Text = text
	end
end
local function setTransparency(item, t)
	for _, layer in item.layers do
		layer.label.TextTransparency = 1 - (1 - layer.transparency) * (1 - t)
	end
end

local state = osd("|| PAUSE", { AnchorPoint = Vector2.new(0, 0), Position = UDim2.fromScale(0.085, 0.06), Size = UDim2.fromScale(0.25, 0.045) }, Enum.TextXAlignment.Left, 30)
osd("SP", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(0.915, 0.06), Size = UDim2.fromScale(0.2, 0.045) }, Enum.TextXAlignment.Right, 30)
osd("TAPE 02", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0.085, 0.935), Size = UDim2.fromScale(0.3, 0.042) }, Enum.TextXAlignment.Left, 28)
local counter = osd("0:00:00", { AnchorPoint = Vector2.new(1, 1), Position = UDim2.fromScale(0.915, 0.935), Size = UDim2.fromScale(0.3, 0.042) }, Enum.TextXAlignment.Right, 28)

local level = osd(string.gsub(LEVEL, "(.)", "%1 "), { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.315), Size = UDim2.fromScale(0.5, 0.04) }, nil, 26, false, DIM)
local title = osd(TITLE, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.405), Size = UDim2.fromScale(0.82, 0.125) }, nil, 120, true)
local rule = frame(screen, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.49), Size = UDim2.new(0.28, 0, 0, 2), BackgroundColor3 = OSD, BackgroundTransparency = 0.55, ZIndex = 5 })
local hint = osd("", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.545), Size = UDim2.fromScale(0.72, 0.034) }, nil, 24, false, DIM)
local footer = osd("HEADPHONES RECOMMENDED", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.845), Size = UDim2.fromScale(0.5, 0.026) }, nil, 18, false, DIM)
setTransparency(footer, 0.45)

-- the button: outlined, fills in when you point at it
local button = Instance.new("TextButton")
button.Name = "Play"
button.AnchorPoint = Vector2.new(0.5, 0.5)
button.Position = UDim2.fromScale(0.5, 0.685)
button.Size = UDim2.fromScale(0.24, 0.075)
button.BackgroundColor3 = OSD
button.BackgroundTransparency = 1
button.BorderSizePixel = 0
button.AutoButtonColor = false
button.Modal = true -- the game is in first person: this frees the mouse so PRESS PLAY can be clicked
button.FontFace = FONT
button.Text = "\u{25B6}  PRESS PLAY"
button.TextColor3 = OSD
button.TextScaled = true
button.ZIndex = 6
button.Parent = screen
capText(button, 30)
local sizeLimit = Instance.new("UISizeConstraint")
sizeLimit.MinSize = Vector2.new(210, 50)
sizeLimit.MaxSize = Vector2.new(440, 92)
sizeLimit.Parent = button
local pad = Instance.new("UIPadding")
pad.PaddingTop = UDim.new(0.22, 0)
pad.PaddingBottom = UDim.new(0.22, 0)
pad.PaddingLeft = UDim.new(0.08, 0)
pad.PaddingRight = UDim.new(0.08, 0)
pad.Parent = button
local outline = Instance.new("UIStroke")
outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
outline.Color = OSD
outline.Thickness = 2
outline.Parent = button
local hovered = false
button.MouseEnter:Connect(function()
	hovered = true
	play("Blip", { Volume = 0.25, PlaybackSpeed = 1.4 })
end)
button.MouseLeave:Connect(function()
	hovered = false
end)

-- starting the tape
local started = false
local glitchUntil = 0
local function startTape()
	if started then
		return
	end
	started = true
	hovered = true
	play("Blip", { Volume = 0.6, PlaybackSpeed = 0.55 })
	play("Knock", { Volume = 0.6, PlaybackSpeed = 1.6 })
	play("Static", { Volume = 0.25, PlaybackSpeed = 1.3 })
	setText(state, "PLAY \u{25B6}")
	button.Text = "\u{25B6}  PLAY"
	glitchUntil = os.clock() + 0.55
	local blur = Lighting:FindFirstChildOfClass("BlurEffect")
	if blur then
		TweenService:Create(blur, TweenInfo.new(1.4, Enum.EasingStyle.Sine), { Size = 0 }):Play()
	end
	task.wait(0.45)
	TweenService:Create(screen, TweenInfo.new(0.9, Enum.EasingStyle.Sine), { GroupTransparency = 1 }):Play()
	TweenService:Create(back, TweenInfo.new(1.1, Enum.EasingStyle.Sine), { BackgroundTransparency = 1 }):Play()
	task.wait(1.2)
	gui:Destroy()
end
button.Activated:Connect(startTape)
UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	local key = input.KeyCode
	if key == Enum.KeyCode.Return or key == Enum.KeyCode.KeypadEnter or key == Enum.KeyCode.ButtonA or key == Enum.KeyCode.ButtonStart then
		task.spawn(startTape)
	end
end)

-- the screen comes alive: noise, the hum bar, blinking, the odd tracking wobble, the hint typing out
local shownAt = os.clock()
local nextWobble = shownAt + rng:NextNumber(2, 4)
local wobbleUntil = 0
local connection
connection = RunService.RenderStepped:Connect(function()
	if not gui.Parent then
		connection:Disconnect()
		return
	end
	local now = os.clock()
	local t = now - shownAt
	local glitching = now < glitchUntil
	static.Position = UDim2.fromOffset(-rng:NextInteger(0, 255), -rng:NextInteger(0, 95))
	static.ImageTransparency = if glitching then 0.45 else 0.9
	hum.Position = UDim2.fromScale(0, -0.14 + ((now / 7) % 1) * 1.14)
	hum.BackgroundTransparency = if glitching then 0.82 else 0.965
	-- the title flickers in, then sits there; now and then the tracking slips
	if now >= nextWobble then
		nextWobble = now + rng:NextNumber(2.5, 5.5)
		wobbleUntil = now + rng:NextNumber(0.08, 0.2)
	end
	local slip = if glitching then rng:NextInteger(-9, 9) elseif now < wobbleUntil then rng:NextInteger(-4, 4) else 0
	local fadeIn = math.clamp((t - 0.15) / 0.6, 0, 1)
	local flicker = if t < 0.9 and rng:NextNumber() < 0.3 then 0.7 else 0
	setTransparency(title, math.max(1 - fadeIn, flicker))
	for _, layer in title.layers do
		layer.label.Position = UDim2.fromOffset(layer.offset * (if glitching or now < wobbleUntil then 3 else 1) + slip, 0)
	end
	setTransparency(level, 1 - math.clamp((t - 0.5) / 0.5, 0, 1))
	rule.Size = UDim2.new(0.28 * math.clamp((t - 0.6) / 0.5, 0, 1), 0, 0, 2)
	local typed = math.clamp(math.floor((t - 1.1) / 0.03), 0, #HINT)
	setText(hint, string.sub(HINT, 1, typed) .. (if typed < #HINT or (now % 1) < 0.5 then "_" else " "))
	-- paused: the state and the counter blink, the button pulses until you point at it
	local blinkOn = (now % 1.1) < 0.65
	if not started then
		setTransparency(state, if blinkOn then 0 else 0.85)
		setTransparency(counter, if blinkOn then 0 else 0.85)
	else
		setTransparency(state, 0)
	end
	local ready = math.clamp((t - 1.4) / 0.4, 0, 1)
	button.BackgroundTransparency = if hovered then 0 else 1
	button.TextColor3 = if hovered then Color3.fromRGB(8, 8, 8) else OSD
	button.TextTransparency = (1 - ready) + (if hovered or blinkOn then 0 else 0.35) * ready
	outline.Transparency = 1 - ready * (if hovered or blinkOn then 1 else 0.6)
	button.Position = UDim2.new(0.5, slip, 0.685, 0)
end)
