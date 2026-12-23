--!strict
--[[
	What a footstep sounds like, pure: which surface a material is, how the one neutral step is shaped for it, and when
	the next step falls. There is one reported step recording; each surface bends its pitch and loudness and adds a second
	quiet layer where the ground has a voice of its own (water, wood), until surfaces have recordings of their own.

	Steps are the animation's: a foot comes down twice in each turn of the stride (`plant`), every one of them is heard, and
	`gap` only stops what is no step at all.
]]

export type Surface =
	"Stone"
	| "Wood"
	| "Metal"
	| "Water"
	| "Mud"
	| "Sand"
	| "Grass"
	| "Snow"
	| "Glass"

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
	Ice = "Glass",
	Glacier = "Glass",
	Glass = "Glass",
	Neon = "Glass",
}

local VOICES: { [Surface]: Voice } = {
	Stone = { pitch = 1, volume = 0.9 },
	Wood = { pitch = 0.8, volume = 1, layer = "WorldKnock", layerVolume = 0.12 },
	Metal = { pitch = 1.18, volume = 0.85, layer = "WorldCrack", layerVolume = 0.07 },
	Water = { pitch = 0.62, volume = 0.6, layer = "WorldSplash", layerVolume = 0.4 },
	Glass = { pitch = 1.3, volume = 0.66, layer = "WorldReform", layerVolume = 0.12 },
	Mud = { pitch = 0.7, volume = 0.75 },
	Sand = { pitch = 1.36, volume = 0.45 },
	Grass = { pitch = 1.12, volume = 0.48 },
	Snow = { pitch = 1.42, volume = 0.52 },
}
FootstepModel.VOICES = table.freeze(VOICES)

-- Hard ground in this realm is glass, whatever Terrain calls it.
local GLASS_REALM = "Flats"

-- The surface of an Enum.Material's name; stone for anything hard or unknown.
function FootstepModel.surface(material: string, inWater: boolean, realm: string?): Surface
	if inWater then
		return "Water"
	end
	local known: Surface = SURFACES[material] or "Stone"
	if known == "Stone" and realm == GLASS_REALM then
		return "Glass"
	end
	return known
end

FootstepModel.LEAST_SPEED = 3 -- slower than this makes no sound: turning on the spot, being nudged

-- How fast the stride turns at a speed, in radians a second. Both animators run their legs by this. Up to a walk it grows
-- with the speed; past it a runner takes longer steps more than quicker ones.
function FootstepModel.turning(speed: number): number
	return math.clamp(math.min(speed, 20) * 0.62 + math.max(0, speed - 20) * 0.2, 5.5, 15)
end

-- Which footfall the stride has come to: one more each time a foot comes down, even ones the left foot's. A foot lands
-- where its thigh is furthest forward (Animation/ClipLibrary.computeRunPose).
function FootstepModel.plant(phase: number): number
	return math.floor((phase - math.pi / 2) / math.pi)
end

-- Seconds between two feet coming down at a steady speed. Every one of them is heard.
function FootstepModel.beat(speed: number): number
	return math.pi / FootstepModel.turning(speed)
end

-- The least time between two footsteps that are heard: less than a stride ever takes, so it drops none of a run's, and
-- enough that a body whose speed jumps about does not rattle.
function FootstepModel.gap(speed: number): number
	return FootstepModel.beat(speed) * 0.7
end

FootstepModel.LANDING_FALL = 24 -- studs/s downward that makes a landing audible

-- The weight of a landing, as the speed of a step: as heavy as the fall was fast.
function FootstepModel.landing(fall: number): number
	return 24 + math.min(fall, 120) * 0.2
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
		pitch = base.pitch * (1 + 0.045 * variety) * (1.05 - 0.06 * weight),
		volume = base.volume * weight * (if own then 1 else 0.7),
		layer = base.layer,
		layerVolume = (base.layerVolume or 0) * weight,
	}
end

return table.freeze(FootstepModel)
