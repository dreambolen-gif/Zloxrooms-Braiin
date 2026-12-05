-- Cosmetic parts follow the existing R15 joints and story morph.
local Costume = {}

function Costume.setStage(model, phase)
	if not model:GetAttribute("KostcoCostumeVersion") then
		return
	end
	model:SetAttribute("VisualPhase", phase)
	for _, part in model:GetDescendants() do
		local style = part:GetAttribute("CostumeStyle")
		if style then
			local visible = (phase <= 2 and (style == "Mask" or style == "Suit"))
				or (phase == 2 and style == "Agitated") or (phase == 3 and style == "Void")
			part.Transparency = if visible then 0 else 1
		end
	end
end

function Costume.bind(model)
	local bindings = {}
	if model:GetAttribute("KostcoCostumeVersion") then
		for _, part in model:GetDescendants() do
			local style = part:GetAttribute("CostumeStyle")
			local weld = style and part:FindFirstChild("CostumeWeld")
			if weld then
				table.insert(bindings, { part = part, weld = weld, frame = weld.C0, size = part.Size, style = style })
			end
		end
	end
	return bindings
end

function Costume.morph(bindings, p, scales)
	local burn = math.clamp((p - 0.37) / 0.46, 0, 1)
	local roots = math.clamp((p - 0.49) / 0.39, 0, 1)
	for _, item in bindings do
		local style = item.style
		local part, weld = item.part, item.weld
		if part.Parent then
			if style == "Suit" then
				part.Transparency = burn
			elseif style == "Agitated" then
				part.Transparency = if weld.Part0 and weld.Part0.Name == "Handle" then 0 else burn
			elseif style == "Void" then
				part.Transparency = 1 - roots
			end
			local scale = scales[weld.Part0]
			if scale then
				weld.C0 = CFrame.new(item.frame.Position * scale) * item.frame.Rotation
				if style == "Void" and part:IsA("Part") and part.Shape == Enum.PartType.Cylinder then
					local axis = item.frame.RightVector
					local lengthScale = (axis * scale).Magnitude
					part.Size = Vector3.new(item.size.X * lengthScale, item.size.Y, item.size.Z)
				else
					-- V18: stretch each piece along the bone the way the bone stretches (it used to grow
					-- evenly, which turned thin limbs into lumpy sausages in the final form)
					local f = item.frame
					part.Size = Vector3.new(
						item.size.X * (f.RightVector * scale).Magnitude,
						item.size.Y * (f.UpVector * scale).Magnitude,
						item.size.Z * (f.LookVector * scale).Magnitude
					)
				end
			end
		end
	end
end

return Costume
