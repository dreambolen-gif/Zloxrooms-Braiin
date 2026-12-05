local storage = game:GetService("ReplicatedStorage")
local makeChairs = require(storage:WaitForChild("LobbyOperatorChairs"))
for _, name in {"Site0Lobby", "ObservationRoom"} do
 local area = workspace:FindFirstChild(name)
 if area then
  for label, apply in {chairs=makeChairs} do
   local ok, result = pcall(apply, area)
   if not ok then warn("Using the Studio fallback for lobby "..label..": ", result) end
  end
 end
end
