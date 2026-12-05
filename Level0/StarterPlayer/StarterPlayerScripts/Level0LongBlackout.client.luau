local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local level = ReplicatedStorage:WaitForChild("Level0")
local Lights = require(level:WaitForChild("Lights"))
local signal = level:WaitForChild("Remotes"):WaitForChild("SmilerSignal")
local actors = workspace:WaitForChild("Level0Smilers")
local localObjects = Instance.new("Folder")
localObjects.Name = "LongBlackoutView"
localObjects.Parent = workspace

local grade = Instance.new("ColorCorrectionEffect")
grade.Name = "LongBlackoutGrade"
grade.TintColor = Color3.fromRGB(182, 189, 172)
grade.Contrast = 0.095
grade.Saturation = -0.30
grade.Brightness = -0.02
grade.Enabled = false
grade.Parent = Lighting

local mute = Instance.new("SoundGroup")
mute.Name = "LongBlackoutMuted"
mute.Volume = 0
mute.Parent = SoundService
local heldSounds = {}
local quiet = false
local function muteSound(sound)
	if quiet and sound:IsA("Sound") and not sound:GetAttribute("LongBlackoutAudible") and not heldSounds[sound] then
		heldSounds[sound] = { original = sound.SoundGroup }
		sound.SoundGroup = mute
	end
end
workspace.DescendantAdded:Connect(muteSound)
SoundService.DescendantAdded:Connect(muteSound)

local function setQuiet(on)
	if quiet == on then return end
	quiet = on
	if on then
		for _, root in { workspace, SoundService } do
			for _, obj in root:GetDescendants() do muteSound(obj) end
		end
	else
		for sound, state in heldSounds do
			if sound.Parent and sound.SoundGroup == mute then sound.SoundGroup = state.original end
		end
		table.clear(heldSounds)
	end
end

local function shape(parent, x, y, w, h, color, alpha, angle, rounded)
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5,0.5)
	frame.Position = UDim2.fromScale(x,y)
	frame.Size = UDim2.fromScale(w,h)
	frame.BorderSizePixel = 0
	frame.BackgroundColor3 = color
	frame.BackgroundTransparency = alpha
	frame.Rotation = angle or 0
	frame.Parent = parent
	if rounded then
		local edge = Instance.new("UICorner")
		edge.CornerRadius = UDim.new(0.49,0)
		edge.Parent = frame
	end
	return frame
end

local function drawFace(parent, variant)
	local cold = variant == "lightShy" or variant == "phase"
	local coldEdge = if cold then Color3.fromRGB(120,175,227) else Color3.fromRGB(100,192,200)
	local hotEdge = Color3.fromRGB(227,113,45)
	local white = Color3.fromRGB(252,248,228)
	local function edge(x,y,w,h,rotation)
		shape(parent,x-.009,y-.009,w*1.9,h*1.60,hotEdge,.90,rotation,true)
		shape(parent,x+.009,y+.008,w*1.54,h*1.32,coldEdge,.76,rotation,true)
	end
	for i, x in {0.284,0.695} do
		local y = if i==1 then .301 else .265
		local tilt = if i==1 then -22 else 16
		local w,h = if i==1 then .044 else .052, if i==1 then .069 else .085
		edge(x,y,w,h,tilt)
		shape(parent,x,y,w*1.37,h*1.35,white,.8,tilt,true)
		shape(parent,x,y,w,h,white,.07,tilt,true)
		shape(parent,x+.011,y-.014,w*.5,h*.56,Color3.new(1,1,1),0,tilt+14,true)
	end
	for i = -10, 10 do
		local t=i/10
		local curve=math.abs(t)^1.65
		local x=.494+t*.327
		local y=.744-curve*.34-t*.018
		local irregular=(i*29%11)/11
		local angle=-t*42+(irregular-.5)*16
		local width=.017+irregular*.011
		local height=.038+(1-curve)*.115+irregular*.019
		edge(x,y,width*1.3,height*.80,angle)
		shape(parent,x,y-.038,.041+irregular*.007,.035,white,.35+curve*.42,-t*35,true)
		shape(parent,x,y,width,height,white,.075+curve*.36,angle,true)
		if i%3==0 then
			shape(parent,x+.015,y+.014,width*.46,height*.63,coldEdge,.38,angle+8,true)
		end
	end
end

local faces = {}
local sight = Instance.new("ScreenGui")
sight.Name = "SmilerSight"
sight.ScreenInsets = Enum.ScreenInsets.None
sight.DisplayOrder = 7
sight.ResetOnSpawn = false
sight.Parent = player:WaitForChild("PlayerGui")
local function attach(part)
	if not part:IsA("BasePart") then return end
	local kind = part:GetAttribute("Kind")
	local gui=shape(sight,.5,.5,0,0,Color3.new(),1)
	gui.Name="SmilerReflection"
	gui.Visible=false
	drawFace(gui, kind)
	faces[part] = { gui=gui, height=if kind=="wall" then 1.48 else 2.75, visible=false }
end
actors.ChildAdded:Connect(attach)
actors.ChildRemoved:Connect(function(part)
	local face=faces[part]
	if face then face.gui:Destroy();faces[part]=nil end
end)
for _, part in actors:GetChildren() do attach(part) end
RunService:BindToRenderStep("Level0SmilerProjection",Enum.RenderPriority.Camera.Value+13,function()
	local cam=workspace.CurrentCamera
	if not cam then return end
	local zoom=cam.ViewportSize.Y/(2*math.tan(math.rad(cam.FieldOfView)/2))
	for part, face in faces do
		local pixel,onScreen=cam:WorldToViewportPoint(part.Position)
		local visible=face.visible and onScreen and pixel.Z>0.3
		face.gui.Visible=visible
		if visible then
			local size=math.min(zoom*face.height/pixel.Z,cam.ViewportSize.Y*.6)
			face.gui.Position=UDim2.fromOffset(pixel.X,pixel.Y)
			face.gui.Size=UDim2.fromOffset(size*1.42,size)
		end
	end
end)

signal.OnClientEvent:Connect(function(action, kind)
	if action ~= "scare" then return end
	local reduced = player:GetAttribute("ReducedEffects")
	local gui = Instance.new("ScreenGui")
	gui.Name = "SmilerScare"
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.DisplayOrder = 75
	local backdrop = shape(gui,.5,.5,1,1,Color3.fromRGB(10,11,10),if reduced then .62 else .13)
	local face = shape(backdrop,.5,.49,if reduced then .28 else .48, .51,Color3.new(),1)
	if kind == "wanderer" then
		shape(face,.5,.52,.24,.79,Color3.fromRGB(24,22,19),.07,0,true)
		shape(face,.5,.23,.27,.3,Color3.fromRGB(24,22,19),.07,0,true)
	else
		drawFace(face,kind)
	end
	gui.Parent = player:WaitForChild("PlayerGui")
	local sounds = level:FindFirstChild("Sounds")
	local source = sounds and (sounds:FindFirstChild("Scream") or sounds:FindFirstChild("Static"))
	if source and not reduced then
		local sting = source:Clone()
		sting.Name = "SmilerSting"
		sting:SetAttribute("LongBlackoutAudible",true)
		sting.SoundGroup = nil
		sting.Looped = false
		sting.Volume = .46
		sting.Parent = SoundService
		sting:Play()
		Debris:AddItem(sting,2.2)
	end
	if not reduced then
		local cam = workspace.CurrentCamera
		if cam then cam:SetAttribute("VHSGlitch",os.clock()) end
		TweenService:Create(face,TweenInfo.new(.28,Enum.EasingStyle.Quad),{Size=UDim2.fromScale(.65,.70)}):Play()
	end
	Debris:AddItem(gui,if reduced then .38 else .53)
end)

local pools, clocks, previousShadows = {}, {}, {}
local raycasts = RaycastParams.new()
raycasts.FilterType = Enum.RaycastFilterType.Include
raycasts.FilterDescendantsInstances = { workspace:WaitForChild("Map") }
raycasts.RespectCanCollide = true
local faceRay = RaycastParams.new()
faceRay.FilterType = Enum.RaycastFilterType.Exclude
faceRay.RespectCanCollide = true
local function poolsNear(position, dark)
	local wanted = {}
	if dark then
		local count = 0
		for _, entry in Lights.near(position, 100) do
			if not entry.light then continue end
			local at = entry.position
			local cell = math.floor(at.X / 10) + math.floor(at.Z / 10) * 7
			if cell % 19 ~= 0 or wanted[cell] then continue end
			local shaded = false
			for part in faces do
				if part:GetAttribute("Kind") == "hall" and (part.Position-at).Magnitude < 43 then shaded=true; break end
			end
			if shaded then continue end
			count += 1
			if count > 5 then break end
			wanted[cell] = true
			if pools[cell] then continue end
			local floor = workspace:Raycast(at - Vector3.yAxis*2, -Vector3.yAxis*35, raycasts)
			if not floor or floor.Normal.Y < .8 then continue end
			local anchor = Instance.new("Part")
			anchor.Name = "DimFloorPool"
			anchor.Size = Vector3.one
			anchor.Position = floor.Position + Vector3.yAxis * 1.5
			anchor.Anchored, anchor.CanCollide, anchor.CanQuery, anchor.CanTouch, anchor.Transparency = true,false,false,false,1
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(163,153,106)
			light.Range, light.Brightness = 9, .38
			light.Parent = anchor
			anchor.Parent = localObjects
			pools[cell] = anchor
		end
	end
	for id, anchor in pools do
		if not wanted[id] then pools[id] = nil; anchor:Destroy() end
	end
end

local function glowClocks(on)
	if on then
		for _, clock in CollectionService:GetTagged("Level0Clock") do
			local face = clock.PrimaryPart
			if face and not clocks[face] then
				local glow = Instance.new("PointLight")
				glow.Name = "ClockAfterglow"
				glow.Range, glow.Brightness = 5.5,.31
				glow.Color = Color3.fromRGB(183,204,164)
				glow.Parent = face
				clocks[face] = glow
			end
		end
	else
		for _, glow in clocks do glow:Destroy() end
		table.clear(clocks)
	end
end

local ticks = 0
while task.wait(0.18) do
	local cam = workspace.CurrentCamera
	local c = player.Character
	local r = c and c:FindFirstChild("HumanoidRootPart")
	local main = r and r.Position.Y < 38 and r.Position.Y > -8 and not player:GetAttribute("SecretRoom")
	local dark = main and (level:GetAttribute("LongBlackoutUntil") or 0) > workspace:GetServerTimeNow()
	setQuiet(dark == true)
	grade.Enabled = dark == true
	local shadows = {}
	local aim = false
	local reduced = player:GetAttribute("ReducedEffects")
	faceRay.FilterDescendantsInstances = { actors, c }
	for part, face in faces do
		local kind = part:GetAttribute("Kind")
		local delta = cam and (part.Position - cam.CFrame.Position)
		local near = delta and delta.Magnitude < 105
		local clear = near and (delta.Magnitude < .05 or not workspace:Raycast(cam.CFrame.Position, delta, faceRay))
		face.visible = clear and kind ~= "ambush" and (part:GetAttribute("Lit") == true or reduced) or false
		if near and kind ~= "ambush" then
			aim = true
			if kind ~= "wall" then
				local radius = if kind == "hall" then 42 else 17
				for _, light in Lights.near(part.Position,radius) do shadows[light] = true end
			end
		end
	end
	for light in previousShadows do if not shadows[light] then Lights.setShadow(light,1) end end
	for light in shadows do if not previousShadows[light] then Lights.setShadow(light,0.035) end end
	previousShadows = shadows
	if aim and cam.CameraType ~= Enum.CameraType.Scriptable then signal:FireServer(cam.CFrame.LookVector) end
	ticks += 1
	if ticks % 5 == 1 then
		poolsNear(r and r.Position, dark)
		glowClocks(dark)
	end
end
