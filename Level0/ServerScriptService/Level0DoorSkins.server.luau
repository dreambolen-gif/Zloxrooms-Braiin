-- Gives every room, secret and locked door the Blender door model. The original "Leaf" part keeps
-- its collision, prompts, signs and movement; the mesh just rides on it.
local ServerStorage = game:GetService("ServerStorage")
local template = ServerStorage:WaitForChild("Level0PropKit"):WaitForChild("L0Door")
local center = template:GetAttribute("Center")
local METAL = Color3.fromRGB(150, 158, 150)
local done = setmetatable({}, { __mode = "k" })

local function dress(leaf)
	if done[leaf] or not leaf:IsA("BasePart") or leaf.Name ~= "Leaf" then return end
	if leaf.Size.Y < 6 or leaf.Size.X < 3 or leaf.Size.Z > 0.6 then return end
	done[leaf] = true
	local owner = leaf.Parent
	local mesh = template:Clone()
	mesh.Name = "BlenderDoor"
	mesh.Size *= Vector3.new(leaf.Size.X / 4.08, leaf.Size.Y / 8.2, 0.8)
	if leaf.Material == Enum.Material.Metal then
		mesh.Color = Color3.fromRGB(205, 214, 208)
		mesh.Material = Enum.Material.Metal
	end
	local offset = CFrame.new(center * Vector3.new(leaf.Size.X / 4.08, 1, 0.8))
	local function align() mesh.CFrame = leaf.CFrame * offset end
	align()
	mesh.Parent = owner
	leaf.Transparency = 1
	leaf.CastShadow = false
	for _, p in owner:GetChildren() do
		if p:IsA("Part") and p ~= leaf and p.Shape == Enum.PartType.Ball and p.Size.X < 0.45 then p.Transparency = 1 end
	end
	local conn = leaf:GetPropertyChangedSignal("CFrame"):Connect(align)
	leaf.Destroying:Once(function()
		conn:Disconnect()
		mesh:Destroy()
	end)
	leaf.AncestryChanged:Connect(function(_, parent)
		if parent == nil then mesh.Parent = nil elseif mesh.Parent == nil and leaf.Parent then mesh.Parent = leaf.Parent; align() end
	end)
end

local world = workspace:WaitForChild("Level0World")
world.DescendantAdded:Connect(function(x) task.defer(dress, x) end)
for _, x in world:GetDescendants() do dress(x) end
