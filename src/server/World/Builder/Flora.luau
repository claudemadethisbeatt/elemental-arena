--!strict
--[=[
	Trees and undergrowth, made of tapered curved trunks and layered canopies. Leaves never collide or cast query hits; each
	canopy is one swaying model.

	A crown is tiers of leaf clumps with air between them: masses of different sizes, and between them fans that are thick at
	the branch and run out to an edge, over a small dark heart ("Heart": its size tells the client's World/LeafDressing how
	wide the pad is, which hangs the single leaves on the crowns near the camera). A tree is never one colour: every tone is a walk of four, and each cluster
	stands somewhere else on it.

	What decides where things stand is drawn from the common stream (Kit.random) exactly as often as it was before the
	crowns had this shape (`draws`): the rest of the valley must not move because a tree has another leaf.
]=]

local Kit = require("./Kit")

local SKIN = Kit.SKIN

-- From the shade under the crown to the sun on top of it, and the colour of the leaves that fall.
export type Leaves = { ramp: { Color3 }, light: Color3, dark: Color3, fallen: Color3 }

local Flora = {}

Flora.HEART = 0.6 -- of a pad's spread

local function leaves(dark: string, low: string, high: string, light: string): Leaves
	local ramp = {}
	for i, hex in { dark, low, high, light } do
		ramp[i] = Color3.fromHex(hex)
	end
	return { ramp = ramp, light = ramp[4], dark = ramp[1], fallen = ramp[3] }
end

Flora.MAPLE = leaves("6E1A24", "AE2C26", "CF5A28", "E39A40") -- crimson, burnt orange, amber
Flora.GINKGO = leaves("8C4E1E", "C07A26", "E2A63A", "F0C868") -- burnt orange, gold, sunlit ochre
Flora.PINE = leaves("182E2E", "28483C", "406650", "6C8A64") -- mossy evergreen
Flora.JADE = leaves("2C4A36", "4C7042", "70944E", "A2B466")
Flora.BLOSSOM = leaves("8E4C6A", "C67C98", "E8A8B8", "F6D2D2")
Flora.CHARRED = leaves("2C2022", "4C302C", "6E3E2E", "96542E") -- the last of the fire is still in it
Flora.SNOW = leaves("4E6A72", "7E9A9E", "BCCED4", "E6EEF6") -- silver sage under snow
Flora.FEN = leaves("323F2E", "566638", "7E8A48", "A6A868")
Flora.PALM = leaves("465630", "6A7E3E", "8E9C4C", "B6B66C")
Flora.ELDER = leaves("182F2A", "2E4F3A", "4A7048", "7C945A")
Flora.DRY = leaves("6E5C38", "8E8048", "AE9E5E", "CCB67C") -- wind-swept olive

local UP = Vector3.yAxis
local LEAF = { solid = false, shadow = true } :: Kit.Options
local LEAF_QUIET = { solid = false, shadow = false } :: Kit.Options

local function leafSkin(tone: Leaves, light: number): Kit.Skin
	local along = math.clamp(light, 0, 1) * (#tone.ramp - 1)
	local step = math.min(#tone.ramp - 1, math.floor(along) + 1)
	return {
		material = Enum.Material.LeafyGrass,
		color = tone.ramp[step]:Lerp(tone.ramp[step + 1], along - step + 1),
		vary = 0.07,
	}
end

local function canopy(
	model: Model,
	at: Vector3,
	spread: number,
	tone: Leaves,
	shade: number,
	tufts: number,
	second: Vector3?, -- where a smaller cluster sits beside the pad: the end of a forked twig
	casting: number? -- how many of the fans throw a shadow of their own
)
	local function clump(where: Vector3, size: number, light: number, shadow: boolean?)
		Kit.ball(
			model,
			"Leaves",
			where,
			size,
			leafSkin(tone, light + shade + Kit.random(-0.12, 0.12)),
			{ solid = false, shadow = shadow == true }
		)
	end
	-- the dark heart: small, so that light comes through between it and the ends of the crown
	Kit.drum(
		model,
		"Heart",
		CFrame.new(at - Vector3.new(0, spread * 0.14, 0))
			* CFrame.Angles(Kit.random(-0.2, 0.2), Kit.random(0, 3), Kit.random(-0.2, 0.2)),
		spread * 0.18,
		spread * Flora.HEART,
		leafSkin(tone, 0.06 + shade),
		LEAF
	)
	-- the lower tier hangs and is darker; the upper one lies higher, further in and nearer the light
	local turn = Kit.random(0, 6)
	for i = 0, tufts - 1 do
		local shadow = i < (casting or 0)
		local angle = turn + (i + Kit.random(-0.22, 0.22)) * 6.283 / tufts
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		if i % 2 == 0 then
			clump(
				at + out * spread * Kit.random(0.24, 0.38) + UP * spread * Kit.random(-0.07, 0.06),
				spread * Kit.random(0.36, 0.54),
				0.34,
				shadow
			)
		else
			local long = spread * Kit.random(0.56, 0.72)
			local from = at + UP * spread * Kit.random(0.02, 0.12)
			Kit.part(
				model,
				"Leaves",
				CFrame.lookAt(from, from + out)
					* CFrame.Angles(-Kit.random(0.12, 0.42), 0, Kit.random(-0.5, 0.5))
					* CFrame.new(0, 0, -long / 2),
				Vector3.new(spread * Kit.random(0.3, 0.44), spread * Kit.random(0.24, 0.34), long),
				leafSkin(tone, 0.52 + shade + Kit.random(-0.14, 0.14)),
				{ solid = false, shadow = shadow, shape = Enum.PartType.Wedge }
			)
		end
	end
	-- what the sun is on, a little off the middle; and a last mass on the twig beside the pad, or above it
	local aside = Kit.random(0, 6)
	local off = Vector3.new(math.cos(aside), 0, math.sin(aside)) * spread
	clump(at + off * 0.1 + UP * spread * 0.12, spread * Kit.random(0.42, 0.52), 0.78)
	clump(second or at - off * 0.2 + UP * spread * 0.26, spread * Kit.random(0.24, 0.32), 0.7)
end

-- What a pad and a whole crown drew from the common stream when the valley was laid out (see the head of this file).
local function padDraws(tufts: number): number
	return 10 + 7 * tufts
end

local function treeDraws(spec: any): number
	local pad = padDraws(spec.tufts or 5)
	local branch = 6 + pad + (if spec.curtains then 24 else 0)
	return 20 + (spec.branches or 5) * branch + pad + 1 + (if spec.petals then 2 else 0)
end

local function seedOf(x: number, z: number): number
	return math.floor(x * 37 + z * 101) % 100003 + 1
end

export type TreeSpec = {
	height: number,
	spread: number,
	tone: Leaves,
	lean: number?, -- studs the crown is carried sideways
	turn: number?, -- bearing of the lean, degrees
	branches: number?,
	petals: boolean?,
	curtains: boolean?, -- willow strands
	bark: Kit.Skin?,
	tufts: number?, -- leaf clumps around each canopy
}

-- The lowest ground around a trunk, so that a tree on a slope never stands on air.
local function footing(x: number, z: number, around: number): number
	return math.min(
		Kit.ground(x - around, z),
		Kit.ground(x + around, z),
		Kit.ground(x, z - around),
		Kit.ground(x, z + around)
	)
end

-- A shrine tree: flared roots, a trunk that bends twice, reaching limbs and a layered crown.
function Flora.tree(parent: Instance, x: number, z: number, spec: TreeSpec)
	local model = Kit.model(parent, "ShrineTree")
	local bark = spec.bark or SKIN.bark
	local base = Vector3.new(x, footing(x, z, spec.height * 0.1) - 0.8, z)
	local turn = math.rad(spec.turn or Kit.random(0, 360))
	local lean = spec.lean or spec.height * 0.18
	local toward = Vector3.new(math.cos(turn), 0, math.sin(turn))
	local across = Vector3.new(-toward.Z, 0, toward.X)
	local girth = spec.height * 0.085
	local function trunkAt(t: number): Vector3
		return base
			+ Vector3.new(0, spec.height * t, 0)
			+ toward * (lean * t * t)
			+ across * (math.sin(t * 5.2) * spec.height * 0.045)
	end
	local steps = 5
	for i = 0, steps - 1 do
		local a, b = trunkAt(i / steps), trunkAt((i + 1) / steps)
		local reach = (b - a).Unit * girth * 0.22
		Kit.rod(model, "Trunk", a - reach, b + reach, girth * (1 - 0.62 * i / steps), bark, {
			solid = i < 3,
			shadow = i < 3, -- further up it stands in the crown's own
		})
	end
	Kit.aside(seedOf(x, z), treeDraws(spec), function()
		Flora.dress(model, spec, { x = x, z = z, turn = turn, girth = girth, bark = bark }, trunkAt)
	end)
end

type Stem = { x: number, z: number, turn: number, girth: number, bark: Kit.Skin }

-- Everything of a shrine tree but its trunk: the foot, the limbs and the crown.
function Flora.dress(model: Model, spec: TreeSpec, stem: Stem, trunkAt: (number) -> Vector3)
	local turn, girth, bark = stem.turn, stem.girth, stem.bark
	local base = trunkAt(0)
	-- the foot: roots as high as a knee at the trunk that run out into the ground, and stones they have closed round
	for i = 0, 4 do
		local angle = turn + i * 1.257 + Kit.random(-0.25, 0.25)
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local long = girth * Kit.random(1.5, 2.2)
		local tip = Vector3.new(stem.x, 0, stem.z) + out * (long + girth * 0.1)
		local sunk = math.min(base.Y, Kit.ground(tip.X, tip.Z) - 0.5) -- on a slope it reaches down to the ground
		Kit.wedge(
			model,
			"Root",
			CFrame.lookAt(Vector3.zero, out)
				+ Vector3.new(base.X, sunk, base.Z)
				+ out * (long / 2 + girth * 0.1),
			Vector3.new(
				girth * Kit.random(0.34, 0.5),
				base.Y - sunk + 0.8 + girth * Kit.random(0.7, 1.15),
				long
			),
			bark,
			LEAF_QUIET
		)
	end
	for i = 1, 2 do
		local angle = turn + i * 2.2 + Kit.random(-0.4, 0.4)
		local out = girth * Kit.random(0.95, 1.5)
		local px, pz = stem.x + math.cos(angle) * out, stem.z + math.sin(angle) * out
		local size = girth * Kit.random(0.4, 0.7)
		Kit.part(
			model,
			"RootStone",
			CFrame.new(px, Kit.ground(px, pz) + size * 0.08, pz)
				* CFrame.Angles(Kit.random(-0.4, 0.4), Kit.random(0, 6), Kit.random(-0.4, 0.4)),
			Vector3.new(size * 1.3, size * 0.8, size),
			if i == 1 then SKIN.rock else SKIN.moss,
			LEAF_QUIET
		)
	end
	local crown = Kit.model(model, "Crown")
	local own = Kit.random(-0.1, 0.14) -- no two trees of a kind are quite one colour
	local branches = spec.branches or 5
	for i = 1, branches do
		local t = 0.5 + 0.4 * i / branches
		local from = trunkAt(t)
		local angle = turn + i * 2.4 + Kit.random(-0.3, 0.3)
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local length = spec.spread * (1.05 - 0.45 * t)
		local elbow = from + out * length * 0.55 + Vector3.new(0, length * 0.12, 0)
		local tip = from + out * length + Vector3.new(0, length * 0.42, 0)
		Kit.rod(model, "Limb", from, elbow, girth * 0.36, bark, LEAF_QUIET)
		Kit.rod(model, "Limb", elbow - out * 0.2, tip, girth * 0.22, bark, LEAF_QUIET)
		-- it forks: the lesser arm comes out from under the leaves and carries a cluster of its own
		local pad = spec.spread * Kit.random(0.52, 0.64)
		local fork = angle + (if i % 2 == 0 then 0.75 else -0.75)
		local twig = elbow
			+ Vector3.new(math.cos(fork), 0, math.sin(fork)) * length * Kit.random(0.42, 0.56)
			+ Vector3.new(0, length * Kit.random(0.3, 0.52), 0)
		Kit.rod(model, "Twig", elbow, twig, girth * 0.13, bark, LEAF_QUIET)
		canopy(crown, tip, pad, spec.tone, own + (t - 0.6) * 0.3, spec.tufts or 5, twig)
		if spec.curtains then
			for s = 1, 6 do
				local drop = spec.height * Kit.random(0.16, 0.46)
				local side = s * 1.05 + angle
				Kit.box(
					crown,
					"Strand",
					CFrame.new(
						tip + Vector3.new(math.cos(side), 0, math.sin(side)) * spec.spread * 0.22
					) * CFrame.Angles(0, side, 0),
					0,
					-drop / 2,
					0,
					0.18,
					drop,
					Kit.random(0.4, 1),
					leafSkin(spec.tone, 0.7),
					LEAF_QUIET
				)
			end
		end
	end
	local top = trunkAt(1)
	canopy(
		crown,
		top + Vector3.new(0, spec.spread * 0.12, 0),
		spec.spread * 0.8,
		spec.tone,
		own + 0.16,
		spec.tufts or 5,
		nil,
		if spec.tufts then 1 else 2
	)
	Kit.sway(crown, "Canopy", trunkAt(0.45), 1)
	crown:SetAttribute("Leaf", spec.tone.fallen)
	if spec.petals then
		local source = Kit.anchor(
			model,
			"PetalSource",
			CFrame.new(top),
			Vector3.new(spec.spread * 1.3, spec.spread * 0.4, spec.spread * 1.3)
		)
		Kit.emitter(source, "Petals", {
			texture = "sparkles_main.dds",
			colors = { spec.tone.fallen, spec.tone.ramp[2] },
			sizes = { 0.32, 0.3, 0.18 },
			alpha = { 0, 0.05, 1 },
			rate = 5,
			life = { 6, 10 },
			speed = { 0.6, 1.6 },
			spread = 60,
			push = Vector3.new(1.1, -0.95, 0.5),
			drag = 0.35,
			spin = 140,
			direction = Enum.NormalId.Bottom,
		})
	end
end

-- A conifer: tiers of crossed triangular boughs, each tier turned an eighth from the one below, no two boughs as long or
-- as steep, dark underneath and lighter toward the top.
function Flora.pine(
	parent: Instance,
	x: number,
	z: number,
	height: number,
	tiers: number,
	tone: Leaves?
)
	local model = Kit.model(parent, "Pine")
	local y = footing(x, z, 1.5) - 1
	local turn = Kit.random(0, 90)
	Kit.drum(model, "Trunk", CFrame.new(x, y, z), height * 0.5, height * 0.055, SKIN.bark, {
		solid = true,
		shadow = false,
	})
	for tier = 0, tiers - 1 do
		local t = tier / tiers
		local span = height * 0.42 * (1 - t * 0.74)
		local tall = height * 0.92 / tiers * 1.75
		local at = CFrame.new(x, y + height * (0.14 + 0.74 * t), z)
			* CFrame.Angles(0, math.rad(turn + tier * 45), 0)
		Kit.aside(seedOf(x, z) + tier, 8, function()
			for side = 0, 3 do
				local long = span / 2 * Kit.random(0.82, 1.16)
				Kit.wedge(
					model,
					"Needles",
					at
						* CFrame.Angles(0, side * math.pi / 2 + Kit.random(-0.16, 0.16), 0)
						* CFrame.new(0, -tall * Kit.random(0, 0.07), 0)
						* CFrame.Angles(-Kit.random(0, 0.1), 0, 0)
						* CFrame.new(0, 0, -long / 2),
					Vector3.new(span * Kit.random(0.24, 0.36), tall, long),
					leafSkin(tone or Flora.PINE, 0.14 + 0.62 * t + Kit.random(-0.1, 0.16)),
					if side % 2 == 0 then LEAF else LEAF_QUIET
				)
			end
		end)
	end
end

-- Far forest on the mountains: one crossed pair of tall triangles, no trunk, no shadow.
function Flora.farPine(parent: Instance, x: number, z: number, height: number)
	local span = height * 0.4
	local at = CFrame.new(x, Kit.ground(x, z) - 3, z) * CFrame.Angles(0, math.rad(x * 7), 0)
	for side = 0, 3 do
		Kit.wedge(
			parent,
			"FarPine",
			at * CFrame.Angles(0, side * math.pi / 2, 0) * CFrame.new(0, 0, -span / 4),
			Vector3.new(span * 0.24, height, span / 2),
			leafSkin(Flora.PINE, 0.2 + 0.2 * (side % 2)),
			LEAF_QUIET
		)
	end
end

function Flora.shrub(parent: Instance, x: number, z: number, size: number, tone: Leaves)
	local model = Kit.model(parent, "Shrub")
	local base = Vector3.new(x, Kit.ground(x, z), z)
	for i = 0, 2 do
		local angle = i * 2.1 + x
		Kit.ball(
			model,
			"Leaves",
			base
				+ Vector3.new(
					math.cos(angle) * size * 0.35,
					size * (0.22 + 0.12 * i),
					math.sin(angle) * size * 0.35
				),
			size * (0.95 - 0.16 * i),
			leafSkin(tone, 0.16 + 0.34 * i),
			LEAF_QUIET
		)
	end
	Kit.sway(model, "Shrub", base, 1)
	model:SetAttribute("Leaf", tone.fallen)
end

-- A clump of tall blades that lean away from whoever runs through them.
function Flora.grass(parent: Instance, x: number, z: number, height: number, tone: Leaves)
	local model = Kit.model(parent, "Grass")
	local base = Vector3.new(x, Kit.ground(x, z) - 0.3, z)
	for i = 0, 2 do
		local angle = i * 2.094 + x * 3
		local frame = CFrame.new(
			base + Vector3.new(math.cos(angle) * 0.7, 0, math.sin(angle) * 0.7)
		) * CFrame.Angles(0, angle, 0) * CFrame.Angles(math.rad(Kit.random(6, 20)), 0, 0)
		Kit.wedge(
			model,
			"Blade",
			frame,
			Vector3.new(0.14, height * Kit.random(0.75, 1.15), 0.6),
			leafSkin(tone, Kit.random(0.3, 1)),
			LEAF_QUIET
		)
	end
	Kit.sway(model, "Grass", base, 1)
	model:SetAttribute("Leaf", tone.fallen)
end

-- A date palm: a leaning ringed trunk and a crown of drooping fronds.
function Flora.palm(parent: Instance, x: number, z: number, height: number)
	local model = Kit.model(parent, "Palm")
	local base = Vector3.new(x, footing(x, z, 1) - 0.8, z)
	local turn = Kit.random(0, 6.28)
	local toward = Vector3.new(math.cos(turn), 0, math.sin(turn))
	local function at(t: number): Vector3
		return base + Vector3.new(0, height * t, 0) + toward * (height * 0.24 * t * t)
	end
	for i = 0, 5 do
		local a, b = at(i / 6), at((i + 1) / 6)
		local girth = 1.7 - i * 0.12
		Kit.rod(model, "Trunk", a, b + (b - a).Unit * 0.2, girth, SKIN.barkPale, {
			solid = i < 3,
			shadow = true,
		})
		Kit.rod(model, "TrunkRing", b, b + (b - a).Unit * 0.35, girth * 1.12, SKIN.bark, LEAF_QUIET)
	end
	local top = at(1)
	local crown = Kit.model(model, "Crown")
	for i = 0, 8 do
		local angle = turn + i * 0.698
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local long = height * Kit.random(0.34, 0.42)
		local rise = if i % 2 == 0 then 0.16 else 0.02
		local mid = top + out * long * 0.5 + Vector3.new(0, long * rise + 0.4, 0)
		local tip = top + out * long + Vector3.new(0, long * (rise - 0.42), 0)
		Kit.span(crown, "Frond", top, mid, 1.7, 0.16, leafSkin(Flora.PALM, 0.4 + i % 3 * 0.2), LEAF)
		Kit.span(crown, "Frond", mid, tip, 1.25, 0.13, leafSkin(Flora.PALM, 0.6), LEAF_QUIET)
	end
	for i = 0, 2 do
		local side = Vector3.new(math.cos(turn + i * 2.1), 0, math.sin(turn + i * 2.1))
		Kit.ball(
			crown,
			"Dates",
			top + side * 0.8 - Vector3.new(0, 0.7, 0),
			0.9,
			SKIN.woodDark,
			LEAF_QUIET
		)
	end
	Kit.sway(crown, "Canopy", at(0.7), 1.2)
	crown:SetAttribute("Leaf", Flora.PALM.fallen)
end

-- One of the Hollow's elders: a trunk as wide as a house on buttress roots, bark ribs, great limbs and a roof
-- of leaves. The canopy sways as one; the trunk is solid and can be sheltered behind.
function Flora.elder(parent: Instance, x: number, z: number, height: number, girth: number)
	local model = Kit.model(parent, "ElderTree")
	local base = Vector3.new(x, footing(x, z, girth) - 2, z)
	local turn = Kit.random(0, 6.28)
	local function at(t: number): Vector3
		return base
			+ Vector3.new(
				math.sin(turn + t * 2.4) * girth * 0.5 * t,
				height * t,
				math.cos(turn + t * 2) * girth * 0.5 * t
			)
	end
	for i = 0, 5 do
		local a, b = at(i / 6), at((i + 1) / 6)
		Kit.rod(
			model,
			"Trunk",
			a - (b - a).Unit * 0.8,
			b + (b - a).Unit * 0.8,
			girth * (1 - 0.1 * i),
			SKIN.bark,
			{
				solid = i < 4,
				shadow = true,
			}
		)
	end
	for i = 0, 7 do
		local angle = turn + i * math.pi / 4 + Kit.random(-0.12, 0.12)
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local foot = base + out * girth * Kit.random(1.15, 1.6)
		foot = Vector3.new(foot.X, Kit.ground(foot.X, foot.Z) - 0.4, foot.Z)
		local knee = base + out * girth * 0.62 + Vector3.new(0, girth * Kit.random(0.55, 0.8), 0)
		Kit.rod(
			model,
			"Buttress",
			knee,
			foot,
			girth * 0.26,
			SKIN.bark,
			{ solid = true, shadow = false }
		)
		Kit.rod(
			model,
			"BarkRib",
			knee - out * girth * 0.1,
			at(0.62) + out * girth * 0.36,
			girth * 0.15,
			SKIN.barkPale,
			LEAF_QUIET
		)
	end
	-- seven limbs with a pad, two strands each, then the top: what they drew before
	Kit.aside(seedOf(x, z), 7 * (12 + padDraws(5)) + padDraws(6) + 1, function()
		Flora.roof(model, at, turn, height, girth)
	end)
end

-- The elder's limbs and its roof of leaves.
function Flora.roof(
	model: Model,
	at: (number) -> Vector3,
	turn: number,
	height: number,
	girth: number
)
	local crown = Kit.model(model, "Crown")
	for i = 0, 6 do
		local t = 0.62 + 0.05 * i
		local angle = turn + i * 2.4
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local from = at(t)
		local long = height * Kit.random(0.26, 0.34)
		local tip = from + out * long + Vector3.new(0, long * 0.4, 0)
		Kit.rod(
			model,
			"Limb",
			from,
			from + out * long * 0.5 + Vector3.new(0, long * 0.1, 0),
			girth * 0.3,
			SKIN.bark,
			LEAF
		)
		Kit.rod(
			model,
			"Limb",
			from + out * long * 0.48 + Vector3.new(0, long * 0.1, 0),
			tip,
			girth * 0.18,
			SKIN.bark,
			LEAF_QUIET
		)
		canopy(crown, tip, height * Kit.random(0.28, 0.36), Flora.ELDER, i * 0.03, 5)
		for s = 1, 2 do
			local drop = height * Kit.random(0.1, 0.24)
			Kit.box(
				crown,
				"Strand",
				CFrame.new(tip + out * s * 1.6) * CFrame.Angles(0, angle + s, 0),
				0,
				-drop / 2,
				0,
				0.2,
				drop,
				0.8,
				SKIN.moss,
				LEAF_QUIET
			)
		end
	end
	canopy(crown, at(1), height * 0.38, Flora.ELDER, 0.16, 6, nil, 2)
	Kit.sway(crown, "Canopy", at(0.6), 0.5)
	crown:SetAttribute("Leaf", Flora.ELDER.fallen)
end

-- A cluster of shelf mushrooms; `lit` gives the largest a soft light.
function Flora.mushrooms(parent: Instance, frame: CFrame, size: number, glow: Kit.Skin?)
	local model = Kit.model(parent, "Mushrooms")
	for i = 0, 3 do
		local tall = size * (1 - i * 0.18)
		local foot = frame
			* CFrame.Angles(0, i * 1.7, 0)
			* CFrame.new(0, 0, -size * 0.42 * math.min(i, 1.6))
			* CFrame.Angles(Kit.random(-0.14, 0.14), 0, Kit.random(-0.14, 0.14))
		Kit.drum(
			model,
			"Stalk",
			foot * CFrame.new(0, -0.4, 0),
			tall + 0.4,
			tall * 0.2,
			SKIN.fungusPale,
			{
				solid = tall > 4,
				shadow = false,
			}
		)
		Kit.drum(
			model,
			"Gills",
			foot * CFrame.new(0, tall - 0.1, 0),
			tall * 0.07,
			tall * 0.8,
			glow or SKIN.fungusPale,
			LEAF_QUIET
		)
		Kit.drum(
			model,
			"Cap",
			foot * CFrame.new(0, tall * 0.98, 0),
			tall * 0.14,
			tall * 0.94,
			SKIN.fungus,
			LEAF
		)
		Kit.drum(
			model,
			"CapCrown",
			foot * CFrame.new(0, tall * 1.1, 0),
			tall * 0.12,
			tall * 0.58,
			SKIN.fungus,
			LEAF_QUIET
		)
		if i == 0 and glow then
			local host = Kit.anchor(
				model,
				"CapLight",
				foot * CFrame.new(0, tall * 0.8, 0),
				Vector3.new(0.5, 0.5, 0.5)
			)
			Kit.light(host, glow.color, 1.2, 8 + size * 1.6)
		end
	end
end

-- Hanging ivy: a few strands down a face, from a point at its top.
function Flora.ivy(parent: Instance, frame: CFrame, width: number, length: number)
	local model = Kit.model(parent, "Ivy")
	local strands = math.max(3, math.floor(width / 1.1))
	for i = 0, strands - 1 do
		local drop = length * Kit.random(0.2, 1) * (if i % 3 == 1 then 1 else 0.6)
		Kit.box(
			model,
			"Strand",
			frame,
			(i / math.max(1, strands - 1) - 0.5) * width,
			-drop / 2,
			-0.14 - (i % 2) * 0.05,
			Kit.random(0.35, 0.95),
			drop,
			0.16,
			SKIN.moss,
			LEAF_QUIET
		)
	end
	Kit.sway(model, "Ivy", frame.Position, 0.35)
	model:SetAttribute("Leaf", SKIN.moss.color)
end

-- Twisting roots that crawl over masonry, following the given points.
function Flora.root(parent: Instance, points: { Vector3 }, girth: number)
	for i = 1, #points - 1 do
		local t = (i - 1) / (#points - 1)
		local a, b = points[i], points[i + 1]
		local reach = (b - a).Unit * girth * 0.25
		Kit.rod(parent, "Root", a - reach, b + reach, girth * (1 - 0.55 * t), SKIN.root, {
			solid = false,
			shadow = true,
		})
	end
end

return Flora
