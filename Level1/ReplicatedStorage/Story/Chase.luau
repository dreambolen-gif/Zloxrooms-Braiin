-- Chase (client): the run down the plumbing tunnel. StoryClient starts it and lends it its screen.
--
-- You land in the dark. The lamps stutter on one by one... and behind you something drops out of the
-- ceiling: MustacheSheepp0, stretched into that long pale thing. RUN. It gallops after you on all
-- fours and every lamp it passes dies, so the dark follows you down the tunnel. On the way: lamps
-- that won't stay on, a dead stretch lit only by red emergency strobes and your camcorder light,
-- sparking wires, an alarm, pipes falling from the ceiling in front of you, and lunges when you least
-- want them. Hitting pipes makes you stumble and it closes in. Hold Q (or LOOK BACK) to look over
-- your shoulder while you keep running. If it catches you, you start the tunnel again. The door at
-- the end leads to the next level (the server sends you on).

local ContextActionService = game:GetService("ContextActionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TeleportService = game:GetService("TeleportService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local story = ReplicatedStorage:WaitForChild("Story")
local remotes = story:WaitForChild("Remotes")
local Creature = require(story:WaitForChild("Creature"))
local KostcoChaseRoute = require(story:WaitForChild("KostcoChaseRoute"))
local poses = Creature.poses
local lerp, smooth, between = Creature.lerp, Creature.smooth, Creature.between

local rng = Random.new()
local sin, abs, clamp, max, min = math.sin, math.abs, math.clamp, math.max, math.min

local RUN_SPEED = 22
local STUMBLE_SPEED = 8
local GAP_TARGET = 20 -- how far behind you it likes to be
local CATCH_GAP = 4.5
local MONSTER_SIZE = 0.34 -- the tunnel is low (10.7 studs); at 0.34 the long-limbed V18 form gallops at ~10 studs without clipping the ceiling
local CHASE_JUMP = 3.6 -- V18: enough to clear the low crossings (1.5 studs), not enough to vault crates or hit the ceiling
local SECTIONS = { -- by distance down the tunnel
	{ to = 230, kind = "lit" },
	{ to = 420, kind = "failing" },
	{ to = 600, kind = "dead" },
	{ to = 800, kind = "sparks" },
	{ to = 1000, kind = "alarm" },
	{ to = math.huge, kind = "final" },
}
local LUNGES = { 645, 1100 } -- where it lunges at you
local PIPE_DROPS = { 462, 935 } -- where pipes come down in front of you
local RED = Color3.fromRGB(255, 34, 24)
local OSD = Color3.fromRGB(242, 242, 232)

local Chase = {}

local ctx
local tunnel, ORIGIN, route, tunnelGeometry
local lamps, baseHurdles, hurdles = {}, {}, {}
local fxFolder, camRig, camSpot, camFill, redTint, lookButton
local run = nil
local everRan = false
local monster = nil
local lookHeld = false
local controls = nil
local cleanCF = nil
local fx = { look = 0, roll = 0, pitch = 0, shake = 0 }

local function camera()
	return workspace.CurrentCamera
end
local function rootPart()
	local c = player.Character
	return c and c:FindFirstChild("HumanoidRootPart")
end
local function humanoid()
	local c = player.Character
	return c and c:FindFirstChildOfClass("Humanoid")
end
local function W(x, y, z)
	return if route then route:world(x, y, z) else ORIGIN + Vector3.new(x, y, z)
end
local function relative(position)
	return if route then route:relative(position) else position - ORIGIN
end
local function forward(position)
	return if route then route:forward(relative(position).X) else Vector3.xAxis
end
local function studsPerUnit()
	return if route then route.studsPerUnit else 1
end
local function play(name, props, at)
	return ctx.play(name, props, at)
end
local function sectionAt(x)
	for _, s in SECTIONS do
		if x < s.to then
			return s.kind
		end
	end
	return "final"
end

local function fxPart(props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		p[k] = v
	end
	p.Parent = fxFolder
	return p
end

local function dust(at, count, size)
	local holder = fxPart({ Transparency = 1, Size = Vector3.one * 0.5, CFrame = CFrame.new(at) })
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/smoke_main.dds"
	pe.Color = ColorSequence.new(Color3.fromRGB(70, 64, 58))
	pe.Size = NumberSequence.new(size or 2, (size or 2) * 2.5)
	pe.Transparency = NumberSequence.new(0.35, 1)
	pe.Lifetime = NumberRange.new(0.8, 1.6)
	pe.Speed = NumberRange.new(4, 10)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Drag = 3
	pe.Rate = 0
	pe.Parent = holder
	pe:Emit(count or 20)
	task.delay(2.5, function()
		holder:Destroy()
	end)
end

-- Your own body, hidden while the camera is scripted (otherwise you see your hair from inside).
local function hideCharacter(hidden)
	local character = player.Character
	if character then
		for _, d in character:GetDescendants() do
			if d:IsA("BasePart") or d:IsA("Decal") then
				d.LocalTransparencyModifier = if hidden then 1 else 0
			end
		end
	end
end

local function inTunnel()
	local root = rootPart()
	if not root or not ORIGIN then
		return false
	end
	local rel = relative(root.Position)
	return rel.Y > -20 and rel.Y < 30 and rel.X > -80 and rel.X < 1210 and abs(rel.Z) < 15
end

----------------------------------------------------------------------
-- The tunnel's lamps
----------------------------------------------------------------------

-- The tunnel streams in around you (StreamingEnabled), so its lamps and pipes are picked up as they
-- arrive rather than once at the start.
local lampByPart = {}
local function collect()
	local lights = (tunnelGeometry or tunnel):FindFirstChild("Lights")
	if lights then
		local added = false
		for _, lamp in lights:GetChildren() do
			local light = lamp:FindFirstChildOfClass("PointLight")
			if lamp:IsA("BasePart") and light and not lampByPart[lamp] then
				local binding = lamp:FindFirstChild("VisualDiffuser")
				local l = {
					visual = binding and binding.Value,
					part = lamp,
					light = light,
					x = lamp:GetAttribute("RouteX") or relative(lamp.Position).X,
					brightness = light.Brightness,
					color = light.Color,
					partColor = lamp.Color,
					flickery = lamp:GetAttribute("Flicker") == true,
					dead = false,
					on = true,
					nextToggle = 0,
					level = -1,
					tint = -1,
					burstUntil = 0,
					awake = true,
				}
				if run then
					-- arriving mid-run: behind the monster it's already dark
					l.dead = l.x < run.mx - 1
					l.awake = not run.full or run.fired.go == true
				end
				lampByPart[lamp] = l
				table.insert(lamps, l)
				added = true
			end
		end
		for i = #lamps, 1, -1 do
			if not lamps[i].part.Parent then
				lampByPart[lamps[i].part] = nil
				table.remove(lamps, i)
			end
		end
		if added then
			table.sort(lamps, function(a, b)
				return a.x < b.x
			end)
		end
	end
	-- low things it has to leap over
	local obstacles = (tunnelGeometry or tunnel):FindFirstChild("Obstacles")
	if obstacles then
		for _, p in obstacles:GetChildren() do
			if p:IsA("BasePart") then
				local rel = relative(p.Position)
				if rel.Y - p.Size.Y * 0.5 < 2.5 and not p:GetAttribute("Steam") then
					local known = false
					for _, x in baseHurdles do
						if abs(x - rel.X) < 4 then
							known = true
							break
						end
					end
					if not known then
						table.insert(baseHurdles, rel.X)
						if run then
							table.insert(hurdles, rel.X)
						end
					end
				end
			end
		end
	end
end

local function setLamp(l, level, tint)
	if abs(level - l.level) < 0.02 and abs(tint - l.tint) < 0.02 then
		return
	end
	l.level, l.tint = level, tint
	l.light.Enabled = level > 0.02
	l.light.Brightness = l.brightness * level
	l.light.Color = l.color:Lerp(RED, tint)
	local lit = level > 0.25
	l.part.Material = if lit then Enum.Material.Neon else Enum.Material.SmoothPlastic
	l.part.Color = if lit then l.partColor:Lerp(RED, tint) else Color3.fromRGB(40, 38, 36)
	if l.visual and l.visual.Parent then
		l.visual.Material = l.part.Material
		l.visual.Color = l.part.Color
	end
end

local function toggle(l, now, onChance, onMin, onMax, offMin, offMax)
	if now >= l.nextToggle then
		l.on = rng:NextNumber() < onChance
		l.nextToggle = now + (if l.on then rng:NextNumber(onMin, onMax) else rng:NextNumber(offMin, offMax))
		return true
	end
	return false
end

local function updateLamps(r, now, px)
	for _, l in lamps do
		local level, tint = 0, 0
		if not l.dead and l.awake then
			local kind = sectionAt(l.x)
			local changed = false
			if kind == "lit" then
				level = 0.85
				if l.flickery then
					changed = toggle(l, now, 0.8, 0.3, 2.4, 0.04, 0.2)
					level = if l.on then 0.85 else 0.05
				end
			elseif kind == "failing" then
				changed = toggle(l, now, 0.55, 0.06, 0.9, 0.04, 0.5)
				level = if l.on then 0.8 else 0
			elseif kind == "dead" then
				level = 0
			elseif kind == "sparks" then
				changed = toggle(l, now, 0.45, 0.04, 0.35, 0.05, 0.6)
				level = if l.on then 0.9 else 0
			elseif kind == "alarm" then
				level = 0.25 + 0.75 * max(0, sin(now * 4.2 - l.x * 0.06))
				tint = 1
			else -- final: they die right behind you
				level = 1
				if r.running and px > l.x + 8 then
					l.dead = true
					level = 0
					play("Knock", { Volume = 0.6, PlaybackSpeed = 0.5, RollOffMaxDistance = 90 }, l.part.Position)
				end
			end
			if changed and l.on and abs(l.x - px) < 45 and rng:NextNumber() < 0.35 then
				play("Flicker", { Volume = 0.45, RollOffMaxDistance = 80 }, l.part.Position)
			end
			if now < l.burstUntil then
				level = 2.2
			end
		end
		setLamp(l, level, tint)
	end
	-- red emergency strobes in the dead stretch
	for i, s in r.strobes do
		local on = ((now * 0.95 + i * 0.37) % 1) < 0.2
		s.light.Brightness = if on then 3.2 else 0
		s.part.Color = if on then RED else Color3.fromRGB(70, 10, 8)
	end
end

local function popLamp(l, r)
	if l.dead then
		return
	end
	l.dead = true
	l.burstUntil = os.clock() + 0.06
	if r and os.clock() - r.lastPop > 0.12 then
		r.lastPop = os.clock()
		ctx.sparks(l.part.Position - Vector3.new(0, 0.4, 0), 26)
		play("Arc", { Volume = 0.9, PlaybackSpeed = rng:NextNumber(0.9, 1.2), RollOffMaxDistance = 120 }, l.part.Position)
	end
end

local function makeRunProps(r)
	fxFolder:ClearAllChildren()
	r.strobes = {}
	local i = 0
	for x = 432, 592, 40 do
		i += 1
		local side = if i % 2 == 0 then 6.4 else -6.4
		local housing = fxPart({ Name = "Strobe", Size = Vector3.new(0.9, 0.6, 0.9), Material = Enum.Material.Neon, Color = RED, CFrame = CFrame.new(W(x, 10.1, side)) })
		local light = Instance.new("PointLight")
		light.Color = RED
		light.Range = 26
		light.Brightness = 0
		light.Parent = housing
		table.insert(r.strobes, { part = housing, light = light })
	end
	-- the light at the end of the tunnel
	local exitGlow = fxPart({ Name = "ExitGlow", Transparency = 1, Size = Vector3.one * 0.5, CFrame = CFrame.new(W(1194, 6, 0)) })
	local green = Instance.new("PointLight")
	green.Color = Color3.fromRGB(130, 255, 160)
	green.Range = 36
	green.Brightness = 2.2
	green.Parent = exitGlow
end

local function tunnelMood()
	-- underground: no sun and no sky glow (a dusk sky turns the fog white), just the lamps
	Lighting.Brightness = 0
	Lighting.ClockTime = 0
	Lighting.Ambient = Color3.fromRGB(16, 15, 14)
	Lighting.OutdoorAmbient = Color3.fromRGB(12, 11, 10)
	Lighting.ExposureCompensation = -0.2
	Lighting.EnvironmentDiffuseScale = 0
	Lighting.EnvironmentSpecularScale = 0
	for _, effect in Lighting:GetChildren() do
		if effect:IsA("ColorCorrectionEffect") then
			effect.Contrast = 0.16
			effect.Brightness = 0.01
			effect.Saturation = -0.3
			effect.TintColor = Color3.fromRGB(255, 236, 214)
		elseif effect:IsA("BloomEffect") then
			effect.Intensity = math.min(effect.Intensity, 0.6)
			effect.Threshold = math.max(effect.Threshold, 1.4)
		elseif effect:IsA("Atmosphere") then
			effect.Density = 0.3
			effect.Offset = 0
			effect.Haze = 0
			effect.Glare = 0
			effect.Color = Color3.fromRGB(22, 19, 16)
			effect.Decay = Color3.fromRGB(10, 9, 8)
		elseif effect:IsA("BlurEffect") then
			effect.Size = 0
		elseif effect:IsA("DepthOfFieldEffect") or effect:IsA("SunRaysEffect") then
			effect.Enabled = false
		end
	end
end

----------------------------------------------------------------------
-- The monster
----------------------------------------------------------------------

local function spawnMonster(x)
	if monster then
		monster:destroy()
		monster = nil
	end
	local a = Creature.new("MustacheSheepp0")
	if not a then
		return nil
	end
	a.size = MONSTER_SIZE
	a:transform(1, true)
	a:growFeatures()
	a:updateFeatures(0, 0, 1)
	if a.features then
		a.features.red.Range = 20
		a.features.red.Brightness = 0
	end
	a:place(CFrame.lookAt(W(x, 16, 0), W(x + 10, 16, 0)), fxFolder)
	poses.hunch(a, os.clock())
	monster = a
	return a
end

local function headOf(a)
	local head = a and a:part("Head")
	return if head then head.Position else (if a then a.root.Position else W(0, 5, 0))
end

-- Puts its open mouth right in front of the camera (being caught, or the last look back).
local function inYourFace(a, now, distance)
	local cam = camera().CFrame
	poses.roar(a, now, 0.55)
	a.jaw = 1
	local facing = -cam.LookVector * Vector3.new(1, 0, 1)
	if facing.Magnitude < 0.1 then
		facing = Vector3.xAxis
	end
	local pos = a.root.Position
	a.root.CFrame = CFrame.lookAt(pos, pos + facing.Unit)
	local head = a:part("Head")
	if head then
		local target = cam.Position + cam.LookVector * distance - Vector3.new(0, 0.4, 0)
		a.root.CFrame += target - head.Position
	end
	a:updateFeatures(1, 1.8, 1)
end

----------------------------------------------------------------------
-- Runs
----------------------------------------------------------------------

local function setLookControls(r, on)
	if r.lookControls == on then
		return
	end
	r.lookControls = on
	local hum = humanoid()
	if on then
		if controls then
			controls:Disable()
		end
		if hum then
			hum.AutoRotate = false
		end
	else
		if controls then
			controls:Enable()
		end
		if hum then
			hum.AutoRotate = true
		end
	end
end

local function endRun(keepScreen)
	local r = run
	if not r then
		return
	end
	run = nil
	for _, s in { r.music, r.heart, r.breath, r.rumble, r.siren } do
		if s then
			s:Destroy()
		end
	end
	if monster then
		monster:destroy()
		monster = nil
	end
	fxFolder:ClearAllChildren()
	setLookControls(r, false)
	lookHeld = false
	ContextActionService:UnbindAction("ChaseLookBack")
	lookButton.Visible = false
	redTint.BackgroundTransparency = 1
	camSpot.Enabled = false
	camFill.Enabled = false
	fx.look, fx.roll, fx.pitch, fx.shake = 0, 0, 0, 0
	local cam = camera()
	cam.FieldOfView = 70
	cam:SetAttribute("VHSInterference", 0)
	cam:SetAttribute("VHSShake", 0)
	if cam.CameraType == Enum.CameraType.Scriptable then
		cam.CameraType = Enum.CameraType.Custom
	end
	if not keepScreen then
		ctx.centerText.TextTransparency = 1
		ctx.centerSub.TextTransparency = 1
	end
	ctx.setActive(false)
end

local function startRun(full)
	local now = os.clock()
	everRan = true
	local r = {
		full = full,
		startedAt = now,
		T = if full
			then { fadeIn = 0.9, fadeDone = 2.6, drop = 3.5, land = 3.82, roar = 4.05, go = 4.95, camBack = 5.15, chase = 5.6 }
			else { fadeIn = 0.1, fadeDone = 0.9, drop = 0.9, land = 1.22, roar = 1.3, go = 1.5, camBack = 0, chase = 2.1 },
		running = false,
		monsterShown = false,
		mx = -12,
		mz = 0,
		gallop = 0,
		bobPhase = 0,
		lungeUntil = 0,
		recoverUntil = 0,
		stumbleUntil = 0,
		lunges = {},
		drops = {},
		nextGrowl = 0,
		nextSpark = 0,
		lastPop = 0,
		punch = 0,
		fired = {},
		caught = false,
		escaped = false,
		fov = 70,
	}
	collect()
	run = r
	ctx.setActive(true)
	makeRunProps(r)
	tunnelMood()
	hurdles = table.clone(baseHurdles)
	for _, l in lamps do
		l.dead = l.x < -14
		l.level, l.tint = -1, -1
		l.burstUntil = 0
		l.awake = not full
	end
	spawnMonster(r.mx)
	camSpot.Enabled = true
	camFill.Enabled = true
	ctx.blackout.BackgroundTransparency = 0
	ctx.centerText.TextTransparency = 1
	ctx.centerSub.TextTransparency = 1
	r.rumble = play("Rumble", { Volume = 0.14, Looped = true })
	r.heart = play("Heartbeat", { Volume = 0.1, Looped = true, PlaybackSpeed = 0.9 })
	r.breath = play("Breath", { Volume = 0.12, Looped = true })
	local hum, root = humanoid(), rootPart()
	if hum and root then
		hum.WalkSpeed = 0
		hum.JumpHeight = 0
		root.CFrame = CFrame.lookAt(root.Position, root.Position + forward(root.Position))
	end
	local cam = camera()
	if full then
		cam.CameraType = Enum.CameraType.Scriptable
		play("MetalBoom", { Volume = 1.6, PlaybackSpeed = 0.8 })
		play("BoneCrack", { Volume = 0.8 })
		play("Static", { Volume = 0.35, Looped = false, PlaybackSpeed = 0.6 })
		ctx.static.ImageTransparency = 0.5
	else
		local head = player.Character and player.Character:FindFirstChild("Head")
		if head then
			cam.CFrame = CFrame.lookAt(head.Position, head.Position + forward(head.Position))
		end
		play("Static", { Volume = 0.25, Looped = false })
		ctx.static.ImageTransparency = 0.6
	end
end

local function caught()
	local r = run
	if not r or r.caught or r.escaped then
		return
	end
	r.caught = true
	r.running = false
	setLookControls(r, false)
	play("KillScream", { Volume = 2.4 })
	play("Roar", { Volume = 2, PlaybackSpeed = 0.9 })
	fx.shake = 2
	local cam = camera()
	cam:SetAttribute("VHSInterference", 1)
	cam:SetAttribute("VHSGlitch", os.clock())
	redTint.BackgroundTransparency = 0.45
	ctx.static.ImageTransparency = 0.45
	task.delay(0.15, function()
		remotes.Caught:FireServer()
	end)
	task.delay(0.6, function()
		for k = 1, 12 do
			ctx.blackout.BackgroundTransparency = 1 - k / 12
			task.wait(0.03)
		end
		ctx.static.ImageTransparency = 1
		redTint.BackgroundTransparency = 1
	end)
end

local function escaped()
	local r = run
	if r then
		r.escaped = true
		r.running = false
		setLookControls(r, false)
	end
	-- one last look back: it's right there
	play("Roar", { Volume = 2.2, PlaybackSpeed = 0.85 })
	fx.shake = 1.6
	task.wait(0.6)
	play("MetalBoom", { Volume = 1.5 })
	camera():SetAttribute("VHSGlitch", os.clock())
	for k = 1, 8 do
		ctx.blackout.BackgroundTransparency = 1 - k / 8
		ctx.static.ImageTransparency = 1 - 0.6 * k / 8
		task.wait(1 / 30)
	end
	endRun(true)
	ctx.centerText.TextColor3 = OSD
	ctx.centerText.Text = "\u{25A0} STOP"
	ctx.centerText.TextTransparency = 0
	task.wait(0.8)
	ctx.centerSub.Text = "LOADING TAPE 3 ..."
	ctx.centerSub.TextTransparency = 0
	ctx.static.ImageTransparency = 0.85
	pcall(function()
		TeleportService:SetTeleportGui(ctx.ui:Clone())
	end)
end

local function dropPipe(r, x)
	local top = W(x, 11.2, 0)
	play("Creak", { Volume = 1.4, PlaybackSpeed = 0.75, RollOffMaxDistance = 140 }, top)
	dust(top, 14, 1.2)
	ctx.sparks(W(x, 11, rng:NextNumber(-4, 4)), 22)
	task.delay(0.45, function()
		if run ~= r then
			return
		end
		local pipe = Instance.new("Part")
		pipe.Name = "FallingPipe"
		pipe.Shape = Enum.PartType.Cylinder
		pipe.Size = Vector3.new(17.5, 1.4, 1.4)
		pipe.Material = Enum.Material.SmoothPlastic
		pipe.Color = Color3.fromRGB(112, 62, 40)
		pipe.Anchored = true
		pipe.CanCollide = true
		pipe.CanQuery = false
		pipe:SetAttribute("Obstacle", true)
		local across = if route then CFrame.lookAlong(Vector3.zero, route:forward(x)) else CFrame.Angles(0, math.rad(90), 0)
		pipe.CFrame = CFrame.new(top) * across
		pipe.Parent = fxFolder
		table.insert(hurdles, x)
		local fall0 = os.clock()
		while run == r do
			local k = min(1, (os.clock() - fall0) / 0.36)
			pipe.CFrame = CFrame.new(W(x, lerp(11.2, 0.7, k * k), 0)) * across * CFrame.Angles(0, 0, math.rad(16) * (1 - k))
			if k >= 1 then
				break
			end
			task.wait()
		end
		if run ~= r then
			return
		end
		play("Clang", { Volume = 2, PlaybackSpeed = 0.7 }, W(x, 1, 0))
		play("MetalBoom", { Volume = 1.3, PlaybackSpeed = 1.2 }, W(x, 1, 0))
		ctx.sparks(W(x, 0.8, -7), 18)
		ctx.sparks(W(x, 0.8, 7), 18)
		dust(W(x, 0.5, 0), 18, 1.6)
		local root = rootPart()
		if root then
			fx.shake = max(fx.shake, clamp(1.4 - abs(relative(root.Position).X - x) * studsPerUnit() / 30, 0.2, 1.4))
		end
	end)
end

-- The intro: landing, the lamps, the thing dropping out of the ceiling, RUN.
local function updateIntro(r, t, now, hum)
	local T = r.T
	local function once(key)
		if r.fired[key] then
			return false
		end
		r.fired[key] = true
		return true
	end
	if t < T.fadeDone + 0.1 then
		local k = smooth(between(t, T.fadeIn, T.fadeDone))
		ctx.blackout.BackgroundTransparency = k
		ctx.static.ImageTransparency = lerp(if r.full then 0.5 else 0.6, 1, k)
	end
	if r.full then
		-- the lamps ahead stutter on one by one
		for i, at in { 1.6, 1.9, 2.2, 2.5, 2.8 } do
			if t >= at and once("wake" .. i) then
				local want = 14 + i * 22 - 6
				for _, l in lamps do
					if not l.awake and l.x > want - 11 and l.x <= want + 11 then
						l.awake = true
						l.on = false
						l.nextToggle = now + 0.12
						play("Flicker", { Volume = 0.7, RollOffMaxDistance = 120 }, l.part.Position)
					end
				end
			end
		end
		if t >= 3.1 and once("creak") then
			play("Creak", { Volume = 1.3, PlaybackSpeed = 0.6, RollOffMaxDistance = 150 }, W(r.mx, 12, 0))
		end
	end
	if t >= T.drop and once("drop") then
		r.monsterShown = true
		play("Whoosh", { Volume = 1.2, PlaybackSpeed = 0.6 }, W(r.mx, 8, 0))
	end
	if t >= T.land and once("land") then
		play("MetalBoom", { Volume = 1.8, PlaybackSpeed = 0.85, RollOffMaxDistance = 200 }, W(r.mx, 1, 0))
		play("Growl", { Volume = 2, PlaybackSpeed = 0.75 }, W(r.mx, 4, 0))
		dust(W(r.mx, 0.6, 0), 30, 2.4)
		fx.shake = max(fx.shake, 1.5)
		camera():SetAttribute("VHSGlitch", now)
	end
	if t >= T.roar and once("roar") then
		play("Roar", { Volume = 2.4, PlaybackSpeed = 0.82, RollOffMaxDistance = 300 }, headOf(monster))
		play("RoarAlt", { Volume = 1.6, PlaybackSpeed = 0.72, RollOffMaxDistance = 300 }, headOf(monster))
		play("Arc", { Volume = 1 }, headOf(monster))
		redTint.BackgroundTransparency = 0.7
		fx.shake = max(fx.shake, 1)
		for _, l in lamps do
			if l.x < 4 then
				popLamp(l, r)
			end
		end
	end
	if t >= T.go and once("go") then
		for _, l in lamps do
			l.awake = true
		end
		hum.WalkSpeed = RUN_SPEED
		hum.JumpHeight = CHASE_JUMP
		r.music = play("ChaseMusic", { Volume = 0.45, Looped = true })
		ctx.centerText.Text = "RUN"
		ctx.centerText.TextColor3 = Color3.fromRGB(235, 40, 32)
		ctx.centerText.TextTransparency = 0
		local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
		ctx.centerSub.Text = if touch then "hold LOOK BACK to see behind you" else "hold Q to look back"
		ctx.centerSub.TextTransparency = 0
		lookButton.Visible = UserInputService.TouchEnabled
		ContextActionService:BindAction("ChaseLookBack", function(_, state)
			if state == Enum.UserInputState.Begin then
				lookHeld = true
			elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
				lookHeld = false
			end
			return Enum.ContextActionResult.Sink
		end, false, Enum.KeyCode.Q, Enum.KeyCode.ButtonL1)
		camera():SetAttribute("VHSGlitch", now)
	end
	if t >= T.go then
		local k = between(t, T.go + 0.9, T.go + 2.2)
		ctx.centerText.TextTransparency = k
		ctx.centerSub.TextTransparency = between(t, T.go + 2.5, T.go + 3.5)
		ctx.centerText.Rotation = if t < T.go + 0.9 then rng:NextNumber(-2, 2) else 0
	end
	if t >= T.chase and once("chase") then
		r.running = true
	end
	-- the scripted camera while you get up and look back
	local cam = camera()
	if r.full and t < T.camBack then
		local head = player.Character and player.Character:FindFirstChild("Head")
		if head then
			local getUp = smooth(between(t, 1.0, 2.8))
			local pos = head.Position + Vector3.new(0, lerp(-2.3, 0.15, getUp), 0)
			local whip = smooth(between(t, 3.45, 3.72)) * (1 - smooth(between(t, T.go - 0.1, T.camBack)))
			local wobble = (1 - getUp) * math.rad(3) * sin(t * 2.3)
			local jolt = fx.shake * 0.03
			cam.CameraType = Enum.CameraType.Scriptable
			hideCharacter(true)
			cam.CFrame = CFrame.lookAt(pos, pos + forward(pos))
				* CFrame.Angles(0, math.pi * whip, 0)
				* CFrame.Angles(lerp(math.rad(62), 0, getUp) * (1 - whip) + wobble + (rng:NextNumber() - 0.5) * jolt, (rng:NextNumber() - 0.5) * jolt, lerp(math.rad(24), 0, getUp))
			cam.FieldOfView = 70
		end
	elseif r.full and once("camBack") then
		local head = player.Character and player.Character:FindFirstChild("Head")
		if head then
			cam.CFrame = CFrame.lookAt(head.Position, head.Position + forward(head.Position))
		end
		cam.CameraType = Enum.CameraType.Custom
		hideCharacter(false) -- first person hides it again itself
	end
end

-- V18: how far it may drift off the centre line here without its body going into a wall, a pipe
-- or a support. Measured along its whole length (just behind, at, just ahead) every frame.
local MONSTER_HALF_WIDTH = 2.4
local laneParams = RaycastParams.new()
laneParams.FilterType = Enum.RaycastFilterType.Include
local function laneLimits(x)
	laneParams.FilterDescendantsInstances = { tunnelGeometry or tunnel }
	local unit = studsPerUnit()
	local left, right = 8, 8
	for _, ahead in { -4, 0, 4 } do
		local xx = x + ahead / unit
		local c = W(xx, 0, 0)
		local side = W(xx, 0, 1) - c
		side = if side.Magnitude > 0.01 then side.Unit else Vector3.xAxis
		for _, h in { 1.5, 4.5 } do
			local o = c + Vector3.new(0, h, 0)
			local hl = workspace:Raycast(o, -side * 8, laneParams)
			local hr = workspace:Raycast(o, side * 8, laneParams)
			left = min(left, if hl then hl.Distance else 8)
			right = min(right, if hr then hr.Distance else 8)
		end
	end
	local lo, hi = -(left - MONSTER_HALF_WIDTH), right - MONSTER_HALF_WIDTH
	if lo > hi then
		local mid = (right - left) / 2 -- too narrow to fit cleanly: the middle of the gap
		return mid, mid
	end
	return lo, hi
end

local function updateMonster(r, now, dt, px, pz)
	local a = monster
	if not a then
		return math.huge
	end
	local T = r.T
	local t = now - r.startedAt
	local unit = studsPerUnit()
	local gap = (px - r.mx) * unit
	local target = if px > 1150 then 9 else GAP_TARGET
	local speed = 0
	if r.running then
		if now < r.lungeUntil then
			speed = 36
		elseif now < r.recoverUntil then
			speed = 19.5
		else
			speed = min(21 + max(0, gap - target) * 0.9, 34)
		end
	end
	r.mx += speed * dt / unit
	local lo, hi = laneLimits(r.mx)
	local wantZ = if r.running then clamp(pz, lo, hi) else clamp(0, lo, hi)
	local outside = r.mz < lo - 0.05 or r.mz > hi + 0.05
	r.mz = lerp(r.mz, wantZ, min(1, dt * (if outside then 9 else 1.5)))
	-- it leaps the low pipes
	local hop = 0
	for _, hx in hurdles do
		local d = (r.mx - hx) * unit + 6
		if d > 0 and d < 12 then
			hop = max(hop, 3.2 * sin(math.pi * d / 12))
		end
	end
	-- dropping out of the ceiling
	local drop = 0
	if not r.monsterShown then
		drop = 30
	elseif t < T.land then
		local k = between(t, T.drop, T.land)
		drop = 13 * (1 - k * k)
	end
	local y = a.root.Position.Y
	local flatPos = W(r.mx, 0, r.mz)
	local pos = Vector3.new(flatPos.X, y, flatPos.Z)
	if r.caught or r.escaped then
		inYourFace(a, now, if r.caught then 2.4 else 3.6)
	else
		local ahead = W(r.mx + 12 / unit, 0, pz * 0.5)
		a.root.CFrame = CFrame.lookAt(pos, Vector3.new(ahead.X, y, ahead.Z))
		local onAllFours = speed > 0
		if onAllFours then
			local before = r.gallop
			r.gallop = (r.gallop + speed * dt / 9.5) % 1
			poses.gallop(a, r.gallop)
			if (before < 0.5 and r.gallop >= 0.5) or r.gallop < before then
				local near = clamp(1 - (gap - 4) / 30, 0, 1)
				play("Footstep", { Volume = 2.4, PlaybackSpeed = rng:NextNumber(0.6, 0.72), RollOffMaxDistance = 140 }, W(r.mx, 0.5, r.mz))
				fx.shake = max(fx.shake, 0.6 * near)
			end
		elseif t >= T.roar and t < T.chase then
			poses.roar(a, now, smooth(between(t, T.roar, T.roar + 0.3)))
		else
			poses.hunch(a, now)
		end
		a:ground(ORIGIN.Y + hop + drop, if drop > 0 then 1 else 0.6, onAllFours)
		local lunging = now < r.lungeUntil
		local glow = if r.monsterShown and t >= T.land + 0.1 then 1 else 0
		a:updateFeatures(glow, glow * (if lunging then 1.8 else 1), 1)
	end
	local f = a.features
	if f then
		f.red.Brightness = if r.monsterShown and t >= T.land then 1.5 + 0.5 * sin(now * 9) else 0
		f.smoke.Rate = if r.running then 8 else 0
	end
	-- every lamp it passes dies
	for _, l in lamps do
		if not l.dead and l.x < r.mx - 1 then
			if r.running and abs(l.x - px) < 90 then
				popLamp(l, r)
			else
				l.dead = true
			end
		end
	end
	-- growls
	if r.running and now >= r.nextGrowl then
		r.nextGrowl = now + rng:NextNumber(3, 6)
		local pick = rng:NextInteger(1, 5)
		play(if pick <= 2 then "Growl" elseif pick <= 4 then "Growl2" else "RoarAlt", { Volume = 2, PlaybackSpeed = rng:NextNumber(0.7, 0.9), RollOffMaxDistance = 160 }, headOf(a))
	end
	return gap
end

local function update(dt)
	if not ctx then
		return
	end
	local phase = story:GetAttribute("Phase")
	local now = os.clock()
	if phase ~= "Chase" then
		if run then
			endRun()
		end
		return
	end
	if not run then
		if not ctx.isCutscene() and not player:GetAttribute("Escaped") and inTunnel() then
			local hum = humanoid()
			if hum and hum.Health > 0 then
				startRun(not everRan)
			end
		end
		return
	end
	local r = run
	local root, hum = rootPart(), humanoid()
	if not root or not hum then
		return
	end
	local t = now - r.startedAt
	local rel = relative(root.Position)
	local px, pz = rel.X, rel.Z
	if now >= (r.nextCollect or 0) then
		r.nextCollect = now + 0.5
		collect()
	end
	updateIntro(r, t, now, hum)
	updateLamps(r, now, px)
	local gap = updateMonster(r, now, dt, px, pz)
	if r.running then
		-- scripted scares
		for i, x in PIPE_DROPS do
			if not r.drops[i] and px >= x - 34 then
				r.drops[i] = true
				dropPipe(r, x)
			end
		end
		for i, x in LUNGES do
			if not r.lunges[i] and px >= x then
				r.lunges[i] = true
				if gap > 13 then
					local duration = min(0.9, (gap - 7) / 14)
					r.lungeUntil = now + duration
					r.recoverUntil = now + duration + 1.3
					play("Roar", { Volume = 2.4, PlaybackSpeed = 0.95, RollOffMaxDistance = 200 }, headOf(monster))
					play("RoarAlt", { Volume = 1.6, RollOffMaxDistance = 200 }, headOf(monster))
					fx.shake = max(fx.shake, 1.1)
					r.punch = 1
					redTint.BackgroundTransparency = 0.65
					camera():SetAttribute("VHSGlitch", now)
				end
			end
		end
		-- wires spitting sparks ahead of you
		if sectionAt(px + 20) == "sparks" and now >= r.nextSpark then
			r.nextSpark = now + rng:NextNumber(0.5, 1.3)
			local options = {}
			for _, l in lamps do
				if not l.dead and l.x > px + 6 and l.x < px + 50 and sectionAt(l.x) == "sparks" then
					table.insert(options, l)
				end
			end
			if #options > 0 then
				local l = options[rng:NextInteger(1, #options)]
				l.burstUntil = now + 0.12
				ctx.sparks(l.part.Position - Vector3.new(0, 0.4, 0), 30)
				play("Arc", { Volume = 0.8, PlaybackSpeed = rng:NextNumber(0.9, 1.3), RollOffMaxDistance = 100 }, l.part.Position)
			end
		end
		-- the alarm: a two-tone klaxon while the lamps pulse red
		if sectionAt(px) == "alarm" and now >= (r.nextAlarm or 0) then
			r.alarmTone = not r.alarmTone
			r.nextAlarm = now + 0.42
			for _, speed in (if r.alarmTone then { 0.62, 0.625 } else { 0.5, 0.505 }) do
				play("Blip", { Volume = 0.55, PlaybackSpeed = speed })
			end
		end
		-- your legs
		hum.WalkSpeed = if now < r.stumbleUntil then STUMBLE_SPEED else RUN_SPEED
		if gap < CATCH_GAP and abs(pz - r.mz) < 6 then
			caught()
		end
	end
	-- looking back while you run
	setLookControls(r, lookHeld and r.running)
	if r.lookControls then
		hum:Move(forward(root.Position), false)
		if UserInputService:IsKeyDown(Enum.KeyCode.Space) then
			hum.Jump = true
		end
	end
	-- body and nerves
	local near = if r.monsterShown then clamp(1 - (gap - 5) / 28, 0, 1) else 0
	if r.heart then
		r.heart.Volume = lerp(r.heart.Volume, lerp(0.08, 0.8, near), min(1, dt * 3))
		r.heart.PlaybackSpeed = lerp(0.85, 1.5, near)
	end
	if r.breath then
		r.breath.Volume = if r.running then 0.12 + 0.22 * near else 0.1
	end
	r.punch *= math.exp(-dt * 2.5)
	r.fov = 74 + 7 * near + 9 * r.punch
	if r.running and hum.MoveDirection.Magnitude > 0.1 then
		r.bobPhase += dt * 11.5
	end
	r.bob = Vector3.new(sin(r.bobPhase) * 0.07, abs(math.cos(r.bobPhase)) * 0.13 - 0.06, 0)
	if not r.caught then
		local pulse = if near > 0.5 then 0.16 * (near - 0.5) * 2 * (0.6 + 0.4 * sin(now * 10)) else 0
		redTint.BackgroundTransparency = lerp(redTint.BackgroundTransparency, 1 - pulse, min(1, dt * 6))
	end
	local cam = camera()
	cam:SetAttribute("VHSInterference", clamp(0.05 + near * 0.45 + (if now < r.lungeUntil then 0.3 else 0), 0, 1))
	cam:SetAttribute("VHSShake", fx.shake)
	fx.shake *= math.exp(-dt * 5)
	fx.roll *= math.exp(-dt * 5)
	fx.pitch *= math.exp(-dt * 6)
	if cam.CameraType == Enum.CameraType.Scriptable then
		camRig.CFrame = cam.CFrame * CFrame.new(0, -0.3, -0.7)
	end
end

-- The camera module works from the last camera position, so the shake and the look back are put
-- on after it and taken off again at the start of the next frame.
local function restoreCamera()
	local cam = camera()
	if cleanCF and cam.CameraType == Enum.CameraType.Custom then
		cam.CFrame = cleanCF
	end
	cleanCF = nil
end

local function cameraEffects(dt)
	local r = run
	local cam = camera()
	if not r or cam.CameraType ~= Enum.CameraType.Custom then
		return
	end
	local want = (lookHeld and r.running) or r.caught or r.escaped
	fx.look = lerp(fx.look, if want then 1 else 0, 1 - math.exp(-dt * (if r.caught or r.escaped then 22 else 12)))
	local s = fx.shake * 0.035
	cleanCF = cam.CFrame
	cam.CFrame = cleanCF
		* CFrame.new(r.bob or Vector3.zero)
		* CFrame.Angles(0, math.pi * smooth(fx.look), 0)
		* CFrame.Angles(fx.pitch + (rng:NextNumber() - 0.5) * s, (rng:NextNumber() - 0.5) * s, fx.roll + (rng:NextNumber() - 0.5) * s * 0.5)
	cam.FieldOfView = r.fov
	camRig.CFrame = cam.CFrame * CFrame.new(0, -0.3, -0.7)
end

-- Running into pipes and crates: a clang, a lurch and a moment of slowness. It hears you.
local function watchCharacter(character)
	local lastHit = 0
	local function onTouched(hit)
		local r = run
		if not r or not r.running then
			return
		end
		local now = os.clock()
		if now - lastHit < 0.9 then
			return
		end
		if hit:GetAttribute("Obstacle") then
			lastHit = now
			r.stumbleUntil = now + 0.6
			fx.shake = max(fx.shake, 1.3)
			fx.roll = (if rng:NextNumber() < 0.5 then -1 else 1) * math.rad(14)
			fx.pitch = math.rad(-11)
			play("Clang", { Volume = 1.3, PlaybackSpeed = rng:NextNumber(0.9, 1.2) }, hit.Position)
			camera():SetAttribute("VHSGlitch", now)
			if monster and rng:NextNumber() < 0.6 then
				play("Growl", { Volume = 2, PlaybackSpeed = 0.8, RollOffMaxDistance = 160 }, headOf(monster))
			end
		elseif hit:GetAttribute("Steam") then
			lastHit = now
			r.stumbleUntil = now + 0.3
			ctx.flash.BackgroundColor3 = Color3.fromRGB(240, 240, 235)
			ctx.flash.BackgroundTransparency = 0.45
			task.delay(0.25, function()
				ctx.flash.BackgroundTransparency = 1
				ctx.flash.BackgroundColor3 = Color3.fromRGB(170, 0, 0)
			end)
		end
	end
	for _, part in character:GetChildren() do
		if part:IsA("BasePart") then
			part.Touched:Connect(onTouched)
		end
	end
	character.ChildAdded:Connect(function(part)
		if part:IsA("BasePart") then
			part.Touched:Connect(onTouched)
		end
	end)
end

function Chase.init(context)
	ctx = context
	tunnel = workspace:WaitForChild("PlumbingTunnel", 30)
	if not tunnel then
		warn("[Chase] no PlumbingTunnel")
		return
	end
	local routeOrigin = tunnel:GetAttribute("KostcoRouteOrigin")
	route = if typeof(routeOrigin) == "Vector3" then KostcoChaseRoute.new(routeOrigin) else nil
	local environment = route and workspace:WaitForChild("KostcoEnvironment", 15)
	tunnelGeometry = environment and environment:WaitForChild("V16Tunnel", 15)
	ORIGIN = routeOrigin or tunnel:GetAttribute("Origin") or Vector3.new(0, -300, 1500)
	collect()
	fxFolder = Instance.new("Folder")
	fxFolder.Name = "ChaseFX"
	fxFolder.Parent = workspace
	-- the camcorder's own light
	camRig = Instance.new("Part")
	camRig.Name = "CamcorderLight"
	camRig.Anchored = true
	camRig.CanCollide = false
	camRig.CanQuery = false
	camRig.CanTouch = false
	camRig.Transparency = 1
	camRig.Size = Vector3.one * 0.2
	camRig.Parent = workspace
	camSpot = Instance.new("SpotLight")
	camSpot.Face = Enum.NormalId.Front
	camSpot.Angle = 60
	camSpot.Range = 38
	camSpot.Brightness = 0.6
	camSpot.Color = Color3.fromRGB(255, 242, 222)
	camSpot.Shadows = true
	camSpot.Enabled = false
	camSpot.Parent = camRig
	camFill = Instance.new("PointLight")
	camFill.Range = 9
	camFill.Brightness = 0.18
	camFill.Color = Color3.fromRGB(255, 236, 214)
	camFill.Enabled = false
	camFill.Parent = camRig
	-- red at the edges when it's close
	redTint = Instance.new("Frame")
	redTint.Name = "ChaseRed"
	redTint.BorderSizePixel = 0
	redTint.BackgroundColor3 = Color3.fromRGB(150, 0, 0)
	redTint.BackgroundTransparency = 1
	redTint.Size = UDim2.fromScale(1, 1)
	redTint.ZIndex = 34
	redTint.Parent = ctx.ui
	-- a button for touch screens
	lookButton = Instance.new("TextButton")
	lookButton.Name = "LookBack"
	lookButton.AnchorPoint = Vector2.new(1, 1)
	lookButton.Position = UDim2.new(1, -24, 1, -190)
	lookButton.Size = UDim2.fromOffset(86, 86)
	lookButton.BackgroundColor3 = Color3.fromRGB(10, 10, 10)
	lookButton.BackgroundTransparency = 0.35
	lookButton.Text = "LOOK\nBACK"
	lookButton.TextColor3 = OSD
	lookButton.FontFace = Font.new("rbxasset://fonts/families/Inconsolata.json", Enum.FontWeight.Bold)
	lookButton.TextScaled = true
	lookButton.AutoButtonColor = false
	lookButton.Visible = false
	lookButton.ZIndex = 45
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = lookButton
	local ring = Instance.new("UIStroke")
	ring.Color = OSD
	ring.Transparency = 0.5
	ring.Thickness = 2
	ring.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	ring.Parent = lookButton
	lookButton.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			lookHeld = true
		end
	end)
	lookButton.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			lookHeld = false
		end
	end)
	lookButton.Parent = ctx.ui
	pcall(function()
		controls = require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule")):GetControls()
	end)
	player.CharacterAdded:Connect(function(character)
		endRun()
		watchCharacter(character)
	end)
	if player.Character then
		task.spawn(watchCharacter, player.Character)
	end
	player:GetAttributeChangedSignal("Escaped"):Connect(function()
		if player:GetAttribute("Escaped") then
			task.spawn(escaped)
		end
	end)
	RunService:BindToRenderStep("ChaseCameraRestore", Enum.RenderPriority.First.Value, restoreCamera)
	RunService:BindToRenderStep("ChaseCameraEffects", Enum.RenderPriority.Camera.Value + 1, cameraEffects)
	RunService.RenderStepped:Connect(update)
end

function Chase.isRunning()
	return run ~= nil
end

return Chase
