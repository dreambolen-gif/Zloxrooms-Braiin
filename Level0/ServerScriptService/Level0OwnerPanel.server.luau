-- Owner control panel. The client UI is only given to the owner, and the server re-checks
-- the owner's UserId on every command, so nobody else can fire these.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local CollectionService = game:GetService("CollectionService")
local OWNER_ID = 441304703
local level0 = ReplicatedStorage:WaitForChild("Level0")
local events = ServerStorage:WaitForChild("Level0Events")
local template = script:WaitForChild("OwnerPanelClient")

local remote = Instance.new("RemoteFunction")
remote.Name = "OwnerCommand"
remote.Parent = ReplicatedStorage:WaitForChild("Level0Entities")

local BEHAVIORS = { passive = true, vanish = true, angel = true, hostile = true }
local SIZES = { normal = true, tall = true, room = true }
local ATMOSPHERE = { PA = true, Silence = true, Wave = true, TimeSkip = true, Observer = true }
local FLAGS = { blackout = "ForceBlackout", longblackout = "ForceLongBlackout", power = "ForcePower", motor = "ForceMotor", mimic = "ForceMimic" }
local counter, lastUse, scrapFrozen = 0, 0, false

local function scrapModels()
	local list = {}
	local folder = workspace:FindFirstChild("Scrap Monster")
	if folder then
		for _, d in folder:GetDescendants() do
			if d:IsA("Model") and d:FindFirstChildOfClass("Humanoid") then table.insert(list, d) end
		end
	end
	return list
end

local commands = {}
function commands.wanderer(player, kind, size, near)
	if kind ~= "clear" and not (BEHAVIORS[kind] and SIZES[size]) then return false, "bad wanderer" end
	local ok, info = ServerStorage.Level0EntityDebug:Invoke(kind, size, player, near == true)
	return ok, tostring(info)
end
function commands.flag(_, name)
	local attr = FLAGS[name]
	if not attr then return false, "bad event" end
	level0:SetAttribute(attr, true)
	return true, name
end
function commands.atmosphere(_, name)
	if not ATMOSPHERE[name] then return false, "bad event" end
	level0:SetAttribute("ForceEvent", name)
	return true, name
end
function commands.hallucination(_, kind)
	if typeof(kind) ~= "string" or not kind:match("^%a+$") or #kind > 30 then return false, "bad kind" end
	counter += 1
	level0:SetAttribute("DebugHallucination", kind .. "#" .. counter)
	return true, kind .. " for everyone"
end
function commands.episode()
	for _, p in Players:GetPlayers() do p:SetAttribute("ForceEpisode", true) end
	return true, "episode"
end
function commands.sanity(_, amount)
	if typeof(amount) ~= "number" or amount ~= amount then return false, "bad amount" end
	events.SanityDelta:Fire(math.clamp(amount, -100, 100))
	return true, "sanity " .. amount
end
function commands.life(player)
	events.GrantLife:Fire(player, "Owner panel")
	return true, "life given"
end
function commands.mimicAttack()
	local n = 0
	for _, m in CollectionService:GetTagged("Mimic") do
		m:SetAttribute("Rush", true)
		n += 1
	end
	return n > 0, n .. " mimic(s) rushing"
end
function commands.freezeScrap()
	scrapFrozen = not scrapFrozen
	for _, m in scrapModels() do m:SetAttribute("AIDisabled", scrapFrozen or nil) end
	return true, if scrapFrozen then "Scrap frozen" else "Scrap active"
end

----------------------------------------------------------------------
-- Director tools: targets, asylum, morphs, invisibility, trolls
----------------------------------------------------------------------
local TweenService = game:GetService("TweenService")
local Entities = ReplicatedStorage:WaitForChild("Level0Entities")
local trollRemote = Entities:WaitForChild("Troll")
local scareRemote = Entities:WaitForChild("Scare")
local actors = workspace:FindFirstChild("Level0Actors") or Instance.new("Folder")
actors.Name = "Level0Actors"
actors.Parent = workspace

local function rootOf(p)
	local ch = p and p.Character
	local h = ch and ch:FindFirstChildOfClass("Humanoid")
	local r = ch and ch:FindFirstChild("HumanoidRootPart")
	if h and r and h.Health > 0 then return r, h, ch end
end

local function targets(owner, spec)
	local list = {}
	for _, p in Players:GetPlayers() do
		if (spec == "ALL" and p ~= owner) or spec == p.Name or (spec == "ME" and p == owner) then table.insert(list, p) end
	end
	if spec == "ALL" and #list == 0 then list = { owner } end
	return list
end

-- The asylum: built once, far outside the map, from the Blender kit.
local ASYLUM = CFrame.new(9000, 300, 0)
local asylumModel, lampLight
local visits = {}
local function buildAsylum()
	if asylumModel and asylumModel.Parent then return asylumModel end
	local kit = ServerStorage:WaitForChild("Level0AsylumKit")
	local m = Instance.new("Model")
	m.Name = "Asylum"
	for _, mesh in kit:GetChildren() do
		local c = mesh:Clone()
		c.CFrame = ASYLUM * CFrame.new(c:GetAttribute("Center"))
		c.CastShadow = true
		c.Anchored = true
		-- furniture collides on its real shape (PreciseConvexDecomposition is set on the kit),
		-- so nobody walks through the chair back, footrest, radiator or bed ends
		local solid = c.Name ~= "AsylumShell" and c.Name ~= "AsylumLamp"
		c.CanCollide, c.CanQuery, c.CanTouch = solid, solid, false
		c.Parent = m
	end
	local function block(size, offset)
		local p = Instance.new("Part")
		p.Anchored, p.Transparency, p.CanCollide, p.CastShadow = true, 1, true, false
		p.Size = size
		p.CFrame = ASYLUM * CFrame.new(offset)
		p.Parent = m
		return p
	end
	block(Vector3.new(36, 1, 28), Vector3.new(0, -0.5, 0))
	block(Vector3.new(36, 1, 28), Vector3.new(0, 14.5, 0))
	block(Vector3.new(1, 14, 28), Vector3.new(-18.5, 7, 0))
	block(Vector3.new(1, 14, 28), Vector3.new(18.5, 7, 0))
	block(Vector3.new(36, 14, 1), Vector3.new(0, 7, -14.5))
	block(Vector3.new(16, 14, 1), Vector3.new(-10.1, 7, 14.5))
	block(Vector3.new(16, 14, 1), Vector3.new(10.1, 7, 14.5))
	block(Vector3.new(4.4, 14, 1), Vector3.new(0, 7, 15.2))
	-- a door to leave through
	local door = ServerStorage.Level0PropKit.L0Door:Clone()
	door.CFrame = ASYLUM * CFrame.new(0, 4.1, 14.15)
	door.Parent = m
	local exit = block(Vector3.new(4, 8.2, 0.4), Vector3.new(0, 4.1, 14.0))
	exit.CanCollide = false
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Leave"
	prompt.ObjectText = "Ward door"
	prompt.HoldDuration = 0.6
	prompt.MaxActivationDistance = 8
	prompt.Parent = exit
	-- light: the surgical lamp, cold moonlight from the windows, a faint fill
	local lampPart = block(Vector3.new(0.4, 0.4, 0.4), Vector3.new(1.8, 10.2, -1.6))
	lampPart.CanCollide = false
	lampLight = Instance.new("SpotLight")
	lampLight.Face = Enum.NormalId.Bottom
	lampLight.Angle = 75
	lampLight.Range = 28
	lampLight.Brightness = 6
	lampLight.Color = Color3.fromRGB(214, 236, 255)
	lampLight.Shadows = true
	lampLight.Parent = lampPart
	for _, x in { -9, 9 } do
		local w = block(Vector3.new(5, 7, 0.2), Vector3.new(x, 7.5, -13.6))
		w.CanCollide = false
		local l = Instance.new("SurfaceLight")
		l.Face = Enum.NormalId.Back
		l.Angle = 70
		l.Range = 22
		l.Brightness = 1.3
		l.Color = Color3.fromRGB(86, 118, 168)
		l.Parent = w
	end
	local fill = block(Vector3.new(0.4, 0.4, 0.4), Vector3.new(0, 9, 4))
	fill.CanCollide = false
	local pl = Instance.new("PointLight")
	pl.Range = 34
	pl.Brightness = 0.7
	pl.Color = Color3.fromRGB(120, 138, 140)
	pl.Shadows = false
	pl.Parent = fill
	local sounds = level0:FindFirstChild("Sounds")
	local music = Instance.new("Sound")
	music.Name = "WardMusic"
	music.SoundId = "rbxassetid://138887479528178"
	music.Looped = true
	music.Volume = 0.85
	music.RollOffMode = Enum.RollOffMode.InverseTapered
	music.RollOffMinDistance = 30
	music.RollOffMaxDistance = 90
	music.Parent = lampPart
	music:Play()
	for name, vol in { AirHum = 0.22, WhisperLoop = 0.12 } do
		local src = sounds and sounds:FindFirstChild(name)
		if src then
			local snd = src:Clone()
			snd.Looped = true
			snd.Volume = vol
			snd.RollOffMaxDistance = 60
			snd.Parent = lampPart
			snd:Play()
		end
	end
	m.Parent = workspace
	asylumModel = m
	prompt.Triggered:Connect(function(p)
		local v = visits[p]
		local r = rootOf(p)
		if r then r.CFrame = if v then v.back else r.CFrame end
		visits[p] = nil
	end)
	task.spawn(function()
		while m.Parent do
			task.wait(math.random() * 3 + 0.4)
			local flick = math.random(2, 5)
			for _ = 1, flick do
				lampLight.Brightness = math.random() < 0.5 and 0.2 or 1.4
				task.wait(0.05 + math.random() * 0.08)
			end
			lampLight.Brightness = 4
		end
	end)
	return m
end

local function sendToAsylum(p)
	local r = rootOf(p)
	if not r then return false end
	buildAsylum()
	if not visits[p] then visits[p] = { back = r.CFrame } end
	visits[p].untilT = os.clock() + 75
	r.CFrame = ASYLUM * CFrame.new(math.random(-6, 6), 3, math.random(4, 9)) * CFrame.Angles(0, math.pi, 0)
	return true
end
local function returnFromAsylum(p)
	local v = visits[p]
	local r = rootOf(p)
	if v and r then r.CFrame = v.back end
	visits[p] = nil
end
task.spawn(function()
	while true do
		task.wait(1)
		for p, v in visits do
			if not p.Parent then visits[p] = nil elseif os.clock() > v.untilT then returnFromAsylum(p) end
		end
	end
end)
Players.PlayerRemoving:Connect(function(p) visits[p] = nil end)

-- The original character remains the sole physics assembly. Clients draw the
-- anchored Wanderer skin from these attributes (see WandererAppearance).
local morph, invisible, lethal, saved = nil, false, false, {}
local activeTransition, activeCharacter, displayMode
local fades = {}

local function visiblePart(d)
	return (d:IsA("BasePart") and d.Name ~= "HumanoidRootPart") or d:IsA("Decal")
end

local function setCharacterHidden(ch, hide, seconds)
	for _, tween in fades do tween:Cancel() end
	table.clear(fades)
	local h = ch:FindFirstChildOfClass("Humanoid")
	if h then
		if hide and displayMode == nil then displayMode = h.DisplayDistanceType end
		h.DisplayDistanceType = if hide then Enum.HumanoidDisplayDistanceType.None else displayMode or h.DisplayDistanceType
	end
	for _, d in ch:GetDescendants() do
		if not visiblePart(d) then continue end
		if hide and saved[d] == nil then saved[d] = d.Transparency end
		if saved[d] == nil then continue end
		local alpha = if hide then 1 else saved[d]
		if seconds and d.Transparency ~= alpha then
			local tween = TweenService:Create(d, TweenInfo.new(seconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), {Transparency = alpha})
			table.insert(fades, tween)
			tween:Play()
		else
			d.Transparency = alpha
		end
	end
	if not hide and not seconds then table.clear(saved); displayMode = nil end
end

local function clearMorph(owner)
	if morph then morph:Destroy(); morph = nil end
	local ch = owner.Character
	if ch then
		setCharacterHidden(ch, invisible)
		ch:SetAttribute("Morphed", nil)
		ch:SetAttribute("WandererKind", nil)
		ch:SetAttribute("MorphStarted", nil)
		ch:SetAttribute("MorphDuration", nil)
		ch:SetAttribute("MorphPhase", nil)
	end
	activeCharacter = nil
end

local function isWanderer(kind)
	return kind == "wanderer" or kind == "tallWanderer"
end

local function transitionWanderer(owner, ch, kind)
	local reverse = kind == "none"
	local duration = if reverse then 1.65 else 3.8
	local token = {}
	activeTransition, activeCharacter = token, ch
	if not reverse then ch:SetAttribute("WandererKind", kind) end
	ch:SetAttribute("MorphStarted", workspace:GetServerTimeNow())
	ch:SetAttribute("MorphDuration", duration)
	ch:SetAttribute("MorphPhase", if reverse then "Reverting" else "Transforming")
	local function valid()
		local h = ch:FindFirstChildOfClass("Humanoid")
		return activeTransition == token and owner.Character == ch and h and h.Health > 0
	end
	task.delay(duration * 0.22, function()
		if valid() then setCharacterHidden(ch, not reverse or invisible, duration * 0.50) end
	end)
	task.delay(duration, function()
		if not valid() then return end
		if reverse then
			clearMorph(owner)
		else
			setCharacterHidden(ch, true)
			ch:SetAttribute("Morphed", kind)
			ch:SetAttribute("MorphPhase", "Wanderer")
		end
		activeTransition = nil
	end)
	return true, if reverse then "returning to human" else "becoming Wanderer"
end
local function weld(a, b)
	local w = Instance.new("WeldConstraint")
	w.Part0, w.Part1 = a, b
	w.Parent = b
end
local function makeMorph(owner, kind)
	local r, _, ch = rootOf(owner)
	if not r then return false, "no character" end
	local floorY = r.Position.Y - 3
	if kind == "scrap" then
		local stander = workspace:FindFirstChild("Scrap Monster") and workspace["Scrap Monster"]:FindFirstChild("Stander")
		local sroot = stander and stander:FindFirstChild("HumanoidRootPart")
		if not sroot then return false, "Scrap model missing" end
		local m = Instance.new("Model")
		m.Name = "OwnerMorph"
		local low = math.huge
		for _, d in stander:GetChildren() do
			if d:IsA("MeshPart") then low = math.min(low, d.Position.Y - d.Size.Y / 2) end
		end
		local lift = sroot.Position.Y - low
		local limbs = { Left = { Arm = "Left Arm", Leg = "Left Leg" }, Right = { Arm = "Right Arm", Leg = "Right Leg" } }
		for _, d in stander:GetChildren() do
			if d:IsA("MeshPart") then
				local c = d:Clone()
				for _, x in c:GetChildren() do if not x:IsA("SurfaceAppearance") then x:Destroy() end end
				c.Anchored, c.CanCollide, c.CanTouch, c.CanQuery, c.Massless = false, false, false, false, true
				local rel = sroot.CFrame:ToObjectSpace(d.CFrame)
				c.CFrame = CFrame.new(r.Position.X, floorY + lift, r.Position.Z) * r.CFrame.Rotation * rel
				local side = if d.Name:find("^Left") then "Left" elseif d.Name:find("^Right") then "Right" else nil
				local limbName = if side and (d.Name:find("Arm") or d.Name:find("Hand")) then limbs[side].Arm elseif side then limbs[side].Leg elseif d.Name == "Head" then "Head" else "Torso"
				local limb = ch:FindFirstChild(limbName) or r
				c.Parent = m
				weld(limb, c)
			end
		end
		m.Parent = actors
		morph = m
	else
		return false, "unknown morph"
	end
	setCharacterHidden(ch, true)
	ch:SetAttribute("Morphed", kind)
	return true, "morphed: " .. kind
end
task.spawn(function()
	local cooldown = {}
	while true do
		task.wait(0.2)
		if (morph and morph.Parent) or (activeCharacter and activeCharacter:GetAttribute("MorphPhase") == "Wanderer") then
			local owner = Players:GetPlayerByUserId(OWNER_ID)
			local r = owner and rootOf(owner)
			if r then
				for _, p in Players:GetPlayers() do
					local pr, ph = rootOf(p)
					if p ~= owner and pr and (pr.Position - r.Position).Magnitude < 6 and os.clock() - (cooldown[p] or 0) > 3 then
						cooldown[p] = os.clock()
						scareRemote:FireClient(p, morph or activeCharacter, "Jumpscare")
						if lethal then task.delay(0.8, function() if ph.Parent then ph.Health = 0 end end) end
					end
				end
			end
		end
	end
end)

function commands.morph(player, kind)
	local r, _, ch = rootOf(player)
	if not r then return false, "no character" end
	if activeTransition then return false, "transformation in progress" end
	if kind ~= "none" and kind ~= "scrap" and not isWanderer(kind) then return false, "unknown morph" end
	if kind == (ch:GetAttribute("Morphed") or "none") then return true, "already in this form" end
	if kind == "none" and isWanderer(ch:GetAttribute("Morphed")) then
		return transitionWanderer(player, ch, kind)
	end
	clearMorph(player)
	if kind == "none" then return true, "morph removed" end
	if isWanderer(kind) then return transitionWanderer(player, ch, kind) end
	return makeMorph(player, kind)
end
function commands.invisible(player)
	local _, _, ch = rootOf(player)
	if not ch then return false, "no character" end
	if activeTransition then return false, "transformation in progress" end
	invisible = not invisible
	setCharacterHidden(ch, invisible or morph ~= nil or activeCharacter ~= nil)
	if morph then
		for _, p in morph:GetDescendants() do
			if p:IsA("BasePart") then p.Transparency = if invisible then 1 else 0 end
		end
		if not invisible then for _, n in { "EyeL", "EyeR", "UpperTeeth", "LowerTeeth" } do local x = morph:FindFirstChild(n); if x then x.Transparency = 0 end end end
	end
	ch:SetAttribute("Hidden", invisible or nil)
	return true, if invisible then "invisible (monsters ignore you)" else "visible"
end
function commands.lethal()
	lethal = not lethal
	return true, if lethal then "morph touch: LETHAL" else "morph touch: scare only"
end

local TROLL_HALLUC = { Knock = true, PhantomDoor = true, LightOut = true, DistantLightsOut = true, Whisper = true, BehindYou = true, Scream = true, Footsteps = true, WallSmile = true, FakeChase = true, FalseBlackout = true, Face = true, Watcher = true, Follower = true, OwnDouble = true, Distortion = true }
local MUSIC = { Music = true, ChaseMusic = true, Drone = true, Heartbeat = true, WhisperLoop = true, EerieBreath = true }
function commands.troll(player, spec, kind, arg)
	if typeof(spec) ~= "string" or typeof(kind) ~= "string" then return false, "bad request" end
	local list = targets(player, spec)
	if #list == 0 then return false, "no target" end
	for _, p in list do
		if kind == "halluc" and TROLL_HALLUC[arg] then
			trollRemote:FireClient(p, "halluc", arg)
		elseif kind == "music" and MUSIC[arg] then
			trollRemote:FireClient(p, "music", arg)
		elseif kind == "stopmusic" then
			trollRemote:FireClient(p, "stopmusic")
		elseif kind == "phantom" then
			p:SetAttribute("PhantomTest", true)
		elseif kind == "phantommaze" then
			p:SetAttribute("PhantomMazeTest", true)
		elseif kind == "weepingrooms" then
			ServerStorage.Level0RareEventsDebug:Invoke("weeping", p)
		elseif kind == "weepingstop" then
			p:SetAttribute("WeepingRoomsStop", true)
		elseif kind == "xmas" then
			ServerStorage.Level0RareEventsDebug:Invoke("xmas", p)
		elseif kind == "xmasreturn" then
			ServerStorage.Level0RareEventsDebug:Invoke("xmasReturn", p)
		elseif kind == "episode" then
			p:SetAttribute("ForceEpisode", true)
		elseif kind == "asylum" then
			sendToAsylum(p)
		elseif kind == "unasylum" then
			returnFromAsylum(p)
		elseif kind == "jumpscare" then
			local r = rootOf(p)
			if r then
				local m = Entities.Wanderer:Clone()
				m:ScaleTo(0.75)
				local front = r.CFrame.LookVector * Vector3.new(1, 0, 1)
				local at = r.Position + front.Unit * 5
				m:PivotTo(CFrame.lookAt(Vector3.new(at.X, r.Position.Y - 3 + m.Body.Size.Y / 2, at.Z), Vector3.new(r.Position.X, r.Position.Y - 3 + m.Body.Size.Y / 2, r.Position.Z)))
				m:SetAttribute("Lunge", true)
				m.Parent = actors
				task.delay(0.1, function() scareRemote:FireClient(p, m, "Jumpscare") end)
				task.delay(1.6, function() m:Destroy() end)
			end
		else
			return false, "unknown troll"
		end
	end
	return true, kind .. (if arg then " " .. arg else "") .. " -> " .. (if #list == 1 then list[1].Name else #list .. " players")
end
local secretRooms = require(ServerStorage:WaitForChild("Level0SecretRooms"))
function commands.secret(player, spec, action)
	if typeof(spec) ~= "string" then return false, "Invalid target" end
	local allowed = { SkylightCourt = true, EmptyOffice = true, random = true, returnToMap = true, door = true }
	if not allowed[action] then return false, "Unknown room action" end
	local list = targets(player, spec)
	if #list == 0 then return false, "No target" end
	local done, detail = 0, "Nothing changed"
	for _, target in list do
		local ok, message
		if action == "returnToMap" then
			ok, message = secretRooms.Return(target)
		elseif action == "door" then
			ok, message = secretRooms.PlaceDoor(target, true)
		else
			ok, message = secretRooms.Enter(target, action, "fall", true)
		end
		if ok then done += 1 end
		detail = message
	end
	return done > 0, if #list == 1 then detail else string.format("%d of %d players", done, #list)
end

function commands.asylumAll(player, action)
	local n = 0
	for p in visits do if action == "return" then returnFromAsylum(p); n += 1 end end
	return true, n .. " returned from the asylum"
end
function commands.players()
	local names = {}
	for _, p in Players:GetPlayers() do table.insert(names, p.Name) end
	return true, table.concat(names, ",")
end

remote.OnServerInvoke = function(player, name, a, b, c)
	if player.UserId ~= OWNER_ID then return false, "denied" end
	if os.clock() - lastUse < 0.12 then return false, "slow down" end
	lastUse = os.clock()
	local fn = typeof(name) == "string" and commands[name]
	if not fn then return false, "unknown" end
	local ok, x, y = pcall(fn, player, a, b, c)
	if not ok then return false, tostring(x):sub(1, 80) end
	return x, y
end

-- The panel script lives inside a ResetOnSpawn=false holder, so dying no longer deletes it and
-- leaves a dead panel stuck on screen. Reload any time from the server console with:
--   game.Players.MustacheSheepp0:SetAttribute("ReloadOwnerPanel", true)
local function give(player, reload)
	if player.UserId ~= OWNER_ID then return end
	local gui = player:WaitForChild("PlayerGui")
	local host = gui:FindFirstChild("OwnerPanelHost")
	if host and not reload then return end
	if host then host:Destroy() end
	local loose = gui:FindFirstChild("OwnerPanelClient")
	if loose then loose:Destroy() end
	host = Instance.new("ScreenGui")
	host.Name = "OwnerPanelHost"
	host.ResetOnSpawn = false
	local c = template:Clone()
	c.Enabled = true
	c.Parent = host
	host.Parent = gui
end
local function watch(player)
	if player.UserId ~= OWNER_ID then return end
	player:GetAttributeChangedSignal("ReloadOwnerPanel"):Connect(function()
		if player:GetAttribute("ReloadOwnerPanel") then
			player:SetAttribute("ReloadOwnerPanel", nil)
			give(player, true)
		end
	end)
	player.CharacterRemoving:Connect(function(ch)
		activeTransition = nil
		activeCharacter = nil
		for _, tween in fades do tween:Cancel() end
		table.clear(fades)
		table.clear(saved)
		displayMode, invisible = nil, false
		if morph then morph:Destroy(); morph = nil end
	end)
	-- belt and braces: if a respawn ever does take the panel, put it back
	player.CharacterAdded:Connect(function()
		task.wait(0.5)
		give(player, false)
	end)
	give(player, false)
end
Players.PlayerAdded:Connect(watch)
for _, p in Players:GetPlayers() do task.spawn(watch, p) end
