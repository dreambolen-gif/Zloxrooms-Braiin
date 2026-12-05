--!strict
-- Scrap Monster tuning.
-- Every number here can also be overridden for one monster by adding an attribute
-- with the same name to that monster's model (select it > Properties > Attributes).
-- For reference: players walk at 12 and sprint at 24 (with stamina) in this game, see
-- ReplicatedStorage.Level0.Config. A sprinting player outruns the chase; a walking one doesn't.

local Config = {
	-- Movement
	StalkSpeed = 10, -- hunting you while it can't see you (it always knows where you are)
	SearchSpeed = 15, -- right after it loses sight of you
	SearchTime = 4, -- seconds it stays at SearchSpeed after losing you
	ChaseSpeed = 19, -- the moment it spots you
	ChaseSpeedMax = 21.5, -- after chasing for ChaseRampTime seconds
	ChaseRampTime = 6,
	SpotPause = 0.9, -- when it first spots you it stops and screams for this long (your head start)
	TurnLead = 0.2, -- seconds it aims ahead of a moving player when it has a clear run

	-- Senses
	SightRange = 150, -- how far it can see you (needs a clear line of sight)
	SenseRange = 16, -- it notices you this close even around a corner
	LoseSightTime = 2.5, -- seconds out of sight before a chase drops back to searching

	-- Attack
	CatchPadding = 1.25, -- extra reach around its body when it grabs (studs)
	KillPause = 2.4, -- seconds it stands over a victim before hunting again
	RespawnTime = 4, -- seconds from death to respawn (jumpscare + short death cam)
	SpawnGrace = 12, -- seconds after spawning when it only stalks you (no sprinting at you or
	-- reappearing near you), and prefers other players if there are any

	-- Keeping the pressure on
	RelocateDistance = 380, -- if its walking route to you is longer than this, it moves closer out of sight
	RelocateMin = 140, -- how close to you it can reappear (studs)
	RelocateMax = 230, -- how far from you it can reappear (studs)
	RelocateCooldown = 20,
	RetreatDistance = 260, -- after a kill it slips away at least this far before hunting the next spawn

	-- Blackouts (ReplicatedStorage.Level0): in the dark it creeps in closer and stalks faster
	BlackoutSpeedBoost = 1.35, -- StalkSpeed multiplier while the lights are out (13.5: faster than walking)
	BlackoutRelocateMin = 70, -- when the lights die it may reappear this close to you (out of sight)
	BlackoutRelocateMax = 130,

	-- Pathfinding agent (matches the monster's hitbox)
	AgentRadius = 4,
	AgentHeight = 13,

	-- Ambience
	GrowlRange = 90, -- growls now and then while hunting within this distance of you
	ChaseMusicFade = 2.5, -- seconds the chase music takes to fade after a chase
}

return Config
