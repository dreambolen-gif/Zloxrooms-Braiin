-- Dressing: makes the existing Level 0 geometry less uniform, the same way for every player in
-- a server (and differently in every server, from the world seed):
--   * wallpaper that drifts between faded, aged and sickly-green tints from area to area
--   * light fixtures with warmer/cooler/dimmer zones, dead tubes and faulty ones (clients make
--     the faulty ones stutter and buzz: attribute "Faulty")
--   * ceiling vents, missing / hanging / water-stained tiles
--   * damp patches and stains on the carpet, water streaks and peeling paper on the walls
--   * writing on the walls (tallies, warnings, arrows, handprints) and stencilled sector codes
--   * pillars in some of the bigger rooms

local Dressing = {}

local Kit = require(script.Parent.PropKit)
local Placement = require(script.Parent.Placement)
local Lore = require(game:GetService("ReplicatedStorage"):WaitForChild("Level0"):WaitForChild("Lore"))

local WALLPAPER = Kit.WALLPAPER
local A = Kit.A
local MARKER = Font.fromEnum(Enum.Font.PermanentMarker)
local SCRAWL = Font.fromEnum(Enum.Font.IndieFlower)
local STENCIL = Font.fromEnum(Enum.Font.Michroma)

local function lerp3(a, b, t)
	return a:Lerp(b, math.clamp(t, 0, 1))
end

----------------------------------------------------------------------
-- Wallpaper zones
----------------------------------------------------------------------

local TINTS = {
	{ t = -0.55, color = Color3.new(1, 0.985, 0.94), alpha = 0.3, wall = Color3.fromRGB(213, 199, 114) }, -- faded, sun-bleached
	{ t = -0.1, color = Color3.new(1, 0.941, 0.898), alpha = 0.15, wall = Color3.fromRGB(208, 190, 83) }, -- the original
	{ t = 0.22, color = Color3.new(0.92, 0.86, 0.74), alpha = 0.1, wall = Color3.fromRGB(188, 166, 70) }, -- aged, nicotine
	{ t = 0.55, color = Color3.new(0.88, 0.94, 0.74), alpha = 0.08, wall = Color3.fromRGB(190, 186, 86) }, -- sickly green
}

local function tintAt(t)
	if t <= TINTS[1].t then
		return TINTS[1]
	end
	for i = 1, #TINTS - 1 do
		local a, b = TINTS[i], TINTS[i + 1]
		if t <= b.t then
			local k = (t - a.t) / (b.t - a.t)
			return { color = a.color:Lerp(b.color, k), alpha = a.alpha + (b.alpha - a.alpha) * k, wall = a.wall:Lerp(b.wall, k) }
		end
	end
	return TINTS[#TINTS]
end

function Dressing.zone(position, seed)
	return math.noise(position.X / 240, position.Z / 240, seed) + 0.35 * math.noise(position.X / 70, position.Z / 70, seed + 3.7)
end

function Dressing.walls(ctx)
	local count = 0
	for _, d in workspace.Map:GetDescendants() do
		if d:IsA("BasePart") and d.Size.Y > 2 then
			local textures = {}
			for _, t in d:GetChildren() do
				if t:IsA("Texture") and t.Texture == WALLPAPER then
					table.insert(textures, t)
				end
			end
			if #textures > 0 or d.MaterialVariant == "L0Wallpaper" then
				local tint = tintAt(Dressing.zone(d.Position, ctx.noiseSeed) * 1.1)
				for _, t in textures do
					t.Color3 = tint.color
					t.Transparency = tint.alpha
				end
				d.Color = tint.wall
				count += 1
				if count % 300 == 0 then
					task.wait()
				end
			end
		end
	end
	return count
end

----------------------------------------------------------------------
-- Lights
----------------------------------------------------------------------

local WARM = Color3.fromRGB(254, 232, 182)
local COOL = Color3.fromRGB(229, 245, 251)
-- The map's fixtures are a saturated yellow that turns the yellow walls olive. They now shine a
-- cleaner fluorescent white, so the wallpaper supplies the yellow. Specially coloured lights stay.
local FIXTURE_YELLOW = Color3.fromRGB(255, 251, 132)
local FLUORESCENT = Color3.fromRGB(252, 245, 212)
local FLUORESCENT_MIX = 0.84

local function isFixtureYellow(c)
	return math.abs(c.R - FIXTURE_YELLOW.R) < 0.03 and math.abs(c.G - FIXTURE_YELLOW.G) < 0.03 and math.abs(c.B - FIXTURE_YELLOW.B) < 0.03
end

function Dressing.lights(ctx)
	local rng = ctx.rng
	local tubes, lights, fixtures = {}, {}, {}
	for _, d in workspace.Map:GetDescendants() do
		if d:IsA("BasePart") and d.Material == Enum.Material.Neon and d.Position.Y > 20 then
			table.insert(tubes, d)
		elseif d:IsA("PointLight") and d.Parent:IsA("BasePart") then
			table.insert(lights, d)
			if isFixtureYellow(d.Color) then
				table.insert(fixtures, d)
			end
		end
	end
	-- lights near each tube (a coarse grid)
	local grid = {}
	local function key(x, z)
		return math.floor(x / 20) .. "," .. math.floor(z / 20)
	end
	for _, l in lights do
		local p = l.Parent.Position
		local k = key(p.X, p.Z)
		grid[k] = grid[k] or {}
		table.insert(grid[k], l)
	end
	local function lightsNear(p, r)
		local found = {}
		local cx, cz = math.floor(p.X / 20), math.floor(p.Z / 20)
		for dx = -1, 1 do
			for dz = -1, 1 do
				for _, l in grid[(cx + dx) .. "," .. (cz + dz)] or {} do
					local q = l.Parent.Position
					if Vector2.new(q.X - p.X, q.Z - p.Z).Magnitude < r then
						table.insert(found, l)
					end
				end
			end
		end
		return found
	end
	local dead, faulty = 0, 0
	local keepBright = function(p)
		-- the exit corridor runs its own dying tube; spawns stay well lit
		return (p.X > 150 and p.X < 240 and p.Z > 280 and p.Z < 315) or not Placement.isClear(p, 0)
	end
	for i, tube in tubes do
		local p = tube.Position
		local z = Dressing.zone(p, ctx.noiseSeed + 11)
		local near = lightsNear(p, 8)
		if not keepBright(p) then
			local roll = rng:NextNumber()
			if roll < 0.055 then
				-- a dead tube: a pool of shadow
				dead += 1
				tube.Material = Enum.Material.SmoothPlastic
				tube.Color = Color3.fromRGB(120, 118, 110)
				for _, l in near do
					l.Enabled = false
				end
			elseif roll < 0.1 then
				faulty += 1
				tube:SetAttribute("Faulty", rng:NextInteger(1, 3)) -- 1 stutters, 2 slow pulse, 3 mostly dead
				for _, l in near do
					l.Parent:SetAttribute("Faulty", tube:GetAttribute("Faulty"))
				end
			end
		end
		-- colour temperature and brightness drift from area to area
		local warm = math.clamp(z * 1.4, -1, 1)
		local dim = math.clamp(0.95 + 0.25 * math.noise(p.X / 160, p.Z / 160, ctx.noiseSeed + 21), 0.62, 1.08)
		for _, l in near do
			if l.Enabled then
				local base = l.Color
				l.Color = if warm > 0 then lerp3(base, WARM, warm * 0.55) else lerp3(base, COOL, -warm * 0.45)
				l.Brightness *= dim
			end
		end
		if tube.Material == Enum.Material.Neon then
			tube.Color = if warm > 0 then lerp3(tube.Color, Color3.fromRGB(254, 240, 210), warm * 0.4) else lerp3(tube.Color, Color3.fromRGB(220, 236, 255), -warm * 0.3)
		end
		if i % 200 == 0 then
			task.wait()
		end
	end
	-- after the zones, so each area keeps a trace of its warmer or cooler temperature
	for _, l in fixtures do
		l.Color = l.Color:Lerp(FLUORESCENT, FLUORESCENT_MIX)
	end
	return dead, faulty
end

----------------------------------------------------------------------
-- Ceiling, floor and walls
----------------------------------------------------------------------

function Dressing.ceiling(ctx)
	local rng, folder = ctx.rng, ctx.details
	local made = 0
	for _ = 1, 30 do
		local cf = Placement.ceilingSpot(2.2)
		if cf then
			Kit.vent(cf, folder)
			made += 1
		end
	end
	for _ = 1, 28 do
		local cf = Placement.ceilingSpot(2.4)
		if cf then
			Kit.missingTile(cf, folder, rng)
			made += 1
		end
	end
	for _ = 1, 10 do
		local cf = Placement.ceilingSpot(3)
		if cf then
			Kit.hangingTile(cf, folder, rng)
			made += 1
		end
	end
	for _ = 1, 45 do
		local cf = Placement.ceilingSpot(3)
		if cf then
			Kit.ceilingStain(cf, folder, rng)
			made += 1
		end
	end
	return made
end

function Dressing.floor(ctx)
	local rng, folder = ctx.rng, ctx.details
	local made = 0
	for i = 1, 160 do
		local x, z = Placement.randomXZ()
		local floor = Placement.floorAt(x, z)
		if floor then
			Kit.stain(CFrame.new(floor), folder, rng, rng:NextNumber() < 0.22)
			made += 1
		end
		if i % 20 == 0 then
			task.wait()
		end
	end
	-- something was dragged across the carpet
	for _ = 1, 6 do
		local cf = Placement.openSpot(3, 4)
		if cf then
			local m = Kit.model("DragMarks", folder)
			local length = rng:NextNumber(10, 22)
			for s = -1, 1, 2 do
				Kit.part(m, Vector3.new(0.5, 0.02, length), cf * CFrame.new(s * 0.7, 0.04, 0) * A(0, rng:NextNumber(-3, 3), 0), Kit.Colors.stain, Enum.Material.SmoothPlastic, { transparency = 0.6, shadow = false })
			end
			made += 1
		end
	end
	return made
end

local PHRASES = {
	"DON'T RUN", "IT HEARS YOU", "KEEP WALKING", "COUNT TO THREE", "WALK. DON'T RUN.", "IT GUESSES",
	"IS THIS REAL", "HELP", "WHERE IS EVERYONE", "THEY SMILE AT NIGHT", "NOT THIS WAY", "DON'T TRUST THEM",
	"THE LIGHTS LIE", "I WAS HERE", "DAY ???", "HIDE IN THE LOCKERS", "IT CAN'T OPEN DOORS (IT CAN)",
}

local function streak(ctx)
	local w = ctx.rng:NextNumber(1.4, 4)
	local h = ctx.rng:NextNumber(5, 13)
	local cf = Placement.wallPoint(w, h, 24 - h / 2, 24.5 - h / 2)
	if not cf then
		return false
	end
	local _, gui = Kit.decalCarrier(ctx.details, cf, Vector2.new(w, h))
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.BackgroundColor3 = Color3.fromRGB(96, 70, 34)
	f.Size = UDim2.fromScale(1, 1)
	f.Parent = gui
	local g = Instance.new("UIGradient")
	g.Rotation = 90
	g.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(0.35, 0.6),
		NumberSequenceKeypoint.new(1, 1),
	})
	g.Parent = f
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.45, 0)
	corner.Parent = f
	return true
end

local function peel(ctx)
	local cf = Placement.wallPoint(3, 3.5, 4, 16)
	if not cf then
		return false
	end
	local m = Kit.model("PeelingPaper", ctx.details)
	local _, gui = Kit.decalCarrier(m, cf, Vector2.new(2.6, 3.2))
	local hole = Instance.new("Frame")
	hole.BorderSizePixel = 0
	hole.BackgroundColor3 = Color3.fromRGB(120, 108, 82)
	hole.BackgroundTransparency = 0.1
	hole.Size = UDim2.fromScale(1, 1)
	hole.Parent = gui
	local flap = Kit.part(m, Vector3.new(2.6, 3.2, 0.04), cf * CFrame.new(0, 1.6, -0.02) * A(-ctx.rng:NextNumber(18, 38), 0, ctx.rng:NextNumber(-6, 6)) * CFrame.new(0, -1.6, -0.02), Kit.Colors.wall, Enum.Material.SmoothPlastic, { shadow = false })
	local t = Instance.new("Texture")
	t.Texture = WALLPAPER
	t.Face = Enum.NormalId.Front
	t.StudsPerTileU = 12.5
	t.StudsPerTileV = 12.5
	t.Color3 = Color3.new(0.95, 0.9, 0.8)
	t.Transparency = 0.12
	t.Parent = flap
	return true
end

local function writing(ctx)
	local rng = ctx.rng
	local kind = rng:NextNumber()
	if kind < 0.18 then
		-- tally marks
		local cf = Placement.wallPoint(5, 2, 3.5, 7)
		if not cf then
			return false
		end
		local _, gui = Kit.decalCarrier(ctx.details, cf, Vector2.new(5, 1.8))
		local groups = {}
		for _ = 1, rng:NextInteger(2, 7) do
			table.insert(groups, if rng:NextNumber() < 0.8 then "IIII" else "III")
		end
		Kit.text(gui, table.concat(groups, " "), MARKER, Color3.fromRGB(46, 40, 36), 0.15, rng:NextNumber(-3, 3))
	elseif kind < 0.3 then
		-- handprints
		local cf = Placement.wallPoint(2.4, 2.6, 3, 6.5)
		if not cf then
			return false
		end
		local _, gui = Kit.decalCarrier(ctx.details, cf, Vector2.new(2.2, 2.6))
		gui.PixelsPerStud = 50
		for i = 1, rng:NextInteger(1, 3) do
			local hand = Instance.new("Frame")
			hand.BackgroundTransparency = 1
			hand.Size = UDim2.fromScale(0.42, 0.42)
			hand.Position = UDim2.fromScale(rng:NextNumber(0, 0.55), rng:NextNumber(0, 0.5))
			hand.Rotation = rng:NextNumber(-25, 25)
			hand.Parent = gui
			local color = Color3.fromRGB(70, 48, 30)
			local palm = Instance.new("Frame")
			palm.BorderSizePixel = 0
			palm.BackgroundColor3 = color
			palm.BackgroundTransparency = 0.35
			palm.Position = UDim2.fromScale(0.2, 0.45)
			palm.Size = UDim2.fromScale(0.6, 0.5)
			palm.Parent = hand
			local c = Instance.new("UICorner")
			c.CornerRadius = UDim.new(0.4, 0)
			c.Parent = palm
			for f = 0, 3 do
				local finger = Instance.new("Frame")
				finger.BorderSizePixel = 0
				finger.BackgroundColor3 = color
				finger.BackgroundTransparency = 0.35
				finger.Position = UDim2.fromScale(0.2 + f * 0.155, 0.05 + math.abs(f - 1.5) * 0.06)
				finger.Size = UDim2.fromScale(0.12, 0.42)
				finger.Parent = hand
				local fc = Instance.new("UICorner")
				fc.CornerRadius = UDim.new(0.5, 0)
				fc.Parent = finger
			end
		end
	elseif kind < 0.42 then
		-- arrows
		local cf = Placement.wallPoint(4, 1.6, 4, 7)
		if not cf then
			return false
		end
		local _, gui = Kit.decalCarrier(ctx.details, cf, Vector2.new(4, 1.6))
		local options = { "-->", "<--", "<-- ?", "--> NO", "^^^" }
		Kit.text(gui, options[rng:NextInteger(1, #options)], MARKER, Color3.fromRGB(40, 36, 34), 0.1, rng:NextNumber(-4, 4))
	else
		local phrase = PHRASES[rng:NextInteger(1, #PHRASES)]
		local w = math.clamp(#phrase * 0.42, 3, 9)
		local cf = Placement.wallPoint(w, 1.8, 4, 9)
		if not cf then
			return false
		end
		local _, gui = Kit.decalCarrier(ctx.details, cf, Vector2.new(w, 1.8))
		local font = if rng:NextNumber() < 0.6 then MARKER else SCRAWL
		local color = if rng:NextNumber() < 0.75 then Color3.fromRGB(38, 34, 32) else Color3.fromRGB(110, 30, 22)
		Kit.text(gui, phrase, font, color, rng:NextNumber(0.05, 0.3), rng:NextNumber(-5, 5))
	end
	return true
end

-- Stencilled sector codes near the ceiling, so people can tell each other where they are
-- (and so terminal hints like "sector F-03" mean something).
local function stencils(ctx)
	local done = {}
	local made = 0
	for _ = 1, 700 do
		local cf = Placement.wallPoint(6, 2.4, 16, 19)
		if cf then
			local sector = Lore.sector(cf.Position)
			if not done[sector] then
				done[sector] = 0
			end
			if done[sector] < 2 then
				local near = false
				for _, other in ctx.stencilSpots do
					if (other - cf.Position).Magnitude < 60 then
						near = true
						break
					end
				end
				if not near then
					done[sector] += 1
					table.insert(ctx.stencilSpots, cf.Position)
					local _, gui = Kit.decalCarrier(ctx.details, cf, Vector2.new(6, 2.2))
					Kit.text(gui, sector, STENCIL, Color3.fromRGB(34, 30, 26), 0.3)
					made += 1
				end
			end
		end
		if made >= 120 then
			break
		end
	end
	return made
end

local function pillars(ctx)
	local made = 0
	for _ = 1, 16 do
		local cf = Placement.openSpot(15, 20, 30)
		if cf then
			local tint = tintAt(Dressing.zone(cf.Position, ctx.noiseSeed) * 1.1)
			local count = ctx.rng:NextInteger(1, 3)
			for i = 1, count do
				local spot = cf * CFrame.new((i - (count + 1) / 2) * 14, 0, 0)
				if Placement.boxClear(spot * CFrame.new(0, 10, 0), Vector3.new(8, 18, 8)) then
					Kit.pillar(spot, ctx.props, tint.color)
					made += 1
				end
			end
			Placement.reserve(cf.Position, 18)
		end
	end
	return made
end

-- The same subtle service mark greets each spawn, on the actual wall and carpet.
local function arrivalMarks(ctx)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = {workspace.Map}
	local marked = {}
	for _, spawn in workspace:GetChildren() do
		if not spawn:IsA("SpawnLocation") or not spawn.Enabled then continue end
		local origin = Vector3.new(spawn.Position.X, 5.4, spawn.Position.Z)
		local closest
		for i = 0, 11 do
			local angle = i * math.pi / 6
			local hit = workspace:Raycast(origin, Vector3.new(math.cos(angle),0,math.sin(angle))*100, params)
			if hit and math.abs(hit.Normal.Y)<.1 and (not closest or hit.Distance < closest.Distance) then closest=hit end
		end
		if not closest then continue end
		local at = closest.Position + closest.Normal*.05
		local duplicate = false
		for _, previous in marked do if (at-previous).Magnitude<15 then duplicate=true break end end
		if duplicate then continue end
		table.insert(marked,at)
		local landmark = Kit.model("ArrivalServiceMark",ctx.details)
		local cf = CFrame.lookAt(at,at+closest.Normal)
		local _, gui = Kit.decalCarrier(landmark, cf, Vector2.new(5.3,2.3))
		Kit.text(gui,"FACILITIES   /   INTAKE\nService notices are kept by the telephones.",STENCIL,Color3.fromRGB(77,68,45),.13)
		for _,x in {-3.4,3.4} do
			Kit.part(landmark,Vector3.new(.035,8,.025),cf*CFrame.new(x,0,0),Color3.fromRGB(108,96,60),Enum.Material.SmoothPlastic,{transparency=.55,shadow=false})
		end
		local carpet = Placement.floorAt(at.X+closest.Normal.X*4,at.Z+closest.Normal.Z*4)
		if carpet then Kit.stain(CFrame.new(carpet),landmark,Random.new(73),false) end
		local ceiling=workspace:Raycast(at+closest.Normal*3,Vector3.new(0,40,0),params)
		if ceiling and ceiling.Normal.Y<-.8 then Kit.ceilingStain(CFrame.new(ceiling.Position),landmark,Random.new(28)) end
	end
end

function Dressing.details(ctx)
	arrivalMarks(ctx)
	ctx.stencilSpots = {}
	local counts = { streaks = 0, peels = 0, writing = 0 }
	for i = 1, 60 do
		if streak(ctx) then
			counts.streaks += 1
		end
		if i % 10 == 0 then
			task.wait()
		end
	end
	for _ = 1, 24 do
		if peel(ctx) then
			counts.peels += 1
		end
	end
	task.wait()
	for i = 1, 34 do
		if writing(ctx) then
			counts.writing += 1
		end
		if i % 10 == 0 then
			task.wait()
		end
	end
	counts.stencils = stencils(ctx)
	counts.pillars = pillars(ctx)
	return counts
end

return Dressing
