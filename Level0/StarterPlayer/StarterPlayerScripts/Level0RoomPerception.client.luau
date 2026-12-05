-- Local room cues. The server supplies authored landmarks; nothing here moves players or doors.
local Players = game:GetService("Players")
local player = Players.LocalPlayer
local level = game.ReplicatedStorage:WaitForChild("Level0")
local annex = workspace:WaitForChild("Level0World"):WaitForChild("Annex")
local rng = Random.new()
local gui = Instance.new("ScreenGui")
gui.Name = "RoomCues"
gui.ResetOnSpawn = false
gui.DisplayOrder = 8
gui.Parent = player:WaitForChild("PlayerGui")
local caption = Instance.new("TextLabel")
caption.Name = "Caption"
caption.AnchorPoint = Vector2.new(.5,1)
caption.Position = UDim2.fromScale(.5,.80)
caption.Size = UDim2.new(.76,0,0,38)
caption.BackgroundColor3 = Color3.fromRGB(24,23,19)
caption.BackgroundTransparency = .16
caption.Font = Enum.Font.Code
caption.TextColor3 = Color3.fromRGB(229,222,196)
caption.TextWrapped = true
caption.TextSize = 16
caption.Visible = false
caption.Parent = gui
local untilCaption, nextMajor, lastRoom = 0, 0, nil
local figure, melody, expires, seen, unseenAt
local dimmed = {}
local lastCircuit
local visitedOriginal = false
local function say(text)
	caption.Text=text
	caption.Visible=true
	untilCaption=os.clock()+3.5
end
local function clear()
	for light,original in dimmed do if light.Parent then light.Brightness=original end end
	table.clear(dimmed)
	if figure then
		figure:Destroy() figure=nil
		if player:GetAttribute("LocalObserverOwner")=="Waiting" then player:SetAttribute("LocalObserverOwner",nil) end
	end
	if melody then melody:Destroy() melody=nil end
	caption.Visible=false
end
local function reset()
	clear()
	lastRoom=nil
	lastCircuit=nil
	visitedOriginal=false
	nextMajor=os.clock()+12
end
local function observer(point, eye)
	if player:GetAttribute("LocalObserverOwner") then return end
	player:SetAttribute("LocalObserverOwner","Waiting")
	local shell=Instance.new("Model")
	shell.Name="WaitingObserver"
	local base=CFrame.lookAt(point,Vector3.new(eye.X,point.Y,eye.Z))
	local function piece(name,size,offset,round)
		local part=Instance.new("Part")
		part.Name=name
		part.Size=size
		part.CFrame=base*offset
		part.Anchored=true
		part.CanCollide=false
		part.CanTouch=false
		part.CanQuery=false
		part.CastShadow=false
		part.Material=Enum.Material.Fabric
		part.Color=Color3.fromRGB(30,29,26)
		if round then part.Shape=Enum.PartType.Ball end
		part.Parent=shell
	end
	piece("Head",Vector3.new(.86,1.03,.8),CFrame.new(.05,2.02,0)*CFrame.Angles(0,0,.06),true)
	piece("Coat",Vector3.new(1.57,2.75,.77),CFrame.new(0,.31,0),false)
	for _,side in {-1,1} do
		piece("Sleeve",Vector3.new(.42,2.2,.5),CFrame.new(side*.91,.08,0)*CFrame.Angles(0,0,side*.04),false)
		piece("Leg",Vector3.new(.53,2,.56),CFrame.new(side*.37,-1.93,0),false)
	end
	shell.Parent=workspace
	figure=shell
	expires=os.clock()+9
	seen=false
	unseenAt=nil
end
local function openUI()
	local pg=player.PlayerGui
	local journal=pg:FindFirstChild("Level0Journal")
	if journal then for _,v in journal:GetChildren() do if v:IsA("Frame") and v.Visible then return true end end end
	return player:GetAttribute("ViewingSecurity") or player:GetAttribute("ReadingTerminal") or pg:FindFirstChild("ScrapMonsterDeath")
end
local echoHost
local function clearEcho()
	if echoHost then echoHost:Destroy() echoHost=nil end
end
level.Remotes:WaitForChild("ResidualEcho").OnClientEvent:Connect(function(name,at,familiar)
	local labels={PhoneRing="A handset rings once behind you.",DoorCreak="A locker handle lifts behind you.",Typing="A key strikes in the empty office.",Footsteps="One last footstep follows yours."}
	local label=labels[name]
	local c=player.Character
	local camera=workspace.CurrentCamera
	if not label or not c or openUI() or c:GetAttribute("Hidden") or not camera or camera:GetAttribute("EpisodeActive") then return end
	local template=level.Sounds:FindFirstChild(name)
	if not template or typeof(at)~="Vector3" then return end
	clearEcho()
	local host=Instance.new("Part")
	host.Name="ResidualEcho" host.Anchored=true host.CanCollide=false host.CanQuery=false host.CanTouch=false host.Transparency=1 host.Position=at
	host.Parent=workspace echoHost=host
	local cue=template:Clone()
	cue.Looped=false cue.Volume=.13 cue.RollOffMinDistance=5 cue.RollOffMaxDistance=100 cue.Parent=host cue:Play()
	say("["..label..(if familiar then " The rhythm is familiar." else "").."]")
	task.delay(2.3,function() if echoHost==host then clearEcho() end end)
end)
player.CharacterRemoving:Connect(clearEcho)
level:GetAttributeChangedSignal("LevelStart"):Connect(clearEcho)
level:GetAttributeChangedSignal("ExitAt"):Connect(clearEcho)
player.CharacterRemoving:Connect(reset)
level:GetAttributeChangedSignal("RestartAt"):Connect(reset)
level:GetAttributeChangedSignal("ExitAt"):Connect(reset)
script.Destroying:Connect(function() clear() gui:Destroy() end)
local bounds={}
local function index(room)
	if room:IsA("Model") and (room.Name=="NullHall" or room.Name=="WaitingArea" or room.Name=="ListeningRoom" or room.Name=="Room214" or room.Name=="Room214B" or room.Name=="Maintenance") then
		local cf,size=room:GetBoundingBox()
		bounds[room]={cf=cf,half=size*.5}
	end
end
-- WorldBuilt is published after geometry and all room attributes exist.
while not level:GetAttribute("WorldBuilt") do task.wait(.25) end
for _,room in annex:GetChildren() do index(room) end
while task.wait(.2) do
	local now=os.clock()
	if now>untilCaption then caption.Visible=false end
	local ch=player.Character
	local root=ch and ch:FindFirstChild("HumanoidRootPart")
	local hum=ch and ch:FindFirstChildOfClass("Humanoid")
	local cam=workspace.CurrentCamera
	local state=level:GetAttribute("ExitState")
	if not root or not hum or hum.Health<=0 or not cam or state=="OPENING" or state=="OPEN" or openUI() or ch:GetAttribute("Hidden")
		or cam:GetAttribute("PhantomActive") or cam:GetAttribute("EpisodeActive") or (cam:GetAttribute("VHSInterference") or 0)>.25 then
		clear()
		continue
	end
	local room
	for model,box in bounds do
		local p=box.cf:PointToObjectSpace(root.Position)
		if math.abs(p.X)<=box.half.X and math.abs(p.Y)<=box.half.Y and math.abs(p.Z)<=box.half.Z then room=model break end
	end
	if room~=lastRoom then
		clear()
		lastRoom=room
		if room then
			if room.Name=="Room214" then
				visitedOriginal=true
			elseif room.Name=="Room214B" and visitedOriginal then
				if (level:GetAttribute("Sanity") or 100)<35 and now>=nextMajor then
					nextMajor=now+150
					if not player:GetAttribute("ReducedEffects") then
						for _,lamp in room:GetDescendants() do
							if lamp:IsA("PointLight") then dimmed[lamp]=lamp.Brightness lamp.Brightness*=.55 end
						end
					end
					expires=now+5
					say("The calendar is a month ahead. The desk is still set for yesterday.")
				else
					say("The calendar reads November.")
				end
			elseif room:GetAttribute("QuietHall") then
				say("[The ventilation hum fades down this corridor.]")
			elseif now>=nextMajor and room:GetAttribute("ListeningRoom") and (level:GetAttribute("Sanity") or 100)<35 then
				local grille=room:GetAttribute("GrillePosition")
				local source=level.Sounds:FindFirstChild("Lullaby")
				if typeof(grille)=="Vector3" and source then
					local host=Instance.new("Part")
					host.Transparency=1 host.Anchored=true host.CanCollide=false host.CanTouch=false host.CanQuery=false
					host.Position=grille host.Name="LocalListeningGrille" host.Parent=workspace
					local sound=source:Clone()
					sound.Volume=.16 sound.PlaybackSpeed=.86 sound.RollOffMaxDistance=34 sound.Parent=host require(level.ServiceChime)(sound)
					melody=host expires=now+8 nextMajor=now+155
					say("[A slow melody comes from the empty wall grille.]")
				end
			end
		end
	end
	local point=room and room:GetAttribute("ObserverSpot")
	if typeof(point)=="Vector3" then
		local dist=(root.Position-point).Magnitude
		local _,visible=cam:WorldToViewportPoint(point)
		local params=RaycastParams.new()
		params.FilterType=Enum.RaycastFilterType.Exclude params.FilterDescendantsInstances={ch}
		local blocked=workspace:Raycast(cam.CFrame.Position,point-cam.CFrame.Position,params)~=nil
		if figure then
			if visible and not blocked then seen=true unseenAt=nil elseif seen then unseenAt=unseenAt or now end
			if now>=expires or dist<32 or (unseenAt and now-unseenAt>.55) then clear() end
		elseif now>=nextMajor and dist>=40 and dist<=90 and not blocked then
			nextMajor=now+150
			if rng:NextNumber()<.55 or (game:GetService("RunService"):IsStudio() and player:GetAttribute("ProbeObserver")==true) then
				observer(point,root.Position)
			end
		end
	end
	if (melody or next(dimmed)) and now>=expires then clear() end
	if room and room.Name=="Maintenance" then
		local blackout=level:GetAttribute("BlackoutStart")
		local length=level:GetAttribute("BlackoutLength")
		local down=type(blackout)=="number" and type(length)=="number" and workspace:GetServerTimeNow()-blackout<length
		local circuit=if down then "outage" elseif state=="POWERED" then "live" else "standby"
		if circuit~=lastCircuit then
			lastCircuit=circuit
			say(if down then "[The overhead circuit falls silent.]" elseif circuit=="live" then "[Main breaker on. Exit circuit energized.]" else "[Service lights on. Exit circuit awaiting power.]")
		end
	else
		lastCircuit=nil
	end
end