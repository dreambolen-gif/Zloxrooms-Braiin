-- Level 0 (client)
--
-- * Music: "No One Reflected" very faintly in the background. It ducks under the monster when
--   it gets close and drops out during a chase, so the monster is what you hear.
-- * Blackouts (Level0Director decides when, everyone gets them at the same moment): the tubes
--   stutter and die, the hum cuts out, and all that's left is your flashlight, the EXIT sign and
--   the monster's eyes. Plus the odd tube flickering around you, more often as sanity drops.
-- * The shared sanity meter on the camcorder readout, and what low sanity does to you: a low
--   rumble, a heartbeat, the colour draining out, the picture breathing, the camcorder lying.
-- * The exit door: it creaks open into pitch black when someone comes near, smoke and whispers
--   drift out of the dark, the sign buzzes and flickers, and stepping in plays a tape-stop
--   transition before everyone is sent to Level 1.
-- * "FIND THE EXIT" when you first spawn.
-- * Lives: the LIVES meter under SANITY, "N LIVES LEFT" after a respawn, spectating teammates
--   when you're out (Q / E or the on-screen arrows to switch), and the "TAPE ENDED" screen when
--   everyone has been caught (LivesService on the server owns the numbers).
-- * Notices from the server (Remotes.Notice): escapes, rewards, objectives, discoveries.
-- Hallucinations live in their own script (Hallucinations).

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TeleportService = game:GetService("TeleportService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local level0 = ReplicatedStorage:WaitForChild("Level0")
local Config = require(level0:WaitForChild("Config"))
local Lights = require(level0:WaitForChild("Lights"))
local soundTemplates = level0:WaitForChild("Sounds")

local FONT = Font.new("rbxasset://fonts/families/Inconsolata.json", Enum.FontWeight.Bold)
local STATIC_IMAGE = "rbxassetid://111170376588693"
local OSD = Color3.fromRGB(242, 242, 232)
local AMBER = Color3.fromRGB(255, 176, 64)
local RED = Color3.fromRGB(235, 44, 40)

local rng = Random.new()
local clamp, max, min = math.clamp, math.max, math.min

local function serverNow()
	return workspace:GetServerTimeNow()
end

local function approach(current, target, rate, dt)
	return current + (target - current) * (1 - math.exp(-rate * dt))
end

local function newSound(name, parent, props)
	local template = soundTemplates:FindFirstChild(name)
	if not template then
		return nil
	end
	local s = template:Clone()
	if props then
		for k, v in props do
			s[k] = v
		end
	end
	s.Parent = parent or SoundService
	return s
end

local function oneShot(name, parent, props)
	local s = newSound(name, parent, props)
	if s then
		s.Looped = false
		s:Play()
		task.delay(12, function()
			s:Destroy()
		end)
	end
	return s
end

local humanoid = nil
local function onCharacter(character)
	humanoid = character:WaitForChild("Humanoid", 10)
end
player.CharacterAdded:Connect(onCharacter)
if player.Character then
	task.spawn(onCharacter, player.Character)
end
local function alive()
	return humanoid ~= nil and humanoid.Parent ~= nil and humanoid.Health > 0
end
local function myPosition()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root then root.Position else workspace.CurrentCamera.CFrame.Position
end

----------------------------------------------------------------------
-- Camcorder-style text (same red/cyan colour bleed as the VHS readout)
----------------------------------------------------------------------

local OSD_LAYERS = {
	{ color = Color3.fromRGB(255, 50, 50), offset = 2, transparency = 0.55, z = 5 },
	{ color = Color3.fromRGB(50, 255, 255), offset = -2, transparency = 0.62, z = 5 },
	{ color = OSD, offset = 0, transparency = 0.05, z = 6 },
}

local function osdText(parent, anchor, position, size, alignment)
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = anchor
	holder.Position = position
	holder.Size = size
	holder.ZIndex = 5
	holder.Parent = parent
	local item = { holder = holder, layers = {}, main = nil, text = "" }
	for _, spec in OSD_LAYERS do
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.FontFace = FONT
		label.TextScaled = true
		label.TextColor3 = spec.color
		label.TextTransparency = spec.transparency
		label.TextStrokeTransparency = if spec.offset == 0 then 0.8 else 1
		label.TextXAlignment = alignment
		label.Size = UDim2.fromScale(1, 1)
		label.Position = UDim2.fromOffset(spec.offset, 0)
		label.ZIndex = spec.z
		label.Text = ""
		label.Parent = holder
		table.insert(item.layers, { label = label, base = spec.transparency, main = spec.offset == 0 })
		if spec.offset == 0 then
			item.main = label
		end
	end
	return item
end

local function setOsd(item, text, color)
	if item.text ~= text then
		item.text = text
		for _, layer in item.layers do
			layer.label.Text = text
		end
	end
	if color and item.main.TextColor3 ~= color then
		item.main.TextColor3 = color
	end
end

local function osdAlpha(item, alpha)
	for _, layer in item.layers do
		layer.label.TextTransparency = 1 - (1 - layer.base) * alpha
		layer.label.TextStrokeTransparency = if layer.main then 1 - 0.2 * alpha else 1
	end
end

-- The meter goes on the VHS picture (between the black side borders), under REC.
local overlay = playerGui:WaitForChild("VHSOverlay", 20)
local picture = overlay and overlay:WaitForChild("Picture", 10)
if not picture then
	local fallback = Instance.new("ScreenGui")
	fallback.Name = "Level0HUD"
	fallback.IgnoreGuiInset = true
	fallback.ResetOnSpawn = false
	fallback.DisplayOrder = 3
	fallback.Parent = playerGui
	picture = Instance.new("Frame")
	picture.BackgroundTransparency = 1
	picture.Size = UDim2.fromScale(1, 1)
	picture.Parent = fallback
end

----------------------------------------------------------------------
-- Messages ("FIND THE EXIT" and friends)
----------------------------------------------------------------------

local titleGui = Instance.new("ScreenGui")
titleGui.Name = "Level0Title"
titleGui.IgnoreGuiInset = true
titleGui.ResetOnSpawn = false
titleGui.DisplayOrder = 3
titleGui.Parent = playerGui
local titleItem = osdText(titleGui, Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.7), UDim2.fromScale(0.5, 0.06), Enum.TextXAlignment.Center)
local subItem = osdText(titleGui, Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.765), UDim2.fromScale(0.6, 0.03), Enum.TextXAlignment.Center)
osdAlpha(titleItem, 0)
osdAlpha(subItem, 0)

local messageToken = nil
local function showMessage(title, sub, hold)
	local token = {}
	messageToken = token
	task.spawn(function()
		setOsd(titleItem, "")
		setOsd(subItem, "")
		osdAlpha(titleItem, 1)
		osdAlpha(subItem, 1)
		for i = 1, #title do
			if messageToken ~= token then
				return
			end
			setOsd(titleItem, string.sub(title, 1, i))
			task.wait(0.055)
		end
		if sub then
			task.wait(0.25)
			for i = 1, #sub do
				if messageToken ~= token then
					return
				end
				setOsd(subItem, string.sub(sub, 1, i))
				task.wait(0.025)
			end
		end
		task.wait(hold or 4)
		for k = 1, 25 do
			if messageToken ~= token then
				return
			end
			osdAlpha(titleItem, 1 - k / 25)
			osdAlpha(subItem, 1 - k / 25)
			task.wait(0.04)
		end
	end)
end

task.spawn(function()
	local character = player.Character or player.CharacterAdded:Wait()
	character:WaitForChild("HumanoidRootPart", 10)
	task.wait(2.5)
	showMessage("FIND THE MAINTENANCE ROOM", "the exits have no power. almond water keeps your mind together", 4.5)
end)

-- Messages from the rest of the game wait their turn instead of cutting each other off.
local noticeQueue = {}
local noticeBusy = false
local function notice(title, sub, hold)
	if #noticeQueue >= 3 then
		table.remove(noticeQueue, 1)
	end
	table.insert(noticeQueue, { title = title, sub = sub, hold = hold or 3 })
	if noticeBusy then
		return
	end
	noticeBusy = true
	task.spawn(function()
		while #noticeQueue > 0 do
			local item = table.remove(noticeQueue, 1)
			showMessage(item.title, item.sub, item.hold)
			local typing = #item.title * 0.055 + (if item.sub then #item.sub * 0.025 + 0.25 else 0)
			task.wait(typing + item.hold + 1.1)
		end
		noticeBusy = false
	end)
end

----------------------------------------------------------------------
-- Music
----------------------------------------------------------------------

local music = newSound("Music", SoundService, { Name = "Level0Music", Volume = 0, Looped = true })
if music then
	music:Play()
end
local musicVolume = 0
local exitFade = 1 -- drops to 0 while the exit transition plays

----------------------------------------------------------------------
-- Blackouts and flickers
----------------------------------------------------------------------

local hums = {} -- the level's fluorescent hum (collected once everything has loaded)
task.spawn(function()
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end
	for _, s in workspace:GetChildren() do
		if s:IsA("Sound") and s.Name == "BackroomsSound" then
			table.insert(hums, { sound = s, volume = s.Volume })
		end
	end
end)

local lightingBase = {
	Ambient = Lighting.Ambient,
	OutdoorAmbient = Lighting.OutdoorAmbient,
	EnvironmentDiffuseScale = Lighting.EnvironmentDiffuseScale,
	EnvironmentSpecularScale = Lighting.EnvironmentSpecularScale,
}
local DARK_AMBIENT = Color3.fromRGB(4, 4, 6)
local darkness = 0 -- smoothed 0..1
local writtenDarkness = -1
local stutterOn = true
local nextStutter = 0
local powerDownFor, powerUpFor = nil, nil

local function blackoutPhase()
	local start, length = level0:GetAttribute("BlackoutStart"), level0:GetAttribute("BlackoutLength")
	if typeof(start) ~= "number" or typeof(length) ~= "number" then
		return nil
	end
	local t = serverNow() - start
	if t < 0 or t >= length then
		return nil
	end
	return t, length, start
end

-- The Quiet Corridor: the hum thins out as you walk in and comes back as you leave. Only the hum
-- and the music: the monster, phones, announcements and captions are never turned down.
local quiet = 1 -- 1 = normal, 0 = nothing
local quietBox = nil
local function updateQuiet(dt)
	if not quietBox then
		local world = workspace:FindFirstChild("Level0World")
		local annex = world and world:FindFirstChild("Annex")
		local hall = annex and annex:FindFirstChild("NullHall")
		if hall and hall:GetAttribute("QuietHall") then
			local cf, size = hall:GetBoundingBox()
			quietBox = { cf = cf, half = size / 2 }
		end
	end
	local target = 1
	if quietBox then
		local p = quietBox.cf:PointToObjectSpace(myPosition())
		if math.abs(p.X) <= quietBox.half.X and math.abs(p.Y) <= quietBox.half.Y and math.abs(p.Z) <= quietBox.half.Z then
			target = 1 - clamp((p.Z + quietBox.half.Z - 6) / 30, 0, 1) -- gone a third of the way in
		end
	end
	quiet = approach(quiet, target, 2.2, dt)
end

local function longBlackout()
	return myPosition().Y < 38 and not player:GetAttribute("SecretRoom")
		and (level0:GetAttribute("LongBlackoutUntil") or 0) > serverNow()
end

local function updateBlackout(dt, now)
	local power, dark = 1, 0
	local t, length, start = blackoutPhase()
	if longBlackout() then
		power, dark = 0, 1
	elseif t then
		if t < 1.4 then
			-- the tubes stutter, then die with a thump
			if now >= nextStutter then
				nextStutter = now + rng:NextNumber(0.05, 0.16)
				local wasOn = stutterOn
				stutterOn = rng:NextNumber() < 0.7 - t * 0.45
				if wasOn and not stutterOn then
					oneShot("Flicker", SoundService, { Volume = 0.35, PlaybackSpeed = rng:NextNumber(0.8, 1.2) })
				end
			end
			power = if stutterOn and t < 1.15 then 1 else 0.05
			dark = t / 1.4
			if t > 1.1 and powerDownFor ~= start then
				powerDownFor = start
				oneShot("PowerDown", SoundService, { Volume = 1.1 })
			end
		elseif t > length - 1.8 then
			-- power fights its way back
			local k = (t - (length - 1.8)) / 1.8
			if now >= nextStutter then
				nextStutter = now + rng:NextNumber(0.06, 0.2)
				stutterOn = rng:NextNumber() < 0.2 + k * 0.8
			end
			power = if stutterOn then 1 else 0
			dark = 1 - k
			if powerUpFor ~= start then
				powerUpFor = start
				oneShot("LightSwitch", SoundService, { Volume = 0.7 })
			end
		else
			power, dark = 0, 1
		end
	else
		stutterOn = true
	end
	if player:GetAttribute("ReducedEffects") then power = 1 - math.clamp(dark, 0, 1) end
	Lights.setPower(power)

	darkness = approach(darkness, dark, 7, dt)
	if math.abs(darkness - writtenDarkness) > 0.002 then
		writtenDarkness = if darkness < 0.002 then 0 else darkness
		local d = writtenDarkness
		Lighting.Ambient = lightingBase.Ambient:Lerp(DARK_AMBIENT, d)
		Lighting.OutdoorAmbient = lightingBase.OutdoorAmbient:Lerp(DARK_AMBIENT, d)
		Lighting.EnvironmentDiffuseScale = lightingBase.EnvironmentDiffuseScale * (1 - d)
		Lighting.EnvironmentSpecularScale = lightingBase.EnvironmentSpecularScale * (1 - d)
	end
	-- the fluorescent hum lives and dies with the tubes (and stops dead during a "silence" event)
	local silent = (level0:GetAttribute("EventSilence") or 0) > serverNow()
	updateQuiet(dt)
	local humLevel = (if power >= 1 and not silent then 1 - darkness else 0) * quiet
	for _, hum in hums do
		hum.sound.Volume = hum.volume * humLevel
	end
end

-- Now and then a tube near you stutters (more often as sanity drops).
local nextAmbientFlicker = os.clock() + rng:NextNumber(12, 30)
local function updateAmbientFlicker(now)
	if player:GetAttribute("ReducedEffects") or now < nextAmbientFlicker or not Lights.ready then
		return
	end
	local calm = (level0:GetAttribute("Sanity") or 100) / 100
	nextAmbientFlicker = now + rng:NextNumber(14, 38) * (0.3 + 0.7 * calm)
	if Lights.power < 1 then
		return
	end
	local near = Lights.near(myPosition(), 50)
	local pick = near[rng:NextInteger(1, math.max(#near, 1))]
	if not pick or pick.pinned then
		return
	end
	local group = {}
	for _, entry in Lights.near(pick.position, 7) do
		if not entry.pinned then
			table.insert(group, entry)
		end
	end
	local host = pick.part or (pick.light and pick.light.Parent)
	if host then
		oneShot("Flicker", host, { Volume = 0.7, RollOffMaxDistance = 60 })
	end
	task.spawn(function()
		for _ = 1, rng:NextInteger(2, 6) do
			for _, entry in group do
				Lights.setOverride(entry, 0.05)
			end
			task.wait(rng:NextNumber(0.04, 0.16))
			for _, entry in group do
				Lights.setOverride(entry, 1)
			end
			task.wait(rng:NextNumber(0.05, 0.35))
		end
	end)
end

----------------------------------------------------------------------
-- The exit door
----------------------------------------------------------------------

local OPEN_ANGLE = math.rad(92)
local exitDoors = {} -- [model] = door; Level0Director tags every exit door in the level "Level0Exit"

-- The exit circuit has power once the main breaker is thrown (ReplicatedStorage.Level0's ExitState).
local function exitPowered()
	local state = level0:GetAttribute("ExitState")
	return state ~= nil and state ~= "SEALED"
end

local function addExitDoor(model)
	if exitDoors[model] or not model:IsA("Model") then
		return
	end
	local leaf = model:WaitForChild("DoorLeaf", 10)
	local void = model:WaitForChild("Void", 10)
	if not leaf or not void or exitDoors[model] then
		return
	end
	local panel = leaf:FindFirstChild("Panel")
	local glowPart = model:FindFirstChild("VoidGlow")
	local face = model:FindFirstChild("SignFace")
	local door = {
		model = model,
		leaf = leaf,
		closed = leaf:GetPivot(),
		angle = 0,
		peak = 0,
		stage = -1,
		void = void,
		smoke = void:FindFirstChild("Smoke"),
		drone = void:FindFirstChild("Drone"),
		whispers = void:FindFirstChild("Whispers"),
		glow = glowPart and glowPart:FindFirstChildOfClass("PointLight"),
		creak = panel and panel:FindFirstChild("DoorCreak"),
		slam = panel and panel:FindFirstChild("Slam"),
		letters = {},
		signLights = {},
		buzz = face and face:FindFirstChild("Buzz"),
		buzzVolume = 0,
		nextSignFlicker = os.clock() + rng:NextNumber(3, 8),
		signOffUntil = 0,
	}
	if door.buzz then
		door.buzzVolume = door.buzz.Volume
	end
	local function addLights(parent)
		for _, l in parent:GetChildren() do
			if l:IsA("Light") then
				table.insert(door.signLights, { light = l, brightness = l.Brightness })
			end
		end
	end
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") and p:GetAttribute("SignLetter") then
			table.insert(door.letters, { part = p, color = p.Color })
			addLights(p)
		end
	end
	if face then
		addLights(face)
	end
	local hingeRotation = door.closed - door.closed.Position
	door.pose = function(angle)
		leaf:PivotTo(CFrame.new(door.closed.Position) * CFrame.Angles(0, -angle, 0) * hingeRotation)
	end
	exitDoors[model] = door
end

do
	local tags = game:GetService("CollectionService")
	tags:GetInstanceAddedSignal("Level0Exit"):Connect(function(model)
		task.spawn(addExitDoor, model)
	end)
	for _, model in tags:GetTagged("Level0Exit") do
		task.spawn(addExitDoor, model)
	end
end

-- The tube nearest the door is dying.
task.spawn(function()
	while not Lights.ready do
		task.wait(0.5)
	end
	local dying = {}
	for _, entry in Lights.entries do
		local p = entry.position
		if p.X > 158 and p.X < 232 and p.Z > 286 and p.Z < 308 then
			entry.pinned = true
			table.insert(dying, entry)
		end
	end
	if #dying == 0 then
		return
	end
	local host = dying[1].part or (dying[1].light and dying[1].light.Parent)
	local tubeLevel = 1
	local function applyTubeLevel()
		local level = if player:GetAttribute("ReducedEffects") then 0.45 else tubeLevel
		for _, entry in dying do
			Lights.setOverride(entry, level)
		end
	end
	player:GetAttributeChangedSignal("ReducedEffects"):Connect(applyTubeLevel)
	while true do
		-- mostly on, dropping out in bursts; now and then it gives up for a few seconds
		local off = if rng:NextNumber() < 0.15 then rng:NextNumber(1.5, 4) else rng:NextNumber(0.04, 0.2)
		tubeLevel = 0.04
		applyTubeLevel()
		if host and off < 0.3 and rng:NextNumber() < 0.5 then
			oneShot("Flicker", host, { Volume = 0.5, RollOffMaxDistance = 45 })
		end
		task.wait(off)
		tubeLevel = 1
		applyTubeLevel()
		task.wait(if rng:NextNumber() < 0.6 then rng:NextNumber(0.05, 0.4) else rng:NextNumber(1, 4))
	end
end)

local exitHaze = 0
local function updateExit(dt, now)
	local powered = exitPowered()
	local serverTime = serverNow()
	local position = myPosition()
	local haze = 0
	for model, door in exitDoors do
		if not model.Parent then
			exitDoors[model] = nil
			continue
		end
		-- Where the leaf should be. The release motor drags it open over MotorLength seconds of
		-- server time, so everyone (and anyone who joins late) sees the same door; DoorOpen means
		-- it has let go completely.
		local target, stage = 0, -1
		local motorStart, motorLength = model:GetAttribute("MotorStart"), model:GetAttribute("MotorLength")
		if model:GetAttribute("DoorOpen") == true then
			target = OPEN_ANGLE
		elseif typeof(motorStart) == "number" and typeof(motorLength) == "number" and motorLength > 0 then
			local p = clamp((serverTime - motorStart) / motorLength, 0, 1)
			if p < 0.16 then
				target = OPEN_ANGLE * 0.014 * math.abs(math.noise(now * 9, 4.2)) -- shuddering against the latch
			elseif p < 0.84 then
				local q = (p - 0.16) / 0.68 * 7
				stage = math.floor(q)
				target = OPEN_ANGLE * (0.02 + 0.5 * (stage + clamp((q % 1) * 3, 0, 1)) / 7) -- drags, catches, drags
			else
				local q = (p - 0.84) / 0.16
				stage = 8
				target = OPEN_ANGLE * (0.52 + 0.48 * q * q)
			end
		end
		if stage ~= door.stage then
			door.stage = stage
			if stage >= 0 and door.creak then
				door.creak.PlaybackSpeed = rng:NextNumber(0.8, 1.05)
				door.creak:Play()
			end
		end
		if door.angle ~= target then
			local step = (if target > door.angle then OPEN_ANGLE / 2.4 else OPEN_ANGLE / 1.1) * dt
			if door.angle < target then
				door.angle = math.min(target, door.angle + step)
			else
				door.angle = math.max(target, door.angle - step)
				if door.angle == 0 and door.peak > 0.3 and door.slam then
					door.slam.Volume = 0.6
					door.slam:Play()
				end
			end
			door.peak = if door.angle == 0 then 0 else math.max(door.peak, door.angle)
			door.pose(door.angle)
		end
		local openness = door.angle / OPEN_ANGLE

		-- the dark behind it breathes out
		if door.smoke then
			door.smoke.Enabled = openness > 0.35
		end
		if door.drone then
			door.drone.Volume = 0.8 * openness
		end
		if door.whispers then
			door.whispers.Volume = 0.5 * openness
		end
		if door.glow then
			door.glow.Brightness = openness * (0.7 + 0.6 * math.noise(now * 2.3, 3.3) + 0.3)
		end

		-- The sign: dead until the power is back, then it buzzes and stutters. Blackouts kill it
		-- like every other light, except for the moment the server pulses it (SignPulse).
		local pulse = model:GetAttribute("SignPulse")
		local pulsing = typeof(pulse) == "number" and serverTime >= pulse and serverTime - pulse < 2.8
		local lit = powered and Lights.power > 0.5
		if now >= door.nextSignFlicker then
			door.nextSignFlicker = now + rng:NextNumber(3, 11)
			door.signOffUntil = now + rng:NextNumber(0.06, 0.45)
		end
		local signOn
		if pulsing then
			signOn = (serverTime - pulse) % 0.95 < 0.62 -- three slow pulses in the dark
		else
			signOn = lit and (player:GetAttribute("ReducedEffects") == true or now >= door.signOffUntil or (now * 23) % 1 < 0.3)
		end
		if signOn ~= door.signOn then
			door.signOn = signOn
			for _, letter in door.letters do
				letter.part.Material = if signOn then Enum.Material.Neon else Enum.Material.SmoothPlastic
				letter.part.Color = if signOn then letter.color else letter.color:Lerp(Color3.new(0.08, 0.02, 0.02), 0.7)
			end
			for _, l in door.signLights do
				l.light.Brightness = if signOn then l.brightness else l.brightness * 0.05
			end
			if door.buzz then
				door.buzz.PlaybackSpeed = if signOn then 0.92 else 0.7
			end
		end
		local buzzing = lit or pulsing
		if door.buzz and buzzing ~= door.buzzing then
			door.buzzing = buzzing
			door.buzz.Volume = if buzzing then door.buzzVolume else 0
		end

		-- the picture gets uneasy near a door
		local dist = (position - door.void.Position).Magnitude
		haze = math.max(haze, clamp((45 - dist) / 35, 0, 1) * (0.04 + 0.12 * openness))
	end
	exitHaze = haze
end

----------------------------------------------------------------------
-- Exit transition (everyone sees it; then the server teleports the whole group)
----------------------------------------------------------------------

local transition = nil

local function runExitTransition(by)
	if transition then
		return
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "Level0Exit"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 60
	local black = Instance.new("Frame")
	black.BorderSizePixel = 0
	black.BackgroundColor3 = Color3.new(0, 0, 0)
	black.BackgroundTransparency = 1
	black.Size = UDim2.fromScale(1, 1)
	black.Parent = gui
	local static = Instance.new("ImageLabel")
	static.Image = STATIC_IMAGE
	static.ScaleType = Enum.ScaleType.Tile
	static.TileSize = UDim2.fromOffset(256, 96)
	static.Size = UDim2.new(1, 256, 1, 96)
	static.BackgroundTransparency = 1
	static.ImageTransparency = 1
	static.ZIndex = 2
	static.Parent = gui
	local title = osdText(gui, Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.45), UDim2.fromScale(0.6, 0.075), Enum.TextXAlignment.Center)
	local sub = osdText(gui, Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.53), UDim2.fromScale(0.7, 0.034), Enum.TextXAlignment.Center)
	osdAlpha(sub, 0)
	gui.Parent = playerGui

	local state = { gui = gui, black = black, static = static, title = title, sub = sub, failed = false }
	transition = state
	local shake = RunService.RenderStepped:Connect(function()
		static.Visible = not player:GetAttribute("ReducedEffects")
		if not static.Visible then return end
		static.Position = UDim2.fromOffset(-rng:NextInteger(0, 255), -rng:NextInteger(0, 95))
	end)
	state.connection = shake

	workspace.CurrentCamera:SetAttribute("VHSGlitch", os.clock())
	oneShot("MetalBoom", SoundService, { Volume = 1 })
	exitFade = 0
	task.spawn(function()
		for k = 1, 15 do
			if state.failed then
				return
			end
			black.BackgroundTransparency = 1 - k / 15
			static.ImageTransparency = 1 - 0.75 * k / 15
			task.wait(1 / 30)
		end
		setOsd(title, "\u{25A0} STOP")
		static.ImageTransparency = 0.55
		task.wait(0.9)
		if state.failed then
			return
		end
		static.ImageTransparency = 0.88
		local who = if by == player.DisplayName then "YOU STEPPED THROUGH THE DOOR" else string.upper(tostring(by)) .. " FOUND THE EXIT"
		setOsd(sub, who)
		osdAlpha(sub, 1)
		task.wait(1.1)
		if state.failed then
			return
		end
		setOsd(title, "LEVEL 1")
		setOsd(sub, "LOADING TAPE 2 ...")
		pcall(function()
			TeleportService:SetTeleportGui(gui:Clone())
		end)
		local dots = 0
		while transition == state and not state.failed do
			dots = (dots + 1) % 4
			setOsd(sub, "LOADING TAPE 2 " .. string.rep(".", dots))
			task.wait(0.4)
		end
	end)
end

local function failExitTransition()
	local state = transition
	if not state then
		return
	end
	state.failed = true
	setOsd(state.title, "TRACKING ERROR")
	local reason = level0:GetAttribute("ExitError")
	setOsd(state.sub, if reason == "Studio" then "(teleports only work in the published game, not in Studio)" else "the door won't let you through. try again.")
	osdAlpha(state.sub, 1)
	task.delay(3.2, function()
		for k = 1, 20 do
			state.black.BackgroundTransparency = k / 20
			state.static.ImageTransparency = 0.88 + 0.12 * k / 20
			osdAlpha(state.title, 1 - k / 20)
			osdAlpha(state.sub, 1 - k / 20)
			task.wait(0.03)
		end
		state.connection:Disconnect()
		state.gui:Destroy()
		if transition == state then
			transition = nil
		end
		exitFade = 1
	end)
end

level0:GetAttributeChangedSignal("ExitAt"):Connect(function()
	local at = level0:GetAttribute("ExitAt")
	if typeof(at) == "number" and serverNow() - at < 6 then
		runExitTransition(level0:GetAttribute("ExitBy") or "SOMEONE")
	end
end)
level0:GetAttributeChangedSignal("ExitFailed"):Connect(function()
	local at = level0:GetAttribute("ExitFailed")
	if typeof(at) == "number" and serverNow() - at < 6 then
		failExitTransition()
	end
end)

----------------------------------------------------------------------
-- Sanity: the meter, and what low sanity does to you
----------------------------------------------------------------------

local meter = Instance.new("Frame")
meter.Name = "SanityMeter"
meter.BackgroundTransparency = 1
meter.Position = UDim2.fromScale(0.085, 0.112)
meter.Size = UDim2.fromScale(0.3, 0.036)
meter.ZIndex = 5
meter.Parent = picture
local sanityLabel = osdText(meter, Vector2.zero, UDim2.fromScale(0, 0), UDim2.fromScale(0.34, 1), Enum.TextXAlignment.Left)
setOsd(sanityLabel, "SANITY")
local segmentRow = Instance.new("Frame")
segmentRow.BackgroundTransparency = 1
segmentRow.Position = UDim2.fromScale(0.36, 0.2)
segmentRow.Size = UDim2.fromScale(0.44, 0.6)
segmentRow.ZIndex = 5
segmentRow.Parent = meter
local segments = {}
for i = 1, 10 do
	local seg = Instance.new("Frame")
	seg.BorderSizePixel = 0
	seg.BackgroundColor3 = OSD
	seg.Position = UDim2.fromScale((i - 1) / 10, 0)
	seg.Size = UDim2.new(0.1, -2, 1, 0)
	seg.ZIndex = 6
	seg.Parent = segmentRow
	segments[i] = seg
end
local percentLabel = osdText(meter, Vector2.new(1, 0), UDim2.fromScale(1, 0), UDim2.fromScale(0.18, 1), Enum.TextXAlignment.Right)
local popup = osdText(picture, Vector2.zero, UDim2.fromScale(0.39, 0.112), UDim2.fromScale(0.1, 0.036), Enum.TextXAlignment.Left)
osdAlpha(popup, 0)
local popupStart = nil
level0:GetAttributeChangedSignal("LastRestore"):Connect(function()
	local at = level0:GetAttribute("LastRestore")
	if typeof(at) == "number" and serverNow() - at < 5 then
		popupStart = os.clock()
		setOsd(popup, "+" .. tostring(level0:GetAttribute("LastRestoreAmount") or Config.AlmondWaterRestore), Color3.fromRGB(190, 255, 200))
	end
end)

local GLITCH_NAMES = { "S4N1TY", "5ANITY", "SAN?TY", "INSANE", "HELP ME" }
local nameGlitchUntil, nameGlitch = 0, "SANITY"
local shownSanity = level0:GetAttribute("Sanity") or 100

local grade = Instance.new("ColorCorrectionEffect")
grade.Name = "SanityGrade"
local blur = Instance.new("BlurEffect")
blur.Name = "SanityBlur"
blur.Size = 0
local rumble = newSound("Rumble", SoundService, { Name = "SanityRumble", Volume = 0, Looped = true })
local heartbeat = newSound("Heartbeat", SoundService, { Name = "SanityHeartbeat", Volume = 0, Looped = true })
if rumble then
	rumble:Play()
end
if heartbeat then
	heartbeat:Play()
end
local tooLongShown = false

local function updateSanity(dt, now, camera)
	local actual = level0:GetAttribute("Sanity") or 100
	shownSanity = approach(shownSanity, actual, 3, dt)
	local insanity = 1 - shownSanity / 100

	local color = if shownSanity > 55 then OSD elseif shownSanity > 25 then AMBER else RED
	local blinkOff = not player:GetAttribute("ReducedEffects") and shownSanity <= 15 and (now % 0.8) > 0.55
	for i, seg in segments do
		local fill = clamp(shownSanity / 10 - (i - 1), 0, 1)
		seg.BackgroundColor3 = color
		seg.BackgroundTransparency = if blinkOff then 0.86 else 0.86 - 0.81 * fill
	end
	setOsd(percentLabel, string.format("%d%%", math.floor(shownSanity + 0.5)), color)
	if now >= nameGlitchUntil then
		nameGlitch = "SANITY"
		if insanity > 0.6 and rng:NextNumber() < (insanity - 0.6) * 0.012 then
			nameGlitch = GLITCH_NAMES[rng:NextInteger(1, #GLITCH_NAMES)]
			nameGlitchUntil = now + rng:NextNumber(0.12, 0.3)
		end
	end
	setOsd(sanityLabel, nameGlitch, color)

	if popupStart then
		local k = (now - popupStart) / 1.8
		if k >= 1 then
			popupStart = nil
			osdAlpha(popup, 0)
		else
			osdAlpha(popup, 1 - k * k)
			popup.holder.Position = UDim2.fromScale(0.39, 0.112 - 0.03 * k)
		end
	end

	-- the camcorder and the picture
	camera:SetAttribute("VHSSanity", insanity)
	camera:SetAttribute("VHSAmbient", clamp((insanity - 0.45) / 0.55, 0, 1) * 0.2 + exitHaze)
	if grade.Parent ~= camera then
		grade.Parent = camera
		blur.Parent = camera
	end
	local pulse = 0
	if not player:GetAttribute("ReducedEffects") and insanity > 0.75 then
		pulse = (math.sin(now * 2.1) * 0.5 + 0.5) ^ 2 * (insanity - 0.75) * 4
	end
	grade.Saturation = -0.42 * insanity ^ 1.6
	grade.Contrast = 0.14 * insanity ^ 2
	grade.Brightness = -0.045 * pulse
	grade.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(255, 220, 210), clamp((insanity - 0.5) * 2, 0, 1))
	blur.Size = pulse * 2.4

	local living = alive()
	if rumble then
		rumble.Volume = approach(rumble.Volume, if living then clamp((insanity - 0.45) / 0.55, 0, 1) * 0.4 else 0, 1.5, dt)
	end
	if heartbeat then
		local fear = clamp((insanity - 0.7) / 0.3, 0, 1)
		heartbeat.Volume = approach(heartbeat.Volume, if living then fear * 0.6 else 0, 2, dt)
		heartbeat.PlaybackSpeed = 1 + 0.3 * fear
	end

	-- the moment the five minutes are up and the mind starts slipping
	if not tooLongShown then
		local start = level0:GetAttribute("LevelStart")
		if typeof(start) == "number" and serverNow() - start >= Config.HallucinationDelay and actual < Config.HallucinationSanity then
			tooLongShown = true
			camera:SetAttribute("VHSGlitch", now)
			showMessage("YOU HAVE BEEN HERE TOO LONG", nil, 2.5)
		end
	end
end

local function updateMusic(dt, camera)
	if not music then
		return
	end
	local interference = camera:GetAttribute("VHSInterference") or 0
	local duck = 1 - 0.92 * clamp(interference * 1.6, 0, 1)
	if not alive() then
		duck *= 0.2
	end
	duck *= (1 - 0.55 * darkness) * (0.25 + 0.75 * quiet)
	if longBlackout() or (level0:GetAttribute("EventSilence") or 0) > serverNow() then
		duck = 0
	end
	local target = Config.MusicVolume * duck * exitFade
	musicVolume = approach(musicVolume, target, if target < musicVolume then 4 else 0.8, dt)
	music.Volume = musicVolume
end

----------------------------------------------------------------------
-- Lives (LivesService owns the numbers; this only shows them)
----------------------------------------------------------------------

local livesMeter = Instance.new("Frame")
livesMeter.Name = "LivesMeter"
livesMeter.BackgroundTransparency = 1
livesMeter.Position = UDim2.fromScale(0.085, 0.152)
livesMeter.Size = UDim2.fromScale(0.3, 0.032)
livesMeter.ZIndex = 5
livesMeter.Parent = picture
local livesLabel = osdText(livesMeter, Vector2.zero, UDim2.fromScale(0, 0), UDim2.fromScale(0.34, 1), Enum.TextXAlignment.Left)
setOsd(livesLabel, "LIVES")
local cellRow = Instance.new("Frame")
cellRow.BackgroundTransparency = 1
cellRow.Position = UDim2.fromScale(0.36, 0.22)
cellRow.Size = UDim2.fromScale(0.44, 0.56)
cellRow.ZIndex = 5
cellRow.Parent = livesMeter
local livesCount = osdText(livesMeter, Vector2.new(1, 0), UDim2.fromScale(1, 0), UDim2.fromScale(0.18, 1), Enum.TextXAlignment.Right)
local livesPopup = osdText(picture, Vector2.zero, UDim2.fromScale(0.39, 0.152), UDim2.fromScale(0.1, 0.032), Enum.TextXAlignment.Left)
osdAlpha(livesPopup, 0)

local cells = {}
local function buildCells(count)
	for _, cell in cells do
		cell.frame:Destroy()
	end
	table.clear(cells)
	for i = 1, count do
		local frame = Instance.new("Frame")
		frame.BorderSizePixel = 0
		frame.BackgroundColor3 = OSD
		frame.Position = UDim2.fromScale((i - 1) / count, 0)
		frame.Size = UDim2.new(1 / count, -3, 1, 0)
		frame.ZIndex = 6
		frame.Parent = cellRow
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 1
		stroke.Color = OSD
		stroke.Transparency = 0.45
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Parent = frame
		cells[i] = { frame = frame, stroke = stroke }
	end
end

local shownLives = nil
local livesPopupStart = nil
local livesFlashUntil = 0

local function updateLives(now)
	local maxLives = player:GetAttribute("MaxLives") or Config.MaxLives or 8
	local lives = player:GetAttribute("Lives")
	if typeof(lives) ~= "number" then
		livesMeter.Visible = false
		return
	end
	livesMeter.Visible = true
	if #cells ~= maxLives then
		buildCells(maxLives)
	end
	if shownLives and lives ~= shownLives then
		livesPopupStart = now
		if lives < shownLives then
			livesFlashUntil = now + 1.4
			setOsd(livesPopup, tostring(lives - shownLives), RED)
		else
			setOsd(livesPopup, "+" .. tostring(lives - shownLives), Color3.fromRGB(190, 255, 200))
		end
	end
	shownLives = lives
	local color = if lives > 4 then OSD elseif lives > 2 then AMBER else RED
	local flashing = now < livesFlashUntil and (now * 8) % 1 < 0.5
	local blink = lives == 1 and (now % 1) > 0.6
	for i, cell in cells do
		local filled = i <= lives
		cell.frame.BackgroundColor3 = color
		cell.stroke.Color = color
		cell.frame.BackgroundTransparency = if filled and not blink then (if flashing then 0.6 else 0.08) else 1
	end
	setOsd(livesCount, "x" .. tostring(lives), color)
	setOsd(livesLabel, "LIVES", color)
	if livesPopupStart then
		local k = (now - livesPopupStart) / 1.8
		if k >= 1 then
			livesPopupStart = nil
			osdAlpha(livesPopup, 0)
		else
			osdAlpha(livesPopup, 1 - k * k)
			livesPopup.holder.Position = UDim2.fromScale(0.39, 0.152 - 0.03 * k)
		end
	end
end

-- "N LIVES LEFT" when you come back.
local spawnCount = 0
player.CharacterAdded:Connect(function()
	spawnCount += 1
	if spawnCount <= 1 then
		return
	end
	task.delay(1.6, function()
		local lives = player:GetAttribute("Lives")
		if typeof(lives) ~= "number" or lives <= 0 then
			return
		end
		local maxLives = player:GetAttribute("MaxLives") or 8
		if lives >= maxLives then
			return
		end
		if lives == 1 then
			notice("LAST LIFE", "don't let it see you", 3)
		else
			notice(string.format("%d LIVES LEFT", lives), "the tape rewinds. it is still out there.", 3)
		end
	end)
end)

----------------------------------------------------------------------
-- Spectating (no lives left) and the end of the tape (everyone caught)
----------------------------------------------------------------------

local spectateGui = Instance.new("ScreenGui")
spectateGui.Name = "Level0Spectate"
spectateGui.IgnoreGuiInset = true
spectateGui.ResetOnSpawn = false
spectateGui.DisplayOrder = 45
spectateGui.Enabled = false
spectateGui.Parent = playerGui
local specTitle = osdText(spectateGui, Vector2.new(0.5, 0), UDim2.fromScale(0.5, 0.16), UDim2.fromScale(0.5, 0.05), Enum.TextXAlignment.Center)
setOsd(specTitle, "NO LIVES LEFT", RED)
local specName = osdText(spectateGui, Vector2.new(0.5, 1), UDim2.fromScale(0.5, 0.86), UDim2.fromScale(0.5, 0.04), Enum.TextXAlignment.Center)
local specHint = osdText(spectateGui, Vector2.new(0.5, 1), UDim2.fromScale(0.5, 0.9), UDim2.fromScale(0.5, 0.026), Enum.TextXAlignment.Center)
setOsd(specHint, "Q / E  switch tape")
local function arrowButton(text, x)
	local b = Instance.new("TextButton")
	b.AnchorPoint = Vector2.new(0.5, 1)
	b.Position = UDim2.fromScale(x, 0.865)
	b.Size = UDim2.fromOffset(56, 56)
	b.BackgroundColor3 = Color3.new(0, 0, 0)
	b.BackgroundTransparency = 0.45
	b.FontFace = FONT
	b.Text = text
	b.TextScaled = true
	b.TextColor3 = OSD
	b.AutoButtonColor = true
	b.ZIndex = 7
	b.Parent = spectateGui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = b
	local stroke = Instance.new("UIStroke")
	stroke.Color = OSD
	stroke.Transparency = 0.4
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = b
	return b
end
local prevButton = arrowButton("<", 0.22)
local nextButton = arrowButton(">", 0.78)

local spectateIndex = 1
local spectating = false
local savedCamera = nil

local function spectateTargets()
	local list = {}
	for _, p in Players:GetPlayers() do
		if p ~= player then
			local c = p.Character
			local h = c and c:FindFirstChildOfClass("Humanoid")
			if h and h.Health > 0 and c:FindFirstChild("HumanoidRootPart") then
				table.insert(list, { player = p, humanoid = h })
			end
		end
	end
	table.sort(list, function(a, b)
		return a.player.UserId < b.player.UserId
	end)
	return list
end

local function cycle(step)
	spectateIndex += step
end
prevButton.Activated:Connect(function()
	cycle(-1)
end)
nextButton.Activated:Connect(function()
	cycle(1)
end)
game:GetService("UserInputService").InputBegan:Connect(function(input, processed)
	if processed or not spectating then
		return
	end
	if input.KeyCode == Enum.KeyCode.Q or input.KeyCode == Enum.KeyCode.ButtonL1 then
		cycle(-1)
	elseif input.KeyCode == Enum.KeyCode.E or input.KeyCode == Enum.KeyCode.ButtonR1 then
		cycle(1)
	end
end)

local function stopSpectating()
	if not spectating then
		return
	end
	spectating = false
	spectateGui.Enabled = false
	if savedCamera then
		player.CameraMode = savedCamera.mode
		player.CameraMinZoomDistance = savedCamera.min
		player.CameraMaxZoomDistance = savedCamera.max
		savedCamera = nil
	end
end

local function updateSpectate(camera)
	local want = player:GetAttribute("Spectating") == true and not alive()
		and not playerGui:FindFirstChild("ScrapMonsterDeath")
	if not want then
		stopSpectating()
		return
	end
	if not spectating then
		spectating = true
		spectateGui.Enabled = true
		savedCamera = { mode = player.CameraMode, min = player.CameraMinZoomDistance, max = player.CameraMaxZoomDistance }
		player.CameraMode = Enum.CameraMode.Classic
		player.CameraMaxZoomDistance = 16
		player.CameraMinZoomDistance = 9
		if camera.CameraType == Enum.CameraType.Scriptable then
			camera.CameraType = Enum.CameraType.Custom
		end
	end
	local targets = spectateTargets()
	local touch = game:GetService("UserInputService").TouchEnabled
	prevButton.Visible = #targets > 1
	nextButton.Visible = #targets > 1
	specHint.holder.Visible = #targets > 1 and not touch
	if #targets == 0 then
		setOsd(specName, "NO SIGNAL")
		return
	end
	spectateIndex = ((spectateIndex - 1) % #targets) + 1
	local target = targets[spectateIndex]
	setOsd(specName, "WATCHING " .. string.upper(target.player.DisplayName))
	if camera.CameraSubject ~= target.humanoid then
		camera.CameraType = Enum.CameraType.Custom
		camera.CameraSubject = target.humanoid
	end
end

local overGui = Instance.new("ScreenGui")
overGui.Name = "Level0GameOver"
overGui.IgnoreGuiInset = true
overGui.ResetOnSpawn = false
overGui.DisplayOrder = 58
overGui.Enabled = false
overGui.Parent = playerGui
local overBlack = Instance.new("Frame")
overBlack.BorderSizePixel = 0
overBlack.BackgroundColor3 = Color3.new(0, 0, 0)
overBlack.BackgroundTransparency = 0.15
overBlack.Size = UDim2.fromScale(1, 1)
overBlack.Parent = overGui
local overStatic = Instance.new("ImageLabel")
overStatic.Image = STATIC_IMAGE
overStatic.ScaleType = Enum.ScaleType.Tile
overStatic.TileSize = UDim2.fromOffset(256, 96)
overStatic.Size = UDim2.new(1, 256, 1, 96)
overStatic.BackgroundTransparency = 1
overStatic.ImageTransparency = 0.82
overStatic.ZIndex = 2
overStatic.Parent = overGui
local overTitle = osdText(overGui, Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.44), UDim2.fromScale(0.6, 0.075), Enum.TextXAlignment.Center)
setOsd(overTitle, "\u{25A0} TAPE ENDED", RED)
local overSub = osdText(overGui, Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.52), UDim2.fromScale(0.7, 0.032), Enum.TextXAlignment.Center)
local overCount = osdText(overGui, Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.58), UDim2.fromScale(0.6, 0.028), Enum.TextXAlignment.Center)
setOsd(overSub, "EVERYONE WAS CAUGHT")

do
	local action = Instance.new("TextButton")
	action.Name = "ReturnToDispatch"
	action.AnchorPoint = Vector2.new(.5, .5)
	action.Position = UDim2.fromScale(.5, .69)
	action.Size = UDim2.fromOffset(238, 48)
	action.BackgroundColor3 = Color3.fromRGB(24, 24, 24)
	action.TextColor3, action.FontFace, action.TextSize = OSD, FONT, 19
	action.Modal, action.ZIndex = true, 4
	action.Text = "RETURN TO DISPATCH"
	action.Parent = overGui
	local remote = level0:WaitForChild("Remotes"):WaitForChild("ReturnToDispatch")
	local controls = game:GetService("ContextActionService")
	local function request()
		if not overGui.Enabled or action.Text == "RETURNING..." then return end
		action.Text = "RETURNING..."
		remote:FireServer()
	end
	action.Activated:Connect(request)
	remote.OnClientEvent:Connect(function(status) action.Text = status .. " · RETRY" end)
	overGui:GetPropertyChangedSignal("Enabled"):Connect(function()
		if overGui.Enabled then
			action.Text = "RETURN TO DISPATCH"
			controls:BindAction("Level0ReturnDispatch", function(_, state)
				if state == Enum.UserInputState.Begin then request() end
				return Enum.ContextActionResult.Sink
			end, false, Enum.KeyCode.R, Enum.KeyCode.ButtonY)
			action.Text = "RETURN TO DISPATCH [R/Y]"
		else
			controls:UnbindAction("Level0ReturnDispatch")
		end
	end)
end

local function updateGameOver(now)
	local at = level0:GetAttribute("GameOverAt")
	local active = typeof(at) == "number" and serverNow() - at < (Config.GameOverDelay or 12) + 5
	if overGui.Enabled ~= active then
		overGui.Enabled = active
		if active then
			workspace.CurrentCamera:SetAttribute("VHSGlitch", now)
			oneShot("PowerDown", SoundService, { Volume = 1 })
		end
	end
	if active then
		overStatic.Visible = not player:GetAttribute("ReducedEffects")
		overStatic.Position = UDim2.fromOffset(-rng:NextInteger(0, 255), -rng:NextInteger(0, 95))
		local left = math.max(0, math.ceil((Config.GameOverDelay or 12) - (serverNow() - at)))
		setOsd(overCount, "REWINDING TO THE START  " .. tostring(left))
	end
end

-- The tape was rewound: everyone starts over.
level0:GetAttributeChangedSignal("RestartAt"):Connect(function()
	local at = level0:GetAttribute("RestartAt")
	if typeof(at) == "number" and serverNow() - at < 6 then
		tooLongShown = false
		workspace.CurrentCamera:SetAttribute("VHSRewind", os.clock())
		task.delay(2, function()
			notice("TAPE REWOUND", "everyone has their lives back. the power is out again.", 3.5)
		end)
	end
end)

----------------------------------------------------------------------
-- Notices from the server
----------------------------------------------------------------------

level0:WaitForChild("Remotes"):WaitForChild("Notice").OnClientEvent:Connect(function(kind, title, sub, hold)
	if kind == "OutOfLives" then
		return -- the spectator screen says it
	end
	if typeof(title) ~= "string" then
		return
	end
	if kind == "LifeGained" then
		oneShot("LightSwitch", SoundService, { Volume = 0.5, PlaybackSpeed = 1.3 })
	end
	notice(title, if typeof(sub) == "string" then sub else nil, if typeof(hold) == "number" then hold else 3)
end)

----------------------------------------------------------------------
-- Electrical language
----------------------------------------------------------------------
-- The steady hum means the circuit is fine. A few seconds before the power goes the tubes start
-- to strain: a rising buzz and a few stutters nearby, with a caption for anyone playing muted.

local powerGui = Instance.new("ScreenGui")
powerGui.Name = "Level0PowerCue"
powerGui.IgnoreGuiInset = true
powerGui.ResetOnSpawn = false
powerGui.DisplayOrder = 5
powerGui.Parent = player:WaitForChild("PlayerGui")
local powerCue = Instance.new("TextLabel")
powerCue.Name = "Cue"
powerCue.BackgroundTransparency = 1
powerCue.AnchorPoint = Vector2.new(0.5, 1)
powerCue.Position = UDim2.fromScale(0.5, 0.82)
powerCue.Size = UDim2.fromScale(0.6, 0.03)
powerCue.FontFace = Font.new("rbxasset://fonts/families/Inconsolata.json", Enum.FontWeight.Bold)
powerCue.TextScaled = true
powerCue.TextColor3 = Color3.fromRGB(226, 210, 150)
powerCue.TextStrokeTransparency = 0.6
powerCue.Text = "[the lights start to buzz and strain]"
powerCue.Visible = false
powerCue.Parent = powerGui

local cueToken = 0
local function showCue(text, seconds)
	cueToken += 1
	local mine = cueToken
	powerCue.Text = text
	powerCue.Visible = true
	task.delay(seconds, function()
		if mine == cueToken then
			powerCue.Visible = false
		end
	end)
end

local function strainLights()
	if player:GetAttribute("ReducedEffects") or not Lights.ready or Lights.power < 1 then
		return
	end
	local near = Lights.near(myPosition(), 50)
	local pick = near[rng:NextInteger(1, math.max(#near, 1))]
	if not pick or pick.pinned then
		return
	end
	local group = {}
	for _, entry in Lights.near(pick.position, 7) do
		if not entry.pinned then
			table.insert(group, entry)
		end
	end
	for _ = 1, rng:NextInteger(2, 4) do
		for _, entry in group do
			Lights.setOverride(entry, 0.25)
		end
		task.wait(rng:NextNumber(0.04, 0.12))
		for _, entry in group do
			Lights.setOverride(entry, 1)
		end
		task.wait(rng:NextNumber(0.06, 0.22))
	end
end

local warnedFor = nil
level0:GetAttributeChangedSignal("PowerWarning"):Connect(function()
	local at = level0:GetAttribute("PowerWarning")
	if typeof(at) ~= "number" or at == warnedFor then
		return
	end
	local lead = at - serverNow()
	if lead < 0.5 or lead > 12 or not alive() then
		return
	end
	warnedFor = at
	showCue("[the lights start to buzz and strain]", math.min(lead, 4.5))
	for i = 0, 2 do
		task.delay(lead * i / 3, function()
			if level0:GetAttribute("PowerWarning") == at and serverNow() < at then
				oneShot("Buzz", SoundService, { Volume = 0.14 + 0.12 * i, PlaybackSpeed = 0.82 + i * 0.16 })
				strainLights()
			end
		end)
	end
end)

----------------------------------------------------------------------
-- The building moves while the picture is faded out
----------------------------------------------------------------------
-- Just after the tubes die the picture eases down to black, Level0Shifts rearranges the walls
-- while it's fully dark, and the picture eases back. Nobody ever watches a wall appear, even with
-- a flashlight. It's quiet on purpose: no sound or caption. The camcorder readout stays up.

local shiftCut = Instance.new("ColorCorrectionEffect")
shiftCut.Name = "Level0ShiftCut"
shiftCut.Enabled = false
shiftCut.Parent = Lighting
local FADE_DOWN, FADE_UP, MAX_HOLD = 1.0, 1.6, 3.5 -- seconds; stays black until the server is done
-- A multiply (tint), not a brightness offset: an offset crushes an already dark scene to black in
-- the first moments and pops it back at the end, so the fade would look like a cut.
local function setFade(dark)
	local v = 1 - dark
	shiftCut.TintColor = Color3.new(v, v, v)
end
local function smooth(k)
	k = clamp(k, 0, 1)
	return k * k * (3 - 2 * k)
end
local cutNumber = 0
level0:GetAttributeChangedSignal("LevelStart"):Connect(function()
	cutNumber += 1
	setFade(0)
	shiftCut.Enabled = false
end)
level0:GetAttributeChangedSignal("ShiftCut"):Connect(function()
	local at = level0:GetAttribute("ShiftCut")
	if typeof(at) ~= "number" then
		return
	end
	cutNumber += 1
	local mine = cutNumber
	task.spawn(function()
		shiftCut.Enabled = true
		-- ease down, by the server's clock so a laggy client catches up
		while mine == cutNumber do
			local t = serverNow() - at
			if t >= FADE_DOWN then
				break
			end
			setFade(smooth(t / FADE_DOWN))
			RunService.RenderStepped:Wait()
		end
		if mine ~= cutNumber then
			return
		end
		setFade(1)
		-- hold until the server says the room has finished changing (and a beat for it to arrive)
		while mine == cutNumber and (level0:GetAttribute("ShiftClear") or 0) < at and serverNow() - at < FADE_DOWN + MAX_HOLD do
			RunService.RenderStepped:Wait()
		end
		task.wait(0.25)
		-- ease back up
		local rising = os.clock()
		while mine == cutNumber do
			local k = (os.clock() - rising) / FADE_UP
			if k >= 1 then
				break
			end
			setFade(1 - smooth(k))
			RunService.RenderStepped:Wait()
		end
		if mine == cutNumber then
			setFade(0)
			shiftCut.Enabled = false
		end
	end)
end)

----------------------------------------------------------------------
-- Every frame
----------------------------------------------------------------------

RunService.RenderStepped:Connect(function(dt)
	local now = os.clock()
	local camera = workspace.CurrentCamera
	updateBlackout(dt, now)
	updateAmbientFlicker(now)
	updateExit(dt, now)
	updateSanity(dt, now, camera)
	updateMusic(dt, camera)
	updateLives(now)
	updateSpectate(camera)
	updateGameOver(now)
end)
