--!strict
--[[
	Pure rules for the sky-drop spawn: how high, when the dive counts as landed, how long the landing pose
	and invulnerability last, and which aura tier the slam gets. PROVISIONAL tuning.

	Safety: a spawn under a ceiling shortens the drop or skips it; the dive has a hard timeout so nobody
	is ever stuck falling; the player is invulnerable for the whole dive plus the landing pose.
]]

local UltRules = require("./UltRules")

export type AuraTier = "Burst" | "Vortex" | "Boss"

local SpawnDropRules = {}

SpawnDropRules.DROP_HEIGHT = 160 -- studs above the spawn point when the sky is open
SpawnDropRules.MAX_HEIGHT = 180
SpawnDropRules.MIN_DROP_HEIGHT = 30 -- less clear sky than this and the drop is skipped
SpawnDropRules.CEILING_MARGIN = 8
SpawnDropRules.DIVE_TIMEOUT_SECONDS = 9 -- after this the player is placed on the ground and lands anyway
SpawnDropRules.LANDING_HOLD_SECONDS = 0.9 -- three-point pose before blending into CombatIdle
SpawnDropRules.INVULNERABLE_DIVE_SECONDS = SpawnDropRules.DIVE_TIMEOUT_SECONDS + 1
SpawnDropRules.INVULNERABLE_AFTER_LANDING = 1.0
SpawnDropRules.GROUND_CONTACT_HEIGHT = 4.4 -- root height above the ground that counts as touching down
SpawnDropRules.DIVE_FALL_SPEED = 80 -- studs/s the dive is capped at (free fall would be ~1.3 s, this ~2 s)
SpawnDropRules.SLAM_FALL_SPEED = 135 -- studs/s the cap rises to for the last stretch: a hard final acceleration
SpawnDropRules.SLAM_RAMP_HEIGHT = 70 -- studs above the ground where that final acceleration begins

-- clearance: studs of free sky above the spawn point (nil or math.huge = open). Returns the drop
-- height, or nil when there is no room to drop (the player just spawns and does the landing flourish).
function SpawnDropRules.dropHeight(clearance: number?): number?
	local free = if clearance == nil or clearance ~= clearance then math.huge else clearance
	local height = math.min(SpawnDropRules.DROP_HEIGHT, free - SpawnDropRules.CEILING_MARGIN)
	if height < SpawnDropRules.MIN_DROP_HEIGHT then
		return nil
	end
	return math.min(height, SpawnDropRules.MAX_HEIGHT)
end

-- heightAboveGround: studs from the root to the ground below (nil = nothing found in range). A fast
-- diver can be sampled already standing (height ~3) or just before contact, both count as landed.
function SpawnDropRules.hasLanded(heightAboveGround: number?): boolean
	return heightAboveGround ~= nil and heightAboveGround <= SpawnDropRules.GROUND_CONTACT_HEIGHT
end

-- Aura of the slam by the faller's level: 1-99 element burst, 100-249 ember vortex ring, 250+ boss flare
function SpawnDropRules.auraTier(level: unknown): AuraTier
	local tier: UltRules.Tier = UltRules.environmentTier(level, "Heavy")
	return if tier == "Domain" then "Boss" elseif tier == "Sky" then "Vortex" else "Burst"
end

-- The fall-speed cap by height above the ground: the steady dive speed up high, rising smoothly (ease-in) to the
-- slam speed at contact, so gravity visibly drags the diver into the ground. nil / junk height = the steady cap.
function SpawnDropRules.fallCap(heightAboveGround: number?): number
	if heightAboveGround == nil or heightAboveGround ~= heightAboveGround then
		return SpawnDropRules.DIVE_FALL_SPEED
	end
	local k = math.clamp(
		(SpawnDropRules.SLAM_RAMP_HEIGHT - heightAboveGround) / SpawnDropRules.SLAM_RAMP_HEIGHT,
		0,
		1
	)
	return SpawnDropRules.DIVE_FALL_SPEED
		+ (SpawnDropRules.SLAM_FALL_SPEED - SpawnDropRules.DIVE_FALL_SPEED) * k * k
end

-- 0 at the steady dive speed, 1 at the slam speed: drives the streak length, the camera push and the flash
function SpawnDropRules.slamAmount(fallSpeed: number): number
	if fallSpeed ~= fallSpeed then
		return 0
	end
	return math.clamp(
		(fallSpeed - SpawnDropRules.DIVE_FALL_SPEED)
			/ (SpawnDropRules.SLAM_FALL_SPEED - SpawnDropRules.DIVE_FALL_SPEED),
		0,
		1
	)
end

-- FOV pull-back (degrees added) while diving: widens smoothly as the fall speeds up
function SpawnDropRules.fovPullback(fallSpeed: number): number
	if fallSpeed ~= fallSpeed then
		return 0
	end
	return math.clamp(fallSpeed / 110, 0, 1) * 14
end

-- How far (flat) a character waiting for PLAY may stray from its spawn point and still be dropped.
SpawnDropRules.PENDING_LEASH_STUDS = 12

-- The first drop protects whoever takes it, so it is only for a fighter who has not joined in: idle, unhurt and
-- still at the spawn point. `state`, `health` and `maxHealth` are what Combat published, nil before it did.
function SpawnDropRules.mayStillDrop(
	state: unknown,
	health: unknown,
	maxHealth: unknown,
	strayedStuds: number
): boolean
	local hurt = type(health) == "number" and type(maxHealth) == "number" and health < maxHealth
	return (state == nil or state == "Idle")
		and not hurt
		and strayedStuds <= SpawnDropRules.PENDING_LEASH_STUDS
end

return SpawnDropRules
