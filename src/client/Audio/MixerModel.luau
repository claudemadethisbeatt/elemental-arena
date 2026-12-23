--!strict
--[[
	The mix, pure: how loud each bus is for a set of sliders, how far the beds (ambience and music) step back during a
	heavy exchange, and how dull they get. The Roblox half is Audio/Mixer.

	Ducking has a fast attack and a slow release, so a single jab does nothing, an exchange of blows makes room for itself
	in Timings.duckAttackMs, and the world comes back over Timings.duckReleaseMs. "Heat" is what an exchange builds: each
	blow landed or taken adds to it and it fades over Timings.comboWindowMs.
]]

export type Sliders = { master: number, sfx: number, ui: number, ambience: number, music: number } -- 0..100

local MixerModel = {}

MixerModel.HEAT_PER_BLOW = 0.3
MixerModel.HEAT_HEAVY = 0.3 -- more for a heavy or a guard broken
MixerModel.BED_DUCK = 0.55 -- of a bed's volume, at full duck
MixerModel.MUFFLE_HZ = { open = 20000, shut = 1400 } -- the low-pass on the beds
MixerModel.AWAKENED = 0.85 -- how much an Awakening or a domain ducks by itself
MixerModel.LOW_HEALTH = 0.3 -- of a fighter's health: from here down the mix gathers round them

-- A slider is a feeling, not a gain: squared, so its middle sounds like half.
function MixerModel.gain(slider: number): number
	local x = math.clamp(if slider == slider then slider else 0, 0, 100) / 100
	return x * x
end

function MixerModel.buses(sliders: Sliders): { [string]: number }
	return {
		Master = MixerModel.gain(sliders.master),
		SFX = MixerModel.gain(sliders.sfx),
		UI = MixerModel.gain(sliders.ui),
		WorldAmbient = MixerModel.gain(sliders.ambience),
		Music = MixerModel.gain(sliders.music),
	}
end

-- Is this little enough health to be a warning? Nobody left standing at nothing is one.
function MixerModel.isLow(health: number, most: number): boolean
	return most > 0 and health > 0 and health / most <= MixerModel.LOW_HEALTH
end

-- A blow landed or taken: how hot the exchange is afterwards.
function MixerModel.heat(heat: number, heavy: boolean): number
	return math.min(
		1,
		heat + MixerModel.HEAT_PER_BLOW + (if heavy then MixerModel.HEAT_HEAVY else 0)
	)
end

function MixerModel.cool(heat: number, dt: number, windowMs: number): number
	return math.max(0, heat - dt * 1000 / windowMs)
end

-- How much the beds should give way: nothing for a stray blow, all of it in a real exchange.
function MixerModel.wanted(heat: number, awakened: boolean): number
	local fight = math.clamp((heat - 0.35) / 0.5, 0, 1)
	return if awakened then math.max(fight, MixerModel.AWAKENED) else fight
end

-- One frame of ducking toward `wanted`.
function MixerModel.duck(
	duck: number,
	wanted: number,
	dt: number,
	attackMs: number,
	releaseMs: number
): number
	local seconds = (if wanted > duck then attackMs else releaseMs) / 1000
	local step = dt / math.max(seconds, 1e-3)
	return if wanted > duck then math.min(wanted, duck + step) else math.max(wanted, duck - step)
end

function MixerModel.bedVolume(duck: number): number
	return 1 - MixerModel.BED_DUCK * math.clamp(duck, 0, 1)
end

-- The low-pass cutoff, moved by octaves, which is how it is heard.
function MixerModel.cutoff(duck: number): number
	local open, shut = MixerModel.MUFFLE_HZ.open, MixerModel.MUFFLE_HZ.shut
	return open * (shut / open) ^ math.clamp(duck, 0, 1)
end

return table.freeze(MixerModel)
