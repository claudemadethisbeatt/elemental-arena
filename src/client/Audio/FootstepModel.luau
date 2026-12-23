--!strict
--[[
	What a footstep sounds like, pure: which surface a material is, how the one neutral step is shaped for it, and when
	the next step falls. There is one reported step recording; each surface bends its pitch and loudness and adds a second
	quiet layer where the ground has a voice of its own (water, sand), until surfaces have recordings of their own.

	Steps are counted by distance, not by time, so they stay under the feet at any pace: a sprint has a longer stride and
	a heavier foot.
]]

export type Surface = "Stone" | "Wood" | "Metal" | "Water" | "Mud" | "Sand" | "Grass" | "Snow"

export type Voice = { pitch: number, volume: number, layer: string?, layerVolume: number? }

local FootstepModel = {}

local SURFACES: { [string]: Surface } = {
	Wood = "Wood",
	WoodPlanks = "Wood",
	Metal = "Metal",
	DiamondPlate = "Metal",
	CorrodedMetal = "Metal",
	Foil = "Metal",
	Water = "Water",
	Mud = "Mud",
	Ground = "Mud",
	CrackedLava = "Stone",
	Sand = "Sand",
	Sandstone = "Stone",
	Salt = "Sand",
	Grass = "Grass",
	LeafyGrass = "Grass",
	Fabric = "Grass",
	Carpet = "Grass",
	Snow = "Snow",
	Ice = "Stone",
	Glacier = "Stone",
}

local VOICES: { [Surface]: Voice } = {
	Stone = { pitch = 1, volume = 1 },
	Wood = { pitch = 0.8, volume = 1.1, layer = "WorldKnock", layerVolume = 0.16 },
	Metal = { pitch = 1.24, volume = 1, layer = "WorldCrack", layerVolume = 0.1 },
	Water = { pitch = 0.62, volume = 0.7, layer = "WorldSplash", layerVolume = 0.55 },
	Mud = { pitch = 0.7, volume = 0.85 },
	Sand = { pitch = 1.36, volume = 0.5 },
	Grass = { pitch = 1.16, volume = 0.52 },
	Snow = { pitch = 1.48, volume = 0.6 },
}
FootstepModel.VOICES = table.freeze(VOICES)

-- The surface of an Enum.Material's name; stone for anything hard or unknown.
function FootstepModel.surface(material: string, inWater: boolean): Surface
	return if inWater then "Water" else SURFACES[material] or "Stone"
end

FootstepModel.LEAST_SPEED = 3 -- slower than this makes no sound: turning on the spot, being nudged

-- Studs between two footfalls at a speed.
function FootstepModel.stride(speed: number): number
	return math.clamp(3.4 + speed * 0.16, 4, 9)
end

-- How a step is played. `variety` is -1..1. `awakened` and `own` change the weight, not the character.
function FootstepModel.voice(
	surface: Surface,
	speed: number,
	variety: number,
	own: boolean
): { pitch: number, volume: number, layer: string?, layerVolume: number }
	local base = VOICES[surface]
	local weight = math.clamp(speed / 24, 0.35, 1.25)
	return {
		pitch = base.pitch * (1 + 0.06 * variety) * (1.05 - 0.06 * weight),
		volume = base.volume * weight * (if own then 1 else 0.8),
		layer = base.layer,
		layerVolume = (base.layerVolume or 0) * weight,
	}
end

return table.freeze(FootstepModel)
