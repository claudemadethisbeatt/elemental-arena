--!strict
-- Trees and undergrowth, made of tapered curved trunks and layered canopies. Leaves never collide or cast query
-- hits; each canopy is one swaying model.

local Kit = require("./Kit")

local SKIN = Kit.SKIN

export type Leaves = { light: Color3, dark: Color3 }

local Flora = {}

local function leaves(r: number, g: number, b: number, r2: number, g2: number, b2: number): Leaves
	return { light = Color3.fromRGB(r, g, b), dark = Color3.fromRGB(r2, g2, b2) }
end

Flora.MAPLE = leaves(206, 62, 44, 128, 30, 38)
Flora.GINKGO = leaves(232, 176, 62, 164, 104, 36)
Flora.PINE = leaves(58, 92, 72, 28, 52, 50)
Flora.JADE = leaves(112, 150, 84, 54, 88, 62)
Flora.BLOSSOM = leaves(238, 176, 190, 178, 104, 134)
Flora.CHARRED = leaves(96, 60, 50, 52, 36, 38)
Flora.SNOW = leaves(226, 234, 244, 92, 118, 124)
Flora.FEN = leaves(128, 140, 72, 58, 76, 52)
Flora.PALM = leaves(142, 152, 74, 82, 100, 54)
Flora.ELDER = leaves(66, 104, 74, 28, 54, 48)
Flora.DRY = leaves(196, 160, 92, 132, 100, 60)

local LEAF = { solid = false, shadow = true } :: Kit.Options
local LEAF_QUIET = { solid = false, shadow = false } :: Kit.Options

local function leafSkin(tone: Leaves, light: number): Kit.Skin
	return {
		material = Enum.Material.LeafyGrass,
		color = tone.dark:Lerp(tone.light, math.clamp(light, 0, 1)),
		vary = 0.07,
	}
end

local function canopy(
	model: Model,
	at: Vector3,
	spread: number,
	tone: Leaves,
	shade: number,
	tufts: number
)
	-- a cloud pad, as on a trained garden pine: a shaded flat core, a ragged rim of small tufts, a lit crown
	Kit.drum(
		model,
		"Leaves",
		CFrame.new(at - Vector3.new(0, spread * 0.16, 0))
			* CFrame.Angles(Kit.random(-0.12, 0.12), Kit.random(0, 3), Kit.random(-0.12, 0.12)),
		spread * 0.2,
		spread * 0.86,
		leafSkin(tone, 0.12 + shade),
		LEAF
	)
	local turn = Kit.random(0, 6)
	for i = 0, tufts - 1 do
		local angle = turn + i * 6.283 / tufts
		local out = spread * Kit.random(0.34, 0.5)
		Kit.ball(
			model,
			"Leaves",
			at
				+ Vector3.new(
					math.cos(angle) * out,
					spread * Kit.random(-0.02, 0.14),
					math.sin(angle) * out
				),
			spread * Kit.random(0.34, 0.48),
			leafSkin(tone, 0.4 + shade),
			LEAF_QUIET
		)
	end
	Kit.ball(
		model,
		"Leaves",
		at + Vector3.new(0, spread * 0.15, 0),
		spread * 0.56,
		leafSkin(tone, 0.72 + shade),
		LEAF_QUIET
	)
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
			shadow = true,
		})
	end
	for i = 0, 4 do
		local angle = turn + i * 1.257 + Kit.random(-0.25, 0.25)
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle)) * girth * Kit.random(1.5, 2.2)
		Kit.rod(
			model,
			"Root",
			base + Vector3.new(0, girth * 1.5, 0),
			base + out + Vector3.new(0, 0.2, 0),
			girth * 0.5,
			bark,
			LEAF_QUIET
		)
	end
	local crown = Kit.model(model, "Crown")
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
		canopy(crown, tip, spec.spread * Kit.random(0.5, 0.62), spec.tone, t * 0.3, spec.tufts or 5)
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
		spec.spread * 0.78,
		spec.tone,
		0.3,
		spec.tufts or 5
	)
	Kit.sway(crown, "Canopy", trunkAt(0.45), 1)
	crown:SetAttribute("Leaf", spec.tone.light)
	if spec.petals then
		local source = Kit.anchor(
			model,
			"PetalSource",
			CFrame.new(top),
			Vector3.new(spec.spread * 1.3, spec.spread * 0.4, spec.spread * 1.3)
		)
		Kit.emitter(source, "Petals", {
			texture = "sparkles_main.dds",
			colors = { spec.tone.light, spec.tone.dark },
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

-- A conifer: tiers of crossed triangular boughs, each tier turned an eighth from the one below.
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
		for side = 0, 3 do
			Kit.wedge(
				model,
				"Needles",
				at * CFrame.Angles(0, side * math.pi / 2, 0) * CFrame.new(0, 0, -span / 4),
				Vector3.new(span * 0.3, tall, span / 2),
				leafSkin(tone or Flora.PINE, 0.2 + 0.7 * t),
				if side % 2 == 0 then LEAF else LEAF_QUIET
			)
		end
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
			leafSkin(tone, 0.3 + 0.28 * i),
			LEAF_QUIET
		)
	end
	Kit.sway(model, "Shrub", base, 1)
	model:SetAttribute("Leaf", tone.light)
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
	model:SetAttribute("Leaf", tone.light)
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
	crown:SetAttribute("Leaf", Flora.PALM.light)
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
		canopy(crown, tip, height * Kit.random(0.26, 0.34), Flora.ELDER, i * 0.03, 5)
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
	canopy(crown, at(1), height * 0.36, Flora.ELDER, 0.25, 6)
	Kit.sway(crown, "Canopy", at(0.6), 0.5)
	crown:SetAttribute("Leaf", Flora.ELDER.light)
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
