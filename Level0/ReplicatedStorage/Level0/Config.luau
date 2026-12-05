-- Level 0 tuning, shared by the server (Level0Director) and every client.
-- The Scrap Monster has its own settings in ReplicatedStorage.ScrapMonster.Config.

local Config = {
	-- Moving around (studs per second)
	WalkSpeed = 12,
	SprintSpeed = 24, -- the monster chases at 17.5 to 20.5, so a sprinting player pulls away
	StaminaSeconds = 10, -- seconds of sprinting on a full bar (was 16)
	StaminaRefill = 9, -- seconds to refill an empty bar while walking, twice as fast standing still (was 4)
	StaminaResume = 0.15, -- after running dry you can sprint again once the bar is back to this

	-- Sanity: one meter shared by the whole server (100 = calm, 0 = gone)
	HallucinationDelay = 180, -- nobody sees things until the group has been here this long (3 min)
	HallucinationSanity = 60, -- ...and sanity is below this
	SanityLossPerMinute = 13.5, -- for the first HallucinationDelay seconds (100 -> 60 after 3 minutes)
	SanityLossPerMinuteLate = 5, -- after that
	SanityLossChase = 0.9, -- extra per second while the monster is chasing anyone
	SanityLossDeath = 8, -- whenever someone gets caught
	SanityLossBlackout = 4, -- every blackout
	AlmondWaterRestore = 20,

	-- Blackouts (everyone at the same moment)
	FirstBlackout = 75, -- earliest first blackout, seconds into the level...
	FirstBlackoutJitter = 15, -- ...plus up to this many seconds (so the first one lands at 75 to 90 s)
	BlackoutGapMin = 150, -- seconds between blackouts at full sanity (they come faster as it drops)
	BlackoutGapMax = 270,
	BlackoutLengthMin = 7,
	BlackoutLengthMax = 13,

	-- Almond Water
	AlmondWaterBottles = 14,
	AlmondWaterRespawn = 75, -- seconds before a drunk bottle turns up somewhere else

	-- Background music ("No One Reflected"); it ducks under the monster when it's close
	MusicVolume = 0.16,

	-- Lives (ServerScriptService.LivesService)
	StartingLives = 8,
	MaxLives = 8,
	EscapesForLife = 3, -- outrun the monster this many times and you earn a life back...
	LifeRewardCooldown = 180, -- ...at most once every this many seconds
	GameOverDelay = 12, -- seconds of "TAPE ENDED" before the level restarts when everyone is out

	-- Mimics (ServerScriptService.MimicService): something wearing a teammate's face
	MimicFirstDelay = 240, -- none before this many seconds into the level
	MimicIntervalMin = 200, -- seconds between attempts...
	MimicIntervalMax = 380,
	MimicChance = 0.6, -- ...and the chance each attempt actually spawns one
	MimicLifetime = 160, -- it gives up after this long
	MimicWalkSpeed = 11, -- a little slower than you walk
	MimicAttackSpeed = 21, -- faster than walking, slower than sprinting

	-- The exit
	NextLevelPlaceId = 15911804376, -- Level 1
	DispatchPlaceId = 15911671174,
	ExitMotorSeconds = 30, -- how long the release motor takes to drag the real exit open
	ExitMotorNoise = 520, -- how far the motor carries, in studs (walls roughly halve it); the monster hears it
	ExitMotorNoiseEvery = 3, -- seconds between the motor's noise pulses
	ExitKnockNoise = 46, -- knocking on an exit door can be heard nearby too
	ExitTransition = 3, -- seconds of "tape stop" before the whole server is teleported
}

return Config
