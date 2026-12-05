-- Studio Edit audit for pipe hangers crossing paired troffers.
-- FixtureClearance.run(builder, {seed = 1847, chunks = {{-4, -2}}})
-- builder is the loaded Free Run Builder module. An omitted chunk list uses
-- the same nine locations as the spatial audit. Mesh access must be available.
local AssetService = game:GetService("AssetService")

local FixtureClearance = {}
local defaultChunks = {
	{0, 0}, {-1, -1}, {-4, -2}, {0, 6}, {5, -5},
	{-1, 0}, {-2, 2}, {12, 8}, {7, 3},
}
local endpointTolerance = .00005

local function geometry(part, meshes)
	local id = part.MeshId
	if meshes[id] then return meshes[id] end

	local mesh = AssetService:CreateEditableMeshAsync(Content.fromUri(id))
	assert(mesh, "Could not read mesh for " .. part:GetFullName())
	local entry = { mesh = mesh, edges = {} }
	meshes[id] = entry -- register immediately so a failed read can release it
	entry.size = mesh:GetSize()
	entry.center = mesh:GetCenter()
	assert(math.min(entry.size.X, entry.size.Y, entry.size.Z) > 0, "Degenerate mesh " .. id)
	local seen = {}
	for _, face in mesh:GetFaces() do
		local vertices = mesh:GetFaceVertices(face)
		for index, vertex in vertices do
			local adjacent = vertices[index % #vertices + 1]
			local key = math.min(vertex, adjacent) .. "/" .. math.max(vertex, adjacent)
			if seen[key] then continue end
			seen[key] = true
			table.insert(entry.edges, { mesh:GetPosition(vertex), mesh:GetPosition(adjacent) })
		end
	end
	return entry
end

local function edgesCross(source, target, meshes)
	local a, b = geometry(source, meshes), geometry(target, meshes)
	local toPart = source.Size / a.size
	local toMesh = b.size / target.Size
	local relative = target.CFrame:ToObjectSpace(source.CFrame)
	local function pointInTarget(point)
		return relative:PointToWorldSpace((point - a.center) * toPart) * toMesh + b.center
	end
	for _, edge in a.edges do
		local start = pointInTarget(edge[1])
		local finish = pointInTarget(edge[2])
		local hit, point = b.mesh:RaycastLocal(start, finish - start)
		if hit and (point - start).Magnitude > endpointTolerance and (point - finish).Magnitude > endpointTolerance then
			return true
		end
	end
	return false
end

local function placementKey(a, b)
	local relative = a.CFrame:ToObjectSpace(b.CFrame)
	local fields = { a.MeshId, b.MeshId, tostring(a.Size), tostring(b.Size) }
	-- Matched kits repeat on the cell grid. The audit groups transforms within
	-- .001 studs to absorb single-precision drift at distant chunk coordinates.
	for _, value in { relative:GetComponents() } do
		table.insert(fields, tostring(math.round(value * 1000)))
	end
	return table.concat(fields, "/")
end

local function scan(chunk, meshes, placements, report)
	local pipes, fixtures = {}, {}
	for _, part in chunk:GetDescendants() do
		if not part:IsA("MeshPart") then continue end
		if part.Name == "Fittings_DarkSteel" and part.Parent.Name == "PipeRun" then
			table.insert(pipes, part)
		elseif part.Parent.Name == "L0TrofferPair" then
			table.insert(fixtures, part)
		end
	end
	for _, pipe in pipes do
		for _, fixture in fixtures do
			local delta = fixture.Position - pipe.Position
			if math.abs(delta.X) > 12 or math.abs(delta.Y) > 3 or math.abs(delta.Z) > 12 then continue end
			local key = placementKey(pipe, fixture)
			if placements[key] == nil then
				report.unique += 1
				placements[key] = edgesCross(pipe, fixture, meshes) or edgesCross(fixture, pipe, meshes)
			end
			report.checked += 1
			if not placements[key] then continue end
			report.crossing += 1
			if #report.first < 5 then
				table.insert(report.first, {
					chunk = chunk.Name,
					fitting = pipe:GetFullName(), fittingPosition = tostring(pipe.Position),
					fixture = fixture:GetFullName(), fixturePosition = tostring(fixture.Position),
				})
			end
		end
	end
end

function FixtureClearance.run(builder, options)
	options = options or {}
	local report = { seed = options.seed or 1847, checked = 0, crossing = 0, unique = 0, first = {} }
	local meshes, placements = {}, {}
	local currentChunk
	local ok, err = xpcall(function()
		for _, location in options.chunks or defaultChunks do
			currentChunk = builder.buildChunk(report.seed, location[1], location[2], { relays = {}, revealed = {} })
			scan(currentChunk, meshes, placements, report)
			currentChunk:Destroy()
			currentChunk = nil
			task.wait()
		end
	end, debug.traceback)
	if currentChunk then currentChunk:Destroy() end
	for _, entry in meshes do entry.mesh:Destroy() end
	if not ok then error(err, 0) end
	return report
end

return FixtureClearance
