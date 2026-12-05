ammo = 1337 --> Change this to how much ammo you want to recharge.
function onTouched(hit)
	local human = hit.Parent:findFirstChild("Humanoid")
	local player = game.Players:findFirstChild(hit.Parent.Name)
	if (human ~= nil) then
		script.Parent:remove()
		local Ammo = human.Parent.CHANGE.AmmoScript.Ammo --Change the 'CHANGE' for the weapon that you want to recharge.
		if (Ammo~=nil) then
			Ammo.Value = Ammo.Value + ammo
		end
	end
	if (player ~= nil) then
		script.Parent:remove()
		local Ammo = player.Backpack.CHANGE.AmmoScript.Ammo --Change the 'CHANGE' for the weapon that you want to recharge.
		if (Ammo~=nil) then
			Ammo.Value = Ammo.Value + ammo
		end
	end
end

script.Parent.Touched:connect(onTouched)