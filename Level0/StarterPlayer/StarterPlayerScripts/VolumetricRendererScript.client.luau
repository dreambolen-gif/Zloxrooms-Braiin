--[[
	LumaLight Volumetric Renderer script
	Author: NOPESbucket (@nikita_84)
	
	It's recommended to edit settings via LumaLight Plugin.
]]

local Volumetrics = require(script.Volumetrics)

local RunService = game:GetService("RunService")

local camera = workspace.CurrentCamera

local volumetric = Volumetrics.new(camera, script:GetAttribute("Layers"), script:GetAttribute("Spacing"), Volumetrics.Enum[script:GetAttribute("RenderMethod")])
volumetric.Visible = script:GetAttribute("Visible")
volumetric.Transparency = script:GetAttribute("Transparency")
volumetric:RenderVolumetrics()

script.AttributeChanged:Connect(function(attribute: string)
	local num = script:GetAttribute(attribute)

	if tonumber(num) == nil then
		return
	end

	if attribute == "Layers" then
		volumetric.Depth = num
		volumetric:RenderVolumetrics()
	end
	if attribute == "Spacing" then
		volumetric.LayerSpacing = num
		volumetric:RenderVolumetrics()
	end
	if attribute == "Transparency" then
		volumetric.Transparency = num
		volumetric:RenderVolumetrics()
	end
	if attribute == "LightEmission" then
		volumetric.LightEmission = num
		volumetric:RenderVolumetrics()
	end
end)
script:GetAttributeChangedSignal("Visible"):Connect(function()
	volumetric.Visible = script:GetAttribute("Visible")
	volumetric:RenderVolumetrics()
end)
script:GetAttributeChangedSignal("RenderMethod"):Connect(function()
	volumetric.RenderMethod = Volumetrics.Enum[script:GetAttribute("RenderMethod")]
	volumetric:RenderVolumetrics()
end)

RunService.RenderStepped:Connect(function(delta: number)
	volumetric:UpdateVolumetrics(delta)
end)