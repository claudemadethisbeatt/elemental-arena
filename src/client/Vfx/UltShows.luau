--!strict
--[[
	What an ult looks like in the world, one show per class, each on the same clock (Shared/UltRules): `charge` runs while
	the power gathers, `release` when it lets go; it stands for `hold` seconds and must be gone `fade` seconds later. The
	sky is Vfx/DomainModel's, the camera Vfx/UltCameras', the fighter's own change Vfx/AwakenedForms'.

	  Inferno  a volcano under one man: a burning column, lava thrown out of the ground round it, ash
	  Volt     no column at all: the clouds close in a ring overhead and strike the ground again and again
	  Rime     no light at all: three crowns of ice stand up out of the floor, one behind the other, and at the end every
	           spire breaks at once. A slow curtain of colour hangs in the sky over them
	  Dawn     a sun, drawn in lines, comes up behind him, and pillars of light go round the field like the hours
	  Tidal    a ring of water stands up, leans in and falls (a Light ult: small and short)

	A show is made of the parts `Stage` hands out, so the caller can end all of it at once. Nothing here is solid, nothing
	is asked of the server, and everything big is thin or see-through: a fighter inside a show is still a target one can
	see (tests/UltShow.spec counts the parts and the room round the caster).
]]

local FloorFx = require("./FloorFx")
local FxParts = require("./FxParts")

export type Ink = { core: Color3, glow: Color3, accent: Color3 }
export type Props = { [string]: any }
export type Stage = {
	ground: Vector3,
	facing: CFrame, -- of the caster, level with the ground
	ink: Ink,
	heavy: boolean,
	domain: boolean, -- level 250 and up
	size: number, -- 0..1.1 by level (UltRules.levelFraction)
	chargeSeconds: number,
	hold: number,
	fade: number,
	-- what the show may do; everything it makes belongs to the cast and goes with it
	part: (
		name: string,
		shape: "Block" | "Ball" | "Cylinder" | "Wedge",
		size: Vector3,
		at: CFrame,
		color: Color3,
		transparency: number,
		material: Enum.Material?
	) -> Part,
	tween: (part: Instance, seconds: number, goal: Props, style: Enum.EasingStyle?) -> (),
	after: (seconds: number, work: () -> ()) -> (),
	bolt: (
		from: Vector3,
		to: Vector3,
		thick: number,
		segments: number,
		wild: number,
		life: number
	) -> (),
	crack: (at: Vector3, scale: number) -> (),
	embers: (at: Vector3, width: number, from: Color3, to: Color3, options: Props) -> (),
}
export type Show = { charge: (Stage) -> (), release: (Stage) -> () }

local UltShows = {}

local UP = Vector3.yAxis
local FLAT = CFrame.Angles(0, 0, math.rad(90)) -- a cylinder's axis is its X: this lays it down as a disc
local GLASS, SMOOTH = Enum.Material.Glass, Enum.Material.SmoothPlastic

local function round(angle: number, radius: number): Vector3
	return Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
end

type Layer = { color: Color3, share: number, alpha: number }

-- A rim that runs outward over the ground and is gone: a line, never a sheet of light under everybody's feet. It lasts a
-- second at most, so its pieces come from the shared pool.
local WAVE = 16 -- pieces of it
local function wave(stage: Stage, color: Color3, diameter: number, seconds: number, alpha: number)
	local function piece(angle: number, radius: number): (CFrame, number)
		local out = round(angle, 1)
		local at = stage.ground + out * radius + UP * 0.2
		return CFrame.lookAt(at, at + out), 2 * radius * math.tan(math.pi / WAVE)
	end
	for i = 1, WAVE do
		local angle = i / WAVE * math.pi * 2
		local from, short = piece(angle, 2)
		local to, long = piece(angle, diameter / 2)
		FxParts.show({
			shape = "Block",
			color = color,
			from = from,
			to = to,
			size = Vector3.new(short, 0.3, 0.9),
			grow = Vector3.new(long, 0.1, 0.4),
			alpha = alpha * 0.5,
			ms = seconds * 1000,
		})
	end
end

--------------------------------------------------------------------------------
-- Inferno Brawler: the column
--------------------------------------------------------------------------------

local BURST, OVERHEAD = 0.5, 12 -- seconds, studs

local inferno: Show = {
	charge = function(stage)
		for i = 1, if stage.heavy then 3 else 1 do
			stage.after((i - 1) * 0.14, function()
				local ring = stage.part(
					"ChargeRing",
					"Cylinder",
					Vector3.new(0.3, 30 + i * 6, 30 + i * 6),
					CFrame.new(stage.ground + UP * 0.2) * FLAT,
					stage.ink.glow,
					0.8
				)
				stage.tween(
					ring,
					stage.chargeSeconds,
					{ Size = Vector3.new(0.2, 3, 3), Transparency = 0.35 },
					Enum.EasingStyle.Quad
				)
			end)
		end
	end,
	release = function(stage)
		local ink, ground = stage.ink, stage.ground
		local height = if stage.domain then 900 elseif stage.heavy then 520 else 150
		local width = (if stage.heavy then 2.6 else 1.4)
			* (1 + 0.5 * stage.size)
			* (if stage.domain then 1.25 else 1)
		local low = CFrame.new(ground + UP * 4) * FLAT
		local mid = CFrame.new(ground + UP * (height / 2)) * FLAT
		local column: { Part } = {}
		-- a white-hot heart inside two sheaths of flame, each thinner to look through than the last
		local layers: { Layer } = {
			{ color = ink.core, share = 0.6, alpha = 0.08 },
			{ color = ink.glow, share = 1.5, alpha = 0.66 },
			{ color = ink.accent, share = 2.5, alpha = 0.88 },
		}
		for i, layer in layers do
			local share = layer.share
			local beam = stage.part(
				"Beam" .. i,
				"Cylinder",
				Vector3.new(8, width * share, width * share),
				low,
				layer.color,
				layer.alpha
			)
			stage.tween(
				beam,
				0.18 + i * 0.05,
				{ Size = Vector3.new(height, width * share, width * share), CFrame = mid },
				Enum.EasingStyle.Exponential
			)
			table.insert(column, beam)
		end
		-- the burst goes through him; then its heart, which nobody can see through, burns on from over his head: he is on his
		-- feet again long before it is out, and has to be seen, and to see
		stage.after(BURST, function()
			stage.tween(
				column[1],
				0.35,
				{ CFrame = CFrame.new(ground + UP * (OVERHEAD + height / 2)) * FLAT },
				Enum.EasingStyle.Quad
			)
		end)
		stage.crack(ground, if stage.heavy then 2.6 else 1.4)
		wave(stage, ink.glow, 60 + 110 * stage.size, 0.8, 0.45)
		if stage.heavy then
			stage.after(0.14, function()
				wave(stage, ink.accent, 90 + 120 * stage.size, 1.1, 0.55)
			end)
		end
		-- the floor gives way: lava thrown out in arcs, now here, now there
		local vents = if stage.heavy then math.floor(stage.hold / 0.42) else 2
		for i = 1, vents do
			stage.after(0.2 + (i - 1) * 0.42, function()
				local angle = i * 2.4
				local mouth = ground + round(angle, 9 + (i % 3) * 4)
				FxParts.pillar(mouth, 13, 1.1, ink.glow, 420, 0.35)
				FloorFx.flame(mouth, 3.4, ink.accent, 520, 0.4)
				for k = -1, 1 do
					local way = round(angle + k * 0.7, 1)
					FxParts.show({
						shape = "Ball",
						color = if k == 0 then ink.core else ink.glow,
						from = CFrame.new(mouth + UP * 9),
						to = CFrame.new(mouth + way * 7 - UP * 0.4),
						size = Vector3.one * 1.1,
						grow = Vector3.one * 0.35,
						alpha = 0.1,
						ms = 620,
						ease = "in",
						waitMs = 120,
					})
				end
			end)
		end
		stage.embers(ground + UP, width * 2.5, ink.core, ink.glow, {
			rate = if stage.heavy then 70 else 24,
			size = 0.6,
			glow = 0.9,
			from = 45,
			to = 80,
			spread = 9,
		})
		stage.embers(
			ground + UP,
			width * 3,
			Color3.fromRGB(70, 60, 58),
			Color3.fromRGB(28, 24, 24),
			{
				rate = if stage.heavy then 34 else 10,
				size = 1.3,
				glow = 0,
				from = 26,
				to = 50,
				spread = 14,
			}
		)
		stage.after(stage.hold, function()
			for _, beam in column do
				stage.tween(
					beam,
					stage.fade,
					{ Transparency = 1, Size = Vector3.new(height, width * 0.2, width * 0.2) },
					Enum.EasingStyle.Quad
				)
			end
		end)
	end,
}

--------------------------------------------------------------------------------
-- Volt Herald: the ring of cloud
--------------------------------------------------------------------------------

local CLOUDS, CLOUD_HIGH, CLOUD_OUT = 9, 58, 27
-- Each is a bank of three: how far to a side and up from its middle, and how large.
local PUFFS = { { 0, 0, 13 }, { 7.5, -1.5, 9 }, { -7, -1, 10 } }

local volt: Show = {
	charge = function(stage)
		-- sparks jump in from the rim, faster and faster
		local count = 14
		for i = 1, count do
			local share = i / count
			stage.after(stage.chargeSeconds * (1 - (1 - share) ^ 1.8), function()
				local angle = i * 2.399
				local far = stage.ground + round(angle, 16 - 6 * share) + UP * (1 + (i % 4) * 2)
				stage.bolt(far, stage.ground + UP * 3.4, 0.16 + 0.12 * share, 6, 1.6, 0.16)
			end)
		end
	end,
	release = function(stage)
		local ink, ground = stage.ink, stage.ground
		local reach = 14 + 14 * stage.size
		local dark = ink.accent:Lerp(Color3.fromRGB(34, 38, 52), 0.75)
		-- the clouds: a ring that turns a third of the way round while it stands
		local clouds: { Part } = {} -- the middle of each, which the arcs jump between
		local puffs: { Part } = {}
		if stage.heavy then
			for i = 1, CLOUDS do
				for k, puff in PUFFS do
					local angle = i / CLOUDS * math.pi * 2
					local function at(turn: number, high: number): CFrame
						local place = ground + round(angle + turn, CLOUD_OUT) + UP * high
						return CFrame.lookAt(place, Vector3.new(ground.X, place.Y, ground.Z))
							* CFrame.new(puff[1], puff[2], 0)
					end
					local cloud = stage.part(
						"Cloud",
						"Ball",
						Vector3.one * 5,
						at(-0.6, CLOUD_HIGH + 26),
						dark,
						1,
						SMOOTH
					)
					stage.tween(cloud, 0.5, {
						CFrame = at(0, CLOUD_HIGH),
						Size = Vector3.one * (puff[3] + i % 3),
						Transparency = 0.42,
					}, Enum.EasingStyle.Quad)
					stage.after(0.5, function()
						stage.tween(
							cloud,
							stage.hold - 0.5,
							{ CFrame = at(2.1, CLOUD_HIGH - 5) },
							Enum.EasingStyle.Linear
						)
					end)
					table.insert(puffs, cloud)
					if k == 1 then
						table.insert(clouds, cloud)
					end
				end
			end
		end
		-- the verdict: three strokes on the same spot
		for i = 0, 2 do
			stage.after(i * 0.11, function()
				stage.bolt(
					ground + UP * (CLOUD_HIGH + 60),
					ground + UP * 0.2,
					2.2 - i * 0.5,
					11,
					5,
					0.3
				)
			end)
		end
		stage.crack(ground, if stage.heavy then 2.2 else 1.2)
		wave(stage, ink.glow, 50 + 70 * stage.size, 0.45, 0.55)
		-- and then wherever it likes, never twice in the same place, never on the caster
		local every = if stage.domain then 0.24 else 0.36
		for i = 1, math.floor((stage.hold - 0.5) / every) do
			stage.after(0.45 + i * every, function()
				local angle = i * 2.399 + math.random() * 0.8
				local out = 7 + (reach - 7) * ((i * 0.37) % 1)
				local foot = ground + round(angle, out)
				local from = ground + round(angle + 0.5, CLOUD_OUT) + UP * (CLOUD_HIGH - 6)
				stage.bolt(from, foot, 0.7, 9, 4, 0.2)
				FloorFx.fork(foot + UP * 0.15, 3.2, ink.glow, 300, 0.45)
				for k = 1, 3 do
					local way = round(angle + k * 2.1, 3 + k)
					FxParts.bar(foot + UP * 0.2, foot + way + UP * 0.2, 0.12, ink.core, 260, 0.1)
				end
			end)
		end
		-- arcs from cloud to cloud
		if stage.heavy then
			for i = 1, math.floor(stage.hold / 0.5) do
				stage.after(0.6 + i * 0.5, function()
					local one, two = clouds[i % CLOUDS + 1], clouds[(i + 1) % CLOUDS + 1]
					if one.Parent and two.Parent then
						stage.bolt(one.Position, two.Position, 0.8, 7, 3, 0.24)
					end
				end)
			end
		end
		stage.after(stage.hold, function()
			for i, cloud in puffs do
				local out = (cloud.Position - ground) * Vector3.new(1, 0, 1)
				stage.tween(cloud, stage.fade, {
					Transparency = 1,
					CFrame = cloud.CFrame + out.Unit * (8 + i % 2 * 4),
				}, Enum.EasingStyle.Quad)
			end
		end)
	end,
}

--------------------------------------------------------------------------------
-- Rime Warden: three crowns of ice
--------------------------------------------------------------------------------

-- radius, spires, height, width, seconds after the release
local CROWNS = {
	{ 8, 7, 9, 1.5, 0 },
	{ 14, 11, 14, 2.1, 0.22 },
	{ 21, 14, 11, 2.4, 0.46 },
}

local rime: Show = {
	charge = function(stage)
		-- frost runs outward over the floor in plates, and small ice hangs in the air
		for i = 1, 12 do
			stage.after(stage.chargeSeconds * i / 14, function()
				local out = 1.5 + i * 1.3
				local at = stage.ground + round(i * 2.399, out)
				local plate = stage.part(
					"Frost",
					"Block",
					Vector3.new(0.4, 0.08, 0.4),
					CFrame.new(at + UP * 0.12) * CFrame.Angles(0, i, 0),
					stage.ink.core,
					0.35,
					GLASS
				)
				stage.tween(
					plate,
					0.7,
					{ Size = Vector3.new(4 + i * 0.25, 0.08, 3 + i * 0.2) },
					Enum.EasingStyle.Quad
				)
				stage.after(stage.hold + stage.chargeSeconds * (1 - i / 14), function()
					stage.tween(plate, stage.fade, { Transparency = 1 })
				end)
			end)
		end
		for i = 1, 8 do
			local angle = i / 8 * math.pi * 2
			local from = stage.ground + round(angle, 4.5) + UP * (0.4 + i % 3)
			FxParts.show({
				shape = "Wedge",
				color = stage.ink.glow,
				from = CFrame.new(from) * CFrame.Angles(i, i * 2, 0),
				to = CFrame.new(from + UP * 4) * CFrame.Angles(i + 2, i * 2 + 1, 1),
				size = Vector3.one * 0.3,
				grow = Vector3.one * 0.6,
				alpha = 0.3,
				ms = stage.chargeSeconds * 1000,
				ease = "line",
				material = GLASS,
			})
		end
	end,
	release = function(stage)
		local ink, ground = stage.ink, stage.ground
		local grow = 0.7 + 0.4 * stage.size
		local spires: { { part: Part, way: Vector3, long: number } } = {}
		for c, crown in CROWNS do
			if c > (if stage.heavy then 3 else 1) then
				break
			end
			local radius, count = crown[1] * (0.8 + 0.25 * stage.size), crown[2]
			for i = 1, count do
				local angle = (i + c * 0.5) / count * math.pi * 2
				local way = round(angle, 1)
				-- none between the caster and what he faces: the front of every crown is open
				if way:Dot(stage.facing.LookVector) > 0.86 then
					continue
				end
				local long = crown[3] * grow * (0.75 + (i * 0.37 % 1) * 0.5)
				local wide = crown[4] * (0.8 + (i * 0.61 % 1) * 0.5)
				local foot = ground + way * radius
				local lean = CFrame.lookAt(foot, foot + UP + way * (0.16 + c * 0.1))
					* CFrame.Angles(0, 0, 0.785 + i)
				stage.after(crown[5] + i % 4 * 0.03, function()
					local spire = stage.part(
						"Spire",
						"Block",
						Vector3.new(wide * 0.4, wide * 0.4, 0.4),
						lean,
						if i % 3 == 0 then ink.core elseif i % 3 == 1 then ink.glow else ink.accent,
						0.42,
						GLASS
					)
					stage.tween(spire, 0.16, {
						Size = Vector3.new(wide, wide, long),
						CFrame = lean * CFrame.new(0, 0, -long / 2),
					}, Enum.EasingStyle.Exponential)
					table.insert(spires, { part = spire, way = way, long = long })
				end)
			end
			stage.after(crown[5], function()
				wave(stage, ink.core, radius * 2.6, 0.5, 0.6)
			end)
		end
		-- the curtain: strips of slow colour, far up, turning
		if stage.heavy then
			local strips = if stage.domain then 9 else 5
			for i = 1, strips do
				local angle = i / strips * math.pi * 1.3 + 0.4
				local place = ground + round(angle, 60) + UP * (74 + i % 3 * 9)
				local frame = CFrame.lookAt(place, Vector3.new(ground.X, place.Y, ground.Z))
					* CFrame.Angles(0, 0, 0.1 * (i % 3 - 1))
				local strip = stage.part(
					"Curtain",
					"Block",
					Vector3.new(26, 34, 0.2),
					frame,
					if i % 2 == 0 then ink.glow else ink.accent,
					1
				)
				stage.tween(strip, 1.4, { Transparency = 0.8 }, Enum.EasingStyle.Sine)
				stage.after(1.4, function()
					stage.tween(strip, stage.hold - 1.4, {
						CFrame = frame * CFrame.new(12, 5, 0),
						Size = Vector3.new(32, 42, 0.2),
						Transparency = 0.86,
					}, Enum.EasingStyle.Sine)
				end)
				stage.after(stage.hold, function()
					stage.tween(strip, stage.fade, { Transparency = 1 })
				end)
			end
		end
		-- and at the end all of it breaks at once
		stage.after(stage.hold, function()
			for i, spire in spires do
				local tip = spire.part.CFrame
				stage.tween(spire.part, stage.fade * 0.7, {
					Transparency = 1,
					Size = Vector3.new(0.3, 0.3, spire.long * 0.6),
				}, Enum.EasingStyle.Quad)
				FxParts.show({
					shape = "Wedge",
					color = if i % 2 == 0 then ink.core else ink.glow,
					from = tip,
					to = CFrame.new(tip.Position + spire.way * 9 - UP * 3)
						* CFrame.Angles(i, i * 2, 3),
					size = Vector3.one * 1.5,
					grow = Vector3.one * 0.3,
					alpha = 0.2,
					ms = stage.fade * 1600,
					ease = "out",
					material = GLASS,
				})
			end
			wave(stage, ink.core, 70, stage.fade, 0.6)
		end)
	end,
}

--------------------------------------------------------------------------------
-- Dawn Templar: the sun and the hours
--------------------------------------------------------------------------------

local HOURS = 8
local RIM, RAYS = 18, 12 -- of the sun

local dawn: Show = {
	charge = function(stage)
		-- blades of light stand in the air round him, points down, and sink toward the hilt
		for i = 1, 6 do
			local angle = i / 6 * math.pi * 2
			local from = stage.ground + round(angle, 9) + UP * 15
			local to = stage.ground + round(angle + 0.8, 3.6) + UP * 5
			local blade = stage.part(
				"Vigil",
				"Block",
				Vector3.new(0.3, 5, 0.1),
				CFrame.new(from),
				stage.ink.core,
				1
			)
			stage.tween(
				blade,
				stage.chargeSeconds * 0.9,
				{ CFrame = CFrame.new(to), Transparency = 0.25 },
				Enum.EasingStyle.Sine
			)
			stage.after(stage.chargeSeconds, function()
				stage.tween(
					blade,
					0.35,
					{ CFrame = CFrame.new(to + UP * 40), Transparency = 1 },
					Enum.EasingStyle.Quad
				)
			end)
		end
	end,
	release = function(stage)
		local ink, ground = stage.ink, stage.ground
		local radius = 13 + 6 * stage.size
		-- the sun, behind him, coming up over his shoulders. It is drawn and not filled: a small heart, a rim round it and
		-- rays outside that, with the sky in between, so that nobody has a wall of light behind them
		local behind = ground - stage.facing.LookVector * 46
		local wide = if stage.domain then 44 elseif stage.heavy then 32 else 14
		-- `turn` is about the middle of the sun, which is `high` over the ground
		local function rise(high: number, turn: number): CFrame
			local at = behind + UP * high
			return CFrame.lookAt(at, at + stage.facing.LookVector) * CFrame.Angles(0, 0, turn)
		end
		local sun: { Part } = {}
		local function light(
			name: string,
			size: Vector3,
			turn: number,
			out: number,
			color: Color3,
			alpha: number
		)
			local off = CFrame.new(0, out, 0)
			local part = stage.part(name, "Block", size, rise(-wide * 0.4, turn) * off, color, 1)
			stage.tween(
				part,
				1.7,
				{ CFrame = rise(wide * 0.62, turn) * off, Transparency = alpha },
				Enum.EasingStyle.Quad
			)
			stage.after(1.7, function()
				-- round by one ray while it stands
				stage.tween(
					part,
					math.max(0.1, stage.hold - 1.7),
					{ CFrame = rise(wide * 0.62, turn + math.pi / 6) * off },
					Enum.EasingStyle.Linear
				)
			end)
			table.insert(sun, part)
		end
		for i = 1, 3 do
			-- three squares over one another make a heart of twelve corners
			local side = wide * 0.24
			light("SunHeart", Vector3.new(side, side, 0.3), i * math.pi / 6, 0, ink.core, 0.45)
		end
		for i = 1, RIM do
			local long = wide * math.tan(math.pi / RIM) + 0.3
			local turn = i / RIM * math.pi * 2
			light("SunRim", Vector3.new(long, 0.8, 0.3), turn, wide / 2, ink.glow, 0.35)
		end
		for i = 1, RAYS do
			local long = wide * (if i % 2 == 0 then 0.3 else 0.18)
			local turn = i / RAYS * math.pi * 2
			local out = wide * 0.56 + long / 2
			light("SunRay", Vector3.new(0.7, long, 0.3), turn, out, ink.glow, 0.5)
		end
		wave(stage, ink.glow, 60 + 90 * stage.size, 1.1, 0.6)
		-- the hours: one pillar after another, right round the field, each gone before the next but one
		local hours = if stage.heavy then HOURS * 2 else 3
		local each = math.min(0.7, (stage.hold - 0.9) / hours)
		local start = math.atan2(-stage.facing.LookVector.Z, -stage.facing.LookVector.X)
		for i = 1, hours do
			stage.after(0.4 + (i - 1) * each, function()
				local foot = ground + round(start + i / HOURS * math.pi * 2, radius)
				local high = 120
				FloorFx.rosette(foot + UP * 0.15, 4.4, ink.accent, 300, 0.5)
				local pillar = stage.part(
					"Hour",
					"Cylinder",
					Vector3.new(high, 0.6, 0.6),
					CFrame.new(foot + UP * (high / 2)) * FLAT,
					ink.glow,
					0.35
				)
				stage.tween(
					pillar,
					0.22,
					{ Size = Vector3.new(high, 3.4, 3.4), Transparency = 0.6 },
					Enum.EasingStyle.Exponential
				)
				stage.after(0.3, function()
					stage.tween(
						pillar,
						each + 0.35,
						{ Size = Vector3.new(high, 0.2, 0.2), Transparency = 1 },
						Enum.EasingStyle.Quad
					)
				end)
			end)
		end
		-- the two horizons his own blade cuts (Animation/ClassMoves swings it at 2.3 s after the release)
		if stage.heavy then
			stage.after(2.26, function()
				for k = 0, 10 do
					local a = -1.5 + k * 0.3
					local from = stage.facing * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -11)
					local to = stage.facing * CFrame.Angles(0, a + 0.3, 0) * CFrame.new(0, 0, -11)
					FxParts.bar(from.Position, to.Position, 1.1, ink.core, 420, 0.1, k * 14)
				end
			end)
		end
		stage.embers(ground + UP * 0.5, radius * 1.6, ink.core, ink.glow, {
			rate = if stage.heavy then 26 else 10,
			size = 0.3,
			glow = 1,
			from = 3,
			to = 8,
			spread = 20,
		})
		stage.after(stage.hold, function()
			for _, part in sun do
				stage.tween(part, stage.fade, { Transparency = 1 }, Enum.EasingStyle.Quad)
			end
		end)
	end,
}

--------------------------------------------------------------------------------
-- Tidal Duelist: a ring of water (Light)
--------------------------------------------------------------------------------

local tidal: Show = {
	charge = function(stage)
		FxParts.ring(stage.ground + UP * 0.2, 9, stage.ink.accent, 260, 0.6)
	end,
	release = function(stage)
		local ink, ground = stage.ink, stage.ground
		for i = 1, 10 do
			local angle = i / 10 * math.pi * 2
			local way = round(angle, 1)
			local foot = ground + way * 9
			local high = 7 + i % 3 * 1.5
			local water = stage.part(
				"Swell",
				"Block",
				Vector3.new(4.4, 0.5, 1.2),
				CFrame.lookAt(foot, foot + way),
				if i % 2 == 0 then ink.glow else ink.accent,
				0.45,
				GLASS
			)
			stage.tween(water, 0.35, {
				Size = Vector3.new(5, high, 1.4),
				CFrame = CFrame.lookAt(foot, foot + way) * CFrame.new(0, high / 2, 0),
			}, Enum.EasingStyle.Quad)
			stage.after(0.45, function()
				stage.tween(water, stage.hold, {
					Size = Vector3.new(3, 0.3, 5),
					CFrame = CFrame.lookAt(foot, foot + way) * CFrame.new(0, 0.3, 5),
					Transparency = 1,
				}, Enum.EasingStyle.Quad)
			end)
		end
		wave(stage, ink.core, 34, 0.9, 0.55)
	end,
}

UltShows.OF = table.freeze({
	InfernoBrawler = inferno,
	VoltHerald = volt,
	RimeWarden = rime,
	DawnTemplar = dawn,
	TidalDuelist = tidal,
}) :: { [string]: Show }

-- The show of a class; the Brawler's, in the class's own colours, for a Studio preview without one.
function UltShows.of(classId: string?): Show
	return UltShows.OF[classId or ""] or inferno
end

return table.freeze(UltShows)
