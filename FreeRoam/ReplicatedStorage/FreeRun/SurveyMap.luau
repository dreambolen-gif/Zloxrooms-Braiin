-- Personal field survey. Only the occupied and inspected chunks retain full Maze data.
local AssetService = game:GetService("AssetService")
local Maze = require(script.Parent.Maze)
local Config = require(script.Parent.Config)
local generateChunk = Maze.generateChunk or Maze.chunk

local SurveyMap = {}
local C = Config.Colors
local N, PITCH = Maze.N, 6
local SIDE = N * PITCH + 1
local INK = Color3.fromRGB(12, 22, 22)
local PAPER_LINE = Color3.fromRGB(18, 30, 29)
local GRID = Color3.fromRGB(28, 42, 41)
local YOU = Color3.fromRGB(245, 251, 218)
local REGIONS = {
	hub = {"HUB", Color3.fromRGB(143, 149, 98)},
	backrooms = {"L0", Color3.fromRGB(175, 153, 84)},
	maze = {"MZ", Color3.fromRGB(142, 122, 82)},
	service = {"OFC", Color3.fromRGB(130, 149, 128)},
	storage = {"STO", Color3.fromRGB(155, 128, 99)},
	residential = {"RES", Color3.fromRGB(162, 135, 150)},
	utilities = {"UTL", Color3.fromRGB(118, 146, 159)},
	filtration = {"FLT", Color3.fromRGB(102, 159, 153)},
	maintenance = {"MNT", Color3.fromRGB(154, 137, 105)},
	medical = {"MED", Color3.fromRGB(143, 167, 145)},
	research = {"LAB", Color3.fromRGB(124, 144, 178)},
	mall = {"MAL", Color3.fromRGB(178, 139, 120)},
}

local function regionStyle(id)
	local style = REGIONS[id]
	if style then return style end
	return {string.upper(string.sub(id, 1, 3)), Color3.fromRGB(141, 151, 139)}
end

local function node(kind, name, parent, props)
	local obj = Instance.new(kind)
	obj.Name = name
	for key, value in props do obj[key] = value end
	obj.Parent = parent
	return obj
end

local function text(parent, name, size, color)
	return node("TextLabel", name, parent, {
		BackgroundTransparency = 1, Font = Enum.Font.Code, TextSize = size,
		TextColor3 = color, TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center, TextWrapped = true, Text = "",
	})
end

local function action(parent, name, title, callback)
	local b = node("TextButton", name, parent, {
		Text = title, BackgroundColor3 = C.Background, TextColor3 = C.Text,
		Font = Enum.Font.Code, TextSize = 15, BorderSizePixel = 0,
	})
	b.Activated:Connect(callback)
	return b
end

local function hasRoom(entry, id)
	local bit = id - 1
	return bit32.band(buffer.readu8(entry.rooms, bit // 8), bit32.lshift(1, bit % 8)) ~= 0
end

local function visit(entry, id)
	local bit = id - 1
	local offset = bit // 8
	buffer.writeu8(entry.rooms, offset, bit32.bor(buffer.readu8(entry.rooms, offset), bit32.lshift(1, bit % 8)))
end

-- Coordinates are top-left pixel units here. Increasing world Z points north on the sheet.
local function drawPlan(chunk, entry, rect)
	local color = regionStyle(chunk.region)[2]
	for i = 1, N - 1 do
		rect(i * PITCH, 0, 1, SIDE, PAPER_LINE)
		rect(0, i * PITCH, SIDE, 1, PAPER_LINE)
	end
	for _, room in chunk.rooms do
		if hasRoom(entry, room.id) then
			rect(room.x * PITCH + 1, (N - room.z - room.d) * PITCH + 1,
				room.w * PITCH - 1, room.d * PITCH - 1, color)
		end
	end
	local function doors(edges, east)
		for index, kind in edges do
			local i, j = index // N, index % N
			local here = chunk.cell[Maze.idx(i, j)]
			local there = chunk.cell[Maze.idx(i + (if east then 1 else 0), j + (if east then 0 else 1))]
			if not here or not there or not hasRoom(entry, here) or not hasRoom(entry, there) then continue end
			-- A closed anomaly or shutter is only inked as a passage after the player crosses it.
			if kind ~= "open" and not entry.crossed[(if east then 0 else N * N) + index] then continue end
			if east then
				rect((i + 1) * PITCH, (N - 1 - j) * PITCH + 1, 1, PITCH - 1, color)
			else
				rect(i * PITCH + 1, (N - 1 - j) * PITCH, PITCH - 1, 1, color)
			end
		end
	end
	doors(chunk.openE, true)
	doors(chunk.openN, false)
	for _, f in chunk.fragments do
		local i, j = f[1], f[2]
		local id = chunk.cell[Maze.idx(i, j)]
		if id and hasRoom(entry, id) then
			if f[3] == 0 then rect(i * PITCH, (N - j) * PITCH, PITCH + 1, 1, INK)
			else rect(i * PITCH, (N - 1 - j) * PITCH, 1, PITCH + 1, INK) end
		end
	end
	for _, p in chunk.pillars do
		local i, j = p[1], p[2]
		local known = false
		for x = math.max(0, i - 1), math.min(N - 1, i) do
			for z = math.max(0, j - 1), math.min(N - 1, j) do
				if hasRoom(entry, chunk.cell[Maze.idx(x, z)]) then known = true end
			end
		end
		if known then rect(i * PITCH - 1, (N - j) * PITCH - 1, 3, 3, INK) end
	end
	for _, exit in entry.exits do
		local k = exit.index * PITCH + 1
		if exit.side == "W" then rect(0, (N - 1 - exit.index) * PITCH + 1, 1, PITCH - 1, color)
		elseif exit.side == "E" then rect(SIDE - 1, (N - 1 - exit.index) * PITCH + 1, 1, PITCH - 1, color)
		elseif exit.side == "S" then rect(k, SIDE - 1, PITCH - 1, 1, color)
		else rect(k, 0, PITCH - 1, 1, color) end
	end
end

function SurveyMap.new(frame, close)
	local self = {}
	local records, history = {}, {}
	local seed, current, selected, liveChunk, viewedChunk
	local lastI, lastJ, position
	local overview, follow = false, true
	local redraw, showEntry

	local title = text(frame, "Title", 22, C.Amber)
	title.Text = "SURVEY MAP"
	local seedLabel = text(frame, "Seed", 15, C.Text)
	local location = text(frame, "Location", 16, C.Text)
	local legend = text(frame, "Legend", 14, C.Dim)
	local back = action(frame, "Close", "BACK", close)
	local board = node("Frame", "Sheet", frame, {BackgroundColor3 = INK, BorderSizePixel = 0, ClipsDescendants = true})
	local marks = node("Frame", "Plan", board, {Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1})
	local raster = node("ImageLabel", "Raster", marks, {
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0,
		ResampleMode = Enum.ResamplerMode.Pixelated, Visible = false, Image = "",
	})
	local grid = node("Frame", "Sectors", board, {Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1})
	local marker = node("Frame", "YourPosition", marks, {
		AnchorPoint = Vector2.new(.5, .5), Size = UDim2.fromOffset(10, 10),
		BackgroundColor3 = YOU, BorderSizePixel = 0, ZIndex = 4, Visible = false,
	})
	node("UICorner", "Round", marker, {CornerRadius = UDim.new(1, 0)})
	node("UIStroke", "Outline", marker, {Color = INK, Thickness = 2})
	local previous = action(frame, "Previous", "<", function()
		if selected and selected.index > 1 then showEntry(history[selected.index - 1], overview) end
	end)
	local nextEntry = action(frame, "Next", ">", function()
		if selected and selected.index < #history then showEntry(history[selected.index + 1], overview) end
	end)
	local mode = action(frame, "SwitchView", "SECTORS", function()
		if selected then showEntry(selected, not overview) end
	end)
	local here = action(frame, "Here", "HERE", function()
		if current then showEntry(current, false) end
	end)

	local cells = {}
	for row = 0, 4 do
		for col = 0, 4 do
			local tile = action(grid, "Sector", "", function()
				if selected then
					local hit = records[Maze.key(selected.cx + col - 2, selected.cz + 2 - row)]
					if hit then showEntry(hit, false) end
				end
			end)
			tile.Position = UDim2.fromScale(col / 5, row / 5)
			tile.Size = UDim2.new(.2, -2, .2, -2)
			tile.TextSize = 14
			table.insert(cells, tile)
		end
	end

	local function layout()
		local sz = frame.AbsoluteSize
		local w, h = sz.X, sz.Y
		local wide = w > h * 1.3
		local side, bx, by, textWidth
		if wide then
			side = math.max(1, math.min(h - 24, w * .58))
			bx, by = w - side - 12, (h - side) / 2
			textWidth = bx - 24
		else
			side = math.max(1, math.min(w - 24, h - 184))
			bx, by = (w - side) / 2, 74 + (h - 184 - side) / 2
			textWidth = w - 24
		end
		local function place(obj, x, y, width, height)
			obj.Position = UDim2.fromOffset(x, y)
			obj.Size = UDim2.fromOffset(width, height)
		end
		place(title, 12, 7, textWidth - (if wide then 0 else 65), 30)
		place(seedLabel, 12, 40, textWidth, 25)
		place(board, bx, by, side, side)
		place(location, 12, if wide then 77 else h - 104, textWidth, 25)
		place(legend, 12, if wide then 106 else h - 80, textWidth, if wide then 51 else 28)
		local toolsY = h - (if wide then 104 else 49)
		local arrow = math.min(44, math.floor(textWidth * .16))
		local remaining = (textWidth - 2 * arrow - 12) / 2
		place(previous, 12, toolsY, arrow, 43)
		place(mode, 16 + arrow, toolsY, remaining, 43)
		place(here, 20 + arrow + remaining, toolsY, remaining, 43)
		place(nextEntry, 24 + arrow + remaining * 2, toolsY, arrow, 43)
		if wide then place(back, 12, h - 52, textWidth, 42)
		else place(back, w - 72, 7, 60, 40) end
	end
	frame:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	layout()

	local image, bytes, imageAttempted
	local pool = {}
	local function floorPlan(chunk, entry)
		if not imageAttempted then
			imageAttempted = true
			local ok = pcall(function()
				image = assert(AssetService:CreateEditableImage({Size = Vector2.new(SIDE, SIDE)}))
				raster.ImageContent = Content.fromObject(image)
				bytes = buffer.create(SIDE * SIDE * 4)
			end)
			if not ok and image then image:Destroy(); image = nil end
		end
		local count = 0
		local function rectangle(x, y, w, h, color)
			local x1, y1 = math.min(SIDE, x + w), math.min(SIDE, y + h)
			x, y = math.max(0, x), math.max(0, y)
			if x >= x1 or y >= y1 then return end
			if image then
				local rgba = bit32.bor(math.round(color.R * 255), bit32.lshift(math.round(color.G * 255), 8),
					bit32.lshift(math.round(color.B * 255), 16), 0xff000000)
				for py = y, y1 - 1 do
					for px = x, x1 - 1 do buffer.writeu32(bytes, (py * SIDE + px) * 4, rgba) end
				end
			else
				count += 1
				local f = pool[count]
				if not f then
					f = node("Frame", "Ink", marks, {BorderSizePixel = 0})
					pool[count] = f
				end
				f.BackgroundColor3 = color
				f.Position = UDim2.fromScale(x / SIDE, y / SIDE)
				f.Size = UDim2.fromScale((x1 - x) / SIDE, (y1 - y) / SIDE)
				f.Visible = true
			end
		end
		if image then rectangle(0, 0, SIDE, SIDE, INK) end
		drawPlan(chunk, entry, rectangle)
		if image then
			local ok = pcall(function() image:WritePixelsBuffer(Vector2.zero, image.Size, bytes) end)
			if not ok then
				image:Destroy()
				image = nil
				bytes = nil
				drawPlan(chunk, entry, rectangle)
			end
		end
		raster.Visible = image ~= nil
		for i = count + 1, #pool do pool[i].Visible = false end
	end

	local function markerPosition()
		marker.Visible = not overview and position ~= nil and current ~= nil and selected == current
		if marker.Visible then
			local u = position.X / Maze.CHUNK - current.cx
			local v = 1 - (position.Z / Maze.CHUNK - current.cz)
			marker.Position = UDim2.fromScale(u, v)
		end
	end

	redraw = function()
		if not frame.Visible then return end
		seedLabel.Text = "SEED  " .. tostring(seed or "—")
		grid.Visible = overview and selected ~= nil
		marks.Visible = not overview and selected ~= nil
		mode.Text = if overview then "PLAN" else "SECTORS"
		previous.TextTransparency = if selected and selected.index > 1 then 0 else .65
		nextEntry.TextTransparency = if selected and selected.index < #history then 0 else .65
		if not selected then
			location.Text, legend.Text = "Awaiting position", "Enter a room to begin your survey."
			return
		end
		local name = Maze.RECIPES[selected.region].label
		location.Text = string.format("%s  ·  %d, %d", name, selected.cx, selected.cz)
		location.TextColor3 = regionStyle(selected.region)[2]
		if overview then
			legend.Text = "Tap a surveyed sector.  ● You   ↑ North"
			for i, tile in cells do
				local col, row = (i - 1) % 5, (i - 1) // 5
				local entry = records[Maze.key(selected.cx + col - 2, selected.cz + 2 - row)]
				local style = entry and regionStyle(entry.region)
				tile.BackgroundColor3 = if style then style[2] else GRID
				tile.TextColor3 = INK
				tile.Text = if style then style[1] .. (if entry == current then "\n●" else "") else ""
				tile.AutoButtonColor = entry ~= nil
				tile.Selectable = entry ~= nil
			end
		else
			legend.Text = "Color = surveyed floor   ● You   ↑ North"
			if selected == current then viewedChunk = liveChunk
			elseif not viewedChunk or viewedChunk.cx ~= selected.cx or viewedChunk.cz ~= selected.cz then
				viewedChunk = generateChunk(seed, selected.cx, selected.cz)
			end
			floorPlan(viewedChunk, selected)
		end
		markerPosition()
	end

	showEntry = function(entry, asOverview)
		selected, overview = entry, asOverview
		follow = selected == current
		redraw()
	end

	function self.reset(newSeed)
		seed, current, selected, liveChunk, viewedChunk, position = newSeed, nil, nil, nil, nil, nil
		lastI, lastJ = nil, nil
		follow, overview = true, false
		table.clear(records)
		table.clear(history)
		redraw()
	end

	function self.sample(newSeed, worldPosition)
		if type(newSeed) ~= "number" then return end
		if seed ~= newSeed then self.reset(newSeed) end
		local cx, cz = Maze.chunkAt(worldPosition.X, worldPosition.Z)
		local key = Maze.key(cx, cz)
		local world = workspace:FindFirstChild("FreeRunWorld")
		local chunks = world and world:FindFirstChild("Chunks")
		if not chunks or not chunks:FindFirstChild(key) then return end
		local changedChunk = not liveChunk or liveChunk.cx ~= cx or liveChunk.cz ~= cz
		local chunk = if changedChunk then generateChunk(seed, cx, cz) else liveChunk
		local i = math.floor(worldPosition.X / Maze.CELL) - cx * N
		local j = math.floor(worldPosition.Z / Maze.CELL) - cz * N
		local room = chunk.rooms[chunk.cell[Maze.idx(i, j)]]
		if not room or room.void or worldPosition.Y < 0 or worldPosition.Y > room.h + 1 then return end
		local entry = records[key]
		if not entry then
			entry = {cx = cx, cz = cz, region = chunk.region, index = #history + 1,
				rooms = buffer.create(math.ceil(N * N / 8)), crossed = {}, exits = {}}
			records[key] = entry
			table.insert(history, entry)
		end
		local fresh = not hasRoom(entry, room.id)
		local changedGate = false
		if current and lastI ~= nil and lastJ ~= nil then
			local dx, dz = (cx - current.cx) * N + i - lastI, (cz - current.cz) * N + j - lastJ
			if math.abs(dx) + math.abs(dz) == 1 then
				if entry == current then
					local edge = math.min(i, lastI) * N + math.min(j, lastJ)
					local kind = (if dx ~= 0 then chunk.openE else chunk.openN)[edge]
					if kind == "shutter" or kind == "sealed" then
						local id = (if dx ~= 0 then 0 else N * N) + edge
						changedGate = not entry.crossed[id]
						entry.crossed[id] = true
					end
				else
					local side = if dx == 1 then "E" elseif dx == -1 then "W" elseif dz == 1 then "N" else "S"
					local other = ({E="W", W="E", N="S", S="N"})[side]
					local index = if dx ~= 0 then j else i
					if table.find(chunk.portals[other], index) then
						current.exits[side .. index] = {side = side, index = index}
						entry.exits[other .. index] = {side = other, index = index}
					end
				end
			end
		end
		if fresh then visit(entry, room.id) end
		current, liveChunk, position, lastI, lastJ = entry, chunk, worldPosition, i, j
		if follow or not selected then selected = entry end
		if frame.Visible then
			if changedChunk or fresh or changedGate then redraw() else markerPosition() end
		end
	end

	function self.open()
		follow, overview, selected = true, false, current
		redraw()
	end
	return self
end

return SurveyMap
