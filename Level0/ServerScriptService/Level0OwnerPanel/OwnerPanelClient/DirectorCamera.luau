local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local DirectorCamera = {}

function DirectorCamera.attach(player, onChanged)
	local mode
	local saved
	local follow
	local connection

	local function restore()
		if not saved then return end
		player.CameraMinZoomDistance = 0.5
		player.CameraMaxZoomDistance = saved.max
		player.CameraMinZoomDistance = saved.min
		player.CameraMode = saved.mode
		local camera = workspace.CurrentCamera
		if camera and camera.CameraSubject == follow then
			local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			if humanoid then camera.CameraSubject = humanoid end
		end
		saved, follow = nil, nil
	end

	local function setMode(nextMode)
		restore()
		mode = nextMode
		onChanged(mode)
		return mode
	end

	local function step()
		if not mode then return end
		local camera = workspace.CurrentCamera
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if not camera or not humanoid or humanoid.Health <= 0 then
			setMode(nil)
			return
		end
		if camera.CameraType == Enum.CameraType.Scriptable or player:GetAttribute("Spectating") then
			restore()
			return
		end
		local subject = humanoid
		local distance = 13
		if mode == "wanderer" then
			local models = CollectionService:GetTagged("OwnerCameraWanderer")
			local model = models[#models]
			subject = model and model:IsDescendantOf(workspace) and model:FindFirstChild("Body")
			if not subject or not subject:IsA("BasePart") then
				setMode(nil)
				return
			end
			distance = math.max(13, subject.Size.Y * 1.55)
		end
		if not saved then
			saved = { mode = player.CameraMode, min = player.CameraMinZoomDistance, max = player.CameraMaxZoomDistance }
			player.CameraMode = Enum.CameraMode.Classic
			player.CameraMaxZoomDistance = math.max(22, distance + 7)
			player.CameraMinZoomDistance = distance
		end
		if camera.CameraSubject ~= subject then camera.CameraSubject = subject end
		follow = subject
	end

	connection = RunService.RenderStepped:Connect(step)
	player.CharacterRemoving:Connect(function() setMode(nil) end)
	script.Destroying:Connect(function()
		connection:Disconnect()
		restore()
	end)
	return function(wanted)
		if mode == wanted then return setMode(nil) end
		setMode(wanted)
		step()
		return mode
	end
end

return DirectorCamera
