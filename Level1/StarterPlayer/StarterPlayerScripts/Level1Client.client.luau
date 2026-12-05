-- Level1Client, V18: what you see and hear of Level1Director and Level1NPCs.
--
-- * FLASHLIGHT: yours once the power has gone out (or you found the one in locker 7).
--   F / gamepad Y / the on-screen TORCH button on mobile. Other people's torches show too.
-- * DEPARTMENTS: a camcorder title when you walk into one, and each has its own habit
--   (frozen: shapes behind the glass; produce: drips and a cart; household: they stare;
--   food court: the music from nowhere; cold storage: your breath, the figure behind the frosted glass;
--   staff hallway: footsteps one corridor over; generator: the hum).
-- * SHOPPERS: starers turn to face you and edge closer when you look away, peekers withdraw,
--   watchers are gone when you walk towards them, glitches twitch, wanderers sometimes aren't there.
-- * BLACKOUT: the outage HUD (key / fuses / lever), glow paint only the dark shows, the TV wall.
-- * DREAMS: fades, the dream spaces' own light and sound, drowsiness.
-- Notes and toasts go through MarketClient (MarketUIBridge) so they look like everything else.

local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local story = ReplicatedStorage:WaitForChild("Story")
local market = ReplicatedStorage:WaitForChild("Market")
local Data = require(market:WaitForChild("Data"))
local soundFolder = story:WaitForChild("Sounds")
local remotes = ReplicatedStorage:WaitForChild("Level1Remotes", 30)
local root = workspace:WaitForChild("Level1", 60)
if not root or not remotes then
	warn("[Level1Client] Level1 or its remotes are missing")
	return
end
local flashRemote = remotes:WaitForChild("Flashlight")

local rng = Random.new()
local F = 3.17
local MONO = Font.new("rbxasset://fonts/families/Inconsolata.json", Enum.FontWeight.Bold)
local OSD = Color3.fromRGB(242, 242, 232)
local AMBER = Color3.fromRGB(255, 176, 64)
local RED = Color3.fromRGB(235, 44, 40)
local QUIET = { Confronting = true, Cutscene = true, Chase = true }

local function serverNow()
	return workspace:GetServerTimeNow()
end
local function phase()
	return story:GetAttribute("Phase") or "Start"
end
local function camera()
	return workspace.CurrentCamera
end
local function myRoot()
	local c = player.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	local r = c and c:FindFirstChild("HumanoidRootPart")
	if h and r and h.Health > 0 then
		return r, h
	end
	return nil
end
local function blackout()
	return market:GetAttribute("StoreBlackout") == true
end
local function listening()
	return (market:GetAttribute("ListeningUntil") or 0) > serverNow()
end
local function inDream()
	return player:GetAttribute("InDimension") ~= nil
end

local bridge = script.Parent:WaitForChild("MarketUIBridge", 20)
local function toast(title, sub, color)
	if bridge then
		bridge:Fire("toast", title, sub or "", color)
	end
end
local function doc(id)
	if bridge then
		bridge:Fire("doc", id)
	end
end
local function rawdoc(d)
	if bridge then
		bridge:Fire("rawdoc", d)
	end
end

local sfx = Instance.new("Folder")
sfx.Name = "Level1ClientFX"
sfx.Parent = workspace
local function play(name, props, at)
	local template = soundFolder:FindFirstChild(name)
	if not template then
		return nil
	end
	local s = template:Clone()
	s.Looped = false
	for k, v in props or {} do
		s[k] = v
	end
	local holder
	if at then
		holder = Instance.new("Attachment")
		holder.WorldPosition = at
		holder.Parent = workspace.Terrain
		s.Parent = holder
	else
		s.Parent = sfx
	end
	s:Play()
	task.delay(math.max(s.TimeLength / math.max(s.PlaybackSpeed, 0.05), 2) + 1, function()
		if holder then
			holder:Destroy()
		else
			s:Destroy()
		end
	end)
	return s
end
local loops = {}
local function loop(key, name, volume, props)
	local s = loops[key]
	if not s then
		local template = soundFolder:FindFirstChild(name)
		if not template then
			return
		end
		s = template:Clone()
		s.Looped = true
		s.Volume = 0
		s.Parent = sfx
		s:Play()
		loops[key] = s
	end
	for k, v in props or {} do
		s[k] = v
	end
	s.Volume = s.Volume + (volume - s.Volume) * 0.08
end

----------------------------------------------------------------------
-- Screen overlay (fades, the outage HUD, department titles)
----------------------------------------------------------------------

local gui = Instance.new("ScreenGui")
gui.Name = "Level1HUD"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 8
gui.Parent = playerGui

local fade = Instance.new("Frame")
fade.Name = "Fade"
fade.Size = UDim2.fromScale(1, 1)
fade.BackgroundColor3 = Color3.new(0, 0, 0)
fade.BackgroundTransparency = 1
fade.ZIndex = 20
fade.Parent = gui
local fadeText = Instance.new("TextLabel")
fadeText.Size = UDim2.new(1, 0, 0, 40)
fadeText.Position = UDim2.fromScale(0, 0.55)
fadeText.BackgroundTransparency = 1
fadeText.FontFace = MONO
fadeText.TextColor3 = OSD
fadeText.TextSize = 22
fadeText.TextTransparency = 1
fadeText.Text = ""
fadeText.ZIndex = 21
fadeText.Parent = fade

local title = Instance.new("TextLabel")
title.Name = "Department"
title.AnchorPoint = Vector2.new(0.5, 0)
title.Position = UDim2.new(0.5, 0, 0, 70)
title.Size = UDim2.new(0.8, 0, 0, 34)
title.BackgroundTransparency = 1
title.FontFace = MONO
title.TextSize = 26
title.TextColor3 = OSD
title.TextStrokeTransparency = 0.6
title.TextTransparency = 1
title.TextStrokeColor3 = Color3.new(0, 0, 0)
title.Text = ""
title.Parent = gui

local hud = Instance.new("Frame")
hud.Name = "Outage"
hud.AnchorPoint = Vector2.new(0, 0.5)
hud.Position = UDim2.new(0, 14, 0.42, 0)
hud.Size = UDim2.fromOffset(300, 120)
hud.BackgroundColor3 = Color3.fromRGB(10, 10, 10)
hud.BackgroundTransparency = 0.45
hud.BorderSizePixel = 0
hud.Visible = false
hud.Parent = gui
local hudText = Instance.new("TextLabel")
hudText.Size = UDim2.new(1, -16, 1, -12)
hudText.Position = UDim2.fromOffset(8, 6)
hudText.BackgroundTransparency = 1
hudText.FontFace = MONO
hudText.TextSize = 16
hudText.TextColor3 = OSD
hudText.TextXAlignment = Enum.TextXAlignment.Left
hudText.TextYAlignment = Enum.TextYAlignment.Top
hudText.TextWrapped = true
hudText.RichText = true
hudText.Parent = hud

local function setFade(target, seconds, text)
	TweenService:Create(fade, TweenInfo.new(seconds), { BackgroundTransparency = 1 - target }):Play()
	if text then
		fadeText.Text = text
	end
	TweenService:Create(fadeText, TweenInfo.new(seconds), { TextTransparency = if target > 0.5 and fadeText.Text ~= "" then 0.1 else 1 }):Play()
end

local lastTitle, titleUntil = nil, 0
local function showTitle(text)
	title.Text = text
	title.TextTransparency = 1
	TweenService:Create(title, TweenInfo.new(0.6), { TextTransparency = 0.05 }):Play()
	titleUntil = os.clock() + 3.2
end

----------------------------------------------------------------------
-- Flashlights
----------------------------------------------------------------------

local torchPart = Instance.new("Part")
torchPart.Name = "MyTorch"
torchPart.Size = Vector3.new(0.2, 0.2, 0.2)
torchPart.Transparency = 1
torchPart.Anchored = true
torchPart.CanCollide, torchPart.CanQuery, torchPart.CanTouch, torchPart.CastShadow = false, false, false, false
torchPart.Parent = sfx
local beam = Instance.new("SpotLight")
beam.Angle = 52
beam.Range = 62
beam.Brightness = 3.2
beam.Color = Color3.fromRGB(255, 244, 222)
beam.Shadows = true
beam.Face = Enum.NormalId.Front
beam.Enabled = false
beam.Parent = torchPart
local spill = Instance.new("PointLight")
spill.Range = 9
spill.Brightness = 0.35
spill.Color = beam.Color
spill.Enabled = false
spill.Parent = torchPart

local torchOn = false
local torchFlicker = 0
local function setTorch(on)
	if on and not player:GetAttribute("HasFlashlight") then
		return
	end
	torchOn = on
	beam.Enabled, spill.Enabled = on, on
	play("Blip", { Volume = 0.25, PlaybackSpeed = if on then 2.6 else 2.2 })
	flashRemote:FireServer(on)
end
local function torchAction(_, state)
	if state == Enum.UserInputState.Begin then
		setTorch(not torchOn)
	end
	return Enum.ContextActionResult.Sink
end
local torchBound = false
local function bindTorch()
	if torchBound or not player:GetAttribute("HasFlashlight") then
		return
	end
	torchBound = true
	ContextActionService:BindAction("L1Torch", torchAction, true, Enum.KeyCode.F, Enum.KeyCode.ButtonY)
	ContextActionService:SetTitle("L1Torch", "TORCH")
	ContextActionService:SetPosition("L1Torch", UDim2.new(1, -190, 1, -170))
	local hint = if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then "tap TORCH to switch it on and off" elseif UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled then "press Y to switch it on and off" else "press F to switch it on and off"
	toast("FLASHLIGHT", hint, AMBER)
end
player:GetAttributeChangedSignal("HasFlashlight"):Connect(bindTorch)
bindTorch()

-- other people's torches (from the character attribute the server sets)
local otherTorches = {}
local function updateOtherTorches()
	for _, p in Players:GetPlayers() do
		if p ~= player then
			local c = p.Character
			local head = c and c:FindFirstChild("Head")
			local want = head and c:GetAttribute("FlashlightOn") == true
			local l = otherTorches[p]
			if want then
				if not l or l.Parent ~= head then
					if l then
						l:Destroy()
					end
					l = Instance.new("SpotLight")
					l.Angle, l.Range, l.Brightness, l.Shadows = 50, 55, 2.8, true
					l.Color = beam.Color
					l.Face = Enum.NormalId.Front
					l.Parent = head
					otherTorches[p] = l
				end
			elseif l then
				l:Destroy()
				otherTorches[p] = nil
			end
		end
	end
end
Players.PlayerRemoving:Connect(function(p)
	if otherTorches[p] then
		otherTorches[p]:Destroy()
		otherTorches[p] = nil
	end
end)

----------------------------------------------------------------------
-- Departments
----------------------------------------------------------------------

local zones = {}
for _, z in (root:WaitForChild("Zones")):GetChildren() do
	table.insert(zones, { part = z, cf = z.CFrame, half = z.Size / 2, title = z:GetAttribute("Title"), id = z:GetAttribute("Identity"), prio = z:GetAttribute("Priority") or 0 })
end
local function zoneAt(pos)
	local best
	for _, z in zones do
		local p = z.cf:PointToObjectSpace(pos)
		if math.abs(p.X) <= z.half.X and math.abs(p.Y) <= z.half.Y and math.abs(p.Z) <= z.half.Z then
			if not best or z.prio > best.prio then
				best = z
			end
		end
	end
	return best
end

-- a shadow person for local scares (never solid, never clickable)
local function shade(cf, height)
	height = height or 6.2
	local m = Instance.new("Model")
	m.Name = "Shade"
	local function piece(size, offset, shape)
		local p = Instance.new("Part")
		p.Size = size
		p.Color = Color3.fromRGB(6, 6, 8)
		p.Material = Enum.Material.SmoothPlastic
		p.Anchored = true
		p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
		p.CFrame = cf * offset
		if shape then
			p.Shape = shape
		end
		p.Parent = m
		return p
	end
	local k = height / 6.2
	piece(Vector3.new(1.6, 2.4, 0.9) * k, CFrame.new(0, 3.9 * k, 0))
	piece(Vector3.new(1.3, 1.5, 1.3) * k, CFrame.new(0, 5.6 * k, 0), Enum.PartType.Ball)
	piece(Vector3.new(0.5, 3, 0.5) * k, CFrame.new(-0.45 * k, 1.4 * k, 0))
	piece(Vector3.new(0.5, 3, 0.5) * k, CFrame.new(0.45 * k, 1.4 * k, 0))
	piece(Vector3.new(0.4, 3.2, 0.4) * k, CFrame.new(-1.1 * k, 3.4 * k, 0) * CFrame.Angles(0, 0, -0.05))
	piece(Vector3.new(0.4, 3.2, 0.4) * k, CFrame.new(1.1 * k, 3.4 * k, 0) * CFrame.Angles(0, 0, 0.05))
	for _, x in { -0.25, 0.25 } do
		local eye = piece(Vector3.new(0.14, 0.08, 0.05) * k, CFrame.new(x * k, 5.7 * k, -0.62 * k))
		eye.Color = Color3.fromRGB(255, 250, 240)
		eye.Material = Enum.Material.Neon
	end
	m.Parent = sfx
	return m
end
local function onScreen(pos, minDot)
	local cam = camera()
	local dir = (pos - cam.CFrame.Position)
	return dir.Unit:Dot(cam.CFrame.LookVector) > (minDot or 0.55), dir.Magnitude
end
local function lineOfSight(pos)
	local cam = camera()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character, sfx }
	local hit = workspace:Raycast(cam.CFrame.Position, pos - cam.CFrame.Position, params)
	return hit == nil or (hit.Position - pos).Magnitude < 2
end

-- a figure that is there until you look straight at it
local function glimpse(cf, seconds, height)
	local m = shade(cf, height)
	local t0 = os.clock()
	task.spawn(function()
		local seen = 0
		while os.clock() - t0 < seconds and m.Parent do
			local on = onScreen(cf.Position + Vector3.new(0, 4, 0), 0.93)
			if on then
				seen += 0.1
				if seen > 0.45 then
					break
				end
			end
			task.wait(0.1)
		end
		m:Destroy()
	end)
	return m
end

local freezerGlass = {}
do
	local extras = workspace:FindFirstChild("MarketExtras")
	local points = extras and extras:FindFirstChild("Points")
	if points then
		for _, p in points:GetChildren() do
			if p.Name == "FreezerPoint" then
				table.insert(freezerGlass, p)
			end
		end
	end
end
local frosted = nil
for _, g in CollectionService:GetTagged("FrostedGlass") do
	frosted = g
end

local IDENTITY = {}
IDENTITY.Frozen = function(r)
	-- a shape stands behind the freezer glass, just at the edge of your view
	local best, bd
	for _, p in freezerGlass do
		local d = (p.Position - r.Position).Magnitude
		if d > 14 and d < 50 and (not bd or d < bd) then
			best, bd = p, d
		end
	end
	if best then
		local at = best.Position + Vector3.new(0, 0, 3.5)
		glimpse(CFrame.lookAt(Vector3.new(at.X, F, at.Z), Vector3.new(r.Position.X, F, r.Position.Z)), 6)
		play("Knock", { Volume = 0.35, PlaybackSpeed = 0.7, RollOffMaxDistance = 60 }, at)
	end
end
IDENTITY.Produce = function(r)
	for i = 1, rng:NextInteger(3, 6) do
		task.delay(i * rng:NextNumber(0.5, 1.2), function()
			play("Knock", { Volume = 0.18, PlaybackSpeed = rng:NextNumber(2.2, 2.8), RollOffMaxDistance = 40 }, r.Position + Vector3.new(rng:NextNumber(-12, 12), 6, rng:NextNumber(-12, 12)))
		end)
	end
	if rng:NextNumber() < 0.5 then
		play("Creak", { Volume = 0.35, PlaybackSpeed = 1.9, RollOffMaxDistance = 70 }, r.Position + r.CFrame.LookVector * -26) -- a cart wheel, somewhere behind
	end
end
IDENTITY.Household = function(r)
	play("Whisper", { Volume = 0.25, PlaybackSpeed = 0.8, RollOffMaxDistance = 30 }, r.Position + r.CFrame.RightVector * 9)
end
IDENTITY.FoodCourt = function(r)
	local m = play("MuzakAlt", { Volume = 0.25, PlaybackSpeed = 0.82, RollOffMaxDistance = 80 }, Vector3.new(158, F + 8, 10))
	if m then
		task.delay(rng:NextNumber(8, 14), function()
			if m.Parent then
				m:Stop()
			end
		end)
	end
	play("Creak", { Volume = 0.3, PlaybackSpeed = 1.1, RollOffMaxDistance = 50 }, Vector3.new(160 + rng:NextNumber(-10, 10), F + 1, rng:NextNumber(-20, 30))) -- a chair, scraped back
end
IDENTITY.Security = function()
	play("Static", { Volume = 0.3, PlaybackSpeed = 1.2 })
end
IDENTITY.ColdStorage = function(r)
	play("Breath", { Volume = 0.25, PlaybackSpeed = 0.9 })
end
IDENTITY.StaffHallway = function(r)
	-- someone walking the parallel corridor, in step with you
	for i = 1, 6 do
		task.delay(i * 0.48, function()
			play("Footstep", { Volume = 0.3, PlaybackSpeed = 0.9 + rng:NextNumber(-0.05, 0.05), RollOffMaxDistance = 50 }, r.Position + Vector3.new(i * 1.5, 0, -14))
		end)
	end
	-- and sometimes, behind the frosted glass
	if frosted and rng:NextNumber() < 0.6 then
		local d = (frosted.Position - r.Position).Magnitude
		if d < 70 then
			glimpse(CFrame.lookAt(Vector3.new(frosted.Position.X, F, frosted.Position.Z - 2.5), Vector3.new(r.Position.X, F, r.Position.Z)), 10)
		end
	end
end
IDENTITY.Generator = function()
	play("Buzz", { Volume = 0.4, PlaybackSpeed = 0.6 })
end
IDENTITY.Bulk = function(r)
	play("Creak", { Volume = 0.4, PlaybackSpeed = 0.6, RollOffMaxDistance = 90 }, r.Position + Vector3.new(0, 14, 0)) -- the racking settles
end
IDENTITY.Seasonal = IDENTITY.Bulk
IDENTITY.Grocery = function(r)
	if rng:NextNumber() < 0.5 then
		play("Footstep", { Volume = 0.3, RollOffMaxDistance = 40 }, r.Position + r.CFrame.RightVector * 10) -- one aisle over
	end
end

local currentZone, nextIdentity = nil, os.clock() + 25
local breakroomScared = false

----------------------------------------------------------------------
-- Shoppers (Level1NPCs)
----------------------------------------------------------------------

local npcFolder = root:WaitForChild("NPCs", 30)
local npcState = {} -- [model] = { home, hiddenUntil, unseen, creep, nextTwitch }
local function setHidden(model, hidden)
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") or p:IsA("Decal") then
			p.LocalTransparencyModifier = if hidden then 1 else 0
		end
	end
end
local function updateNpcs(dt)
	if not npcFolder then
		return
	end
	local r = myRoot()
	if not r then
		return
	end
	local now = os.clock()
	local still = listening()
	for _, m in npcFolder:GetChildren() do
		local role = m:GetAttribute("NPCRole")
		local hrp = m:FindFirstChild("HumanoidRootPart")
		if role and hrp then
			local st = npcState[m]
			if not st or (st.serverCF and (m:GetAttribute("Impossible") ~= st.impossible)) then
				st = { home = m:GetPivot(), hiddenUntil = 0, unseen = 0, creep = 0, nextTwitch = 0, impossible = m:GetAttribute("Impossible") }
				st.serverCF = st.home
				npcState[m] = st
			end
			local pos = hrp.Position
			local visible, dist = onScreen(pos, 0.5)
			if now < st.hiddenUntil then
				setHidden(m, true)
			elseif st.hidden then
				st.hidden = false
				setHidden(m, false)
			end
			if role == "Starer" and not still then
				-- face you. When you look away, take a step.
				if not visible and dist > 12 then
					st.unseen += dt
					if st.unseen > 2.5 and st.creep < 9 then
						st.unseen = 0
						st.creep += 1.5
					end
				else
					st.unseen = 0
				end
				local home = st.home.Position
				local toMe = Vector3.new(r.Position.X - home.X, 0, r.Position.Z - home.Z)
				local reach = math.min(st.creep, toMe.Magnitude - 8)
				if reach > 0 and toMe.Magnitude > 1 then
					-- never creep through a shelf or a wall: stop short of whatever is in the way
					local params = RaycastParams.new()
					params.FilterType = Enum.RaycastFilterType.Exclude
					params.FilterDescendantsInstances = { m, player.Character, sfx }
					for _, h in { -1.6, 0.4 } do
						local hit = workspace:Raycast(home + Vector3.new(0, h, 0), toMe.Unit * (reach + 1.4), params)
						if hit then
							reach = math.min(reach, hit.Distance - 1.4)
						end
					end
					reach = math.max(reach, 0)
					st.creep = math.min(st.creep, reach)
				end
				local at = if toMe.Magnitude > 1 then home + toMe.Unit * math.max(reach, 0) else home
				m:PivotTo(CFrame.lookAt(at, Vector3.new(r.Position.X, at.Y, r.Position.Z)))
			elseif role == "Peeker" then
				if visible and dist < 24 and now >= st.hiddenUntil then
					st.hiddenUntil = now + rng:NextNumber(25, 50)
					st.hidden = true
					play("Whoosh", { Volume = 0.2, PlaybackSpeed = 1.6, RollOffMaxDistance = 30 }, pos)
				elseif not st.hidden then
					-- lean out from cover, watching
					local home = st.home
					local lean = math.sin(now * 0.7 + (m:GetAttribute("Seed") or 0)) * 0.5 + 0.5
					m:PivotTo(CFrame.lookAt(home.Position + home.RightVector * (lean * 1.6), Vector3.new(r.Position.X, home.Position.Y, r.Position.Z)) * CFrame.Angles(0, 0, lean * 0.25))
				end
			elseif role == "Watcher" then
				if dist < 45 then
					st.hiddenUntil = now + 4
					st.hidden = true
				elseif not st.hidden then
					m:PivotTo(CFrame.lookAt(st.home.Position, Vector3.new(r.Position.X, st.home.Position.Y, r.Position.Z)))
				end
			elseif role == "Glitch" and not still then
				if now >= st.nextTwitch then
					st.nextTwitch = now + (if rng:NextNumber() < 0.3 then 0.05 else rng:NextNumber(0.4, 2.2))
					local j = if rng:NextNumber() < 0.2 then 0.6 else 0.12
					m:PivotTo(st.home * CFrame.new(rng:NextNumber(-j, j), 0, rng:NextNumber(-j, j)) * CFrame.Angles(rng:NextNumber(-0.05, 0.05), rng:NextNumber(-j, j), rng:NextNumber(-0.05, 0.05)))
					if dist < 30 and rng:NextNumber() < 0.15 then
						play("Static", { Volume = 0.12, PlaybackSpeed = 2, RollOffMaxDistance = 25 }, pos)
					end
				end
			elseif role == "Wanderer" then
				-- sometimes, when you aren't looking, they simply aren't there for a while
				if not visible and dist > 30 and now >= st.hiddenUntil and rng:NextNumber() < dt * 0.01 then
					st.hiddenUntil = now + rng:NextNumber(15, 30)
					st.hidden = true
				end
			elseif role == "Sitter" then
				-- in the dark, every sitter is turned to face you
				if blackout() and not visible then
					local p0 = st.home.Position
					m:PivotTo(CFrame.lookAt(p0, Vector3.new(r.Position.X, p0.Y, r.Position.Z)))
				elseif not blackout() then
					m:PivotTo(st.home)
				end
			end
		end
	end
end

local survivorLines = {
	"...",
	"(it smiles. it doesn't say anything.)",
	"(it points at the staff door. then at you. then at the staff door.)",
	"(it mouths a word. it might be your name.)",
	"(it has a Kostco member card clipped to its shirt. The number is yours.)",
}
player:GetAttributeChangedSignal("SurvivorTalkAt"):Connect(function()
	local n = player:GetAttribute("SurvivorTalks") or 1
	toast("SHOPPER", survivorLines[math.min(n, #survivorLines)], OSD)
end)

----------------------------------------------------------------------
-- The blackout: HUD, glow paint, TV wall, terminal, radio, lockers
----------------------------------------------------------------------

local glow = Instance.new("Part")
glow.Name = "GlowPaint"
glow.Size = Vector3.new(9, 3.2, 0.05)
glow.Transparency = 1
glow.Anchored = true
glow.CanCollide, glow.CanTouch = false, false
glow.CFrame = CFrame.lookAt(Vector3.new(400, F + 5.5, -93.4), Vector3.new(400, F + 5.5, -80))
glow.Parent = sfx
local glowGui = Instance.new("SurfaceGui")
glowGui.Face = Enum.NormalId.Front
glowGui.LightInfluence = 0
glowGui.Brightness = 2
glowGui.Enabled = false
glowGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
glowGui.PixelsPerStud = 40
glowGui.Parent = glow
local glowText = Instance.new("TextLabel")
glowText.Size = UDim2.fromScale(1, 1)
glowText.BackgroundTransparency = 1
glowText.Text = "HE CAN'T KEEP IT UP\nIN THE DARK"
glowText.TextScaled = true
glowText.TextColor3 = Color3.fromRGB(150, 255, 170)
glowText.FontFace = Font.fromEnum(Enum.Font.PermanentMarker)
glowText.Parent = glowGui
local glowPrompt = Instance.new("ProximityPrompt")
glowPrompt.ActionText = "Read"
glowPrompt.ObjectText = "Glow paint"
glowPrompt.MaxActivationDistance = 8
glowPrompt.RequiresLineOfSight = false
glowPrompt.Enabled = false
glowPrompt:SetAttribute("MarketDoc", "BlackoutScrawl")
glowPrompt.Parent = glow

local tvs = {}
for _, s in CollectionService:GetTagged("TVScreen") do
	local t = s:FindFirstChildWhichIsA("SurfaceGui")
	t = t and t:FindFirstChild("Text")
	if t then
		table.insert(tvs, { part = s, label = t, index = s:GetAttribute("TVIndex") or 1 })
	end
end
local tvMode, nextTV = nil, 0
local function updateTVs(now)
	if now < nextTV then
		return
	end
	nextTV = now + 1.5
	local r = myRoot()
	local near = r and (r.Position - Vector3.new(308, F, -100)).Magnitude < 45
	local mode = if blackout() then "dark" elseif listening() then "listen" elseif near then "you" else "idle"
	if mode == tvMode and mode ~= "you" then
		return
	end
	tvMode = mode
	for _, tv in tvs do
		local l = tv.label
		if mode == "dark" then
			l.BackgroundColor3 = Color3.new(0, 0, 0)
			l.Text = if tv.index == 9 then "STAY IN\nTHE DARK" else ""
			l.TextColor3 = RED
		elseif mode == "listen" then
			l.BackgroundColor3 = Color3.fromRGB(40, 0, 0)
			l.Text = "SHH"
			l.TextColor3 = OSD
		elseif mode == "you" then
			l.BackgroundColor3 = Color3.fromRGB(14, 20, 16)
			l.TextColor3 = OSD
			l.Text = if rng:NextNumber() < 0.08 then "BEHIND YOU" else string.format("CAM %02d\n%s", 13, string.upper(player.DisplayName))
		else
			l.BackgroundColor3 = Color3.fromRGB(14, 30, 60)
			l.TextColor3 = OSD
			l.Text = "KOSTCO TV\nNO SIGNAL"
		end
	end
end

local function updateHUD()
	local show = blackout() and market:GetAttribute("BlackoutObjective") == true and not inDream()
	hud.Visible = show
	if not show then
		return
	end
	local inserted = market:GetAttribute("FusesInserted") or 0
	local need = market:GetAttribute("FusesNeeded") or 3
	local held = player:GetAttribute("FusesHeld") or 0
	local key = player:GetAttribute("GeneratorKey")
	local lines = {
		'<font color="#EB2C28">POWER OUTAGE</font>',
		(if key then "[x] " else "[ ] ") .. "Generator key (pharmacy)",
		string.format("%s Fuses in panel: %d/%d%s", if inserted >= need then "[x]" else "[ ]", inserted, need, if held > 0 then string.format("  (carrying %d)", held) else ""),
		(if inserted >= need then "[ ] " else "    ") .. "Pull the generator restart lever",
		'<font color="#A0A0A0">the stock terminal in Electronics knows where the fuses are</font>',
	}
	hudText.Text = table.concat(lines, "\n")
end

local RADIO = {
	{ "...KZZT... this is Observer 7... if you can hear this you're in the market... ...", "don't trust the PA during an outage" },
	{ "...the Waiting Room is still cataloguing you. Stay where the light is...", "(static)" },
	{ "...three fuses. Pharmacy keeps the key. He keeps everything else...", "(a woman's voice, very tired)" },
	{ "...level zero is underneath. you can hear it humming through the floor...", "(the hum on the radio matches the hum in the room)" },
	{ "...attention Kostco members... attention... (laughing)", "(the store's PA. On a radio. With no transmitter.)" },
	{ "...if you see a shopper who looks like someone you know, it isn't them...", "(the signal drops)" },
}
local radioIndex = 0

local function stockTerminal()
	local lines = { "KOSTCO STOCK CONTROL v1.971", "" }
	if blackout() and market:GetAttribute("BlackoutObjective") then
		table.insert(lines, "QUERY: FUSE, 60A")
		local labels = string.split(market:GetAttribute("FuseLabels") or "", "|")
		local list = {}
		for _, l in labels do
			if l ~= "" then
				table.insert(list, l)
			end
		end
		local fake = market:GetAttribute("FakeFuseLabel")
		if fake then
			table.insert(list, rng:NextInteger(1, #list + 1), fake)
		end
		if #list == 0 then
			table.insert(lines, "  ALL FUSES ACCOUNTED FOR")
		end
		for _, l in list do
			table.insert(lines, "  1 x FUSE ......... " .. l .. (if l == fake then "  (UNVERIFIED)" else ""))
		end
		table.insert(lines, "")
		table.insert(lines, "QUERY: GENERATOR KEY ........ PHARMACY, BEHIND COUNTER")
	else
		table.insert(lines, "STOCK LEVELS: NORMAL")
		table.insert(lines, "  BLOXY COLA ............ 400 CASES")
		table.insert(lines, "  ALMOND WATER .......... 90 CASES")
		table.insert(lines, "  FUSES, 60A ............ 3 (SEE GENERATOR MANUAL)")
		table.insert(lines, "  MEMBERS ............... " .. (#Players:GetPlayers() + 39) .. " (1 UNACCOUNTED)")
		table.insert(lines, "  EXITS ................. 0")
		if (market:GetAttribute("PowerRestored") or 0) > 0 then
			table.insert(lines, "")
			table.insert(lines, "NOTE: DOCK 3 OPENS DURING OUTAGES. DO NOT RECEIVE.")
		end
	end
	rawdoc({ kind = "screen", title = "STOCK TERMINAL", body = table.concat(lines, "\n") })
end

ProximityPromptService.PromptTriggered:Connect(function(prompt, who)
	if who ~= player then
		return
	end
	local host = prompt.Parent
	if not host then
		return
	end
	if host:GetAttribute("L1Terminal") == "Stock" then
		play("Blip", { Volume = 0.4, PlaybackSpeed = 1.2 })
		stockTerminal()
	elseif host:GetAttribute("L1Radio") then
		radioIndex = radioIndex % #RADIO + 1
		play("Static", { Volume = 0.5, PlaybackSpeed = 1 }, host.Position)
		local line = RADIO[radioIndex]
		toast("RADIO", line[1] .. "\n" .. line[2], OSD)
	elseif host:GetAttribute("L1FusePanel") then
		if (player:GetAttribute("FusesHeld") or 0) <= 0 then
			toast("FUSE PANEL", string.format("%d of %d fuses fitted. You aren't carrying any.", market:GetAttribute("FusesInserted") or 0, market:GetAttribute("FusesNeeded") or 3), AMBER)
		end
	elseif host:GetAttribute("L1Restart") then
		if (market:GetAttribute("FusesInserted") or 0) < (market:GetAttribute("FusesNeeded") or 3) then
			toast("RESTART LEVER", "it won't move. The fuse panel is still empty.", RED)
		elseif not blackout() then
			toast("RESTART LEVER", "the store is already humming", AMBER)
		end
	elseif host.Name == "Fuse" then
		play("Blip", { Volume = 0.5, PlaybackSpeed = 1.6 })
		toast("60A FUSE", "take it to the panel in the generator room", AMBER)
	elseif host.Name == "LockerDoor" then
		local n = prompt:GetAttribute("L1Locker")
		play("Creak", { Volume = 0.4, PlaybackSpeed = 1.8, RollOffMaxDistance = 30 }, host.Position)
		if n == 13 then
			if prompt.ActionText ~= "Crawl through" then
				doc("WallpaperScrap")
				prompt.ActionText = "Crawl through"
				prompt.ObjectText = "the back of locker 13"
				prompt.HoldDuration = 1.2
			end
		elseif n == 7 then
			if not player:GetAttribute("HasFlashlight") then
				toast("LOCKER 7", "someone left a flashlight in here", AMBER)
			else
				toast("LOCKER 7", "empty. a sticker inside says: KEEP IT ON", OSD)
			end
		elseif n == 4 then
			rawdoc({ kind = "card", title = "(locker 4 - a name badge)", body = "KOSTCO WHOLESALE\nNAME: OBSERVER 7\nDEPT: THE WAITING ROOM\n\nWe don't wear name badges." })
		end
	end
end)

player:GetAttributeChangedSignal("LeverFailedAt"):Connect(function()
	toast("THE GENERATOR IS LOUDER THAN YOU", "wait until the store stops listening", RED)
end)

-- In an outage every glowing tube and lamp in the building dies, not just the ones the story
-- flickers (StoryClient keeps those; this takes the decorative neon meshes and the small lamps).
local darkened = {}
local function storyOwns(part, light)
	return part:GetAttribute("KostcoStoreLight") == true or (part.Material == Enum.Material.Neon and light ~= nil and light:IsA("PointLight") and light.Range >= 40)
end
local function setBuildingDark(dark)
	if dark then
		local env = workspace:FindFirstChild("KostcoEnvironment")
		local sources = { env and env:FindFirstChild("Market"), workspace:FindFirstChild("MarketExtras") }
		for _, src in sources do
			if src then
				for _, d in src:GetDescendants() do
					if d:IsA("Light") and d.Enabled then
						local part = d.Parent
						if part and part:IsA("BasePart") and not storyOwns(part, d) then
							table.insert(darkened, { light = d })
							d.Enabled = false
						end
					elseif d:IsA("BasePart") and d.Material == Enum.Material.Neon and d.Position.Y > F + 9 and not storyOwns(d, d:FindFirstChildWhichIsA("Light")) then
						table.insert(darkened, { part = d, color = d.Color })
						d.Material = Enum.Material.SmoothPlastic
						d.Color = d.Color:Lerp(Color3.fromRGB(30, 30, 30), 0.85)
					end
				end
			end
		end
	else
		for _, e in darkened do
			if e.light then
				e.light.Enabled = true
			elseif e.part then
				e.part.Material = Enum.Material.Neon
				e.part.Color = e.color
			end
		end
		table.clear(darkened)
	end
end

-- outage start / end
local wasBlackout = false
local function onBlackoutChanged()
	local b = blackout()
	if b == wasBlackout then
		return
	end
	wasBlackout = b
	if b then
		if not inDream() then
			play("PowerDown", { Volume = 1.1, PlaybackSpeed = 0.85 })
			fade.BackgroundTransparency = 0
			setFade(0, 1.8)
		end
		task.delay(1, function()
			if blackout() and player:GetAttribute("HasFlashlight") and not torchOn then
				setTorch(true)
			end
		end)
		if market:GetAttribute("BlackoutObjective") then
			task.delay(6, function()
				toast("POWER OUTAGE", "restore the generator - staff hallway, east wing", RED)
			end)
		end
	else
		play("Flicker", { Volume = 0.7 })
		if torchOn then
			task.delay(2, function()
				if not blackout() and torchOn then
					setTorch(false)
				end
			end)
		end
	end
	glowGui.Enabled = b
	glowPrompt.Enabled = b
	setBuildingDark(b)
end
market:GetAttributeChangedSignal("StoreBlackout"):Connect(onBlackoutChanged)
task.defer(onBlackoutChanged)

-- listening events
local listenNoticed = false
market:GetAttributeChangedSignal("ListeningAt"):Connect(function()
	if inDream() then
		return
	end
	play("Buzz", { Volume = 0.9, PlaybackSpeed = 0.7 })
	if not listenNoticed then
		listenNoticed = true
		task.delay(1.5, function()
			toast("...", "the lights hum louder. Nobody is moving. Don't either.", OSD)
		end)
	end
end)

----------------------------------------------------------------------
-- Dreams
----------------------------------------------------------------------

local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
local baseAtmDensity = if atmosphere then atmosphere.Density else 0
local cc = Lighting:FindFirstChild("ColorCorrection") or Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
local blur = Lighting:FindFirstChild("L1Blur") or Instance.new("BlurEffect")
blur.Name = "L1Blur"
blur.Size = 0
blur.Parent = Lighting
local saved = nil
local DREAM_TEXT = {
	FakeLevel0 = "you noclip through the back of the locker",
	Poolrooms = "the water is very still",
	GridHall = "this was built for something taller",
	Level4 = "please take a number",
}
local DREAM_SOUND = { FakeLevel0 = { "Buzz", 0.55, 1 }, Poolrooms = { "Drone", 0.12, 1.6 }, GridHall = { "Drone", 0.4, 0.55 }, Level4 = { "Buzz", 0.2, 1.3 } }

local dreamState = { nextEvent = 0, nextSound = 0, figureGone = false, panels = nil, dim = nil }
local function dreamModel(name)
	local dims = root:FindFirstChild("Dimensions")
	for _, c in (dims and dims:GetChildren() or {}) do
		if c:GetAttribute("Dimension") == name then
			return c
		end
	end
	return nil
end

-- per-dream post-processing: glow on the light sources, a little depth of field for scale, sun rays
local DREAM_FX = {
	Poolrooms = { bloom = { 1.1, 36, 0.92 }, dof = { 0.12, 70, 50 }, rays = { 0.1, 0.75 } },
	GridHall = { bloom = { 0.8, 32, 0.95 }, dof = { 0.22, 55, 40 }, rays = { 0.06, 0.6 } },
	Level4 = { bloom = { 0.45, 24, 1.1 }, dof = { 0.08, 60, 50 } },
	FakeLevel0 = { bloom = { 0.55, 22, 1.05 }, dof = { 0.14, 40, 30 } },
}
local dreamFx = {}
local function setDreamFx(name)
	for _, e in dreamFx do
		e:Destroy()
	end
	table.clear(dreamFx)
	local cfg = name and DREAM_FX[name]
	if not cfg then
		return
	end
	if cfg.bloom then
		local b = Instance.new("BloomEffect")
		b.Name = "L1DreamBloom"
		b.Intensity, b.Size, b.Threshold = cfg.bloom[1], cfg.bloom[2], cfg.bloom[3]
		b.Parent = Lighting
		table.insert(dreamFx, b)
	end
	if cfg.dof then
		local d = Instance.new("DepthOfFieldEffect")
		d.Name = "L1DreamDOF"
		d.FarIntensity, d.FocusDistance, d.InFocusRadius, d.NearIntensity = cfg.dof[1], cfg.dof[2], cfg.dof[3], 0
		d.Parent = Lighting
		table.insert(dreamFx, d)
	end
	if cfg.rays then
		local r = Instance.new("SunRaysEffect")
		r.Name = "L1DreamRays"
		r.Intensity, r.Spread = cfg.rays[1], cfg.rays[2]
		r.Parent = Lighting
		table.insert(dreamFx, r)
	end
end

local function applyDimension(name)
	setDreamFx(name)
	local dims = root:FindFirstChild("Dimensions")
	local m
	for _, c in (dims and dims:GetChildren() or {}) do
		if c:GetAttribute("Dimension") == name then
			m = c
		end
	end
	if name and m then
		if not saved then
			saved = {
				Ambient = Lighting.Ambient, OutdoorAmbient = Lighting.OutdoorAmbient, Brightness = Lighting.Brightness, ClockTime = Lighting.ClockTime,
				Exposure = Lighting.ExposureCompensation, FogEnd = Lighting.FogEnd, FogColor = Lighting.FogColor,
				AtmDensity = atmosphere and atmosphere.Density, AtmColor = atmosphere and atmosphere.Color, AtmHaze = atmosphere and atmosphere.Haze,
				AtmGlare = atmosphere and atmosphere.Glare, AtmDecay = atmosphere and atmosphere.Decay, AtmOffset = atmosphere and atmosphere.Offset,
				Tint = cc and cc.TintColor, Sat = cc and cc.Saturation, Con = cc and cc.Contrast,
			}
		end
		-- each dream space can bring its own sun (the Poolrooms' afternoon light through the slits)
		Lighting.Ambient = m:GetAttribute("Ambient") or Color3.fromRGB(100, 100, 100)
		Lighting.OutdoorAmbient = m:GetAttribute("OutdoorAmbient") or Lighting.Ambient
		Lighting.Brightness = m:GetAttribute("Brightness") or 0.2
		Lighting.ClockTime = m:GetAttribute("ClockTime") or 0
		Lighting.ExposureCompensation = m:GetAttribute("Exposure") or 0.1
		Lighting.FogColor = m:GetAttribute("FogColor") or Color3.new(0.5, 0.5, 0.5)
		Lighting.FogEnd = m:GetAttribute("FogEnd") or 200
		if atmosphere then
			atmosphere.Density = m:GetAttribute("AtmDensity") or (if name == "GridHall" then 0.38 elseif name == "FakeLevel0" then 0.3 else 0.22)
			atmosphere.Color = m:GetAttribute("AtmColor") or Lighting.FogColor
			atmosphere.Haze = m:GetAttribute("AtmHaze") or 1.2
			atmosphere.Glare = m:GetAttribute("AtmGlare") or 0
			atmosphere.Decay = m:GetAttribute("AtmDecay") or atmosphere.Color
			atmosphere.Offset = 0
		end
		if cc then
			cc.TintColor = m:GetAttribute("Tint") or Color3.new(1, 1, 1)
			cc.Saturation = m:GetAttribute("Saturation") or -0.25
			cc.Contrast = m:GetAttribute("Contrast") or 0.12
		end
		local t = m:GetAttribute("Title")
		if t and t ~= "" then
			showTitle(t)
		end
	elseif saved then
		Lighting.FogEnd, Lighting.FogColor = saved.FogEnd, saved.FogColor
		if atmosphere then
			atmosphere.Density, atmosphere.Color, atmosphere.Haze = saved.AtmDensity, saved.AtmColor, saved.AtmHaze
			atmosphere.Glare, atmosphere.Decay, atmosphere.Offset = saved.AtmGlare, saved.AtmDecay, saved.AtmOffset
		end
		if cc then
			cc.TintColor, cc.Saturation, cc.Contrast = saved.Tint, saved.Sat, saved.Con
		end
		Lighting.Ambient, Lighting.OutdoorAmbient, Lighting.Brightness, Lighting.ClockTime, Lighting.ExposureCompensation = saved.Ambient, saved.OutdoorAmbient, saved.Brightness, saved.ClockTime, saved.Exposure
		saved = nil
	end
end

player:GetAttributeChangedSignal("DreamFadeAt"):Connect(function()
	local going = not inDream()
	local target = player:GetAttribute("DreamTarget")
	setFade(1, 1.5, if going then (DREAM_TEXT[target] or "") else "you wake up")
	play("Whoosh", { Volume = 0.4, PlaybackSpeed = 0.5 })
	TweenService:Create(blur, TweenInfo.new(1.5), { Size = 18 }):Play()
end)
player:GetAttributeChangedSignal("InDimension"):Connect(function()
	local name = player:GetAttribute("InDimension")
	applyDimension(name)
	task.wait(0.6)
	setFade(0, 2.2)
	TweenService:Create(blur, TweenInfo.new(2.5), { Size = 0 }):Play()
	if name then
		toast("", "find the way back", OSD)
	else
		-- leaving: put the grid hall figure back for next time
		local m = dreamModel("GridHall")
		local fig = m and m:FindFirstChild("TallFigure")
		if fig then
			setHidden(fig, false)
		end
		dreamState.dim = nil
		if torchOn and not blackout() then
			setTorch(false)
		end
	end
end)
player:GetAttributeChangedSignal("DrowsyAt"):Connect(function()
	toast("", "you feel very tired...", OSD)
	play("Breath", { Volume = 0.5, PlaybackSpeed = 0.7 })
	task.spawn(function()
		for i = 1, 3 do
			TweenService:Create(blur, TweenInfo.new(0.9), { Size = 6 + i * 3 }):Play()
			TweenService:Create(fade, TweenInfo.new(0.9), { BackgroundTransparency = 1 - 0.25 * i }):Play()
			task.wait(1.1)
			TweenService:Create(blur, TweenInfo.new(0.7), { Size = 2 }):Play()
			TweenService:Create(fade, TweenInfo.new(0.7), { BackgroundTransparency = 1 }):Play()
			task.wait(0.9)
		end
	end)
end)

-- a little life in each dream: flickering panels, drips, a phone, the thing in the grid hall
local function flickerPart(p, seconds)
	local light = p:FindFirstChildWhichIsA("Light")
	local color, material = p.Color, p.Material
	task.spawn(function()
		local t0 = os.clock()
		while os.clock() - t0 < seconds and p.Parent do
			local on = rng:NextNumber() < 0.45
			p.Material = if on then material else Enum.Material.SmoothPlastic
			p.Color = if on then color else color:Lerp(Color3.new(0.3, 0.3, 0.28), 0.6)
			if light then
				light.Enabled = on
			end
			task.wait(rng:NextNumber(0.03, 0.14))
		end
		p.Material, p.Color = material, color
		if light then
			light.Enabled = true
		end
	end)
end
local function updateDream(name, r)
	local now = os.clock()
	local m = dreamModel(name)
	if not m then
		return
	end
	if dreamState.dim ~= name then
		dreamState.dim = name
		dreamState.panels = {}
		dreamState.lamps = {}
		dreamState.blinks = {}
		dreamState.figureGone = false
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") and d.Material == Enum.Material.Neon and (d.Name == "LightPanel" or d.Name == "Panel") then
				table.insert(dreamState.panels, d)
			elseif d:IsA("BasePart") and d.Name == "PoolLamp" then
				local l = d:FindFirstChildWhichIsA("Light")
				if l then
					table.insert(dreamState.lamps, { light = l, base = l.Brightness, phase = #dreamState.lamps * 1.7 })
				end
			elseif d:IsA("BasePart") and d:GetAttribute("Blink") then
				table.insert(dreamState.blinks, { part = d, color = d.Color })
			end
		end
	end
	if name == "FakeLevel0" or name == "Level4" then
		-- a panel near you stutters; the hum dips with it
		if now >= dreamState.nextEvent and #dreamState.panels > 0 then
			dreamState.nextEvent = now + (if name == "FakeLevel0" then rng:NextNumber(1.2, 4) else rng:NextNumber(5, 12))
			local near = {}
			for _, p in dreamState.panels do
				if (p.Position - r.Position).Magnitude < 36 then
					table.insert(near, p)
				end
			end
			if #near > 0 then
				local p = near[rng:NextInteger(1, #near)]
				flickerPart(p, rng:NextNumber(0.3, 1.4))
				play("Flicker", { Volume = 0.25, PlaybackSpeed = rng:NextNumber(0.9, 1.2), RollOffMaxDistance = 40 }, p.Position)
			end
		end
		if now >= dreamState.nextSound then
			if name == "FakeLevel0" then
				dreamState.nextSound = now + rng:NextNumber(14, 30)
				-- something walking the next room over
				local from = r.Position + Vector3.new(rng:NextNumber(-30, 30), 0, rng:NextNumber(-30, 30))
				for i = 1, rng:NextInteger(4, 8) do
					task.delay(i * 0.55, function()
						play("Footstep", { Volume = 0.35, PlaybackSpeed = 0.8, RollOffMaxDistance = 60 }, from + Vector3.new(i * 1.4, 0, 0))
					end)
				end
			else
				dreamState.nextSound = now + rng:NextNumber(22, 40)
				-- a desk phone somewhere in the office rings for nobody
				local at = m:GetPivot().Position + Vector3.new(rng:NextNumber(-40, 40), 3, rng:NextNumber(-25, 25))
				for ring = 0, 3 do
					for k = 0, 5 do
						task.delay(ring * 2.6 + k * 0.09, function()
							if player:GetAttribute("InDimension") == "Level4" then
								play("Blip", { Volume = 0.45, PlaybackSpeed = 2.4, RollOffMaxDistance = 80 }, at)
							end
						end)
					end
				end
			end
		end
	elseif name == "Poolrooms" then
		if now >= dreamState.nextSound then
			dreamState.nextSound = now + rng:NextNumber(2.5, 7)
			local water = m:FindFirstChild("Water")
			local at = if water then water.Position + Vector3.new(rng:NextNumber(-8, 8), water.Size.Y / 2, rng:NextNumber(-60, 60)) else r.Position
			play("Knock", { Volume = 0.16, PlaybackSpeed = rng:NextNumber(2.6, 3.4), RollOffMaxDistance = 70 }, at) -- a drip
			if rng:NextNumber() < 0.08 then
				play("Whoosh", { Volume = 0.3, PlaybackSpeed = 0.45, RollOffMaxDistance = 120 }, at) -- something slipped into the water
			end
		end
	elseif name == "GridHall" then
		-- it turns to watch you walk the hall. Get close and it isn't there.
		local fig = m:FindFirstChild("TallFigure")
		if fig and fig:GetPivot().Position.Magnitude < 1 then
			-- (a figure built without a pivot would swing around the world origin)
			local cf = fig:GetBoundingBox()
			fig.WorldPivot = CFrame.new(cf.Position.X, m:GetPivot().Position.Y, cf.Position.Z)
		end
		if fig then
			local base = fig:GetPivot().Position
			local d = Vector3.new(r.Position.X - base.X, 0, r.Position.Z - base.Z)
			if not dreamState.figureGone and d.Magnitude < 48 then
				dreamState.figureGone = true
				setHidden(fig, true)
				play("Whisper", { Volume = 0.45, PlaybackSpeed = 0.6 })
			elseif not dreamState.figureGone and d.Magnitude > 1 then
				local cur = fig:GetPivot()
				local want = CFrame.lookAt(base, base + d.Unit)
				fig:PivotTo(cur:Lerp(want, 0.15))
			end
		end
	end
end

----------------------------------------------------------------------
-- The loop
----------------------------------------------------------------------

local slow, npcTick = 0, 0
-- the dreams' small moving lights: water shimmer on the pool lamps, a printer's status light
RunService.Heartbeat:Connect(function()
	if not dreamState.dim or not player:GetAttribute("InDimension") then
		return
	end
	local t = os.clock()
	for _, l in dreamState.lamps or {} do
		l.light.Brightness = l.base * (0.82 + 0.18 * math.sin(t * 2.1 + l.phase) + 0.06 * math.sin(t * 5.3 + l.phase * 2))
	end
	for _, b in dreamState.blinks or {} do
		local on = (t % 1.4) < 0.7
		b.part.Color = if on then b.color else Color3.fromRGB(20, 40, 24)
	end
end)
RunService.RenderStepped:Connect(function(dt)
	-- your torch follows the camera, with a little lag and the odd stutter in the dark
	if torchOn then
		local cam = camera().CFrame
		local target = cam * CFrame.new(0.9, -0.7, -0.6)
		torchPart.CFrame = torchPart.CFrame:Lerp(target, math.min(1, dt * 18))
		if listening() or (blackout() and os.clock() < torchFlicker) then
			beam.Brightness = if rng:NextNumber() < 0.4 then 0.2 else 3.2
		else
			beam.Brightness = 3.2
			if blackout() and rng:NextNumber() < dt * 0.02 then
				torchFlicker = os.clock() + rng:NextNumber(0.3, 1.2)
			end
		end
	end
	if os.clock() > titleUntil and title.TextTransparency < 1 then
		title.TextTransparency = math.min(1, title.TextTransparency + dt * 1.2)
	end
	npcTick += dt
	if npcTick >= 1 / 15 then
		updateNpcs(npcTick)
		npcTick = 0
	end
	slow += dt
	if slow < 0.5 then
		return
	end
	slow = 0
	local now = os.clock()
	updateOtherTorches()
	updateTVs(now)
	updateHUD()
	local r = myRoot()
	if not r or inDream() then
		if inDream() then
			local name = player:GetAttribute("InDimension")
			local s = DREAM_SOUND[name]
			if s then
				loop("dream", s[1], s[2], { PlaybackSpeed = s[3] })
			end
			if r then
				updateDream(name, r)
			end
		end
		return
	end
	loop("dream", "Drone", 0)
	-- departments
	local z = zoneAt(r.Position)
	if z ~= currentZone then
		currentZone = z
		if z and z.title ~= lastTitle and not QUIET[phase()] then
			lastTitle = z.title
			showTitle(z.title)
			nextIdentity = math.min(nextIdentity, now + rng:NextNumber(6, 14))
		end
		-- the break room was the safe room. After the first outage it isn't.
		if z and z.id == "BreakRoom" and not breakroomScared and (market:GetAttribute("BlackoutAt") ~= nil) then
			breakroomScared = true
			task.delay(2, function()
				play("Whisper", { Volume = 0.5, PlaybackSpeed = 0.75 })
				glimpse(CFrame.new(-74, F - 1.2, 57) * CFrame.Angles(0, math.rad(rng:NextNumber(0, 360)), 0), 12)
			end)
		end
	end
	-- cold storage: your breath, thicker air
	if atmosphere and not saved then
		local want = if z and z.id == "ColdStorage" then 0.5 elseif blackout() then baseAtmDensity + 0.08 else baseAtmDensity
		atmosphere.Density += (want - atmosphere.Density) * 0.35
	end
	if z and now >= nextIdentity and not QUIET[phase()] then
		nextIdentity = now + rng:NextNumber(35, 70) * (if blackout() then 0.6 else 1)
		local fn = IDENTITY[z.id]
		if fn then
			task.spawn(fn, r)
		end
	end
end)
