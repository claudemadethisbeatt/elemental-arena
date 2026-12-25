--!strict
--[[
	How clothes lie on a body. Everything worn is made of small blocks on the fifteen limbs of a plain R15 body; this says how
	wide those limbs are under cloth, and how far out each layer of cloth or armour lies, so that no two layers ever share a
	face and no sleeve grows into the chest beside it. Outfits (Config/Personas) and armour (Config/Cosmetics) name a layer
	and a height; the measures are worked out here.

	The body is a square one, its arms exactly as wide as the room beside the chest. On screen the arms and legs are drawn
	slimmer (client Cosmetics/Dresser), which leaves room for sleeves and trousers. Joints, reach and mass stay what they are.
]]

local Clothing = {}

-- The limbs as they are drawn: width and depth. The rest keep the size they have.
Clothing.SLIM = table.freeze({
	UpperArm = { 0.78, 0.82 },
	LowerArm = { 0.74, 0.78 },
	Hand = { 0.68, 0.74 },
	UpperLeg = { 0.86, 0.92 },
	LowerLeg = { 0.8, 0.84 },
	Foot = { 0.84, 0.96 },
}) :: { [string]: { number } }
local BODY: { [string]: { number } } =
	{ UpperTorso = { 2, 1 }, LowerTorso = { 2, 1 }, Head = { 1.2, 1.2 } }
for limb, measure in Clothing.SLIM do
	table.freeze(measure)
	BODY[limb] = measure
end

Clothing.LAYERS = 5
local STEP, FIRST = 0.05, 0.04 -- studs of cloth: the first layer over the skin, and each one over the last
-- On the side toward the body there is less room: the first layer and the step are smaller, and chosen so that a sleeve over
-- the forearm never ends on the plane of one over the upper arm, nor a glove on that of a cuff.
local INNER: { [string]: { number } } = {
	UpperArm = { 0.02, 0.02 },
	LowerArm = { 0.01, 0.02 },
	Hand = { 0.02, 0.03 },
	UpperLeg = { 0.02, 0.02 },
	LowerLeg = { 0.02, 0.02 },
	Foot = { 0.02, 0.02 },
}

-- How far from the limb's middle a layer lies: outward, toward the body, and to the front and the back.
function Clothing.reach(limb: string, layer: number): (number, number, number)
	local body = BODY[limb]
	assert(body, "clothes know no limb called " .. limb)
	assert(layer >= 1 and layer <= Clothing.LAYERS, "clothes have no layer " .. layer)
	local out = FIRST + (layer - 1) * STEP
	local across, deep = body[1] / 2, body[2] / 2
	local near = INNER[limb]
	local inner = if near then near[1] + (layer - 1) * near[2] else out
	return across + out, across + inner, deep + out
end

-- A band round a right limb (mirrored for a left one): its size, and how far its middle is moved outward.
function Clothing.shell(limb: string, layer: number, tall: number): ({ number }, number)
	local outer, inner, deep = Clothing.reach(limb, layer)
	return { outer + inner, tall, deep * 2 }, (outer - inner) / 2
end

-- What is worn round the waist to show a rank has the hips to itself: nothing else of an outfit stands out further than its
-- `layer` between `low` and `high` (from the middle of LowerTorso).
Clothing.WAIST = table.freeze({ limb = "LowerTorso", layer = 3, low = -0.1, high = 0.3 })

return table.freeze(Clothing)
