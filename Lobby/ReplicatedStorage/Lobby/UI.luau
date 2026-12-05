-- Shared look for the Site-0 terminals, wall displays and HUD (client).

local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local UI = {}

UI.Mono = Font.new("rbxasset://fonts/families/Inconsolata.json", Enum.FontWeight.Regular)
UI.MonoBold = Font.new("rbxasset://fonts/families/Inconsolata.json", Enum.FontWeight.Bold)
UI.Display = Font.new("rbxasset://fonts/families/Michroma.json", Enum.FontWeight.Regular)
UI.Sans = Font.new("rbxasset://fonts/families/TitilliumWeb.json", Enum.FontWeight.SemiBold)
UI.SansBold = Font.new("rbxasset://fonts/families/TitilliumWeb.json", Enum.FontWeight.Bold)
UI.Type = Font.new("rbxasset://fonts/families/SpecialElite.json", Enum.FontWeight.Regular)

UI.C = {
	bg = Color3.fromRGB(5, 13, 11),
	bg2 = Color3.fromRGB(10, 25, 20),
	bg3 = Color3.fromRGB(16, 38, 30),
	line = Color3.fromRGB(40, 96, 74),
	text = Color3.fromRGB(178, 255, 208),
	dim = Color3.fromRGB(100, 160, 130),
	faint = Color3.fromRGB(52, 90, 74),
	amber = Color3.fromRGB(255, 196, 92),
	red = Color3.fromRGB(255, 88, 76),
	green = Color3.fromRGB(118, 255, 152),
	gold = Color3.fromRGB(255, 214, 102),
	white = Color3.fromRGB(236, 244, 238),
	black = Color3.new(0, 0, 0),
}

function UI.new(className, props, children)
	local inst = Instance.new(className)
	local parent = nil
	for k, v in props or {} do
		if k == "Parent" then
			parent = v
		else
			inst[k] = v
		end
	end
	for _, child in children or {} do
		child.Parent = inst
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

function UI.frame(parent, props)
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.BackgroundColor3 = UI.C.bg2
	for k, v in props or {} do
		f[k] = v
	end
	f.Parent = parent
	return f
end

function UI.label(parent, text, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.BorderSizePixel = 0
	l.FontFace = UI.Mono
	l.TextColor3 = UI.C.text
	l.TextSize = 24
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextYAlignment = Enum.TextYAlignment.Center
	l.TextWrapped = false
	l.Text = text
	for k, v in props or {} do
		l[k] = v
	end
	l.Parent = parent
	return l
end

function UI.stroke(parent, color, thickness, transparency)
	local s = Instance.new("UIStroke")
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Color = color or UI.C.line
	s.Thickness = thickness or 2
	s.Transparency = transparency or 0
	s.Parent = parent
	return s
end

function UI.corner(parent, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 6)
	c.Parent = parent
	return c
end

function UI.pad(parent, px)
	local p = Instance.new("UIPadding")
	p.PaddingLeft = UDim.new(0, px)
	p.PaddingRight = UDim.new(0, px)
	p.PaddingTop = UDim.new(0, px)
	p.PaddingBottom = UDim.new(0, px)
	p.Parent = parent
	return p
end

local soundFolder = script.Parent:WaitForChild("Sounds")

-- Plays one of the lobby sounds for this player only.
function UI.play(name, volume, pitch, parent)
	local template = soundFolder:FindFirstChild(name)
	if not template then
		return nil
	end
	local s = template:Clone()
	s.Looped = false
	s.Volume = volume or template.Volume
	s.PlaybackSpeed = pitch or 1
	s.Parent = parent or SoundService
	s:Play()
	s.Ended:Once(function()
		s:Destroy()
	end)
	task.delay(math.max(8, (template.TimeLength or 0) / (pitch or 1) + 1), function()
		if s.Parent then
			s:Destroy()
		end
	end)
	return s
end

-- A looping ambience sound (returned so the caller can fade / stop it).
function UI.loop(name, volume, pitch, parent)
	local template = soundFolder:FindFirstChild(name)
	if not template then
		return nil
	end
	local s = template:Clone()
	s.Looped = true
	s.Volume = volume or template.Volume
	s.PlaybackSpeed = pitch or 1
	s.Parent = parent or SoundService
	s:Play()
	return s
end

function UI.tween(inst, time, props, style, direction)
	local t = TweenService:Create(inst, TweenInfo.new(time, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out), props)
	t:Play()
	return t
end

-- Reveals a label's text a few characters at a time.
function UI.type(label, text, charsPerSecond)
	label.Text = text
	local token = (label:GetAttribute("TypeToken") or 0) + 1
	label:SetAttribute("TypeToken", token)
	local total = utf8.len(text) or #text
	if total == 0 then
		label.MaxVisibleGraphemes = -1
		return
	end
	label.MaxVisibleGraphemes = 0
	task.spawn(function()
		local shown, rate = 0, charsPerSecond or 60
		local last = os.clock()
		while shown < total do
			task.wait()
			if label:GetAttribute("TypeToken") ~= token or not label.Parent then
				return
			end
			local t = os.clock()
			shown = math.min(total, shown + math.max(1, math.floor((t - last) * rate + 0.5)))
			last = t
			label.MaxVisibleGraphemes = shown
		end
		label.MaxVisibleGraphemes = -1
	end)
end

-- A terminal-style button. opts: size, position, anchor, textSize, font, color, textColor,
-- hoverColor, strokeColor, enabled, sound, zindex, align.
function UI.button(parent, text, opts, onClick)
	opts = opts or {}
	local enabled = opts.enabled ~= false
	local b = Instance.new("TextButton")
	b.AutoButtonColor = false
	b.BorderSizePixel = 0
	b.Text = text
	b.FontFace = opts.font or UI.MonoBold
	b.TextSize = opts.textSize or 28
	b.TextWrapped = true
	b.Size = opts.size or UDim2.fromOffset(200, 60)
	b.Position = opts.position or UDim2.new()
	b.AnchorPoint = opts.anchor or Vector2.zero
	b.ZIndex = opts.zindex or 1
	b.TextXAlignment = opts.align or Enum.TextXAlignment.Center
	b.Selectable = enabled
	if opts.align == Enum.TextXAlignment.Left then
		local p = Instance.new("UIPadding")
		p.PaddingLeft = UDim.new(0, 18)
		p.Parent = b
	end
	local stroke = UI.stroke(b, opts.strokeColor or UI.C.line, 2)
	local base = opts.color or UI.C.bg2
	local baseText = opts.textColor or UI.C.text
	local hover = opts.hoverColor or baseText:Lerp(Color3.new(0, 0, 0), 0.7)
	local function paint(over)
		if not enabled then
			b.BackgroundColor3 = UI.C.bg
			b.TextColor3 = UI.C.faint
			stroke.Color = UI.C.faint
			return
		end
		b.BackgroundColor3 = if over then hover else base
		b.TextColor3 = if over then UI.C.white else baseText
		stroke.Color = if over then baseText else (opts.strokeColor or UI.C.line)
	end
	paint(false)
	b.MouseEnter:Connect(function()
		paint(true)
	end)
	b.MouseLeave:Connect(function()
		paint(false)
	end)
	b.SelectionGained:Connect(function()
		paint(true)
	end)
	b.SelectionLost:Connect(function()
		paint(false)
	end)
	b.Activated:Connect(function()
		if not enabled then
			UI.play("Beep", 0.18, 0.55)
			return
		end
		UI.play(opts.sound or "Beep", 0.28, 1.25)
		if onClick then
			onClick()
		end
	end)
	b.Parent = parent
	return b
end

-- Faint CRT scanlines + vignette over a screen-sized frame.
function UI.crt(parent, lines, zindex)
	local overlay = Instance.new("Frame")
	overlay.Name = "CRT"
	overlay.BackgroundTransparency = 1
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.ZIndex = zindex or 50
	overlay.Active = false
	overlay.Parent = parent
	for k = 0, (lines or 54) - 1 do
		local line = Instance.new("Frame")
		line.BorderSizePixel = 0
		line.BackgroundColor3 = Color3.new(0, 0, 0)
		line.BackgroundTransparency = 0.82
		line.Position = UDim2.fromScale(0, k / (lines or 54))
		line.Size = UDim2.new(1, 0, 0, 2)
		line.ZIndex = zindex or 50
		line.Active = false
		line.Parent = overlay
	end
	for _, spec in { { 90, UDim2.fromScale(1, 0.18), UDim2.fromScale(0, 0) }, { 270, UDim2.fromScale(1, 0.18), UDim2.fromScale(0, 0.82) }, { 0, UDim2.fromScale(0.12, 1), UDim2.fromScale(0, 0) }, { 180, UDim2.fromScale(0.12, 1), UDim2.fromScale(0.88, 0) } } do
		local edge = Instance.new("Frame")
		edge.BorderSizePixel = 0
		edge.BackgroundColor3 = Color3.new(0, 0, 0)
		edge.Size = spec[2]
		edge.Position = spec[3]
		edge.ZIndex = zindex or 50
		edge.Active = false
		edge.Parent = overlay
		local g = Instance.new("UIGradient")
		g.Rotation = spec[1]
		g.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) })
		g.Parent = edge
	end
	return overlay
end

function UI.clear(parent)
	for _, child in parent:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

function UI.clock()
	return DateTime.now():FormatLocalTime("HH:mm:ss", "en-us")
end

function UI.ago(seconds)
	seconds = math.max(0, math.floor(seconds))
	if seconds < 60 then
		return seconds .. "s"
	elseif seconds < 3600 then
		return math.floor(seconds / 60) .. " min"
	end
	return math.floor(seconds / 3600) .. " h"
end

return UI
