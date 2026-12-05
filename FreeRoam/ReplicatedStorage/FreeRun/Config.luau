-- Free Run Unlimited tuning. All distances in studs unless named *Meters.
local Config = {}

Config.GENERATION_VERSION = 1

-- Movement matches Level 0 (walk 12, sprint 24, 10 s stamina, 9 s refill).
Config.WALK_SPEED = 12
Config.SPRINT_SPEED = 24
Config.STAMINA_SECONDS = 10
Config.STAMINA_REFILL_SECONDS = 9
-- Stamina-limited sprint averages (24*10 + 12*9) / 19 = 18.3 studs/s.
Config.EFFECTIVE_RUN_SPEED = (24 * 10 + 12 * 9) / 19

-- Design meters -> studs. 2 makes the Endless Office Floor long side (2,832 m) 5,664 studs:
-- 5664 / 18.3 = 309 s, about 5 min 9 s of fast running, matching the ~5 min 15 s design target.
Config.STUDS_PER_METER = 2

-- District interior grid: every block is PITCH studs, with a HALL-wide hall strip on its west and south side.
Config.PITCH = 200
Config.HALL = 24
Config.CEILING = 13
Config.WALL_T = 1
Config.DOOR_W = 14
Config.SEAM_GAP = 160 -- gap between district slots, holds the transition corridors
Config.CONNECTOR_W = 16
Config.SLOT_Y = { [0] = 0, [1] = -400 } -- two reusable sector slots, stacked
Config.STATION_SPACING = 12 -- blocks between rally stations (~4-6 min of travel)

-- Streaming budget (server). Blocks within LOAD_RADIUS of any player are built.
Config.LOAD_RADIUS = 2
-- Keep a full movement/encounter buffer around each player without building distant corners.
Config.PREFETCH_STUDS = 204
Config.MAX_ACTIVE_BLOCKS = 140
Config.UNLOAD_GRACE = 8 -- seconds a block stays after nobody needs it
Config.BUILD_PER_STEP = 3

-- Room mix by count (Free Run Plan: ~75% familiar, 20% altered, 5% landmark/rare).
Config.GROUP_WEIGHTS = { common = 75, altered = 20, rare = 5 }

-- Party / places (same universe 5501944696).
Config.LOBBY_PLACE_ID = 15911671174
Config.MAX_CREW = 8

-- Pings
Config.PING_COOLDOWN = 0.8
Config.PING_RANGE = 600
Config.PING_LIFETIME = 9

-- Horror pacing (seconds)
Config.DIRECTOR_TICK = 2
Config.QUIET_MIN, Config.QUIET_MAX = 70, 140
Config.EVENT_COOLDOWN = 45
Config.ENTITY_COOLDOWN = 180
Config.ENTITY_LOSE_INTEREST = 6
Config.ENTITY_SPEED = 13 -- between walk 12 and sprint 24: sprinting escapes, walking doesn't
Config.STATION_SAFE_RADIUS = 45

-- Lore / UI palette (Site-0, from the level notes)
Config.Colors = {
	Background = Color3.fromRGB(5, 13, 11),
	Panel = Color3.fromRGB(10, 25, 20),
	Line = Color3.fromRGB(40, 96, 74),
	Text = Color3.fromRGB(178, 255, 208),
	Dim = Color3.fromRGB(100, 160, 130),
	Amber = Color3.fromRGB(255, 196, 92),
	Green = Color3.fromRGB(118, 255, 152),
	Red = Color3.fromRGB(255, 88, 76),
}

-- Uploaded ZloxRooms assets (same universe). Textures from Level 0; sounds from the Lobby kit.
Config.Assets = {
	-- Level 0 place's own ceiling tile (the old 451274317 is "not approved for the requester" here).
	-- Walls and carpet use the L0Wallpaper / L0Carpet MaterialVariants in MaterialService instead of textures.
	CeilingTile = "rbxassetid://70606478284930" :: string?,
	Grain = "rbxassetid://133071901810248",
}
Config.Sounds = {
	AirHum = 9125446564, MachineRoom = 9112825488, Buzz = 8865081402, Flicker = 6958305526,
	Knock = 9114141413, Whisper = 2643071410, Chime = 3083215641, Beep = 9114650491,
	Click = 9125609743, PowerDown = 9119856673, Static = 81486637394198, Klaxon = 9118805558,
	Boom = 9125668055, Typing = 9116157899, Hum = 126716121470722,
}

return Config
