-- Optional blackout annex. Only the entrance expires; the interior return lever is permanent.
local Players=game:GetService("Players")
local level=game.ReplicatedStorage:WaitForChild("Level0")
local worldScript=game.ServerScriptService:WaitForChild("Level0World")
local Placement=require(worldScript:WaitForChild("Placement"))
local Kit=require(worldScript:WaitForChild("PropKit"))
while not level:GetAttribute("WorldBuilt") do task.wait(.25) end
local world=workspace:WaitForChild("Level0World")
local socket=Placement.wallSpot({width=7,depth=1,height=10,front=10,clear=26,tries=160})
if not socket then warn("[DeadLetter] No safe doorway this seed") return end
local origin=CFrame.new(0,3200,0)
while #workspace:GetPartBoundsInBox(origin,Vector3.new(40,32,48))>0 do origin+=Vector3.new(64,0,0) end
Placement.reserve(socket.Position,26)
local model=Kit.model("DeadLetterOffice",world)
local door=Kit.model("DL17",model)
door:SetAttribute("PortalId","DL17")
local cf,v,rgb=CFrame.new,Vector3.new,Color3.fromRGB
local function piece(parent,name,size,at,color,material,solid)
	local p=Instance.new("Part")
	p.Name=name p.Size=size p.CFrame=at p.Color=color p.Material=material
	p.Anchored=true p.CanCollide=solid p.CanTouch=false p.CanQuery=solid p.Parent=parent
	return p
end
local function sign(part,text)
	local gui=Instance.new("SurfaceGui") gui.Face=Enum.NormalId.Front gui.PixelsPerStud=45 gui.SizingMode=Enum.SurfaceGuiSizingMode.PixelsPerStud gui.Parent=part
	local txt=Instance.new("TextLabel") txt.BackgroundTransparency=1 txt.Size=UDim2.fromScale(.96,.96) txt.Position=UDim2.fromScale(.02,.02)
	txt.Font=Enum.Font.Code txt.TextColor3=rgb(41,39,32) txt.TextScaled=true txt.TextWrapped=true txt.Text=text txt.Parent=gui
end
local function prompt(part,action,object)
	local p=Instance.new("ProximityPrompt") p.ActionText=action p.ObjectText=object p.HoldDuration=.35 p.MaxActivationDistance=8 p.RequiresLineOfSight=false p.Parent=part return p
end
local metal,wood,carpet=Enum.Material.Metal,Enum.Material.Wood,Enum.Material.Fabric
local leaf=piece(door,"Door",v(4.8,8.4,.16),socket*cf(0,4.2,-.05),rgb(93,85,64),wood,false)
piece(door,"Handle",v(.25,.3,.5),socket*cf(1.7,3.6,-.25),rgb(153,126,65),metal,false)
local plate=piece(door,"Plate",v(3,1.1,.08),socket*cf(0,5.9,-.21),rgb(201,194,161),metal,false)
sign(plate,"DEAD LETTERS\n17")
local enter=prompt(leaf,"Enter","Undelivered mail")
local room=Kit.model("SortingOffice",model)
local function wall(name,size,x,y,z,color,material) return piece(room,name,size,origin*cf(x,y,z),color,material,true) end
wall("Carpet",v(25,1,29),0,-.5,0,rgb(127,114,81),carpet)
for _,side in {-1,1} do
	wall("Partition",v(1,12,29),side*12,6,0,rgb(172,160,117),Enum.Material.Plaster)
	wall("Partition",v(25,12,1),0,6,side*14,rgb(181,169,126),Enum.Material.Plaster)
end
wall("Acoustic ceiling",v(25,1,29),0,12,0,rgb(181,177,157),Enum.Material.Plaster)
local tube=wall("Sorting light",v(6,.3,1),0,11.4,1,rgb(235,225,182),Enum.Material.Neon)
local light=Instance.new("PointLight") light.Brightness=1.5 light.Range=33 light.Color=rgb(248,225,168) light.Parent=tube
local desk,top=Kit.desk(origin*cf(-5,0,6),room)
Kit.plainChair(origin*cf(-5,0,3),room,false)
Kit.papers(top*cf(-1,0,0),room,4,1.1,Random.new(17))
Kit.filingCabinet(origin*cf(8,0,9),room,true)
Kit.box(origin*cf(8,0,6),room,v(2.4,1.5,2),false)
for row=1,3 do wall("Pigeonholes",v(9,.2,1.8),-4,3+row*1.25,12.5,rgb(113,84,55),wood) end
for col=0,4 do wall("Divider",v(.15,3.75,1.8),-8+col*2,5.5,12.5,rgb(112,83,54),wood) end
local ledger=piece(room,"Ledger",v(2,.12,1.35),top*cf(1,.12,0),rgb(89,67,44),wood,false)
local read=prompt(ledger,"Read","Returned correspondence")
local back=wall("ReturnDoor",v(5,8,.3),0,4,-13.3,rgb(107,97,73),wood)
local backPlate=piece(room,"ReturnPlate",v(3,1,.1),origin*cf(0,5.7,-13)*CFrame.Angles(0,math.pi,0),rgb(200,195,168),metal,false)
sign(backPlate,"RETURN TO FLOOR")
local leave=prompt(back,"Return","Original corridor")
local state="DORMANT"
local occupants={}
local enteredAt={}
door:SetAttribute("MaxStay",150) -- like every other room: not a place to wait out the monster
local firstRead={}
local revision=0
ledger:SetAttribute("DocumentId","DL17-RETURN-SLIP")
local function setState(nextState)
	state=nextState
	door:SetAttribute("State",state)
	local visible=state=="REVEALING" or state=="OPEN"
	enter.Enabled=state=="OPEN"
	for _,obj in door:GetDescendants() do
		if obj:IsA("BasePart") then obj.Transparency=if visible then 0 else 1 elseif obj:IsA("SurfaceGui") then obj.Enabled=visible end
	end
end
local function root(p)
	local c=p.Character local h=c and c:FindFirstChildOfClass("Humanoid")
	return h and h.Health>0 and c:FindFirstChild("HumanoidRootPart")
end
local function release(p)
	occupants[p]=nil
	enteredAt[p]=nil
	-- an expired door stays put until the next blackout's fade, so it never vanishes in plain sight
end
local function access(p,part)
	local r=root(p)
	return r and (part.Position-r.Position).Magnitude<=10 and not p.Character:GetAttribute("Hidden")
end
local box=OverlapParams.new() box.RespectCanCollide=true
local function returnPoint(p)
	box.FilterDescendantsInstances={p.Character,door}
	for _,offset in {v(0,3.5,-5),v(0,3.5,-8),v(3,3.5,-5),v(-3,3.5,-5)} do
		local dest=socket*cf(offset)
		if Placement.walkable(dest.X,dest.Z) and #workspace:GetPartBoundsInBox(dest,v(3,5,3),box)==0 then return dest end
	end
	local spawnPoint=workspace:FindFirstChildWhichIsA("SpawnLocation",true)
	return spawnPoint and spawnPoint.CFrame*cf(0,4,0)
end
enter.Triggered:Connect(function(p)
	if state~="OPEN" or occupants[p] or not access(p,leaf) or not returnPoint(p) then return end
	occupants[p]=p.Character
	enteredAt[p]=os.clock()
	p.Character:PivotTo(origin*cf(0,3.5,-8))
end)
leave.Triggered:Connect(function(p)
	if not access(p,back) then return end
	local dest=returnPoint(p)
	if dest then p.Character:PivotTo(dest) release(p) end
end)
read.Triggered:Connect(function(p)
	if occupants[p] and access(p,ledger) then
		local old=firstRead[p]
		if old==nil then firstRead[p]=revision end
		local body=if old and revision>old then
			"Seventeen desks. Sixteen envelopes. Someone circled the empty desk and wrote: please forward the employee."
			else "Seventeen envelopes. Sixteen desks. The last envelope came back with a forwarding address in my handwriting. I had not opened it."
		level.Remotes.Journal:FireClient(p,"paper",{kind="RETURN SLIP",title="No such department",text=body,foot="DL-17   /   Facilities: a genuine exit repeats your knock count."})
	end
end)
-- Another game system may move a living character out without firing CharacterRemoving.
-- Keep the egress open, and retire only the stale occupancy record.
task.spawn(function()
	while model.Parent do
		task.wait(1)
		for player,character in occupants do
			local r=root(player)
			local p=r and origin:PointToObjectSpace(r.Position)
			if character~=player.Character or not p or math.abs(p.X)>15 or math.abs(p.Z)>17 or p.Y < -3 or p.Y > 16 then
				release(player)
			elseif os.clock()-(enteredAt[player] or os.clock())>(door:GetAttribute("MaxStay") or 150) then
				local dest=returnPoint(player)
				if dest then
					character:PivotTo(dest)
					release(player)
					level.Remotes.Notice:FireClient(player,"Anomaly","THE ROOM LETS YOU GO","it doesn't like guests who stay",2.5)
				end
			end
		end
	end
end)
Players.PlayerRemoving:Connect(function(p) release(p) firstRead[p]=nil end)
local function bind(p) p.CharacterRemoving:Connect(function() release(p) end) end
Players.PlayerAdded:Connect(bind) for _,p in Players:GetPlayers() do bind(p) end
local token=0
local function close()
	token+=1
	setState(if next(occupants) then "CLOSING_PENDING" else "CLOSED")
end
setState("DORMANT")
level:GetAttributeChangedSignal("RestartAt"):Connect(function() table.clear(firstRead) revision=0 close() end)
level:GetAttributeChangedSignal("BlackoutStart"):Connect(function()
	local start=level:GetAttribute("BlackoutStart")
	if type(start)~="number" then return end
	-- wait for the picture to fade to black (Level0Shifts), so the door never pops in or out in view
	task.delay(math.max(0,start+2.32-workspace:GetServerTimeNow()),function()
		if level:GetAttribute("BlackoutStart")~=start then return end
		revision+=1
		if state=="OPEN" or state=="REVEALING" or state=="CLOSING_PENDING" then close() return end
		for _,p in Players:GetPlayers() do local r=root(p) if r and (r.Position-leaf.Position).Magnitude<32 then return end end
		token+=1 local expected=token setState("REVEALING")
		task.delay(.8,function() if token==expected then setState("OPEN") end end)
	end)
end)
