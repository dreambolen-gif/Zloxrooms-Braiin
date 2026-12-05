-- Plays the Blender-made R6 zombie animations (ReplicatedStorage.Level0Entities.MimicZombieAnims)
-- on every mimic, on this client only. The server sets the mimic's "Mood" attribute:
--   calm  -> Shamble while moving, Idle (sway + neck twitch) while standing
--   stare -> Stare (unnaturally still, head cocked) while it's being watched
--   rush  -> Rush (arms out, deep lean, long strides)
--   grab  -> Grab (one-shot lunge for the absorb kill, holds the last pose)
-- Joints are driven through Motor6D.Transform, which never replicates, so this is purely visual.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Anims = require(ReplicatedStorage:WaitForChild("Level0Entities"):WaitForChild("MimicZombieAnims"))
local JOINTS = Anims.joints
local BLEND = 0.22
local CULL = 220

-- Pre-build CFrames for every frame of every clip.
local clips = {}
for name, clip in Anims do
	if typeof(clip) == "table" and clip.frames then
		local frames = {}
		for i, row in clip.frames do
			local pose = { CFrame.new(row[1], row[2], row[3], row[4], row[5], row[6], row[7]) }
			for j = 0, 4 do
				local k = 8 + j * 4
				pose[j + 2] = CFrame.new(0, 0, 0, row[k], row[k + 1], row[k + 2], row[k + 3])
			end
			frames[i] = pose
		end
		clips[name] = { fps = clip.fps, loop = clip.loop, frames = frames, length = #frames / clip.fps }
	end
end

local function sample(clip, t, out)
	local n = #clip.frames
	local f = t * clip.fps
	local i0, i1
	if clip.loop then
		f %= n
		i0 = math.floor(f) + 1
		i1 = i0 % n + 1
	else
		f = math.min(f, n - 1)
		i0 = math.floor(f) + 1
		i1 = math.min(i0 + 1, n)
	end
	local a = f - math.floor(f)
	local p0, p1 = clip.frames[i0], clip.frames[i1]
	for j = 1, #JOINTS do
		out[j] = p0[j]:Lerp(p1[j], a)
	end
	return out
end

local active = {} -- [model] = state

local function attach(model)
	if active[model] then
		return
	end
	local state = { model = model, motors = {}, clip = "Idle", t = math.random() * 3, prevPose = nil, blend = 1, pose = {} }
	local function bind()
		for j, name in JOINTS do
			if not state.motors[j] then
				local m = model:FindFirstChild(name, true)
				if m and m:IsA("Motor6D") then
					local q = m.C0.Rotation
					state.motors[j] = { motor = m, q = q, qi = q:Inverse() }
				end
			end
		end
	end
	bind()
	state.root = model:FindFirstChild("HumanoidRootPart")
	state.bind = bind
	active[model] = state
end

local function detach(model)
	local state = active[model]
	if state then
		for _, e in state.motors do
			if e.motor.Parent then
				e.motor.Transform = CFrame.identity
			end
		end
	end
	active[model] = nil
end

CollectionService:GetInstanceAddedSignal("Mimic"):Connect(attach)
CollectionService:GetInstanceRemovedSignal("Mimic"):Connect(detach)
for _, m in CollectionService:GetTagged("Mimic") do
	attach(m)
end

local function choose(state, speed)
	local mood = state.model:GetAttribute("Mood") or "calm"
	if mood == "grab" then
		return "Grab", 1
	elseif mood == "rush" then
		return "Rush", math.clamp(speed / 21, 0.6, 1.4)
	elseif mood == "stare" then
		return "Stare", 1
	elseif speed > 1.2 then
		-- the shamble was keyed for ~6.5 studs/s; faster walking plays it faster
		return "Shamble", math.clamp(speed / 6.5, 0.7, 1.9)
	end
	return "Idle", 1
end

local camera = workspace.CurrentCamera
RunService.Stepped:Connect(function(_, dt)
	camera = workspace.CurrentCamera
	local eye = camera and camera.CFrame.Position or Vector3.zero
	for model, state in active do
		if not model.Parent then
			active[model] = nil
			continue
		end
		local root = state.root or model:FindFirstChild("HumanoidRootPart")
		state.root = root
		if not root or (root.Position - eye).Magnitude > CULL then
			continue
		end
		if #state.motors < #JOINTS then
			state.bind()
		end
		local v = root.AssemblyLinearVelocity
		local speed = Vector3.new(v.X, 0, v.Z).Magnitude
		local name, rate = choose(state, speed)
		if name ~= state.clip then
			-- crossfade from whatever pose it's in now
			state.prevPose = table.clone(state.pose)
			state.blend = 0
			state.clip = name
			state.t = if clips[name].loop and name ~= "Rush" then math.random() * clips[name].length else 0
		end
		local clip = clips[name]
		state.t += dt * rate
		sample(clip, state.t, state.pose)
		if state.blend < 1 and state.prevPose and #state.prevPose == #JOINTS then
			state.blend = math.min(1, state.blend + dt / BLEND)
			local a = state.blend
			a = a * a * (3 - 2 * a)
			for j = 1, #JOINTS do
				state.pose[j] = state.prevPose[j]:Lerp(state.pose[j], a)
			end
		end
		for j, e in state.motors do
			local p = state.pose[j]
			if p and e.motor.Parent then
				e.motor.Transform = e.qi * p * e.q
			end
		end
	end
end)
