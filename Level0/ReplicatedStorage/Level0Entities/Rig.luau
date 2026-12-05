-- Client-side face and head driver for the Blender-made entities.
local Rig = {}

function Rig.attach(model)
	local body = model:WaitForChild("Body")
	local parts = {}
	for _, n in { "UpperTeeth", "LowerTeeth", "EyeL", "EyeR" } do
		parts[n] = model:WaitForChild(n)
	end
	local head = body:FindFirstChild("Head", true)
	local neck = body:FindFirstChild("Neck", true)
	if not (head and head:IsA("Bone")) then
		return nil
	end
	local headRest = body.CFrame:ToObjectSpace(head.TransformedWorldCFrame).Rotation
	local neckRest = neck and body.CFrame:ToObjectSpace(neck.TransformedWorldCFrame).Rotation
	local offsets, sizes = {}, {}
	for n, p in parts do
		offsets[n] = head.TransformedWorldCFrame:ToObjectSpace(p.CFrame)
		sizes[n] = p.Size
	end
	local self = { model = model, body = body, head = head }
	local yaw, pitch = 0, 0
	-- Procedural body motion (Black Wanderer only): walk, idle, reach, lunge, frozen statue poses.
	local animBones = {}
	for _, n in { "Hips", "Spine", "UpperArmL", "LowerArmL", "HandL", "UpperArmR", "LowerArmR", "HandR", "UpperLegL", "LowerLegL", "FootL", "UpperLegR", "LowerLegR", "FootR" } do
		local b = body:FindFirstChild(n, true)
		if b and b:IsA("Bone") then
			animBones[n] = { bone = b, rest = body.CFrame:ToObjectSpace(b.TransformedWorldCFrame).Rotation }
		end
	end
	local poseBlend = 1
	local function pose(n, x, y, z, lift)
		local e = animBones[n]
		if e then
			local goal = e.rest:Inverse() * CFrame.new(0,lift or 0,0) * CFrame.Angles(x,y or 0,z or 0) * e.rest
			e.bone.Transform = e.bone.Transform:Lerp(goal,poseBlend)
		end
	end
	local last, speed, phase, reachNow = body.Position, 0, math.random() * 6, 0
	local statueL, statueR, statueLean = 0.2, -0.1, 0.1
	local function animate(dt, tension)
		if not animBones.UpperLegL then
			return
		end
		dt = math.clamp(dt, 1 / 240, 0.12)
		poseBlend = 1-math.exp(-dt*14)
		local p = body.Position
		local moved = Vector3.new(p.X - last.X, 0, p.Z - last.Z).Magnitude
		last = p
		local jumped = moved > math.max(2.8, 32*dt)
		local scale = body.Size.Y / (model:GetAttribute("BaseHeight") or body.Size.Y)
		speed += ((if jumped then 0 else moved / dt) - speed) * (1 - math.exp(-dt * 9))
		phase = (phase + speed * dt / (1.27 * scale)) % (math.pi*2)
		local w = math.clamp(speed / (4 * scale), 0, 1)
		local L, t = math.sin(phase), os.clock()
		local kind = model:GetAttribute("Behavior")
		if kind == "angel" then
			if jumped then
				statueL, statueR, statueLean = 0.1 + math.random() * 1.5, 0.1 + math.random() * 1.5, math.random() * 0.45
			end
			local peek = model:GetAttribute("Peek") or 0
			pose("Spine", -statueLean - math.abs(peek) * 0.8, 0, peek * 1.5)
			pose("UpperArmL", statueL)
			pose("UpperArmR", statueR)
			pose("LowerArmL", 0.5)
			pose("LowerArmR", 0.5)
			return
		end
		local lunge = model:GetAttribute("Lunge")
		local goal = if lunge then 2.0 elseif kind == "hostile" then 1.05 else 0
		reachNow += (goal - reachNow) * (1 - math.exp(-dt * (if lunge then 18 else 5)))
		local lean = (if lunge then 0.5 elseif kind == "hostile" then 0.3 else 0.07) + 0.62*tension
		pose("Hips", .025*w, .13*L*w, .055*math.cos(phase)*w, .12*scale*math.sin(phase*2)*w)
		local peek = model:GetAttribute("Peek") or 0
		pose("Spine", -lean - math.abs(peek) * 0.8 + 0.018 * math.sin(t * 1.1), -0.14 * L * w, peek * 1.5 + 0.035 * math.sin(t * 0.7))
		for _, side in { { "L", 1 }, { "R", -1 } } do
			local n, s = side[1], side[2]
			local cycle = phase + (if s == 1 then 0 else math.pi)
			local stride = math.sin(cycle)
			local swing = math.max(0, -math.cos(cycle)) ^ 1.55
			pose("UpperLeg" .. n, .62*stride*w + .45*tension, 0, .035*s*w)
			pose("LowerLeg" .. n, -(swing*.98+.04)*w-.8*tension)
			pose("Foot" .. n, (.25*stride + .28*swing)*w)
			pose("UpperArm" .. n, reachNow + (.8+s*.18)*tension - .42*stride*w + .045*math.sin(t*1.05+s), .04*s, .085*s + .05*swing*s)
			pose("LowerArm" .. n, .18 + .75*tension + .31*swing*w + reachNow*.29)
			pose("Hand" .. n, .12 + .13*math.sin(t*2.3+s) + reachNow*.2, .045*s, .05*stride*w)
		end
	end

	function self.update(dt, lookAt, smile, tension)
		if not body.Parent then
			return false
		end
		animate(dt, tension or 0)
		if lookAt then
			local d = body.CFrame:VectorToObjectSpace((lookAt - head.TransformedWorldCFrame.Position).Unit)
			local y = math.clamp(math.atan2(-d.X, -d.Z), math.rad(-62), math.rad(62))
			local p = math.clamp(math.asin(math.clamp(d.Y, -1, 1)), math.rad(-38), math.rad(38))
			local k = 1 - math.exp(-dt * 3.2)
			yaw += (y - yaw) * k
			pitch += (p - pitch) * k
		end
		local turn = CFrame.Angles(pitch * 0.6, yaw * 0.6, 0)
		head.Transform = headRest:Inverse() * turn * headRest
		if neck then
			local n = CFrame.Angles(pitch * 0.4, yaw * 0.4, 0)
			neck.Transform = neckRest:Inverse() * n * neckRest
		end
		local base = head.TransformedWorldCFrame
		local scale = body.Size.Y / (model:GetAttribute("BaseHeight") or body.Size.Y)
		local open = math.clamp(smile or 1, 0, 1)
		for n, p in parts do
			local c = base * offsets[n]
			if n == "UpperTeeth" or n == "LowerTeeth" then
				local dir = if n == "UpperTeeth" then 1 else -1
				p.Size = sizes[n] * Vector3.new(0.55 + 0.45 * open, 0.06 + 0.94 * open, 1)
				p.CFrame = c * CFrame.new(0, dir * (0.075 * open - 0.06) * scale, 0)
				p.LocalTransparencyModifier = if open < 0.02 then 1 else 0
			else
				p.CFrame = c
			end
		end
		return true
	end
	return self
end

return Rig
