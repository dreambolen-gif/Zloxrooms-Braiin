--[[

	###:  :###    .######.    :##:        :##:  :##:   :####:  :####:   :##:   :##:  :##:     :####:
	:##:  :##:   :###==###:   :##:        :##:  :##:   :####:  :####:   :##:   :##: :##:      :####:
	:###  ###:   :##:  :##:   :##:        :##:  :##:   :#####  #####:   :##:   :##::##:       ##::##
	 ###::###    :##:  :##:   :##:        :##:  :##:   :##:##::##:##:   :##:   :##:##:       :##::##:
	 :##::##:    :##:  :##:   :##:        :##:  :##:   :##:+#++#+:##:   :##:   :#####:       :##  ##:
	 :######:    :##:  :##:   :##:        :##:  :##:   :##::####::##:   :##:   :###+##:      ##+==+##
	  ######     :##:  :##:   :##:        :##:  :##:   :##: #### :##:   :##:   :##: :##:    :########:
	  :####:     :###==###:   :##+====:   :###==###:   :##: :##: :##:   :##:   :##:  :##:   :##    ##:
	  :####:      '######'    :#######:    '######'    :##: :##: :##:   :##:   :##:   :##   ##:    :##


	==================================================================================================


	The contents of this model are copyright of Elttob. Do not redistribute!

]]

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local VRService = game:GetService("VRService")

local DITHER_OFF_TEXTURE = "rbxassetid://12232151623"
local DITHER_ADAPTIVE_TEXTURES = {
	{ -- x512
		{ -- c128
			"rbxassetid://12597377364", -- d0
			"rbxassetid://12597376965", -- d1
			"rbxassetid://12597376667", -- d2
		},
		{ -- c64
			"rbxassetid://12597378570", -- d0
			"rbxassetid://12597378231", -- d1
			"rbxassetid://12597377853", -- d2
		},
		{ -- c32
			"rbxassetid://12597379479", -- d0
			"rbxassetid://12597379148", -- d1
			"rbxassetid://12597378855", -- d2
		},
		{ -- c16
			"rbxassetid://12597380334", -- d0
			"rbxassetid://12597380055", -- d1
			"rbxassetid://12597379772", -- d2
		},
		{ -- c8
			"rbxassetid://12597380598", -- d0
			"rbxassetid://12597380877", -- d1
			"rbxassetid://12597380598", -- d2
		},
		{ -- c4
			"rbxassetid://12597381985", -- d0
			"rbxassetid://12597381704", -- d1
			"rbxassetid://12597381387", -- d2
		},
		{ -- c2
			"rbxassetid://12597382754", -- d0
			"rbxassetid://12597382554", -- d1
			"rbxassetid://12597382276", -- d2
		},
	},
	{ -- x256
		{ -- c128
			"rbxassetid://12597383617", -- d0
			"rbxassetid://12597383235", -- d1
			"rbxassetid://12597382973", -- d2
		},
		{ -- c64
			"rbxassetid://12597384550", -- d0
			"rbxassetid://12597384282", -- d1
			"rbxassetid://12597383939", -- d2
		},
		{ -- c32
			"rbxassetid://12597385323", -- d0
			"rbxassetid://12597385039", -- d1
			"rbxassetid://12597384753", -- d2
		},
		{ -- c16
			"rbxassetid://12597386004", -- d0
			"rbxassetid://12597385814", -- d1
			"rbxassetid://12597385604", -- d2
		},
		{ -- c8
			"rbxassetid://12597386598", -- d0
			"rbxassetid://12597386374", -- d1
			"rbxassetid://12597386197", -- d2
		},
		{ -- c4
			"rbxassetid://12597387291", -- d0
			"rbxassetid://12597387053", -- d1
			"rbxassetid://12597386780", -- d2
		},
		{ -- c2
			"rbxassetid://12597387924", -- d0
			"rbxassetid://12597387757", -- d1
			"rbxassetid://12597387522", -- d2
		},
	},
	{ -- x128
		{ -- c128
			"rbxassetid://12597388505", -- d0
			"rbxassetid://12597388259", -- d1
			"rbxassetid://12597388089", -- d2
		},
		{ -- c64
			"rbxassetid://12597389036", -- d0
			"rbxassetid://12597388885", -- d1
			"rbxassetid://12597388706", -- d2
		},
		{ -- c32
			"rbxassetid://12597389557", -- d0
			"rbxassetid://12597389393", -- d1
			"rbxassetid://12597389185", -- d2
		},
		{ -- c16
			"rbxassetid://12597390090", -- d0
			"rbxassetid://12597389883", -- d1
			"rbxassetid://12597389728", -- d2
		},
		{ -- c8
			"rbxassetid://12597390692", -- d0
			"rbxassetid://12597390464", -- d1
			"rbxassetid://12597390276", -- d2
		},
		{ -- c4
			"rbxassetid://12597391321", -- d0
			"rbxassetid://12597391104", -- d1
			"rbxassetid://12597390912", -- d2
		},
		{ -- c2
			"rbxassetid://12597392041", -- d0
			"rbxassetid://12597391775", -- d1
			"rbxassetid://12597391572", -- d2
		},
	},
}

local DITHER_START_RESOLUTION = 512
local DITHER_START_SHADES = 128
local DITHER_NUM_RESOLUTIONS = #DITHER_ADAPTIVE_TEXTURES
local DITHER_NUM_SHADES = #DITHER_ADAPTIVE_TEXTURES[1]

local BASE_TRANSPARENCY = 0.75

--[[
	Toplevel instances
]]

local Settings
local AdvancedSettings
local VolumikaFolder
local function reset_toplevel_instances()
	Settings = nil
	AdvancedSettings = nil
	VolumikaFolder = nil
end
local function init_toplevel_instances(volumika_folder)
	VolumikaFolder = volumika_folder
	Settings = VolumikaFolder:WaitForChild("Settings")
	AdvancedSettings = Settings:WaitForChild("Advanced")
end
reset_toplevel_instances()

--[[
	Froxel host
]]

local froxel_host
local function reset_froxel_host()
	if froxel_host ~= nil then
		froxel_host:Destroy()
	end
	froxel_host = nil
end
local function init_froxel_host()
	froxel_host = Instance.new("Part")
	froxel_host.Name = "Froxel Host"
	froxel_host.CastShadow = false
	froxel_host.Transparency = 1
	froxel_host.Archivable = false
	froxel_host.Locked = true
	froxel_host.Size = Vector3.zero
	froxel_host.CanCollide = false
	froxel_host.CanTouch = false
	froxel_host.CanQuery = false
	froxel_host.Anchored = true
	froxel_host.Archivable = false
	froxel_host.Parent = VolumikaFolder
end
reset_froxel_host()

--[[
	Froxel path rebuilding
]]

local froxel_paths
local current_rebuild_info
local function reset_froxel_paths()
	if current_rebuild_info ~= nil then
		current_rebuild_info.finish()
	end
	froxel_paths = {}
	current_rebuild_info = nil
end
local function rebuild_froxel_paths()
	if Settings == nil then
		reset_froxel_paths()
		return
	end
	local settings = {
		circular = Settings:GetAttribute("Circular"),
		resolution_xy = Settings:GetAttribute("ResolutionXY"),
		resolution_z = Settings:GetAttribute("ResolutionZ"),
		z_near = Settings:GetAttribute("ZNear"),
		z_far = Settings:GetAttribute("ZFar"),
		
		rotate_froxels = AdvancedSettings:GetAttribute("RotateFroxels"),
		regen_period = AdvancedSettings:GetAttribute("RegenPeriod"),
		regen_period_slow = AdvancedSettings:GetAttribute("RegenPeriodSlow"),
		
		camera_max_fov = workspace.CurrentCamera.MaxAxisFieldOfView,
		vr_override_fov = AdvancedSettings:GetAttribute("VROverrideFOV"),
		vr_enabled = VRService.VREnabled,
	}
	local cleanup_on_change
	local function on_change()
		for _, connection in cleanup_on_change do
			connection:Disconnect()
		end
		task.spawn(rebuild_froxel_paths) -- to avoid growing the call stack indefinitely
	end
	cleanup_on_change = {
		Settings:GetAttributeChangedSignal("Circular"):Once(on_change),
		Settings:GetAttributeChangedSignal("ResolutionXY"):Once(on_change),
		Settings:GetAttributeChangedSignal("ResolutionZ"):Once(on_change),
		Settings:GetAttributeChangedSignal("ZNear"):Once(on_change),
		Settings:GetAttributeChangedSignal("ZFar"):Once(on_change),
		
		AdvancedSettings:GetAttributeChangedSignal("RegenPeriod"):Once(on_change),
		AdvancedSettings:GetAttributeChangedSignal("RegenPeriodSlow"):Once(on_change),
		AdvancedSettings:GetAttributeChangedSignal("RotateFroxels"):Once(on_change),
		
		workspace:GetPropertyChangedSignal("CurrentCamera"):Once(on_change),
		workspace.CurrentCamera:GetPropertyChangedSignal("MaxAxisFieldOfView"):Once(on_change),
		AdvancedSettings:GetAttributeChangedSignal("VROverrideFOV"):Once(on_change),
		VRService:GetPropertyChangedSignal("VREnabled"):Once(on_change)
	}
	
	local num_froxel_paths = settings.resolution_xy ^ 2
	
	if num_froxel_paths > #froxel_paths then
		for index = #froxel_paths + 1, num_froxel_paths do
			local froxel_path = Instance.new("Attachment")
			froxel_path.Name = "Froxel Path " .. index
			froxel_path.Archivable = false
			
			local froxel_source = Instance.new("ParticleEmitter")
			froxel_source.Name = "Source"
			froxel_source.LightEmission = 1
			froxel_source.LightInfluence = 1
			froxel_source.Transparency = NumberSequence.new(BASE_TRANSPARENCY)
			froxel_source.EmissionDirection = "Front"
			froxel_source.Rate = 0
			froxel_source.Enabled = false
			froxel_source.LockedToPart = true
			froxel_source.Archivable = false
			
			froxel_source.Parent = froxel_path
			froxel_path.Parent = froxel_host
			froxel_paths[index] = froxel_path
		end
	elseif num_froxel_paths < #froxel_paths then
		for index = num_froxel_paths + 1, #froxel_paths do
			local froxel_path = froxel_paths[index]
			froxel_path:Destroy()
			froxel_paths[index] = nil
		end 
	end
	
	local max_fov = if settings.vr_enabled then settings.vr_override_fov else settings.camera_max_fov
	local screen_distance = 1 / math.tan(math.rad(max_fov) / 2)
	local size_at_screen = 2 / (settings.resolution_xy - 1)
	local growth_rate_wrt_z = size_at_screen / screen_distance
	local size_at_z_near = settings.z_near * growth_rate_wrt_z
	local size_at_z_far = settings.z_far * growth_rate_wrt_z
	
	for index, froxel_path in froxel_paths do
		local major_frac = ((index - 1) % settings.resolution_xy) / (settings.resolution_xy - 1)
		local minor_frac = math.floor((index - 1) / settings.resolution_xy) / (settings.resolution_xy - 1)
		local screen_pos = Vector3.new(major_frac * 2 - 1, minor_frac * 2 - 1, -screen_distance)
		local flatten_factor = screen_pos.Magnitude / screen_distance
		local unit_direction = screen_pos.Unit
		local distance_scale = if settings.circular then 1 else flatten_factor
		
		local froxel_source = froxel_path.Source
		froxel_source.Lifetime = NumberRange.new(settings.regen_period)
		froxel_path.CFrame = CFrame.lookAt(
			unit_direction * distance_scale * settings.z_near, 
			unit_direction * distance_scale * settings.z_far
		)
		froxel_source.Speed = NumberRange.new((settings.z_far - settings.z_near) * distance_scale / settings.regen_period)
		froxel_source.Size = NumberSequence.new(
			size_at_z_near * distance_scale / flatten_factor,
			size_at_z_far * distance_scale / flatten_factor
		)
		froxel_source.TimeScale = 1
		froxel_source:Clear()
	end
	
	if current_rebuild_info ~= nil then
		current_rebuild_info.finish()
	end
	local running = true
	current_rebuild_info = {}
	function current_rebuild_info.finish()
		running = false
	end
	
	task.spawn(function()
		local emit_period = settings.regen_period / settings.resolution_z
		local accumulator = 0
		local switch_speed_time = os.clock() + settings.regen_period
		local base_time_scale = 1
		while running do
			if accumulator > emit_period then
				accumulator %= emit_period
				
				for index, froxel_path in froxel_paths do
					local froxel_source = froxel_path.Source
					if settings.rotate_froxels then
						froxel_source.Rotation = NumberRange.new(math.random(0, 3) * 90)
					end
					froxel_source:Emit(1)
				end
				
				if os.clock() > switch_speed_time then
					base_time_scale = settings.regen_period / settings.regen_period_slow
					for index, froxel_path in froxel_paths do
						local froxel_source = froxel_path.Source
						froxel_source.TimeScale = base_time_scale
					end
				end
			end
			accumulator += RunService.RenderStepped:Wait() * base_time_scale
		end
	end)
end
reset_froxel_paths()

--[[
	Render step
]]

local function render_step()
	local settings = {
		dithering = Settings:GetAttribute("Dithering"),
		dithering_adaptive = Settings:GetAttribute("DitheringAdaptive"),
		dithering_depth_factor = Settings:GetAttribute("DitheringDepthFactor"),
		dithering_size_factor = Settings:GetAttribute("DitheringSizeFactor"),
		dithering_temporal = Settings:GetAttribute("DitheringTemporal"),
		light_influence = Settings:GetAttribute("LightInfluence"),
		resolution_xy = Settings:GetAttribute("ResolutionXY"),
		resolution_z = Settings:GetAttribute("ResolutionZ"),
		tint = Settings:GetAttribute("Tint"),
		z_offset = Settings:GetAttribute("ZOffset"),
	}
	
	local camera_cframe = workspace.CurrentCamera:GetRenderCFrame()
	froxel_host.CFrame = camera_cframe
	
	local dither_set = {DITHER_OFF_TEXTURE}
	if settings.dithering then
		local average_opacity = 0.25
		if settings.dithering_adaptive then
			average_opacity = (settings.tint.R + settings.tint.G + settings.tint.B) / 3
		end
		local available_shades = math.clamp((1 - BASE_TRANSPARENCY) * average_opacity, 0, 1) * 512 / settings.dithering_depth_factor
		local texture_shades = DITHER_START_SHADES
		local shade_index = 1
		while texture_shades > available_shades and shade_index < DITHER_NUM_SHADES do
			texture_shades /= 2
			shade_index += 1
		end
		
		local available_resolution = 256
		if settings.dithering_adaptive then
			local viewport_size = workspace.CurrentCamera.ViewportSize
			local viewport_max_axis = math.max(viewport_size.X, viewport_size.Y)
			available_resolution = viewport_max_axis / (settings.resolution_xy - 1) * settings.dithering_size_factor
		end
		local texture_resolution = DITHER_START_RESOLUTION
		local resolution_index = 1
		while
			math.abs(texture_resolution - available_resolution) > math.abs(texture_resolution/2 - available_resolution)
			and resolution_index < DITHER_NUM_RESOLUTIONS
		do
			texture_resolution /= 2
			resolution_index += 1
		end
		
		dither_set = DITHER_ADAPTIVE_TEXTURES[resolution_index][shade_index]
	end
	
	local dither_rng = Random.new(if settings.dithering_temporal then math.random(-10000, 10000) else 0)
	
	for index, froxel_path in froxel_paths do
		local froxel_source = froxel_path.Source
		froxel_source.LightInfluence = settings.light_influence
		froxel_source.Texture = dither_set[dither_rng:NextInteger(1, #dither_set)]
		froxel_source.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(0, 0, 0)),
			ColorSequenceKeypoint.new(1 / settings.resolution_z, settings.tint),
			ColorSequenceKeypoint.new(1 - (1 / settings.resolution_z), settings.tint),
			ColorSequenceKeypoint.new(1, Color3.new(0, 0, 0))
		})
		froxel_source.ZOffset = settings.z_offset
	end
end
local bound_to_render_step = false
local function reset_render_step()
	if bound_to_render_step then
		RunService:UnbindFromRenderStep("VOLUMIKA_render_step")
		bound_to_render_step = false
	end
end
local function init_render_step()
	RunService:BindToRenderStep("VOLUMIKA_render_step", Enum.RenderPriority.Last.Value, render_step)
	bound_to_render_step = true
end
reset_render_step()

--[[
	Public API
]]

local Main = {}
local is_started = false

function Main.start(volumika_folder)
	if is_started then
		return
	end
	is_started = true
	init_toplevel_instances(volumika_folder)
	init_froxel_host()
	rebuild_froxel_paths()
	init_render_step()
end

function Main.stop()
	if not is_started then
		return
	end
	is_started = false
	reset_render_step()
	reset_froxel_paths()
	reset_froxel_host()
	reset_toplevel_instances()
	end

if script:IsA("ModuleScript") then
	return Main
else
	local function find_volumika_install()
		local advanced_settings = script.Parent
		if advanced_settings == nil or not advanced_settings:IsA("Configuration") then return nil end
		local basic_settings = advanced_settings.Parent
		if basic_settings == nil or not basic_settings:IsA("Configuration") then return nil end
		local volumika_folder = basic_settings.Parent
		if volumika_folder == nil or not volumika_folder:IsA("Folder") then return nil end
		return {
			volumika_folder = volumika_folder,
			basic_settings = basic_settings,
			advanced_settings = advanced_settings
		}
	end
	
	local install_info = find_volumika_install()
	assert(install_info ~= nil, "[VOLUMIKA] Your installation has become corrupted - VOLUMIKA can't find important folders. Please reinstall VOLUMIKA.")
	
	if install_info.basic_settings:GetAttribute("Enabled") then
		Main.start(install_info.volumika_folder)
	end
	
	install_info.basic_settings:GetAttributeChangedSignal("Enabled"):Connect(function()
		if install_info.basic_settings:GetAttribute("Enabled") then
			Main.start(install_info.volumika_folder)
		else
			Main.stop()
		end
	end)
end