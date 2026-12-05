--[[
	LumaLight Volumetric Renderer script
	Author: NOPESbucket (@nikita_84)
	
	It's recommended to edit settings via LumaLight Plugin.
]]

local Volumetrics = require(script.Volumetrics)

local RunService = game:GetService("RunService")
local input = game:GetService("UserInputService")
local touchOnly = input.TouchEnabled and not input.KeyboardEnabled

local function layerCount(requested: number): number
	return if touchOnly then math.min(requested, 6) else requested
end

local camera = workspace.CurrentCamera

local volumetric = Volumetrics.new(camera, layerCount(script:GetAttribute("Layers")), script:GetAttribute("Spacing"), Volumetrics.Enum[script:GetAttribute("RenderMethod")])
volumetric.Visible = script:GetAttribute("Visible")
volumetric.Transparency = script:GetAttribute("Transparency")
volumetric.LightEmission = script:GetAttribute("LightEmission") or volumetric.LightEmission
volumetric:RenderVolumetrics()

script.AttributeChanged:Connect(function(attribute: string)
	local num = script:GetAttribute(attribute)

	if tonumber(num) == nil then
		return
	end

	if attribute == "Layers" then
		volumetric.Depth = layerCount(num)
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
	if volumetric.Visible then volumetric:UpdateVolumetrics(delta) end
end)
