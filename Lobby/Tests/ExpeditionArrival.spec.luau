-- Pass the exported ExpeditionArrival module to this test; no Roblox services are used.
return function(Arrival)
	local place = 123
	local route = { placeId = place, serverId = "reservation-a", code = "test-only" }
	local newer = { placeId = place, serverId = "reservation-b", code = "new-test-only" }
	local map = { value = route, writes = 0, compares = 0 }
	function map:GetAsync(key) assert(key == "20"); return self.value end
	function map:UpdateAsync(key, transform, ttl)
		assert(key == "20" and ttl == 60)
		self.compares += 1
		local nextValue = transform(self.value)
		if self.interleave then
			self.value = self.interleave
			self.interleave = nil
			nextValue = transform(self.value)
		end
		if nextValue ~= nil then self.value = nextValue; self.writes += 1 end
	end
	local function visit(universe, source, marker)
		return Arrival.read(map, "20", { SourceGameId = universe, SourcePlaceId = source, TeleportData = marker }, 10, place)
	end
	local marker = { kind = "freeRoamEnded", serverId = route.serverId }
	assert(visit(nil, nil, nil) == route) -- ordinary arrival after a disconnect or failed transfer
	assert(visit(10, place, {}) == route)
	assert(visit(10, 321, marker) == route)
	assert(visit(11, place, marker) == route)
	assert(visit(10, place, { kind = marker.kind, serverId = "" }) == route)
	assert(map.compares == 0 and map.writes == 0)
	map.interleave = newer -- simulate a concurrent party launch between read and commit
	assert(visit(10, place, marker) == newer and map.writes == 0)
	assert(visit(10, place, marker) == newer and map.writes == 0) -- delayed duplicate
	map.value = route
	local closed = visit(10, place, marker)
	assert(closed.closed and not closed.code and map.writes == 1)
	assert(visit(10, place, marker) == closed and map.writes == 1)
	map.value = { placeId = place, code = "legacy" }
	assert(visit(10, place, marker).code == "legacy" and map.writes == 1)
	map.value = nil
	assert(visit(10, place, marker) == nil and map.writes == 1)
	return "PASS: ordinary, wrong source, race, delayed/duplicate arrival, legacy and missing route"
end
