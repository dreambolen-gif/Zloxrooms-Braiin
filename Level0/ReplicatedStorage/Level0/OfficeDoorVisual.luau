local AssetService = game:GetService("AssetService")
local RunService = game:GetService("RunService")
local EncodingService = game:GetService("EncodingService")
local style = {
    {"Edge banding", Enum.Material.Wood, Color3.fromRGB(85, 59, 40)},
    {"Veneer", Enum.Material.Wood, Color3.fromRGB(146, 115, 79)},
    {"Recesses", Enum.Material.SmoothPlastic, Color3.fromRGB(48, 43, 35)},
    {"Satin brass", Enum.Material.Metal, Color3.fromRGB(157, 133, 88)},
}
local templates
local function build(section)
    local data = EncodingService:Base64Decode(buffer.fromstring(script[section[1]].Value))
    local vertices, normals, uvs = {}, {}, {}
    local mesh = assert(AssetService:CreateEditableMesh(), "Door mesh budget exhausted")
    local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
    local offset = 4
    for i = 1, buffer.readu16(data, 0) do
        local v = Vector3.new(buffer.readi16(data, offset), buffer.readi16(data, offset + 2), buffer.readi16(data, offset + 4)) * .001
        local n = Vector3.new(buffer.readi8(data, offset + 6), buffer.readi8(data, offset + 7), buffer.readi8(data, offset + 8)).Unit
        vertices[i] = mesh:AddVertex(v)
        normals[i] = mesh:AddNormal(n)
        uvs[i] = mesh:AddUV(Vector2.new(v.X * .25 + .5, v.Y * .12 + .5))
        low, high = low:Min(v), high:Max(v)
        offset += 9
    end
    local center = (low + high) * .5
    for _, id in vertices do mesh:SetPosition(id, mesh:GetPosition(id) - center) end
    for _ = 1, buffer.readu16(data, 2) do
        local a = buffer.readu16(data, offset) + 1
        local b = buffer.readu16(data, offset + 2) + 1
        local c = buffer.readu16(data, offset + 4) + 1
        local face = mesh:AddTriangle(vertices[a], vertices[b], vertices[c])
        mesh:SetFaceNormals(face, {normals[a], normals[b], normals[c]})
        mesh:SetFaceUVs(face, {uvs[a], uvs[b], uvs[c]})
        offset += 6
    end
    local content = Content.fromObject(mesh)
    if RunService:IsServer() then
        local status, opaque = AssetService:CreateDataModelContentAsync(content)
        mesh:Destroy()
        assert(status == Enum.CreateContentResult.Success, tostring(status))
        content = opaque
    end
    local part = AssetService:CreateMeshPartAsync(content)
    part.Name, part.Material, part.Color = table.unpack(section)
    part.Anchored = true
    part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
    return {part = part, center = center}
end
local function native(slab)
    local items = {}
    local function detail(name, size, offset, material, color, angle)
        local part = Instance.new("Part")
        part.Name, part.Size, part.Material, part.Color = name, size, material, color
        part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
        part.Anchored = true
        part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
        table.insert(items, {part = part, offset = CFrame.new(offset) * (angle or CFrame.identity)})
    end
    local edge = Color3.fromRGB(85, 59, 40)
    local veneer = Color3.fromRGB(146, 115, 79):Lerp(slab.Color, .3)
    local brass = Color3.fromRGB(157, 133, 88)
    detail("Hardwood core", Vector3.new(4, 8.2, .30), Vector3.zero, Enum.Material.Wood, edge)
    for _, side in {-1, 1} do
        detail("Veneer face", Vector3.new(3.88, 8.075, .044), Vector3.new(0, 0, side * .161), Enum.Material.Wood, veneer)
        detail("Kick plate", Vector3.new(3.81, .90, .030), Vector3.new(0, -3.57, side * .194), Enum.Material.Metal, edge)
        detail("Lever backplate", Vector3.new(.326, 1.01, .067), Vector3.new(1.51, -.2, side * .211), Enum.Material.Metal, brass)
        detail("Lever hub", Vector3.new(.18, .18, .19), Vector3.new(1.51, -.155, side * .316), Enum.Material.Metal, brass)
        detail("Lever grip", Vector3.new(.73, .132, .14), Vector3.new(1.22, -.155, side * .385), Enum.Material.Metal, brass, CFrame.Angles(0, 0, math.rad(-4)))
        detail("Key cylinder", Vector3.new(.115, .114, .028), Vector3.new(1.51, -.49, side * .256), Enum.Material.Metal, edge)
        for _, y in {-.63, .23} do
            detail("Escutcheon screw", Vector3.new(.045, .045, .017), Vector3.new(1.51, y, side * .25), Enum.Material.Metal, edge)
        end
    end
    for _, y in {-2.87, 0, 2.87} do
        detail("Hinge knuckle", Vector3.new(.108, .43, .129), Vector3.new(-1.994, y, .06), Enum.Material.Metal, brass)
    end
    return items
end
local function getTemplates()
    local built = {}
    local ok = pcall(function()
        for _, section in style do table.insert(built, build(section)) end
    end)
    if ok then return built end
    for _, item in built do
        local editableMesh = item.part.MeshContent.Object
        item.part:Destroy()
        if editableMesh then editableMesh:Destroy() end
    end
    return false
end
return function(slab)
    if templates == nil then templates = getTemplates() end
    local owner = slab.Parent
    if not owner or owner:FindFirstChild("Veneered door") then return end
    local visual = Instance.new("Model")
    visual.Name = "Veneered door"
    visual:SetAttribute("BlenderMesh", templates ~= false)
    local parts = {}
    if templates then
        for i, info in templates do
            local part = info.part:Clone()
            if part.Name == "Veneer" then part.Color = part.Color:Lerp(slab.Color, .3) end
            parts[i] = {part = part, offset = CFrame.new(info.center)}
        end
    else
        parts = native(slab)
    end
    local function align()
        for _, entry in parts do entry.part.CFrame = slab.CFrame * entry.offset end
    end
    align()
    for _, entry in parts do entry.part.Parent = visual end
    visual.Parent = owner
    local hiddenProperty = if RunService:IsServer() then "Transparency" else "LocalTransparencyModifier"
    slab[hiddenProperty] = 1
    local oldKnob = owner:FindFirstChild("DoorKnob")
    if not oldKnob then
        for _, part in owner:GetChildren() do
            if part:IsA("Part") and part.Shape == Enum.PartType.Ball and part.Size.X < .35 then oldKnob = part break end
        end
    end
    if oldKnob then oldKnob[hiddenProperty] = 1 end
    local connection = slab:GetPropertyChangedSignal("CFrame"):Connect(align)
    slab.Destroying:Once(function()
        connection:Disconnect()
        visual:Destroy()
    end)
    return visual
end