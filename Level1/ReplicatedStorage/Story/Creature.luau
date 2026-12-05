-- Creature (client): local copies of the story's actors (MustacheSheepp0 and the sad noob), and
-- the transformation that stretches MustacheSheepp0 into the monster: limbs lengthening, the
-- black suit burning away, pale grey skin, ribs, claws, a long skull with a black mouth and
-- red eyes that throw streaks of light. Used by StoryClient (cutscene) and StoryChase (tunnel).
--
-- Poses are written straight onto the Motor6Ds every frame (no animation assets needed).
-- Angles are degrees: +X swings a limb forward, leans the body back, tips the head up.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local story = ReplicatedStorage:WaitForChild("Story")
local Costume = require(story:WaitForChild("MustacheCostume"))

local rng = Random.new()
local rad, sin, cos, abs, clamp, max, min = math.rad, math.sin, math.cos, math.abs, math.clamp, math.max, math.min
local TAU = math.pi * 2

local function E(x, y, z)
	return CFrame.Angles(rad(x), rad(y), rad(z))
end
local function lerp(a, b, t)
	return a + (b - a) * t
end
local function smooth(t)
	t = clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end
local function between(t, a, b)
	return clamp((t - a) / (b - a), 0, 1)
end

local Creature = {}
Creature.__index = Creature
Creature.E, Creature.lerp, Creature.smooth, Creature.between = E, lerp, smooth, between

local SKIN = Color3.fromRGB(150, 160, 174)
local SKIN_DARK = Color3.fromRGB(86, 92, 106)
local SKIN_PALE = Color3.fromRGB(190, 196, 204)
local EYE_RED = Color3.fromRGB(255, 30, 20)
local EYE_WHITE = Color3.fromRGB(246, 244, 255)
Creature.EYE_RED = EYE_RED

function Creature.new(source)
	local template = source
	if type(source) == "string" then
		local folder = story:FindFirstChild("Actors") or story:WaitForChild("Actors", 10)
		template = folder and folder:FindFirstChild(source)
	end
	if not template then
		return nil
	end
	local model = template:Clone()
	for _, d in model:GetDescendants() do
		if d:IsA("BaseScript") or d:IsA("Sound") or d:IsA("ProximityPrompt") or d:IsA("ParticleEmitter") or d:IsA("Light") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
		end
	end
	local hum = model:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		hum.BreakJointsOnDeath = false
		hum.RequiresNeck = false
		-- otherwise the Humanoid quietly resizes the body back to normal
		pcall(function()
			hum.AutomaticScalingEnabled = false
		end)
		pcall(function()
			hum.EvaluateStateMachine = false
		end)
		local animator = hum:FindFirstChildOfClass("Animator")
		if animator then
			animator:Destroy()
		end
		for _, v in hum:GetChildren() do
			if v:IsA("NumberValue") then
				v:Destroy() -- scale values
			end
		end
	end
	local root = model:FindFirstChild("HumanoidRootPart") or model:FindFirstChild("Torso")
	root.Anchored = true
	if root.Name == "HumanoidRootPart" then
		root.Transparency = 1
	end
	model.PrimaryPart = root
	local self = setmetatable({
		costume = Costume.bind(model),
		kostcoCostume = model:GetAttribute("KostcoCostumeVersion") ~= nil,
		model = model,
		root = root,
		motors = {},
		joints = {},
		base = {},
		scale = {},
		progress = 0,
		twitch = {},
		nextTwitch = 0,
		jaw = 0,
	}, Creature)
	for _, d in model:GetDescendants() do
		if d:IsA("Motor6D") then
			self.motors[d.Name] = d
			self.joints[d] = { c0 = d.C0, c1 = d.C1 }
		end
	end
	for _, d in model:GetChildren() do
		if d:IsA("BasePart") then
			self.base[d] = { size = d.Size, color = d.Color }
		end
	end
	return self
end

function Creature:place(cframe, parent)
	self.model:PivotTo(cframe)
	local target = parent or workspace
	if self.model.Parent ~= target then
		self.model.Parent = target
	end
	if self.progress > 0 then
		self:applySizes(self.progress) -- re-apply after parenting, just in case
	end
end

function Creature:set(name, cframe)
	local motor = self.motors[name]
	if motor then
		motor.Transform = cframe
	end
end

function Creature:part(name)
	return self.model:FindFirstChild(name)
end

-- Keeps the lowest foot (or hand, when it's on all fours) on the floor.
function Creature:ground(floorY, rate, withHands)
	local lowest = math.huge
	local names = if withHands
		then { "LeftFoot", "RightFoot", "LeftHand", "RightHand" }
		else { "LeftFoot", "RightFoot", "Left Leg", "Right Leg" }
	for _, name in names do
		local p = self.model:FindFirstChild(name)
		if p then
			-- lowest corner of the part's box
			local cf, s = p.CFrame, p.Size * 0.5
			local reach = abs(cf.RightVector.Y) * s.X + abs(cf.UpVector.Y) * s.Y + abs(cf.LookVector.Y) * s.Z
			lowest = min(lowest, p.Position.Y - reach)
		end
	end
	if lowest < math.huge then
		self.root.CFrame += Vector3.new(0, (floorY - lowest) * (rate or 0.4), 0)
	end
end

function Creature:destroy()
	self.model:Destroy()
end

-- Quick random joint snaps that hold for a moment (convulsing, struggling).
function Creature:twitchOffsets(now, strength, rate)
	if now >= self.nextTwitch then
		self.nextTwitch = now + (rate or 0.08)
		for _, name in { "Waist", "Neck", "RightShoulder", "LeftShoulder", "RightElbow", "LeftElbow", "RightWrist", "LeftWrist" } do
			self.twitch[name] = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), rng:NextNumber(-1, 1)) * strength
		end
	end
	return self.twitch
end

----------------------------------------------------------------------
-- The transformation
----------------------------------------------------------------------

local function limbFactor(name, p, kostco)
	if kostco then
		-- V18 final form (ref 05): a thin, very tall silhouette. Arms long enough to hang past the
		-- knees, legs like stilts, a narrow chest, an oval head pushed forward on a long neck.
		-- The early part of the curve stays close to the host so phase 2 still reads as "him".
		local q = p * p * (3 - 2 * p) -- most of the stretching happens late
		if name:find("UpperArm") or name:find("LowerArm") then
			return Vector3.new(1 - 0.46 * q, 1 + 1.3 * q, 1 - 0.46 * q)
		elseif name:find("Hand") then
			return Vector3.new(1 - 0.25 * q, 1 + 0.7 * q, 1 - 0.35 * q)
		elseif name:find("UpperLeg") or name:find("LowerLeg") then
			return Vector3.new(1 - 0.4 * q, 1 + 0.85 * q, 1 - 0.4 * q)
		elseif name:find("Foot") then
			return Vector3.new(1 - 0.3 * q, 1, 1 + 0.1 * q)
		elseif name == "Head" then
			return Vector3.new(1 - 0.1 * q, 1 + 0.42 * q, 1 - 0.04 * q)
		elseif name == "UpperTorso" then
			return Vector3.new(1 - 0.3 * q, 1 + 0.45 * q, 1 - 0.28 * q)
		elseif name == "LowerTorso" then
			return Vector3.new(1 - 0.42 * q, 1 + 0.32 * q, 1 - 0.36 * q)
		end
		return Vector3.one
	end
	if name:find("UpperArm") or name:find("LowerArm") then
		return Vector3.new(1 - 0.32 * p, 1 + 1.3 * p, 1 - 0.32 * p)
	elseif name:find("Hand") then
		return Vector3.new(1 + 0.1 * p, 1 + 1.0 * p, 1 + 0.15 * p)
	elseif name:find("UpperLeg") or name:find("LowerLeg") then
		return Vector3.new(1 - 0.28 * p, 1 + 0.7 * p, 1 - 0.28 * p)
	elseif name:find("Foot") then
		return Vector3.new(1 - 0.12 * p, 1, 1 + 0.35 * p)
	elseif name == "UpperTorso" then
		return Vector3.new(1 - 0.34 * p, 1 + 0.32 * p, 1 - 0.3 * p)
	elseif name == "LowerTorso" then
		return Vector3.new(1 - 0.42 * p, 1 + 0.2 * p, 1 - 0.34 * p)
	elseif name == "Head" then
		return Vector3.new(1 - 0.14 * p, 1 + 0.45 * p, 1 + 0.06 * p)
	end
	return Vector3.one
end

local function skinFor(name)
	if name:find("Hand") or name:find("Foot") or name:find("LowerArm") then
		return if name:find("LowerArm") then SKIN:Lerp(SKIN_DARK, 0.45) else SKIN_DARK
	elseif name == "Head" then
		return SKIN_PALE
	end
	return SKIN
end

local function newPart(props)
	local p = Instance.new("Part")
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Massless = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		p[k] = v
	end
	return p
end

local function weldTo(host, part)
	local w = Instance.new("Weld")
	w.Part0 = host
	w.Part1 = part
	w.Parent = part
	return w
end

-- Eyes, eye streaks, mouth, ribs, claws, a red glow and smoke.
function Creature:growFeatures()
	if self.features then
		return
	end
	local head = self:part("Head")
	local torso = self:part("UpperTorso")
	if not head or not torso then
		return
	end
	local f = { eyes = {}, claws = {}, ribs = {} }
	for i, side in { -1, 1 } do
		local eye = newPart({ Name = "Eye", Shape = Enum.PartType.Ball, Size = Vector3.one * 0.17, Material = Enum.Material.Neon, Color = EYE_RED })
		local weld = weldTo(head, eye)
		local halo = newPart({ Name = "EyeHalo", Shape = Enum.PartType.Ball, Size = Vector3.one * 0.42, Material = Enum.Material.Neon, Color = EYE_RED, Transparency = 1 })
		local haloWeld = weldTo(eye, halo)
		haloWeld.C0 = CFrame.identity
		local glow = Instance.new("PointLight")
		glow.Color = EYE_RED
		glow.Range = 4
		glow.Brightness = 0
		glow.Parent = eye
		local a0 = Instance.new("Attachment")
		a0.Parent = eye
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(side * 8, 0.04, 0)
		a1.Parent = eye
		local beam = Instance.new("Beam")
		beam.Attachment0 = a0
		beam.Attachment1 = a1
		beam.Color = ColorSequence.new(EYE_RED)
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.FaceCamera = true
		beam.Width0 = 0.09
		beam.Width1 = 0.01
		beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.05), NumberSequenceKeypoint.new(1, 1) })
		beam.Enabled = false
		beam.Parent = eye
		eye.Parent = self.model
		halo.Parent = self.model
		f.eyes[i] = { part = eye, weld = weld, side = side, glow = glow, beam = beam, halo = halo }
	end
	local mouth = newPart({ Name = "Mouth", Size = Vector3.one * 0.2, Color = Color3.fromRGB(10, 6, 8) })
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = mouth
	f.mouth = { part = mouth, mesh = mesh, weld = weldTo(head, mouth) }
	mouth.Parent = self.model
	-- ribs showing through the skin
	for k = 1, 5 do
		for _, side in { -1, 1 } do
			local rib = newPart({ Name = "Rib", Size = Vector3.new(0.4, 0.06, 0.05), Color = Color3.fromRGB(96, 102, 116), Material = Enum.Material.SmoothPlastic })
			rib.Parent = self.model
			table.insert(f.ribs, { part = rib, weld = weldTo(torso, rib), k = k, side = side })
		end
	end
	if self.kostcoCostume then
		-- the final form's grin (ref 05): a wide white crescent of teeth, and a long neck
		f.teeth = {}
		for k = 1, 13 do
			local tooth = newPart({ Name = "Tooth", Size = Vector3.new(0.07, 0.16, 0.04), Material = Enum.Material.Neon, Color = EYE_WHITE, Transparency = 1 })
			tooth.Parent = self.model
			table.insert(f.teeth, { part = tooth, weld = weldTo(head, tooth), k = k })
		end
		local grin = newPart({ Name = "GrinGap", Size = Vector3.new(0.2, 0.05, 0.03), Material = Enum.Material.Neon, Color = EYE_WHITE, Transparency = 1 })
		grin.Parent = self.model
		f.grin = { part = grin, weld = weldTo(head, grin) }
		local stalk = newPart({ Name = "NeckStalk", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.1, 0.5, 0.5), Color = Color3.fromRGB(17, 15, 20), Material = Enum.Material.SmoothPlastic, Transparency = 1 })
		stalk.Parent = self.model
		f.stalk = { part = stalk, weld = weldTo(head, stalk) }
	end
	for _, handName in { "RightHand", "LeftHand" } do
		local hand = self:part(handName)
		if hand then
			for k = 1, (if self.kostcoCostume then 5 else 4) do
				local claw = newPart({ Name = "Claw", Size = Vector3.new(0.07, 0.1, 0.07), Color = Color3.fromRGB(16, 12, 12), Material = Enum.Material.SmoothPlastic })
				claw.Parent = self.model
				table.insert(f.claws, { part = claw, weld = weldTo(hand, claw), hand = hand, k = k })
			end
		end
	end
	local red = Instance.new("PointLight")
	red.Color = Color3.fromRGB(255, 40, 30)
	red.Range = 22
	red.Brightness = 0
	red.Shadows = true
	red.Parent = torso
	f.red = red
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(10, 8, 10))
	smoke.LightInfluence = 0.4
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 4.5) })
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
	smoke.Lifetime = NumberRange.new(0.8, 1.6)
	smoke.Speed = NumberRange.new(2, 6)
	smoke.SpreadAngle = Vector2.new(180, 180)
	smoke.Rate = 0
	smoke.Parent = torso
	f.smoke = smoke
	self.features = f
end

-- glow 0..1 lights the eyes and mouth, beams 0..2 the streaks, clawLength in studs.
function Creature:updateFeatures(glow, beams, clawLength)
	local f = self.features
	if not f then
		return
	end
	local head = self:part("Head")
	local torso = self:part("UpperTorso")
	if not head or not torso then
		return
	end
	local hs = head.Size
	local ts = torso.Size
	local void = if self.kostcoCostume then smooth(between(self.progress, 0.64, 0.93)) else 0
	glow = max(glow, void * 0.58)
	beams *= 1 - void
	for _, eye in f.eyes do
		eye.weld.C0 = CFrame.new(eye.side * hs.X * 0.2, hs.Y * 0.08, -hs.Z * 0.49)
		eye.part.Transparency = 1 - clamp(glow * 3, 0, 1)
		eye.halo.Transparency = 1 - 0.18 * clamp(glow, 0, 1) * (1 - void)
		local color = EYE_RED:Lerp(EYE_WHITE, void)
		eye.part.Color = color
		eye.halo.Color = color
		eye.glow.Color = color
		eye.glow.Brightness = 0.75 * glow
		if self.kostcoCostume then
			eye.weld.C0 -= Vector3.new(0, 0, hs.Z * 0.07)
		end
		eye.beam.Enabled = beams > 0.01
		eye.beam.Width0 = 0.04 + 0.1 * beams
	end
	f.mouth.weld.C0 = CFrame.new(0, -hs.Y * 0.26, -hs.Z * 0.47)
	f.mouth.mesh.Scale = Vector3.new(hs.X * 0.34, hs.Y * 0.24 * (1 + 0.9 * (self.jaw or 0)), 0.15) / 0.2
	f.mouth.part.Transparency = 1 - clamp(glow * 2.5, 0, 1) * (1 - void)
	local ribAlpha = clamp((self.progress - 0.45) * 3, 0, 1)
	for _, rib in f.ribs do
		local y = ts.Y * (0.28 - rib.k * 0.1)
		rib.part.Size = Vector3.new(ts.X * 0.3, 0.06, 0.05)
		rib.weld.C0 = CFrame.new(rib.side * ts.X * 0.2, y, -ts.Z * 0.5) * E(0, 0, rib.side * (18 + rib.k * 3))
		rib.part.Transparency = 1 - ribAlpha * 0.9 * (1 - 0.8 * void)
	end
	for _, claw in f.claws do
		local s = claw.hand.Size
		if self.kostcoCostume then
			-- long tendril fingers that hang and splay, the same black as the body
			local spread = (claw.k - 3)
			local length = max(clawLength * (1 + 4.2 * void) * (1 - 0.12 * abs(spread)), 0.05)
			claw.part.Size = Vector3.new(0.06, length, 0.06)
			claw.part.Color = Color3.fromRGB(12, 10, 14)
			claw.weld.C0 = CFrame.new(spread * s.X * 0.18, -s.Y * 0.45, 0) * E(10 + 4 * abs(spread), 0, spread * (6 + 6 * void)) * CFrame.new(0, -length * 0.5, 0)
		else
			local x = (claw.k - 2.5) * s.X * 0.24
			local length = max(clawLength * (if claw.k == 1 or claw.k == 4 then 0.8 else 1), 0.05)
			claw.part.Size = Vector3.new(0.07, length, 0.07)
			claw.weld.C0 = CFrame.new(x, -s.Y * 0.5, -s.Z * 0.1) * E(22, 0, (claw.k - 2.5) * 7) * CFrame.new(0, -length * 0.5, 0)
		end
		claw.part.Transparency = if clawLength < 0.08 then 1 else 0
	end
	if f.teeth then
		-- the grin: an upturned arc across the lower face, jagged teeth alternating top and bottom
		local show = 1 - void
		local n = #f.teeth
		local open = 0.05 + 0.07 * (self.jaw or 0)
		for _, t in f.teeth do
			local u = (t.k - 1) / (n - 1) * 2 - 1 -- -1..1 across the face
			local a = u * rad(64)
			local x = sin(a) * hs.X * 0.43
			local y = -hs.Y * 0.14 + (1 - cos(a)) * hs.Y * 0.2
			local z = -hs.Z * 0.6 * cos(a * 0.9)
			local up = if t.k % 2 == 0 then open else -open
			t.part.Size = Vector3.new(hs.X * 0.06, hs.Y * (0.06 + 0.035 * (1 - abs(u))), 0.05)
			t.weld.C0 = CFrame.new(x, y + up * 0.5, z) * E(0, -math.deg(a) * 0.85, u * 14 + (if up > 0 then 180 else 0))
			t.part.Transparency = show
		end
		f.grin.part.Size = Vector3.new(hs.X * 0.5, 0.025, 0.03)
		f.grin.weld.C0 = CFrame.new(0, -hs.Y * 0.14 + 0.01, -hs.Z * 0.6)
		f.grin.part.Transparency = 1 - 0.5 * void
		for _, eye in f.eyes do
			eye.part.Size = Vector3.one * lerp(0.17, 0.11, void) -- small, set wide: two pin-pricks
			eye.weld.C0 = CFrame.new(eye.side * hs.X * lerp(0.2, 0.17, void), hs.Y * lerp(0.08, 0.14, void), -hs.Z * lerp(0.49, 0.6, void))
		end
		-- the neck: from under the jaw down to the collar, bent forward
		local q = smooth(between(self.progress, 0.35, 1))
		local len = 0.25 + 0.55 * q * hs.Y
		f.stalk.part.Size = Vector3.new(len, hs.X * 0.38, hs.X * 0.38)
		f.stalk.weld.C0 = CFrame.new(0, -hs.Y * 0.42, hs.Z * 0.05) * E(-24, 0, 90) * CFrame.new(-len * 0.45, 0, 0)
		f.stalk.part.Transparency = if q > 0.05 then 0 else 1
	end
end

-- Body proportions for progress p. `self.size` scales the finished monster (the tunnel is low).
function Creature:applySizes(p)
	local g = (1 + (if self.kostcoCostume then 0.55 else 0.75) * p) * lerp(1, self.size or 1, p)
	for part, base in self.base do
		local s = limbFactor(part.Name, p, self.kostcoCostume) * g
		part.Size = base.size * s
		self.scale[part] = s
	end
	for joint, base in self.joints do
		local s0 = self.scale[joint.Part0] or Vector3.one * g
		local s1 = self.scale[joint.Part1] or Vector3.one * g
		joint.C0 = CFrame.new(base.c0.Position * s0) * base.c0.Rotation
		joint.C1 = CFrame.new(base.c1.Position * s1) * base.c1.Rotation
		if self.kostcoCostume and joint.Name == "Neck" then
			-- the neck draws out of the collar: the head rides up and forward (NeckStalk fills the gap)
			local q = smooth(between(p, 0.35, 1))
			joint.C0 *= CFrame.new(0, 0.75 * q * g, -0.55 * q * g) * E(-14 * q, 0, 0)
		end
	end
end

-- p = 0 is MustacheSheepp0, p = 1 the finished monster. `instant` skips the falling mask etc.
function Creature:transform(p, instant)
	self:applySizes(p)
	for part, base in self.base do
		if part.Name ~= "HumanoidRootPart" then
			local tint = if self.kostcoCostume then Color3.fromRGB(17, 15, 20) else skinFor(part.Name)
			part.Color = base.color:Lerp(tint, smooth(between(p, 0.25, 0.80)))
			part.Reflectance = 0.04 * p
		end
	end
	-- the clothes go, textures go, the face goes
	if p > 0.03 and not self.stripped then
		self.stripped = true
		for _, d in self.model:GetChildren() do
			if d:IsA("Clothing") or d:IsA("BodyColors") or d:IsA("ShirtGraphic") then
				d:Destroy()
			end
		end
		for part in self.base do
			if part:IsA("MeshPart") then
				pcall(function()
					part.TextureID = ""
				end)
			end
			for _, d in part:GetChildren() do
				if d:IsA("Decal") or d:IsA("SurfaceAppearance") then
					d:Destroy()
				end
			end
			part.Material = Enum.Material.SmoothPlastic
		end
	end
	-- the black suit burns away into smoke; the mask drops off
	for _, accessory in self.model:GetChildren() do
		if accessory:IsA("Accessory") then
			local handle = accessory:FindFirstChild("Handle")
			local lower = accessory.Name:lower()
			local isMask = lower:find("head") ~= nil or lower:find("eye") ~= nil or lower:find("hat") ~= nil or lower:find("hair") ~= nil
			if instant then
				accessory:Destroy()
			elseif handle and not isMask then
				handle.Transparency = smooth(between(p, 0.04, 0.42))
				if p >= 0.42 then
					accessory:Destroy()
				end
			elseif handle and isMask and p >= 0.3 and not accessory:GetAttribute("Dropped") then
				accessory:SetAttribute("Dropped", true)
				for _, w in handle:GetChildren() do
					if w:IsA("JointInstance") or w:IsA("WeldConstraint") or w:IsA("RigidConstraint") then
						w:Destroy()
					end
				end
				handle.CanCollide = true
				handle.Massless = false
				handle.Anchored = false
				handle.AssemblyLinearVelocity = Vector3.new(rng:NextNumber(-4, 4), 7, rng:NextNumber(-6, -2))
				handle.AssemblyAngularVelocity = Vector3.new(rng:NextNumber(-7, 7), rng:NextNumber(-7, 7), rng:NextNumber(-7, 7))
				task.delay(5, function()
					accessory:Destroy()
				end)
			end
		end
	end
	if p > 0.25 or instant then
		self:growFeatures()
	end
	if self.kostcoCostume and (self.costumeProgress ~= p or self.costumeSize ~= self.size) then
		self.costumeProgress, self.costumeSize = p, self.size
		Costume.morph(self.costume, p, self.scale)
		self.model:SetAttribute("VisualPhase", if p >= 0.85 then 3 else 2)
	end
	self.progress = p
end

----------------------------------------------------------------------
-- Poses
----------------------------------------------------------------------

local poses = {}
Creature.poses = poses

local ALL = { "Root", "Waist", "Neck", "RightShoulder", "LeftShoulder", "RightElbow", "LeftElbow", "RightWrist", "LeftWrist", "RightHip", "LeftHip", "RightKnee", "LeftKnee", "RightAnkle", "LeftAnkle" }

function poses.reset(a)
	for _, name in ALL do
		a:set(name, CFrame.identity)
	end
end

-- MustacheSheepp0 standing politely, head slowly tilting.
function poses.stand(a, t, tilt)
	local breath = sin(t * TAU * 0.25)
	poses.reset(a)
	a:set("Root", CFrame.new(0, breath * 0.02, 0))
	a:set("Waist", E(-3 + breath, 0, tilt * 0.2))
	a:set("Neck", E(-8, tilt * 0.3, tilt))
	a:set("RightShoulder", E(3, 0, 5))
	a:set("LeftShoulder", E(3, 0, -5))
	a:set("RightElbow", E(8, 0, 0))
	a:set("LeftElbow", E(8, 0, 0))
end

-- Doubled over and jerking as the body breaks and grows.
function poses.convulse(a, now, amount, arch)
	local tw = a:twitchOffsets(now, amount, 0.07)
	local wave = sin(now * 9)
	local back = arch or 0 -- 0 = folded forward, 1 = arching back
	a:set("Root", CFrame.new(0, -0.25 * amount, 0) * E(lerp(-14, 6, back) * amount, 0, tw.Waist.Z * 5))
	a:set("Waist", E(lerp(-34, 26, back) * amount + wave * 14 * amount + tw.Waist.X * 10, tw.Waist.Y * 14, tw.Waist.Z * 12))
	a:set("Neck", E(lerp(22, 34, back) * amount + tw.Neck.X * 34, tw.Neck.Y * 50, tw.Neck.Z * 42))
	a:set("RightShoulder", E(20 * amount + tw.RightShoulder.X * 32, 0, 30 * amount + tw.RightShoulder.Z * 22))
	a:set("LeftShoulder", E(20 * amount + tw.LeftShoulder.X * 32, 0, -30 * amount + tw.LeftShoulder.Z * 22))
	a:set("RightElbow", E(30 * amount + abs(tw.RightElbow.X) * 34, 0, 0))
	a:set("LeftElbow", E(30 * amount + abs(tw.LeftElbow.X) * 34, 0, 0))
	a:set("RightWrist", E(tw.RightWrist.X * 50, 0, tw.RightWrist.Z * 30))
	a:set("LeftWrist", E(tw.LeftWrist.X * 50, 0, tw.LeftWrist.Z * 30))
	a:set("RightHip", E(22 * amount, 0, 8 * amount))
	a:set("LeftHip", E(22 * amount, 0, -8 * amount))
	a:set("RightKnee", E(-38 * amount, 0, 0))
	a:set("LeftKnee", E(-38 * amount, 0, 0))
	a:set("RightAnkle", E(16 * amount, 0, 0))
	a:set("LeftAnkle", E(16 * amount, 0, 0))
	a.jaw = 0.5 * amount
end

-- Reared up, arms flung wide, screaming.
function poses.roar(a, now, k)
	local shake = sin(now * 43) * 0.5 + sin(now * 29 + 1) * 0.5
	a:set("Root", CFrame.new(0, -0.3 * k, 0) * E(4 * k, 0, 0))
	a:set("Waist", E(26 * k, 0, 0))
	a:set("Neck", E(42 * k + shake * 6, shake * 5, shake * 4))
	a:set("RightShoulder", E(40 * k, 0, 112 * k + shake * 4))
	a:set("LeftShoulder", E(40 * k, 0, -112 * k - shake * 4))
	a:set("RightElbow", E(16 * k, 0, 0))
	a:set("LeftElbow", E(16 * k, 0, 0))
	a:set("RightWrist", E(-32 * k, 0, 0))
	a:set("LeftWrist", E(-32 * k, 0, 0))
	a:set("RightHip", E(16 * k, 0, 10 * k))
	a:set("LeftHip", E(16 * k, 0, -10 * k))
	a:set("RightKnee", E(-26 * k, 0, 0))
	a:set("LeftKnee", E(-26 * k, 0, 0))
	a:set("RightAnkle", E(10 * k, 0, 0))
	a:set("LeftAnkle", E(10 * k, 0, 0))
	a.jaw = k
end

-- Hunched and predatory, long arms hanging in front.
function poses.hunch(a, now)
	local breath = sin(now * TAU * 0.6)
	a:set("Root", CFrame.new(0, -0.2, 0) * E(-18, 0, 0))
	a:set("Waist", E(-30 + breath * 3, 0, 0))
	a:set("Neck", E(44, sin(now * 1.3) * 8, 0))
	a:set("RightShoulder", E(34, 0, 10))
	a:set("LeftShoulder", E(34, 0, -10))
	a:set("RightElbow", E(18, 0, 0))
	a:set("LeftElbow", E(18, 0, 0))
	a:set("RightWrist", E(10, 0, 0))
	a:set("LeftWrist", E(10, 0, 0))
	a:set("RightHip", E(28, 0, 6))
	a:set("LeftHip", E(28, 0, -6))
	a:set("RightKnee", E(-38, 0, 0))
	a:set("LeftKnee", E(-38, 0, 0))
	a:set("RightAnkle", E(10, 0, 0))
	a:set("LeftAnkle", E(10, 0, 0))
	a.jaw = 0.25 + 0.1 * breath
end

-- Reaching out with the right hand (k 0..1), then curling it back up to the mouth (lift 0..1).
function poses.grab(a, k, lift)
	a:set("Root", CFrame.new(0, -0.5 * k, 0) * E(-20 * k + 12 * lift, 0, 0))
	a:set("Waist", E(-40 * k + 30 * lift, 0, 0))
	a:set("Neck", E(40 * k - 22 * lift, 0, 0))
	a:set("RightShoulder", E(lerp(100 * k, 104, lift), 0, lerp(12, 4, lift)))
	a:set("RightElbow", E(lerp(10, 132, lift), 0, 0))
	a:set("RightWrist", E(lerp(-20, -40, lift), 0, 0))
	a:set("LeftShoulder", E(40 * k, 0, -26 * k))
	a:set("LeftElbow", E(24, 0, 0))
	a:set("LeftWrist", E(0, 0, 0))
	a:set("RightHip", E(34 * k, 0, 6))
	a:set("LeftHip", E(10 * k, 0, -6))
	a:set("RightKnee", E(-40 * k, 0, 0))
	a:set("LeftKnee", E(-20 * k, 0, 0))
	a:set("RightAnkle", E(0, 0, 0))
	a:set("LeftAnkle", E(0, 0, 0))
	a.jaw = lift
end

-- Upright sprint: long legs, body pitched forward, arms raking at the air. phase 0..1.
function poses.run(a, phase)
	local s, c = sin(phase * TAU), cos(phase * TAU)
	local s2 = sin(phase * TAU * 2)
	a:set("Root", CFrame.new(0, 0.45 * abs(c), 0) * E(-26 - 4 * s2, 10 * s, 3 * s))
	a:set("Waist", E(-18, -14 * s, -3 * s))
	a:set("Neck", E(40 + 6 * s2, 10 * s, 0))
	a:set("RightHip", E(30 + 55 * s, 0, 5))
	a:set("LeftHip", E(30 - 55 * s, 0, -5))
	a:set("RightKnee", E(-12 - 92 * clamp(0.25 - s, 0, 1.25) / 1.25, 0, 0))
	a:set("LeftKnee", E(-12 - 92 * clamp(0.25 + s, 0, 1.25) / 1.25, 0, 0))
	a:set("RightAnkle", E(14 + 26 * max(0, -s), 0, 0))
	a:set("LeftAnkle", E(14 + 26 * max(0, s), 0, 0))
	a:set("RightShoulder", E(34 - 68 * s, 0, 22 + 8 * abs(s)))
	a:set("LeftShoulder", E(34 + 68 * s, 0, -22 - 8 * abs(s)))
	a:set("RightElbow", E(16 + 36 * max(0, s), 0, 0))
	a:set("LeftElbow", E(16 + 36 * max(0, -s), 0, 0))
	a:set("RightWrist", E(26, 0, -10))
	a:set("LeftWrist", E(26, 0, 10))
	a.jaw = 0.55 + 0.15 * s2
end

-- Bounding on all fours, long arms clawing at the floor ahead. phase 0..1.
function poses.gallop(a, phase)
	local s, c = sin(phase * TAU), cos(phase * TAU)
	local s2 = sin(phase * TAU * 2)
	a:set("Root", CFrame.new(0, 0.5 * abs(c), 0) * E(-62 + 5 * s2, 6 * s, 0))
	a:set("Waist", E(-24 - 6 * s2, -8 * s, 0))
	a:set("Neck", E(78 - 6 * s2, 6 * s, 0))
	-- diagonal pairs: right arm with left leg
	a:set("RightShoulder", E(118 + 34 * s, 0, 14))
	a:set("LeftShoulder", E(118 - 34 * s, 0, -14))
	a:set("RightElbow", E(14 + 30 * max(0, -s), 0, 0))
	a:set("LeftElbow", E(14 + 30 * max(0, s), 0, 0))
	a:set("RightWrist", E(-28, 0, -6))
	a:set("LeftWrist", E(-28, 0, 6))
	a:set("RightHip", E(66 - 36 * s, 0, 10))
	a:set("LeftHip", E(66 + 36 * s, 0, -10))
	a:set("RightKnee", E(-36 - 62 * max(0, s), 0, 0))
	a:set("LeftKnee", E(-36 - 62 * max(0, -s), 0, 0))
	a:set("RightAnkle", E(24, 0, 0))
	a:set("LeftAnkle", E(24, 0, 0))
	a.jaw = 0.7 + 0.2 * s2
end

-- The sad noob (R6): cowering with his arms up, or struggling.
function poses.noob(n, now, struggle)
	local shiver = sin(now * 47) * 3
	if struggle > 0 then
		local f = sin(now * 17)
		n:set("Right Shoulder", CFrame.Angles(0, 0, rad(100 + 60 * f)))
		n:set("Left Shoulder", CFrame.Angles(0, 0, rad(-100 + 60 * f)))
		n:set("Right Hip", CFrame.Angles(0, 0, rad(40 * sin(now * 13))))
		n:set("Left Hip", CFrame.Angles(0, 0, rad(40 * sin(now * 13))))
	else
		n:set("Right Shoulder", CFrame.Angles(0, 0, rad(150 + shiver)))
		n:set("Left Shoulder", CFrame.Angles(0, 0, rad(-150 - shiver)))
		n:set("Right Hip", CFrame.Angles(0, 0, rad(12)))
		n:set("Left Hip", CFrame.Angles(0, 0, rad(-12)))
	end
end

----------------------------------------------------------------------
-- The aura MustacheSheepp0 wears once he stops pretending (works on any rig)
----------------------------------------------------------------------

function Creature.buildAura(model)
	local torso = model:FindFirstChild("UpperTorso") or model:FindFirstChild("Torso")
	local head = model:FindFirstChild("Head")
	if not torso or not head or model:FindFirstChild("AuraOutline") then
		return nil
	end
	local aura = { eyes = {}, smoke = {} }
	for i, host in { torso, model:FindFirstChild("LowerTorso") or torso } do
		local smoke = Instance.new("ParticleEmitter")
		smoke.Name = "AuraSmoke"
		smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
		smoke.Color = ColorSequence.new(Color3.fromRGB(6, 4, 6))
		smoke.LightInfluence = 0
		smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, if i == 1 then 3 else 4.2) })
		smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.5), NumberSequenceKeypoint.new(1, 1) })
		smoke.Lifetime = NumberRange.new(1.6, 2.8)
		smoke.Speed = NumberRange.new(0.3, 1.1)
		smoke.SpreadAngle = Vector2.new(180, 180)
		smoke.Acceleration = if i == 1 then Vector3.new(0, 1.1, 0) else Vector3.new(0, -0.6, 0)
		smoke.Drag = 1.4
		smoke.Rotation = NumberRange.new(0, 360)
		smoke.RotSpeed = NumberRange.new(-25, 25)
		smoke.Rate = 0
		smoke.Parent = host
		table.insert(aura.smoke, smoke)
	end
	-- red pin-prick eyes: in the eye holes of a mask if he wears one, else on his eyes or face
	local anchor, offset, spread = head, CFrame.new(0, head.Size.Y * 0.08, -head.Size.Z * 0.5), 0.22
	local mask, eyes
	for _, acc in model:GetChildren() do
		local handle = acc:IsA("Accessory") and acc:FindFirstChild("Handle")
		if handle then
			local name = acc.Name:lower()
			if name:find("eye") then
				eyes = handle
			elseif name:find("head") or name:find("mask") or name:find("face") then
				mask = handle
			end
		end
	end
	if mask then
		anchor, offset = mask, CFrame.new(0, mask.Size.Y * 0.1, -mask.Size.Z * 0.5 + 0.06)
	elseif eyes then
		anchor, offset = eyes, CFrame.new(0, 0, -eyes.Size.Z * 0.5)
	end
	for _, side in { -1, 1 } do
		local eye = newPart({ Name = "AuraEye", Shape = Enum.PartType.Ball, Size = Vector3.one * 0.14, Material = Enum.Material.Neon, Color = EYE_RED, Transparency = 1 })
		local w = weldTo(anchor, eye)
		w.C0 = offset * CFrame.new(side * anchor.Size.X * spread, 0, -0.02)
		eye.Parent = model
		table.insert(aura.eyes, eye)
	end
	local light = Instance.new("PointLight")
	light.Name = "AuraLight"
	light.Color = Color3.fromRGB(255, 34, 22)
	light.Range = 13
	light.Brightness = 0
	light.Parent = head
	aura.light = light
	local outline = Instance.new("Highlight")
	outline.Name = "AuraOutline"
	outline.FillColor = Color3.new(0, 0, 0)
	outline.FillTransparency = 1
	outline.OutlineColor = Color3.fromRGB(120, 0, 0)
	outline.OutlineTransparency = 1
	outline.DepthMode = Enum.HighlightDepthMode.Occluded
	outline.Adornee = model
	outline.Parent = model
	aura.outline = outline
	return aura
end

-- k 0..1: how strongly it shows. Call every frame for the slow pulse.
function Creature.setAura(aura, k, now)
	if not aura then
		return
	end
	local pulse = 0.72 + 0.28 * sin((now or os.clock()) * 2.6)
	for _, smoke in aura.smoke do
		smoke.Rate = 16 * k
	end
	aura.light.Brightness = 1.8 * k * pulse
	aura.outline.FillTransparency = 1 - 0.3 * k
	aura.outline.OutlineTransparency = 1 - 0.6 * k * pulse
	for _, eye in aura.eyes do
		eye.Transparency = 1 - clamp(k * 1.6, 0, 1)
	end
end

return Creature
