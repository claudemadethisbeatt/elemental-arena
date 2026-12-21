--!strict
--[[
	Pure shockwave reaction chooser: how a target reacts to an ult shockwave, by level.
	Presentation hint only. The server decides whether anyone is actually moved or hurt, and could use
	`pushStuds` as the knockback to apply; it must not trust a client-reported reaction.

	Low-level targets are shoved back hard and slide/stagger. Mid-level targets plant their feet wide and
	brace. High-level targets resist and walk forward straight through the wave.
]]

local UltRules = require("./UltRules")

export type Kind = "Slide" | "Brace" | "Resist" | "WalkThrough"

export type Reaction = {
	kind: Kind,
	pushStuds: number, -- knockback distance if the server applies one
	slideSeconds: number, -- how long the slide/stagger lasts
	forwardSpeed: number, -- 0..1, how much of normal walk speed survives pushing forward
}

local ShockReaction = {}

-- Wave force 0..~1.1: Heavy hits harder than Light, and stronger casters hit harder.
function ShockReaction.force(weight: UltRules.Weight, casterLevel: unknown): number
	local t = (UltRules.clampLevel(casterLevel) - 1) / (UltRules.MAX_LEVEL - 1)
	local base = if weight == "Heavy" then 0.9 else 0.4
	return base * (0.6 + 0.4 * t)
end

-- Target resilience 0..1.2 from its own level
function ShockReaction.resilience(targetLevel: unknown): number
	return UltRules.clampLevel(targetLevel) / UltRules.MAX_LEVEL * 1.2
end

function ShockReaction.choose(
	targetLevel: unknown,
	casterLevel: unknown,
	weight: UltRules.Weight
): Reaction
	local margin = ShockReaction.resilience(targetLevel) - ShockReaction.force(weight, casterLevel)
	if margin < -0.15 then
		local deficit = math.min(1, -margin)
		return {
			kind = "Slide",
			pushStuds = 10 + 26 * deficit,
			slideSeconds = 0.7 + 0.8 * deficit,
			forwardSpeed = 0,
		}
	elseif margin < 0.1 then
		return { kind = "Brace", pushStuds = 3, slideSeconds = 0.4, forwardSpeed = 0 }
	elseif margin < 0.35 then
		return { kind = "Resist", pushStuds = 0, slideSeconds = 0, forwardSpeed = 0.25 + margin }
	end
	return {
		kind = "WalkThrough",
		pushStuds = 0,
		slideSeconds = 0,
		forwardSpeed = math.min(0.95, 0.5 + margin),
	}
end

return ShockReaction
