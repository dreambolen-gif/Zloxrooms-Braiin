-- credit to: Furret64

local BASE_FOV = 58 -- Vertical field of view for the handheld camera.
local camera = workspace.CurrentCamera
while not camera do
	workspace:GetPropertyChangedSignal("CurrentCamera"):Wait()
	camera = workspace.CurrentCamera
end
camera.FieldOfView = BASE_FOV