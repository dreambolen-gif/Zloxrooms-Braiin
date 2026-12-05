local RoomWallVisuals = {}

local CELL = 16

local function cellKey(x, z)
	return x .. ":" .. z
end

-- The live map adds another set of baseboards. They have CanQuery off, so index their
-- positions directly rather than using a physics overlap query to find them.
function RoomWallVisuals.indexGeneratedTrim()
	local visuals = workspace:FindFirstChild("Level0Visuals")
	local folder = visuals and visuals:FindFirstChild("Baseboards")
	local index = {}
	if not folder then return index end

	for _, board in folder:GetChildren() do
		if board:IsA("BasePart") then
			local p = board.Position
			local key = cellKey(math.floor(p.X / CELL), math.floor(p.Z / CELL))
			local bucket = index[key]
			if not bucket then
				bucket = {}
				index[key] = bucket
			end
			table.insert(bucket, board)
		end
	end
	return index
end

function RoomWallVisuals.addGeneratedTrim(wall, parts, index)
	local half = wall.Size / 2
	for _, side in { -1, 1 } do
		for _, alongX in { true, false } do
			local localCenter = if alongX then Vector3.new(0, -half.Y, side * half.Z)
				else Vector3.new(side * half.X, -half.Y, 0)
			local center = wall.CFrame:PointToWorldSpace(localCenter)
			local axis = if alongX then wall.CFrame.RightVector else wall.CFrame.LookVector
			local length = if alongX then wall.Size.X else wall.Size.Z
			for x = math.floor((center.X - 0.65) / CELL), math.floor((center.X + 0.65) / CELL) do
				for z = math.floor((center.Z - 0.65) / CELL), math.floor((center.Z + 0.65) / CELL) do
					local bucket = index[cellKey(x, z)]
					if bucket then
						for _, board in bucket do
							local offset = wall.CFrame:PointToObjectSpace(board.Position) - localCenter
							if math.abs(offset.X) < 0.55 and math.abs(offset.Z) < 0.55
								and math.abs(offset.Y - board.Size.Y / 2) < 0.35
								and math.abs(board.Size.X - length - 0.514) < 0.3
								and math.abs(board.CFrame.RightVector:Dot(axis)) > 0.99 then
								table.insert(parts, board)
							end
						end
					end
				end
			end
		end
	end
end

-- The original map models contain a short, solid trim piece around the foot of the wall.
function RoomWallVisuals.addOwnedTrim(wall, parts)
	local model = wall.Parent
	if not model or not model:IsA("Model") then return end

	for _, trim in model:GetChildren() do
		if trim:IsA("BasePart") and math.abs(trim.Size.Y - 0.53) < 0.12 then
			local offset = wall.CFrame:PointToObjectSpace(trim.Position)
			if math.abs(offset.Y + wall.Size.Y / 2 - trim.Size.Y / 2) < 0.25
				and math.abs(offset.X) < 0.5 and math.abs(offset.Z) < 0.5
				and math.abs(trim.Size.X - wall.Size.X) < 1 and math.abs(trim.Size.Z - wall.Size.Z) < 1
				and math.abs(trim.CFrame.RightVector:Dot(wall.CFrame.RightVector)) > 0.99 then
				table.insert(parts, trim)
			end
		end
	end
end

function RoomWallVisuals.addReplacementTrim(wall)
	local trim = Instance.new("Part")
	trim.Name = "Baseboard"
	trim.Anchored, trim.CanCollide, trim.CanQuery, trim.CanTouch = true, false, false, false
	trim.Material = Enum.Material.SmoothPlastic
	trim.Color = Color3.fromRGB(176, 156, 78)
	trim.TopSurface, trim.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	trim.Size = Vector3.new(wall.Size.X + 0.51, 1.64, wall.Size.Z + 0.51)
	trim.CFrame = wall.CFrame * CFrame.new(0, -wall.Size.Y / 2 + 1.07, 0)
	trim.Parent = wall
	return trim
end

return RoomWallVisuals