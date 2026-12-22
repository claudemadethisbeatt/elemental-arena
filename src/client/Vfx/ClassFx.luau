--!strict
--[[
	What the Volt Herald, the Rime Warden and the Dawn Templar draw where the Inferno Brawler draws fire: their swings,
	dashes, three abilities, landings, Awakenings and knockout bursts. Every function says whether it drew: false for the
	Brawler and for anyone without shapes of their own, and the caller then plays the library's (InfernoMoves).

	All of it is Vfx/FxParts, in the fighter's own colours and at the opacity the viewer chose for other people's effects.
	It shows; the server decided. Shapes follow the ability's reach in Config/ClassKits, so what is seen is what is hit.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AbilitiesConfig = require(ReplicatedStorage.Shared.Config.Abilities)
local FxParts = require("./FxParts")
local FxTint = require("./FxTint")
local OwnerLook = require("./OwnerLook")

type Ink = { core: Color3, glow: Color3, accent: Color3, alpha: number }
type Draw = {
	swing: (root: CFrame, stage: number, ink: Ink) -> (),
	dash: (root: CFrame, way: Vector3, ink: Ink) -> (),
	abilities: { (root: CFrame, ink: Ink) -> () },
	landing: (at: Vector3, ink: Ink) -> (),
	awaken: (at: Vector3, ink: Ink) -> (),
	hit: (at: Vector3, ink: Ink) -> (),
}

local ClassFx = {}

local UP = Vector3.yAxis
local FEET = Vector3.new(0, -2.8, 0)

local function jitter(reach: number): Vector3
	return Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 2 * reach
end

-- A bolt: a broken line of bars with a pale core.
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
	for i = 1, bends do
		local to = if i == bends then b else a:Lerp(b, i / bends) + jitter(wild)
		FxParts.bar(from, to, thick, ink.glow, ms, ink.alpha, waitMs)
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
			FxParts.ring(at + FEET, 5, ink.glow, 260, 0.4, 60)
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
		function(root, ink) -- Arc Lash: down the lane, forking as it goes
			local def = AbilitiesConfig.defs.ArcLash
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
		function(root, ink) -- Skybolt Step: the body becomes the line
			local def = AbilitiesConfig.defs.SkyboltStep
			local to = (root * CFrame.new(0, 0, -(def.lungeStuds or 15))).Position
			for i = 1, 4 do
				bolt(root.Position + jitter(1.2), to + jitter(1.2), ink, 0.3, 9, 240, i * 30)
			end
			bolt(to + UP * 26, to + FEET, ink, 0.7, 9, 220, def.castSeconds * 1000)
			FxParts.ring(to + FEET, 6, ink.accent, 320, 0.3, def.castSeconds * 1000)
		end,
		function(root, ink) -- Thunder Bell: one toll
			local def = AbilitiesConfig.defs.ThunderBell
			local wait_ = def.castSeconds * 1000
			local at = (root * CFrame.new(0, 0, -def.rangeStuds * 0.5)).Position
			for i = 1, 3 do
				FxParts.ring(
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
	awaken = function(at, ink)
		for i = 1, 8 do
			local angle = i / 8 * math.pi * 2
			local rim = at + Vector3.new(math.cos(angle), 0, math.sin(angle)) * 9
			bolt(rim + UP * 34, rim, ink, 0.6, 9, 320, i * 45)
			bolt(rim, at + UP * 3, ink, 0.22, 5, 260, i * 45 + 60)
		end
		FxParts.pillar(at, 60, 3, ink.core, 700, 0.35)
		FxParts.ring(at, 18, ink.accent, 700, 0.35)
	end,
	hit = function(at, ink)
		for _ = 1, 3 do
			bolt(at, at + jitter(3.4), ink, 0.14, 3, 140)
		end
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
		function(root, ink) -- Frost Fang: three teeth
			local def = AbilitiesConfig.defs.FrostFang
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
			FxParts.ring(
				(root * CFrame.new(0, -2.8, -4)).Position,
				4,
				ink.core,
				340,
				0.4,
				def.castSeconds * 1000
			)
		end,
		function(root, ink) -- Glacial Lance: the flight, at the speed the server flies it
			local def = AbilitiesConfig.defs.GlacialLance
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
		function(root, ink) -- Shatter Nova: a crown of ice, breaking outward
			local def = AbilitiesConfig.defs.ShatterNova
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
			FxParts.ring(feet, def.rangeStuds, ink.glow, 420, 0.3, wait_)
			FxParts.ring(feet + UP * 0.4, def.rangeStuds * 0.7, ink.core, 520, 0.5, wait_ + 60)
		end,
	},
	landing = function(at, ink) -- both feet, a rim of frost, and a breath of cold
		FxParts.ring(at, 13, ink.glow, 620, 0.35)
		FxParts.ring(at + UP * 0.1, 8, ink.core, 460, 0.5, 60)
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
	awaken = function(at, ink)
		for ring = 1, 3 do
			local count = 6 + ring * 3
			for i = 1, count do
				local angle = i / count * math.pi * 2 + ring
				local way = Vector3.new(math.cos(angle), 0, math.sin(angle))
				shard(at + way * ring * 3.6, way * 0.35, 9 - ring * 1.6, 1.2, ink, 1000, ring * 110)
			end
			FxParts.ring(at, ring * 7, ink.glow, 640, 0.35, ring * 110)
		end
		FxParts.pillar(at, 50, 4, ink.core, 900, 0.5)
	end,
	hit = function(at, ink)
		for i = 1, 3 do
			FxParts.show({
				shape = "Wedge",
				color = ink.glow,
				from = CFrame.new(at) * CFrame.Angles(i, i * 2, 0),
				to = CFrame.new(at + jitter(3) - UP) * CFrame.Angles(i * 4, i, 3),
				size = Vector3.one * 0.5,
				alpha = 0.15 + ink.alpha,
				ms = 380,
				material = Enum.Material.Glass,
			})
		end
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
			FxParts.ring((root * CFrame.new(0, -2.8, -4)).Position, 6, ink.glow, 320, 0.4, 60)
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
		function(root, ink) -- Dawn Cleave: the arc leaves the blade
			local def = AbilitiesConfig.defs.DawnCleave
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
		function(root, ink) -- Sun Charge: a disc of light carried in front
			local def = AbilitiesConfig.defs.SunCharge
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
			FxParts.ring(to.Position + FEET, 7, ink.core, 360, 0.3, def.castSeconds * 1000)
			crescent(to, 4, 1.4, -1.4, 0, ink, 0.7, 260)
		end,
		function(root, ink) -- Daybreak Pillar: where it falls, first a mark, then the light
			local def = AbilitiesConfig.defs.DaybreakPillar
			local wait_ = def.castSeconds * 1000
			local at = (root * CFrame.new(0, -2.8, -def.rangeStuds * 0.6)).Position
			FxParts.ring(at, def.widthStuds * 0.6, ink.accent, wait_, 0.6)
			FxParts.pillar(at, 46, def.widthStuds, ink.glow, 520, 0.35, wait_)
			FxParts.pillar(at, 46, def.widthStuds * 0.45, ink.core, 420, 0.05, wait_)
			FxParts.ring(at, def.widthStuds * 1.4, ink.core, 460, 0.3, wait_)
		end,
	},
	landing = function(at, ink) -- a warm ring, and a halo that rings once above
		FxParts.pillar(at, 70, 5, ink.glow, 620, 0.45)
		FxParts.ring(at, 15, ink.glow, 700, 0.3)
		FxParts.ring(at + UP * 0.1, 9, ink.core, 520, 0.25, 70)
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
	awaken = function(at, ink)
		FxParts.pillar(at, 90, 12, ink.glow, 1100, 0.45)
		FxParts.pillar(at, 90, 5, ink.core, 900, 0.1)
		for i = 1, 4 do
			FxParts.ring(at + UP * (i * 2.4 - 2), 7 + i * 3, ink.glow, 800, 0.4, i * 110)
		end
	end,
	hit = function(at, ink)
		FxParts.show({
			shape = "Ball",
			color = ink.core,
			from = CFrame.new(at),
			size = Vector3.one,
			grow = Vector3.one * 4,
			alpha = 0.3 + ink.alpha,
			ms = 170,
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

function ClassFx.swing(character: Model, stage: number): boolean
	local kit, ink = inkOf(character)
	local root = rootOf(character)
	if not (kit and root) then
		return false
	end
	kit.swing(root.CFrame, math.clamp(math.floor(stage), 1, 4), ink)
	return true
end

function ClassFx.dash(character: Model, way: Vector3): boolean
	local kit, ink = inkOf(character)
	local root = rootOf(character)
	if not (kit and root) or way.Magnitude < 0.1 then
		return false
	end
	kit.dash(root.CFrame, way.Unit, ink)
	return true
end

function ClassFx.ability(character: Model, slot: number): boolean
	local kit, ink = inkOf(character)
	local root = rootOf(character)
	local draw = if kit then kit.abilities[slot] else nil
	if not (draw and root) then
		return false
	end
	-- along the ground: a body on a slope still strikes level
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	local frame = if look.Magnitude > 0.1
		then CFrame.lookAt(root.Position, root.Position + look)
		else root.CFrame
	draw(frame, ink)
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

-- A blow of this attacker landed at `at`.
function ClassFx.hit(attacker: Model, at: Vector3): boolean
	local kit, ink = inkOf(attacker)
	if not kit then
		return false
	end
	kit.hit(at, ink)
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
			FxParts.ring(at + UP * (i * 0.2), 4 + i * 3.5, ink.core, 520, 0.35, i * 70)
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
