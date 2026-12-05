-- The glitch strips that flash across the screen every few seconds (client side).
-- This used to be ten server Scripts per player (the disabled Scripts here), which made the
-- server push position changes to every client all the time. Same look, run locally now.

local RunService = game:GetService("RunService")
local gui = script.Parent

local strips = {}
for _, child in gui:GetChildren() do
	if child:IsA("GuiObject") and string.sub(child.Name, 1, 6) == "glitch" then
		table.insert(strips, { gui = child, base = child.Position, phase = math.random() * 4.4 })
	end
end

local function named(name)
	return gui:FindFirstChild(name)
end

local template = workspace:FindFirstChild("GlitchSound")
local sound = nil
if template and template:IsA("Sound") then
	sound = template:Clone()
	sound.Parent = gui
end

local function setVisible(name, visible)
	local item = named(name)
	if item then
		item.Visible = visible
	end
end

local function burst()
	if sound then
		sound.Playing = true
	end
	setVisible("glitch1", false)
	task.wait(0.08)
	setVisible("glitch2", true)
	setVisible("glitch3", true)
	task.wait(0.05)
	setVisible("glitch1", true)
	setVisible("glitch3", false)
	task.wait(0.08)
	setVisible("glitch4", true)
	task.wait(0.09)
	setVisible("glitch4", false)
	setVisible("glitch2", false)
	task.wait(0.1)
	for _, n in { "glitch1", "glitch2", "glitch3", "glitch4" } do
		setVisible(n, false)
	end
	if sound then
		sound.Playing = false
	end
end

-- each strip slides sideways and back (the old scripts drifted a little further every time)
RunService.RenderStepped:Connect(function()
	local t = os.clock()
	for _, strip in strips do
		local cycle = (t + strip.phase) % 4.4
		local offset = 0
		if cycle > 2 then
			local k = (cycle - 2) / 2.4
			offset = -0.12 * (if k < 0.5 then k * 2 else (1 - k) * 2)
		end
		strip.gui.Position = strip.base + UDim2.fromScale(offset, 0)
	end
end)

task.spawn(function()
	while gui.Parent do
		burst()
		task.wait(6)
		burst()
		task.wait(6)
	end
end)
