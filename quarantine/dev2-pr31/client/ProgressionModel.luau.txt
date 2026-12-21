--!strict
--[[
	Pure, frozen-config Level 250 progression, Cooldown Reduction (CDR), Banner milestones,
	and Level 50+ Evolved Skill variant model.
	Zero Roblox APIs, safe to require under Lune and unit-test directly.

	Base cooldowns stay tightened for snappy Desktop + Mobile combat pacing.
	CDR scales smoothly with level and is strictly capped at 45% reduction
	(cdrMultiplier >= 0.55) so effective cooldowns are always positive and bounded.
]]

export type BannerDef = {
	id: string,
	title: string,
	minLevel: number,
	accentHex: string,
	bgHex: string,
	rankTag: string,
}

export type SkillVariantDef = {
	id: string,
	slotAction: string,
	name: string,
	awakenedName: string,
	minLevel: number,
	evolved: boolean,
	sfxCast: string,
	sfxImpact: string?,
}

export type ProgressionState = {
	level: number,
	xp: number,
	equippedBannerId: string,
	equippedSkills: { [string]: string },
}

local MAX_LEVEL = 250
local MAX_CDR_REDUCTION = 0.45 -- 45% max reduction -> multiplier floor 0.55
local CDR_PER_LEVEL = 0.015 -- +1.5% CDR per level above 1 (caps at level 31)
local MIN_EFFECTIVE_COOLDOWN = 0.05
local AWAKENING_READY_THRESHOLD = 75
local EVOLVED_SKILL_LEVEL = 50

local BASE_COOLDOWNS = table.freeze({
	LightAttack = 0.28,
	Dash = 1.6,
	Ability1 = 3.5, -- Ignition Fist
	Ability2 = 4.2, -- Crimson Rush
	Ability3 = 5.5, -- Infernal Roar
	Awakening = 28.0, -- Inferno Awakening
})

local XP_AWARDS = table.freeze({
	LightAttack = 12,
	Dash = 4,
	Ability1 = 22,
	Ability2 = 26,
	Ability3 = 32,
})

local AWAKENING_GAIN = table.freeze({
	LightAttack = 6,
	Dash = 2,
	Ability1 = 12,
	Ability2 = 14,
	Ability3 = 18,
})

local BANNERS: { BannerDef } = {
	table.freeze({
		id = "ember_initiate",
		title = "Ember Initiate",
		minLevel = 1,
		accentHex = "#FF6A1A",
		bgHex = "#2A1510",
		rankTag = "I",
	}),
	table.freeze({
		id = "ash_strider",
		title = "Ash Strider",
		minLevel = 15,
		accentHex = "#94A3B8",
		bgHex = "#1E293B",
		rankTag = "II",
	}),
	table.freeze({
		id = "cinder_brawler",
		title = "Cinder Brawler",
		minLevel = 35,
		accentHex = "#FB923C",
		bgHex = "#3B180A",
		rankTag = "III",
	}),
	table.freeze({
		id = "inferno_vanguard",
		title = "Inferno Vanguard",
		minLevel = 50,
		accentHex = "#D7263D",
		bgHex = "#2C0B14",
		rankTag = "IV",
	}),
	table.freeze({
		id = "blazing_champion",
		title = "Blazing Champion",
		minLevel = 100,
		accentHex = "#FFB627",
		bgHex = "#3A2108",
		rankTag = "V",
	}),
	table.freeze({
		id = "phoenix_ascendant",
		title = "Phoenix Ascendant",
		minLevel = 175,
		accentHex = "#F43F5E",
		bgHex = "#350A28",
		rankTag = "VI",
	}),
	table.freeze({
		id = "solar_sovereign",
		title = "Solar Sovereign",
		minLevel = 250,
		accentHex = "#FFF4D6",
		bgHex = "#5A1F0B",
		rankTag = "MAX",
	}),
}
table.freeze(BANNERS)

local SKILL_VARIANTS: { SkillVariantDef } = {
	table.freeze({
		id = "ignition_fist",
		slotAction = "Ability1",
		name = "Ignition Fist",
		awakenedName = "Solar Fist",
		minLevel = 1,
		evolved = false,
		sfxCast = "FireCast",
		sfxImpact = "FireImpact",
	}),
	table.freeze({
		id = "solar_lance",
		slotAction = "Ability1",
		name = "Solar Lance",
		awakenedName = "Corona Lance",
		minLevel = EVOLVED_SKILL_LEVEL,
		evolved = true,
		sfxCast = "EvolvedFireCast",
		sfxImpact = "EvolvedFireImpact",
	}),
	table.freeze({
		id = "crimson_rush",
		slotAction = "Ability2",
		name = "Crimson Rush",
		awakenedName = "Blaze Surge",
		minLevel = 1,
		evolved = false,
		sfxCast = "FireCast",
		sfxImpact = nil,
	}),
	table.freeze({
		id = "cataclysm_stride",
		slotAction = "Ability2",
		name = "Cataclysm Stride",
		awakenedName = "Meteor Stride",
		minLevel = EVOLVED_SKILL_LEVEL,
		evolved = true,
		sfxCast = "EvolvedRushCast",
		sfxImpact = nil,
	}),
	table.freeze({
		id = "infernal_roar",
		slotAction = "Ability3",
		name = "Infernal Roar",
		awakenedName = "Dragon Roar",
		minLevel = 1,
		evolved = false,
		sfxCast = "FireCast",
		sfxImpact = "FireImpact",
	}),
	table.freeze({
		id = "supernova_roar",
		slotAction = "Ability3",
		name = "Supernova Roar",
		awakenedName = "Eclipse Roar",
		minLevel = EVOLVED_SKILL_LEVEL,
		evolved = true,
		sfxCast = "EvolvedRoarCast",
		sfxImpact = "EvolvedRoarImpact",
	}),
}
table.freeze(SKILL_VARIANTS)

local DEFAULT_SKILLS: { [string]: string } = table.freeze({
	Ability1 = "ignition_fist",
	Ability2 = "crimson_rush",
	Ability3 = "infernal_roar",
})

local BANNER_BY_ID: { [string]: BannerDef } = {}
for _, b in BANNERS do
	BANNER_BY_ID[b.id] = b
end
table.freeze(BANNER_BY_ID)

local SKILL_BY_ID: { [string]: SkillVariantDef } = {}
for _, s in SKILL_VARIANTS do
	SKILL_BY_ID[s.id] = s
end
table.freeze(SKILL_BY_ID)

local ProgressionModel = {}

ProgressionModel.MAX_LEVEL = MAX_LEVEL
ProgressionModel.MAX_CDR_REDUCTION = MAX_CDR_REDUCTION
ProgressionModel.CDR_PER_LEVEL = CDR_PER_LEVEL
ProgressionModel.MIN_EFFECTIVE_COOLDOWN = MIN_EFFECTIVE_COOLDOWN
ProgressionModel.AWAKENING_READY_THRESHOLD = AWAKENING_READY_THRESHOLD
ProgressionModel.EVOLVED_SKILL_LEVEL = EVOLVED_SKILL_LEVEL
ProgressionModel.BASE_COOLDOWNS = BASE_COOLDOWNS
ProgressionModel.XP_AWARDS = XP_AWARDS
ProgressionModel.AWAKENING_GAIN = AWAKENING_GAIN
ProgressionModel.BANNERS = BANNERS
ProgressionModel.SKILL_VARIANTS = SKILL_VARIANTS

local function isFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

function ProgressionModel.clampLevel(level: unknown): number
	if not isFinite(level) then
		return 1
	end
	return math.clamp(math.floor(level :: number), 1, MAX_LEVEL)
end

-- XP required to advance from `level` to `level + 1`.
function ProgressionModel.xpForNextLevel(level: unknown): number
	local lvl = ProgressionModel.clampLevel(level)
	if lvl >= MAX_LEVEL then
		return 0
	end
	return math.floor(100 * (lvl ^ 1.25))
end

function ProgressionModel.new(level: unknown?, xp: unknown?): ProgressionState
	local lvl = ProgressionModel.clampLevel(level)
	local cleanXp = if isFinite(xp) and (xp :: number) > 0 then math.floor(xp :: number) else 0
	local req = ProgressionModel.xpForNextLevel(lvl)
	if lvl >= MAX_LEVEL then
		cleanXp = 0
	elseif cleanXp >= req then
		cleanXp = math.max(0, req - 1)
	end
	return {
		level = lvl,
		xp = cleanXp,
		equippedBannerId = "ember_initiate",
		equippedSkills = {
			Ability1 = DEFAULT_SKILLS.Ability1,
			Ability2 = DEFAULT_SKILLS.Ability2,
			Ability3 = DEFAULT_SKILLS.Ability3,
		},
	}
end

-- Returns CDR fraction in [0, MAX_CDR_REDUCTION] (e.g. 0.15 means 15% shorter cooldowns).
function ProgressionModel.cdrReductionForLevel(level: unknown): number
	local lvl = ProgressionModel.clampLevel(level)
	return math.clamp((lvl - 1) * CDR_PER_LEVEL, 0, MAX_CDR_REDUCTION)
end

-- Returns multiplier in [1 - MAX_CDR_REDUCTION, 1.0]. Never <= 0.
function ProgressionModel.cdrMultiplier(state: ProgressionState): number
	return 1 - ProgressionModel.cdrReductionForLevel(state.level)
end

-- Effective cooldown = max(MIN_EFFECTIVE_COOLDOWN, baseCooldown * cdrMultiplier).
function ProgressionModel.effectiveCooldown(baseCooldown: unknown, state: ProgressionState): number
	if not isFinite(baseCooldown) or (baseCooldown :: number) <= 0 then
		return MIN_EFFECTIVE_COOLDOWN
	end
	local scaled = (baseCooldown :: number) * ProgressionModel.cdrMultiplier(state)
	return math.max(MIN_EFFECTIVE_COOLDOWN, scaled)
end

-- Grants non-negative finite XP, handling multi-level-ups and capping cleanly at MAX_LEVEL.
function ProgressionModel.addXp(state: ProgressionState, amount: unknown): number
	if not isFinite(amount) or (amount :: number) <= 0 then
		return 0
	end
	if state.level >= MAX_LEVEL then
		state.xp = 0
		return 0
	end
	local gainedLevels = 0
	local remaining = state.xp + math.floor(amount :: number)
	while state.level < MAX_LEVEL do
		local req = ProgressionModel.xpForNextLevel(state.level)
		if remaining >= req then
			remaining -= req
			state.level += 1
			gainedLevels += 1
		else
			break
		end
	end
	state.xp = if state.level >= MAX_LEVEL then 0 else remaining
	return gainedLevels
end

-- Returns true only when AwakeningMeter is a finite number >= AWAKENING_READY_THRESHOLD.
function ProgressionModel.isAwakeningReady(meterValue: unknown): boolean
	if not isFinite(meterValue) then
		return false
	end
	return (meterValue :: number) >= AWAKENING_READY_THRESHOLD
end

function ProgressionModel.getBannerById(id: unknown): BannerDef
	if type(id) == "string" then
		local found = BANNER_BY_ID[id]
		if found then
			return found
		end
	end
	return BANNERS[1]
end

function ProgressionModel.getHighestUnlockedBanner(level: unknown): BannerDef
	local lvl = ProgressionModel.clampLevel(level)
	local best = BANNERS[1]
	for _, b in BANNERS do
		if lvl >= b.minLevel then
			best = b
		end
	end
	return best
end

function ProgressionModel.getUnlockedBanners(level: unknown): { BannerDef }
	local lvl = ProgressionModel.clampLevel(level)
	local out: { BannerDef } = {}
	for _, b in BANNERS do
		if lvl >= b.minLevel then
			table.insert(out, b)
		end
	end
	return out
end

function ProgressionModel.equipBanner(state: ProgressionState, bannerId: string): boolean
	local b = BANNER_BY_ID[bannerId]
	if not b or state.level < b.minLevel then
		return false
	end
	state.equippedBannerId = b.id
	return true
end

function ProgressionModel.getSkillVariantById(id: unknown): SkillVariantDef?
	if type(id) == "string" then
		return SKILL_BY_ID[id]
	end
	return nil
end

function ProgressionModel.getSkillVariantsForSlot(slotAction: string): { SkillVariantDef }
	local out: { SkillVariantDef } = {}
	for _, s in SKILL_VARIANTS do
		if s.slotAction == slotAction then
			table.insert(out, s)
		end
	end
	return out
end

function ProgressionModel.isSkillVariantUnlocked(variantId: string, level: unknown): boolean
	local s = SKILL_BY_ID[variantId]
	if not s then
		return false
	end
	return ProgressionModel.clampLevel(level) >= s.minLevel
end

function ProgressionModel.getEquippedSkillVariant(
	state: ProgressionState,
	slotAction: string
): SkillVariantDef
	local equippedId = state.equippedSkills[slotAction] or DEFAULT_SKILLS[slotAction]
	local found = equippedId and SKILL_BY_ID[equippedId]
	if found and state.level >= found.minLevel then
		return found
	end
	local fallbackId = DEFAULT_SKILLS[slotAction]
	return SKILL_BY_ID[fallbackId]
end

function ProgressionModel.equipSkillVariant(
	state: ProgressionState,
	slotAction: string,
	variantId: string
): boolean
	local s = SKILL_BY_ID[variantId]
	if not s or s.slotAction ~= slotAction or state.level < s.minLevel then
		return false
	end
	state.equippedSkills[slotAction] = s.id
	return true
end

-- Compact non-overlapping HUD label for Desktop & Mobile.
function ProgressionModel.formatHudBadge(state: ProgressionState): string
	local cdrPct = math.floor(ProgressionModel.cdrReductionForLevel(state.level) * 100 + 0.5)
	return string.format("LV%d • CDR %d%%", state.level, cdrPct)
end

return table.freeze(ProgressionModel)
