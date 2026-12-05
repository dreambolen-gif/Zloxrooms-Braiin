-- Hallucinations (client)
--
-- Once the group has been in Level 0 for three minutes and the shared sanity meter has dropped,
-- you start seeing and hearing things that aren't there. Only you see your own hallucinations.
-- The lower the sanity, the more often they come and the worse they get:
--   * someone standing still at the end of a hallway, watching you (they look like a player)
--   * someone following you, but only moving while you aren't looking at them
--   * the monster peeking out at you, or crawling across a far corridor on all fours
--   * tall shadows at the edge of the picture that are gone when you turn to them
--   * an EXIT sign that isn't there when you walk up to it
--   * writing on the wall behind you
--   * whispers, footsteps behind you, knocking, the tube above you going out, a distant scream
--   * (almost gone) the chase music starting up for a few seconds
-- Tuning: HallucinationDelay / HallucinationSanity in ReplicatedStorage.Level0.Config.
-- Testing: during a playtest set the DebugHallucination attribute on ReplicatedStorage.Level0 to
-- a kind name (e.g. "Watcher", or "Watcher#2" to repeat one).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local StarterPlayer = game:GetService("StarterPlayer")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local level0 = ReplicatedStorage:WaitForChild("Level0")
local Config = require(level0:WaitForChild("Config"))
local Lights = require(level0:WaitForChild("Lights"))
local soundTemplates = level0:WaitForChild("Sounds")
local monsterSounds = ReplicatedStorage:WaitForChild("ScrapMonster"):WaitForChild("Sounds")

local rng = Random.new()
local clamp, max, min, rad, abs = math.clamp, math.max, math.min, math.rad, math.abs

local folder = Instance.new("Folder")
folder.Name = "Hallucinations"
folder.Parent = workspace

local REAL_EXIT = Vector3.new(164, 4, 297)
local EYE_OFFSETS = { CFrame.new(-0.165, 0.22, -0.63), CFrame.new(0.165, 0.22, -0.63) }

----------------------------------------------------------------------
-- Looking around
----------------------------------------------------------------------

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true
local overlapParams = OverlapParams.new()
overlapParams.FilterType = Enum.RaycastFilterType.Exclude
overlapParams.RespectCanCollide = true

local function refreshFilter()
	local ignore = { folder }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	for _, m in CollectionService:GetTagged("ScrapMonster") do
		table.insert(ignore, m)
	end
	for _, name in { "Level0Items", "ScrapMonsterEyes" } do
		local f = workspace:FindFirstChild(name)
		if f then
			table.insert(ignore, f)
		end
	end
	rayParams.FilterDescendantsInstances = ignore
	overlapParams.FilterDescendantsInstances = ignore
end

local function camera()
	return workspace.CurrentCamera
end

local function eyePosition()
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	return if head then head.Position else camera().CFrame.Position
end

local function rootPosition()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root then root.Position else camera().CFrame.Position
end

local function alive()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

local function flatLook()
	local look = camera().CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.01 then
		return Vector3.new(0, 0, -1)
	end
	return flat.Unit
end

local function rotateY(v, degrees)
	return CFrame.Angles(0, rad(degrees), 0):VectorToWorldSpace(v)
end

-- Horizontal span (pixels) of the picture between the black side borders.
local function pictureSpan()
	local overlay = playerGui:FindFirstChild("VHSOverlay")
	local picture = overlay and overlay:FindFirstChild("Picture")
	if picture and picture.AbsoluteSize.X > 0 then
		return picture.AbsolutePosition.X, picture.AbsolutePosition.X + picture.AbsoluteSize.X
	end
	return 0, camera().ViewportSize.X
end

-- Where a point sits across the visible picture (0 = left edge, 1 = right), or nil if it's off it.
local function screenFraction(position)
	local cam = camera()
	local p, onScreen = cam:WorldToViewportPoint(position)
	if not onScreen or p.Z <= 0 then
		return nil
	end
	local left, right = pictureSpan()
	if p.X < left or p.X > right or p.Y < 0 or p.Y > cam.ViewportSize.Y then
		return nil
	end
	return (p.X - left) / (right - left)
end

-- Can the player actually see this point right now (on the picture and not behind a wall)?
local function seen(position)
	local f = screenFraction(position)
	if not f then
		return false, nil
	end
	local origin = camera().CFrame.Position
	return workspace:Raycast(origin, position - origin, rayParams) == nil, f
end

local function floorBelow(position, drop)
	local hit = workspace:Raycast(position, Vector3.new(0, -(drop or 40), 0), rayParams)
	if hit and hit.Normal.Y > 0.8 then
		return hit.Position
	end
	return nil
end

-- Same floor as the player (not on top of something).
local function onMyLevel(floor)
	return abs(floor.Y - (rootPosition().Y - 3)) < 2.5
end

local function roomFor(floor, width, height)
	local box = CFrame.new(floor + Vector3.new(0, height / 2 + 0.3, 0))
	return #workspace:GetPartBoundsInBox(box, Vector3.new(width, height, width), overlapParams) == 0
end

-- A floor spot along a sightline from the player.
--   center/spread: degrees from where you're looking (180 = behind you)
--   needVisible / needHidden: whether a figure standing there must be in sight or out of it
local function findSpot(opts)
	local origin = eyePosition()
	local forward = flatLook()
	local height = opts.height or 5.6
	for _ = 1, opts.tries or 14 do
		local dir = rotateY(forward, opts.center + rng:NextNumber(-opts.spread, opts.spread))
		local hit = workspace:Raycast(origin, dir * opts.maxDist, rayParams)
		local reach = if hit then hit.Distance - 3 else opts.maxDist
		if reach >= opts.minDist then
			local dist = if opts.far then reach else rng:NextNumber(opts.minDist, reach)
			local floor = floorBelow(origin + dir * dist + Vector3.new(0, 1, 0), 30)
			if floor and onMyLevel(floor) and roomFor(floor, opts.width or 2.6, height) then
				local visible = seen(floor + Vector3.new(0, height * 0.8, 0))
				if (opts.needVisible and visible) or (opts.needHidden and not visible) or (not opts.needVisible and not opts.needHidden) then
					return floor, dir, dist
				end
			end
		end
	end
	return nil
end

----------------------------------------------------------------------
-- Sound
----------------------------------------------------------------------

local function template(name)
	return soundTemplates:FindFirstChild(name) or monsterSounds:FindFirstChild(name)
end

local function soundHolder(position)
	local holder = Instance.new("Part")
	holder.Name = "SoundHolder"
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.new(0.2, 0.2, 0.2)
	holder.CFrame = CFrame.new(position)
	holder.Parent = folder
	return holder
end

-- Plays a sound from a point in the world (only you hear it).
local function playAt(name, position, volume, props)
	local t = template(name)
	if not t then
		return nil, nil
	end
	local holder = soundHolder(position)
	local s = t:Clone()
	s.Looped = false
	s.Volume = volume or s.Volume
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = 4
	s.RollOffMaxDistance = 160
	if props then
		for k, v in props do
			s[k] = v
		end
	end
	s.Parent = holder
	s:Play()
	task.delay(14, function()
		holder:Destroy()
	end)
	return s, holder
end

local function glitch()
	camera():SetAttribute("VHSGlitch", os.clock())
end

----------------------------------------------------------------------
-- Figures: a player look-alike (the game's character) or the monster
----------------------------------------------------------------------

local templates = {}

local function strip(model)
	for _, d in model:GetDescendants() do
		if d:IsA("BaseScript") or d:IsA("Sound") or d:IsA("ForceField") or d:IsA("ProximityPrompt") or d:IsA("Animator") then
			d:Destroy()
		end
	end
	for _, inst in { model, unpack(model:GetDescendants()) } do
		for _, tag in CollectionService:GetTags(inst) do
			CollectionService:RemoveTag(inst, tag) -- the real monster's tag would make it "real"
		end
		if inst:IsA("BasePart") then
			inst.Anchored = false
			inst.CanCollide = false
			inst.CanQuery = false
			inst.CanTouch = false
			inst.Massless = true
		end
	end
end

local function personTemplate()
	if templates.person then
		return templates.person
	end
	local source = StarterPlayer:FindFirstChild("StarterCharacter")
	local model
	if source then
		model = source:Clone()
	else
		local character = player.Character
		if not character then
			return nil
		end
		local was = character.Archivable
		character.Archivable = true
		model = character:Clone()
		character.Archivable = was
	end
	if not model then
		return nil
	end
	local saves = model:FindFirstChild("AnimSaves")
	if saves then
		saves:Destroy()
	end
	strip(model)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		humanoid.BreakJointsOnDeath = false
		humanoid.RequiresNeck = false
		pcall(function()
			humanoid.EvaluateStateMachine = false
		end)
	end
	local root = model:FindFirstChild("HumanoidRootPart")
	if not root then
		return nil
	end
	root.Anchored = true
	root.Transparency = 1
	model.PrimaryPart = root
	model:SetAttribute("RootHeight", 3)
	templates.person = model
	return model
end

local function monsterTemplate()
	if templates.monster then
		return templates.monster
	end
	local source
	for _, m in CollectionService:GetTagged("ScrapMonster") do
		if m:IsDescendantOf(workspace) and m:FindFirstChild("HumanoidRootPart") then
			source = m
			break
		end
	end
	if not source then
		return nil
	end
	local was = source.Archivable
	source.Archivable = true
	local model = source:Clone()
	source.Archivable = was
	if not model then
		return nil
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local hipHeight = if humanoid then humanoid.HipHeight else 6.64
	strip(model)
	if humanoid then
		humanoid:Destroy()
	end
	local hitbox = model:FindFirstChild("Hitbox")
	if hitbox then
		hitbox:Destroy()
	end
	local root = model:FindFirstChild("HumanoidRootPart")
	root.Anchored = true
	root.Transparency = 1
	model.PrimaryPart = root
	model:SetAttribute("RootHeight", hipHeight + root.Size.Y / 2)
	local head = model:FindFirstChild("Head")
	if head then
		for _, offset in EYE_OFFSETS do
			local eye = Instance.new("Part")
			eye.Name = "Eye"
			eye.Shape = Enum.PartType.Ball
			eye.Size = Vector3.new(0.12, 0.12, 0.12)
			eye.Material = Enum.Material.Neon
			eye.Color = Color3.fromRGB(255, 236, 214)
			eye.CanCollide = false
			eye.CanQuery = false
			eye.CanTouch = false
			eye.CastShadow = false
			eye.Massless = true
			eye.CFrame = head.CFrame * offset
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = head
			weld.Part1 = eye
			weld.Parent = eye
			local glow = Instance.new("PointLight")
			glow.Range = 3
			glow.Brightness = 1.6
			glow.Color = Color3.fromRGB(255, 228, 208)
			glow.Parent = eye
			eye.Parent = model
		end
	end
	templates.monster = model
	return model
end

local function E(x, y, z)
	return CFrame.Angles(rad(x), rad(y), rad(z))
end

local function spawnFigure(kind)
	-- "person" and "shadow" use the player character; "monster" uses the Scrap Monster
	local source = if kind == "monster" then monsterTemplate() else personTemplate()
	if not source then
		return nil
	end
	local model = source:Clone()
	local fig = { model = model, root = model.PrimaryPart, motors = {}, kind = kind, rootHeight = source:GetAttribute("RootHeight") or 3 }
	for _, d in model:GetDescendants() do
		if d:IsA("Motor6D") then
			fig.motors[d.Name] = d
		end
	end
	local m = fig.motors
	if m.RightHip and m.RightKnee and m.RightAnkle then
		fig.thigh = (m.RightKnee.C0.Position - m.RightHip.C1.Position).Magnitude
		fig.shin = (m.RightAnkle.C0.Position - m.RightKnee.C1.Position).Magnitude
		fig.leg = fig.thigh + fig.shin
	end
	if kind == "shadow" then
		-- a person-shaped hole in the light: pitch black, no clothes, no textures
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				d.Color = Color3.new(0, 0, 0)
				d.Material = Enum.Material.SmoothPlastic
				d.Reflectance = 0
				if d:IsA("MeshPart") then
					d.TextureID = ""
				end
			elseif d:IsA("SpecialMesh") then
				d.TextureId = ""
			elseif d:IsA("Light") or d:IsA("Decal") or d:IsA("Texture") or d:IsA("SurfaceAppearance") or d:IsA("Clothing") or d:IsA("ShirtGraphic") then
				d:Destroy()
			end
		end
	end
	return fig
end

local function placeFigure(fig, floor, faceToward)
	local position = floor + Vector3.new(0, fig.rootHeight, 0)
	local look = Vector3.new(faceToward.X, position.Y, faceToward.Z)
	local cframe = if (look - position).Magnitude > 0.2 then CFrame.lookAt(position, look) else CFrame.new(position)
	fig.model:PivotTo(cframe)
	if fig.model.Parent ~= folder then
		fig.model.Parent = folder
	end
end

local function face(fig, toward)
	local p = fig.root.Position
	local look = Vector3.new(toward.X, p.Y, toward.Z)
	if (look - p).Magnitude > 0.2 then
		fig.root.CFrame = CFrame.lookAt(p, look)
	end
end

local function figureSeen(fig)
	local head = fig.model:FindFirstChild("Head")
	local visible, f = seen(if head then head.Position else fig.root.Position)
	if visible then
		return true, f
	end
	return seen(fig.root.Position)
end

local function setMotor(fig, name, cframe)
	local motor = fig.motors[name]
	if motor then
		motor.Transform = cframe
	end
end

-- How far the hip sits above the floor for a leg pose (the lowest of knee and foot).
local function legHeight(fig, pelvisPitch, hip, knee)
	local a1 = pelvisPitch + hip
	local a2 = a1 + knee
	local kneeDrop = fig.thigh * math.cos(rad(a1))
	return max(kneeDrop, kneeDrop + fig.shin * math.cos(rad(a2))), a2
end

-- The monster standing hunched and staring; lean > 0 tilts it out from behind something.
local function standPose(fig, t, lean)
	if not fig.leg then
		return
	end
	local breath = math.sin(t * math.pi * 2 * 0.23)
	local pelvisPitch, hip, knee = -12 + breath * 0.8, 24, -36
	local height, shin = legHeight(fig, pelvisPitch, hip, knee)
	setMotor(fig, "Root", CFrame.new(0, -(fig.leg - height), 0) * E(pelvisPitch, 0, 8 * lean))
	setMotor(fig, "Waist", E(-20 + breath * 2, 0, 14 * lean))
	setMotor(fig, "Neck", E(26, 0, 12 + 30 * lean))
	setMotor(fig, "RightHip", E(hip, 0, 4))
	setMotor(fig, "LeftHip", E(hip, 0, -4))
	setMotor(fig, "RightKnee", E(knee, 0, 0))
	setMotor(fig, "LeftKnee", E(knee, 0, 0))
	setMotor(fig, "RightAnkle", E(-shin, 0, 0))
	setMotor(fig, "LeftAnkle", E(-shin, 0, 0))
	setMotor(fig, "RightShoulder", E(40 + 70 * lean, 0, 12 + 30 * lean))
	setMotor(fig, "LeftShoulder", E(44, 0, -12))
	setMotor(fig, "RightElbow", E(24 + 40 * lean, 0, 0))
	setMotor(fig, "LeftElbow", E(24, 0, 0))
	setMotor(fig, "RightWrist", E(16, 0, -6))
	setMotor(fig, "LeftWrist", E(16, 0, 6))
end

-- On all fours, limbs alternating (phase 0..1 per stride).
local function crawlPose(fig, phase)
	if not fig.leg then
		return
	end
	local s = math.sin(phase * math.pi * 2)
	local pelvisPitch = -66
	local rightHip, leftHip, knee = 80 + 22 * s, 80 - 22 * s, -108
	local h1 = legHeight(fig, pelvisPitch, rightHip, knee)
	local h2 = legHeight(fig, pelvisPitch, leftHip, knee)
	setMotor(fig, "Root", CFrame.new(0, -(fig.leg - max(h1, h2)) + 0.4, 0) * E(pelvisPitch, 6 * s, 0))
	setMotor(fig, "Waist", E(-24, -8 * s, 0))
	setMotor(fig, "Neck", E(78, 0, 0))
	setMotor(fig, "RightHip", E(rightHip, 0, 10))
	setMotor(fig, "LeftHip", E(leftHip, 0, -10))
	setMotor(fig, "RightKnee", E(knee, 0, 0))
	setMotor(fig, "LeftKnee", E(knee, 0, 0))
	setMotor(fig, "RightAnkle", E(35, 0, 0))
	setMotor(fig, "LeftAnkle", E(35, 0, 0))
	setMotor(fig, "RightShoulder", E(104 - 22 * s, 0, 12))
	setMotor(fig, "LeftShoulder", E(104 + 22 * s, 0, -12))
	setMotor(fig, "RightElbow", E(16 + 18 * max(0, s), 0, 0))
	setMotor(fig, "LeftElbow", E(16 + 18 * max(0, -s), 0, 0))
	setMotor(fig, "RightWrist", E(-40, 0, 0))
	setMotor(fig, "LeftWrist", E(-40, 0, 0))
end

local function vanish(fig, loud)
	if fig.model.Parent then
		if loud then
			glitch()
			playAt("Whisper" .. rng:NextInteger(2, 5), fig.root.Position, 0.8, { RollOffMaxDistance = 60 })
		end
		fig.model:Destroy()
	end
end

----------------------------------------------------------------------
-- The hallucinations
----------------------------------------------------------------------

local KINDS = {}

-- Someone standing at the end of a hallway, turning to keep facing you. Look away and back and
-- they're gone; walk up to them and their head turns all the way round first.
function KINDS.Watcher()
	local floor = findSpot({ minDist = 40, maxDist = 110, center = 0, spread = 12, needVisible = true, far = true, tries = 16 })
	if not floor then
		return nil
	end
	local fig = spawnFigure("person")
	if not fig then
		return nil
	end
	placeFigure(fig, floor, eyePosition())
	local born = os.clock()
	local seenFor, unseenSince, twisted = 0, nil, nil
	return {
		visual = true,
		update = function(dt)
			if not fig.model.Parent then
				return false
			end
			local now = os.clock()
			local eye = eyePosition()
			if not twisted then
				face(fig, eye)
			end
			if figureSeen(fig) then
				seenFor += dt
				unseenSince = nil
			elseif seenFor > 0.5 then
				unseenSince = unseenSince or now
				if now - unseenSince > 1 then
					fig.model:Destroy()
					return false
				end
			end
			if not twisted and (fig.root.Position - eye).Magnitude < 30 then
				twisted = now
			end
			if twisted then
				local k = clamp((now - twisted) / 0.3, 0, 1)
				setMotor(fig, "Neck", CFrame.Angles(0, rad(22 * k), rad(160 * k)))
				if now - twisted > 0.65 then
					vanish(fig, true)
					return false
				end
			end
			if now - born > 16 then
				vanish(fig, false)
				return false
			end
			return true
		end,
		cleanup = function()
			fig.model:Destroy()
		end,
	}
end

-- Someone behind you who only moves while you aren't looking. You hear their mask breathing
-- getting closer. Look at them for a moment and they're gone.
function KINDS.Follower()
	local floor = findSpot({ minDist = 20, maxDist = 34, center = 180, spread = 40, needHidden = true, tries = 16 })
	if not floor then
		return nil
	end
	local fig = spawnFigure("person")
	if not fig then
		return nil
	end
	placeFigure(fig, floor, rootPosition())
	local breath = template("GasMaskBreath"):Clone()
	breath.Volume = 0.45
	breath.Looped = true
	breath.RollOffMode = Enum.RollOffMode.InverseTapered
	breath.RollOffMinDistance = 3
	breath.RollOffMaxDistance = 26
	breath.Parent = fig.root
	breath:Play()
	local steps = template("Footsteps"):Clone()
	steps.Volume = 0
	steps.Looped = true
	steps.RollOffMinDistance = 4
	steps.RollOffMaxDistance = 50
	steps.Parent = fig.root
	steps:Play()
	local born, seenFor, nextStep, movedAt = os.clock(), 0, 0, 0
	return {
		visual = true,
		update = function(dt)
			if not fig.model.Parent then
				return false
			end
			local now = os.clock()
			local me = rootPosition()
			local offset = (me - fig.root.Position) * Vector3.new(1, 0, 1)
			if figureSeen(fig) then
				seenFor += dt
				if seenFor > 0.9 then
					vanish(fig, true)
					return false
				end
			else
				seenFor = max(0, seenFor - dt * 0.5)
				face(fig, me)
				if now >= nextStep and offset.Magnitude > 9 then
					nextStep = now + 0.45
					local stride = min(rng:NextNumber(3, 5), offset.Magnitude - 8)
					local goal = fig.root.Position + offset.Unit * stride
					local floor = floorBelow(goal + Vector3.new(0, 1, 0), 10)
					if floor and roomFor(floor, 2.4, 5.4) and workspace:Raycast(fig.root.Position, goal - fig.root.Position, rayParams) == nil then
						placeFigure(fig, floor, me)
						movedAt = now
					end
				end
			end
			steps.Volume = if now - movedAt < 0.5 then 0.55 else 0
			if now - born > 28 then
				vanish(fig, false)
				return false
			end
			return true
		end,
		cleanup = function()
			fig.model:Destroy()
		end,
	}
end

-- The monster leaning out from behind a corner, staring. Look straight at it and it pulls back.
function KINDS.Peeker()
	local origin = eyePosition()
	local forward = flatLook()
	local floor, lean
	-- look for a corner: neighbouring rays where one stops at a wall and the next carries on
	local previous
	for a = -14, 14, 2 do
		local dir = rotateY(forward, a)
		local hit = workspace:Raycast(origin, dir * 140, rayParams)
		local dist = if hit then hit.Distance else 140
		if previous and abs(dist - previous.dist) > 18 and min(dist, previous.dist) > 35 then
			local near = if dist < previous.dist then { dir = dir, dist = dist } else previous
			local far = if dist < previous.dist then previous else { dir = dir, dist = dist }
			local between = (near.dir * 0.35 + far.dir * 0.65).Unit
			local spot = floorBelow(origin + between * (near.dist + 4) + Vector3.new(0, 1, 0), 30)
			if spot and onMyLevel(spot) and roomFor(spot, 3.5, 10) then
				floor = spot
				lean = 1
				break
			end
		end
		previous = { dir = dir, dist = dist }
	end
	if not floor then
		floor = findSpot({ minDist = 50, maxDist = 120, center = 0, spread = 12, needVisible = true, far = true, width = 3.5, height = 10 })
		lean = 0.4
	end
	if not floor then
		return nil
	end
	local fig = spawnFigure("monster")
	if not fig then
		return nil
	end
	placeFigure(fig, floor, eyePosition())
	local born, stared, leaving = os.clock(), 0, nil
	return {
		visual = true,
		update = function(dt)
			if not fig.model.Parent then
				return false
			end
			local now = os.clock()
			standPose(fig, now, lean)
			local eye = eyePosition()
			if leaving then
				if now - leaving > 0.18 then
					fig.model:Destroy()
					return false
				end
				local away = (fig.root.Position - eye) * Vector3.new(1, 0, 1)
				fig.root.CFrame += away.Unit * dt * 25
				return true
			end
			face(fig, eye)
			-- give you a moment to notice it, then it pulls back once you look right at it
			local visible, f = figureSeen(fig)
			if visible and f and abs(f - 0.5) < 0.12 and now - born > 2.5 then
				stared += dt
			end
			if stared > 0.8 then
				leaving = now
				playAt("Footstep", fig.root.Position, 1.2, { PlaybackSpeed = 1.4 })
			end
			if (fig.root.Position - eye).Magnitude < 32 then
				vanish(fig, true)
				return false
			end
			if now - born > 12 then
				fig.model:Destroy()
				return false
			end
			return true
		end,
		cleanup = function()
			fig.model:Destroy()
		end,
	}
end

-- The monster scuttling across a far corridor on all fours.
function KINDS.Crawler()
	local origin = eyePosition()
	local forward = flatLook()
	for _ = 1, 12 do
		local dir = rotateY(forward, rng:NextNumber(-9, 9))
		local hit = workspace:Raycast(origin, dir * 160, rayParams)
		local reach = if hit then hit.Distance else 160
		if reach > 60 then
			local dist = rng:NextNumber(50, min(reach - 6, 125))
			local floor = floorBelow(origin + dir * dist + Vector3.new(0, 1, 0), 30)
			if floor and onMyLevel(floor) then
				local side = Vector3.new(-dir.Z, 0, dir.X) * (if rng:NextNumber() < 0.5 then 1 else -1)
				local lift = Vector3.new(0, 3, 0)
				local a, b = floor + side * 15, floor - side * 15
				if roomFor(a, 3, 5) and roomFor(b, 3, 5) and workspace:Spherecast(a + lift, 1.5, (b - a), rayParams) == nil then
					local fig = spawnFigure("monster")
					if not fig then
						return nil
					end
					local heading = (b - a).Unit
					placeFigure(fig, a, a + heading * 10)
					local born = os.clock()
					local duration = (b - a).Magnitude / 21
					local phase, nextStep = 0, 0
					playAt("Growl2", floor + Vector3.new(0, 3, 0), 0.9, { PlaybackSpeed = 1.15 })
					return {
						visual = true,
						update = function(dt)
							if not fig.model.Parent then
								return false
							end
							local k = (os.clock() - born) / duration
							if k >= 1 then
								fig.model:Destroy()
								return false
							end
							phase = (phase + dt * 2.6) % 1
							crawlPose(fig, phase)
							local at = a:Lerp(b, k) + Vector3.new(0, fig.rootHeight, 0)
							fig.root.CFrame = CFrame.lookAt(at, at + heading)
							if os.clock() >= nextStep then
								nextStep = os.clock() + 0.13
								playAt("Footstep", at - Vector3.new(0, fig.rootHeight - 0.5, 0), 0.9, { PlaybackSpeed = rng:NextNumber(1.5, 1.9) })
							end
							return true
						end,
						cleanup = function()
							fig.model:Destroy()
						end,
					}
				end
			end
		end
	end
	return nil
end

-- A tall black shape at the very edge of the picture, gone the moment you turn toward it.
function KINDS.Shadow()
	local cam = camera()
	local left, right = pictureSpan()
	local edge = if rng:NextNumber() < 0.5 then rng:NextNumber(0.03, 0.1) else rng:NextNumber(0.9, 0.97)
	local ray = cam:ViewportPointToRay(left + (right - left) * edge, cam.ViewportSize.Y * 0.55)
	local flatDir = Vector3.new(ray.Direction.X, 0, ray.Direction.Z)
	if flatDir.Magnitude < 0.01 then
		return nil
	end
	flatDir = flatDir.Unit
	local origin = eyePosition()
	local hit = workspace:Raycast(origin, flatDir * 60, rayParams)
	local reach = if hit then hit.Distance - 2.5 else 60
	if reach < 15 then
		return nil
	end
	if reach < 20 then
		return nil
	end
	local floor = floorBelow(origin + flatDir * rng:NextNumber(18, min(reach, 45)) + Vector3.new(0, 1, 0), 30)
	if not floor or not onMyLevel(floor) or not roomFor(floor, 2.6, 5.6) then
		return nil
	end
	local fig = spawnFigure("shadow")
	if not fig then
		return nil
	end
	placeFigure(fig, floor, origin)
	local born = os.clock()
	return {
		visual = true,
		update = function()
			if not fig.model.Parent then
				return false
			end
			local _, f = figureSeen(fig)
			if (f and abs(f - 0.5) < 0.32) or os.clock() - born > 1.4 then
				fig.model:Destroy()
				return false
			end
			return true
		end,
		cleanup = function()
			fig.model:Destroy()
		end,
	}
end

-- An EXIT sign over a black doorway at the end of a hallway. It's a plain wall when you get there.
function KINDS.FakeExit()
	local origin = eyePosition()
	local forward = flatLook()
	for _ = 1, 14 do
		local dir = rotateY(forward, rng:NextNumber(-13, 13))
		local hit = workspace:Raycast(origin, dir * 130, rayParams)
		if hit and hit.Distance > 45 and abs(hit.Normal.Y) < 0.1 and hit.Normal:Dot(-dir) > 0.8 and (hit.Position - REAL_EXIT).Magnitude > 160 then
			local normal = Vector3.new(hit.Normal.X, 0, hit.Normal.Z).Unit
			local floor = floorBelow(hit.Position + normal * 1.5 + Vector3.new(0, 1, 0), 30)
			if floor and onMyLevel(floor) then
				local ceiling = workspace:Raycast(floor + Vector3.new(0, 1, 0), Vector3.new(0, 30, 0), rayParams)
				local room = if ceiling then ceiling.Distance + 1 else 30
				-- the wall has to be flat and wide enough for a door
				local sideways = Vector3.new(-normal.Z, 0, normal.X)
				local flat = room >= 10.5
				for _, s in { -3, 3 } do
					local probe = hit.Position + normal * 2 + sideways * s
					local h = workspace:Raycast(probe, -normal * 4, rayParams)
					if not h or abs(h.Distance - 2) > 0.3 then
						flat = false
					end
				end
				if flat then
					local wallPoint = Vector3.new(hit.Position.X, floor.Y, hit.Position.Z) + normal * 0.06
					local base = CFrame.lookAt(wallPoint, wallPoint + normal)
					local model = Instance.new("Model")
					model.Name = "FakeExit"
					local function piece(size, offset, color, material)
						local p = Instance.new("Part")
						p.Anchored = true
						p.CanCollide = false
						p.CanQuery = false
						p.CanTouch = false
						p.CastShadow = false
						p.Size = size
						p.CFrame = base * offset
						p.Color = color
						p.Material = material
						p.Parent = model
						return p
					end
					local metal = Color3.fromRGB(58, 60, 55)
					-- (local -Z points out of the wall, toward you)
					piece(Vector3.new(5.2, 8.2, 0.08), CFrame.new(0, 4.1, 0), Color3.new(0, 0, 0), Enum.Material.Neon)
					piece(Vector3.new(0.3, 8.5, 0.5), CFrame.new(-2.75, 4.25, -0.2), metal, Enum.Material.Metal)
					piece(Vector3.new(0.3, 8.5, 0.5), CFrame.new(2.75, 4.25, -0.2), metal, Enum.Material.Metal)
					piece(Vector3.new(5.8, 0.3, 0.5), CFrame.new(0, 8.5, -0.2), metal, Enum.Material.Metal)
					local signY = min(10.6, room - 1.3)
					piece(Vector3.new(4.5, 2, 0.4), CFrame.new(0, signY, -0.2), Color3.fromRGB(40, 40, 42), Enum.Material.Metal)
					local face = piece(Vector3.new(4.1, 1.6, 0.1), CFrame.new(0, signY, -0.43), Color3.fromRGB(16, 14, 14), Enum.Material.SmoothPlastic)
					local gui = Instance.new("SurfaceGui")
					gui.Face = Enum.NormalId.Front
					gui.LightInfluence = 0
					gui.Brightness = 2
					gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
					gui.PixelsPerStud = 60
					gui.Parent = face
					local text = Instance.new("TextLabel")
					text.BackgroundTransparency = 1
					text.Size = UDim2.fromScale(1, 1)
					text.Text = "EXIT"
					text.TextScaled = true
					text.FontFace = Font.fromEnum(Enum.Font.Arimo)
					text.TextColor3 = Color3.fromRGB(230, 20, 16)
					text.Parent = gui
					local glow = Instance.new("SurfaceLight")
					glow.Face = Enum.NormalId.Front
					glow.Color = Color3.fromRGB(255, 26, 16)
					glow.Brightness = 2
					glow.Range = 14
					glow.Angle = 110
					glow.Parent = face
					local buzz = template("Buzz"):Clone()
					buzz.Volume = 0.4
					buzz.RollOffMaxDistance = 80
					buzz.Parent = face
					buzz:Play()
					model.Parent = folder
					local born, seenAt, lostAt = os.clock(), nil, nil
					local signPoint = wallPoint + Vector3.new(0, signY, 0) + normal * 0.5
					return {
						visual = true,
						update = function()
							if not model.Parent then
								return false
							end
							local now = os.clock()
							if seen(signPoint) then
								seenAt = seenAt or now
								lostAt = nil
							elseif seenAt then
								lostAt = lostAt or now
							end
							-- gone when you walk up to it, or once you've looked away from it for a while
							local d = (rootPosition() - wallPoint).Magnitude
							if d < 24 or d > 170 or (lostAt and now - lostAt > 4) or now - born > 22 then
								model:Destroy()
								return false
							end
							return true
						end,
						cleanup = function()
							model:Destroy()
						end,
					}
				end
			end
		end
	end
	return nil
end

-- Writing on a wall beside or behind you that wasn't there a second ago.
local MARKER = Font.new("rbxasset://fonts/families/PermanentMarker.json")
local WRITING = {
	"TURN AROUND",
	"IT'S BEHIND YOU",
	"NO EXIT",
	"YOU'VE BEEN HERE BEFORE",
	"WAKE UP",
	"DON'T STOP WALKING",
	"IT KNOWS YOUR NAME",
	"WE SEE YOU",
}
function KINDS.WallText()
	local origin = eyePosition()
	local forward = flatLook()
	for _ = 1, 16 do
		local dir = rotateY(forward, 180 + rng:NextNumber(-75, 75))
		local hit = workspace:Raycast(origin, dir * 26, rayParams)
		if hit and hit.Distance > 7 and abs(hit.Normal.Y) < 0.1 then
			local normal = Vector3.new(hit.Normal.X, 0, hit.Normal.Z).Unit
			local center = hit.Position + normal * 0.06
			if not seen(center) then
				local carrier = Instance.new("Part")
				carrier.Name = "Writing"
				carrier.Anchored = true
				carrier.CanCollide = false
				carrier.CanQuery = false
				carrier.CanTouch = false
				carrier.CastShadow = false
				carrier.Transparency = 1
				carrier.Size = Vector3.new(9, 3, 0.05)
				carrier.CFrame = CFrame.lookAt(center, center + normal) * CFrame.Angles(0, 0, rad(rng:NextNumber(-4, 4)))
				local gui = Instance.new("SurfaceGui")
				gui.Face = Enum.NormalId.Front
				gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
				gui.PixelsPerStud = 50
				gui.LightInfluence = 1
				gui.Parent = carrier
				local text = Instance.new("TextLabel")
				text.BackgroundTransparency = 1
				text.Size = UDim2.fromScale(1, 1)
				text.FontFace = MARKER
				text.TextScaled = true
				text.TextColor3 = Color3.fromRGB(86, 22, 14)
				text.Text = if rng:NextNumber() < 0.15 then string.upper(player.DisplayName) .. "?" else WRITING[rng:NextInteger(1, #WRITING)]
				text.Parent = gui
				carrier.Parent = folder
				local born, seenAt = os.clock(), nil
				return {
					visual = true,
					update = function()
						if not carrier.Parent then
							return false
						end
						local now = os.clock()
						if not seenAt and seen(center) then
							seenAt = now
						end
						if seenAt then
							local k = (now - seenAt - 4) / 2
							if k >= 1 then
								carrier:Destroy()
								return false
							end
							text.TextTransparency = clamp(k, 0, 1)
						elseif now - born > 25 then
							carrier:Destroy()
							return false
						end
						return true
					end,
					cleanup = function()
						carrier:Destroy()
					end,
				}
			end
		end
	end
	return nil
end

-- The tube right above you dies for a few seconds.
function KINDS.LightOut()
	if not Lights.ready or Lights.power < 1 then
		return nil
	end
	local group = {}
	for _, entry in Lights.near(rootPosition(), 15) do
		if not entry.pinned then
			table.insert(group, entry)
		end
	end
	if #group == 0 then
		return nil
	end
	for _, entry in group do
		Lights.setOverride(entry, 0.04)
	end
	local host = group[1].part or (group[1].light and group[1].light.Parent)
	if host then
		playAt("Flicker", host.Position, 0.8)
	end
	local born, duration = os.clock(), rng:NextNumber(1.8, 3.6)
	local function restore()
		for _, entry in group do
			Lights.setOverride(entry, 1)
		end
	end
	return {
		update = function()
			if os.clock() - born > duration then
				restore()
				return false
			end
			return true
		end,
		cleanup = restore,
	}
end

local function behindHead(distance)
	return eyePosition() - flatLook() * distance + camera().CFrame.RightVector * rng:NextNumber(-1.2, 1.2)
end

-- A whisper right behind your head that stays behind you for a moment.
function KINDS.Whisper()
	local _, holder = playAt("Whisper" .. rng:NextInteger(2, 5), behindHead(2.5), 0.85, { RollOffMinDistance = 2, RollOffMaxDistance = 30 })
	if not holder then
		return nil
	end
	local born = os.clock()
	return {
		update = function()
			if not holder.Parent or os.clock() - born > 6 then
				return false
			end
			holder.CFrame = CFrame.new(eyePosition() - flatLook() * 2.5)
			return true
		end,
	}
end

-- Footsteps closing in behind you, then nothing.
function KINDS.Footsteps()
	local start = behindHead(14) - Vector3.new(0, 3.5, 0)
	local s, holder = playAt("Footsteps", start, 0.7, { Looped = true, RollOffMaxDistance = 60 })
	if not holder then
		return nil
	end
	local born, duration = os.clock(), rng:NextNumber(1.6, 2.6)
	return {
		update = function(dt)
			if not holder.Parent then
				return false
			end
			if os.clock() - born > duration then
				s:Stop()
				holder:Destroy()
				return false
			end
			local toMe = (rootPosition() - holder.Position) * Vector3.new(1, 0, 1)
			if toMe.Magnitude > 6 then
				holder.CFrame += toMe.Unit * 4 * dt
			end
			return true
		end,
		cleanup = function()
			holder:Destroy()
		end,
	}
end

-- Something pounding on a wall near you.
function KINDS.Knock()
	local origin = eyePosition()
	for _ = 1, 8 do
		local dir = rotateY(flatLook(), rng:NextNumber(0, 360))
		local hit = workspace:Raycast(origin, dir * 22, rayParams)
		if hit and hit.Distance > 4 and abs(hit.Normal.Y) < 0.2 then
			playAt("Knock", hit.Position + hit.Normal * 0.3, 1, { PlaybackSpeed = rng:NextNumber(0.85, 1) })
			return { update = function()
				return false
			end }
		end
	end
	return nil
end

-- A scream somewhere far off in the halls.
function KINDS.Scream()
	local dir = rotateY(flatLook(), rng:NextNumber(90, 270))
	playAt("ScreamAlt", eyePosition() + dir * rng:NextNumber(70, 100), 0.9, { PlaybackSpeed = rng:NextNumber(0.75, 0.9), RollOffMaxDistance = 240 })
	return { update = function()
		return false
	end }
end

-- A growl right behind you.
function KINDS.Growl()
	playAt(if rng:NextNumber() < 0.5 then "Growl" else "Growl2", behindHead(rng:NextNumber(20, 32)), 1.4)
	return { update = function()
		return false
	end }
end

-- The chase starts: music, heavy footsteps behind you, the picture breaking up... and then it
-- just stops. Nothing was there.
function KINDS.FakeChase()
	local music = template("ChaseMusic"):Clone()
	music.Volume = 0
	music.Looped = true
	music.Parent = SoundService
	music:Play()
	local born, duration, nextStep = os.clock(), rng:NextNumber(3, 4.2), 0
	local function stop()
		music:Destroy()
		camera():SetAttribute("VHSFake", 0)
	end
	return {
		update = function()
			local t = os.clock() - born
			if t > duration then
				stop()
				glitch()
				return false
			end
			music.Volume = min(0.5, t * 2)
			camera():SetAttribute("VHSFake", min(0.55, t * 0.8))
			if os.clock() >= nextStep then
				nextStep = os.clock() + 0.32
				playAt("Footstep", behindHead(math.max(5, 16 - t * 3)) - Vector3.new(0, 4, 0), 2, { PlaybackSpeed = 1.05 })
			end
			return true
		end,
		cleanup = stop,
	}
end

----------------------------------------------------------------------
-- When and what
----------------------------------------------------------------------

-- name, weight, minimum intensity, visual (only one visual hallucination at a time)
local TABLE = {
	{ "Whisper", 3, 0, false },
	{ "Footsteps", 2, 0, false },
	{ "Knock", 1.4, 0, false },
	{ "LightOut", 1.8, 0, false },
	{ "Watcher", 2.6, 0, true },
	{ "Shadow", 2, 0.1, true },
	{ "FakeExit", 1.2, 0.15, true },
	{ "Peeker", 2, 0.25, true },
	{ "Scream", 0.8, 0.3, false },
	{ "WallText", 1.6, 0.3, true },
	{ "Follower", 2, 0.35, true },
	{ "Crawler", 1.6, 0.45, true },
	{ "Growl", 1, 0.5, false },
	{ "FakeChase", 0.6, 0.75, false },
}

local function intensity()
	local start = level0:GetAttribute("LevelStart")
	local sanity = level0:GetAttribute("Sanity") or 100
	if typeof(start) ~= "number" or workspace:GetServerTimeNow() - start < Config.HallucinationDelay then
		return 0
	end
	if sanity >= Config.HallucinationSanity then
		return 0
	end
	return 0.1 + 0.9 * clamp((Config.HallucinationSanity - sanity) / Config.HallucinationSanity, 0, 1)
end

local function calmEnough()
	if not alive() then
		return false
	end
	if playerGui:FindFirstChild("Level0Exit") or playerGui:FindFirstChild("ScrapMonsterDeath") then
		return false
	end
	return (camera():GetAttribute("VHSInterference") or 0) < 0.4 -- not with the real thing on you
end

local active = {}

local function begin(kind)
	local make = KINDS[kind]
	if not make then
		return false
	end
	refreshFilter()
	local ok, handle = pcall(make)
	if not ok then
		warn("[Hallucinations] " .. kind .. ": " .. tostring(handle))
		return false
	end
	if not handle then
		return false
	end
	handle.kind = kind
	table.insert(active, handle)
	return true
end

local function pick(level, visualBusy)
	local total, options = 0, {}
	for _, row in TABLE do
		if level >= row[3] and not (row[4] and visualBusy) then
			total += row[2]
			table.insert(options, row)
		end
	end
	local roll = rng:NextNumber(0, total)
	for _, row in options do
		roll -= row[2]
		if roll <= 0 then
			return row[1]
		end
	end
	return nil
end

local function clearAll()
	for _, handle in active do
		if handle.cleanup then
			pcall(handle.cleanup)
		end
	end
	table.clear(active)
end

player.CharacterAdded:Connect(function(character)
	clearAll()
	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid then
		humanoid.Died:Connect(clearAll)
	end
end)

level0:GetAttributeChangedSignal("DebugHallucination"):Connect(function()
	local request = level0:GetAttribute("DebugHallucination")
	if typeof(request) == "string" and request ~= "" then
		local kind = string.split(request, "#")[1]
		folder:SetAttribute("LastDebug", kind .. "=" .. tostring(begin(kind)))
	end
end)

local nextEvent = os.clock() + 10
RunService.Heartbeat:Connect(function(dt)
	for i = #active, 1, -1 do
		local handle = active[i]
		local ok, keep = pcall(handle.update, dt)
		if not ok or not keep then
			if not ok then
				warn("[Hallucinations] " .. tostring(handle.kind) .. ": " .. tostring(keep))
			end
			if handle.cleanup then
				pcall(handle.cleanup)
			end
			table.remove(active, i)
		end
	end

	local now = os.clock()
	if now < nextEvent then
		return
	end
	local level = intensity()
	if level <= 0 or not calmEnough() then
		nextEvent = now + 3
		return
	end
	local visualBusy = false
	for _, handle in active do
		if handle.visual then
			visualBusy = true
		end
	end
	local kind = pick(level, visualBusy)
	if kind and begin(kind) then
		nextEvent = now + (30 - 22 * level) * rng:NextNumber(0.6, 1.4) -- about every 28s at first, every 8s near the end
	else
		nextEvent = now + 2 -- nowhere good for it here; try again in a moment
	end
end)
