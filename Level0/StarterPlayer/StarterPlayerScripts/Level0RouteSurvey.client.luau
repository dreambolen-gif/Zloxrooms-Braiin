local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local level = ReplicatedStorage:WaitForChild("Level0")
local remote = level:WaitForChild("Remotes"):WaitForChild("RouteSurvey")
local palette = {
	paper=Color3.fromRGB(227,217,174), ink=Color3.fromRGB(35,36,29),
	grid=Color3.fromRGB(187,177,135), land=Color3.fromRGB(163,159,116),
	exit=Color3.fromRGB(30,95,62), power=Color3.fromRGB(142,76,31),
	decoy=Color3.fromRGB(136,52,43), player=Color3.fromRGB(50,130,148),
}

local function make(class, properties, parent)
	local object = Instance.new(class)
	for name,value in properties do object[name]=value end
	object.Parent=parent
	return object
end

local function label(parent, text, size, color, bold)
	return make("TextLabel",{
		BackgroundTransparency=1,Text=text,TextSize=size,TextColor3=color,
		Font=if bold then Enum.Font.GothamBold else Enum.Font.Code,
		TextXAlignment=Enum.TextXAlignment.Left,TextWrapped=true,
	},parent)
end

local gui=make("ScreenGui",{Name="RouteSurvey",ResetOnSpawn=false,DisplayOrder=46},player:WaitForChild("PlayerGui"))
local shade=make("Frame",{Name="Sheet",Size=UDim2.fromScale(1,1),BackgroundColor3=Color3.fromRGB(9,11,8),BackgroundTransparency=.28,Visible=false,Active=true},gui)
local paper=make("Frame",{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),Size=UDim2.fromScale(.90,.85),BackgroundColor3=palette.paper,BorderSizePixel=0},shade)
make("UISizeConstraint",{MinSize=Vector2.new(200,210),MaxSize=Vector2.new(700,596)},paper)
local title=label(paper,"LEVEL 0 · ROUTE SURVEY",17,palette.ink,true)
title.Size=UDim2.new(1,-72,0,39)
title.Position=UDim2.fromOffset(14,0)
local close=make("TextButton",{Text="Close",TextSize=13,Font=Enum.Font.GothamBold,TextColor3=palette.ink,Size=UDim2.fromOffset(60,32),AnchorPoint=Vector2.new(1,0),Position=UDim2.new(1,-7,0,4),BackgroundColor3=palette.grid,BorderSizePixel=0,Modal=true},paper)
close.Activated:Connect(function() shade.Visible=false end)
local plot=make("Frame",{Name="SurveyPlot",Position=UDim2.new(0,13,0,42),Size=UDim2.new(1,-26,1,-115),BackgroundColor3=palette.grid,BorderSizePixel=0,ClipsDescendants=true},paper)
local foot=label(paper,"",12,palette.ink,false)
foot.Position=UDim2.new(0,13,1,-66)
foot.Size=UDim2.new(1,-26,0,59)
foot.TextYAlignment=Enum.TextYAlignment.Top
local openButton=make("TextButton",{Name="OpenSurvey",Text="MAP  [K]",TextSize=13,Font=Enum.Font.Code,TextColor3=palette.paper,Position=UDim2.fromScale(.72,.11),Size=UDim2.fromOffset(79,33),BackgroundColor3=palette.ink,BackgroundTransparency=.2,BorderSizePixel=0,Visible=false},gui)
local toast=label(gui,"",15,palette.paper,true)
toast.AnchorPoint=Vector2.new(.5,1)
toast.Position=UDim2.fromScale(.5,.84)
toast.Size=UDim2.fromScale(.7,.055)
toast.TextXAlignment=Enum.TextXAlignment.Center
toast.BackgroundColor3=palette.ink
local toastTween
local cache, dot
shade:GetPropertyChangedSignal("Visible"):Connect(function()
	openButton.Visible=cache~=nil and not shade.Visible
end)

local function toastText(text)
	if toastTween then toastTween:Cancel() end
	toast.Text=text
	toast.TextTransparency=0
	toast.BackgroundTransparency=.2
	toastTween=TweenService:Create(toast,TweenInfo.new(.6,Enum.EasingStyle.Quad,Enum.EasingDirection.Out,0,false,1.8),{TextTransparency=1,BackgroundTransparency=1})
	toastTween:Play()
end

local function coordinate(v)
	local b=cache.grid
	return math.clamp((v.X-b.minX)/(b.maxX-b.minX),.018,.982),math.clamp((v.Z-b.minZ)/(b.maxZ-b.minZ),.025,.975)
end
local function marker(kind)
	return make("Frame",{Name=kind,Size=UDim2.fromOffset(if kind=="exit" then 12 else 8,if kind=="exit" then 12 else 8),AnchorPoint=Vector2.new(.5,.5),BackgroundColor3=palette[kind] or palette.ink,BorderSizePixel=0,ZIndex=5},plot)
end

local function draw(data)
	cache=data
	plot:ClearAllChildren()
	local b=data.grid
	for row, encoded in b.walk do
		local col=1
		while col<=b.columns do
			local a,c=string.find(encoded,"1+",col)
			if not a then break end
			make("Frame",{
				Position=UDim2.fromScale((a-1)/b.columns,(row-1)/b.rows),
				Size=UDim2.fromScale((c-a+1)/b.columns,1/b.rows),BackgroundColor3=palette.land,BorderSizePixel=0,
			},plot)
			col=c+1
		end
	end
	local previousPoint
	for _, point in data.route or {} do
		local px,pz=coordinate(point)
		local currentPoint=Vector2.new(px,pz)
		if previousPoint then
			local steps=math.max(1,math.ceil((currentPoint-previousPoint).Magnitude/.013))
			for i=1,steps do
				local p=previousPoint:Lerp(currentPoint,i/steps)
				make("Frame",{
					Name="RouteDot", Position=UDim2.fromScale(p.X,p.Y), Size=UDim2.fromOffset(3,3),
					AnchorPoint=Vector2.new(.5,.5), BackgroundColor3=palette.player, BorderSizePixel=0, ZIndex=3,
				},plot)
			end
		end
		previousPoint=currentPoint
	end
	local key={}
	for _, point in data.markers do
		local icon=marker(point.kind)
		icon.Position=UDim2.fromScale(coordinate(point.point))
		table.insert(key,point.label.." "..point.sector)
		if point.kind~="decoy" then
			local text=label(plot,point.sector,12,palette.ink,true)
			local x,y=coordinate(point.point)
			text.Position=UDim2.new(x,9,y,-8)
			text.Size=UDim2.fromOffset(85,16)
			text.ZIndex=6
		end
	end
	dot=marker("player")
	dot.ZIndex=7
	dot.Visible=false
	table.insert(key,"Blue dot: you")
	local guide=if data.route and #data.route>1 then "Dotted route: "..(if not data.power or data.power=="SEALED" then "maintenance" else "confirmed exit")..". " else ""
	foot.Text=table.concat(key,"  ·  ").."\n"..guide.."Junctions can move. Use the sector signs."
	openButton.Visible=false
	shade.Visible=true
end

local function toggle()
	if cache then shade.Visible=not shade.Visible end
end
openButton.Activated:Connect(toggle)
UserInputService.InputBegan:Connect(function(input,processed)
	if not processed and input.KeyCode==Enum.KeyCode.K then toggle() end
end)
remote.OnClientEvent:Connect(function(action,data)
	if action=="map" and typeof(data)=="table" then draw(data)
	elseif action=="empty" then toastText("No route map in this drawer.") end
end)
level:GetAttributeChangedSignal("LevelStart"):Connect(function()
	cache=nil
	shade.Visible=false
	openButton.Visible=false
end)

while task.wait(.2) do
	if shade.Visible and cache and dot then
		local c=player.Character
		local r=c and c:FindFirstChild("HumanoidRootPart")
		local pos=if r and r.Position.Y<100 then r.Position else cache.anchor
		dot.Visible=typeof(pos)=="Vector3"
		if dot.Visible then dot.Position=UDim2.fromScale(coordinate(pos)) end
	end
end
