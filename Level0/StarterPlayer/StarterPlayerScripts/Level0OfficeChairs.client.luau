local tags=game:GetService("CollectionService")
local make=require(game.ReplicatedStorage.Level0.OfficeChairVisual)
local busy=false
local unavailable=false
local function apply(model)
 while busy and model.Parent do task.wait() end
 if unavailable or not model.Parent or model:FindFirstChild("Blender chair") then return end
 busy=true
 local ok,err=pcall(make,model)
 busy=false
 if not ok then unavailable=true warn("Office chair mesh unavailable",err) end
end
tags:GetInstanceAddedSignal("Level0OfficeChair"):Connect(apply)
for _,m in tags:GetTagged("Level0OfficeChair") do apply(m) end
