--!strict
--[[
	When the combat plates may step back, pure ("Quiet HUD in peace" in the settings). Nobody has struck this fighter or been
	struck by it for a while, it holds nothing down, runs nowhere and is not in a duel: then the valley has the screen. The
	first sign of anything brings them back within a few frames; it is only paint, so no press waits for it.
]]

export type Facts = {
	on: boolean, -- the setting
	peaceful: boolean, -- no blow given or taken lately (Shared/CombatLock)
	idle: boolean, -- doing nothing the server knows of
	engaged: boolean, -- a duel, an Awakening, a dive
	holding: boolean, -- a guard, a charge or a sprint is held
	speed: number, -- studs a second along the ground
	sinceActed: number, -- seconds since the last press
	hurt: boolean, -- not at full health: that number matters
}

local PeaceModel = {}

PeaceModel.AFTER = 3.5 -- seconds of calm first
PeaceModel.WALK = 22 -- faster than this is a run
PeaceModel.WAKE_SECONDS = 0.07
PeaceModel.SLEEP_SECONDS = 1.4
-- how much of each plate is left
PeaceModel.LEFT = table.freeze({
	HealthHeader = 0.3,
	AbilityStack = 0.2,
	AwakeningMeter = 0.15,
}) :: { [string]: number }

function PeaceModel.calm(facts: Facts): boolean
	return facts.on
		and facts.peaceful
		and facts.idle
		and not facts.engaged
		and not facts.holding
		and not facts.hurt
		and facts.speed <= PeaceModel.WALK
		and facts.sinceActed >= PeaceModel.AFTER
end

-- One frame: `quiet` is 0 with everything there, 1 stepped back.
function PeaceModel.step(quiet: number, calm: boolean, dt: number): number
	return if calm
		then math.min(1, quiet + dt / PeaceModel.SLEEP_SECONDS)
		else math.max(0, quiet - dt / PeaceModel.WAKE_SECONDS)
end

-- The share of its own opacity a plate has now.
function PeaceModel.opacity(id: string, quiet: number): number
	local left = PeaceModel.LEFT[id]
	return if left then 1 - (1 - left) * quiet * quiet * (3 - 2 * quiet) else 1
end

return table.freeze(PeaceModel)
