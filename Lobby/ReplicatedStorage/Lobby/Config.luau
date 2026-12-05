-- Site-0 lobby settings, shared by LobbyServer and LobbyClient.
-- Destinations are the game's real places; only ones that are reachable from the lobby are
-- available (Level 1 and the ??? level keep their existing in-game routes).

local Config = {}

Config.LobbyPlaceId = 15911671174

Config.Destinations = {
	{
		key = "level0",
		number = "LEVEL 0",
		name = "THE LOBBY",
		placeId = 15911693431,
		available = true,
		threat = "HIGH",
		scene = "level0",
		description = "Endless yellow halls, damp carpet and the hum of fluorescent tubes. One confirmed hostile entity that hunts by sight and sound. Objective: locate the EXIT door.",
	},
	{
		key = "level1",
		number = "LEVEL 1",
		name = "BEYOND THE EXIT",
		placeId = 15911804376,
		available = false,
		threat = "UNKNOWN",
		scene = "store",
		lockedReason = "NO DIRECT ROUTE - reached only through the EXIT door in Level 0.",
		description = "Teams that made it through Level 0's exit report a vast, abandoned shopping floor: aisles, checkouts, flickering adverts.",
	},
	{
		key = "classified",
		number = "LEVEL ???",
		name = "CLASSIFIED",
		placeId = 15940098142,
		available = false,
		threat = "[REDACTED]",
		scene = "static",
		lockedReason = "CLASSIFIED - no authorised route exists.",
		description = "[DATA EXPUNGED]. Rumoured to be reachable from somewhere inside Level 0.",
	},
}

-- Free Roam is its own terminal section, not a level: same party flow, kept out of the level lists.
Config.FreeRoam = {
	key = "freerun",
	number = "FREE ROAM",
	name = "UNLIMITED",
	placeId = 70651096295101,
	available = true,
	threat = "VARIABLE",
	scene = "level0",
	rejoinable = true, -- a crewmate who drops out can go back to the same server (same seed) from any terminal
	description = "Unsurveyed halls past the mapped edge of Site-0. No exit to find and no clock: the halls never repeat, so you explore for as long as your crew holds together.\n"
		.. "• Map winding corridors and stumble into sectors: hubs, dorms, storage, filtration, utilities.\n"
		.. "• Ping what you find, vote on routes and regroup at safe rooms.\n"
		.. "• Restore power at relays and read the logs earlier crews left on their terminals.\n"
		.. "• Live through blackouts. Keep away from the Waiter, and don't trust anyone wearing a crewmate's name.",
}

Config.DefaultDestination = "level0"
-- Rejoin record per traveller (MemoryStore hash map, shared with FreeRoam, which removes it on END SESSION).
Config.ExpeditionMap = "Site0Expeditions_v1"
Config.ExpeditionRejoinSeconds = 2 * 60 * 60
Config.DefaultMaxSize = 4
Config.MinMaxSize = 1
Config.MaxMaxSize = 8
Config.CountdownSeconds = 10
Config.ListingTTL = 45 -- seconds a party listing lives without a refresh from its room
Config.ListingRefresh = 8 -- how often a room refreshes its listing
Config.CreateCooldown = 8

function Config.destination(key)
	for _, d in Config.Destinations do
		if d.key == key then
			return d
		end
	end
	if key == Config.FreeRoam.key then
		return Config.FreeRoam
	end
	return nil
end

return Config
