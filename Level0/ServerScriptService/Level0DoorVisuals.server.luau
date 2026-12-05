local CollectionService = game:GetService("CollectionService")
local addVisual = require(game.ReplicatedStorage:WaitForChild("Level0"):WaitForChild("OfficeDoorVisual"))
local tag = "Level0DoorVisual"
local queue = {}
local busy = false
local function enqueue(slab)
    if not slab:IsA("BasePart") then return end
    table.insert(queue, slab)
    if busy then return end
    busy = true
    task.defer(function()
        while #queue > 0 do
            local nextSlab = table.remove(queue, 1)
            if nextSlab:IsDescendantOf(workspace) then
                local ok, err = pcall(addVisual, nextSlab)
                if not ok then
                    warn("Office door visual could not be loaded:", err)
                    table.clear(queue)
                    break
                end
            end
        end
        busy = false
    end)
end
CollectionService:GetInstanceAddedSignal(tag):Connect(enqueue)
for _, slab in CollectionService:GetTagged(tag) do enqueue(slab) end