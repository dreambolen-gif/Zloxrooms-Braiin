-- Read-only Studio audit. Run as a ModuleScript or wrap this file in a function
-- in the Edit command bar: Audit.run(area, { floorPoints = {...} }).
-- floorPoints are known walkable positions at sole height, in world space.
-- The caller chooses each area. Nothing is inserted, moved or destroyed.
local Audit = {}
local axes = { Vector3.xAxis, Vector3.yAxis, Vector3.zAxis }
local function ignored(name)
	local n = name:lower()
	return n:match("^backup_") or n:find("unused",1,true) or n:find("archive",1,true)
		or n:find("old",1,true) or n == "v18_removedjunk"
end
local function debugName(name)
	local n = name:lower()
	return n:find("debug",1,true) or n:match("^force") or n:match("^test") or n:match("^qa[_%-]")
end
local function axesOf(cf)
	return { cf.RightVector, cf.UpVector, -cf.LookVector }
end
local function radius(p, axis)
	return math.abs(axis:Dot(p.axis[1]))*p.h.X + math.abs(axis:Dot(p.axis[2]))*p.h.Y + math.abs(axis:Dot(p.axis[3]))*p.h.Z
end
local function box(p)
	local b = {obj=p, c=p.Position, h=p.Size*.5, axis=axesOf(p.CFrame)}
	b.ext = Vector3.new(radius(b,axes[1]),radius(b,axes[2]),radius(b,axes[3]))
	return b
end
-- Positive penetration or near contact on all 15 OBB separating axes.
local function contact(a,b)
	local d = b.c-a.c
	local gap = a.ext+b.ext-Vector3.new(math.abs(d.X),math.abs(d.Y),math.abs(d.Z))
	if math.min(gap.X,gap.Y,gap.Z)<-.012 then return nil end
	local depth=math.huge
	local function test(v)
		local n=v.Magnitude
		if n<.00001 then return true end
		local u=v/n
		local dist=radius(a,u)+radius(b,u)-math.abs(d:Dot(u))
		depth=math.min(depth,dist)
		return dist>=-.012
	end
	for i=1,3 do
		if not test(a.axis[i]) or not test(b.axis[i]) then return nil end
		for j=1,3 do if not test(a.axis[i]:Cross(b.axis[j])) then return nil end end
	end
	return depth
end
local function coplanar(a,b)
	-- Exposed faces with matching outward normals. Opposed faces often just touch.
	for i,u in a.axis do
		for j,v in b.axis do
			if math.abs(u:Dot(v)) < .99999 then continue end
			local d=b.c-a.c
			local ai=radius(a,u)
			local bi=radius(b,u)
			if math.min(math.abs(d:Dot(u)+bi-ai),math.abs(d:Dot(u)-bi+ai))>.008 then continue end
			local hasArea=true
			for _,basis in {a.axis,b.axis} do
				for _,axis in basis do
					if math.abs(axis:Dot(u))<.001 and radius(a,axis)+radius(b,axis)-math.abs(d:Dot(axis))<.04 then hasArea=false end
				end
			end
			if hasArea then return true end
		end
	end
	return false
end
local function position(v)
	return ("(%.2f,%.2f,%.2f)"):format(v.X,v.Y,v.Z)
end
local function ref(o)
	return o:GetFullName() .. (if o:IsA("BasePart") then " @"..position(o.Position) else "")
end
local function role(p)
	local n=p.Name:lower()
	if n=="wall" or n=="floor" or n=="ceiling" or n=="pillar" or n=="hubcolumn" then return "shell" end
	if n:find("trim") or n:find("baseboard") or n:find("wallcap") or n:find("troffer") or n:find("ceilinggrid") or n:find("lightpanel") or n:find("deadpanel") then return "fixture" end
	return "other"
end
local function supportedProp(n)
	for _,word in {"desk","table","chair","bed","box","teddy","shoe","bucket","cone","locker","rack","cart","cabinet","wetSign","cooler","tripod","vending","bottle","pump","tank","backpack","lantern","crt"} do
		if n:lower():find(word:lower(),1,true) then return true end
	end
	return false
end
function Audit.run(root, opts)
	opts=opts or {}
	local report={area=root:GetFullName(),counts={parts=0,meshes=0,lights=0,enabledLights=0,shadowLights=0,casters=0,scripts=0,emitters=0,floorSamples=0}, issues={},lights={}}
	local counts=report.counts
	local function issue(kind,a,b)
		local list=report.issues[kind] or {}
		report.issues[kind]=list
		table.insert(list,if b then {a,b} else {a})
	end
	local parts,lights,props={},{},{}
	local function inspect(o,assembly)
		if debugName(o.Name) then issue("debugObjectCandidate",ref(o)) end
		for key in o:GetAttributes() do if debugName(key) then issue("debugAttribute",ref(o),key) end end
		if o:IsA("Model") and o~=root then
			assembly=o
			local frame,size=o:GetBoundingBox()
			local offset=frame:PointToObjectSpace(o:GetPivot().Position)
			if math.abs(offset.X)>size.X*.5+.2 or math.abs(offset.Z)>size.Z*.5+.2 or math.abs(offset.Y)>size.Y*.5+.2 then issue("pivotOutsideBounds",ref(o),position(offset)) end
			if supportedProp(o.Name) then table.insert(props,{o,frame,size}) end
		elseif o:IsA("BasePart") then
			local b=box(o)
			b.assembly=assembly
			b.role=role(o)
			table.insert(parts,b)
			counts.parts+=1
			if o.CastShadow and o.Transparency<1 then counts.casters+=1 end
			if not o.Anchored and not (o.AssemblyRootPart and o.AssemblyRootPart.Anchored) then issue("unanchoredCandidate",ref(o)) end
			if o.Transparency>=.99 and o.CanCollide then issue("invisibleBlockerCandidate",ref(o)) end
			if (o.Name=="Floor" or o.Name=="Wall") and not o.CanCollide then issue("missingShellCollision",ref(o)) end
			if o.CanCollide and (supportedProp(o.Name) or b.role=="fixture") then issue("collidableDecorCandidate",ref(o)) end
			if o:IsA("MeshPart") then
				counts.meshes+=1
				local size=o.MeshSize
				if math.min(size.X,size.Y,size.Z)>.0001 then
					local scale=o.Size/size
					if math.max(scale.X,scale.Y,scale.Z)>1.05*math.min(scale.X,scale.Y,scale.Z) then issue("anisotropicScaleCandidate",ref(o),position(scale)) end
				end
			end
			if not assembly and supportedProp(o.Name) then table.insert(props,{o,o.CFrame,o.Size}) end
			local pivot=o.PivotOffset.Position
			if math.abs(pivot.X)>b.h.X+.2 or math.abs(pivot.Y)>b.h.Y+.2 or math.abs(pivot.Z)>b.h.Z+.2 then issue("pivotOutsideBounds",ref(o),position(pivot)) end
		elseif o:IsA("Light") then
			counts.lights+=1
			if o.Enabled and o.Brightness>0 then
				counts.enabledLights+=1
				if o.Shadows then counts.shadowLights+=1 end
				local p=o.Parent
				if p and (p:IsA("Attachment") or p:IsA("BasePart")) then
					table.insert(lights,{o=o,pos=if p:IsA("Attachment") then p.WorldPosition else p.Position,range=o.Range})
				end
			end
		elseif o:IsA("LuaSourceContainer") then counts.scripts+=1
		elseif o:IsA("ParticleEmitter") then counts.emitters+=1 end
		for _,child in o:GetChildren() do if not ((child:IsA("Folder") or child:IsA("Model")) and ignored(child.Name)) then inspect(child,assembly) end end
	end
	inspect(root,nil)
	for _,o in opts.debugRoots or {} do
		for key in o:GetAttributes() do if debugName(key) then issue("debugAttribute",ref(o),key) end end
	end
	-- Sweep along X. Includes CanQuery=false render meshes that spatial queries omit.
	table.sort(parts,function(a,b) return a.c.X-a.ext.X<b.c.X-b.ext.X end)
	for i,a in parts do
		if i%100==0 then task.wait() end
		for j=i+1,#parts do
			local b=parts[j]
			if b.c.X-b.ext.X>a.c.X+a.ext.X+.012 then break end
			if a.assembly and a.assembly==b.assembly then continue end
			if a.obj.Transparency>=.99 or b.obj.Transparency>=.99 then continue end
			local depth=contact(a,b)
			if not depth then continue end
			if coplanar(a,b) then issue("coplanarBounds",ref(a.obj),ref(b.obj)) end
			if depth>.08 and a.role~="fixture" and b.role~="fixture" then
				issue(if a.role=="shell" and b.role=="shell" then "shellJointCandidate" else "interpenetrationCandidate",ref(a.obj),ref(b.obj))
			end
		end
	end
	local ray=RaycastParams.new()
	ray.FilterType=Enum.RaycastFilterType.Exclude
	for _,p in props do
		local o,cf,size=unpack(p)
		ray.FilterDescendantsInstances={o}
		local b={axis=axesOf(cf),h=size*.5}
		local bottom=cf.Position.Y-radius(b,axes[2])
		local ok=false
		for _,uv in {{0,0},{-.42,-.42},{.42,-.42},{-.42,.42},{.42,.42}} do
			local q=cf:PointToWorldSpace(Vector3.new(uv[1]*size.X,0,uv[2]*size.Z))
			local hit=workspace:Raycast(Vector3.new(q.X,bottom+.04,q.Z),Vector3.new(0,-.24,0),ray)
			if hit then ok=true break end
		end
		if not ok then issue("unsupportedCandidate",ref(o),"no queryable surface within 0.20 below bounding bottom") end
	end
	ray.FilterType=Enum.RaycastFilterType.Include
	ray.FilterDescendantsInstances={root}
	ray.RespectCanCollide=true
	for _,p in opts.floorPoints or {} do
		counts.floorSamples+=1
		if not workspace:Raycast(p+Vector3.new(0,.1,0),Vector3.new(0,-.4,0),ray) then issue("floorHoleSample",ref(root),position(p)) end
	end
	counts.maxLightNeighbours=0
	for _,a in lights do
		local near=0
		for _,b in lights do if a~=b and (a.pos-b.pos).Magnitude<a.range+b.range then near+=1 end end
		counts.maxLightNeighbours=math.max(counts.maxLightNeighbours,near)
		table.insert(report.lights,{a.o:GetFullName(),position(a.pos),a.range,near,a.o.Shadows})
	end
	return report
end
return Audit
