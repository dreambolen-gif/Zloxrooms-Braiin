-- Vignettes: small scenes that make you wonder what happened here. Most rooms stay empty on
-- purpose; these are spread thin. Each builder finds its own spot (Placement), builds props
-- (PropKit) and may register things other systems use:
--   ctx.terminals   { model, screen } for Interactables (abandoned computers)
--   ctx.spots       places a collectible would fit naturally { cf, tag }
--   ctx.lockers     { model, door, hide } hiding spots
--   ctx.phones      { model, base }
--   ctx.sectors     named places for terminal hints (camp, ...)

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = require(script.Parent.PropKit)
local Placement = require(script.Parent.Placement)
local Lore = require(ReplicatedStorage:WaitForChild("Level0"):WaitForChild("Lore"))
local monsterSounds = ReplicatedStorage:WaitForChild("ScrapMonster"):WaitForChild("Sounds")
local level0Sounds = ReplicatedStorage:WaitForChild("Level0"):WaitForChild("Sounds")

local A = Kit.A
local V = {}

local function sound(parent, id, volume, rolloff, looped, speed)
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume
	s.Looped = looped ~= false
	s.PlaybackSpeed = speed or 1
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = 4
	s.RollOffMaxDistance = rolloff or 40
	s.Parent = parent
	if s.Looped then
		s.Playing = true
	end
	return s
end
V.sound = sound

local function spot(ctx, cf, tag)
	table.insert(ctx.spots, { cf = cf, tag = tag })
end

-- An abandoned desk with a terminal (or not), a chair, papers, maybe a cabinet.
function V.office(ctx, withTerminal)
	local rng = ctx.rng
	local base = Placement.wallSpot({ width = 10, depth = 4.5, height = 7, front = 9, clear = 12 })
	if not base then
		return false
	end
	local model = Kit.model("Office", ctx.props)
	-- back of the desk against the wall, drawers and screen facing the room
	local desk, top = Kit.desk(base * CFrame.new(0, 0, 0.4), model)
	if withTerminal then
		local terminal, screen = Kit.terminal(top * CFrame.new(1.2, 0, -0.2) * A(0, rng:NextNumber(-8, 8), 0), model)
		table.insert(ctx.terminals, { model = terminal, screen = screen })
	end
	Kit.papers(top * CFrame.new(-1.8, 0, 0), model, rng:NextInteger(1, 3), 0.6, rng)
	local tipped = rng:NextNumber() < 0.35
	Kit.chair(base * CFrame.new(rng:NextNumber(-1, 1), 0, if tipped then -4.5 else -2.4) * A(0, rng:NextNumber(-40, 40) + (if tipped then 0 else 180), 0), model, tipped)
	if rng:NextNumber() < 0.6 then
		local side = if rng:NextNumber() < 0.5 then -1 else 1
		local cab = base * CFrame.new(side * 4.8, 0, 0.8)
		if Placement.boxClear(cab * CFrame.new(0, 3, 0), Vector3.new(2, 4.6, 2.4)) then
			Kit.filingCabinet(cab, model, rng:NextNumber() < 0.5)
		end
	end
	Kit.papers(base * CFrame.new(0, 0, -3), model, rng:NextInteger(2, 6), 3, rng)
	if not withTerminal then
		spot(ctx, top * CFrame.new(-1.6, 0, -0.3), "desk") -- (not next to a terminal: their prompts would compete)
	end
	Placement.reserve(base.Position, 14)
	return true
end

-- A row of chairs facing the wall, as if waiting for something.
function V.chairsFacingWall(ctx)
	local rng = ctx.rng
	local count = rng:NextInteger(3, 5)
	local base = Placement.wallSpot({ width = count * 2.6, depth = 2.4, height = 4, front = 10, clear = 12 })
	if not base then
		return false
	end
	local model = Kit.model("ChairsFacingWall", ctx.props)
	for i = 1, count do
		local x = (i - (count + 1) / 2) * 2.6
		-- seat toward the wall, backs to the room
		Kit.plainChair(base * CFrame.new(x, 0, -0.2) * A(0, 180 + rng:NextNumber(-4, 4), 0), model, true)
	end
	Placement.reserve(base.Position, 14)
	return true
end

-- Chairs stacked to the ceiling.
function V.chairTower(ctx)
	local rng = ctx.rng
	local cf = Placement.openSpot(3.5, 22)
	if not cf then
		return false
	end
	local model = Kit.model("ChairTower", ctx.props)
	local y = 0
	local i = 0
	while y < 21 do
		local flip = i % 2 == 1
		local c = cf * CFrame.new(rng:NextNumber(-0.3, 0.3), y + (if flip then 3.6 else 0), rng:NextNumber(-0.3, 0.3)) * A(if flip then 180 else 0, rng:NextNumber(-25, 25), 0)
		Kit.plainChair(c, model, i == 0)
		y += 3.1
		i += 1
	end
	Placement.reserve(cf.Position, 10)
	return true
end

-- Somebody lived here for a while.
function V.camp(ctx)
	local rng = ctx.rng
	local base = Placement.wallSpot({ width = 9, depth = 8, height = 4, front = 8, clear = 16 })
	if not base then
		return false
	end
	local model = Kit.model("Camp", ctx.props)
	Kit.mattress(base * CFrame.new(-2, 0, 0.2) * A(0, 90 + rng:NextNumber(-8, 8), 0), model, rng)
	Kit.lantern(base * CFrame.new(1.8, 0, 1.6), model)
	Kit.backpack(base * CFrame.new(3.4, 0, 1.4) * A(0, rng:NextNumber(150, 210), 0), model)
	for _ = 1, rng:NextInteger(2, 4) do
		Kit.bottle(base * CFrame.new(rng:NextNumber(0, 4), 0, rng:NextNumber(-2.5, 0)) * A(if rng:NextNumber() < 0.5 then 0 else 90, rng:NextNumber(0, 360), 0) * CFrame.new(0, if rng:NextNumber() < 0.5 then 0 else 0.3, 0), model)
	end
	-- the tally on the wall above it
	local wallCf = base * CFrame.new(0, 5.5, 3.95)
	local _, gui = Kit.decalCarrier(model, wallCf, Vector2.new(6, 1.8))
	local groups = {}
	for _ = 1, rng:NextInteger(5, 9) do
		table.insert(groups, "IIII")
	end
	Kit.text(gui, table.concat(groups, " "), Font.fromEnum(Enum.Font.PermanentMarker), Color3.fromRGB(40, 36, 34), 0.1)
	spot(ctx, base * CFrame.new(-1.5, 0.9, -1), "camp")
	ctx.sectors.CAMPSECTOR = Lore.sector(base.Position)
	Placement.reserve(base.Position, 18)
	return true
end

function V.cone(ctx)
	local cf = Placement.openSpot(2, 4)
	if not cf then
		return false
	end
	Kit.cone(cf, ctx.props)
	Placement.reserve(cf.Position, 25)
	return true
end

function V.wetFloor(ctx)
	local cf = Placement.openSpot(3, 4)
	if not cf then
		return false
	end
	Kit.wetFloorSign(cf, ctx.props)
	Kit.stain(cf * CFrame.new(2.5, 0, 1), ctx.details, ctx.rng, true)
	Placement.reserve(cf.Position, 25)
	return true
end

function V.cabinets(ctx)
	local rng = ctx.rng
	local base = Placement.wallSpot({ width = 7, depth = 3, height = 6, front = 9, clear = 10 })
	if not base then
		return false
	end
	local model = Kit.model("Cabinets", ctx.props)
	local n = rng:NextInteger(2, 3)
	for i = 1, n do
		Kit.filingCabinet(base * CFrame.new((i - (n + 1) / 2) * 2.1, 0, 0.3), model, rng:NextNumber() < 0.4)
	end
	Kit.papers(base * CFrame.new(0, 0, -2.5), model, rng:NextInteger(4, 9), 2.5, rng)
	spot(ctx, base * CFrame.new(rng:NextNumber(-2, 2), 0, -2.4), "floor")
	Placement.reserve(base.Position, 12)
	return true
end

-- A teddy bear sitting with its face to the wall.
function V.teddy(ctx)
	local base = Placement.wallSpot({ width = 2, depth = 1.6, height = 2, front = 6, clear = 10 })
	if not base then
		return false
	end
	Kit.teddy(base * CFrame.new(0, 0, 0.1) * A(0, 180, 0), ctx.props)
	Placement.reserve(base.Position, 20)
	return true
end

-- A television hissing static at an empty chair.
function V.tv(ctx)
	local rng = ctx.rng
	local base = Placement.wallSpot({ width = 4, depth = 2.6, height = 5, front = 12, clear = 14 })
	if not base then
		return false
	end
	local model = Kit.model("TV", ctx.props)
	Kit.tv(base * CFrame.new(0, 0, 0.2), model, monsterSounds:FindFirstChild("Static"))
	Kit.chair(base * CFrame.new(rng:NextNumber(-1, 1), 0, -7) * A(0, 180 + rng:NextNumber(-10, 10), 0), model, false)
	spot(ctx, base * CFrame.new(0.8, 0, -6.2), "floor")
	Placement.reserve(base.Position, 16)
	return true
end

-- Barricade: someone pushed furniture against a wall and something scratched at it.
function V.barricade(ctx)
	local rng = ctx.rng
	local base = Placement.wallSpot({ width = 9, depth = 4, height = 7, front = 9, clear = 12 })
	if not base then
		return false
	end
	local model = Kit.model("Barricade", ctx.props)
	Kit.desk(base * CFrame.new(0, 0, 0.3) * A(0, 180 + rng:NextNumber(-6, 6), 0), model)
	Kit.box(base * CFrame.new(-3.2, 0, 0.6) * A(0, rng:NextNumber(0, 40), 0), model, Vector3.new(2.2, 2, 2.2), true)
	Kit.box(base * CFrame.new(-3.0, 2, 0.6) * A(0, rng:NextNumber(0, 40), 0), model, Vector3.new(1.6, 1.4, 1.6), false)
	Kit.chair(base * CFrame.new(3.6, 3.05, 0.2) * A(0, rng:NextNumber(0, 360), 0), model, false)
	local _, gui = Kit.decalCarrier(model, base * CFrame.new(0, 8, 2.05), Vector2.new(6, 2))
	Kit.text(gui, if rng:NextNumber() < 0.5 then "LET ME OUT" else "IT'S STILL IN HERE", Font.fromEnum(Enum.Font.Creepster), Color3.fromRGB(60, 30, 24), 0.25, rng:NextNumber(-6, 6))
	Placement.reserve(base.Position, 14)
	return true
end

-- A table set for four in an empty room.
function V.dinner(ctx)
	local rng = ctx.rng
	local cf = Placement.openSpot(6, 6)
	if not cf then
		return false
	end
	local model = Kit.model("Dinner", ctx.props)
	local tableModel, top = Kit.diningTable(cf, model, 6, 3.6, "Dinner table")
	for i, offset in { CFrame.new(-1.6, 0, -1), CFrame.new(1.6, 0, -1), CFrame.new(-1.6, 0, 1), CFrame.new(1.6, 0, 1) } do
		Kit.plate(top * offset, model)
		local side = if i <= 2 then -1 else 1
		Kit.tableSeat(tableModel, cf, Vector3.new(offset.X, 0, 0), Vector3.new(0, 0, side), if side < 0 then 180 else 0, model)
	end
	if rng:NextNumber() < 0.5 then
		Kit.tableSeat(tableModel, cf, Vector3.zero, Vector3.xAxis, 90, model)
	end
	spot(ctx, top * CFrame.new(0, 0, 0), "table")
	Placement.reserve(cf.Position, 16)
	return true
end

-- A ladder going up into a missing ceiling tile. Up there is only black.
function V.ladder(ctx)
	local cf = Placement.openSpot(2.5, 22)
	if not cf then
		return false
	end
	local model = Kit.model("LadderUp", ctx.props)
	local up = workspace:Raycast(cf.Position + Vector3.new(0, 2, 0), Vector3.new(0, 40, 0), Placement.archParams)
	local height = if up then up.Position.Y - cf.Position.Y else 25.8
	Kit.ladder(cf, model, height)
	Kit.missingTile(CFrame.new(cf.Position + Vector3.new(0, height, 0)) * (cf - cf.Position), model, ctx.rng)
	Placement.reserve(cf.Position, 18)
	return true
end

function V.lostItems(ctx)
	local rng = ctx.rng
	local cf = Placement.openSpot(3, 3)
	if not cf then
		return false
	end
	local model = Kit.model("LostItems", ctx.props)
	Kit.backpack(cf * A(80, rng:NextNumber(0, 360), 0) * CFrame.new(0, 0.45, 0), model)
	Kit.shoe(cf * CFrame.new(2.4, 0, 1.2) * A(0, rng:NextNumber(0, 360), 0), model)
	Kit.papers(cf, model, 3, 2, rng)
	spot(ctx, cf * CFrame.new(-1.6, 0, -0.8), "floor")
	Placement.reserve(cf.Position, 16)
	return true
end

function V.umbrella(ctx)
	local cf = Placement.openSpot(3, 5)
	if not cf then
		return false
	end
	Kit.umbrella(cf * A(0, 0, ctx.rng:NextNumber(-8, 8)), ctx.props)
	Placement.reserve(cf.Position, 20)
	return true
end

function V.boxes(ctx)
	local rng = ctx.rng
	local base = Placement.wallSpot({ width = 7, depth = 3.5, height = 6, front = 8, clear = 10 })
	if not base then
		return false
	end
	local model = Kit.model("Boxes", ctx.props)
	for i = 1, rng:NextInteger(3, 6) do
		local size = Vector3.new(rng:NextNumber(1.6, 2.6), rng:NextNumber(1.4, 2.2), rng:NextNumber(1.6, 2.4))
		local stackY = if i > 3 then 2 else 0
		Kit.box(base * CFrame.new(rng:NextNumber(-2.4, 2.4), stackY, rng:NextNumber(-0.4, 0.6)) * A(0, rng:NextNumber(-25, 25), 0), model, size, i <= 3)
	end
	Placement.reserve(base.Position, 12)
	return true
end

-- A camera on a tripod, still recording, pointed at a bare wall.
function V.tripod(ctx)
	local base = Placement.wallSpot({ width = 3, depth = 6, height = 6, front = 8, clear = 12 })
	if not base then
		return false
	end
	local model = Kit.model("TripodScene", ctx.props)
	Kit.tripod(base * CFrame.new(0, 0, -2) * A(0, 180, 0), model)
	local _, gui = Kit.decalCarrier(model, base * CFrame.new(0, 4.5, 3.05), Vector2.new(1.4, 1.4))
	Kit.text(gui, "X", Font.fromEnum(Enum.Font.PermanentMarker), Color3.fromRGB(150, 26, 20), 0.1)
	spot(ctx, base * CFrame.new(1.2, 0, -1), "floor")
	Placement.reserve(base.Position, 14)
	return true
end

-- A door leaning against the wall. It doesn't go anywhere. Probably.
function V.loneDoor(ctx)
	local base = Placement.wallSpot({ width = 5, depth = 1.6, height = 9, front = 8, clear = 10 })
	if not base then
		return false
	end
	Kit.door(base * CFrame.new(0, 0, 0.4) * A(-6, 0, 0), ctx.props, Color3.fromRGB(120, 96, 70))
	Placement.reserve(base.Position, 14)
	return true
end

function V.vending(ctx)
	local base = Placement.wallSpot({ width = 5, depth = 3.4, height = 8, front = 9, clear = 12 })
	if not base then
		return false
	end
	local _, panel = Kit.vending(base * CFrame.new(0, 0, 0.1), ctx.props)
	sound(panel, "rbxassetid://8865081402", 0.25, 30, true, 0.6)
	Placement.reserve(base.Position, 14)
	return true
end

function V.cooler(ctx)
	local base = Placement.wallSpot({ width = 2.4, depth = 2, height = 5, front = 7, clear = 10 })
	if not base then
		return false
	end
	local model = Kit.model("CoolerScene", ctx.props)
	Kit.cooler(base * CFrame.new(0, 0, 0.1), model)
	Kit.cylinder(model, 0.5, 0.35, base * CFrame.new(0.9, 0, -1.4) * A(90, 0, 0) * CFrame.new(0, 0.2, 0), Color3.fromRGB(236, 236, 230), Enum.Material.SmoothPlastic)
	Placement.reserve(base.Position, 12)
	return true
end

-- A bucket catching drips from a stained tile.
function V.bucket(ctx)
	local cf = Placement.openSpot(2, 22)
	if not cf then
		return false
	end
	local model = Kit.model("Drip", ctx.props)
	local bucket = Kit.bucket(cf, model)
	sound(bucket:FindFirstChildWhichIsA("BasePart"), "rbxassetid://9112903083", 0.35, 26, true, 0.9)
	local up = workspace:Raycast(cf.Position + Vector3.new(0, 2, 0), Vector3.new(0, 40, 0), Placement.archParams)
	if up then
		Kit.ceilingStain(CFrame.new(up.Position), model, ctx.rng)
	end
	Kit.stain(cf, ctx.details, ctx.rng, true)
	Placement.reserve(cf.Position, 18)
	return true
end

-- A light fixture lying on the carpet, still lit.
function V.fallenLight(ctx)
	local cf = Placement.openSpot(4, 3)
	if not cf then
		return false
	end
	local model = Kit.model("FallenLight", ctx.props)
	local tube = Kit.part(model, Vector3.new(6, 0.5, 2.4), cf * CFrame.new(0, 0.3, 0) * A(0, 0, 7), Color3.fromRGB(235, 232, 220), Enum.Material.Neon)
	Kit.part(model, Vector3.new(6.4, 0.25, 2.8), cf * CFrame.new(0, 0.62, 0) * A(0, 0, 7), Color3.fromRGB(200, 196, 182), Enum.Material.Metal)
	local light = Instance.new("PointLight")
	light.Range = 10
	light.Brightness = 0.8
	light.Color = Color3.fromRGB(255, 246, 220)
	light.Shadows = false
	light.Parent = tube
	tube:SetAttribute("Faulty", 1)
	sound(tube, "rbxassetid://8865081402", 0.35, 28, true, 1.15)
	Placement.reserve(cf.Position, 18)
	return true
end

-- A door two feet tall at the bottom of a wall. You only notice it if you look down.
function V.tinyDoor(ctx)
	local base = Placement.wallSpot({ width = 2, depth = 0.4, height = 3, front = 6, clear = 10 })
	if not base then
		return false
	end
	local model = Kit.model("TinyDoor", ctx.props)
	Kit.part(model, Vector3.new(1.4, 2.2, 0.12), base * CFrame.new(0, 1.1, 0.12), Color3.fromRGB(110, 84, 58), Enum.Material.Wood)
	Kit.part(model, Vector3.new(1.7, 0.15, 0.16), base * CFrame.new(0, 2.25, 0.12), Color3.fromRGB(80, 60, 40), Enum.Material.Wood)
	Kit.part(model, Vector3.new(0.12, 0.12, 0.12), base * CFrame.new(0.45, 1.1, 0.02), Color3.fromRGB(190, 170, 110), Enum.Material.Metal, { shape = Enum.PartType.Ball })
	Placement.reserve(base.Position, 20)
	return true
end

-- Lockers: real hiding spots.
function V.lockers(ctx)
	local rng = ctx.rng
	local n = rng:NextInteger(1, 3)
	local base = Placement.wallSpot({ width = n * 3 + 0.6, depth = 2.8, height = 8, front = 9, clear = 10 })
	if not base then
		return false
	end
	local model = Kit.model("Lockers", ctx.props)
	local records = {}
	for i = 1, n do
		local cf = base * CFrame.new((i - (n + 1) / 2) * 3, 0, 0)
		local locker, door, hide = Kit.locker(cf, model)
		local record = { model = locker, door = door, hide = hide, front = cf * CFrame.new(0, 3.2, -3.4) }
		table.insert(ctx.lockers, record)
		table.insert(records, record)
	end
	-- empty banks can turn up somewhere else after a blackout (Level0Shifts)
	table.insert(ctx.lockerBanks, { model = model, base = base, home = base, records = records })
	Placement.reserve(base.Position, 12)
	return true
end

-- An old monitor on a rolling cart. Nobody admits to moving them (Level0Shifts does).
function V.cart(ctx, index)
	local base = Placement.wallSpot({ width = 5, depth = 3, height = 7, front = 8, clear = 14 })
	if not base then
		return false
	end
	local frame = Color3.fromRGB(104, 104, 96)
	local model = Kit.model("CRTCart", ctx.interact)
	model.WorldPivot = base -- so it keeps facing out from whichever wall it's moved to
	for _, x in { -1.6, 1.6 } do
		for _, z in { -1.2, 1.2 } do
			Kit.part(model, Vector3.new(0.16, 2.9, 0.16), base * CFrame.new(x, 1.75, z), frame, Enum.Material.Metal, { collide = true })
			Kit.part(model, Vector3.new(0.34, 0.34, 0.34), base * CFrame.new(x, 0.17, z), Color3.fromRGB(30, 30, 28), Enum.Material.SmoothPlastic, { shape = Enum.PartType.Ball })
		end
	end
	Kit.part(model, Vector3.new(3.7, 0.14, 2.9), base * CFrame.new(0, 0.95, 0), frame, Enum.Material.Metal, { collide = true })
	Kit.part(model, Vector3.new(3.7, 0.14, 2.9), base * CFrame.new(0, 3.2, 0), frame, Enum.Material.Metal, { collide = true })
	Kit.box(base * CFrame.new(-0.6, 1.02, 0.2) * A(0, ctx.rng:NextNumber(-14, 14), 0), model, Vector3.new(1.6, 1.1, 1.6), false)
	local _, screen = Kit.terminal(base * CFrame.new(0, 3.27, 0.3), model)
	local log = Lore.CartLogs[(index - 1) % #Lore.CartLogs + 1]
	local label = screen:FindFirstChildWhichIsA("SurfaceGui") and screen:FindFirstChildWhichIsA("SurfaceGui"):FindFirstChild("Text")
	if label then
		label.Text = string.split(log, "\n")[1] .. "\n> _"
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Read"
	prompt.ObjectText = "Workstation cart"
	prompt.HoldDuration = 0.25
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = screen
	local remotes = ReplicatedStorage.Level0.Remotes
	local last = {}
	prompt.Triggered:Connect(function(player)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not root or not humanoid or humanoid.Health <= 0 or (root.Position - screen.Position).Magnitude > 12 then
			return
		end
		if os.clock() - (last[player] or 0) < 1 then
			return
		end
		last[player] = os.clock()
		remotes.Terminal:FireClient(player, { phone = log, header = "WORKSTATION CART" })
	end)
	table.insert(ctx.carts, { model = model, base = base })
	Placement.reserve(base.Position, 16)
	return true
end

-- A wall clock (time doesn't behave in here; clients move the hands).
local CLOCK_MODES = { "normal", "normal", "normal", "stopped", "stopped", "backward", "fast", "wrong", "jumpy" }
function V.clock(ctx)
	local cf = Placement.wallPoint(3, 3, 9, 12)
	if not cf then
		return false
	end
	for _, other in ctx.clockSpots do
		if (other - cf.Position).Magnitude < 70 then
			return false
		end
	end
	table.insert(ctx.clockSpots, cf.Position)
	Kit.clock(cf * CFrame.new(0, 0, -0.12), ctx.props, CLOCK_MODES[ctx.rng:NextInteger(1, #CLOCK_MODES)], ctx.rng:NextNumber(0, 43200))
	return true
end

-- A telephone on the floor. Now and then it rings (Interactables).
function V.phone(ctx)
	local base = Placement.wallSpot({ width = 3, depth = 2, height = 3, front = 7, clear = 14 })
	if not base then
		return false
	end
	local model, phoneBase = Kit.phone(base * CFrame.new(0, 0, 0.2) * A(0, ctx.rng:NextNumber(-30, 30), 0), ctx.props)
	table.insert(ctx.phones, { model = model, base = phoneBase, sector = Lore.sector(base.Position) })
	Placement.reserve(base.Position, 24)
	return true
end

-- Weighted pool of the "flavour" scenes (one of each is rarely enough, so a few repeat).
V.POOL = {
	{ fn = V.chairsFacingWall, weight = 1.2, max = 2 },
	{ fn = V.chairTower, weight = 0.8, max = 2 },
	{ fn = V.cone, weight = 1, max = 3 },
	{ fn = V.wetFloor, weight = 1, max = 3 },
	{ fn = V.cabinets, weight = 1.4, max = 4 },
	{ fn = V.teddy, weight = 0.7, max = 1 },
	{ fn = V.tv, weight = 0.9, max = 2 },
	{ fn = V.barricade, weight = 0.8, max = 2 },
	{ fn = V.dinner, weight = 0.6, max = 1 },
	{ fn = V.ladder, weight = 0.6, max = 1 },
	{ fn = V.lostItems, weight = 1, max = 3 },
	{ fn = V.umbrella, weight = 0.5, max = 1 },
	{ fn = V.boxes, weight = 1.2, max = 4 },
	{ fn = V.tripod, weight = 0.6, max = 1 },
	{ fn = V.loneDoor, weight = 0.6, max = 2 },
	{ fn = V.vending, weight = 0.7, max = 2 },
	{ fn = V.cooler, weight = 0.8, max = 2 },
	{ fn = V.bucket, weight = 0.9, max = 3 },
	{ fn = V.fallenLight, weight = 0.6, max = 2 },
	{ fn = V.tinyDoor, weight = 0.4, max = 1 },
}

-- Overhead directory sign near each enabled spawn: sector plus a broad wing hint only.
-- Never states the code, the exit, or an exact room.
local ARRIVAL_FLAVOUR = {
	"PLEASE KEEP TO THE MARKED ROUTE",
	"STAFF: SIGN OUT AT RECEPTION",
	"THIS DIRECTORY LAST UPDATED: UNKNOWN",
	"IF LOST, STAY WHERE YOU ARE",
	"VISITORS MUST BE ESCORTED",
}

function V.arrival(ctx)
	local params = Placement.archParams
	if not params then
		return 0
	end
	local made = 0
	for _, spawn in workspace:GetDescendants() do
		if spawn:IsA("SpawnLocation") and spawn.Enabled then
			local floorY = spawn.Position.Y - spawn.Size.Y / 2
			local signY = floorY + 9
			local origin = spawn.Position + Vector3.new(0, 4, 0)
			local best
			for i = 0, 7 do
				local a = i * math.pi / 4
				local dir = Vector3.new(math.cos(a), 0, math.sin(a))
				local hit = workspace:Raycast(origin, dir * 40, params)
				if hit and math.abs(hit.Normal.Y) < 0.05 and hit.Distance > 4 and (not best or hit.Distance < best.Distance) then
					-- the wall must be flat and unbroken across the sign (no door or opening), at every height
					local n = hit.Normal
					local along = n:Cross(Vector3.yAxis)
					local ok = true
					for _, h in { 0.5, 3.5, 7, 9.8, 10.8 } do
						for s = -3.4, 3.4, 1.7 do
							local from = Vector3.new(hit.Position.X, floorY + h, hit.Position.Z) + n * 1 + along * s
							local probe = workspace:Raycast(from, -n * 2, params)
							if not probe or math.abs(probe.Distance - 1) > 0.25 or probe.Normal:Dot(n) < 0.98 then
								ok = false
								break
							end
						end
						if not ok then
							break
						end
					end
					if ok then
						best = { Distance = hit.Distance, pos = Vector3.new(hit.Position.X, signY, hit.Position.Z) + n * 0.06, n = n }
					end
				end
			end
			if best then
				local plate = Instance.new("Part")
				plate.Name = "ArrivalSign"
				plate.Size = Vector3.new(6.4, 2.2, 0.1)
				plate.CFrame = CFrame.lookAt(best.pos, best.pos + best.n)
				plate.Anchored = true
				plate.CanCollide = false
				plate.CanQuery = false
				plate.CanTouch = false
				plate.CastShadow = false
				plate.Color = Color3.fromRGB(70, 74, 66)
				plate.Material = Enum.Material.SmoothPlastic
				local gui = Instance.new("SurfaceGui")
				gui.Face = Enum.NormalId.Front
				gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
				gui.PixelsPerStud = 40
				gui.MaxDistance = 70
				gui.Parent = plate
				local lines = { "YOU ARE HERE: SECTOR " .. Lore.sector(spawn.Position) }
				local wing = ctx.sectors and ctx.sectors.MSECTOR
				if type(wing) == "string" and #wing > 0 then
					table.insert(lines, "FACILITIES: WING " .. string.sub(wing, 1, 1))
				end
				table.insert(lines, ARRIVAL_FLAVOUR[ctx.rng:NextInteger(1, #ARRIVAL_FLAVOUR)])
				local label = Instance.new("TextLabel")
				label.BackgroundTransparency = 1
				label.Size = UDim2.fromScale(0.94, 0.88)
				label.Position = UDim2.fromScale(0.03, 0.06)
				label.TextScaled = true
				label.TextWrapped = true
				label.Font = Enum.Font.Code
				label.TextColor3 = Color3.fromRGB(214, 208, 176)
				label.Text = table.concat(lines, "\n")
				label.Parent = gui
				plate.Parent = ctx.props or workspace
				made += 1
			end
		end
	end
	return made
end

function V.run(ctx)
	local rng = ctx.rng
	V.arrival(ctx)
	local placed = { offices = 0, camps = 0, lockers = 0, clocks = 0, phones = 0, flavour = 0 }
	for i = 1, 7 do
		if V.office(ctx, i <= 6) then
			placed.offices += 1
		end
		task.wait()
	end
	if V.camp(ctx) then
		placed.camps += 1
	end
	if rng:NextNumber() < 0.5 and V.camp(ctx) then
		placed.camps += 1
	end
	for _ = 1, 6 do
		if V.lockers(ctx) then
			placed.lockers += 1
		end
	end
	task.wait()
	for _ = 1, 30 do
		if V.clock(ctx) then
			placed.clocks += 1
		end
		if placed.clocks >= 10 then
			break
		end
	end
	for _ = 1, 2 do
		if V.phone(ctx) then
			placed.phones += 1
		end
	end
	local firstLog = ctx.rng:NextInteger(1, 3)
	for i = 1, 2 do
		V.cart(ctx, firstLog + i)
	end
	task.wait()
	local used = {}
	local target = rng:NextInteger(20, 26)
	local tries = 0
	while placed.flavour < target and tries < 80 do
		tries += 1
		local total = 0
		for _, entry in V.POOL do
			if (used[entry] or 0) < entry.max then
				total += entry.weight
			end
		end
		if total <= 0 then
			break
		end
		local roll = rng:NextNumber(0, total)
		for _, entry in V.POOL do
			if (used[entry] or 0) < entry.max then
				roll -= entry.weight
				if roll <= 0 then
					if entry.fn(ctx) then
						used[entry] = (used[entry] or 0) + 1
						placed.flavour += 1
					end
					break
				end
			end
		end
		if tries % 5 == 0 then
			task.wait()
		end
	end
	return placed
end

return V
