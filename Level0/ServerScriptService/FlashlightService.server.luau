-- Flashlight (server)
--
-- Every character gets a flashlight in its head, off by default. Clients ask to switch it with
-- ReplicatedStorage.Level0.Remotes.Flashlight:FireServer(on). The light lives on the server so
-- everyone sees your beam; your own screen draws a camera-aimed beam instead (FlashlightController).
-- The character's "Flashlight" attribute says whether it's on (the monster can notice a lit
-- flashlight a little further off in a blackout, but it never gives you away by itself).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local remote = ReplicatedStorage:WaitForChild("Level0"):WaitForChild("Remotes"):WaitForChild("Flashlight")
local lastToggle = {} -- [Player] = os.clock()

local function lightOf(character)
	local head = character and character:FindFirstChild("Head")
	return head and head:FindFirstChild("Flashlight")
end

local function onCharacter(character)
	local head = character:WaitForChild("Head", 10)
	if not head then
		return
	end
	local old = head:FindFirstChild("Light") -- the old client-made light, if any
	if old then
		old:Destroy()
	end
	local light = Instance.new("SurfaceLight")
	light.Name = "Flashlight"
	light.Face = Enum.NormalId.Front
	light.Range = 35
	light.Angle = 47
	light.Brightness = 1.7
	light.Shadows = true
	light.Color = Color3.fromRGB(255, 244, 222)
	light.Enabled = false
	light.Parent = head
	character:SetAttribute("Flashlight", false)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid then
		humanoid.Died:Connect(function()
			light.Enabled = false
			character:SetAttribute("Flashlight", false)
		end)
	end
end

local function onPlayer(player)
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
end
Players.PlayerAdded:Connect(onPlayer)
for _, player in Players:GetPlayers() do
	onPlayer(player)
end
Players.PlayerRemoving:Connect(function(player)
	lastToggle[player] = nil
end)

remote.OnServerEvent:Connect(function(player, on)
	if typeof(on) ~= "boolean" then
		return
	end
	local now = os.clock()
	if now - (lastToggle[player] or 0) < 0.08 then
		return
	end
	lastToggle[player] = now
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local light = lightOf(character)
	if not light or not humanoid or humanoid.Health <= 0 then
		return
	end
	if on and (character:GetAttribute("FlashlightCutUntil") or 0) > workspace:GetServerTimeNow() then return end
	light.Enabled = on
	character:SetAttribute("Flashlight", on)
end)
