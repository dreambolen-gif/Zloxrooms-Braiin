local uis = game:GetService("UserInputService")
local Backpack = script.Parent

if uis.TouchEnabled then
	Backpack.Visible = true
else
	Backpack.Visible = false
end