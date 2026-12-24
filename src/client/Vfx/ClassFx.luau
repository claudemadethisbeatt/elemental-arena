--!strict
--[[
	What the Volt Herald, the Rime Warden and the Dawn Templar draw and sound like where the Inferno Brawler draws fire:
	their swings, blows, dashes, three abilities, landings, Awakenings and knockout bursts. Every function says whether it
	drew: false for the Brawler and for anyone without shapes of their own, and the caller then plays the library's
	(InfernoVfx, InfernoMoves) INSTEAD, never as well: a class is not the Brawler with something on top.

	All of it is Vfx/FxParts, in the fighter's own colours and at the opacity the viewer chose for other people's effects.
	It shows; the server decided. Shapes follow the reach of the ability the server casts (Config/ClassKits, the awakened
	form while Awakened), so what is seen is what is hit.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AbilitiesConfig = require(ReplicatedStorage.Shared.Config.Abilities)
local Afterimage = require("./Afterimage")
local BeamFx = require("./BeamFx")
local ClassVoice = require("../Audio/ClassVoice")
local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local FloorFx = require("./FloorFx")
local FxParts = require("./FxParts")
local FxTint = require("./FxTint")
local OwnerLook = require("./OwnerLook")
local Quality = require("../World/Quality")
local SfxConfig = require("../Audio/SfxConfig")
local SfxController = require("../Audio/SfxController")
local StylesConfig = require(ReplicatedStorage.Shared.Config.Styles)

type Ink = { core: Color3, glow: Color3, accent: Color3, alpha: number }
type Draw = {
	swing: (root: CFrame, stage: number, ink: Ink) -> (),
	dash: (root: CFrame, way: Vector3, ink: Ink) -> (),
	abilities: { (root: CFrame, ink: Ink, def: AbilitiesConfig.AbilityDef) -> () },
	landing: (at: Vector3, ink: Ink) -> (),
	awaken: (at: Vector3, ink: Ink) -> (),
	-- a blow landed: `stage` 1 to 4, `way` from the attacker to the one hit
	hit: (at: Vector3, ink: Ink, stage: number, way: Vector3) -> (),
	wisp: (at: Vector3, ink: Ink) -> (), -- the meter building
}

local ClassFx = {}

local UP = Vector3.yAxis
local FEET = Vector3.new(0, -2.8, 0)

local function jitter(reach: number): Vector3
	return Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 2 * reach
end

-- A bolt: a broken line of bars with a pale core. With fuller effects a violet corona is round it, and a branch leaves it.
local function bolt(
	a: Vector3,
	b: Vector3,
	ink: Ink,
	thick: number,
	bends: number,
	ms: number,
	waitMs: number?
)
	local from = a
	local wild = (b - a).Magnitude * 0.09
	local level = Quality.preset.layers
	for i = 1, bends do
		local to = if i == bends then b else a:Lerp(b, i / bends) + jitter(wild)
		FxParts.bar(from, to, thick, ink.glow, ms, ink.alpha, waitMs)
		if level >= 3 then
			BeamFx.show({
				from = from,
				to = to,
				color = ink.accent,
				width = 0.5 + thick * 4,
				alpha = 1 - 0.32 * (1 - ink.alpha),
				ms = ms * 1.15,
				waitMs = waitMs,
			})
		end
		if level >= 2 and bends >= 5 and i == math.ceil(bends / 2) then
			local fork = to + (b - a) * 0.22 + jitter(wild * 2.4)
			FxParts.bar(to, fork, thick * 0.5, ink.glow, ms * 0.8, ink.alpha, waitMs)
		end
		if i % 2 == 1 then
			FxParts.bar(from, to, thick * 0.4, ink.core, ms, 0, waitMs)
		end
		from = to
	end
end

-- A shard of ice that stands up out of the ground, or flies.
local function shard(
	at: Vector3,
	lean: Vector3,
	height: number,
	width: number,
	ink: Ink,
	ms: number,
	waitMs: number?
)
	local top = at + (UP + lean) * height
	local frame = CFrame.lookAt((at + top) / 2, top)
	FxParts.show({
		shape = "Block",
		color = ink.glow,
		from = frame * CFrame.new(0, 0, height * 0.5) * CFrame.Angles(0, 0, 0.7),
		to = frame * CFrame.Angles(0, 0, 0.7),
		size = Vector3.new(width, width, height),
		grow = Vector3.new(width * 0.5, width * 0.5, height * 1.05),
		alpha = 0.25 + ink.alpha,
		ms = ms,
		waitMs = waitMs,
		material = Enum.Material.Glass,
	})
end

-- A crescent swept through the air in front of a body, `tilt` radians out of level.
local function crescent(
	root: CFrame,
	radius: number,
	from: number,
	to: number,
	tilt: number,
	ink: Ink,
	thick: number,
	ms: number
)
	local pieces = 9
	local plane = root * CFrame.Angles(0, 0, tilt)
	local last: Vector3? = nil
	for i = 0, pieces do
		local angle = from + (to - from) * i / pieces
		local at = (plane * CFrame.new(math.sin(angle) * radius, 0, -math.cos(angle) * radius)).Position
		if last then
			local swell = math.sin(i / pieces * math.pi)
			FxParts.bar(last, at, thick * (0.35 + swell), ink.glow, ms, ink.alpha, i * 9)
			FxParts.bar(last, at, thick * 0.3 * (0.35 + swell), ink.core, ms * 0.8, 0, i * 9)
		end
		last = at
	end
end

local KITS: { [string]: Draw } = {}

KITS.VoltHerald = {
	swing = function(root, stage, ink)
		local hand = (root * CFrame.new(if stage % 2 == 1 then -0.8 else 0.8, 0.8, -1.4)).Position
		local count = if stage == 4 then 3 else 1
		for _ = 1, count do
			local to = (root * CFrame.new(0, 0.4, -6)).Position
				+ jitter(if stage == 4 then 2 else 0.8)
			bolt(hand, to, ink, if stage == 4 then 0.26 else 0.16, 4, 130)
		end
		if stage == 4 then
			local at = (root * CFrame.new(0, 0, -4.5)).Position
			bolt(at + UP * 14, at + FEET, ink, 0.5, 7, 180, 60)
			FloorFx.fork(at + FEET, 5, ink.glow, 260, 0.4, 60)
		end
	end,
	dash = function(root, way, ink)
		local from = root.Position
		for i = -1, 1 do
			local side = root.RightVector * i * 0.9 + UP * (i * 0.5)
			bolt(from + side, from + side - way * 7, ink, 0.18, 5, 200, 30 * (i + 1))
		end
	end,
	abilities = {
		function(root, ink, def) -- Arc Lash: down the lane, forking as it goes
			local from = (root * CFrame.new(0.9, 0.8, -1)).Position
			local tip = (root * CFrame.new(0, -0.2, -def.rangeStuds)).Position
			local wait_ = def.castSeconds * 1000
			for i = 1, 3 do
				bolt(
					from,
					tip + jitter(def.widthStuds * 0.3),
					ink,
					0.34 - i * 0.07,
					8,
					200,
					wait_ + i * 22
				)
			end
			for i = 1, 4 do
				local at = from:Lerp(tip, i / 5)
				bolt(at, at + jitter(3), ink, 0.12, 3, 150, wait_ + i * 25)
			end
		end,
		function(root, ink, def) -- Skybolt Step: the body becomes the line
			local to = (root * CFrame.new(0, 0, -(def.lungeStuds or 15))).Position
			for i = 1, 4 do
				bolt(root.Position + jitter(1.2), to + jitter(1.2), ink, 0.3, 9, 240, i * 30)
			end
			bolt(to + UP * 26, to + FEET, ink, 0.7, 9, 220, def.castSeconds * 1000)
			FloorFx.fork(to + FEET, 6, ink.accent, 320, 0.3, def.castSeconds * 1000)
		end,
		function(root, ink, def) -- Thunder Bell: one toll
			local wait_ = def.castSeconds * 1000
			local at = (root * CFrame.new(0, 0, -def.rangeStuds * 0.5)).Position
			for i = 1, 3 do
				FloorFx.fork(
					at + FEET + UP * (i * 0.6),
					def.widthStuds * 0.35 * i,
					ink.glow,
					300,
					0.4,
					wait_ + i * 55
				)
			end
			for i = 1, 6 do
				local angle = i / 6 * math.pi * 2
				local rim = at
					+ Vector3.new(math.cos(angle), 0, math.sin(angle)) * def.widthStuds * 0.5
					+ FEET
				bolt(rim + UP * 16, rim, ink, 0.36, 7, 200, wait_ + i * 18)
			end
		end,
	},
	landing = function(at, ink) -- two points, and static running over the stone
		for _, side in { -1.2, 1.2 } do
			bolt(at + Vector3.new(side, 40, 0), at + Vector3.new(side, 0, 0), ink, 0.8, 10, 240)
		end
		for i = 1, 9 do
			local angle = i / 9 * math.pi * 2 + math.random()
			local way = Vector3.new(math.cos(angle), 0, math.sin(angle))
			bolt(
				at + way,
				at + way * (6 + math.random() * 5) + UP * 0.1,
				ink,
				0.16,
				5,
				380,
				40 + i * 24
			)
		end
	end,
	awaken = function(at, ink) -- the ground jumps; the storm itself is Vfx/UltShows
		for i = 1, 6 do
			local angle = i / 6 * math.pi * 2
			local rim = at + Vector3.new(math.cos(angle), 0, math.sin(angle)) * 7
			bolt(rim, at + UP * 3, ink, 0.22, 5, 240, i * 60)
		end
		FloorFx.fork(at, 9, ink.accent, 420, 0.5)
	end,
	hit = function(at, ink, stage, way)
		-- it goes in at the front and comes out of the back
		local heavy = stage == 4
		for i = 1, if heavy then 4 else 2 do
			bolt(
				at - way * 1.2,
				at + way * (3 + i) + jitter(1.4),
				ink,
				if heavy then 0.26 else 0.15,
				4,
				130,
				i * 18
			)
		end
		FxParts.show({
			shape = "Block",
			color = ink.core,
			from = CFrame.new(at) * CFrame.Angles(0.6, 0.6, 0.6),
			size = Vector3.one * (if heavy then 1.6 else 0.9),
			grow = Vector3.one * 0.1,
			alpha = 0.05,
			ms = 110,
		})
		if heavy then
			for i = 1, 5 do
				local angle = i / 5 * math.pi * 2
				local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
				bolt(at + FEET, at + FEET + out * 6, ink, 0.16, 5, 260, 40 + i * 15)
			end
		end
	end,
	wisp = function(at, ink)
		bolt(at + jitter(1.6), at + jitter(1.6), ink, 0.08, 3, 120)
	end,
}

KITS.RimeWarden = {
	swing = function(root, stage, ink)
		local reach = if stage == 4 then 8 else 6
		local tip = (root * CFrame.new(0, 0.6, -reach)).Position
		local hand = (root * CFrame.new(if stage % 2 == 1 then -0.6 else 0.6, 0.7, -1.6)).Position
		FxParts.bar(hand, tip, if stage == 4 then 0.5 else 0.28, ink.core, 220, 0.25 + ink.alpha)
		for i = 1, if stage == 4 then 5 else 2 do
			local at = hand:Lerp(tip, 0.5 + i * 0.1)
			FxParts.show({
				shape = "Wedge",
				color = ink.glow,
				from = CFrame.new(at) * CFrame.Angles(i, i * 2, 0),
				to = CFrame.new(at + jitter(1.8) - UP * 1.5) * CFrame.Angles(i * 3, i, 2),
				size = Vector3.one * 0.35,
				alpha = 0.2 + ink.alpha,
				ms = 420,
				ease = "in",
				material = Enum.Material.Glass,
			})
		end
	end,
	dash = function(root, way, ink)
		local feet = root.Position + FEET
		for i = 1, 4 do
			local at = feet - way * (i * 1.7)
			FxParts.show({
				shape = "Block",
				color = ink.glow,
				from = CFrame.lookAt(at, at + way),
				size = Vector3.new(1.6 - i * 0.2, 0.08, 2),
				alpha = 0.3 + ink.alpha,
				ms = 700,
				material = Enum.Material.Glass,
			})
		end
	end,
	abilities = {
		function(root, ink, def) -- Frost Fang: three teeth
			for i = 1, 3 do
				local at = (root * CFrame.new(
					(i - 2) * 1.5,
					-3,
					-def.rangeStuds * (0.35 + i % 2 * 0.3)
				)).Position
				shard(
					at,
					root.LookVector * 0.35,
					5.5 - i % 2,
					1.1,
					ink,
					520,
					def.castSeconds * 1000 + i * 35
				)
			end
			FloorFx.frost(
				(root * CFrame.new(0, -2.8, -4)).Position,
				4,
				ink.core,
				340,
				0.4,
				def.castSeconds * 1000
			)
		end,
		function(root, ink, def) -- Glacial Lance: the flight, at the speed the server flies it
			local from = root * CFrame.new(0.6, 0.6, -2)
			local ms = def.rangeStuds / (def.speedStudsPerSecond or 95) * 1000
			for i, look in { { ink.glow, 1, 0.2 }, { ink.core, 0.45, 0 } } :: { { any } } do
				FxParts.show({
					shape = "Block",
					color = look[1],
					from = from * CFrame.Angles(0, 0, 0.78),
					to = from * CFrame.new(0, 0, -def.rangeStuds) * CFrame.Angles(0, 0, 5),
					size = Vector3.new(look[2], look[2], 7 + i),
					alpha = look[3] + ink.alpha,
					ms = ms,
					waitMs = def.castSeconds * 1000,
					ease = "line",
					material = if i == 1 then Enum.Material.Glass else Enum.Material.Neon,
				})
			end
		end,
		function(root, ink, def) -- Shatter Nova: a crown of ice, breaking outward
			local wait_ = def.castSeconds * 1000
			local feet = root.Position + FEET
			for i = 1, 11 do
				local angle = i / 11 * math.pi * 2
				local way = Vector3.new(math.cos(angle), 0, math.sin(angle))
				shard(
					feet + way * def.rangeStuds * 0.55,
					way * 0.9,
					5,
					1,
					ink,
					560,
					wait_ + i % 3 * 30
				)
			end
			FloorFx.frost(feet, def.rangeStuds, ink.glow, 420, 0.3, wait_)
			FloorFx.frost(feet + UP * 0.4, def.rangeStuds * 0.7, ink.core, 520, 0.5, wait_ + 60)
		end,
	},
	landing = function(at, ink) -- both feet, a rim of frost, and a breath of cold
		FloorFx.frost(at, 13, ink.glow, 620, 0.35)
		FloorFx.frost(at + UP * 0.1, 8, ink.core, 460, 0.5, 60)
		for i = 1, 8 do
			local angle = i / 8 * math.pi * 2
			local way = Vector3.new(math.cos(angle), 0, math.sin(angle))
			shard(at + way * 4.5, way * 0.7, 2.6, 0.6, ink, 700, i * 12)
		end
		for i = 1, 5 do
			FxParts.show({
				shape = "Ball",
				color = ink.core,
				from = CFrame.new(at + jitter(2)),
				to = CFrame.new(at + jitter(5) + UP * 2.5),
				size = Vector3.one * 2,
				grow = Vector3.one * 5.5,
				alpha = 0.82,
				ms = 900,
				waitMs = i * 30,
				material = Enum.Material.SmoothPlastic,
			})
		end
	end,
	awaken = function(at, ink) -- frost on the floor and nothing else: the ice comes later (Vfx/UltShows)
		FloorFx.frost(at, 6, ink.core, 1200, 0.5)
		FloorFx.frost(at + UP * 0.05, 11, ink.glow, 1800, 0.65, 160)
	end,
	hit = function(at, ink, stage, way)
		-- a pane breaks: splinters fall, they do not fly
		local heavy = stage == 4
		for i = 1, if heavy then 9 else 4 do
			FxParts.show({
				shape = "Wedge",
				color = if i % 3 == 0 then ink.core else ink.glow,
				from = CFrame.new(at + jitter(0.5)) * CFrame.Angles(i, i * 2, 0),
				to = CFrame.new(at + way * 1.6 + jitter(1.8) - UP * 2.6)
					* CFrame.Angles(i * 4, i, 3),
				size = Vector3.one * (if heavy then 0.7 else 0.45),
				alpha = 0.12 + ink.alpha,
				ms = 480 + i * 20,
				ease = "in",
				material = Enum.Material.Glass,
			})
		end
		-- and for a moment ice stands where the blow stopped
		local side = way:Cross(UP)
		for i = -1, 1 do
			shard(
				at + FEET + side * i * 1.2 + way * 0.8,
				way * 0.3,
				if heavy then 4.2 else 2,
				0.5,
				ink,
				420,
				i * i * 25
			)
		end
	end,
	wisp = function(at, ink)
		local from = at + jitter(1.6) + UP
		FxParts.show({
			shape = "Wedge",
			color = ink.core,
			from = CFrame.new(from),
			to = CFrame.new(from - UP * 2.4) * CFrame.Angles(1, 2, 0),
			size = Vector3.one * 0.18,
			alpha = 0.3 + ink.alpha,
			ms = 900,
			ease = "line",
			material = Enum.Material.Glass,
		})
	end,
}

KITS.DawnTemplar = {
	swing = function(root, stage, ink)
		local reach = if stage == 4 then 7.5 else 6
		if stage == 3 then
			crescent(root * CFrame.Angles(0, 0, 0), reach, -1.3, 0.7, math.pi / 2, ink, 0.5, 200)
		else
			local way = if stage == 2 then -1 else 1
			crescent(
				root,
				reach,
				1.25 * way,
				-1.25 * way,
				0.18 * way,
				ink,
				if stage == 4 then 0.8 else 0.5,
				210
			)
		end
		if stage == 4 then
			FloorFx.rosette((root * CFrame.new(0, -2.8, -4)).Position, 6, ink.glow, 320, 0.4, 60)
		end
	end,
	dash = function(root, way, ink)
		for i = 1, 3 do
			local at = root.Position - way * (i * 1.8)
			FxParts.show({
				shape = "Cylinder",
				color = ink.glow,
				from = CFrame.lookAt(at, at + way) * CFrame.Angles(0, math.pi / 2, 0),
				size = Vector3.new(0.15, 5, 5),
				grow = Vector3.new(0.05, 7, 7),
				alpha = 0.55 + ink.alpha,
				ms = 260,
				waitMs = i * 25,
			})
		end
	end,
	abilities = {
		function(root, ink, def) -- Dawn Cleave: the arc leaves the blade
			local wait_ = def.castSeconds * 1000
			for i = 0, 2 do
				local ahead = root * CFrame.new(0, 0, -i * def.rangeStuds * 0.3)
				task.delay(
					(wait_ + i * 45) / 1000,
					crescent,
					ahead,
					5,
					1.1,
					-1.1,
					0.25,
					ink,
					0.8 - i * 0.15,
					220
				)
			end
		end,
		function(root, ink, def) -- Sun Charge: a disc of light carried in front
			local to = root * CFrame.new(0, 0, -(def.lungeStuds or 11) - 2)
			FxParts.show({
				shape = "Cylinder",
				color = ink.glow,
				from = root * CFrame.new(0, 0.3, -2.2) * CFrame.Angles(0, math.pi / 2, 0),
				to = to * CFrame.Angles(0, math.pi / 2, 0),
				size = Vector3.new(0.3, 4.5, 4.5),
				grow = Vector3.new(0.2, 7, 7),
				alpha = 0.25 + ink.alpha,
				ms = def.castSeconds * 1000 + 120,
			})
			FloorFx.rosette(to.Position + FEET, 7, ink.core, 360, 0.3, def.castSeconds * 1000)
			crescent(to, 4, 1.4, -1.4, 0, ink, 0.7, 260)
		end,
		function(root, ink, def) -- Daybreak Pillar: where it falls, first a mark, then the light
			local wait_ = def.castSeconds * 1000
			local at = (root * CFrame.new(0, -2.8, -def.rangeStuds * 0.6)).Position
			FloorFx.rosette(at, def.widthStuds * 0.6, ink.accent, wait_, 0.6)
			FxParts.pillar(at, 46, def.widthStuds, ink.glow, 520, 0.35, wait_)
			FxParts.pillar(at, 46, def.widthStuds * 0.45, ink.core, 420, 0.05, wait_)
			FloorFx.rosette(at, def.widthStuds * 1.4, ink.core, 460, 0.3, wait_)
		end,
	},
	landing = function(at, ink) -- a warm ring, and a halo that rings once above
		FxParts.pillar(at, 70, 5, ink.glow, 620, 0.45)
		FloorFx.rosette(at, 15, ink.glow, 700, 0.3)
		FloorFx.rosette(at + UP * 0.1, 9, ink.core, 520, 0.25, 70)
		FxParts.show({
			shape = "Cylinder",
			color = ink.core,
			from = CFrame.new(at + UP * 6) * CFrame.Angles(0, 0, math.pi / 2),
			size = Vector3.new(0.12, 2, 2),
			grow = Vector3.new(0.04, 6.5, 6.5),
			alpha = 0.4,
			ms = 900,
			waitMs = 160,
		})
	end,
	awaken = function(at, ink) -- a circle drawn round the vigil (the sun is Vfx/UltShows')
		for i = 1, 3 do
			FloorFx.rosette(
				at + UP * 0.1,
				3 + i * 2.4,
				if i == 2 then ink.core else ink.glow,
				900,
				0.5,
				i * 180
			)
		end
	end,
	hit = function(at, ink, stage, way)
		-- the cut itself, one clean line across the body, and light through it
		local heavy = stage == 4
		local side = way:Cross(UP)
		local tilt = if stage % 2 == 0 then -0.5 else 0.5
		local long = if heavy then 5 else 3
		local a, b = at - side * long - UP * tilt * 2, at + side * long + UP * tilt * 2
		FxParts.bar(a, b, if heavy then 0.5 else 0.3, ink.core, 200, 0)
		FxParts.bar(a, b, if heavy then 1.3 else 0.7, ink.glow, 260, 0.55 + ink.alpha * 0.4)
		if heavy then
			FxParts.show({
				shape = "Cylinder",
				color = ink.glow,
				from = CFrame.lookAt(at, at + way) * CFrame.Angles(0, math.pi / 2, 0),
				size = Vector3.new(0.2, 1, 1),
				grow = Vector3.new(0.05, 9, 9),
				alpha = 0.5 + ink.alpha * 0.4,
				ms = 300,
			})
		end
	end,
	wisp = function(at, ink)
		local from = at + jitter(1.8)
		FxParts.show({
			shape = "Ball",
			color = ink.glow,
			from = CFrame.new(from),
			to = CFrame.new(from + UP * 1.6),
			size = Vector3.one * 0.12,
			grow = Vector3.one * 0.26,
			alpha = 0.2 + ink.alpha,
			ms = 1100,
			ease = "line",
		})
	end,
}

local function inkOf(character: Model): (Draw?, Ink)
	local player = Players:GetPlayerFromCharacter(character)
	local tint = FxTint.forPlayer(player)
	local look = OwnerLook.of(character)
	return KITS[OwnerLook.classOf(character) or ""],
		{
			core = tint.core,
			glow = tint.glow,
			accent = tint.accent,
			alpha = math.clamp(1 - look.opacity, 0, 0.8),
		}
end

local function rootOf(character: Model): BasePart?
	local root = character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

function ClassFx.has(character: Model): boolean
	return KITS[OwnerLook.classOf(character) or ""] ~= nil
end

-- The voice of a fighter's class for a general cue: from the part of the body that makes it, or from `at` for a blow, which
-- sounds where it lands.
local function say(character: Model, cue: string, at: Vector3?)
	local voice = OwnerLook.of(character).cue(cue)
	if at then
		SfxController.playAtPosition(voice, at, { owner = character })
	else
		SfxController.at(character, SfxConfig.LIMBS[cue], voice)
	end
end

local function level(root: BasePart): CFrame
	-- along the ground: a body on a slope still strikes level
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	return if look.Magnitude > 0.1
		then CFrame.lookAt(root.Position, root.Position + look)
		else root.CFrame
end

-- The Volt Herald is not always quite where he is.
local function flicker(character: Model, ink: Ink)
	if OwnerLook.classOf(character) == "VoltHerald" then
		Afterimage.glitch(character, ink.glow, ink.core)
	end
end

function ClassFx.swing(character: Model, stage: number): boolean
	local kit, ink = inkOf(character)
	local root = rootOf(character)
	if not (kit and root) then
		return false
	end
	local which = math.clamp(math.floor(stage), 1, 4)
	kit.swing(root.CFrame, which, ink)
	if which == 4 then
		flicker(character, ink)
	end
	say(character, "MeleeWhoosh" .. which)
	return true
end

function ClassFx.dash(character: Model, way: Vector3): boolean
	local kit, ink = inkOf(character)
	local root = rootOf(character)
	if not (kit and root) or way.Magnitude < 0.1 then
		return false
	end
	kit.dash(root.CFrame, way.Unit, ink)
	flicker(character, ink)
	say(character, "DashBurst")
	return true
end

-- The wind-up and release of the ability in `slot` of the fighter's own kit; its awakened form when `awake`.
function ClassFx.ability(character: Model, slot: number, awake: boolean?): boolean
	local class = OwnerLook.classOf(character)
	local kit, ink = inkOf(character)
	local root = rootOf(character)
	local draw = if kit then kit.abilities[slot] else nil
	local style = if class and Classes[class] then Classes[class].style else nil
	local id = if style then StylesConfig.defs[style].loadout[slot] else nil
	if not (draw and root and id) then
		return false
	end
	local def = (if awake then AbilitiesConfig.awakened[id] else nil) or AbilitiesConfig.defs[id]
	draw(level(root), ink, def)
	say(character, ClassVoice.CASTS[slot])
	return true
end

function ClassFx.landing(character: Model, at: Vector3): boolean
	local kit, ink = inkOf(character)
	if not kit then
		return false
	end
	kit.landing(at, ink)
	return true
end

function ClassFx.awaken(character: Model): boolean
	local kit, ink = inkOf(character)
	local root = rootOf(character)
	if not (kit and root) then
		return false
	end
	kit.awaken(root.Position + FEET, ink)
	return true
end

-- A small sign that the Awakening is building.
function ClassFx.wisp(character: Model): boolean
	local kit, ink = inkOf(character)
	local root = rootOf(character)
	if not (kit and root) then
		return false
	end
	kit.wisp(root.Position, ink)
	return true
end

-- A blow of this attacker landed at `at`: `stage` of the combo it was (4 for the heaviest), or an ability's.
function ClassFx.hit(attacker: Model, at: Vector3, stage: number, ability: boolean): boolean
	local kit, ink = inkOf(attacker)
	if not kit then
		return false
	end
	local root = rootOf(attacker)
	local gap = if root then (at - root.Position) * Vector3.new(1, 0, 1) else Vector3.zero
	local way = if gap.Magnitude > 0.1
		then gap.Unit
		elseif root then root.CFrame.LookVector
		else Vector3.xAxis
	kit.hit(at, ink, if ability then 4 else math.clamp(math.floor(stage), 1, 4), way)
	say(attacker, if ability or stage >= 4 then "HitConfirmHeavy" else "HitConfirm", at)
	return true
end

-- The bursts a knockout can end in (Config/Cosmetics `bursts`), in the winner's colours.
local BURSTS: { [string]: (at: Vector3, ink: Ink) -> () } = {
	Embers = function(at, ink)
		for i = 1, 12 do
			local angle = i / 12 * math.pi * 2
			local way = Vector3.new(math.cos(angle), 0.9, math.sin(angle))
			FxParts.show({
				shape = "Block",
				color = if i % 3 == 0 then ink.core else ink.glow,
				from = CFrame.new(at) * CFrame.Angles(i, i, i),
				to = CFrame.new(at + way * (5 + i % 4)) * CFrame.Angles(i * 3, i, 0),
				size = Vector3.one * 0.7,
				grow = Vector3.one * 0.1,
				ms = 620,
				waitMs = i % 4 * 20,
			})
		end
	end,
	Lightning = function(at, ink)
		for i = 1, 3 do
			bolt(at + UP * 48 + jitter(3), at, ink, 0.9 - i * 0.2, 12, 300, i * 50)
		end
		FxParts.pillar(at, 60, 4, ink.core, 420, 0.4)
	end,
	Fracture = function(at, ink)
		for i = 1, 9 do
			local angle = i / 9 * math.pi * 2
			local way = Vector3.new(math.cos(angle), 0, math.sin(angle))
			shard(at + way * 1.5, way * 0.8, 4.5, 0.9, ink, 800, i % 3 * 25)
		end
	end,
	Sunfall = function(at, ink)
		FxParts.pillar(at, 70, 8, ink.glow, 700, 0.4)
		for i = 1, 3 do
			FloorFx.rosette(at + UP * (i * 0.2), 4 + i * 3.5, ink.core, 520, 0.35, i * 70)
		end
	end,
	-- a handful of stars, one after another, each with its spark on the ground
	Starfall = function(at, ink)
		for i = 1, 7 do
			local angle = i / 7 * math.pi * 2
			local foot = at + Vector3.new(math.cos(angle), 0, math.sin(angle)) * (2 + i % 3 * 1.8)
			local from = foot + UP * 26 + Vector3.new(6, 0, 3)
			FxParts.bar(from, foot, 0.16, ink.glow, 260, 0.1, i * 60)
			FxParts.show({
				shape = "Block",
				color = ink.core,
				from = CFrame.new(foot + UP * 0.4) * CFrame.Angles(0, i, math.pi / 4),
				to = CFrame.new(foot + UP * 2.4) * CFrame.Angles(0, i + 3, math.pi / 4),
				size = Vector3.one * 0.7,
				grow = Vector3.one * 0.08,
				ms = 560,
				waitMs = i * 60 + 200,
			})
		end
	end,
}

function ClassFx.knockout(at: Vector3, burst: string, winner: Player?)
	local tint = FxTint.forPlayer(winner)
	local draw = BURSTS[burst]
	if draw then
		draw(at, { core = tint.core, glow = tint.glow, accent = tint.accent, alpha = 0 })
	end
end

ClassFx.BURSTS = BURSTS

return ClassFx
