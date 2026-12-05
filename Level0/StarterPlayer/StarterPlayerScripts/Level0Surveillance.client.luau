-- One feed at a time. Recorded entries are transcribed archive frames, never live geometry.
local Players = game:GetService("Players")
local CAS = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Input = game:GetService("UserInputService")
local Run = game:GetService("RunService")
local player = Players.LocalPlayer
local level = game.ReplicatedStorage:WaitForChild("Level0")
local remote = level:WaitForChild("Remotes"):WaitForChild("Security")
local tags = game:GetService("CollectionService")
local session
local function make(class, props, parent)
	local v = Instance.new(class)
	for k, value in props do v[k] = value end
	v.Parent = parent
	return v
end
local ink = Color3.fromRGB(201,218,197)
-- The archive has its own small staged scene: it can never expose live players or the real exit.
local function archiveStill(parent)
	local view=make("ViewportFrame",{Name="RecoveredFrame",AnchorPoint=Vector2.new(.5,0),Position=UDim2.fromScale(.5,.08),Size=UDim2.fromScale(.81,.60),BackgroundColor3=Color3.fromRGB(34,39,31),BorderSizePixel=0,Ambient=Color3.fromRGB(108,117,91),LightColor=Color3.fromRGB(193,199,159),LightDirection=Vector3.new(-.6,-1,.45)},parent)
	local function part(sz,pos,col)
		return make("Part",{Size=sz,Position=pos,Color=col,Anchored=true,CanCollide=false,CastShadow=false,Material=Enum.Material.SmoothPlastic},view)
	end
	local v,rgb=Vector3.new,Color3.fromRGB
	part(v(17,.4,21),v(0,-.2,0),rgb(98,90,68))
	part(v(17,10,.4),v(0,5,-8),rgb(158,151,111))
	part(v(.4,10,21),v(-8.4,5,0),rgb(126,121,88))
	part(v(.4,10,21),v(8.4,5,0),rgb(126,121,88))
	part(v(4.8,7.5,.2),v(-2,3.75,-7.68),rgb(91,89,68))
	part(v(.24,.33,.2),v(-.24,3.15,-7.48),rgb(190,178,124))
	part(v(2.8,.75,.10),v(-2,5.5,-7.5),rgb(174,170,141))
	for i=1,3 do part(v(2.15,1.95,2),v(4.4,i*1.95-.97,-6.4),rgb(138-i*5,123-i*5,86)) end
	local cam=make("Camera",{CFrame=CFrame.lookAt(v(6.8,8.6,8.5),v(-.8,2.4,-6.1)),FieldOfView=64},view)
	view.CurrentCamera=cam
	return view
end
local function close(notify)
	local s = session
	if not s then return end
	session = nil
	Run:UnbindFromRenderStep("Level0SecurityFeed")
	CAS:UnbindAction("SecurityNavigation")
	s.gui:Destroy()
	local cam = workspace.CurrentCamera
	if cam == s.cam and cam.CameraType == Enum.CameraType.Scriptable
		and not player.PlayerGui:FindFirstChild("ScrapMonsterDeath") then
		cam.CFrame = s.pose
		cam.Focus = s.focus
		cam.CameraType = s.kind
	end
	if s.selected and s.selected.Parent then GuiService.SelectedObject = s.selected end
	player:SetAttribute("ViewingSecurity", nil)
	if notify then remote:FireServer("close") end
end
-- Low sanity only: this client's RECORDED still gets one wrong detail, a dark featureless figure by the door.
-- It lives inside the staged archive ViewportFrame only, so LIVE feeds and other players never see it.
local function setFalseFootage(view, show)
	local old = view:FindFirstChild("WrongFigure")
	if not show then
		if old then old:Destroy() end
		return
	end
	if old then return end
	local fig = make("Model",{Name="WrongFigure"},view)
	local function piece(shape,sz,pos)
		return make("Part",{Shape=shape,Size=sz,Position=pos,Color=Color3.fromRGB(9,10,9),Anchored=true,CanCollide=false,CastShadow=false,Material=Enum.Material.SmoothPlastic},fig)
	end
	piece(Enum.PartType.Block,Vector3.new(1.5,3.1,.8),Vector3.new(1.1,3.15,-7))
	piece(Enum.PartType.Block,Vector3.new(1.2,1.6,.6),Vector3.new(1.1,.8,-7))
	piece(Enum.PartType.Ball,Vector3.new(1,1.1,1),Vector3.new(1.1,5.25,-7))
end
local function display()
	local s = session
	if not s then return end
	local f = s.feeds[s.index]
	local live = f.mode == "LIVE" and typeof(f.eye) == "Vector3" and typeof(f.at) == "Vector3" and (f.eye-f.at).Magnitude > .1
	s.shot = if live then CFrame.lookAt(f.eye,f.at) else nil
	s.title.Text = string.format("%s   /   %s", tostring(f.name), if live then "LIVE" elseif f.mode == "RECORDED" then "RECORDED" else "OFFLINE")
	s.caption.Text = if live then string.format("%s   ·   %s   ·   %s", f.label, f.sector, if s.motion[s.index] then "MOTION DETECTED" else "NO MOTION") else "ARCHIVE CHANNEL  /  NO LIVE MOTION DATA"
	s.archive.Visible = not live
	s.still.Visible = not live and f.mode=="RECORDED"
	local sanity = level:GetAttribute("Sanity")
	setFalseFootage(s.still, not live and f.mode=="RECORDED" and type(sanity)=="number" and sanity <= 35)
	s.archive.Text = if f.mode == "RECORDED" then "TAPE 7    02:14:08    /    RECOVERED STILL 017\nFacilities door shut. Dispatch stamp dated tomorrow." else "NO SIGNAL"
end
local function advance(step)
	if session then session.index = (session.index - 1 + step) % #session.feeds + 1 display() end
end
remote.OnClientEvent:Connect(function(action, payload, motion)
	if action == "close" then close(false) return end
	if action == "status" then
		if session then
			local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			for _,m in tags:GetTagged("ScrapMonster") do
				if root and m:IsA("Model") and (m:GetPivot().Position-root.Position).Magnitude<35 then close(true) return end
			end
			session.motion=payload or {}
			display()
		end
		return
	end
	if action ~= "open" or type(payload) ~= "table" or #payload == 0 then return end
	close(false)
	local cam = workspace.CurrentCamera
	local gui = make("ScreenGui",{Name="SecurityViewer",ResetOnSpawn=false,DisplayOrder=35},player.PlayerGui)
	local s = {gui=gui,cam=cam,kind=cam.CameraType,pose=cam.CFrame,focus=cam.Focus,selected=GuiService.SelectedObject,feeds=payload,index=1,motion=motion or {}}
	session=s
	local function label(name,position,size,parent)
		return make("TextLabel",{Name=name,Position=position,Size=size,BackgroundColor3=Color3.fromRGB(19,26,23),TextColor3=ink,Font=Enum.Font.Code,TextSize=16,TextWrapped=true,BorderSizePixel=0},parent)
	end
	s.archive = label("Archive",UDim2.fromScale(0,0),UDim2.fromScale(1,1),gui)
	s.archive.TextYAlignment = Enum.TextYAlignment.Bottom
	make("UIPadding",{PaddingBottom=UDim.new(0,102)},s.archive)
	s.still=archiveStill(s.archive)
	s.title = label("Feed",UDim2.fromScale(0,0),UDim2.new(1,0,0,36),gui)
	s.caption = label("Caption",UDim2.new(0,0,1,-94),UDim2.new(1,0,0,42),gui)
	local actions = {{"Previous",function() advance(-1) end},{"Next",function() advance(1) end},{"Close",function() close(true) end}}
	for i,item in actions do
		local b=make("TextButton",{Name=item[1],Text=item[1],Size=UDim2.new(1/3,-4,0,46),Position=UDim2.new((i-1)/3,2,1,-48),BackgroundColor3=Color3.fromRGB(39,46,41),TextColor3=ink,TextSize=18,Font=Enum.Font.Code,BorderSizePixel=0,Modal=true},gui)
		b.Activated:Connect(item[2])
		if i==2 and Input.PreferredInput==Enum.PreferredInput.Gamepad then GuiService.SelectedObject=b end
	end
	CAS:BindActionAtPriority("SecurityNavigation",function(_,state,input)
		if state==Enum.UserInputState.Begin then
			local key=input.KeyCode
			if key==Enum.KeyCode.ButtonB or key==Enum.KeyCode.Backspace then close(true)
			else advance(if key==Enum.KeyCode.Left or key==Enum.KeyCode.ButtonL1 then -1 else 1) end
		end
		return Enum.ContextActionResult.Sink
	end,false,3100,Enum.KeyCode.Left,Enum.KeyCode.Right,Enum.KeyCode.ButtonL1,Enum.KeyCode.ButtonR1,Enum.KeyCode.ButtonB,Enum.KeyCode.Backspace)
	player:SetAttribute("ViewingSecurity",true)
	cam.CameraType=Enum.CameraType.Scriptable
	display()
	Run:BindToRenderStep("Level0SecurityFeed",Enum.RenderPriority.Camera.Value+8,function()
		local hum=player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if not hum or hum.Health<=0 or workspace.CurrentCamera~=cam or player.PlayerGui:FindFirstChild("ScrapMonsterDeath") then close(true) return end
		if s.shot then cam.CFrame=s.shot cam.Focus=CFrame.new(s.feeds[s.index].at) end
	end)
end)
player.CharacterRemoving:Connect(function() close(true) end)
level:GetAttributeChangedSignal("ExitState"):Connect(function()
	if level:GetAttribute("ExitState")=="OPENING" then close(true) end
end)
for _,attr in {"RestartAt","ExitAt"} do level:GetAttributeChangedSignal(attr):Connect(function() close(true) end) end
script.Destroying:Connect(function() close(true) end)