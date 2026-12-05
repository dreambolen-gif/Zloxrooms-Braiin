-- The tree room (client): the fall through the floor, waking up, and the tree itself turning and
-- blinking. Server side: ServerScriptService.Level0RareEvents (player attribute XmasNoclip).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")

local player = Players.LocalPlayer
local level0 = ReplicatedStorage:WaitForChild("Level0")
local sounds = level0:WaitForChild("Sounds")
local rng = Random.new()
local OSD = Font.fromEnum(Enum.Font.Code)

local function playLocal(name, volume, speed)
	local src = sounds:FindFirstChild(name)
	if not src then return end
	local s = src:Clone()
	s.Looped = false
	s.Volume = volume
	s.PlaybackSpeed = speed or 1
	s.Parent = SoundService
	s:Play()
	task.delay(8, function() s:Destroy() end)
end

local function caption(text, hold)
	local gui = Instance.new("ScreenGui")
	gui.Name = "XmasCaption"
	gui.IgnoreGuiInset, gui.ResetOnSpawn, gui.DisplayOrder = true, false, 30
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.Position = UDim2.fromScale(0.5, 0.78)
	l.Size = UDim2.fromScale(0.6, 0.03)
	l.FontFace = OSD
	l.TextScaled = true
	l.TextColor3 = Color3.fromRGB(230, 220, 196)
	l.TextStrokeTransparency = 0.5
	l.Text = text
	l.TextTransparency = 1
	l.Parent = gui
	gui.Parent = player:WaitForChild("PlayerGui")
	TweenService:Create(l, TweenInfo.new(0.8), { TextTransparency = 0.15 }):Play()
	task.delay(hold, function()
		TweenService:Create(l, TweenInfo.new(1.2), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		task.wait(1.3)
		gui:Destroy()
	end)
end

-- Falling through: the floor stops holding you, the picture tears and goes dark.
local busy = false
local function fall()
	if busy then return end
	busy = true
	local cam = workspace.CurrentCamera
	local blur = Instance.new("BlurEffect")
	blur.Size = 0
	blur.Parent = cam
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Parent = cam
	cam:SetAttribute("VHSGlitch", os.clock())
	playLocal("Rumble", 0.6, 0.5)
	local t0 = os.clock()
	-- sink into the carpet. Humanoid.CameraOffset only (the camera scripts keep their own rotation,
	-- so tilting the camera here would stick after the fall)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local baseOffset = humanoid and humanoid.CameraOffset or Vector3.zero
	RunService:BindToRenderStep("XmasFall", Enum.RenderPriority.Camera.Value - 1, function()
		local t = math.min((os.clock() - t0) / 1.05, 1)
		if humanoid and humanoid.Parent then
			humanoid.CameraOffset = baseOffset + Vector3.new(0.25 * math.sin(t * 11), -4.2 * t * t, 0)
		end
		blur.Size = 28 * t
		cc.Brightness = -0.9 * t
	end)
	task.wait(1.15)
	RunService:UnbindFromRenderStep("XmasFall")
	if humanoid and humanoid.Parent then humanoid.CameraOffset = baseOffset end
	-- (the server moves you now) hold the dark a moment, then open on the tree
	task.wait(0.5)
	cam:SetAttribute("VHSGlitch", os.clock())
	TweenService:Create(blur, TweenInfo.new(2.2), { Size = 0 }):Play()
	TweenService:Create(cc, TweenInfo.new(2.6), { Brightness = 0, Saturation = -0.15 }):Play()
	caption("you fell through the floor", 3)
	task.wait(2.7)
	blur:Destroy()
	task.delay(20, function() if cc.Parent then cc:Destroy() end end)
	busy = false
end

local function wake()
	local cam = workspace.CurrentCamera
	local blur = Instance.new("BlurEffect")
	blur.Size = 0
	blur.Parent = cam
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Parent = cam
	TweenService:Create(blur, TweenInfo.new(0.8), { Size = 30 }):Play()
	TweenService:Create(cc, TweenInfo.new(0.8), { Brightness = 0.7, Saturation = -1 }):Play()
	playLocal("Rumble", 0.4, 1.3)
	task.wait(1.1)
	cam:SetAttribute("VHSGlitch", os.clock())
	TweenService:Create(blur, TweenInfo.new(1.4), { Size = 0 }):Play()
	TweenService:Create(cc, TweenInfo.new(1.4), { Brightness = 0, Saturation = 0 }):Play()
	task.wait(1.5)
	blur:Destroy()
	cc:Destroy()
	for _, c in workspace.CurrentCamera:GetChildren() do
		if c:IsA("ColorCorrectionEffect") and c.Saturation == -0.15 then c:Destroy() end
	end
end

player:GetAttributeChangedSignal("XmasNoclip"):Connect(function()
	local v = player:GetAttribute("XmasNoclip")
	if v == "in" then
		task.spawn(fall)
	elseif v == "out" then
		task.spawn(wake)
	end
end)

----------------------------------------------------------------------
-- The tree: turns slowly, sometimes stops dead, sometimes turns back a little; lights chase.
----------------------------------------------------------------------
local angle, speedNow = 0, 0.22
local nextHitch, hitchUntil, reverseUntil = os.clock() + 8, 0, 0
local phase = 0
local darkUntil, nextDark = 0, os.clock() + 14

RunService.RenderStepped:Connect(function(dt)
	local room = workspace:FindFirstChild("XmasRoom")
	local spin = room and room:FindFirstChild("TreeSpin")
	if not spin then return end
	local cam = workspace.CurrentCamera
	if (cam.CFrame.Position - spin.WorldPivot.Position).Magnitude > 200 then return end
	local now = os.clock()
	local base = spin:GetAttribute("SpinSpeed") or 0.22
	if now > nextHitch then
		nextHitch = now + rng:NextNumber(7, 16)
		if rng:NextNumber() < 0.6 then
			hitchUntil = now + rng:NextNumber(1, 2.4) -- stops, like it noticed you
		else
			reverseUntil = now + rng:NextNumber(0.6, 1.2)
		end
	end
	local want = if now < hitchUntil then 0 elseif now < reverseUntil then -base * 1.6 else base
	speedNow += (want - speedNow) * math.min(1, dt * 3)
	angle += speedNow * dt
	local pivot = spin:GetAttribute("Home")
	if not pivot then
		spin:SetAttribute("Home", spin.WorldPivot)
		pivot = spin.WorldPivot
	end
	spin:PivotTo(pivot * CFrame.Angles(0, angle, 0))
	-- lights: a slow chase through the four strings; now and then all of them die for a moment
	if now > nextDark then
		nextDark = now + rng:NextNumber(12, 25)
		darkUntil = now + rng:NextNumber(0.4, 1.1)
	end
	phase += dt * 1.4
	local dark = now < darkUntil
	for i = 1, 4 do
		local lit = not dark and (math.floor(phase) % 4 ~= (i - 1) or rng:NextNumber() < 0.02)
		local bulbs = spin:FindFirstChild("XmasBulbs" .. i)
		if bulbs then bulbs.Transparency = if lit then 0 else 0.75 end
		local holder = room:FindFirstChild("BulbLight" .. i)
		local light = holder and holder:FindFirstChildOfClass("PointLight")
		if light then light.Enabled = lit end
	end
	local star = spin:FindFirstChild("XmasStar")
	if star then star.Transparency = if dark then 0.6 else 0 end
end)
