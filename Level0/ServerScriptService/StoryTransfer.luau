-- Create one instance per tape. A failed transfer keeps its reservation for the next attempt.
local StoryTransfer = {}

function StoryTransfer.new(service, makeOptions, gameId, lobbyId, nextId, isCurrent)
	local codes = {}
	local solo = {} -- players who arrived without Dispatch metadata share this tape's destination
	local route = {}

	local function crew(player)
		local join = player:GetJoinData()
		if join.SourceGameId == gameId and join.SourcePlaceId == lobbyId then
			local data = join.TeleportData
			if type(data) == "table" and data.fromLobby == true then
				local id = data.partyId
				if (type(id) == "string" and id ~= "") or type(id) == "number" then
					return id, if type(data.callsign) == "string" then data.callsign else nil
				end
			end
		end
		return solo, nil
	end

	function route.advance(players, sent)
		local groups = {}
		for _, player in players do
			if not sent[player] then
				local key, callsign = crew(player)
				local group = groups[key]
				if not group then
					group = { players = {}, lives = {}, callsign = callsign }
					groups[key] = group
				end
				table.insert(group.players, player)
				group.lives[tostring(player.UserId)] = player:GetAttribute("Lives")
			end
		end
		for key, group in groups do
			if not isCurrent() then error("round restarted") end
			local code = codes[key]
			if not code then
				code = service:ReserveServerAsync(nextId)
				codes[key] = code
			end
			if not isCurrent() then error("round restarted") end
			local options = makeOptions()
			options.ReservedServerAccessCode = code
			options:SetTeleportData({
				fromLevel = 0, lives = group.lives,
				partyId = if key ~= solo then key else nil, callsign = group.callsign,
			})
			service:TeleportAsync(nextId, group.players, options)
			for _, player in group.players do sent[player] = true end
		end
	end

	function route.matches(player, options)
		local key = crew(player)
		return options ~= nil and codes[key] ~= nil and options.ReservedServerAccessCode == codes[key]
	end


	return route
end

function StoryTransfer.dispatch(service, makeOptions, lobbyId, player)
	local options = makeOptions()
	options:SetTeleportData({ kind = "return", fromLevel = 0 })
	service:TeleportAsync(lobbyId, { player }, options)
end

return StoryTransfer
