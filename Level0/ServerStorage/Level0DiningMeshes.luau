local AssetService = game:GetService("AssetService")
local RunService = game:GetService("RunService")
local EncodingService = game:GetService("EncodingService")
local HttpService = game:GetService("HttpService")
local function build(section)
    local data = EncodingService:Base64Decode(buffer.fromstring(section[4]))
    local vertices, normals, uvs = {}, {}, {}
    local mesh = assert(AssetService:CreateEditableMesh(), "Furniture mesh allocation failed")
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
    part.Name, part.Material, part.Color = section[1], section[2], section[3]
    part.Anchored = true
    part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
    return {part = part, center = center}
end

local templates = {}
local function getTemplates(name)
 if not templates[name] then
  local list = {}
  for _, json in script[name]:GetChildren() do
   local data = HttpService:JSONDecode(json.Value)
   table.insert(list, build({data[1], Enum.Material[data[5]], Color3.fromRGB(data[2], data[3], data[4]), data[6]}))
  end
  assert(#list > 0, "Missing sections for "..name)
  templates[name] = list
 end
 return templates[name]
end
return function(name, parent, cf)
 local model = Instance.new("Model")
 model.Name = name.." Blender"
 for _, section in getTemplates(name) do
  local p = section.part:Clone()
  p.CFrame = cf * CFrame.new(section.center)
  p.Parent = model
 end
 model.Parent = parent
 return model
end