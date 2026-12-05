-- Run with the StoryTransfer ModuleScript or pass the exported module to a standalone Luau VM.
return function(Transfer)
	local calls, reservations = {}, 0
	local service = { refuse = false }
	function service:ReserveServerAsync(place)
		assert(place == 101)
		reservations += 1
		return "reservation-" .. reservations
	end
	function service:TeleportAsync(place, players, options)
		table.insert(calls, { place = place, players = players, options = options })
		if self.refuse then error("simulated connection failure") end
	end
	local function options()
		return { SetTeleportData = function(self, data) self.data = data end }
	end
	local function player(id, party, callsign, lives)
		local p = { UserId = id, lives = lives, source = 100 }
		function p:GetAttribute(name) assert(name == "Lives"); return self.lives end
		function p:GetJoinData()
			return { SourceGameId = 99, SourcePlaceId = self.source,
				TeleportData = { fromLobby = true, partyId = party, callsign = callsign } }
		end
		return p
	end
	local current = true
	local transfer = Transfer.new(service, options, 99, 100, 101, function() return current end)
	local a, b = player(10, "A", "ROOM SIX", 6), player(11, "A", "ROOM SIX", 0)
	local sent = {}
	service.refuse = true
	assert(not pcall(transfer.advance, { a, b }, sent) and not next(sent))
	service.refuse = false
	a.lives = 5
	transfer.advance({ a, b }, sent)
	local handoff = calls[#calls].options
	assert(reservations == 1 and #calls == 2 and sent[a] and sent[b])
	assert(handoff.data.partyId == "A" and handoff.data.callsign == "ROOM SIX")
	assert(handoff.data.fromLevel == 0 and handoff.data.lives["10"] == 5 and handoff.data.lives["11"] == 0)
	assert(transfer.matches(a, handoff) and not transfer.matches(a, {}) and not transfer.matches(a, nil))
	transfer.advance({ a, b }, sent)
	assert(#calls == 2)
	transfer.advance({ b }, {}) -- later initialization failure for just this player
	assert(#calls[#calls].players == 1 and calls[#calls].options.ReservedServerAccessCode == handoff.ReservedServerAccessCode)
	local c = player(12, "B", "ROOM SEVEN", 8)
	transfer.advance({ a, c }, sent)
	assert(reservations == 2 and calls[#calls].options.data.partyId == "B")
	c.source = 333 -- an arrival from outside Dispatch cannot provide a party identity
	transfer.advance({ c }, {})
	assert(calls[#calls].options.data.partyId == nil and calls[#calls].options.data.callsign == nil)
	current = false
	assert(not pcall(transfer.advance, { a }, {}))
	local count = reservations
	service.refuse = true
	assert(not pcall(Transfer.dispatch, service, options, 100, a))
	service.refuse = false
	Transfer.dispatch(service, options, 100, a)
	local arrival = calls[#calls]
	assert(arrival.place == 100 and #arrival.players == 1 and arrival.players[1] == a)
	assert(reservations == count and arrival.options.ReservedServerAccessCode == nil)
	assert(arrival.options.data.kind == "return" and arrival.options.data.fromLevel == 0)
	return "PASS: reserved group and individual retries, lives, party isolation, rewind and Dispatch"
end
