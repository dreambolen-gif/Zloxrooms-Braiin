-- Scrap Monster (client)
--
-- * Animates every Scrap Monster procedurally: a hunched idle with breathing and sudden head
--   twitches, a long-legged stalking walk, the monster run from ScrapMonster.RunCycle, and a
--   lunge when it catches someone. Its head turns to stare at you when you're near.
-- * Plays its footsteps in time with its feet and thuds the camera when they're close.
-- * Flickers the ceiling lights around it and feeds the VHS overlay with interference.
-- * Runs the jumpscare and a short death camera that stays locked on the monster.
--
-- The server (ScrapMonsterAI) only moves the monster; nothing here affects gameplay.

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local shared = ReplicatedStorage:WaitForChild("ScrapMonster")
local soundTemplates = shared:WaitForChild("Sounds")
local jumpscareRemote = shared:WaitForChild("Remotes"):WaitForChild("Jumpscare")
local Lights = require(ReplicatedStorage:WaitForChild("Level0"):WaitForChild("Lights"))

local TAG = "ScrapMonster"
local STATIC_IMAGE = "rbxassetid://111170376588693"

local rad, sin, cos, exp, abs, max, min = math.rad, math.sin, math.cos, math.exp, math.abs, math.max, math.min
local clamp = math.clamp
local TAU = math.pi * 2
local rng = Random.new()

local function E(x, y, z)
	return CFrame.Angles(rad(x), rad(y), rad(z))
end

local function approach(current, target, rate, dt)
	return current + (target - current) * (1 - exp(-rate * dt))
end

----------------------------------------------------------------------
-- Run cycle (keyframes in ReplicatedStorage.ScrapMonster.RunCycle)
----------------------------------------------------------------------

local PART_TO_JOINT = {
	LowerTorso = "Root",
	UpperTorso = "Waist",
	Head = "Neck",
	RightUpperArm = "RightShoulder",
	RightLowerArm = "RightElbow",
	RightHand = "RightWrist",
	LeftUpperArm = "LeftShoulder",
	LeftLowerArm = "LeftElbow",
	LeftHand = "LeftWrist",
	RightUpperLeg = "RightHip",
	RightLowerLeg = "RightKnee",
	RightFoot = "RightAnkle",
	LeftUpperLeg = "LeftHip",
	LeftLowerLeg = "LeftKnee",
	LeftFoot = "LeftAnkle",
}
local JOINTS = {}
for _, joint in PART_TO_JOINT do
	table.insert(JOINTS, joint)
end

local runFrames = {}
local runDuration = 0.5667
local runAuthoredHip = 2
local runContacts = {}
-- Authored ground speed of the run is ~11.4 studs/s at hip height 2 (one cycle = 0.567 s).
-- 0.85 makes the legs turn over a little faster than the ground speed for a frantic look.
local RUN_STRIDE_AUTHORED = 11.4 * 0.5667 * 0.85
local WALK_STRIDE = 12 -- studs per two steps for a 6.4-stud leg

do
	local sequence = shared:FindFirstChild("RunCycle")
	if sequence then
		-- AuthoredHipHeight itself is plugin-only, so it's mirrored in an attribute
		runAuthoredHip = sequence:GetAttribute("AuthoredHipHeight") or 2
		local keyframes = sequence:GetKeyframes()
		table.sort(keyframes, function(a, b)
			return a.Time < b.Time
		end)
		for _, keyframe in keyframes do
			local poses = {}
			for _, pose in keyframe:GetDescendants() do
				if pose:IsA("Pose") and PART_TO_JOINT[pose.Name] then
					poses[PART_TO_JOINT[pose.Name]] = pose.CFrame
				end
			end
			table.insert(runFrames, { time = keyframe.Time, poses = poses })
		end
		if #runFrames >= 2 then
			runDuration = runFrames[#runFrames].time
		end
		-- Foot contacts: the moment one leg becomes more extended than the other, its foot lands.
		local function pitch(cf)
			local x = cf:ToEulerAnglesXYZ()
			return x
		end
		local previous
		for _, frame in runFrames do
			local p = frame.poses
			if p.Root and p.RightHip and p.RightKnee and p.LeftHip and p.LeftKnee then
				local rootPitch = pitch(p.Root)
				local function extension(hip, knee)
					local a1 = rootPitch + pitch(hip)
					return 3.14 * cos(a1) + 3.22 * cos(a1 + pitch(knee))
				end
				local diff = extension(p.RightHip, p.RightKnee) - extension(p.LeftHip, p.LeftKnee)
				if previous then
					if previous < 0 and diff >= 0 then
						table.insert(runContacts, { u = frame.time / runDuration, side = "Right" })
					elseif previous > 0 and diff <= 0 then
						table.insert(runContacts, { u = frame.time / runDuration, side = "Left" })
					end
				end
				previous = diff
			end
		end
	end
	if #runContacts == 0 then
		runContacts = { { u = 0.15, side = "Right" }, { u = 0.65, side = "Left" } }
	end
end

local WALK_CONTACTS = { { u = 0.25, side = "Right" }, { u = 0.75, side = "Left" } }

----------------------------------------------------------------------
-- Poses (degrees: +X pitch = limb forward / head up, legs bend with -knee)
----------------------------------------------------------------------

-- Height of the hip above the sole for a leg pose, and the shin's world pitch.
local function legHeight(rig, pelvisPitch, hip, knee)
	local a1 = pelvisPitch + hip
	local a2 = a1 + knee
	return rig.thigh * cos(rad(a1)) + rig.shin * cos(rad(a2)), a2
end

local function idlePose(rig, t, out)
	local breath = sin(t * TAU * 0.23 + rig.seed)
	local sway = sin(t * TAU * 0.11 + rig.seed * 2)
	local pelvisPitch, hip, knee = -14 + breath * 0.8, 27, -42
	local height, shin = legHeight(rig, pelvisPitch, hip, knee)
	out.Root = CFrame.new(sway * 0.12, -(rig.leg - height) + breath * 0.05, 0) * E(pelvisPitch, sway * 2.5, sway * 1.5)
	out.Waist = E(-25 + breath * 2.4, -sway * 3, -sway)
	out.Neck = E(31 - breath * 1.6, 0, 0)
	out.RightHip = E(hip, 0, 4)
	out.LeftHip = E(hip, 0, -4)
	out.RightKnee = E(knee, 0, 0)
	out.LeftKnee = E(knee, 0, 0)
	out.RightAnkle = E(-shin, 0, 0)
	out.LeftAnkle = E(-shin, 0, 0)
	out.RightShoulder = E(47 + sway * 3 + breath, 0, 13 + breath * 1.5)
	out.LeftShoulder = E(47 - sway * 3 + breath, 0, -13 - breath * 1.5)
	out.RightElbow = E(26, 0, 0)
	out.LeftElbow = E(26, 0, 0)
	out.RightWrist = E(18, 0, -6)
	out.LeftWrist = E(18, 0, 6)
end

-- Long-legged stalking walk. phase: 0..1 over two steps.
local function walkPose(rig, phase, out)
	local phi = phase * TAU
	local s, c = sin(phi), cos(phi)
	local pelvisPitch = -16
	local rightHip = 20 + 30 * s
	local leftHip = 20 - 30 * s
	local rightSwing, leftSwing = max(0, c), max(0, -c)
	local rightKnee = -14 - 58 * rightSwing ^ 1.3
	local leftKnee = -14 - 58 * leftSwing ^ 1.3
	local rightHeight, rightShin = legHeight(rig, pelvisPitch, rightHip, rightKnee)
	local leftHeight, leftShin = legHeight(rig, pelvisPitch, leftHip, leftKnee)
	local yaw, roll = 7 * s, -4 * c
	out.Root = CFrame.new(-0.3 * c, -(rig.leg - max(rightHeight, leftHeight)), 0) * E(pelvisPitch, yaw, roll)
	out.Waist = E(-26 + 2 * abs(s), -yaw * 0.7, -roll * 0.6)
	out.Neck = E(33, -yaw * 0.3, -roll * 0.3)
	out.RightHip = E(rightHip, 0, 3)
	out.LeftHip = E(leftHip, 0, -3)
	out.RightKnee = E(rightKnee, 0, 0)
	out.LeftKnee = E(leftKnee, 0, 0)
	out.RightAnkle = E(-rightShin * 0.85 + 10 * rightSwing, 0, 0)
	out.LeftAnkle = E(-leftShin * 0.85 + 10 * leftSwing, 0, 0)
	local arm = sin(phi - 0.45) -- arms swing loose, a beat behind the legs
	out.RightShoulder = E(48 - 20 * arm, 0, 12)
	out.LeftShoulder = E(48 + 20 * arm, 0, -12)
	out.RightElbow = E(22 + 10 * max(0, -arm), 0, 0)
	out.LeftElbow = E(22 + 10 * max(0, arm), 0, 0)
	out.RightWrist = E(14, 0, -6)
	out.LeftWrist = E(14, 0, 6)
end

local function runPose(rig, phase, out)
	local count = #runFrames
	if count < 2 then
		walkPose(rig, phase, out)
		return
	end
	local t = phase * runDuration
	local i = 1
	while i < count - 1 and runFrames[i + 1].time <= t do
		i += 1
	end
	local a, b = runFrames[i], runFrames[i + 1]
	local alpha = clamp((t - a.time) / max(b.time - a.time, 1e-4), 0, 1)
	for _, joint in JOINTS do
		local ca, cb = a.poses[joint], b.poses[joint]
		if ca and cb then
			out[joint] = ca:Lerp(cb, alpha)
		else
			out[joint] = CFrame.identity
		end
	end
	-- authored at hip height 2: scale the body bob up to this monster's size
	local root = out.Root
	out.Root = CFrame.new(root.Position * rig.hipScale) * root.Rotation
	-- make it read as a monster: deeper hunch and the head thrust forward...
	out.Waist *= E(-14, 0, 0)
	out.Neck *= E(16, 0, 0)
	-- ...and long arms hanging low and wide, flailing opposite the legs with claws spread
	-- (the generated clip's arms stayed tucked against the body).
	local rightLeg = out.RightHip:ToEulerAnglesXYZ()
	local leftLeg = out.LeftHip:ToEulerAnglesXYZ()
	local swing = math.deg(rightLeg - leftLeg) * 0.5 -- positive while the right leg is forward
	out.RightShoulder = E(62 - swing * 0.85, 8, 24 + abs(swing) * 0.15)
	out.LeftShoulder = E(62 + swing * 0.85, -8, -24 - abs(swing) * 0.15)
	out.RightElbow = E(18 + max(0, swing) * 0.6, 0, 0)
	out.LeftElbow = E(18 + max(0, -swing) * 0.6, 0, 0)
	out.RightWrist = E(24, 0, -10)
	out.LeftWrist = E(24, 0, 10)
end

-- Lunging grab when it catches someone.
local function attackPose(rig, t, out)
	local shake = sin(t * 47) * 0.5 + sin(t * 31 + 1.3) * 0.5
	local pelvisPitch = -24
	local rightHeight, rightShin = legHeight(rig, pelvisPitch, 40, -42)
	local leftHeight, leftShin = legHeight(rig, pelvisPitch, 12, -30)
	out.Root = CFrame.new(0, -(rig.leg - max(rightHeight, leftHeight)), -0.6) * E(pelvisPitch, 0, 0)
	out.Waist = E(-22, 0, 0)
	out.Neck = E(40 + shake * 6, shake * 8, shake * 12)
	out.RightHip = E(40, 0, 6)
	out.LeftHip = E(12, 0, -6)
	out.RightKnee = E(-42, 0, 0)
	out.LeftKnee = E(-30, 0, 0)
	out.RightAnkle = E(-rightShin, 0, 0)
	out.LeftAnkle = E(-leftShin, 0, 0)
	out.RightShoulder = E(118 + shake * 5, 0, 30)
	out.LeftShoulder = E(112 - shake * 5, 0, -30)
	out.RightElbow = E(30, 0, 0)
	out.LeftElbow = E(36, 0, 0)
	out.RightWrist = E(-32, 0, 0)
	out.LeftWrist = E(-32, 0, 0)
end

local function blendInto(destination, source, alpha)
	if alpha <= 0.001 then
		return
	end
	for _, joint in JOINTS do
		local a, b = destination[joint], source[joint]
		if a and b then
			destination[joint] = if alpha >= 0.999 then b else a:Lerp(b, alpha)
		end
	end
end

local TWITCHES = {
	{ joint = "Neck", weight = 6, range = Vector3.new(16, 32, 42) },
	{ joint = "RightShoulder", weight = 1, range = Vector3.new(20, 6, 16) },
	{ joint = "LeftShoulder", weight = 1, range = Vector3.new(20, 6, 16) },
	{ joint = "RightWrist", weight = 1, range = Vector3.new(40, 10, 30) },
	{ joint = "LeftWrist", weight = 1, range = Vector3.new(40, 10, 30) },
	{ joint = "Waist", weight = 1, range = Vector3.new(8, 10, 8) },
}
local TWITCH_TOTAL = 0
for _, twitch in TWITCHES do
	TWITCH_TOTAL += twitch.weight
end

-- Sudden, jerky head snaps and finger flexes that hold for a moment and then let go.
local function applyTwitch(rig, t, dt, poses, strength)
	if t >= rig.nextTwitch then
		local roll = rng:NextNumber(0, TWITCH_TOTAL)
		local pick = TWITCHES[1]
		for _, twitch in TWITCHES do
			roll -= twitch.weight
			if roll <= 0 then
				pick = twitch
				break
			end
		end
		if rig.twitchJoint ~= pick.joint then
			rig.twitchOffset = Vector3.zero
		end
		rig.twitchJoint = pick.joint
		rig.twitchTarget = Vector3.new(
			rng:NextNumber(-1, 1) * pick.range.X,
			rng:NextNumber(-1, 1) * pick.range.Y,
			rng:NextNumber(-1, 1) * pick.range.Z
		)
		rig.twitchHold = t + rng:NextNumber(0.2, 1.1)
		rig.nextTwitch = t + rng:NextNumber(1.4, 4.5)
	end
	if not rig.twitchJoint then
		return
	end
	local holding = t < rig.twitchHold
	local goal = if holding then rig.twitchTarget * strength else Vector3.zero
	rig.twitchOffset = rig.twitchOffset:Lerp(goal, 1 - exp(-(if holding then 30 else 3) * dt))
	local o = rig.twitchOffset
	local current = poses[rig.twitchJoint]
	if current then
		poses[rig.twitchJoint] = current * E(o.X, o.Y, o.Z)
	end
end

-- Turns the head toward the local player when it has noticed someone and you're near; while it
-- stands listening it slowly scans the hall instead.
local ALERT_STATES = { Chase = true, Spot = true, Suspicious = true, Investigate = true, Lost = true, Search = true }
local function applyLook(rig, dt, poses, state)
	local camera = workspace.CurrentCamera
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	local point = if head then head.Position else camera.CFrame.Position
	local upper = rig.upper
	local desiredYaw, desiredPitch, weight = 0, 0, 0
	local noticed = state == "Chase" or state == "Spot" or (rig.model:GetAttribute("Alert") or 0) >= 0.3
	if upper and rig.head and state ~= "Kill" and noticed then
		local offset = point - rig.head.Position
		local dist = offset.Magnitude
		if dist > 0.5 and dist < 75 then
			local localDir = upper.CFrame:VectorToObjectSpace(offset.Unit)
			local yaw = math.atan2(-localDir.X, -localDir.Z)
			local pitch = math.asin(clamp(localDir.Y, -1, 1))
			if abs(yaw) < rad(110) then
				desiredYaw = clamp(yaw, -rad(70), rad(70))
				desiredPitch = clamp(pitch, -rad(40), rad(50))
				weight = clamp((75 - dist) / 30, 0, 1)
			end
		end
	end
	if weight < 0.05 and state ~= "Kill" and rig.model:GetAttribute("Listening") then
		local t = os.clock()
		desiredYaw = sin(t * 0.85 + rig.seed) * rad(55)
		desiredPitch = rad(6) + sin(t * 0.41 + rig.seed * 3) * rad(10)
		weight = 1
	end
	local rate = if state == "Chase" then 14 else 5
	rig.lookYaw = approach(rig.lookYaw, desiredYaw, rate, dt)
	rig.lookPitch = approach(rig.lookPitch, desiredPitch, rate, dt)
	rig.lookWeight = approach(rig.lookWeight, weight, 4, dt)
	if rig.lookWeight > 0.01 and poses.Neck then
		local look = CFrame.fromEulerAnglesYXZ(rig.lookPitch, rig.lookYaw, 0)
		poses.Neck = poses.Neck:Lerp(look, rig.lookWeight * 0.85)
	end
end

----------------------------------------------------------------------
-- Rigs
----------------------------------------------------------------------

local rigs = {}
local cameraShake = 0
local footTemplate = soundTemplates:WaitForChild("Footstep")

-- Glowing eyes (local to each player): dim embers while it stalks, white-hot when it hunts you down.
local EYE_OFFSETS = { CFrame.new(-0.165, 0.22, -0.63), CFrame.new(0.165, 0.22, -0.63) }
local eyeFolder = Instance.new("Folder")
eyeFolder.Name = "ScrapMonsterEyes"
eyeFolder.Parent = workspace

local function makeEyes()
	local eyes = {}
	for i = 1, #EYE_OFFSETS do
		local eye = Instance.new("Part")
		eye.Name = "Eye"
		eye.Shape = Enum.PartType.Ball
		eye.Size = Vector3.new(0.12, 0.12, 0.12)
		eye.Material = Enum.Material.Neon
		eye.Color = Color3.fromRGB(255, 236, 214)
		eye.Anchored = true
		eye.CanCollide = false
		eye.CanQuery = false
		eye.CanTouch = false
		eye.CastShadow = false
		local glow = Instance.new("PointLight")
		glow.Range = 3
		glow.Brightness = 1
		glow.Color = Color3.fromRGB(255, 228, 208)
		glow.Parent = eye
		eye.Parent = eyeFolder
		eyes[i] = eye
	end
	return eyes
end

local function setupRig(model)
	if rigs[model] then
		return
	end
	local humanoid = model:WaitForChild("Humanoid", 10)
	local root = model:WaitForChild("HumanoidRootPart", 10)
	if not humanoid or not root then
		return
	end
	local motors = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Motor6D") then
			motors[d.Name] = d
		end
	end
	if not (motors.RightHip and motors.RightKnee and motors.RightAnkle) then
		warn("[ScrapMonster] rig is missing leg joints: " .. model:GetFullName())
		return
	end
	local thigh = (motors.RightKnee.C0.Position - motors.RightHip.C1.Position).Magnitude
	local shin = (motors.RightAnkle.C0.Position - motors.RightKnee.C1.Position).Magnitude
	rigs[model] = {
		model = model,
		humanoid = humanoid,
		root = root,
		head = model:FindFirstChild("Head"),
		upper = model:FindFirstChild("UpperTorso"),
		feet = { Right = model:FindFirstChild("RightFoot"), Left = model:FindFirstChild("LeftFoot") },
		motors = motors,
		thigh = thigh,
		shin = shin,
		leg = thigh + shin,
		hipScale = humanoid.HipHeight / runAuthoredHip,
		seed = rng:NextNumber(0, 100),
		walkPhase = 0,
		runPhase = 0,
		moveMix = 0,
		runMix = 0,
		killMix = 0,
		lookYaw = 0,
		lookPitch = 0,
		lookWeight = 0,
		nextTwitch = os.clock() + rng:NextNumber(1, 3),
		twitchJoint = nil,
		twitchTarget = Vector3.zero,
		twitchOffset = Vector3.zero,
		twitchHold = 0,
		poses = {},
		walkBuffer = {},
		runBuffer = {},
		attackBuffer = {},
		visible = false,
		nextVisibilityCheck = 0,
		eyes = makeEyes(),
		eyeGlow = 0,
	}
end

local function removeRig(model)
	local rig = rigs[model]
	if rig then
		for _, eye in rig.eyes do
			eye:Destroy()
		end
		rigs[model] = nil
	end
end

local function crossed(previous, current, mark)
	if current >= previous then
		return previous < mark and mark <= current
	end
	return mark > previous or mark <= current
end

local function playFootstep(rig, side, running)
	local foot = rig.feet[side]
	if not foot then
		return
	end
	local sound = footTemplate:Clone()
	sound.PlaybackSpeed = (if running then 1.05 else 0.82) * rng:NextNumber(0.92, 1.08)
	sound.Volume = if running then 2.2 else 1.5
	sound.Parent = foot
	sound:Play()
	Debris:AddItem(sound, 2)
	local camera = workspace.CurrentCamera
	local dist = (foot.Position - camera.CFrame.Position).Magnitude
	if dist < 60 then
		cameraShake = max(cameraShake, (1 - dist / 60) ^ 2 * (if running then 1 else 0.55))
	end
end

local function updateRig(rig, dt, now)
	local model, root = rig.model, rig.root
	if not root.Parent then
		return
	end
	local velocity = root.AssemblyLinearVelocity
	local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	local debugSpeed = model:GetAttribute("AnimDebugSpeed")
	if typeof(debugSpeed) == "number" then
		speed = debugSpeed
	end
	local state = model:GetAttribute("AnimDebugState") or model:GetAttribute("State") or "Patrol"

	local moving = clamp((speed - 0.6) / 2.4, 0, 1)
	local running = if speed > 19 or (state == "Chase" and speed > 8) then 1 else 0
	local killing = if state == "Kill" or state == "Spot" then 1 else 0 -- "Spot": it screams when it first sees you
	rig.moveMix = approach(rig.moveMix, moving, 8, dt)
	rig.runMix = approach(rig.runMix, running, 6, dt)
	rig.killMix = approach(rig.killMix, killing, if killing > rig.killMix then 16 else 4, dt)

	-- Phases advance with distance travelled, so the feet don't slide.
	local previousWalk, previousRun = rig.walkPhase, rig.runPhase
	rig.walkPhase = (rig.walkPhase + speed * dt / (WALK_STRIDE * rig.leg / 6.36)) % 1
	rig.runPhase = (rig.runPhase + speed * dt / (RUN_STRIDE_AUTHORED * rig.hipScale)) % 1

	local poses = rig.poses
	idlePose(rig, now, poses)
	if rig.moveMix > 0.001 then
		local gait = rig.walkBuffer
		walkPose(rig, rig.walkPhase, gait)
		if rig.runMix > 0.001 then
			runPose(rig, rig.runPhase, rig.runBuffer)
			blendInto(gait, rig.runBuffer, rig.runMix)
		end
		blendInto(poses, gait, rig.moveMix)
	end
	if rig.killMix > 0.001 then
		attackPose(rig, now, rig.attackBuffer)
		blendInto(poses, rig.attackBuffer, rig.killMix)
	end
	applyTwitch(rig, now, dt, poses, (1 - 0.8 * rig.runMix * rig.moveMix) * (1 - rig.killMix))
	applyLook(rig, dt, poses, state)

	for joint, cframe in poses do
		local motor = rig.motors[joint]
		if motor then
			motor.Transform = cframe
		end
	end

	-- Footsteps in time with the feet.
	if rig.moveMix > 0.5 and speed > 2 then
		if rig.runMix > 0.5 then
			for _, contact in runContacts do
				if crossed(previousRun, rig.runPhase, contact.u) then
					playFootstep(rig, contact.side, true)
				end
			end
		else
			for _, contact in WALK_CONTACTS do
				if crossed(previousWalk, rig.walkPhase, contact.u) then
					playFootstep(rig, contact.side, false)
				end
			end
		end
	end
end

CollectionService:GetInstanceAddedSignal(TAG):Connect(function(model)
	task.spawn(setupRig, model)
end)
CollectionService:GetInstanceRemovedSignal(TAG):Connect(removeRig)

-- Eyes follow the posed head every frame (after the joints have moved).
RunService.RenderStepped:Connect(function(dt)
	for _, rig in rigs do
		local head = rig.head
		if head and head.Parent then
			local state = rig.model:GetAttribute("AnimDebugState") or rig.model:GetAttribute("State")
			local hunting = state == "Chase" or state == "Kill" or state == "Spot"
			local goal = if hunting then 1 elseif ALERT_STATES[state] then 0.62 else 0.35
			rig.eyeGlow = approach(rig.eyeGlow, goal, if hunting then 10 else 2, dt)
			local flicker = if not player:GetAttribute("ReducedEffects") and state == "Kill" then rng:NextNumber(0.75, 1) else 1
			local glow = rig.eyeGlow * flicker
			for i, eye in rig.eyes do
				eye.CFrame = head.CFrame * EYE_OFFSETS[i]
				eye.Transparency = 0.55 * (1 - glow)
				local light = eye:FindFirstChildOfClass("PointLight")
				if light then
					light.Brightness = 0.3 + 2.2 * glow
					light.Range = 2 + 3 * glow
				end
			end
		end
	end
end)
for _, model in CollectionService:GetTagged(TAG) do
	task.spawn(setupRig, model)
end

----------------------------------------------------------------------
-- Flickering lights near the monster
----------------------------------------------------------------------

-- The lights are shared with blackouts and hallucinations (ReplicatedStorage.Level0.Lights), so a
-- light the monster flickers back on stays dark if the power is out.
local LIGHT_CELL = Lights.CELL
local FLICKER_RADIUS = 46
local lightGrid = Lights.grid
local flickering = {}

local function setLit(entry, on)
	Lights.setFlicker(entry, if on then 1 else 0.06)
	entry.off = not on
end

local nextFlicker = 0
local function updateFlicker(now)
	if now < nextFlicker then
		return
	end
	nextFlicker = now + 0.05
	local active = {}
	for _, rig in rigs do
		local p = rig.root.Position
		local cx, cz = math.floor(p.X / LIGHT_CELL), math.floor(p.Z / LIGHT_CELL)
		local state = rig.model:GetAttribute("State")
		local chase = state == "Chase" or state == "Spot"
		for dx = -2, 2 do
			for dz = -2, 2 do
				local list = lightGrid[(cx + dx) .. "," .. (cz + dz)]
				if list then
					for _, entry in list do
						local d = Vector2.new(entry.position.X - p.X, entry.position.Z - p.Z).Magnitude
						if d < FLICKER_RADIUS then
							active[entry] = max(active[entry] or 0, (1 - d / FLICKER_RADIUS) * (if chase then 1 else 0.7))
						end
					end
				end
			end
		end
	end
	local reduced = player:GetAttribute("ReducedEffects") == true
	for entry, strength in active do
		if reduced then
			Lights.setFlicker(entry, 1 - 0.4 * strength)
			flickering[entry] = "dim"
			continue
		elseif flickering[entry] == "dim" then
			setLit(entry, true)
		end
		flickering[entry] = true
		if entry.off then
			if rng:NextNumber() < 0.55 then
				setLit(entry, true)
			end
		elseif rng:NextNumber() < 0.28 * strength then
			setLit(entry, false)
		end
	end
	for entry in flickering do
		if not active[entry] then
			setLit(entry, true)
			flickering[entry] = nil
		end
	end
end

----------------------------------------------------------------------
-- Interference for the VHS overlay
----------------------------------------------------------------------

local visibilityParams = RaycastParams.new()
visibilityParams.FilterType = Enum.RaycastFilterType.Exclude
visibilityParams.RespectCanCollide = true
local interference = 0

local function updateInterference(dt, now)
	local camera = workspace.CurrentCamera
	local eye = camera.CFrame.Position
	local strongest = 0
	for _, rig in rigs do
		local head = rig.head or rig.root
		local dist = (head.Position - eye).Magnitude
		if now >= rig.nextVisibilityCheck then
			rig.nextVisibilityCheck = now + 0.15
			local ignore = { rig.model }
			if player.Character then
				table.insert(ignore, player.Character)
			end
			visibilityParams.FilterDescendantsInstances = ignore
			rig.visible = dist < 220 and workspace:Raycast(eye, head.Position - eye, visibilityParams) == nil
		end
		local near = clamp((95 - dist) / 80, 0, 1)
		local level = near * (if rig.visible then 1 else 0.5)
		local state = rig.model:GetAttribute("State")
		if (state == "Chase" or state == "Spot") and dist < 140 then
			level += 0.25
		end
		strongest = max(strongest, level)
	end
	interference = approach(interference, min(strongest, 1), if strongest > interference then 6 else 1.5, dt)
	cameraShake *= exp(-7 * dt)
	camera:SetAttribute("VHSInterference", interference)
	camera:SetAttribute("VHSShake", cameraShake)
end

----------------------------------------------------------------------
-- Main loop: poses are written before physics so they show this frame
----------------------------------------------------------------------

RunService.PreSimulation:Connect(function(dt)
	local now = os.clock()
	local eye = workspace.CurrentCamera.CFrame.Position
	for model, rig in rigs do
		if not model.Parent then
			removeRig(model)
		else
			-- far-away monsters update less often
			local far = (rig.root.Position - eye).Magnitude > 260
			rig.skip = (rig.skip or 0) + dt
			if not far or rig.skip >= 0.1 then
				updateRig(rig, rig.skip, now)
				rig.skip = 0
			end
		end
	end
	updateFlicker(now)
	updateInterference(dt, now)
end)

----------------------------------------------------------------------
-- Jumpscare + death camera
----------------------------------------------------------------------

local deathCamActive = false

local function newLabel(parent, props)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.FontFace = Font.new("rbxasset://fonts/families/Inconsolata.json", Enum.FontWeight.Bold)
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.6
	for key, value in props do
		label[key] = value
	end
	label.Parent = parent
	return label
end

local function runDeathCam(monster)
	local head = monster:FindFirstChild("Head")
	local root = monster:FindFirstChild("HumanoidRootPart")
	if not (head and root) then
		return
	end
	deathCamActive = true
	local camera = workspace.CurrentCamera
	local savedFov = camera.FieldOfView
	camera.CameraType = Enum.CameraType.Scriptable

	local gui = Instance.new("ScreenGui")
	gui.Name = "ScrapMonsterDeath"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 50
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local red = Instance.new("Frame")
	red.Size = UDim2.fromScale(1, 1)
	red.BackgroundColor3 = Color3.fromRGB(150, 0, 0)
	red.BackgroundTransparency = if player:GetAttribute("ReducedEffects") then 0.45 else 0.1
	red.BorderSizePixel = 0
	red.ZIndex = 1
	red.Parent = gui

	local static = Instance.new("ImageLabel")
	static.Image = STATIC_IMAGE
	static.ScaleType = Enum.ScaleType.Tile
	static.TileSize = UDim2.fromOffset(256, 256)
	static.Size = UDim2.new(1, 256, 1, 256)
	static.BackgroundTransparency = 1
	static.Visible = not player:GetAttribute("ReducedEffects")
	static.ImageTransparency = 0.5
	static.ZIndex = 2
	static.Parent = gui

	local black = Instance.new("Frame")
	black.Size = UDim2.fromScale(1, 1)
	black.BackgroundColor3 = Color3.new(0, 0, 0)
	black.BackgroundTransparency = 1
	black.BorderSizePixel = 0
	black.ZIndex = 3
	black.Parent = gui

	local title = newLabel(gui, {
		Text = "SIGNAL LOST",
		TextSize = 46,
		Size = UDim2.new(1, 0, 0, 60),
		Position = UDim2.fromScale(0, 0.44),
		TextTransparency = 1,
		TextStrokeTransparency = 1,
		ZIndex = 4,
	})
	local subtitle = newLabel(gui, {
		Text = "",
		TextSize = 22,
		Size = UDim2.new(1, 0, 0, 30),
		Position = UDim2.fromScale(0, 0.86),
		TextTransparency = 1,
		ZIndex = 4,
	})
	gui.Parent = player:WaitForChild("PlayerGui")

	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "ScrapMonsterDeathGrade"
	grade.TintColor = Color3.fromRGB(255, 130, 120)
	grade.Contrast = 0.45
	grade.Saturation = -0.1
	grade.Parent = camera

	-- light its face so the jumpscare reads in the dark
	local lamp = Instance.new("Part")
	lamp.Anchored = true
	lamp.CanCollide = false
	lamp.CanQuery = false
	lamp.CanTouch = false
	lamp.Transparency = 1
	lamp.Size = Vector3.new(0.2, 0.2, 0.2)
	local light = Instance.new("PointLight")
	light.Range = 12
	light.Brightness = 3
	light.Color = Color3.fromRGB(255, 205, 185)
	light.Parent = lamp
	lamp.Parent = eyeFolder -- lights inside the Camera don't shine, so it lives in the local folder

	local scream = soundTemplates:FindFirstChild("Scream")
	if scream then
		scream = scream:Clone()
		scream.Parent = gui
		scream:Play()
	end
	local hiss = soundTemplates:FindFirstChild("Static")
	if hiss then
		hiss = hiss:Clone()
		hiss.Volume = 0.9
		hiss.Parent = gui
		hiss:Play()
	end

	local cameraParams = RaycastParams.new()
	cameraParams.FilterType = Enum.RaycastFilterType.Exclude
	cameraParams.RespectCanCollide = true
	cameraParams.FilterDescendantsInstances = { monster, player.Character }

	local start = os.clock()
	local steadyShot = nil
	local followPosition = nil
	local lastRoot = root.Position
	local cutUntil = 0
	local respawnAt = start + Players.RespawnTime

	RunService:BindToRenderStep("ScrapMonsterDeathCam", Enum.RenderPriority.Camera.Value + 10, function(dt)
		local t = os.clock() - start
		local reduced = player:GetAttribute("ReducedEffects") == true
		static.Visible = not reduced
		if not reduced then
			if steadyShot then
				if t < 1.35 then title.TextTransparency = 1 end
				if t >= 1.8 then red.BackgroundTransparency = 1 end
			end
			steadyShot = nil
			static.Position = UDim2.fromOffset(-rng:NextInteger(0, 255), -rng:NextInteger(0, 255))
		end
		if not head.Parent or not root.Parent then
			return
		end
		if reduced and t < 1.8 then
			if not steadyShot then
				local face = head.CFrame
				local focus = face.Position + face.UpVector * 0.1
				steadyShot = CFrame.lookAt(focus + face.LookVector * 4.4, focus)
			end
			camera.CFrame = steadyShot
			camera.FieldOfView = savedFov
			lamp.CFrame = steadyShot
			red.BackgroundTransparency = 0.45
			title.TextTransparency = 0
		elseif t < 1.35 then
			-- its face lunging into the lens
			local face = head.CFrame
			local k = clamp(t / 0.3, 0, 1)
			local distance = 4.4 - 2.6 * (1 - (1 - k) ^ 3)
			local amount = 1 - 0.5 * clamp((t - 0.9) / 0.45, 0, 1)
			local shake = E(rng:NextNumber(-3, 3) * amount, rng:NextNumber(-3, 3) * amount, rng:NextNumber(-4, 4) * amount)
			local eye = face.Position + face.LookVector * distance + face.UpVector * 0.1
			camera.CFrame = CFrame.lookAt(eye, face.Position + face.UpVector * 0.1) * shake
			camera.FieldOfView = 70 - 14 * k
			lamp.CFrame = CFrame.new(eye + face.LookVector * 0.6)
			red.BackgroundTransparency = 0.2 + 0.55 * rng:NextNumber()
			static.ImageTransparency = 0.4 + 0.35 * rng:NextNumber()
		elseif t < 1.8 then
			-- the tape cuts out
			red.BackgroundTransparency = 1
			static.ImageTransparency = 0
			title.TextTransparency = if (t * 6) % 1 < 0.7 then 0 else 1
		else
			-- watch the monster until you respawn
			if reduced then red.BackgroundTransparency = 1 end
			if not followPosition then
				light.Enabled = false
				grade.TintColor = Color3.fromRGB(240, 232, 225)
				grade.Saturation = -0.6
				grade.Contrast = 0.15
				camera.FieldOfView = 70
				title.TextSize = 30
				title.Position = UDim2.fromScale(0, 0.08)
				if hiss then
					hiss.Volume = 0.18
				end
			end
			title.TextTransparency = if reduced or (t * 2) % 1 < 0.6 then 0 else 1
			subtitle.TextTransparency = 0
			if player:GetAttribute("Lives") == 0 then
				subtitle.Text = "NO LIVES LEFT"
			else
				subtitle.Text = string.format("REWINDING TAPE... %d", math.max(0, math.ceil(respawnAt - os.clock())))
			end

			local rootCFrame = root.CFrame
			local focus = head.Position
			local desired = rootCFrame.Position - rootCFrame.LookVector * 15 + Vector3.new(0, 6, 0)
			local hit = workspace:Raycast(focus, desired - focus, cameraParams)
			if hit then
				desired = hit.Position + (focus - desired).Unit * 1.2
			end
			-- if the monster slips away (teleports), cut the feed instead of flying across the map
			if (root.Position - lastRoot).Magnitude > 25 then
				followPosition = nil
				cutUntil = os.clock() + 0.25
			end
			lastRoot = root.Position
			followPosition = if followPosition then followPosition:Lerp(desired, 1 - exp(-12 * dt)) else desired
			camera.CFrame = CFrame.lookAt(followPosition, focus)
			static.ImageTransparency = if os.clock() < cutUntil then 0 else 0.8 + 0.08 * rng:NextNumber()
			black.BackgroundTransparency = 0.6
		end
	end)

	local connection
	local finished = false
	local function finish(character)
		if finished then
			return
		end
		finished = true
		if connection then
			connection:Disconnect()
		end
		RunService:UnbindFromRenderStep("ScrapMonsterDeathCam")
		gui:Destroy()
		grade:Destroy()
		lamp:Destroy()
		if not character then
			-- out of lives: no respawn is coming; Level0Client takes the camera from here (spectating)
			camera.FieldOfView = savedFov
			camera.CameraType = Enum.CameraType.Custom
			deathCamActive = false
			return
		end
		-- come back looking straight ahead, not at the floor the death cam was pointing at
		local spawnRoot = character:WaitForChild("HumanoidRootPart", 5)
		if spawnRoot then
			local eye = spawnRoot.Position + Vector3.new(0, 1.5, 0)
			camera.CFrame = CFrame.lookAt(eye, eye + spawnRoot.CFrame.LookVector)
		end
		camera.CameraType = Enum.CameraType.Custom
		camera.CameraSubject = character:WaitForChild("Humanoid")
		camera.FieldOfView = savedFov
		camera:SetAttribute("VHSRewind", os.clock())
		deathCamActive = false
	end
	connection = player.CharacterAdded:Connect(finish)
	task.delay(Players.RespawnTime + 1.2, function()
		if not finished and player:GetAttribute("Spectating") then
			finish(nil)
		end
	end)
end

-- Spawn looking straight ahead (first-person spawns otherwise start staring at the carpet).
local function levelCamera(character)
	if deathCamActive then
		return -- the death cam levels it itself when it hands control back
	end
	local humanoid = character:WaitForChild("Humanoid", 5)
	if not humanoid then
		return
	end
	local camera = workspace.CurrentCamera
	local waited = os.clock()
	while camera.CameraSubject ~= humanoid and os.clock() - waited < 3 do
		task.wait()
	end
	-- keep the facing, drop the downward tilt, for the few frames the camera takes to settle
	for _ = 1, 8 do
		task.wait()
		if deathCamActive then
			return
		end
		local cframe = camera.CFrame
		local flat = cframe.LookVector * Vector3.new(1, 0, 1)
		if flat.Magnitude > 0.01 then
			camera.CFrame = CFrame.lookAt(cframe.Position, cframe.Position + flat.Unit)
		end
	end
end
player.CharacterAdded:Connect(levelCamera)
if player.Character then
	task.spawn(levelCamera, player.Character)
end

jumpscareRemote.OnClientEvent:Connect(function(monster)
	if not deathCamActive and typeof(monster) == "Instance" then
		runDeathCam(monster)
	end
end)
