-- A confirmed end-session arrival closes only the route for its reserved Free Roam server.
local ExpeditionArrival = {}

function ExpeditionArrival.read(map, key, join, universeId, freeRoamPlaceId)
	local marker = if type(join) == "table" then join.TeleportData else nil
	if type(marker) == "table" and marker.kind == "freeRoamEnded"
		and join.SourceGameId == universeId and join.SourcePlaceId == freeRoamPlaceId
		and type(marker.serverId) == "string" and marker.serverId ~= "" then
		map:UpdateAsync(key, function(current)
			if type(current) == "table" and current.placeId == freeRoamPlaceId
				and current.serverId == marker.serverId then
				-- A nil result cancels an update. A short-lived table closes the route atomically.
				return { closed = true }
			end
			return nil
		end, 60)
	end
	return map:GetAsync(key)
end

return ExpeditionArrival
