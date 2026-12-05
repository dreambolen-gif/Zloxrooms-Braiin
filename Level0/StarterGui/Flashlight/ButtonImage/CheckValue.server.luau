script.Parent.MouseButton1Click:Connect(function()
	if script.Parent.Parent.FlashlightValue.Value == false then
		-- Play --
	script.Parent.Parent.FlashlightValue.Value = true
		wait(0.1)
	else
		-- Stop --
		script.Parent.Parent.FlashlightValue.Value = false
	end
	
end)