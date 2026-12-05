-- Per-player CRT desktop. All file contents arrive through the existing server interaction.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Input = game:GetService("UserInputService")
local player = Players.LocalPlayer
local rgb = Color3.fromRGB
local navy, cream, ink = rgb(21,61,152), rgb(238,235,218), rgb(26,36,46)
local blue = rgb(43,99,199)
local Desktop = {}

local function make(class, properties, parent)
	local item = Instance.new(class)
	for k,v in properties do item[k] = v end
	item.Parent = parent
	return item
end

local function caption(parent, text, pos, size, color, fontSize)
	return make("TextLabel", {
		Text = text, Position = pos, Size = size, Font = Enum.Font.Arial,
		TextSize = fontSize or 17, TextColor3 = color, TextXAlignment = Enum.TextXAlignment.Left,
		BackgroundTransparency = 1, BorderSizePixel = 0,
	}, parent)
end

local function button(parent, text, pos, size, fill, action)
	local b = make("TextButton", {
		Name = text, Text = text, Position = pos, Size = size, BackgroundColor3 = fill,
		BorderSizePixel = 0, Font = Enum.Font.ArialBold, TextSize = 17,
		TextColor3 = Color3.new(1,1,1), TextWrapped = true,
	}, parent)
	b.Activated:Connect(action)
	return b
end

-- Flatbed scan of the actual wall markings. Keep the original grouping and pen angles.
local function wallScan(parent)
	local door = workspace:FindFirstChild("Exit Door")
	local marks = door and door:FindFirstChild("TallyMarks", true)
	local original = marks and marks:FindFirstChildOfClass("SurfaceGui")
	if not original then return end
	local dims = Vector2.new(marks.Size.X, marks.Size.Y) * original.PixelsPerStud
	local sheet = make("Frame", {Name="Inspection scan", BackgroundColor3=rgb(192,175,112),
		Position=UDim2.fromScale(.04,.07),Size=UDim2.fromScale(.92,.69),ClipsDescendants=true}, parent)
	for _,line in original:GetChildren() do
		if line:IsA("Frame") then
			local copy = line:Clone()
			copy.Position = UDim2.fromScale(line.Position.X.Scale + line.Position.X.Offset/dims.X,
				line.Position.Y.Scale + line.Position.Y.Offset/dims.Y)
			copy.Size = UDim2.fromScale(line.Size.X.Scale + line.Size.X.Offset/dims.X,
				line.Size.Y.Scale + line.Size.Y.Offset/dims.Y)
			copy.Parent = sheet
		end
	end
	local note = caption(parent,"Wall finish inspection   /   transfer corridor",UDim2.fromScale(.04,.78),UDim2.fromScale(.92,.18),ink,17)
	note.Font = Enum.Font.Code
end

function Desktop.open(data, gui, options)
	local screen = data.screen
	local camera = workspace.CurrentCamera
	if not screen or not screen:IsDescendantOf(workspace) or camera.CameraType == Enum.CameraType.Scriptable then return end
	local original = screen:FindFirstChildOfClass("SurfaceGui")
	local prompt = screen:FindFirstChildOfClass("ProximityPrompt")
	local wasLit = original and original.Enabled
	local hadPrompt = prompt and prompt.Enabled
	if original then original.Enabled = false end
	if prompt then prompt.Enabled = false end
	local surface = make("SurfaceGui", {Name="Workstation", Adornee=screen, Face=Enum.NormalId.Front,
		CanvasSize=Vector2.new(500,388), SizingMode=Enum.SurfaceGuiSizingMode.FixedSize, Active=true,
		LightInfluence=0, Brightness=1.1, ResetOnSpawn=false}, gui.Parent)
	local root = make("Frame",{Name="Desktop",Size=UDim2.fromScale(1,1),BackgroundColor3=rgb(48,106,142),BorderSizePixel=0},surface)
	make("UIGradient",{Rotation=75,Color=ColorSequence.new(rgb(155,215,233),rgb(73,122,165))},root)
	local pane = make("Frame",{Position=UDim2.fromOffset(8,8),Size=UDim2.new(1,-16,1,-65),BackgroundTransparency=1},root)
	local bar = make("Frame",{Position=UDim2.new(0,0,1,-49),Size=UDim2.new(1,0,0,49),BackgroundColor3=blue,BorderSizePixel=0},root)
	local active = caption(bar,"Desktop",UDim2.fromOffset(112,0),UDim2.fromOffset(265,49),Color3.new(1,1,1),16)
	local home
	button(bar,"start",UDim2.fromOffset(0,0),UDim2.fromOffset(98,49),rgb(55,130,50),function() home() end)
	button(bar,"Log off",UDim2.new(1,-95,0,0),UDim2.fromOffset(95,49),navy,options.close)
	local function reset(title, window)
		pane:ClearAllChildren()
		pane.BackgroundTransparency = if window then 0 else 1
		pane.BackgroundColor3 = cream
		active.Text = title
	end
	local function window(title,back)
		reset(title,true)
		local head = make("Frame",{Size=UDim2.new(1,0,0,45),BackgroundColor3=navy,BorderSizePixel=0},pane)
		caption(head,title,UDim2.fromOffset(10,0),UDim2.new(1,-98,1,0),Color3.new(1,1,1))
		button(head,"Back",UDim2.new(1,-80,0,0),UDim2.fromOffset(80,45),blue,back)
	end
	local function scroll()
		local view=make("ScrollingFrame",{Position=UDim2.fromOffset(8,51),Size=UDim2.new(1,-16,1,-59),
			BackgroundTransparency=1,BorderSizePixel=0,CanvasSize=UDim2.new(),
			AutomaticCanvasSize=Enum.AutomaticSize.Y,ScrollBarThickness=6},pane)
		make("UIListLayout",{Padding=UDim.new(0,4),SortOrder=Enum.SortOrder.LayoutOrder},view)
		return view
	end
	local function read(title,body,back)
		window(title,back)
		local label=caption(scroll(),body,UDim2.new(),UDim2.new(1,-10,0,0),ink,18)
		label.Font=Enum.Font.Code
		label.TextWrapped=true
		label.AutomaticSize=Enum.AutomaticSize.Y
	end
	local function documents()
		window("My Documents",home)
		local view=scroll()
		for _,file in data.files do
			button(view,file.name,UDim2.new(),UDim2.new(1,-8,0,47),rgb(56,93,139),function()
				read(file.name,options.file(file),documents)
			end)
		end
	end
	local function pictures()
		window("My Pictures",home)
		button(scroll(),"Wall finish 04.bmp",UDim2.new(),UDim2.new(1,-8,0,47),rgb(56,93,139),function()
			window("Wall finish 04.bmp",pictures)
			local mat=make("Frame",{Position=UDim2.fromOffset(8,50),Size=UDim2.new(1,-16,1,-58),BorderSizePixel=0,BackgroundColor3=cream},pane)
			wallScan(mat)
		end)
	end
	home=function()
		reset("Station "..string.format("%02d",data.terminal).."   |   Sector "..tostring(data.sector),false)
		local function shortcut(label,y,isFolder,open)
			local tile=button(pane,label,UDim2.fromOffset(6,y),UDim2.fromOffset(155,68),navy,open)
			tile.BackgroundTransparency=.86
			tile.TextYAlignment=Enum.TextYAlignment.Bottom
			local icon=make("Frame",{Position=UDim2.fromOffset(57,9),Size=UDim2.fromOffset(39,29),
				BackgroundColor3=if isFolder then rgb(195,143,53) else rgb(252,251,237),
				BorderSizePixel=1,BorderColor3=rgb(77,90,101)},tile)
			if isFolder then
				make("Frame",{Position=UDim2.fromOffset(0,-4),Size=UDim2.fromOffset(17,6),
					BackgroundColor3=rgb(227,176,75),BorderSizePixel=0},icon)
				make("Frame",{Position=UDim2.fromOffset(0,6),Size=UDim2.new(1,0,1,-6),
					BackgroundColor3=rgb(249,205,112),BorderSizePixel=0},icon)
			else
				for i=1,3 do
					make("Frame",{Position=UDim2.fromOffset(6,7*i),Size=UDim2.fromOffset(24,1),
						BackgroundColor3=rgb(99,132,160),BorderSizePixel=0},icon)
				end
			end
		end
		shortcut("My Documents",6,true,documents)
		shortcut("Things to do.txt",83,false,function()
			read("Things to do.txt",options.tasks(),home)
		end)
		if data.terminal==2 or data.terminal==4 then
			shortcut("My Pictures",160,true,pictures)
		end
	end
	home()
	local from = camera.CFrame
	local oldType,oldMouse,oldIcon=camera.CameraType,Input.MouseBehavior,Input.MouseIconEnabled
	camera.CameraType=Enum.CameraType.Scriptable
	local started=os.clock()
	local function frame()
		local vp=camera.ViewportSize
		local tan=math.tan(math.rad(camera.FieldOfView*.5))
		local distance=math.max(screen.Size.Y,screen.Size.X*vp.Y/math.max(1,vp.X))/(2*tan)*1.08+.04
		local goal=CFrame.lookAt(screen.Position+screen.CFrame.LookVector*distance,screen.Position,screen.CFrame.UpVector)
		local alpha=math.clamp((os.clock()-started)/.32,0,1)
		camera.CFrame=from:Lerp(goal,1-(1-alpha)^3)
		Input.MouseBehavior=Enum.MouseBehavior.Default
		Input.MouseIconEnabled=true
	end
	RunService:BindToRenderStep("Level0Workstation",Enum.RenderPriority.Camera.Value+12,function()
		if camera~=workspace.CurrentCamera or camera.CameraType~=Enum.CameraType.Scriptable or not screen:IsDescendantOf(workspace)
			or player.PlayerGui:FindFirstChild("ScrapMonsterDeath") or player:GetAttribute("Spectating") then
			options.close()
			return
		end
		frame()
	end)
	return function()
		RunService:UnbindFromRenderStep("Level0Workstation")
		surface:Destroy()
		if original and original.Parent then original.Enabled=wasLit end
		if prompt and prompt.Parent then prompt.Enabled=hadPrompt end
		if camera==workspace.CurrentCamera and camera.CameraType==Enum.CameraType.Scriptable and
			not player.PlayerGui:FindFirstChild("ScrapMonsterDeath") and not player:GetAttribute("Spectating") then
			camera.CFrame=from
			camera.CameraType=oldType
		end
		Input.MouseBehavior=oldMouse
		Input.MouseIconEnabled=oldIcon
	end
end
return Desktop