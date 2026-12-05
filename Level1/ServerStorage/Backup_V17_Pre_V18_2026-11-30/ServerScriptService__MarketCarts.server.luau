-- Carts (server), Level 1: the shopping carts in MarketExtras.Carts can be pushed.
--
-- Press a cart's prompt to take hold of it: it sits in front of you and goes where you go. It bumps
-- into shelves and walls but never into people (its own collision group), so it can't fling anyone.
-- Press again to let go - it's set down upright where you leave it. One cart each, one person per
-- cart (the server decides, so two people can't grab the same one). You let go automatically if you
-- die, leave, or the cutscene / chase starts. A cart that's been pushed gets the attribute Moved, and
-- MarketClient stops playing its tricks with it (turning to face the vending machine and so on).

local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local story = ReplicatedStorage:WaitForChild("Story")
local extras = workspace:WaitForChild("MarketExtras")
local folder = extras:WaitForChild("Carts")

local CART_GROUP, PEOPLE_GROUP = "MarketCarts", "MarketPeople"
for _, group in { CART_GROUP, PEOPLE_GROUP } do
	pcall(function()
		PhysicsService:RegisterCollisionGroup(group)
	end)
end
PhysicsService:CollisionGroupSetCollidable(CART_GROUP, PEOPLE_GROUP, false)

local HOLD_DISTANCE = 3.4 -- studs in front of you
local BASE_HEIGHT = 1.6 -- a cart's Base sits this far above the floor
local NO_CARTS = { Cutscene = true, Chase = true }

local holding = {} -- [Player] = cart
local holder = {} -- [cart] = Player
local home = {} -- [cart] = where it started (if one ever falls out of the world)

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
local boxParams = OverlapParams.new()
boxParams.FilterType = Enum.RaycastFilterType.Exclude

local function partsOf(cart)
	local list = {}
	for _, d in cart:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(list, d)
		end
	end
	return list
end

local function people()
	local list = {}
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(list, p.Character)
		end
	end
	return list
end

local function floorBelow(pos, ignore)
	rayParams.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(pos + Vector3.new(0, 1.5, 0), Vector3.new(0, -12, 0), rayParams)
	return hit and hit.Position.Y
end

-- people (and the NPCs) never collide with carts
local function intoPeopleGroup(model)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CollisionGroup = PEOPLE_GROUP
		end
	end
	model.DescendantAdded:Connect(function(d)
		if d:IsA("BasePart") then
			d.CollisionGroup = PEOPLE_GROUP
		end
	end)
end
do
	local refs = story:WaitForChild("Refs", 15)
	if refs then
		for _, ref in refs:GetChildren() do
			if ref:IsA("ObjectValue") and ref.Value then
				intoPeopleGroup(ref.Value)
			end
		end
	end
end

local function setPrompt(cart, player)
	local prompt = cart:FindFirstChild("PushPrompt", true)
	if prompt then
		prompt.ActionText = if player then "Let go" else "Push"
		prompt.ObjectText = if player then player.DisplayName .. "'s cart" else "Shopping cart"
	end
end

local function release(player, resetHome)
	local cart = holding[player]
	if not cart then
		return
	end
	holding[player] = nil
	holder[cart] = nil
	local base = cart.PrimaryPart
	local weld = base and base:FindFirstChild("HoldWeld")
	if weld then
		weld:Destroy()
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid:GetAttribute("CartJumpHeight") then
		humanoid.JumpHeight = humanoid:GetAttribute("CartJumpHeight")
		humanoid:SetAttribute("CartJumpHeight", nil)
	end
	-- set it down upright, wheels on the floor, facing the way it was going
	local cf = cart:GetPivot()
	local look = cf.LookVector * Vector3.new(1, 0, 1)
	look = if look.Magnitude > 0.1 then look.Unit else Vector3.new(0, 0, -1)
	local ignore = people()
	table.insert(ignore, cart)
	local floorY = floorBelow(cf.Position, ignore)
	for _, p in partsOf(cart) do
		p.Anchored = true
		p.Massless = false
		p.CanCollide = true
		p.CollisionGroup = "Default"
		p.AssemblyLinearVelocity = Vector3.zero
	end
	if resetHome or not floorY then
		cart:PivotTo(home[cart])
	else
		local pos = Vector3.new(cf.Position.X, floorY + BASE_HEIGHT, cf.Position.Z)
		cart:PivotTo(CFrame.lookAt(pos, pos + look))
	end
	cart:SetAttribute("HeldBy", nil)
	setPrompt(cart, nil)
end

local function grab(player, cart)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local base = cart.PrimaryPart
	if not humanoid or not root or not base or humanoid.Health <= 0 or NO_CARTS[story:GetAttribute("Phase") or ""] then
		return
	end
	if (base.Position - root.Position).Magnitude > 12 then
		return
	end
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	look = if look.Magnitude > 0.1 then look.Unit else Vector3.new(0, 0, -1)
	local at = root.Position + look * HOLD_DISTANCE
	local ignore = people()
	table.insert(ignore, cart)
	local floorY = floorBelow(at, ignore) or (root.Position.Y - 3)
	-- carried a hair above the floor, so its wheels never drag on it
	local y = floorY + BASE_HEIGHT + 0.2
	local target = CFrame.lookAt(Vector3.new(at.X, y, at.Z), Vector3.new(at.X, y, at.Z) + look)
	-- only if there's room for it in front of you (otherwise it would be shoved out of a shelf)
	boxParams.FilterDescendantsInstances = ignore
	if #workspace:GetPartBoundsInBox(target * CFrame.new(0, 1, 0), Vector3.new(2.6, 2.6, 4), boxParams) > 0 then
		return
	end
	holding[player] = cart
	holder[cart] = player
	for _, p in partsOf(cart) do
		p.CollisionGroup = CART_GROUP
		p.Massless = true
		p.CanCollide = p.Name ~= "Wheel" and p.Name ~= "Leg" -- the basket bumps into things; the wheels don't catch
	end
	cart:PivotTo(target)
	for _, p in partsOf(cart) do
		p.Anchored = false
	end
	local weld = Instance.new("WeldConstraint")
	weld.Name = "HoldWeld"
	weld.Part0 = root
	weld.Part1 = base
	weld.Parent = base
	if not humanoid:GetAttribute("CartJumpHeight") then
		humanoid:SetAttribute("CartJumpHeight", humanoid.JumpHeight)
	end
	humanoid.JumpHeight = 0 -- no hopping with a cart
	cart:SetAttribute("HeldBy", player.UserId)
	cart:SetAttribute("Moved", true)
	setPrompt(cart, player)
end

local function toggle(player, cart)
	if holder[cart] == player then
		release(player)
	elseif not holder[cart] then
		release(player) -- (one cart at a time)
		grab(player, cart)
	end
end

local function prepare(cart)
	local base = cart:IsA("Model") and cart.PrimaryPart
	if not base or home[cart] then
		return
	end
	home[cart] = cart:GetPivot()
	for _, p in partsOf(cart) do
		if p ~= base then
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = base
			weld.Part1 = p
			weld.Parent = p
		end
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "PushPrompt"
	prompt.ActionText = "Push"
	prompt.ObjectText = "Shopping cart"
	prompt.MaxActivationDistance = 7
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0
	prompt:SetAttribute("MarketAction", "Cart")
	prompt.Parent = cart:FindFirstChild("Handle") or base
	prompt.Triggered:Connect(function(player)
		toggle(player, cart)
	end)
end
for _, cart in folder:GetChildren() do
	prepare(cart)
end
folder.ChildAdded:Connect(prepare)

local function watch(player)
	player.CharacterAdded:Connect(function(character)
		intoPeopleGroup(character)
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid then
			humanoid.Died:Connect(function()
				release(player)
			end)
		end
	end)
	player.CharacterRemoving:Connect(function()
		release(player)
	end)
	if player.Character then
		intoPeopleGroup(player.Character)
	end
end
Players.PlayerAdded:Connect(watch)
for _, player in Players:GetPlayers() do
	watch(player)
end
Players.PlayerRemoving:Connect(function(player)
	release(player)
end)

story:GetAttributeChangedSignal("Phase"):Connect(function()
	if NO_CARTS[story:GetAttribute("Phase") or ""] then
		for player in holding do
			release(player)
		end
	end
end)

-- safety net: a cart that got separated from its pusher, or fell out of the world
task.spawn(function()
	while true do
		task.wait(1)
		for player, cart in holding do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local base = cart.PrimaryPart
			if not root or not base or (base.Position - root.Position).Magnitude > 10 then
				release(player, base == nil or base.Position.Y < -50)
			end
		end
		for cart, start in home do
			if not holder[cart] and cart.Parent and cart.PrimaryPart and cart.PrimaryPart.Position.Y < -50 then
				cart:PivotTo(start)
			end
		end
	end
end)
