--!strict
--[[
	The HUD's motion as pure functions of time, so Lune can check it and a widget only draws what it returns: the
	flames along the Awakening gauge, the envelope of a glow or a pop, the health color, the drift of a bar's stripes.
	Nothing here keeps state; the same time gives the same frame.
]]

local HudStyle = require("./HudStyle")

export type Flame = {
	-- Along the gauge, 0 (left) to 1 (right).
	x: number,
	-- How far it has risen, 0 (at the gauge) to 1 (its full rise).
	rise: number,
	-- Its size as a share of the gauge's height.
	size: number,
	-- 0 transparent to 1 solid.
	alpha: number,
	-- 0 at its hot start to 1 as it cools (draw it from the core color to the deep accent).
	heat: number,
}

local HudMotion = {}

local function fraction(value: number): number
	return value - math.floor(value)
end

-- A fixed pseudo-random number in [0, 1) for flame `index` and channel `salt`: the pool looks random but is the same
-- every run.
local function hash(index: number, salt: number): number
	return fraction(math.sin(index * 12.9898 + salt * 78.233) * 43758.5453)
end

-- The flames at time `t` (seconds), for a gauge lit up to `reach` (0 to 1: flames rise only from the lit part) at
-- `intensity` (0 none, 1 an Awakening at full blaze). Always `count` entries, so a widget keeps one frame per flame;
-- an unlit flame has alpha 0. Pass the table from the last call as `into` to have it filled in place: a widget that
-- draws flames every frame then makes no new tables.
function HudMotion.flames(
	t: number,
	count: number,
	reach: number,
	intensity: number,
	into: { Flame }?
): { Flame }
	local out: { Flame } = into or {}
	local live = math.clamp(if intensity == intensity then intensity else 0, 0, 1)
	local lit = math.clamp(if reach == reach then reach else 0, 0, 1)
	local life = HudStyle.LIFE.FLAME_LIFE
	for index = 1, count do
		-- Each flame has its own speed and start, so they never rise in step.
		local speed = 0.75 + 0.5 * hash(index, 1)
		local phase = fraction((if t == t then t else 0) / life * speed + hash(index, 2))
		-- A flame is reborn at a new place along the lit part each cycle.
		local cycle = math.floor((if t == t then t else 0) / life * speed + hash(index, 2))
		local x = hash(index + cycle * 31, 3) * lit
		-- Fewer flames burn at a low intensity: flame `index` burns only while the intensity reaches its share.
		local burns = lit > 0 and (index - 1) / count < live
		local fade = (1 - phase) * math.min(1, phase * 6)
		local flame = out[index]
		if flame == nil then
			flame = { x = 0, rise = 0, size = 0, alpha = 0, heat = 0 }
			out[index] = flame
		end
		flame.x = x
		flame.rise = phase
		flame.size = (0.55 + 0.45 * hash(index, 4)) * (1 - 0.6 * phase)
		flame.alpha = if burns then fade * (0.45 + 0.55 * live) else 0
		flame.heat = phase
	end
	for index = #out, count + 1, -1 do
		out[index] = nil
	end
	return out
end

-- The strength (0 to 1) of a glow or pop `elapsed` seconds after it started, lasting `duration`: a fast rise, then
-- an ease out. 0 before it starts, after it ends, and for any bad input.
function HudMotion.pulse(elapsed: number, duration: number): number
	if
		not (elapsed == elapsed and duration == duration and duration > 0)
		or elapsed < 0
		or elapsed >= duration
	then
		return 0
	end
	local u = elapsed / duration
	local attack = 0.15
	if u < attack then
		return u / attack
	end
	local decay = (u - attack) / (1 - attack)
	return (1 - decay) * (1 - decay)
end

local function channels(hex: string): (number, number, number)
	return tonumber(string.sub(hex, 2, 3), 16) :: number,
		tonumber(string.sub(hex, 4, 5), 16) :: number,
		tonumber(string.sub(hex, 6, 7), 16) :: number
end

-- The "#RRGGBB" color `t` (0 to 1) of the way from `a` to `b`.
function HudMotion.mix(a: string, b: string, t: number): string
	local u = math.clamp(if t == t then t else 0, 0, 1)
	local ar, ag, ab = channels(a)
	local br, bg, bb = channels(b)
	local function at(x: number, y: number): number
		return math.floor(x + (y - x) * u + 0.5)
	end
	return string.format("#%02X%02X%02X", at(ar, br), at(ag, bg), at(ab, bb))
end

-- The health fill's color for the share of health left: LOW at or under LOW_HEALTH, MID at MID_AT, HIGH when full,
-- blended between. A bad share is LOW (the bar shows nothing then anyway).
function HudMotion.healthColor(share: number): string
	local H = HudStyle.HEALTH
	if not (share == share) or share <= HudStyle.LOW_HEALTH then
		return H.LOW
	end
	if share >= 1 then
		return H.HIGH
	end
	if share < H.MID_AT then
		return HudMotion.mix(
			H.LOW,
			H.MID,
			(share - HudStyle.LOW_HEALTH) / (H.MID_AT - HudStyle.LOW_HEALTH)
		)
	end
	return HudMotion.mix(H.MID, H.HIGH, (share - H.MID_AT) / (1 - H.MID_AT))
end

-- How far (0 to 1 of one stripe) a bar's diagonal stripes have drifted at time `t`.
function HudMotion.stripe(t: number): number
	if not (t == t) then
		return 0
	end
	return fraction(t / HudStyle.LIFE.STRIPE_PERIOD)
end

return table.freeze(HudMotion)
