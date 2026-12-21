--!strict
--[[
	Inferno Brawler's three close-range abilities as the SERVER resolves them (PROVISIONAL numbers).
	The presentation lives in client/Vfx/InfernoMoves; these rules only say who gets hit and how hard:
	  1 Ignition Fist   explosive close-range punch, no projectile: contact eruption on whoever is in front
	  2 Crimson Rush    flame-propelled shoulder rush: the shoulder impact lands at the end of the lunge
	  3 Infernal Roar   mid-range flame torrent: light damage, and anyone it reaches is pushed back into a
	                    Brace/Slide foot-plant by level (ShockReaction, light force)
	Level 250+ (or the awakened) get the "showcase" scale: a longer, wider, harder version. The names and
	the 4-slot layout are Phase 2.6's and must not change.
]]

export type Spec = {
	slot: number,
	name: string,
	damage: number,
	reach: number, -- studs from the attacker's root to the target's edge
	halfArcDegrees: number,
	impactDelay: number, -- seconds from the cast to the contact frame
	activeSeconds: number,
	recoverySeconds: number,
	stunSeconds: number,
	knockback: number, -- studs/s horizontal
	maxTargets: number,
	cooldownSeconds: number, -- server floor, below the HUD's cooldown so latency never drops a cast
	shocks: boolean, -- true: victims are pushed into a Brace/Slide stance
}

local AbilityRules = {}

AbilityRules.MAX_SLOT = 3
AbilityRules.SHOWCASE_LEVEL = 250

local SPECS: { Spec } = {
	{
		slot = 1,
		name = "Ignition Fist",
		damage = 16,
		reach = 6.5,
		halfArcDegrees = 60,
		impactDelay = 0.3,
		activeSeconds = 0.5,
		recoverySeconds = 0.35,
		stunSeconds = 0.45,
		knockback = 34,
		maxTargets = 2,
		cooldownSeconds = 2.4,
		shocks = false,
	},
	{
		slot = 2,
		name = "Crimson Rush",
		damage = 14,
		reach = 7,
		halfArcDegrees = 55,
		impactDelay = 0.34,
		activeSeconds = 0.5,
		recoverySeconds = 0.3,
		stunSeconds = 0.5,
		knockback = 42,
		maxTargets = 2,
		cooldownSeconds = 2.9,
		shocks = false,
	},
	{
		slot = 3,
		name = "Infernal Roar",
		damage = 9,
		reach = 24,
		halfArcDegrees = 32,
		impactDelay = 0.5,
		activeSeconds = 0.9,
		recoverySeconds = 0.3,
		stunSeconds = 0,
		knockback = 0,
		maxTargets = 4,
		cooldownSeconds = 3.8,
		shocks = true,
	},
}
for _, spec in SPECS do
	table.freeze(spec)
end
AbilityRules.SPECS = table.freeze(SPECS)

function AbilityRules.spec(slot: unknown): Spec?
	if type(slot) ~= "number" or slot ~= slot or slot ~= math.floor(slot) then
		return nil
	end
	return SPECS[slot]
end

-- Showcase scale: Lv250+ or an awakened fighter. 1 normally, 1.3 reach / 1.25 damage when showcased.
function AbilityRules.isShowcase(level: unknown, awakened: boolean): boolean
	return awakened
		or (type(level) == "number" and level == level and level >= AbilityRules.SHOWCASE_LEVEL)
end

-- Damage grows gently with level (up to +80% at the cap), +25% in showcase mode
function AbilityRules.damage(spec: Spec, level: unknown, showcase: boolean): number
	local l = if type(level) == "number" and level == level then math.clamp(level, 1, 250) else 1
	return spec.damage * (1 + 0.8 * (l - 1) / 249) * (if showcase then 1.25 else 1)
end

function AbilityRules.reach(spec: Spec, showcase: boolean): number
	return spec.reach * (if showcase then 1.3 else 1)
end

return AbilityRules
