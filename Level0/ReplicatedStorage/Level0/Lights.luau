-- Client-side control of Level 0's ceiling lights.
--
-- Several things dim the same lights at once: the Scrap Monster flickers the ones around it,
-- blackouts kill all of them, and hallucinations snuff out the one right above you. They all go
-- through here and the darkest request wins, so nothing turns a light back on that something else
-- still wants off. Only lights under workspace.Map are touched (the exit sign stays lit).

local Lights = {}
Lights.CELL = 40
Lights.grid = {} -- "cx,cz" -> { entry }
Lights.entries = {}
Lights.ready = false
Lights.power = 1 -- 0..1, driven by blackouts

local DIM_COLOR = Color3.new(0.1, 0.1, 0.08)
local floor, min = math.floor, math.min

function Lights.key(x, z)
	return floor(x / Lights.CELL) .. "," .. floor(z / Lights.CELL)
end

local function apply(entry)
	local level = min(entry.flicker, entry.override, entry.shadow, Lights.power)
	local q = floor(level * 16 + 0.5) / 16 -- only touch properties when the look really changes
	if q == entry.applied then
		return
	end
	entry.applied = q
	if entry.light then
		entry.light.Brightness = entry.brightness * q
		entry.light.Enabled = entry.enabled and q > 0.01
	else
		local on = q > 0.5
		entry.part.Material = if on then entry.material else Enum.Material.SmoothPlastic
		entry.part.Color = if on then entry.color else entry.color:Lerp(DIM_COLOR, 0.8)
	end
end

-- The monster's flicker (1 = lit, ~0.06 = flicked off).
function Lights.setFlicker(entry, level)
	entry.flicker = level
	apply(entry)
end

-- One-off effects such as hallucinations or the exit corridor's dying tube.
function Lights.setOverride(entry, level)
	entry.override = level
	apply(entry)
end

function Lights.setShadow(entry, amount)
	entry.shadow = amount
	apply(entry)
end

-- Power for the whole level (blackouts).
function Lights.setPower(level)
	if level == Lights.power then
		return
	end
	Lights.power = level
	for _, entry in Lights.entries do
		apply(entry)
	end
end

-- Every light within radius studs (flat distance) of a position.
function Lights.near(position, radius)
	local found = {}
	local cx, cz = floor(position.X / Lights.CELL), floor(position.Z / Lights.CELL)
	local span = math.ceil(radius / Lights.CELL)
	for dx = -span, span do
		for dz = -span, span do
			local list = Lights.grid[(cx + dx) .. "," .. (cz + dz)]
			if list then
				for _, entry in list do
					local d = Vector2.new(entry.position.X - position.X, entry.position.Z - position.Z).Magnitude
					if d <= radius then
						table.insert(found, entry)
					end
				end
			end
		end
	end
	return found
end

-- Index the map's lights. Client scripts can start before the whole map has arrived, so this
-- waits for the game to finish loading and also picks up anything that shows up later.
local indexed = {}

local function index(d)
	if indexed[d] then
		return
	end
	local entry
	if d:IsA("Light") then
		local part = d.Parent
		if part and part:IsA("BasePart") then
			entry = { light = d, position = part.Position, brightness = d.Brightness, enabled = d.Enabled }
		end
	elseif d:IsA("BasePart") and d.Material == Enum.Material.Neon then
		entry = { part = d, position = d.Position, color = d.Color, material = d.Material }
	end
	if not entry then
		return
	end
	indexed[d] = true
	entry.flicker = 1
	entry.override = 1
	entry.shadow = 1
	entry.applied = 1
	table.insert(Lights.entries, entry)
	local k = Lights.key(entry.position.X, entry.position.Z)
	local list = Lights.grid[k]
	if not list then
		list = {}
		Lights.grid[k] = list
	end
	table.insert(list, entry)
	if Lights.power < 1 then
		apply(entry)
	end
end

task.spawn(function()
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end
	-- wait for the server to finish re-lighting the level (Level0World), so brightness is final
	local waited = os.clock()
	while not script.Parent:GetAttribute("WorldReady") and os.clock() - waited < 15 do
		task.wait(0.25)
	end
	local map = workspace:WaitForChild("Map", 30)
	if not map then
		Lights.ready = true
		return
	end
	map.DescendantAdded:Connect(index)
	local count = 0
	for _, d in map:GetDescendants() do
		index(d)
		count += 1
		if count % 2500 == 0 then
			task.wait()
		end
	end
	Lights.ready = true
end)

return Lights
