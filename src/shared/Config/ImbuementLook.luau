--!strict
--[[
	How the flame on a fighter's limbs looks, as data: three layers of particles per lit limb (a small white-hot
	core, a body of flame, and rising embers) and a light on the hands and chest, each in four strengths
	(Config/Imbuement says which limbs get which strength; Feedback/Imbue draws it). Every number here is a
	Provisional agent default: nobody has seen it in Studio, and it is tuned by editing this file only.
	The textures are Roblox's own particle sprites (`rbxasset://textures/particles/`, shipped with the engine),
	not uploaded assets and not invented ids. Developer 2's art replaces `shapes[*].texture` and `bodyTextures`
	with ids a human uploaded and reported, and nothing else needs to change.
	Budget (a ceiling checked in tests/ImbuementLook.spec): a fighter holds at most 18 emitters and 3 lights, and
	a cue at full strength on every limb it lights, with its one-off burst, stays under `liveBudget` particles
	alive at once. The Soaked, Burning and Awakened emitters on the root (Feedback/FeedbackController) are not
	counted here: all three together add about 90 more.
]]
export type Tint = "hot" | "mid" | "deep"
-- One strength of one layer. `size` is the peak size in studs; `speed` and `life` are the upper ends of a range.
export type LayerLook = {
	rate: number, -- particles a second while lit; 0 turns the layer off at this strength
	size: number,
	speed: number,
	life: number,
	spread: number, -- degrees
	rise: number, -- studs per second squared, upward
	burst: number, -- particles added at once when a cue releases or activates
}
export type LightLook = { brightness: number, range: number }
export type LevelLook = { layers: { [string]: LayerLook }, light: LightLook }
-- A colour stop along a particle's life: a tint of the element, lightened toward white (shade > 0) or darkened
-- toward black (shade < 0).
export type Stop = { t: number, tint: Tint, shade: number }
export type Shape = {
	texture: string,
	-- Locked: the flame sticks to the fist. Unlocked: it is left behind where the fist was, like embers.
	locked: boolean,
	lightEmission: number,
	zOffset: number, -- toward the camera, so a flame born inside the hand is not hidden by it
	spin: number, -- degrees a second, either way
	drag: number,
	colors: { Stop },
	size: { { number } }, -- { life 0..1, share of the peak size }
	transparency: { { number } }, -- { life 0..1, transparency }
}
-- Keyed by Tint: hot, mid, deep.
export type TintSet = { [string]: string }
export type ImbuementLook = {
	layers: { string }, -- core, body, embers
	shapes: { [string]: Shape },
	-- The flame sprite is Fire's; any other element's body is a soft puff in its own colour.
	bodyTextures: { [string]: string },
	-- hex colors: the hot center, the body, and the cool end of a flame, per element.
	tints: { [string]: TintSet },
	neutral: TintSet,
	lightLimbs: { [string]: boolean },
	levels: { [string]: LevelLook },
	-- The most particles one fighter may have alive at once at any cue: rate x life plus the burst, summed over
	-- its limbs (Provisional, unmeasured on a phone).
	liveBudget: number,
}
local PARTICLES = "rbxasset://textures/particles/"
local function layer(values: LayerLook): LayerLook
	return table.freeze(values)
end
local function level(
	core: LayerLook,
	body: LayerLook,
	embers: LayerLook,
	brightness: number,
	range: number
): LevelLook
	return table.freeze({
		layers = table.freeze({ core = core, body = body, embers = embers }),
		light = table.freeze({ brightness = brightness, range = range }),
	})
end
local function shape(values: Shape): Shape
	table.freeze(values.colors)
	table.freeze(values.size)
	table.freeze(values.transparency)
	for _, stop in values.colors do
		table.freeze(stop)
	end
	for _, point in values.size do
		table.freeze(point)
	end
	for _, point in values.transparency do
		table.freeze(point)
	end
	return table.freeze(values)
end
local function tints(hot: string, mid: string, deep: string): TintSet
	return table.freeze({ hot = hot, mid = mid, deep = deep })
end
return table.freeze({
	layers = table.freeze({ "core", "body", "embers" }),
	shapes = table.freeze({
		core = shape({
			texture = PARTICLES .. "smoke_main.dds",
			locked = true,
			lightEmission = 1,
			zOffset = 0.5,
			spin = 30,
			drag = 0,
			colors = {
				{ t = 0, tint = "hot", shade = 0.75 },
				{ t = 0.4, tint = "hot", shade = 0 },
				{ t = 1, tint = "mid", shade = 0 },
			},
			size = { { 0, 0.45 }, { 0.3, 1 }, { 1, 0.15 } },
			transparency = { { 0, 0.45 }, { 0.25, 0.2 }, { 1, 1 } },
		}),
		body = shape({
			texture = PARTICLES .. "smoke_main.dds",
			locked = true,
			lightEmission = 0.75,
			zOffset = 0.35,
			spin = 45,
			drag = 0,
			colors = {
				{ t = 0, tint = "hot", shade = 0 },
				{ t = 0.3, tint = "mid", shade = 0 },
				{ t = 0.7, tint = "deep", shade = 0 },
				{ t = 1, tint = "deep", shade = -0.7 },
			},
			size = { { 0, 0.5 }, { 0.3, 1 }, { 1, 0 } },
			transparency = { { 0, 0.7 }, { 0.15, 0.3 }, { 0.65, 0.55 }, { 1, 1 } },
		}),
		embers = shape({
			texture = PARTICLES .. "sparkles_main.dds",
			locked = false,
			lightEmission = 1,
			zOffset = 0,
			spin = 180,
			drag = 1.5,
			colors = {
				{ t = 0, tint = "hot", shade = 0 },
				{ t = 0.5, tint = "mid", shade = 0 },
				{ t = 1, tint = "deep", shade = 0 },
			},
			size = { { 0, 1 }, { 1, 0.25 } },
			transparency = { { 0, 0 }, { 0.7, 0.2 }, { 1, 1 } },
		}),
	}),
	bodyTextures = table.freeze({ Fire = PARTICLES .. "fire_main.dds" }),
	tints = table.freeze({
		Fire = tints("#FFB627", "#FF6A1A", "#D7263D"),
		Water = tints("#7FEBFF", "#22A8E8", "#1E6FD9"),
		Lightning = tints("#FFFDE6", "#FFE14A", "#5A4BD6"),
		Ice = tints("#F4FCFF", "#9BE4FF", "#3E6FA8"),
		Light = tints("#FFFFFF", "#FFD27A", "#C79A3C"),
	}),
	neutral = tints("#FFE1BE", "#FFE1BE", "#C89A78"),
	lightLimbs = table.freeze({ RightHand = true, LeftHand = true, Chest = true }),
	levels = table.freeze({
		-- The hands at rest: small and quiet, no light, nothing bursts.
		Smolder = level(
			layer({
				rate = 0,
				size = 0.3,
				speed = 0.4,
				life = 0.26,
				spread = 0,
				rise = 1.5,
				burst = 0,
			}),
			layer({
				rate = 6,
				size = 0.55,
				speed = 0.8,
				life = 0.5,
				spread = 20,
				rise = 3,
				burst = 0,
			}),
			layer({
				rate = 1.5,
				size = 0.16,
				speed = 2,
				life = 0.8,
				spread = 35,
				rise = 6,
				burst = 0,
			}),
			0,
			0
		),
		Ember = level(
			layer({
				rate = 5,
				size = 0.5,
				speed = 0.4,
				life = 0.26,
				spread = 0,
				rise = 1.5,
				burst = 0,
			}),
			layer({
				rate = 12,
				size = 0.8,
				speed = 1.2,
				life = 0.55,
				spread = 25,
				rise = 4,
				burst = 0,
			}),
			layer({ rate = 4, size = 0.16, speed = 4, life = 0.8, spread = 40, rise = 6, burst = 0 }),
			0.6,
			5
		),
		Flare = level(
			layer({
				rate = 14,
				size = 0.8,
				speed = 0.4,
				life = 0.26,
				spread = 0,
				rise = 1.5,
				burst = 3,
			}),
			layer({
				rate = 26,
				size = 1.15,
				speed = 2.5,
				life = 0.6,
				spread = 30,
				rise = 6,
				burst = 0,
			}),
			layer({
				rate = 10,
				size = 0.16,
				speed = 8,
				life = 0.8,
				spread = 60,
				rise = 6,
				burst = 6,
			}),
			1.5,
			8
		),
		Blaze = level(
			layer({
				rate = 22,
				size = 1.1,
				speed = 0.4,
				life = 0.26,
				spread = 0,
				rise = 1.5,
				burst = 5,
			}),
			layer({
				rate = 40,
				size = 1.5,
				speed = 3.5,
				life = 0.7,
				spread = 35,
				rise = 8,
				burst = 0,
			}),
			layer({
				rate = 18,
				size = 0.16,
				speed = 12,
				life = 0.8,
				spread = 80,
				rise = 6,
				burst = 12,
			}),
			2.5,
			11
		),
	}),
	liveBudget = 350,
} :: ImbuementLook)
