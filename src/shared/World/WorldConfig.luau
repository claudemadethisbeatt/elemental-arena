--!strict
--[[
	Names, tags and tunables shared by the Valley builder, server runtime and client. Pure data: no Roblox
	APIs, so it loads under Lune.

	The world talks to clients through attributes on tagged instances only (what is one player's alone goes through
	ProfileChanged). It reads the combat attributes that the game already publishes and never writes them.
]]

local WorldConfig = {}

WorldConfig.WORLD_NAME = "Valley"
-- The surveyed land of a place made by `lune run build` (Builder/LandCode), in ServerStorage: clients never download it.
WorldConfig.LAND_NAME = "ValleyLand"
-- Raise it whenever the builder makes something different: a baked copy with another number is built anew.
WorldConfig.VERSION = 8
-- Where a server puts whatever stood in the valley's place (an old arena, a baseplate) for its session.
WorldConfig.ASIDE_NAME = "ReplacedByValley"
-- every Lighting effect and Clouds object this system creates starts with this, so removal finds exactly those
WorldConfig.EFFECT_PREFIX = "Valley"

WorldConfig.TAGS = table.freeze({
	prop = "ReactiveProp", -- destructible cover (Model)
	dummy = "TrainingTarget", -- wobbling dummy (Model, no Humanoid)
	sway = "ValleySway", -- foliage, cloth, lanterns (Model)
	float = "ValleyFloat", -- slowly bobbing broken masonry (Model)
	gate = "ValleyGate", -- sealed barrier (Model)
	switch = "ValleySwitch", -- brazier, valve or resonance pad (Model)
	beacon = "ValleyBeacon", -- discovery shrine (Model)
	treasure = "ValleyTreasure", -- XP chest (Model)
	updraft = "ValleyUpdraft", -- rising wind column (Part)
	launch = "ValleyLaunchPad", -- ballistic wind pad (Part)
	light = "ValleyLight", -- distance-culled PointLight
	emitter = "ValleyEmitter", -- distance-culled ambient ParticleEmitter
	falls = "ValleyFalls", -- waterfall sheet, animated by the client (Part)
	duelArena = "ValleyDuelArena", -- a ring for two, high over the valley (Model)
	queuePad = "ValleyQueuePad", -- stand here to wait for an opponent (Model)
	duelBoard = "ValleyDuelBoard", -- shows who fights now (Model)
	sparRing = "ValleySparRing", -- a chalk ring for a friendly bout (Model)
	dojo = "ValleyDojo", -- the training floor (Model)
	chime = "ValleyChime", -- a gong or a bell (Model)
	seat = "ValleySeat", -- where a spectator stands (Part)
	path = "ValleyPath", -- one point of a walk round the shrine (Part)
	perch = "ValleyPerch", -- where birds sit (Part)
	secret = "ValleySecret", -- a small thing to find (Model)
	way = "ValleyWay", -- a tower of pipes that says where a shrine lies (Model)
	tide = "ValleyTide", -- the drowned ring in Mirrormere (Model)
	rim = "ValleyRim", -- a spectators' gallery over a duelling ring (Model)
	detail = "ValleyDetail", -- one map cell of small trim, drawn only when it is near (Folder)
})

WorldConfig.VOID_Y = -139 -- below this a character is brought back to the shrine
WorldConfig.DEEP = 0.6 -- this part of the way down to it, a fall is below all the ground there is
WorldConfig.BEYOND = 40 -- this far past the containment ring counts as out of the world
WorldConfig.CRACKED_AT = 0.6 -- fraction of a prop's health at which it shows its first cracks
WorldConfig.PAD_RADIUS = 5.5
-- The timings (regrowth, debris, launch cooldown) are in Config/Timings, in ms.

return table.freeze(WorldConfig)
