--!strict
--[[
	What goes with a gesture besides its clip: a sound or two, quiet, on the beat they belong to, and a small drawing in the
	fighter's own colours. By the clip's name (Animation/ExpressionClips and the six first emotes); a clip that is not here
	is silent. Duel/EmoteFx plays them and drops whatever is still to come when the gesture is cut short.

	Nothing is new: the sounds are cues that exist (Audio/SfxConfig), through the class's own voice where it has one, and the
	drawings are pooled parts (Vfx/FxParts) beside or above the body, gone within a second or two.
]]

local FxParts = require("../Vfx/FxParts")
local FxPool = require("../World/FxPool")
local FxTint = require("../Vfx/FxTint")
local Rig = require("../Feedback/Rig")

export type Sound = { at: number, cue: string, volume: number, limb: string?, pitch: number? }
export type Stage = { character: Model, root: BasePart, tint: FxTint.Tint }
export type Drawing = { at: number, draw: (stage: Stage) -> () }
export type Act = { sounds: { Sound }, drawings: { Drawing } }

local UP = Vector3.yAxis

local function feet(stage: Stage): Vector3
	return stage.root.Position - Vector3.new(0, 2.8, 0)
end

local function hand(stage: Stage, limb: string): Vector3
	local point = Rig.point(stage.character, limb)
	return if point then point.WorldPosition else stage.root.Position
end

local function mote(
	from: Vector3,
	to: Vector3,
	size: number,
	color: Color3,
	ms: number,
	waitMs: number?,
	shape: ("Block" | "Ball" | "Wedge")?
)
	FxParts.show({
		shape = shape or "Block",
		color = color,
		from = CFrame.new(from) * CFrame.Angles(math.random() * 3, math.random() * 3, 0),
		to = CFrame.new(to) * CFrame.Angles(math.random() * 6, math.random() * 6, 0),
		size = Vector3.one * size,
		grow = Vector3.one * size * 0.25,
		alpha = 0.1,
		ms = ms,
		waitMs = waitMs,
	})
end

-- Small lights thrown out from a place, all round.
local function scatter(
	at: Vector3,
	stage: Stage,
	count: number,
	reach: number,
	rise: number,
	ms: number
)
	for i = 1, count do
		local angle = i / count * math.pi * 2 + math.random() * 0.4
		local high = rise * (0.5 + math.random())
		local out = Vector3.new(math.cos(angle) * reach, high, math.sin(angle) * reach)
		local color = if i % 2 == 0 then stage.tint.core else stage.tint.glow
		mote(at, at + out, 0.2, color, ms, i % 3 * 30)
	end
end

local function dust(at: number): Drawing
	return {
		at = at,
		draw = function(stage: Stage)
			FxPool.burst("Dust", feet(stage), 4)
		end,
	}
end

-- A light held up in the class's own colour: one small star over the hand, which goes up, opens, and is gone.
local function flare(stage: Stage)
	local from = hand(stage, "RightHand") + UP * 1.4
	local top = from + UP * 9
	FxParts.show({
		shape = "Ball",
		color = stage.tint.core,
		from = CFrame.new(from),
		to = CFrame.new(top),
		size = Vector3.one * 0.5,
		grow = Vector3.one * 0.35,
		ms = 700,
	})
	for i = 1, 9 do
		local angle = i / 9 * math.pi * 2
		mote(
			top,
			top + Vector3.new(math.cos(angle) * 3, -1 + i % 3, math.sin(angle) * 3),
			0.26,
			if i % 2 == 0 then stage.tint.core else stage.tint.glow,
			900,
			680
		)
	end
end

-- The same sound `count` times, `every` seconds apart.
local function beats(
	cue: string,
	volume: number,
	from: number,
	every: number,
	count: number
): { Sound }
	local out: { Sound } = {}
	for i = 0, count - 1 do
		table.insert(out, { at = from + i * every, cue = cue, volume = volume })
	end
	return out
end

local function act(sounds: { Sound }?, drawings: { Drawing }?): Act
	local function inOrder(list: { any }): { any }
		table.sort(list, function(a, b)
			return a.at < b.at
		end)
		return table.freeze(list) :: any
	end
	local made: Act = { sounds = inOrder(sounds or {}), drawings = inOrder(drawings or {}) }
	return table.freeze(made) :: any
end

local EmoteActs: { [string]: Act } = {
	EmoteFlex = act({ { at = 0.45, cue = "GuardRaise", volume = 0.3 } }),
	EmoteCheer = act({ { at = 0.1, cue = "CrowdCheer", volume = 0.35, limb = "Chest" } }),
	EmoteFlare = act(
		{ { at = 0.3, cue = "WorldFlare", volume = 0.35, limb = "RightHand" } },
		{ { at = 0.28, draw = flare } }
	),
	EmoteWave = act({
		{ at = 0.3, cue = "MeleeWhoosh1", volume = 0.16, limb = "RightHand" },
		{ at = 1, cue = "MeleeWhoosh1", volume = 0.12, limb = "RightHand" },
	}),
	EmoteSalute = act({ { at = 0.32, cue = "GuardRaise", volume = 0.35, pitch = 1.15 } }),
	EmoteBeckon = act({
		{ at = 0.6, cue = "MeleeWhoosh1", volume = 0.14, limb = "RightHand" },
		{ at = 1.1, cue = "MeleeWhoosh1", volume = 0.14, limb = "RightHand" },
	}),
	EmoteClap = act({
		{ at = 0.5, cue = "WorldKnock", volume = 0.4, limb = "RightHand", pitch = 1.3 },
		{ at = 1.12, cue = "WorldKnock", volume = 0.4, limb = "RightHand", pitch = 1.3 },
		{ at = 1.74, cue = "WorldKnock", volume = 0.45, limb = "RightHand", pitch = 1.3 },
	}),
	EmoteShrug = act({ { at = 0.3, cue = "MeleeWhoosh2", volume = 0.12 } }),
	EmoteLaugh = act({ { at = 0.25, cue = "IdleVoice", volume = 0.8, limb = "Chest" } }),
	EmoteStretch = act({
		{ at = 0.4, cue = "IdleVoice", volume = 0.6, limb = "Chest", pitch = 0.9 },
	}),
	EmoteSit = act({ { at = 0.95, cue = "Footstep", volume = 0.6 } }, { dust(1) }),
	EmoteShadowbox = act({
		{ at = 0.24, cue = "MeleeWhoosh1", volume = 0.4 },
		{ at = 0.55, cue = "MeleeWhoosh1", volume = 0.4 },
		{ at = 0.84, cue = "MeleeWhoosh2", volume = 0.45 },
		{ at = 1.76, cue = "MeleeWhoosh3", volume = 0.5 },
	}),
	EmotePonder = act({ { at = 3, cue = "UltChime", volume = 0.25 } }, {
		{
			at = 3.05,
			draw = function(stage: Stage)
				local over = stage.root.Position + UP * 3.4
				FxParts.show({
					shape = "Ball",
					color = stage.tint.core,
					from = CFrame.new(over),
					to = CFrame.new(over + UP * 0.7),
					size = Vector3.one * 0.2,
					grow = Vector3.one * 0.55,
					alpha = 0.1,
					ms = 700,
				})
				scatter(over + UP * 0.4, stage, 5, 1, 0.5, 500)
			end,
		},
	}),
	EmoteKneel = act({ { at = 0.55, cue = "Footstep", volume = 0.7 } }, { dust(0.6) }),
	EmoteGroove = act(beats("WorldKnock", 0.2, 0.3, 0.5, 13)),
	EmotePushups = act(beats("Footstep", 0.35, 1.2, 0.86, 5), { dust(0.8) }),
	EmoteStillness = act({ { at = 1.1, cue = "HaloHum", volume = 0.3 } }, {
		{
			at = 1.6,
			draw = function(stage: Stage)
				FxParts.ring(feet(stage) + UP * 0.1, 3, stage.tint.glow, 1500, 0.6)
			end,
		},
		{
			at = 4,
			draw = function(stage: Stage)
				FxParts.ring(feet(stage) + UP * 0.1, 3, stage.tint.glow, 1500, 0.6)
			end,
		},
		{
			at = 6.2,
			draw = function(stage: Stage)
				FxParts.ring(feet(stage) + UP * 0.1, 3, stage.tint.glow, 1500, 0.6)
			end,
		},
	}),
	EmoteTwoStep = act(beats("WorldKnock", 0.2, 0.3, 0.6, 12), {
		{
			at = 4.1,
			draw = function(stage: Stage)
				scatter(feet(stage) + UP * 0.3, stage, 8, 2.4, 0.8, 700)
			end,
		},
	}),
	EmoteWhirl = act({
		{ at = 0.3, cue = "HubWings", volume = 0.35 },
		{ at = 1.1, cue = "MeleeWhoosh3", volume = 0.3 },
	}, {
		{
			at = 0.7,
			draw = function(stage: Stage)
				scatter(stage.root.Position, stage, 10, 3.4, 1.4, 900)
			end,
		},
		{
			at = 1.4,
			draw = function(stage: Stage)
				scatter(stage.root.Position, stage, 10, 3.4, 1.4, 900)
			end,
		},
	}),
	EmoteNap = act(beats("HubSnore", 0.45, 2.6, 2.4, 3), {
		{
			at = 2.8,
			draw = function(stage: Stage)
				local over = stage.root.Position - UP * 1.2
				for i = 1, 3 do
					local to = over + Vector3.new(i * 0.5, 1 + i * 0.7, 0)
					mote(over, to, 0.16 + i * 0.05, stage.tint.core, 1600, i * 350)
				end
			end,
		},
	}),
	EmoteThrone = act({ { at = 0.55, cue = "WorldReform", volume = 0.4 } }, {
		{
			-- the seat, drawn in light, for as long as it takes to sit down in it
			at = 0.5,
			draw = function(stage: Stage)
				local seat = stage.root.CFrame * CFrame.new(0, -1.7, 0.4)
				local function slab(size: Vector3, place: CFrame, color: Color3)
					FxParts.show({
						shape = "Block",
						color = color,
						from = seat * place * CFrame.new(0, -1.2, 0),
						to = seat * place,
						size = size * 0.6,
						grow = size,
						alpha = 0.45,
						ms = 6200,
						material = Enum.Material.Glass,
					})
				end
				slab(Vector3.new(2.6, 0.3, 2), CFrame.new(), stage.tint.glow)
				slab(Vector3.new(2.6, 4.6, 0.3), CFrame.new(0, 2, 1.1), stage.tint.glow)
				slab(Vector3.new(0.3, 1.2, 1.8), CFrame.new(1.5, 0.6, 0), stage.tint.core)
				slab(Vector3.new(0.3, 1.2, 1.8), CFrame.new(-1.5, 0.6, 0), stage.tint.core)
			end,
		},
	}),

	EmoteStoke = act({
		{ at = 0.4, cue = "MeleeWhoosh1", volume = 0.2 },
		{ at = 2.15, cue = "FireBreath", volume = 0.35, limb = "Chest" },
	}, {
		{
			at = 0.45,
			draw = function(stage: Stage)
				local left, right = hand(stage, "LeftHand"), hand(stage, "RightHand")
				local top = (left + right) / 2 + UP * 1.6
				for i = 0, 2 do
					mote(left, top, 0.3 + i * 0.08, stage.tint.glow, 260, i * 500, "Ball")
					mote(top, right, 0.3 + i * 0.08, stage.tint.core, 260, i * 500 + 240, "Ball")
				end
			end,
		},
		{
			at = 2.24,
			draw = function(stage: Stage)
				scatter(stage.root.Position + UP * 2.6, stage, 14, 3, 3, 800)
				FxPool.burst("Embers", stage.root.Position + UP * 2, 12, stage.tint.glow)
			end,
		},
	}),
	EmoteRekindle = act({
		{ at = 1.9, cue = "ChargeHum", volume = 0.3 },
		{ at = 2.8, cue = "FireBreath", volume = 0.45, limb = "Chest" },
	}, {
		{
			at = 0.9,
			draw = function(stage: Stage)
				FxPool.burst("Smoke", stage.root.Position, 3)
			end,
		},
		{
			at = 2.86,
			draw = function(stage: Stage)
				local at = stage.root.Position
				-- two wings, five feathers each, open behind the shoulders and gone
				for side = -1, 1, 2 do
					for i = 1, 5 do
						local root_ = stage.root.CFrame * CFrame.new(side * 0.6, 1, 0.9)
						local tip = stage.root.CFrame
							* CFrame.new(side * (1.6 + i * 0.85), 4.6 - i * 0.75, 1.4)
						FxParts.bar(
							root_.Position,
							tip.Position,
							0.22,
							if i % 2 == 0 then stage.tint.core else stage.tint.glow,
							900,
							0.15,
							i * 35
						)
					end
				end
				scatter(at, stage, 12, 3.4, 2.6, 900)
			end,
		},
	}),
	EmoteConduct = act({
		{ at = 0.68, cue = "VoltSwing", volume = 0.3, limb = "RightHand" },
		{ at = 1.4, cue = "VoltSwing", volume = 0.3, limb = "RightHand", pitch = 1.12 },
		{ at = 2.12, cue = "VoltSwing", volume = 0.35, limb = "RightHand", pitch = 1.25 },
		{ at = 3.05, cue = "VoltCast", volume = 0.35, limb = "Chest" },
	}, {
		{
			at = 3.1,
			draw = function(stage: Stage)
				local centre = stage.root.Position + UP * 1.4
				for side = -1, 1, 2 do
					local from = centre
					for i = 1, 4 do
						local to = centre
							+ stage.root.CFrame.RightVector * side * i * 1.1
							+ UP * ((i % 2) * 0.9 - 0.2)
						FxParts.bar(from, to, 0.1, stage.tint.glow, 240, 0, i * 30)
						from = to
					end
				end
			end,
		},
	}),
	EmoteEncore = act({
		{ at = 0.5, cue = "CrowdCheer", volume = 0.3 },
		{ at = 2.7, cue = "CrowdCheer", volume = 0.4 },
		{ at = 2.7, cue = "VoltCast", volume = 0.3 },
	}, {
		{
			at = 2.76,
			draw = function(stage: Stage)
				scatter(stage.root.Position + UP * 3, stage, 14, 3.2, 2, 900)
			end,
		},
	}),
	EmoteFirstSnow = act({ { at = 0.75, cue = "UltChime", volume = 0.25, limb = "RightHand" } }, {
		{
			at = 0.2,
			draw = function(stage: Stage)
				local over = hand(stage, "RightHand") + UP * 5
				mote(over, hand(stage, "RightHand") + UP * 1.6, 0.22, stage.tint.core, 900)
				for i = 1, 8 do
					local at = stage.root.Position
						+ Vector3.new((math.random() - 0.5) * 6, 4, (math.random() - 0.5) * 6)
					mote(at, at - UP * 6, 0.14, stage.tint.core, 2600, i * 260)
				end
			end,
		},
	}),
	EmoteStillLife = act({
		{ at = 0.85, cue = "RimeLand", volume = 0.3 },
		{ at = 3.92, cue = "WorldShatter", volume = 0.35 },
	}, {
		{
			at = 0.88,
			draw = function(stage: Stage)
				for i = 1, 7 do
					local angle = i / 7 * math.pi * 2
					local foot = feet(stage)
						+ Vector3.new(math.cos(angle) * 1.7, 0, math.sin(angle) * 1.7)
					FxParts.show({
						shape = "Wedge",
						color = stage.tint.core,
						from = CFrame.new(foot) * CFrame.Angles(0, -angle, 0),
						to = CFrame.new(foot + UP * 0.6) * CFrame.Angles(0, -angle, 0),
						size = Vector3.new(0.3, 0.3, 0.3),
						grow = Vector3.new(0.7, 1.4 + i % 3 * 0.5, 0.7),
						alpha = 0.35,
						ms = 3000,
						material = Enum.Material.Glass,
					})
				end
			end,
		},
		{
			at = 3.95,
			draw = function(stage: Stage)
				scatter(stage.root.Position, stage, 14, 3, 0.8, 700)
			end,
		},
	}),
	EmoteRaiseSun = act({
		{ at = 0.6, cue = "DawnIdle", volume = 0.6 },
		{ at = 2.6, cue = "DawnCast", volume = 0.3 },
	}, {
		{
			at = 1.1,
			draw = function(stage: Stage)
				local ahead = stage.root.CFrame * CFrame.new(0, -2, -1.6)
				FxParts.show({
					shape = "Ball",
					color = stage.tint.glow,
					from = ahead,
					to = stage.root.CFrame * CFrame.new(0, 4.4, -0.4),
					size = Vector3.one * 0.6,
					grow = Vector3.one * 1.5,
					alpha = 0.2,
					ms = 1900,
				})
			end,
		},
		{
			at = 2.9,
			draw = function(stage: Stage)
				scatter(stage.root.Position + UP * 4.4, stage, 12, 3.6, 0.6, 1000)
			end,
		},
	}),
	EmoteHighNoon = act({
		{ at = 0.68, cue = "DawnCast", volume = 0.35, limb = "RightHand" },
		{ at = 0.72, cue = "HubBell", volume = 0.25, limb = "RightHand" },
	}, {
		{
			at = 0.75,
			draw = function(stage: Stage)
				local top = stage.root.Position + UP * 4.6
				for i = 1, 8 do
					local angle = i / 8 * math.pi * 2
					local out = stage.root.CFrame.RightVector * math.cos(angle)
						+ UP * math.sin(angle)
					FxParts.bar(top + out * 0.7, top + out * 2.2, 0.12, stage.tint.glow, 1700, 0.2)
				end
				FxParts.show({
					shape = "Ball",
					color = stage.tint.core,
					from = CFrame.new(top),
					size = Vector3.one * 0.5,
					grow = Vector3.one * 1.1,
					alpha = 0.1,
					ms = 1800,
				})
			end,
		},
	}),

	VictoryCrowd = act({ { at = 0.45, cue = "CrowdCheer", volume = 0.35 } }),
	VictoryKnee = act({ { at = 0.4, cue = "Footstep", volume = 0.7 } }, { dust(0.45) }),
	VictoryDust = act({
		{ at = 0.5, cue = "MeleeWhoosh1", volume = 0.14 },
		{ at = 0.9, cue = "MeleeWhoosh1", volume = 0.14 },
	}),
	VictoryAscend = act({ { at = 0.5, cue = "UltChime", volume = 0.3 } }, {
		{
			at = 0.7,
			draw = function(stage: Stage)
				for i = 1, 3 do
					FxParts.ring(feet(stage) + UP * 0.1, 2 + i, stage.tint.glow, 900, 0.5, i * 220)
				end
			end,
		},
	}),
	VictoryEternal = act({ { at = 0.6, cue = "HubGong", volume = 0.25 } }),

	EnterKnuckles = act({
		{ at = 0.66, cue = "WorldKnock", volume = 0.35, limb = "RightHand", pitch = 0.8 },
	}),
	EnterStomp = act({ { at = 0.5, cue = "LandingStrike", volume = 0.4 } }, { dust(0.53) }),
	EnterTwirl = act({ { at = 0.3, cue = "MeleeWhoosh3", volume = 0.3 } }),
	EnterRise = act({ { at = 0.2, cue = "Footstep", volume = 0.7 } }, { dust(0.25) }),
	EnterKindle = act({ { at = 0.5, cue = "FireCast", volume = 0.35, limb = "RightHand" } }, {
		{
			at = 0.5,
			draw = function(stage: Stage)
				local at = hand(stage, "RightHand") + UP * 0.7
				FxParts.show({
					shape = "Ball",
					color = stage.tint.glow,
					from = CFrame.new(at),
					size = Vector3.one * 0.15,
					grow = Vector3.one * 0.85,
					alpha = 0.15,
					ms = 1050,
				})
				scatter(at, stage, 6, 0.9, 1.2, 900)
			end,
		},
		{
			at = 1.62,
			draw = function(stage: Stage)
				scatter(hand(stage, "RightHand"), stage, 10, 2.4, 0.8, 600)
			end,
		},
	}),
	EnterDescend = act({ { at = 0.1, cue = "HubWings", volume = 0.35 } }, {
		{
			at = 0.2,
			draw = function(stage: Stage)
				for i = 1, 8 do
					local angle = i / 8 * math.pi * 2
					local foot = feet(stage)
						+ Vector3.new(math.cos(angle) * 1.6, 7, math.sin(angle) * 1.6)
					FxParts.bar(foot, foot - UP * 2.4, 0.08, stage.tint.glow, 900, 0.4, i * 110)
				end
			end,
		},
		dust(1.6),
	}),
	EnterSovereign = act({ { at = 0.48, cue = "LandingRumble", volume = 0.5 } }, {
		{
			at = 0.52,
			draw = function(stage: Stage)
				local at = feet(stage)
				FxParts.ring(at + UP * 0.1, 6, stage.tint.glow, 600, 0.4)
				for i = 1, 7 do
					local angle = i / 7 * math.pi * 2
					local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
					local tip = at + out * (3.4 + i % 3)
					FxParts.bar(at + out * 1.2, tip, 0.18, stage.tint.core, 900, 0.1, i % 3 * 40)
				end
				FxPool.burst("Dust", at, 8)
			end,
		},
	}),
}

return table.freeze(EmoteActs)
