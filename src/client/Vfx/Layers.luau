--!strict
--[[
	What makes an ability more than its shapes: the seven beats of an effect, laid round what a class already draws
	(Vfx/ClassFx, Vfx/InfernoMoves, Vfx/UltShows), never instead of it.

	  1 preparation   a ring of tension draws in round the feet            } while the server winds the cast up
	  2 gathering     motes and ribbons are pulled to the hand, which glows }
	  3 activation    a burst along the blow, and its first light
	  4 main effect   the body between the bright core and the last wisps, each element's own
	  5 surroundings  its light on stone and bark; leaves, lanterns and water answer (World/ReactiveEnvironmentClient)
	  6 impact        rings one behind the other, splinters that fly on, and the mark (World/GroundScars)
	  7 dissipation   smoke, mist, static or gold dust over the place, thinning out

	`layers` of the graphics preset says how many of them there are: 0 none, 1 the light, 2 all of them, 3 all of them in
	full. Everything here is a pool's (FxParts, BeamFx, FxLights, FxPool), so it costs the same however long a fight goes on,
	and shows on nobody's terms but the viewer's: other people's are as solid as "Enemy effect opacity" says.

	Pictures only. Times and reach are read from the ability the server casts; nothing here is asked by a rule.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AbilitiesConfig = require(ReplicatedStorage.Shared.Config.Abilities)
local BeamFx = require("./BeamFx")
local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local FxLights = require("./FxLights")
local FxParts = require("./FxParts")
local FxPool = require("../World/FxPool")
local FxTint = require("./FxTint")
local LightningFx = require("./LightningFx")
local OwnerLook = require("./OwnerLook")
local Quality = require("../World/Quality")
local StylesConfig = require(ReplicatedStorage.Shared.Config.Styles)

type Ink = { core: Color3, glow: Color3, accent: Color3, solid: number }
type Craft = {
	spark: string, -- FxPool's kind for what flies
	linger: string, -- and for what stays
	lingerColor: Color3?, -- nil: the class's own glow
	-- the bands of its body, from the hottest inward to the last outward
	bands: (ink: Ink) -> { Color3 },
	-- stage 4, between the hand and the end of its reach
	body: (from: Vector3, to: Vector3, ink: Ink, waitMs: number, full: boolean) -> (),
	-- one small sign over a fresh mark, stage 7
	ember: (at: Vector3, radius: number, ink: Ink) -> (),
}

local Layers = {}

local UP = Vector3.yAxis
local FEET = Vector3.new(0, -2.8, 0)
local GLASS, SMOOTH = Enum.Material.Glass, Enum.Material.SmoothPlastic
local FLAT = CFrame.Angles(0, 0, math.pi / 2)

local function around(angle: number, radius: number): Vector3
	return Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
end

local function jitter(reach: number): Vector3
	return Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 2 * reach
end

-- A transparency as the viewer has this owner's effects drawn.
local function seen(ink: Ink, alpha: number): number
	return 1 - (1 - alpha) * ink.solid
end

local function later(waitMs: number, work: () -> ())
	if waitMs <= 0 then
		work()
	else
		task.delay(waitMs / 1000, work)
	end
end

local WHITE_HOT, GOLD = Color3.fromRGB(255, 250, 232), Color3.fromRGB(255, 196, 74)
local ORANGE, CRIMSON = Color3.fromRGB(255, 116, 30), Color3.fromRGB(168, 24, 28)
local INDIGO = Color3.fromRGB(84, 66, 214)
local SMOKE, COLD = Color3.fromRGB(70, 58, 56), Color3.fromRGB(222, 238, 250)

local CRAFT: { [string]: Craft } = {
	-- four temperatures of flame, one inside the other, and the smoke they end in
	InfernoBrawler = {
		spark = "Cinders",
		linger = "Smoke",
		lingerColor = SMOKE,
		bands = function()
			return { WHITE_HOT, GOLD, ORANGE, CRIMSON }
		end,
		body = function(from, to, ink, waitMs, full)
			local side = (to - from):Cross(UP)
			local across = if side.Magnitude > 0.1 then side.Unit else Vector3.xAxis
			for i, color in { WHITE_HOT, GOLD, ORANGE, CRIMSON } do
				local wide = 0.5 + i * 0.75
				BeamFx.show({
					from = from,
					to = from:Lerp(to, 0.62 + i * 0.12) + UP * (i * 0.25),
					color = color,
					tail = if i < 4 then ORANGE else CRIMSON,
					width = wide * 0.5,
					widthEnd = wide,
					alpha = seen(ink, 0.12 + i * 0.17),
					ms = 240 + i * 70,
					waitMs = waitMs + i * 14,
					bow = across * ((i % 2 * 2 - 1) * 0.35 * i) + UP * 0.4 * i,
					draw = "out",
				})
			end
			later(waitMs + 60, function()
				FxPool.burst("Shimmer", from:Lerp(to, 0.6), if full then 6 else 3, ORANGE) -- the air over it shakes
			end)
		end,
		ember = function(at, radius)
			local place = at + around(math.random() * 6.28, radius * math.random())
			FxPool.burst("Cinders", place, 3)
			FxPool.burst("Smoke", place, 1, SMOKE)
		end,
	},
	-- the arcs are the class's own; round them a corona, and branches into the ground
	VoltHerald = {
		spark = "Static",
		linger = "Static",
		bands = function(ink)
			return { ink.core, ink.glow, ink.accent, INDIGO }
		end,
		body = function(from, to, ink, waitMs, full)
			BeamFx.show({
				from = from,
				to = to,
				color = ink.accent,
				tail = INDIGO,
				width = 1.6,
				widthEnd = 3.4,
				alpha = seen(ink, 0.62),
				ms = 260,
				waitMs = waitMs,
			})
			later(waitMs, function()
				for i = 1, if full then 4 else 2 do
					local high = from:Lerp(to, 0.2 + i * 0.18)
					local foot = Vector3.new(high.X, from.Y - 3.4, high.Z)
						+ jitter(2.4) * Vector3.new(1, 0, 1)
					LightningFx.bolt(high, foot, 0.14, 5, 0.9, 0.2, ink.core, ink.glow)
				end
			end)
		end,
		ember = function(at, radius, ink)
			-- what is left in the ground jumps from one burn to another
			local a = at + around(math.random() * 6.28, radius * (0.3 + math.random() * 0.6))
			local b = at + around(math.random() * 6.28, radius * (0.3 + math.random() * 0.6))
			LightningFx.bolt(a + UP * 0.15, b + UP * 0.15, 0.07, 4, 0.5, 0.14, ink.core, ink.glow)
			FxPool.burst("Static", a, 3, ink.glow)
		end,
	},
	-- cold that lies on the ground, and facets in it that catch the light
	RimeWarden = {
		spark = "Shimmer",
		linger = "Mist",
		lingerColor = COLD,
		bands = function(ink)
			return { ink.core, ink.glow, COLD, ink.accent }
		end,
		body = function(from, to, ink, waitMs, full)
			later(waitMs, function()
				for i = 1, if full then 4 else 2 do
					local place = from:Lerp(to, i * 0.22)
					FxPool.burst("Mist", Vector3.new(place.X, from.Y - 2.6, place.Z), 3, COLD)
				end
			end)
			for i = 1, if full then 9 else 4 do
				local place = from:Lerp(to, 0.25 + i * 0.08) + jitter(1.8)
				FxParts.show({
					shape = if i % 2 == 0 then "Wedge" else "Block",
					color = if i % 3 == 0 then ink.core else ink.glow,
					from = CFrame.new(place) * CFrame.Angles(i, i * 1.7, 0),
					to = CFrame.new(place + (to - from) * 0.12 - UP * 1.2)
						* CFrame.Angles(i + 3, i * 1.7 + 2, 1),
					size = Vector3.new(0.2, 0.2, 0.9 + i % 3 * 0.4),
					alpha = seen(ink, 0.2),
					ms = 520 + i * 25,
					waitMs = waitMs + i * 12,
					ease = "in",
					material = GLASS,
				})
			end
		end,
		ember = function(at, radius, ink)
			local place = at + around(math.random() * 6.28, radius * math.random())
			FxPool.burst("Mist", place, 1, COLD)
			FxPool.burst("Shimmer", place + UP * 0.3, 2, ink.glow)
		end,
	},
	-- bands of sunlight that sweep round, and the dust that hangs in them
	DawnTemplar = {
		spark = "GoldDust",
		linger = "GoldDust",
		bands = function(ink)
			return { ink.core, ink.glow, ink.accent, ink.glow }
		end,
		body = function(from, to, ink, waitMs, full)
			local along = to - from
			local side = along:Cross(UP)
			local across = if side.Magnitude > 0.1 then side.Unit else Vector3.xAxis
			for i = -1, 1, if full then 1 else 2 do
				BeamFx.show({
					from = from - across * i,
					to = to + across * i * 1.4 + UP * math.abs(i) * 0.8,
					color = ink.core,
					tail = ink.glow,
					width = 0.5,
					widthEnd = 1.7,
					alpha = seen(ink, 0.45),
					ms = 420,
					waitMs = waitMs + (i + 1) * 40,
					bow = across * i * along.Magnitude * 0.22 + UP * 0.8,
					draw = "out",
				})
			end
			-- a halo that opens once, thin and seen through
			FxParts.show({
				shape = "Cylinder",
				color = ink.glow,
				from = CFrame.lookAt(from, to) * CFrame.Angles(0, math.pi / 2, 0),
				size = Vector3.new(0.08, 1.4, 1.4),
				grow = Vector3.new(0.03, 5.6, 5.6),
				alpha = seen(ink, 0.72),
				ms = 460,
				waitMs = waitMs,
			})
		end,
		ember = function(at, radius, ink)
			FxPool.burst("GoldDust", at + around(math.random() * 6.28, radius * 0.8), 3, ink.glow)
		end,
	},
}
Layers.CRAFT = CRAFT

-- Somebody without a class is drawn as the Brawler, as everywhere (Vfx/FxTint); a class without a craft of its own gets the
-- one that is made of nothing but the class's own colours.
local function craftOf(classId: string?): Craft
	return if classId == nil then CRAFT.InfernoBrawler else CRAFT[classId] or CRAFT.DawnTemplar
end

local function rootOf(character: Model): BasePart?
	local root = character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function inkOf(character: Model): Ink
	local tint = FxTint.forPlayer(Players:GetPlayerFromCharacter(character))
	return {
		core = tint.core,
		glow = tint.glow,
		accent = tint.accent,
		solid = OwnerLook.of(character).opacity,
	}
end

-- A thin ring that closes on a place, or opens from it.
local function hoop(
	at: Vector3,
	from: number,
	to: number,
	ink: Ink,
	color: Color3,
	alpha: number,
	ms: number,
	waitMs: number?
)
	FxParts.show({
		shape = "Cylinder",
		color = color,
		from = CFrame.new(at) * FLAT,
		size = Vector3.new(0.06, from * 2, from * 2),
		grow = Vector3.new(0.04, to * 2, to * 2),
		alpha = seen(ink, alpha),
		ms = ms,
		waitMs = waitMs,
		ease = if to < from then "in" else "out",
	})
end

-- Something small flies from every side into a point that may be moving.
local function pulled(
	to: Vector3,
	reach: number,
	count: number,
	ink: Ink,
	colors: { Color3 },
	ms: number,
	beams: boolean
)
	for i = 1, count do
		local angle = i * 2.399 + math.random()
		local from = to
			+ around(angle, reach * (0.7 + math.random() * 0.4))
			+ UP * (math.random() * 3 - 1.4)
		local color = colors[(i - 1) % #colors + 1]
		local wait_ = (i - 1) / count * ms * 0.45
		FxParts.show({
			shape = "Block",
			color = color,
			from = CFrame.lookAt(from, to),
			to = CFrame.lookAt(to:Lerp(from, 0.06), to),
			size = Vector3.new(0.09, 0.09, 0.7),
			grow = Vector3.new(0.03, 0.03, 0.25),
			alpha = seen(ink, 0.25),
			ms = ms - wait_,
			waitMs = wait_,
			ease = "in",
		})
		if beams and i % 2 == 0 then
			BeamFx.show({
				from = from,
				to = to,
				color = color,
				width = 0.12,
				widthEnd = 0.5,
				alpha = seen(ink, 0.5),
				ms = ms - wait_,
				waitMs = wait_,
				bow = around(angle + math.pi / 2, reach * 0.4),
				draw = "in",
			})
		end
	end
end

-- An ability begins: stages 1 to 5, on the clock of the cast the server makes.
function Layers.cast(character: Model, slot: number, awake: boolean?)
	local level = Quality.preset.layers
	local root = rootOf(character)
	local classId = OwnerLook.classOf(character) or "InfernoBrawler"
	local class = Classes[classId]
	local style = if class then class.style else nil
	local id = if style then StylesConfig.defs[style].loadout[slot] else nil
	if level <= 0 or not (root and id) then
		return
	end
	local def = (if awake then AbilitiesConfig.awakened[id] else nil) or AbilitiesConfig.defs[id]
	local craft, ink = craftOf(classId), inkOf(character)
	local windup = def.castSeconds * 1000
	local reach = math.clamp(def.rangeStuds, 6, 16)
	local hand = (root.CFrame * CFrame.new(0.8, 0.6, -1.8)).Position
	local ahead = (root.CFrame * CFrame.new(0, 0.2, -reach)).Position
	local bands = craft.bands(ink)

	if level >= 2 then
		hoop(root.Position + FEET, 4.6, 0.8, ink, ink.glow, 0.72, windup)
		pulled(hand, 4.5, if level >= 3 then 10 else 5, ink, bands, windup, level >= 3)
		FxParts.show({
			shape = "Ball",
			color = ink.core,
			from = CFrame.new(hand),
			size = Vector3.one * 0.15,
			grow = Vector3.one * 0.8,
			alpha = seen(ink, 0.35),
			ms = windup,
			ease = "in",
		})
		craft.body(hand, ahead, ink, windup, level >= 3)
		later(windup, function()
			FxPool.burst(craft.spark, hand, if level >= 3 then 12 else 6, ink.glow, ahead - hand)
		end)
	end
	FxLights.flash({
		at = hand + (ahead - hand) * 0.35 + UP,
		color = ink.glow,
		range = 13 + 4 * level,
		brightness = 1.6 + 0.6 * level,
		ms = 380,
		waitMs = windup,
		opacity = ink.solid,
	})
end

-- A blow landed: stages 6 and 7. Small ones only throw a light; the heaviest and every ability's get all of it.
function Layers.hit(attacker: Model, at: Vector3, heavy: boolean)
	local level = Quality.preset.layers
	if level <= 0 then
		return
	end
	local craft, ink = craftOf(OwnerLook.classOf(attacker)), inkOf(attacker)
	if not heavy then
		if level >= 2 then
			FxLights.flash({
				at = at + UP,
				color = ink.glow,
				range = 9,
				brightness = 1.2,
				ms = 140,
				opacity = ink.solid,
			})
		end
		return
	end
	FxLights.flash({
		at = at + UP * 1.5,
		color = ink.glow,
		range = 14 + 4 * level,
		brightness = 2 + 0.7 * level,
		ms = 340,
		opacity = ink.solid,
	})
	if level < 2 then
		return
	end
	local root = rootOf(attacker)
	local gap = if root then (at - root.Position) * Vector3.new(1, 0, 1) else Vector3.zero
	local way = if gap.Magnitude > 0.1 then gap.Unit else Vector3.xAxis
	local bands = craft.bands(ink)
	local floor = at + FEET
	for i = 1, level do
		hoop(
			floor + UP * (0.04 * i),
			0.6,
			2.4 + i * 2,
			ink,
			bands[i],
			0.5 + i * 0.1,
			260 + i * 90,
			(i - 1) * 55
		)
	end
	for i = 1, if level >= 3 then 8 else 4 do
		-- splinters go on the way the blow went, in a cone
		local out = (way + jitter(0.55) + UP * 0.25).Unit
		FxParts.show({
			shape = "Block",
			color = bands[i % #bands + 1],
			from = CFrame.lookAt(at, at + out),
			to = CFrame.lookAt(at + out * (4 + i % 3 * 1.6), at + out * 12),
			size = Vector3.new(0.1, 0.1, 1.5),
			grow = Vector3.new(0.03, 0.03, 0.5),
			alpha = seen(ink, 0.12),
			ms = 240 + i * 22,
		})
	end
	FxPool.burst(craft.spark, at, if level >= 3 then 10 else 5, ink.glow, way + UP * 0.4)
	for i = 1, level do
		later(120 + i * 200, function()
			FxPool.burst(
				craft.linger,
				floor + UP * 0.6 + jitter(1),
				2,
				craft.lingerColor or ink.glow
			)
		end)
	end
end

-- How many fresh marks still smoke at once.
local MOST_MARKS = { 0, 6, 16 }
local marks = 0

-- Stage 7 over a mark that was just made in the ground: it goes on for a few seconds, less and less.
function Layers.residue(classId: string?, at: Vector3, radius: number)
	local level = Quality.preset.layers
	if level < 2 or marks >= MOST_MARKS[level] or Quality.relief > 0 then
		return
	end
	marks += 1
	local craft = craftOf(classId)
	local tint = FxTint.forClass(classId or "InfernoBrawler", nil)
	local ink: Ink = { core = tint.core, glow = tint.glow, accent = tint.accent, solid = 1 }
	local times = if level >= 3 then 11 else 5
	for i = 1, times do
		later(200 + 340 * i + 26 * i * i, function()
			craft.ember(at + UP * 0.2, radius * 0.8, ink)
			if i == times then
				marks -= 1
			end
		end)
	end
end

-- The part of Vfx/UltShows' stage that is needed here.
type Stage = {
	ground: Vector3,
	facing: CFrame,
	ink: { core: Color3, glow: Color3, accent: Color3 },
	heavy: boolean,
	chargeSeconds: number,
	hold: number,
	fade: number,
	after: (seconds: number, work: () -> ()) -> (),
}

local function whole(stage: Stage): Ink
	return { core = stage.ink.core, glow = stage.ink.glow, accent = stage.ink.accent, solid = 1 }
end

-- An Awakening gathers: the light in the fighter grows until it lets go, and everything near is drawn to it.
function Layers.gather(stage: Stage, classId: string?)
	local level = Quality.preset.layers
	if level <= 0 or not stage.heavy then
		return
	end
	local craft, ink = craftOf(classId), whole(stage)
	local chest = stage.ground + UP * 3.4
	FxLights.flash({
		at = chest + UP * 2,
		color = ink.glow,
		range = 18 + 8 * level,
		brightness = 1.6 + 0.8 * level,
		ms = stage.chargeSeconds * 1000 + 160,
		rise = 0.94,
	})
	if level < 2 then
		return
	end
	local bands = craft.bands(ink)
	local turns = math.floor(stage.chargeSeconds / 0.42)
	for i = 0, turns - 1 do
		stage.after(i * 0.42, function()
			local share = i / turns
			hoop(
				stage.ground + UP * 0.12,
				11 - 4 * share,
				1.4,
				ink,
				bands[i % #bands + 1],
				0.8 - 0.15 * share,
				520
			)
			pulled(chest, 12 - 3 * share, if level >= 3 then 9 else 4, ink, bands, 560, level >= 3)
			FxPool.burst(craft.spark, stage.ground + around(i * 2.4, 6) + UP * 0.4, 5, ink.glow)
		end)
	end
end

-- It lets go: rings, ribbons on every side, light for as long as the show stands, and at the end what drifts away.
function Layers.release(stage: Stage, classId: string?)
	local level = Quality.preset.layers
	if level <= 0 or not stage.heavy then
		return
	end
	local craft, ink = craftOf(classId), whole(stage)
	local ground = stage.ground
	local bands = craft.bands(ink)
	FxLights.flash({
		at = ground + UP * 7,
		color = ink.core,
		range = FxLights.WIDEST,
		brightness = 3 + level,
		ms = 900,
		rise = 0.06,
	})
	-- the show lights the place it stands in, one breath after another
	local breaths = math.floor(stage.hold / 0.8)
	for i = 1, breaths do
		stage.after(0.5 + (i - 1) * 0.8, function()
			local side = around(i * 2.4, 9)
			FxLights.flash({
				at = ground + side + UP * 6,
				color = if i % 3 == 0 then ink.core else ink.glow,
				range = 34 + 6 * level,
				brightness = 1.4 + 0.6 * level,
				ms = 1300,
				rise = 0.4,
			})
			if level >= 2 then
				FxPool.burst(craft.spark, ground + side + UP * 0.5, 4 * level, ink.glow)
				FxPool.burst(
					craft.linger,
					ground - side + UP * 0.6,
					2,
					craft.lingerColor or ink.glow
				)
			end
		end)
	end
	if level < 2 then
		return
	end
	for i, color in bands do
		hoop(
			ground + UP * (0.1 + 0.05 * i),
			2,
			14 + i * 9,
			ink,
			color,
			0.6 + i * 0.07,
			520 + i * 170,
			(i - 1) * 90
		)
	end
	local rays = if level >= 3 then 12 else 6
	for i = 1, rays do
		local out = around(i / rays * math.pi * 2, 1)
		BeamFx.show({
			from = ground + out * 5 + UP * 0.6,
			to = ground + out * (20 + i % 3 * 5) + UP * (2 + i % 2 * 3),
			color = bands[i % #bands + 1],
			tail = ink.accent,
			width = 1.1,
			widthEnd = 3.2,
			alpha = 0.5,
			ms = 760 + i % 3 * 120,
			waitMs = i % 4 * 30,
			bow = UP * 3 + around(i / rays * math.pi * 2 + math.pi / 2, 3),
			draw = "out",
		})
	end
	stage.after(stage.hold, function()
		for i = 1, 4 * level do
			local place = ground + around(i * 2.399, 3 + i * 1.3) + UP
			FxPool.burst(craft.linger, place, 3, craft.lingerColor or ink.glow)
			if i % 2 == 0 then
				FxPool.burst(craft.spark, place, 4, ink.glow)
			end
		end
		if level >= 3 then
			for i = 1, 10 do
				local place = ground + around(i * 2.399, 4 + i)
				FxParts.show({
					shape = "Ball",
					color = bands[i % #bands + 1],
					from = CFrame.new(place + UP),
					to = CFrame.new(place + UP * (6 + i % 4 * 2)),
					size = Vector3.one * 0.3,
					grow = Vector3.one * 0.05,
					alpha = 0.3,
					ms = stage.fade * 1000 + 900 + i * 60,
					ease = "line",
					material = if i % 2 == 0 then SMOOTH else nil,
				})
			end
		end
	end)
end

function Layers.marks(): number
	return marks
end

return Layers
