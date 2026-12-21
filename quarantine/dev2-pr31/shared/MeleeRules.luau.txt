--!strict
--[[
	Pure melee rules: combo progression, damage, and the hit test the SERVER runs (PROVISIONAL numbers).
	The client only asks "I swung" (ActionRequest LightAttack); the server picks the combo stage from its
	own clock, waits for the swing to reach its impact frame, then tests every target here against the
	attacker's server-side position and facing. Responsive but not exploitable: reach is the animation's
	reach plus a small latency allowance, the arc is wide but finite, and it never trusts a client hit.
]]

export type Stage = {
	damage: number,
	range: number, -- studs from the attacker's root to the target's edge
	impactDelay: number, -- seconds from swing start to the fist landing (matches the clip's impact frame)
	activeSeconds: number, -- Fighter "Attacking" time
	recoverySeconds: number,
	stunSeconds: number, -- flinch on the target
	knockback: number, -- studs/s horizontal push on the target
	maxTargets: number,
}

export type Candidate = { id: any, x: number, y: number, z: number }

export type Hit = { id: any, distance: number, dirX: number, dirZ: number }

local MeleeRules = {}

-- Combo timing shared with the HUD so both sides advance the combo with the same clock
MeleeRules.COMBO_RESET_SECONDS = 0.95
MeleeRules.STAGE_COUNT = 4
-- Latency / animation slack added to every reach, and the half-angle of the hit cone
MeleeRules.REACH_SLACK = 1.8
MeleeRules.ARC_HALF_DEGREES = 80
MeleeRules.VERTICAL_TOLERANCE = 6
MeleeRules.TARGET_RADIUS = 1.2
-- Requests closer together than this are dropped (the HUD's own light-attack cooldown is 0.28 s)
MeleeRules.MIN_SWING_INTERVAL = 0.2

local STAGES: { Stage } = {
	{
		damage = 5,
		range = 5.5,
		impactDelay = 0.13,
		activeSeconds = 0.2,
		recoverySeconds = 0.1,
		stunSeconds = 0.18,
		knockback = 10,
		maxTargets = 1,
	},
	{
		damage = 6,
		range = 5.8,
		impactDelay = 0.155,
		activeSeconds = 0.22,
		recoverySeconds = 0.1,
		stunSeconds = 0.2,
		knockback = 12,
		maxTargets = 1,
	},
	{
		damage = 8,
		range = 6.2,
		impactDelay = 0.175,
		activeSeconds = 0.24,
		recoverySeconds = 0.1,
		stunSeconds = 0.25,
		knockback = 16,
		maxTargets = 1,
	},
	{
		damage = 14,
		range = 7,
		impactDelay = 0.2,
		activeSeconds = 0.3,
		recoverySeconds = 0.14,
		stunSeconds = 0.45,
		knockback = 38,
		maxTargets = 3,
	},
}
for _, stage in STAGES do
	table.freeze(stage)
end
MeleeRules.STAGES = table.freeze(STAGES)

function MeleeRules.stage(index: number): Stage
	return STAGES[math.clamp(math.floor(index), 1, #STAGES)]
end

-- Next combo stage: 1 after a pause (or a bad clock), else the following stage; the finisher resets to 1
function MeleeRules.nextStage(lastStage: number?, secondsSinceLast: number?): number
	if
		lastStage == nil
		or secondsSinceLast == nil
		or secondsSinceLast ~= secondsSinceLast
		or secondsSinceLast < 0
		or secondsSinceLast > MeleeRules.COMBO_RESET_SECONDS
	then
		return 1
	end
	return (math.clamp(math.floor(lastStage), 1, #STAGES) % #STAGES) + 1
end

-- Generic cone test shared by the combo and the abilities. `reach` is the full distance to the target's
-- centre; `look` is the attacker's horizontal facing (x, z need not be normalised). Nearest first.
function MeleeRules.pickCone(
	origin: { x: number, y: number, z: number },
	lookX: number,
	lookZ: number,
	reach: number,
	halfArcDegrees: number,
	maxTargets: number,
	candidates: { Candidate }
): { Hit }
	local arcCos = math.cos(math.rad(math.clamp(halfArcDegrees, 1, 180)))
	local lookLen = math.sqrt(lookX * lookX + lookZ * lookZ)
	if lookLen < 1e-6 or lookLen ~= lookLen then
		return {}
	end
	local lx, lz = lookX / lookLen, lookZ / lookLen
	local hits: { Hit } = {}
	for _, c in candidates do
		local dx, dy, dz = c.x - origin.x, c.y - origin.y, c.z - origin.z
		local flat = math.sqrt(dx * dx + dz * dz)
		if flat == flat and flat <= reach and math.abs(dy) <= MeleeRules.VERTICAL_TOLERANCE then
			local dirX, dirZ = lx, lz
			local inFront = true
			if flat > 1e-3 then
				dirX, dirZ = dx / flat, dz / flat
				-- standing inside the attacker counts from any side; otherwise the target must be in the cone
				inFront = flat < 1.5 or (dirX * lx + dirZ * lz) >= arcCos
			end
			if inFront then
				table.insert(hits, { id = c.id, distance = flat, dirX = dirX, dirZ = dirZ })
			end
		end
	end
	table.sort(hits, function(a, b)
		return a.distance < b.distance
	end)
	while #hits > maxTargets do
		table.remove(hits)
	end
	return hits
end

function MeleeRules.pickTargets(
	origin: { x: number, y: number, z: number },
	lookX: number,
	lookZ: number,
	stageIndex: number,
	candidates: { Candidate }
): { Hit }
	local stage = MeleeRules.stage(stageIndex)
	local reach = stage.range + MeleeRules.REACH_SLACK + MeleeRules.TARGET_RADIUS
	return MeleeRules.pickCone(
		origin,
		lookX,
		lookZ,
		reach,
		MeleeRules.ARC_HALF_DEGREES,
		stage.maxTargets,
		candidates
	)
end

return MeleeRules
