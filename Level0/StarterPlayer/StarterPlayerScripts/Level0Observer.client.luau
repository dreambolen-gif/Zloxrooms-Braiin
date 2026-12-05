-- The Observer (client): a figure standing far down a hall.
--
-- It is only ever drawn on this client, has no collision and can't be touched, and nothing on the
-- server knows about it, so it can't block a route or hurt anyone. It's not the monster and not a
-- mimic. It leaves if you walk toward it, if you lose sight of it, or after a few seconds.
-- Level0Atmosphere decides when it appears. Testing: set ForceEvent to "Observer".

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local level0 = ReplicatedStorage:WaitForChild("Level0")
local remote = level0:WaitForChild("Remotes"):WaitForChild("Observer")
local COLOR = Color3.fromRGB(30, 29, 26)
local LEAVE_DISTANCE = 32

local current = nil

local function rootPart()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if humanoid and root and humanoid.Health > 0 then root else nil
end

local function build(foot, facing)
	local base = CFrame.lookAt(foot + Vector3.new(0, 3, 0), Vector3.new(facing.X, foot.Y + 3, facing.Z))
	local model = Instance.new("Model")
	model.Name = "Observer"
	local parts, head = {}, nil
	local function piece(size, offset, round)
		local p = Instance.new("Part")
		p.Size = size
		p.CFrame = base * offset
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.CastShadow = false
		p.Material = Enum.Material.Fabric
		p.Color = COLOR
		if round then
			p.Shape = Enum.PartType.Ball
		end
		p.Parent = model
		table.insert(parts, p)
		return p
	end
	head = piece(Vector3.new(0.86, 1.03, 0.8), CFrame.new(0.05, 2.02, 0) * CFrame.Angles(0, 0, 0.06), true)
	piece(Vector3.new(1.57, 2.75, 0.77), CFrame.new(0, 0.31, 0))
	for _, side in { -1, 1 } do
		piece(Vector3.new(0.42, 2.2, 0.5), CFrame.new(side * 0.91, 0.08, 0) * CFrame.Angles(0, 0, side * 0.04))
		piece(Vector3.new(0.53, 2, 0.56), CFrame.new(side * 0.37, -1.93, 0))
	end
	model.Parent = workspace
	return model, parts, head
end

local function vanish(token, quick)
	if not token or token.gone then
		return
	end
	token.gone = true
	if current == token then
		current = nil
		if player:GetAttribute("LocalObserverOwner") == "Hall" then player:SetAttribute("LocalObserverOwner", nil) end
	end
	if not quick then
		for alpha = 0.2, 1, 0.2 do
			for _, p in token.parts do
				p.Transparency = alpha
			end
			task.wait(0.06)
		end
	end
	token.model:Destroy()
end

local function canSee(root, target)
	local camera = workspace.CurrentCamera
	local _, onScreen = camera:WorldToViewportPoint(target)
	if not onScreen then
		return false
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character }
	params.RespectCanCollide = true
	local from = camera.CFrame.Position
	return workspace:Raycast(from, target - from, params) == nil
end

local function threatened(root)
	for _, tag in { "ScrapMonster", "Mimic" } do
		for _, m in CollectionService:GetTagged(tag) do
			if m:IsA("Model") and (m:GetPivot().Position - root.Position).Magnitude < 60 then
				return true
			end
		end
	end
	return false
end

remote.OnClientEvent:Connect(function(action, spot, seconds, allowAnnex)
	if (level0:GetAttribute("LongBlackoutUntil") or 0) > workspace:GetServerTimeNow() then return end
	allowAnnex = allowAnnex == true -- only the quiet hall's far end asks to appear above Y=100
	if action ~= "appear" or typeof(spot) ~= "Vector3" or typeof(seconds) ~= "number" or current or player:GetAttribute("LocalObserverOwner") then
		return
	end
	local root = rootPart()
	local camera = workspace.CurrentCamera
	if not root or player.Character:GetAttribute("Hidden") or (root.Position.Y > 100 and not allowAnnex) then
		return
	end
	if camera:GetAttribute("EpisodeActive") or camera:GetAttribute("PhantomActive") or player:GetAttribute("ViewingSecurity") or player:GetAttribute("ReadingTerminal") then
		return -- one strange thing at a time
	end
	if (root.Position - spot).Magnitude < LEAVE_DISTANCE + 2 or threatened(root) then
		return
	end
	local model, parts, head = build(spot, root.Position)
	local token = { model = model, parts = parts }
	current = token
	player:SetAttribute("LocalObserverOwner", "Hall")
	player:SetAttribute("LastObserver", string.format("%.0f studs", (root.Position - spot).Magnitude))
	local started = os.clock()
	local target = spot + Vector3.new(0, 3.4, 0)
	local seen, lostAt, turned = false, nil, false
	task.spawn(function()
		while not token.gone do
			task.wait(0.15)
			if token.gone then
				return
			end
			local r = rootPart()
			local t = os.clock() - started
			if not r or (r.Position.Y > 100 and not allowAnnex) or t > seconds or (r.Position - spot).Magnitude < LEAVE_DISTANCE or workspace.CurrentCamera:GetAttribute("EpisodeActive") or threatened(r) then
				vanish(token)
				return
			end
			if canSee(r, target) then
				seen, lostAt = true, nil
			elseif seen then
				lostAt = lostAt or os.clock()
				if os.clock() - lostAt > 0.55 then
					vanish(token, true) -- you looked away; it wasn't there
					return
				end
			end
			-- the only thing it ever does: the head tilts, barely
			if not turned and t > seconds * 0.55 then
				turned = true
				head.CFrame *= CFrame.Angles(0, 0, -0.14)
			end
		end
	end)
end)

local function clear()
	if current then
		vanish(current, true)
	end
end
player.CharacterRemoving:Connect(clear)
level0:GetAttributeChangedSignal("LongBlackoutUntil"):Connect(clear)
level0:GetAttributeChangedSignal("RestartAt"):Connect(clear)
level0:GetAttributeChangedSignal("LevelStart"):Connect(clear)
level0:GetAttributeChangedSignal("ExitAt"):Connect(clear)
