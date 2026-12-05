-- Level 0 surfaces (visual only).
-- The world builders still create the original Texture objects for rooms made at runtime.
-- This swaps them for the Blender-made materials, so every wall, floor and ceiling matches.

local WALLPAPER = "rbxassetid://9457505111"
local CARPET = "rbxassetid://1192119235"
local CEILING = "rbxassetid://451274317"
local NEW_CEILING = "rbxassetid://70606478284930"
local CARPET_COLOR = Color3.fromRGB(186, 162, 66)
local OLD_WALL = Color3.fromRGB(162, 142, 78)
local WALL_COLOR = Color3.fromRGB(208, 190, 83)
local CEILING_TINT = Color3.new(0.96, 0.98, 0.945)
local DEFAULT_TINT = Color3.new(1, 0.94, 0.9)

local function times(a, b)
	return Color3.new(a.R * b.R, a.G * b.G, a.B * b.B)
end

local function isDefault(c)
	return math.abs(c.R - DEFAULT_TINT.R) + math.abs(c.G - DEFAULT_TINT.G) + math.abs(c.B - DEFAULT_TINT.B) < 0.12
end

local function convert(t)
	if not t:IsA("Texture") then
		return
	end
	local p = t.Parent
	if not (p and p:IsA("BasePart")) then
		return
	end
	if t.Texture == WALLPAPER then
		if p.MaterialVariant ~= "L0Wallpaper" then
			if not isDefault(t.Color3) then
				p.Color = times(p.Color, t.Color3)
			end
			if math.abs(p.Color.R - OLD_WALL.R) + math.abs(p.Color.G - OLD_WALL.G) + math.abs(p.Color.B - OLD_WALL.B) < 0.03 then
				p.Color = WALL_COLOR
			end
			p.Material = Enum.Material.Plastic
			p.MaterialVariant = "L0Wallpaper"
		end
		task.defer(t.Destroy, t)
	elseif t.Texture == CARPET then
		p.Material = Enum.Material.Plastic
		p.MaterialVariant = "L0Carpet"
		p.Color = CARPET_COLOR
		task.defer(t.Destroy, t)
	elseif t.Texture == CEILING then
		t.Texture = NEW_CEILING
		t.StudsPerTileU = 16.4
		t.StudsPerTileV = 16.4
		t.Color3 = CEILING_TINT
		t.Transparency = 0
	end
end

workspace.DescendantAdded:Connect(convert)
for i, d in workspace:GetDescendants() do
	convert(d)
	if i % 4000 == 0 then
		task.wait()
	end
end
