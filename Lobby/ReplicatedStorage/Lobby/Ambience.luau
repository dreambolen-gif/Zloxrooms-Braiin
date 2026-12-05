-- Lights, beacons, sound, the PA system and the transfer door (client).
-- Everything here is local to this player: other players are never affected by someone else's
-- intro, flickers or PA subtitles (server announcements simply reach everyone at once).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local UserInputService = game:GetService("UserInputService")

local Lobby = script.Parent
local UI = require(Lobby:WaitForChild("UI"))
local C = UI.C

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local rng = Random.new()

local Ambience = {}
local ctx = nil
local area = nil
local lights = {}
local flickers = {}
local beacons = {}
local leds = {}
local beaconMode = "idle"
local beaconUntil = 0
local paQueue, paBusy = {}, false
local paGui, paFrame, paText
local doorParts = nil
local voidLight = nil
local launchState = nil
local roomTint = nil
local lastBeepSecond = nil
local figure = nil
local figureState = { visible = false, seenFor = 0, until_ = 0, nextAt = 0 }

local LEVEL0_YELLOW = Color3.fromRGB(226, 196, 98)

----------------------------------------------------------------------
-- Sounds placed in the world (3D, local)
----------------------------------------------------------------------

local function soundAt(position, name, volume, pitch, maxDistance)
	local attachment = Instance.new("Attachment")
	attachment.WorldPosition = position
	attachment.Parent = workspace.Terrain
	local s = UI.play(name, volume, pitch, attachment)
	if s then
		s.RollOffMaxDistance = maxDistance or 80
		s.RollOffMinDistance = 6
		s.RollOffMode = Enum.RollOffMode.InverseTapered
		s.Destroying:Once(function()
			attachment:Destroy()
		end)
	else
		attachment:Destroy()
	end
	return s
end

----------------------------------------------------------------------
-- PA subtitles
----------------------------------------------------------------------

local function buildPA()
	paGui = Instance.new("ScreenGui")
	paGui.Name = "PASubtitles"
	paGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	paGui.ResetOnSpawn = false
	paGui.DisplayOrder = 30
	paGui.IgnoreGuiInset = true
	paGui.Parent = player:WaitForChild("PlayerGui")
	local scale = Instance.new("UIScale")
	scale.Parent = paGui
	local function rescale()
		scale.Scale = math.clamp(camera.ViewportSize.Y / 800, 0.72, 1.3)
	end
	rescale()
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	paFrame = UI.frame(paGui, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -96),
		Size = UDim2.fromOffset(660, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.3,
		Visible = false,
	})
	UI.corner(paFrame, 4)
	UI.pad(paFrame, 12)
	UI.label(paFrame, "PA", {
		Size = UDim2.fromOffset(40, 22),
		BackgroundTransparency = 0,
		BackgroundColor3 = C.amber,
		TextColor3 = Color3.new(0, 0, 0),
		FontFace = UI.MonoBold,
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	paText = UI.label(paFrame, "", {
		Position = UDim2.fromOffset(52, 0),
		Size = UDim2.new(1, -52, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		TextSize = 20,
		FontFace = UI.Mono,
		TextColor3 = C.white,
		TextYAlignment = Enum.TextYAlignment.Top,
	})
end

local function runPA()
	if paBusy then
		return
	end
	paBusy = true
	task.spawn(function()
		while #paQueue > 0 do
			local item = table.remove(paQueue, 1)
			if item.tone == "countdown" or item.tone == "launch" then
				UI.play("Klaxon", 0.22, 1)
			elseif item.tone ~= "silent" then
				UI.play("Chime", 0.32, if item.tone == "abort" then 0.8 else 1)
			end
			local bed = UI.loop("Static", 0.035, 0.6)
			task.wait(0.6)
			paFrame.Visible = true
			paFrame.BackgroundTransparency = 0.3
			paText.TextTransparency = 0
			UI.type(paText, item.text, 34)
			task.wait(math.clamp(#item.text / 13, 3.5, 9))
			UI.tween(paFrame, 0.4, { BackgroundTransparency = 1 })
			UI.tween(paText, 0.4, { TextTransparency = 1 })
			if bed then
				UI.tween(bed, 0.4, { Volume = 0 })
				task.delay(0.5, bed.Destroy, bed)
			end
			task.wait(0.5)
			paFrame.Visible = false
			task.wait(0.4)
		end
		paBusy = false
	end)
end

-- Subtitles sit at the bottom normally; the intro moves them to the top so captions stay clear.
function Ambience.setPAPosition(where)
	if not paFrame then
		return
	end
	if where == "top" then
		paFrame.AnchorPoint = Vector2.new(0.5, 0)
		paFrame.Position = UDim2.new(0.5, 0, 0, 120)
	elseif where == "terminal" then -- above the monitor, so PA lines never cover a computer
		paFrame.AnchorPoint = Vector2.new(0.5, 0)
		paFrame.Position = UDim2.new(0.5, 0, 0, 6)
	else
		paFrame.AnchorPoint = Vector2.new(0.5, 1)
		paFrame.Position = UDim2.new(0.5, 0, 1, -96)
	end
end

-- Queue an announcement. tone: ambient / departure / room / countdown / launch / abort / silent
function Ambience.pa(text, tone)
	if type(text) ~= "string" or text == "" then
		return
	end
	if #paQueue >= 3 then
		table.remove(paQueue, 1)
	end
	table.insert(paQueue, { text = text, tone = tone or "ambient" })
	if tone == "departure" then
		Ambience.alert(4)
	end
	runPA()
end

----------------------------------------------------------------------
-- Lights
----------------------------------------------------------------------

local function collectLights()
	for _, d in area:GetDescendants() do
		if d:IsA("Light") then
			table.insert(lights, { light = d, brightness = d.Brightness, color = d.Color })
		end
	end
	for _, part in CollectionService:GetTagged("FlickerLight") do
		if part:IsDescendantOf(area) then
			local entry = { part = part, color = part.Color, lights = {} }
			local holder = if part.Parent and part.Parent:IsA("Model") then part.Parent else part
			for _, d in holder:GetDescendants() do
				if d:IsA("Light") then
					table.insert(entry.lights, { light = d, brightness = d.Brightness })
				end
			end
			table.insert(flickers, entry)
		end
	end
end

local function flicker(entry)
	if entry.busy then
		return
	end
	entry.busy = true
	if (entry.part.Position - camera.CFrame.Position).Magnitude < 60 then
		soundAt(entry.part.Position, "Flicker", 0.25, rng:NextNumber(0.9, 1.1), 50)
	end
	for _ = 1, rng:NextInteger(2, 5) do
		entry.part.Color = entry.color:Lerp(Color3.new(0.1, 0.1, 0.1), 0.85)
		for _, l in entry.lights do
			l.light.Brightness = l.brightness * 0.08
		end
		task.wait(rng:NextNumber(0.03, 0.1))
		entry.part.Color = entry.color
		for _, l in entry.lights do
			l.light.Brightness = l.brightness
		end
		task.wait(rng:NextNumber(0.04, 0.16))
	end
	entry.busy = false
end

-- Every light in the area dips, then recovers (power fluctuation).
local function powerDip()
	UI.play("PowerDown", 0.22, rng:NextNumber(0.9, 1.05))
	for _, l in lights do
		UI.tween(l.light, 0.12, { Brightness = l.brightness * 0.3 })
	end
	task.wait(rng:NextNumber(0.8, 1.6))
	UI.play("Buzz", 0.12, 0.8)
	for _, l in lights do
		UI.tween(l.light, 0.6, { Brightness = l.brightness }, Enum.EasingStyle.Bounce)
	end
end

local function tintRoom(color, amount, time)
	for _, l in lights do
		if l.light.Parent and not l.light:GetAttribute("Beacon") then
			UI.tween(l.light, time or 0.6, {
				Color = l.color:Lerp(color, amount),
				Brightness = l.brightness * (1 - amount * 0.35),
			})
		end
	end
end

----------------------------------------------------------------------
-- Beacons, LEDs, keycard readers
----------------------------------------------------------------------

local function collectBeacons()
	for _, tag in { "Beacon", "CountdownBeacon" } do
		for _, lamp in CollectionService:GetTagged(tag) do
			if lamp:IsDescendantOf(area) then
				local spot = Instance.new("SpotLight")
				spot.Brightness = 0
				spot.Range = 28
				spot.Angle = 55
				spot.Face = Enum.NormalId.Front
				spot.Color = Color3.fromRGB(255, 120, 40)
				spot.Shadows = false
				spot:SetAttribute("Beacon", true)
				spot.Parent = lamp
				table.insert(beacons, { lamp = lamp, base = lamp.CFrame, spot = spot, color = lamp.Color, transparency = lamp.Transparency, angle = rng:NextNumber(0, 6.28) })
			end
		end
	end
	for _, led in CollectionService:GetTagged("BlinkLED") do
		if led:IsDescendantOf(area) then
			led.Material = Enum.Material.Neon
			led.Color = Color3.fromRGB(255, 40, 30)
			table.insert(leds, { part = led, phase = rng:NextNumber(0, 1) })
		end
	end
end

-- Lobby beacons spin for a few seconds (departures, power dips).
function Ambience.alert(seconds)
	if beaconMode == "idle" or beaconMode == "alert" then
		beaconMode = "alert"
		beaconUntil = os.clock() + (seconds or 4)
	end
end

local function setupReaders()
	for _, reader in CollectionService:GetTagged("KeycardReader") do
		if reader:IsDescendantOf(area) then
			local prompt = Instance.new("ProximityPrompt")
			prompt.ActionText = "Swipe keycard"
			prompt.ObjectText = "Sealed door"
			prompt.HoldDuration = 0.3
			prompt.MaxActivationDistance = 6
			prompt.RequiresLineOfSight = false
			prompt.Parent = reader
			local led = reader.Parent and reader.Parent:FindFirstChild("ReaderLed")
			local board = Instance.new("BillboardGui")
			board.Size = UDim2.fromOffset(240, 60)
			board.StudsOffset = Vector3.new(0, 1.6, 0)
			board.AlwaysOnTop = true
			board.Enabled = false
			board.LightInfluence = 0
			board.MaxDistance = 25
			board.Adornee = reader
			board.Parent = player:WaitForChild("PlayerGui")
			local text = UI.label(board, "ACCESS DENIED\nCLEARANCE LEVEL 4 REQUIRED", { Size = UDim2.fromScale(1, 1), FontFace = UI.MonoBold, TextSize = 16, TextColor3 = C.red, TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 0.3 })
			local denials = 0
			prompt.Triggered:Connect(function()
				denials += 1
				text.Text = if denials % 7 == 0 then "ACCESS DENIED\nYOU ARE NOT ON THE LIST. YET." else "ACCESS DENIED\nCLEARANCE LEVEL 4 REQUIRED"
				soundAt(reader.Position, "Beep", 0.35, 0.55, 30)
				task.delay(0.18, soundAt, reader.Position, "Beep", 0.35, 0.5, 30)
				board.Enabled = true
				if led then
					local original = led.Color
					led.Color = Color3.fromRGB(255, 20, 20)
					task.delay(1.2, function()
						led.Color = original
					end)
				end
				task.delay(2.2, function()
					board.Enabled = false
				end)
			end)
		end
	end
end

----------------------------------------------------------------------
-- The thing in the specimen chamber (dispatch hall only)
----------------------------------------------------------------------

local CHAMBER_SPOTS = {
	Vector3.new(-14, 300, -58), Vector3.new(14, 300, -59), Vector3.new(-20, 300, -52),
	Vector3.new(19, 300, -54), Vector3.new(0, 300, -61), Vector3.new(-8, 300, -56),
}

local function setFigureVisible(visible, spot)
	if not figure then
		return
	end
	figureState.visible = visible
	for _, d in figure:GetDescendants() do
		if d:IsA("BasePart") then
			d.Transparency = if visible then 0 else 1
			d.Color = Color3.fromRGB(6, 6, 6)
			d.CanCollide = false
		end
	end
	if visible and spot then
		local glass = Vector3.new(spot.X * 0.4, spot.Y, -28)
		local size = figure:GetExtentsSize()
		figure:PivotTo(CFrame.lookAt(spot + Vector3.new(0, size.Y / 2, 0), glass + Vector3.new(0, size.Y / 2, 0)))
	end
end

function Ambience.showFigure(spot)
	setFigureVisible(true, spot or CHAMBER_SPOTS[rng:NextInteger(1, #CHAMBER_SPOTS)])
	figureState.until_ = os.clock() + 25
	figureState.seenFor = 0
end

function Ambience.hideFigure()
	setFigureVisible(false)
	figureState.nextAt = os.clock() + rng:NextNumber(70, 160)
end

local function updateFigure(dt)
	if not figure then
		return
	end
	local t = os.clock()
	local glass = Vector3.new(0, 309, -27)
	local camCF = camera.CFrame
	local toGlass = glass - camCF.Position
	local lookingAtChamber = toGlass.Magnitude < 90 and camCF.LookVector:Dot(toGlass.Unit) > 0.35
	if figureState.visible then
		if ctx.blocked and ctx.blocked() then
			return
		end
		local pos = figure:GetPivot().Position
		local onScreen = false
		local _, visible = camera:WorldToViewportPoint(pos)
		if visible and (pos - camCF.Position).Magnitude < 110 then
			onScreen = true
		end
		if onScreen then
			figureState.seenFor += dt
		elseif figureState.seenFor > 0.6 or t > figureState.until_ then
			-- it was seen (or nobody looked): gone the moment you look away
			Ambience.hideFigure()
		end
		if figureState.seenFor > 7 then
			Ambience.hideFigure()
		end
	elseif t > figureState.nextAt and not lookingAtChamber and camCF.Position.Z > -27 and camCF.Position.Z < 30 then
		Ambience.showFigure()
		if rng:NextNumber() < 0.5 then
			task.delay(rng:NextNumber(1, 4), soundAt, glass, "Knock", 0.45, rng:NextNumber(0.85, 1), 70)
		end
	end
end

----------------------------------------------------------------------
-- Countdown and transfer door (observation room)
----------------------------------------------------------------------

local function collectDoor()
	local door = area:FindFirstChild("TransferDoor")
	if not door then
		return
	end
	doorParts = {}
	for _, part in door:GetChildren() do
		if part:IsA("BasePart") and (part.Name == "Leaf" or part.Name == "Stripe") then
			table.insert(doorParts, { part = part, base = part.CFrame })
		end
	end
	local void = door:FindFirstChild("Void")
	if void then
		voidLight = Instance.new("PointLight")
		voidLight.Color = LEVEL0_YELLOW
		voidLight.Range = 36
		voidLight.Brightness = 0
		voidLight.Shadows = false
		voidLight:SetAttribute("Beacon", true)
		voidLight.Parent = void
		doorParts.void = void
		doorParts.voidColor = void.Color
	end
end

function Ambience.partyChanged(previous, party)
	local was = previous and previous.status
	local now = party and party.status
	if now == "COUNTDOWN" and was ~= "COUNTDOWN" then
		beaconMode = "countdown"
		tintRoom(Color3.fromRGB(255, 70, 50), 0.35, 0.8)
		lastBeepSecond = nil
	elseif now == "WAITING" and (was == "COUNTDOWN" or was == "LAUNCHING") then
		beaconMode = "idle"
		tintRoom(Color3.new(1, 1, 1), 0, 0.8)
	end
end

function Ambience.countdown(data)
	if data.state == "aborted" then
		UI.play("PowerDown", 0.3, 0.9)
	end
end

function Ambience.launch()
	launchState = "open"
	beaconMode = "launch"
	tintRoom(Color3.fromRGB(255, 60, 40), 0.6, 0.4)
	UI.play("Klaxon", 0.35, 0.9)
	if doorParts then
		local doorSound = UI.play("Buzz", 0.4, 0.45)
		UI.play("MachineRoom", 0.25, 0.55)
		for _, entry in doorParts do
			if typeof(entry) == "table" and entry.part then
				UI.tween(entry.part, 2.4, { CFrame = entry.base + Vector3.new(0, 11.4, 0) }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
			end
		end
		if doorParts.void then
			UI.tween(doorParts.void, 2.2, { Color = LEVEL0_YELLOW })
		end
		if voidLight then
			UI.tween(voidLight, 2.2, { Brightness = 6 })
		end
		task.delay(2.6, function()
			if doorSound then
				doorSound:Stop()
			end
			if launchState == "open" then
				UI.play("Boom", 0.35, 0.8)
			end
		end)
	end
end

function Ambience.revertLaunch()
	launchState = nil
	beaconMode = "idle"
	tintRoom(Color3.new(1, 1, 1), 0, 1)
	if doorParts then
		for _, entry in doorParts do
			if typeof(entry) == "table" and entry.part then
				UI.tween(entry.part, 2, { CFrame = entry.base }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
			end
		end
		if doorParts.void then
			UI.tween(doorParts.void, 1.5, { Color = doorParts.voidColor })
		end
		if voidLight then
			UI.tween(voidLight, 1.5, { Brightness = 0 })
		end
	end
end

----------------------------------------------------------------------

function Ambience.init(context)
	ctx = context
	area = workspace:FindFirstChild(if ctx.mode == "Room" then "ObservationRoom" else "Site0Lobby")
	buildPA()
	if not area then
		return
	end
	collectLights()
	collectBeacons()
	setupReaders()
	if ctx.mode == "Room" then
		collectDoor()
	else
		figure = area:FindFirstChild("SpecimenFigure", true)
		figureState.nextAt = os.clock() + rng:NextNumber(40, 90)
		-- something breathing behind the glass, only audible up close
		local glass = Vector3.new(0, 306, -30)
		local whisper = Instance.new("Attachment")
		whisper.WorldPosition = glass
		whisper.Parent = workspace.Terrain
		local s = UI.loop("Whisper", 0.12, 0.8, whisper)
		if s then
			s.RollOffMode = Enum.RollOffMode.InverseTapered
			s.RollOffMinDistance = 4
			s.RollOffMaxDistance = 26
		end
	end

	-- room tone
	UI.loop("AirHum", 0.13, 1)
	UI.loop("MachineRoom", if ctx.mode == "Room" then 0.05 else 0.07, 0.85)

	-- occasional events
	task.spawn(function()
		while true do
			task.wait(rng:NextNumber(4, 11))
			if #flickers > 0 then
				task.spawn(flicker, flickers[rng:NextInteger(1, #flickers)])
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(rng:NextNumber(70, 170))
			local busy = ctx.blocked and ctx.blocked()
			if not busy and beaconMode == "idle" then
				local roll = rng:NextNumber()
				if roll < 0.35 then
					Ambience.alert(3)
					powerDip()
				elseif roll < 0.7 then
					local pos = camera.CFrame.Position + Vector3.new(rng:NextNumber(-40, 40), 8, rng:NextNumber(-40, 40))
					soundAt(pos, "Knock", 0.25, rng:NextNumber(0.6, 0.8), 90)
				else
					UI.play("Boom", 0.12, rng:NextNumber(0.45, 0.6))
				end
			end
		end
	end)

	RunService.Heartbeat:Connect(function(dt)
		local t = os.clock()
		if beaconMode == "alert" and t > beaconUntil then
			beaconMode = "idle"
		end
		local spin = (beaconMode == "alert" or beaconMode == "countdown" or beaconMode == "launch")
		local speed = if beaconMode == "launch" then 9 elseif beaconMode == "countdown" then 5 else 4
		for _, b in beacons do
			if spin then
				b.angle += dt * speed
				b.lamp.CFrame = b.base * CFrame.Angles(0, b.angle, 0)
				b.spot.Brightness = if beaconMode == "launch" then 6 else 3.5
				local red = beaconMode ~= "alert"
				b.lamp.Color = if red then Color3.fromRGB(255, 40, 30) else Color3.fromRGB(255, 170, 40)
				b.spot.Color = b.lamp.Color
				b.lamp.Transparency = 0
			elseif b.spot.Brightness ~= 0 then
				b.spot.Brightness = 0
				b.lamp.CFrame = b.base
				b.lamp.Color = b.color
				b.lamp.Transparency = b.transparency
			end
		end
		for _, led in leds do
			led.part.Transparency = if ((t + led.phase) % 1.4) < 0.25 then 0 else 0.85
		end
		if ctx.mode == "Room" then
			local party = ctx.data.party
			if party and party.status == "COUNTDOWN" and party.countdownEnds then
				local left = math.ceil(party.countdownEnds - workspace:GetServerTimeNow())
				if left ~= lastBeepSecond and left >= 1 and left <= 10 then
					lastBeepSecond = left
					UI.play("Beep", 0.35, if left <= 3 then 1.5 else 1.1)
				end
			end
		else
			updateFigure(dt)
		end
	end)
end

return Ambience
