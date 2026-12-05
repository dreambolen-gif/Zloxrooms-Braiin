-- EnthusiastDirector (server): the Costco Enthusiast, a shopper who roams the supermarket.
--
-- * Wanders between the market's departments with PathfindingService, pausing to look around.
-- * Talking to him uses the same Dialog remote and dialog box as the story NPCs; his branching
 --   conversations extend it with player choices (DialogChoice remote, handled by StoryClient).
-- * While a conversation is running he stands still and faces the player, then resumes wandering.
-- * He steps aside (like the other NPCs) once the story reaches the cutscene.

local Players = game:GetService("Players")
local PathfindingService = game:GetService("PathfindingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local story = ReplicatedStorage:WaitForChild("Story")
local remotes = story:WaitForChild("Remotes")
local dialogRemote = remotes:WaitForChild("Dialog")
local choiceRemote = remotes:WaitForChild("DialogChoice")
local market = ReplicatedStorage:WaitForChild("Market")
local dialogue = require(market:WaitForChild("EnthusiastDialogue"))

local TYPE_SPEED, LINE_HOLD = 0.035, 1.7 -- must match StoryClient/StoryDirector
local NAME = dialogue.Name
local rng = Random.new()

-- Walkable spots around the market: aisles, departments and the checkout side.
local WANDER = {
	Vector3.new(-35, 3.2, -59), -- snacks & candy
	Vector3.new(65, 3.2, -75), -- household
	Vector3.new(142, 3.2, -70), -- drinks
	Vector3.new(160, 3.2, -40), -- east aisle
	Vector3.new(100, 3.2, -40), -- center walkway
	Vector3.new(65, 3.2, -20), -- mid-front
	Vector3.new(-35, 3.2, -40), -- west aisle
	Vector3.new(0, 3.2, -60), -- aisle between departments
	Vector3.new(40, 3.2, 5), -- front of the store
	Vector3.new(-60, 3.2, -20), -- west side
}

local npc = workspace:FindFirstChild(NAME)
if not npc then
	warn("[Enthusiast] missing NPC " .. NAME)
	return
end
local humanoid = npc:FindFirstChildOfClass("Humanoid")
local root = npc:FindFirstChild("HumanoidRootPart")
if not humanoid or not root then
	warn("[Enthusiast] NPC has no Humanoid/HumanoidRootPart")
	return
end
root:SetNetworkOwner(nil) -- keep the server in control so he walks smoothly for everyone

----------------------------------------------------------------------
-- Dialogue sessions
----------------------------------------------------------------------

local sessions = {} -- player -> true while their conversation is running
local expectChoice = {} -- player -> callback awaiting a dialog choice
local lastConversation = nil

local function lineLength(line)
	return #line * TYPE_SPEED + LINE_HOLD
end
local function dialogLength(lines)
	local total = 0
	for _, line in lines do
		total += lineLength(line)
	end
	return total
end

local function anyTalking()
	return next(sessions) ~= nil
end

choiceRemote.OnServerEvent:Connect(function(player, index)
	local callback = expectChoice[player]
	if callback then
		expectChoice[player] = nil
		task.spawn(callback, index)
	end
end)

local function waitForChoice(player, count, timeout)
	local picked = nil
	local callback
	callback = function(index)
		if typeof(index) == "number" and index == math.floor(index) and index >= 1 and index <= count then
			picked = index
		else
			expectChoice[player] = callback -- keep waiting on a bad index
		end
	end
	expectChoice[player] = callback
	local deadline = os.clock() + timeout
	while picked == nil and os.clock() < deadline and sessions[player] do
		task.wait(0.1)
	end
	if expectChoice[player] then
		expectChoice[player] = nil
	end
	return picked
end

local function speakNode(player, node)
	local optionTexts = nil
	if node.options then
		optionTexts = table.create(#node.options)
		for index, option in node.options do
			optionTexts[index] = option.text
		end
	end
	dialogRemote:FireClient(player, NAME, node.lines, nil, optionTexts)
	if not node.options then
		return -- branch finished; the client hides the box when the lines end
	end
	-- the client shows the options once the lines finish typing, so allow time for both
	local picked = waitForChoice(player, #node.options, dialogLength(node.lines) + 22)
	if picked then
		speakNode(player, node.options[picked])
	end
end

local function startConversation(player)
	if sessions[player] or npc.Parent ~= workspace then
		return
	end
	sessions[player] = true
	humanoid:MoveTo(root.Position) -- stop walking

	-- stand still and face the player for the whole conversation
	task.spawn(function()
		while sessions[player] do
			local character = player.Character
			local target = character and character:FindFirstChild("HumanoidRootPart")
			if target then
				local pos = root.Position
				local look = Vector3.new(target.Position.X, pos.Y, target.Position.Z)
				if (look - pos).Magnitude > 0.1 then
					root.CFrame = CFrame.lookAt(pos, look)
				end
			end
			task.wait(0.15)
		end
		end)

	-- pick a random conversation, avoiding an immediate repeat
	local count = #dialogue.Conversations
	local index = rng:NextInteger(1, count)
	if index == lastConversation and count > 1 then
		index = index % count + 1
	end
	lastConversation = index
	local conversation = dialogue.Conversations[index]

	-- sometimes open with a bark line for extra variety
	local lines = conversation.lines
	if rng:NextNumber() < 0.5 then
		lines = table.clone(lines)
		table.insert(lines, 1, dialogue.Barks[rng:NextInteger(1, #dialogue.Barks)])
	end

	speakNode(player, { lines = lines, options = conversation.options })
	sessions[player] = nil
end

Players.PlayerRemoving:Connect(function(player)
	sessions[player] = nil
	expectChoice[player] = nil
end)

----------------------------------------------------------------------
-- Appearance: dress him as a random friend of someone in the server.
-- Uses the real avatar of that friend (HumanoidDescription), applied once per
-- session; if friends can't be read (privacy, empty server, API failure) he
-- keeps his default look. The talk prompt is re-attached afterwards because
-- ApplyDescription can replace the torso the prompt lives on.
----------------------------------------------------------------------

local friendCache = {} -- userId -> friend id list for this session; avoids repeat API calls
local attachPrompt -- set below; re-attaches the talk prompt after an appearance change

local function collectCandidates()
	local present = {}
	for _, player in Players:GetPlayers() do
		present[player.UserId] = true
	end

	local candidates, seen = {}, {}
	for _, player in Players:GetPlayers() do
		if friendCache[player.UserId] == nil then
			local ok, pages = pcall(function()
				return Players:GetFriendsAsync(player.UserId)
			end)
			-- A failed/private friend list is cached as empty so we never retry it.
			local ids = {}
			if ok and pages then
				for _, item in pages:GetCurrentPage() do
					if typeof(item.Id) == "number" then
						table.insert(ids, item.Id)
					end
				end
			end
			friendCache[player.UserId] = ids
		end
		for _, id in friendCache[player.UserId] do
			-- Skip anyone already in this server so the NPC never duplicates a present player.
			if not seen[id] and not present[id] then
				seen[id] = true
				table.insert(candidates, id)
			end
		end
	end
	return candidates
end

local appearanceApplied = false

local function tryApplyFriendAppearance()
	local candidates = collectCandidates()
	if #candidates == 0 then
		return false
	end
	local userId = candidates[rng:NextInteger(1, #candidates)]
	local ok, description = pcall(function()
		return Players:GetHumanoidDescriptionFromUserId(userId)
	end)
	if not ok or not description then
		return false
	end
	ok = pcall(function()
		humanoid:ApplyDescription(description)
	end)
	if ok then
		appearanceApplied = true
		-- ApplyDescription can replace the torso the prompt lives on, so re-attach it.
		if attachPrompt then
			attachPrompt()
		end
		return true
	end
	return false
end

task.spawn(function()
	task.wait(5) -- let joining players settle before reading friend lists
	if tryApplyFriendAppearance() then
		return
	end
	-- No eligible friends yet (empty server, privacy restrictions, failure):
	-- retry when someone else joins, a few times at most, then keep the default look.
	local attempts = 0
	local connection
	connection = Players.PlayerAdded:Connect(function()
		if appearanceApplied then
			connection:Disconnect()
			return
		end
		attempts += 1
		if attempts > 5 then
			connection:Disconnect()
			return
		end
		task.wait(5)
		tryApplyFriendAppearance()
		if appearanceApplied then
			connection:Disconnect()
		end
	end)
end)

----------------------------------------------------------------------
-- The talk prompt (same pattern as the story NPCs' prompts)
----------------------------------------------------------------------

local function attachPromptImpl()
	local host = npc:FindFirstChild("UpperTorso") or npc:FindFirstChild("Torso") or npc:FindFirstChild("Head")
	if not host then
		return
	end
	local old = host:FindFirstChildOfClass("ProximityPrompt")
	if old then
		old:Destroy()
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Talk"
	prompt.ObjectText = NAME
	prompt.RequiresLineOfSight = false
	prompt.Parent = host
	prompt.Triggered:Connect(startConversation)
end
attachPrompt = attachPromptImpl
attachPromptImpl()

----------------------------------------------------------------------
-- Wandering
----------------------------------------------------------------------

task.spawn(function()
	local function load(id)
		local animation = Instance.new("Animation")
		animation.AnimationId = "rbxassetid://" .. id
		return humanoid:LoadAnimation(animation)
	end
	local idle = load(180435571) -- default R6 idle
	local walk = load(180426354) -- default R6 walk
	idle:Play(0.2)
	humanoid.Running:Connect(function(speed)
		if speed > 0.5 then
			walk:Play(0.2)
			idle:Stop(0.2)
		else
			idle:Play(0.2)
			walk:Stop(0.2)
		end
	end)

	local last = nil
	while npc.Parent == workspace do
		if anyTalking() then
			task.wait(0.25)
			continue
		end

		-- pick a new spot to visit
		local target = WANDER[rng:NextInteger(1, #WANDER)]
		if target == last and #WANDER > 1 then
			target = WANDER[(table.find(WANDER, target) % #WANDER) + 1]
		end
		last = target

		local path = PathfindingService:CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = false })
		local ok = pcall(function()
			path:ComputeAsync(root.Position, target)
		end)
		if not ok or path.Status ~= Enum.PathStatus.Success then
			task.wait(1) -- unreachable right now; try another spot
			continue
		end

		local waypoints = path:GetWaypoints()
		for index = 2, #waypoints do
			if anyTalking() then
				break
			end
			local waypoint = waypoints[index]
			if waypoint.Action == Enum.PathWaypointAction.Jump then
				humanoid.Jump = true
			end
			humanoid:MoveTo(waypoint.Position)
			local reached, done = false, false
			local connection = humanoid.MoveToFinished:Connect(function(result)
				reached, done = result, true
			end)
			local started = os.clock()
			while not done and os.clock() - started < 6 do
				task.wait(0.1)
			end
			connection:Disconnect()
			if not reached then
				break -- stuck or blocked; re-path next loop
			end
		end
		-- hang around and glance at the shelves
		if rng:NextNumber() < 0.6 and not anyTalking() then
			local until_ = os.clock() + rng:NextNumber(2, 5)
			while os.clock() < until_ do
				if anyTalking() then
					break
				end
				if rng:NextNumber() < 0.4 then
					local yaw = rng:NextNumber(-math.pi, math.pi)
					root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, yaw, 0)
				end
				task.wait(1.2)
			end
		end
		task.wait(rng:NextNumber(0.5, 1.5))
	end
end)

----------------------------------------------------------------------
-- Step aside when the story takes over, like the other NPCs
----------------------------------------------------------------------

story:GetAttributeChangedSignal("Phase"):Connect(function()
	local phase = story:GetAttribute("Phase")
	if phase == "Cutscene" or phase == "Chase" then
		for player in sessions do
			sessions[player] = nil
		end
		npc.Parent = ServerStorage
	end
end)