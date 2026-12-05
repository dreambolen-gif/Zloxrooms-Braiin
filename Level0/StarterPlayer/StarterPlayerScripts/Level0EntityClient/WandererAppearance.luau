-- Render a client-local skin for every replicated morph. Nothing in this model
-- is jointed to a character. Drawing a face must never move a gameplay assembly.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ContentProvider = game:GetService("ContentProvider")
local Lighting = game:GetService("Lighting")
local localPlayer = Players.LocalPlayer
local template = ReplicatedStorage.Level0Entities.Wanderer
local breath = ReplicatedStorage.Level0.Sounds.EerieBreath

local function smooth(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

return function(Rig)
	local visuals, bindings = {}, {}
	local cameraEffect, lastFov, fovOffset, effectCamera
	local function resetFov()
		if effectCamera and lastFov and math.abs(effectCamera.FieldOfView - lastFov) < 0.001 then
			effectCamera.FieldOfView -= fovOffset
		end
		lastFov, effectCamera = nil, nil
	end
	local function resetCamera()
		resetFov()
		if cameraEffect then cameraEffect:Destroy(); cameraEffect = nil end
	end
	local function remove(player)
		local visual = visuals[player]
		if visual then
			visual.model:Destroy()
			visuals[player] = nil
			if player == localPlayer then resetCamera() end
		end
	end
	local function refresh(player, ch)
		if player.Character ~= ch then return end
		local phase, kind = ch:GetAttribute("MorphPhase"), ch:GetAttribute("WandererKind")
		if not phase or not kind then remove(player); return end
		local v = visuals[player]
		if not v then
			local model = template:Clone()
			model.Name = "WandererAppearance"
			model:ScaleTo(if kind == "tallWanderer" then 0.85 else 0.52)
			local parts = {}
			for _, part in model:GetDescendants() do
				if part:IsA("BasePart") then
					part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery = true, false, false, false
					part.CastShadow = false
					parts[part] = part.Transparency
					part.Transparency = 1
				end
			end
			local driver = Rig.attach(model)
			local glow = model:FindFirstChildWhichIsA("PointLight", true)
			local mist = Instance.new("ParticleEmitter")
			mist.Name = "Dissolve"
			mist.Texture = "rbxasset://textures/particles/smoke_main.dds"
			mist.Color = ColorSequence.new(Color3.fromRGB(40,36,32))
			mist.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(0.28,0.60),NumberSequenceKeypoint.new(1,1)})
			mist.Size = NumberSequence.new(0.4,1.8)
			mist.Lifetime = NumberRange.new(0.45,0.85)
			mist.Speed = NumberRange.new(0.6,1.8)
			mist.SpreadAngle = Vector2.new(30,30)
			mist.Rate = 0
			mist.Parent = model.Body
			model.Parent = workspace
			v = {model=model, driver=driver, parts=parts, ch=ch, glow=glow, mist=mist, kind=kind}
			visuals[player] = v
		end
		if phase ~= "Wanderer" and phase ~= v.phase and player == localPlayer then
			if v.sound then v.sound:Destroy() end
			local sound = breath:Clone()
			sound.Looped = false
			sound.Volume = 0.28
			sound.PlaybackSpeed = if phase == "Reverting" then 0.9 else 0.7
			sound.Parent = v.model.Body
			sound:Play()
			v.sound = sound
		end
		v.phase = phase
	end
	local function unbind(player)
		remove(player)
		if bindings[player] then bindings[player]:Disconnect(); bindings[player] = nil end
	end
	local function watch(player)
		local function attach(ch)
			unbind(player)
			bindings[player] = ch.AttributeChanged:Connect(function(attr)
				if attr == "MorphPhase" or attr == "WandererKind" then refresh(player, ch) end
			end)
			refresh(player, ch)
		end
		player.CharacterAdded:Connect(attach)
		player.CharacterRemoving:Connect(function() unbind(player) end)
		if player.Character then attach(player.Character) end
	end
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(unbind)
	for _, p in Players:GetPlayers() do watch(p) end
	task.spawn(function() pcall(function() ContentProvider:PreloadAsync({template,breath}) end) end)
	RunService:BindToRenderStep("WandererLensReset", Enum.RenderPriority.Camera.Value - 1, resetFov)
	RunService:BindToRenderStep("WandererAppearance", Enum.RenderPriority.Camera.Value + 8, function(dt)
		local cam = workspace.CurrentCamera
		if not cam then return end
		for player, v in visuals do
			local ch = v.ch
			local root, hum = ch:FindFirstChild("HumanoidRootPart"), ch:FindFirstChildOfClass("Humanoid")
			if not root or not hum or hum.Health <= 0 then remove(player); continue end
			local trans = v.phase ~= "Wanderer"
			local t = math.clamp((workspace:GetServerTimeNow() - (ch:GetAttribute("MorphStarted") or 0)) / math.max(ch:GetAttribute("MorphDuration") or 1, 0.1), 0, 1)
			local progress = if not trans then 1 elseif v.phase == "Reverting" then 1-t else t
			local visible = smooth((progress-0.22)/0.5)
			local tension = if trans then math.sin(math.pi*progress)^2 else 0
			local base = hum.HipHeight + root.Size.Y/2
			local leg = ch:FindFirstChild("Left Leg")
			if hum.RigType == Enum.HumanoidRigType.R6 and leg then base += leg.Size.Y end
			v.model.Body.CFrame = root.CFrame * CFrame.new(0,v.model.Body.Size.Y/2-base-0.45*tension,0)
			if v.driver then v.driver.update(dt, nil, 0.72 + 0.28*tension, tension) end
			local mine = player == localPlayer
			local first = mine and ch:FindFirstChild("Head") and (cam.CFrame.Position-ch.Head.Position).Magnitude < 1.8
			local hidden = ch:GetAttribute("Hidden")
			local opacity = if hidden or first then 0 else visible
			if v.opacity ~= opacity then
				for part, alpha in v.parts do part.Transparency = 1-opacity*(1-alpha) end
				if v.glow then v.glow.Enabled = opacity > 0.45 end
				v.opacity = opacity
			end
			local reduced = localPlayer:GetAttribute("ReducedEffects")
			v.mist.Rate = if reduced or hidden or first then 0 else 22*tension
			if mine and trans then
				-- Suppress movement intent only; airborne players still land naturally.
				localPlayer:Move(Vector3.zero, false)
				hum.Jump = false
				if not reduced then
					if not cameraEffect then
						cameraEffect = Instance.new("ColorCorrectionEffect")
						cameraEffect.Name = "WandererTransition"
						cameraEffect.Parent = Lighting
					end
					cameraEffect.Saturation = -0.48*tension
					cameraEffect.Brightness = -0.08*tension
					fovOffset = -3.5*tension
					cam.FieldOfView += fovOffset
					lastFov, effectCamera = cam.FieldOfView, cam
				elseif cameraEffect then resetCamera() end
			elseif mine and cameraEffect then resetCamera() end
		end
	end)
end