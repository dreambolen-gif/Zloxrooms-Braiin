local drink = script.Parent.Parent.Sprite
local spot = script.Parent.Parent.Holder
local db = false

function onClick()
	if db == false then
		db = true
		local d = drink:clone()
		d.Handle.Position = spot.Position
		d.Parent = game.Workspace
		d.Handle.Anchored = false
		d.Name = "7up"
		wait(5)
		db = false
	end
end

script.Parent.ClickDetector.MouseClick:connect(onClick)
