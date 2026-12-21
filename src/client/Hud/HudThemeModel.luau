--!strict
--[[
	Pure display math for the HUD's "obsidian / ember / crimson Domain" theme. No Roblox APIs, so Lune tests it.
	Nothing here changes gameplay or cooldown math: it only turns numbers the HUD already has into what the
	theme draws (server tier badge, the Awakened glow and timer, the combo pips, damage-number sizes).
]]

export type TierBadge = { label: string, hex: string, glowHex: string }

export type AwakenedView = {
	fraction: number, -- 1 -> 0 over the Awakening, drives the timer bar
	label: string, -- "18.4s" or "ACTIVE" when the remaining time is unknown
	urgent: boolean, -- the last seconds: the glow pulses faster
	glow: number, -- 0..1 pulse for strokes and fills
}

export type ComboView = {
	lit: number, -- how many of the four pips are lit (0 = none)
	alpha: number, -- 1 fully visible .. 0 hidden; fades out as the combo window closes
	finisher: boolean, -- the fourth hit just landed
}

export type DamageStyle = {
	size: number, -- text height in pixels
	colorHex: string, -- gradient top
	edgeHex: string, -- gradient bottom
	strokeHex: string,
	pop: number, -- peak scale of the scale-in pop
	rise: number, -- studs the number floats up
	seconds: number,
}

export type Emblem = {
	name: string,
	coreHex: string,
	glowHex: string,
	intensity: number, -- 0.25 (Lv 1) .. 1 (the level cap): how hard the crest glows
}

local TIER_BADGES: { [string]: TierBadge } = {
	NOVICE = { label = "NOVICE", hex = "#9AA7B8", glowHex = "#525E70" },
	SKY = { label = "SKY", hex = "#FFB627", glowHex = "#FF6A1A" },
	DOMAIN = { label = "DOMAIN", hex = "#FF4455", glowHex = "#D7263D" },
}
for _, badge in TIER_BADGES do
	table.freeze(badge)
end
table.freeze(TIER_BADGES)

local HudThemeModel = {}

local EMBLEM_AMBER = table.freeze({ name = "AMBER", coreHex = "#FFB627", glowHex = "#C97A10" })
local EMBLEM_BLAZE = table.freeze({ name = "BLAZE", coreHex = "#FF6A1A", glowHex = "#FF3D00" })
local EMBLEM_MOLTEN = table.freeze({ name = "MOLTEN", coreHex = "#FFD93D", glowHex = "#D7263D" })

HudThemeModel.URGENT_SECONDS = 5
-- Shared/PlayerLevel.MAX (tests/HudTheme.spec keeps them equal); this pure client module cannot require it.
HudThemeModel.LEVEL_CAP = 500
local MOLTEN_LEVEL = 250

local function isFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

-- Badge for a server tier name ("Novice", "SKY", " domain "...). nil for anything unknown or empty, so a
-- missing or junk attribute simply shows no badge.
function HudThemeModel.tierBadge(name: unknown): TierBadge?
	if type(name) ~= "string" then
		return nil
	end
	local key = string.upper((string.gsub(name, "%s+", "")))
	return TIER_BADGES[key]
end

-- remaining: seconds left of the Awakening (nil when unknown); total: its full length; clock: any
-- monotonic seconds value for the pulse.
function HudThemeModel.awakenedView(remaining: number?, total: number, clock: number): AwakenedView
	local span = if isFinite(total) and total > 0 then total else 1
	local now = if isFinite(clock) then clock else 0
	local left = if remaining ~= nil and isFinite(remaining) then math.max(0, remaining) else nil
	local urgent = left ~= nil and left <= HudThemeModel.URGENT_SECONDS
	local rate = if urgent then 9 else 3.2
	return {
		fraction = if left == nil then 1 else math.clamp(left / span, 0, 1),
		label = if left == nil then "ACTIVE" else string.format("%.1fs", left),
		urgent = urgent,
		glow = 0.5 + 0.5 * math.sin(now * rate),
	}
end

-- nextStage: the HUD's meleeComboStep (the stage the NEXT swing will be, 1-4); sinceLast: seconds since the
-- last swing; window: the combo reset time. The pips show the stages already thrown and fade with the window.
function HudThemeModel.comboView(nextStage: number, sinceLast: number, window: number): ComboView
	if not (isFinite(nextStage) and isFinite(sinceLast) and isFinite(window)) or window <= 0 then
		return { lit = 0, alpha = 0, finisher = false }
	end
	if sinceLast < 0 or sinceLast >= window then
		return { lit = 0, alpha = 0, finisher = false }
	end
	local step = math.clamp(math.floor(nextStage), 1, 4)
	local thrown = if step == 1 then 4 else step - 1 -- after the finisher the step wraps to 1
	local fadeStart = window * 0.55
	local alpha = if sinceLast <= fadeStart
		then 1
		else 1 - (sinceLast - fadeStart) / (window - fadeStart)
	return { lit = thrown, alpha = math.clamp(alpha, 0, 1), finisher = step == 1 }
end

-- Crest colours by level: Lv 1-99 amber, 100-249 blazing orange, 250+ molten crimson and gold. The glow
-- strength rises with the level so a high-level crest reads brighter at a glance.
function HudThemeModel.emblem(level: unknown): Emblem
	local lv = if isFinite(level)
		then math.clamp(math.floor(level :: number), 1, HudThemeModel.LEVEL_CAP)
		else 1
	local tier = if lv >= MOLTEN_LEVEL
		then EMBLEM_MOLTEN
		elseif lv >= 100 then EMBLEM_BLAZE
		else EMBLEM_AMBER
	return {
		name = tier.name,
		coreHex = tier.coreHex,
		glowHex = tier.glowHex,
		intensity = 0.25 + 0.75 * (lv - 1) / (HudThemeModel.LEVEL_CAP - 1),
	}
end

-- Scale of a pop that starts at 1 + peak and settles to 1 as `remaining` runs from `duration` to 0.
function HudThemeModel.pop(remaining: number, duration: number, peak: number): number
	if not (isFinite(remaining) and isFinite(duration) and isFinite(peak)) or duration <= 0 then
		return 1
	end
	local t = math.clamp(remaining / duration, 0, 1)
	return 1 + peak * t * t
end

-- Size and colour of a floating damage number: bigger for heavier hits, gold on the finisher, crimson on a kill.
function HudThemeModel.damageStyle(damage: number, stage: number, killed: boolean): DamageStyle
	local amount = if isFinite(damage) then math.max(0, damage) else 0
	local finisher = isFinite(stage) and stage >= 4
	local size = math.clamp(18 + amount * 1.5, 18, 42)
	if finisher then
		size = math.min(size * 1.15, 46)
	end
	if killed then
		return {
			size = math.min(size * 1.2, 48),
			colorHex = "#FF8A8A",
			edgeHex = "#D7263D",
			strokeHex = "#2A0408",
			pop = 0.9,
			rise = 4.5,
			seconds = 0.9,
		}
	elseif finisher then
		return {
			size = size,
			colorHex = "#FFF3A0",
			edgeHex = "#FF8A1F",
			strokeHex = "#2A1204",
			pop = 0.7,
			rise = 4,
			seconds = 0.8,
		}
	end
	return {
		size = size,
		colorHex = "#FFFFFF",
		edgeHex = "#FFD9A0",
		strokeHex = "#1A0D0A",
		pop = 0.4,
		rise = 3,
		seconds = 0.65,
	}
end

return HudThemeModel
