--!strict
-- Scrap Monster tuning.
-- Every number here can also be overridden for one monster by adding an attribute
-- with the same name to that monster's model (select it > Properties > Attributes).
-- For reference: players walk at 12 and sprint at 24 (with stamina) in this game, see
-- ReplicatedStorage.Level0.Config. A sprinting player outruns the chase; a walking one doesn't.
--
-- The monster does NOT know where anyone is. It has to see you (field of view + line of sight,
-- with awareness building up over a moment) or hear you (sprinting is loud, walking is quiet,
-- walls muffle sound). Break line of sight for LoseSightTime seconds and it loses you: it only
-- has a rough idea where you went and searches nearby rooms before going back to patrolling.
-- States (the model's "State" attribute): Patrol, Suspicious, Investigate, Spot, Chase, Lost,
-- Search, Return, Kill.

local Config = {
	-- Movement
	PatrolSpeed = 8.5, -- wandering the halls (slower than a walking player)
	InvestigateSpeed = 12, -- heading for something it heard or glimpsed
	InvestigateUrgentSpeed = 15, -- ...when it was loud and close
	SearchSpeed = 10.5, -- sweeping rooms after losing you
	ChaseSpeed = 17.5, -- the moment it spots you
	ChaseSpeedMax = 20.5, -- after chasing for ChaseRampTime seconds (still slower than a sprint)
	ChaseRampTime = 8,
	SpotPause = 1.1, -- when it first spots you it stops and screams for this long (your head start)
	TurnLead = 0.2, -- seconds it aims ahead of a moving player when it has a clear run

	-- Vision
	SightRange = 115, -- how far it can see you (needs a clear line of sight)
	SightRangeDark = 50, -- during blackouts (a lit flashlight makes you easier to notice, not instantly seen)
	FieldOfView = 125, -- degrees, total; outside this cone it only notices you very close
	PeripheralRange = 12, -- notices you this close even behind it (if nothing is in the way)
	AwarenessRate = 1.9, -- awareness gained per second when you're right in front of it (1 = spotted)
	AwarenessFalloff = 0.22, -- ...multiplied down to this at the edge of its sight range
	AwarenessDecay = 0.3, -- awareness lost per second while it can't see you
	SuspiciousAt = 0.3, -- awareness at which it stops and turns toward you
	LoseSightTime = 3, -- seconds out of sight before a chase is lost (then it searches)
	MemoryLead = 1.1, -- seconds of your last seen movement it extrapolates while you're out of sight
	SenseRange = 7, -- right next to it around a corner: it hears you breathing and investigates

	-- Hearing (noise radius in studs; walls in the way shrink it)
	WalkNoise = 15,
	SprintNoise = 58,
	SprintNoiseMax = 92, -- after sprinting for SprintHeatTime seconds straight
	SprintHeatTime = 6,
	OccludedHearing = 0.55, -- noise radius multiplier when a wall is in the way
	HeardError = 0.25, -- it only knows roughly where a sound came from (fraction of the distance)
	HeardErrorMax = 24,
	BlackoutHearing = 1.3, -- it listens harder in the dark

	-- Searching
	SuspiciousTime = 1.1, -- seconds it stops to look/listen before investigating
	InvestigatePause = 2.2, -- seconds it looks around where the sound/glimpse was
	SearchDuration = 26, -- seconds it sweeps an area after losing you
	SearchRadius = 55,
	SearchPauseMin = 1.2,
	SearchPauseMax = 3.2,
	LostPause = 1.4, -- it stops and growls when it realises you're gone
	ReturnTime = 8, -- seconds it ignores faint noises while heading back to its patrol

	-- Keeping the pressure on (without cheating: it never learns where you exactly are)
	DriftInterval = 80, -- after this long without finding anyone it slips somewhere closer to the players
	DriftMin = 120, -- how close to a player it can reappear (out of sight)
	DriftMax = 200,
	PatrolBias = 0.4, -- chance a patrol leg heads toward the players' general area

	-- Attack
	CatchPadding = 1.25, -- extra reach around its body when it grabs (studs)
	KillPause = 2.4, -- seconds it stands over a victim before hunting again
	RespawnTime = 4, -- seconds from death to respawn (jumpscare + short death cam)
	SpawnGrace = 12, -- seconds after spawning when it only stalks you (no sprinting at you or
	-- reappearing near you), and prefers other players if there are any

	RetreatDistance = 260, -- after a kill it slips away at least this far before hunting the next spawn

	-- Blackouts (ReplicatedStorage.Level0): in the dark it creeps in closer and prowls faster
	BlackoutSpeedBoost = 1.35, -- PatrolSpeed multiplier while the lights are out
	BlackoutRelocateMin = 85, -- when the lights die it may reappear this close to someone (out of sight)
	BlackoutRelocateMax = 150,

	-- The exit's release motor (Level0Director). If the monster is farther than ExitRelocateMax from
	-- the door when the motor starts it may slip, once and unseen, to somewhere ExitRelocateMin..Max
	-- studs from the door. From there it has to walk. 0 = never: it only comes if it hears the motor.
	ExitRelocateMin = 170,
	ExitRelocateMax = 250,

	-- Pathfinding agent (matches the monster's hitbox)
	AgentRadius = 4,
	AgentHeight = 13,

	-- Ambience
	GrowlRange = 90, -- growls now and then while hunting within this distance of you
	ChaseMusicFade = 2.5, -- seconds the chase music takes to fade after a chase
}

return Config
