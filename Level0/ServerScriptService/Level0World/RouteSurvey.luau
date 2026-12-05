local Players = game:GetService("Players")
local PathfindingService = game:GetService("PathfindingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local RunService = game:GetService("RunService")

local level = ReplicatedStorage:WaitForChild("Level0")
local Lore = require(level:WaitForChild("Lore"))
local Placement = require(script.Parent:WaitForChild("Placement"))
local remote = Instance.new("RemoteEvent")
remote.Name = "RouteSurvey"
remote.Parent = level:WaitForChild("Remotes")
local Survey = {}
local last = {}
local sheet

local function physicalMap()
	if sheet then return sheet end
	local minX, minZ = Placement.MIN.X, Placement.MIN.Z
	local maxX, maxZ = Placement.MAX.X, Placement.MAX.Z
	local columns, rows = 48, 44
	local sx, sz = (maxX-minX)/columns, (maxZ-minZ)/rows
	local walk = {}
	for z=1,rows do
		local row = {}
		for x=1,columns do
			local wx,wz=minX+(x-.5)*sx,minZ+(z-.5)*sz
			local open = Placement.walkable(wx,wz)
			if not open then
				for _, offset in {Vector2.new(-.32,0),Vector2.new(.32,0),Vector2.new(0,-.32),Vector2.new(0,.32)} do
					if Placement.walkable(wx+offset.X*sx,wz+offset.Y*sz) then open=true;break end
				end
			end
			table.insert(row, if open then "1" else "0")
		end
		table.insert(walk,table.concat(row))
	end
	sheet={minX=minX,minZ=minZ,maxX=maxX,maxZ=maxZ,columns=columns,rows=rows,walk=walk}
	return sheet
end

local function display(ctx, p, marker)
	local events = ServerStorage:FindFirstChild("Level0Events")
	local bindable = events and events:FindFirstChild("ExitClues")
	local ok, data = pcall(function() return bindable and bindable:Invoke() end)
	data = if ok then data else nil
	local places = {}
	local entrance = workspace:FindFirstChildWhichIsA("SpawnLocation")
	if entrance then table.insert(places,{ label="Arrival", point=entrance.Position, kind="anchor", sector=Lore.sector(entrance.Position) }) end
	local maintenance=ctx.maintenance and ctx.maintenance.portal and ctx.maintenance.portal.front
	local breaker=if maintenance then maintenance.Position else ctx.breakerInLevel
	if typeof(breaker)=="Vector3" then table.insert(places,{ label="Maintenance",point=breaker,kind="power",sector=Lore.sector(breaker) }) end
	local authorized
	for _, candidate in data and data.survey or {} do
		if candidate.authorized then authorized = candidate.position end
		table.insert(places,{
			label=if candidate.authorized then "Confirmed exit" else "Decoy exit",
			point=candidate.position,kind=if candidate.authorized then "exit" else "decoy",sector=candidate.sector,
		})
	end
	local powerState = level:GetAttribute("ExitState")
	local target = if not powerState or powerState == "SEALED" then breaker else authorized
	local route = {}
	local character = p.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local from = if root and root.Position.Y<100 then root.Position else marker or (entrance and entrance.Position)
	if typeof(from)=="Vector3" and typeof(target)=="Vector3" then
		local path=PathfindingService:CreatePath({AgentRadius=2,AgentHeight=5.5,AgentCanJump=false,WaypointSpacing=18})
		local found=pcall(function() path:ComputeAsync(from,target) end)
		if found and path.Status==Enum.PathStatus.Success then
			for _, step in path:GetWaypoints() do table.insert(route,step.Position) end
		end
		path:Destroy()
	end
	if not p.Parent then return end
	remote:FireClient(p,"map",{
		grid=physicalMap(), seed=ctx.seed, markers=places, anchor=marker,
		power=powerState, route=route,
	})
end

function Survey.addPrompt(ctx, host, object, action, kind, hasCopy)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = if kind=="terminal" then "CachedRouteMap" else "SearchRouteMap"
	prompt.ActionText,prompt.ObjectText=action,object
	prompt.MaxActivationDistance=if kind=="terminal" then 7 else 8
	prompt.RequiresLineOfSight=false
	prompt.HoldDuration=if kind=="terminal" then .4 else .7
	if kind=="terminal" then
		prompt.KeyboardKeyCode=Enum.KeyCode.G
		prompt.GamepadKeyCode=Enum.KeyCode.ButtonX
	end
	prompt.Parent=host
	prompt.Triggered:Connect(function(p)
		local c=p.Character
		local r=c and c:FindFirstChild("HumanoidRootPart")
		local h=c and c:FindFirstChildOfClass("Humanoid")
		local at=if host:IsA("Attachment") then host.WorldPosition else host.Position
		if not r or not h or h.Health<=0 or (r.Position-at).Magnitude>10 or c:GetAttribute("Hidden") then return end
		local t=os.clock()
		if t-(last[p] or -100)<.75 then return end
		last[p]=t
		if hasCopy then
			local marker=if at.Y<100 then r.Position else ctx.securitySurveyAt
			display(ctx,p,marker)
		else
			remote:FireClient(p,"empty")
		end
	end)
	return prompt
end

function Survey.cabinets(ctx)
	local rng=Random.new(ctx.seed+71937)
	local ordinary, security={},{}
	for _, obj in ctx.root:GetDescendants() do
		if obj:IsA("Model") and obj.Name=="FilingCabinet" then
			local part=obj:FindFirstChildWhichIsA("BasePart",true)
			if part then table.insert(if obj:FindFirstAncestor("SecurityOffice") then security else ordinary,part) end
		end
	end
	local forced=if #ordinary>0 then rng:NextInteger(1,#ordinary) else 0
	for i, cabinet in ordinary do
		Survey.addPrompt(ctx,cabinet,"Filing cabinet","Search drawers","cabinet",i==forced or rng:NextNumber()<.26)
	end
	for _, cabinet in security do
		Survey.addPrompt(ctx,cabinet,"Security files","Search drawers","cabinet",rng:NextNumber()<.78)
	end
	if RunService:IsStudio() then
		local hook=Instance.new("BindableFunction")
		hook.Name="SurveyStudio"
		hook.OnInvoke=function(p) display(ctx,p,nil) return true end
		hook.Parent=ServerStorage
	end
	return #ordinary+#security
end

Players.PlayerRemoving:Connect(function(p) last[p]=nil end)

return Survey
