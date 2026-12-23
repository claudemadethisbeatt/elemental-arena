--!strict
--[[
	What an awakened Volt Herald, Rime Warden or Dawn Templar wears while it lasts; the Inferno Brawler's armoured arm and
	wing are InfernoAscension's own. InfernoAscension keeps the time for all of them (it starts them, pulses them before the
	end, dissolves and removes them), so a form only builds its parts and says how they move.

	  Volt    two forked rods over the shoulders with a live arc between them, and three shards that orbit him, always late
	  Rime    a crown of standing ice, plates on both shoulders, and four long panes behind like a coat that never folds
	  Dawn    a ring of light behind the head and six blades fanned from the back; they open when he moves in anger
	  Tidal   two ribbons of water turning about the body

	Everything is welded to the fighter's own limbs, weightless and untouchable, and nothing covers the face. `animate` is
	told how long it has been worn, how hard it flares (0 to 1.5) and whether its owner is running.
]]

local FxParts = require("./FxParts")

export type Ink = { core: Color3, glow: Color3, accent: Color3 }
export type Maker = {
	ink: Ink,
	limb: (name: string) -> BasePart?,
	-- a part welded to `to` at `offset`; the weld comes back too, for whoever moves it
	hang: (
		name: string,
		to: BasePart,
		offset: CFrame,
		size: Vector3,
		color: Color3,
		material: Enum.Material,
		transparency: number
	) -> (Part, Weld),
	lamp: (to: BasePart, color: Color3, range: number, brightness: number) -> (),
	dust: (
		to: BasePart,
		rate: number,
		from: Color3,
		into: Color3,
		options: { [string]: any }
	) -> (),
}
export type Animate = (t: number, flare: number, running: boolean) -> ()
type Build = (Maker) -> Animate?

local AwakenedForms = {}

local GLASS, NEON, METAL = Enum.Material.Glass, Enum.Material.Neon, Enum.Material.Metal

-- Two lights where the eyes are, just proud of the face so the face itself stays readable.
local function eyes(make: Maker, color: Color3, tall: number)
	local head = make.limb("Head")
	if not head then
		return
	end
	local size = head.Size
	for side = -1, 1, 2 do
		make.hang(
			"Eye",
			head,
			CFrame.new(side * size.X * 0.26, size.Y * 0.12, -size.Z * 0.51),
			Vector3.new(0.22, tall, 0.04),
			color,
			NEON,
			0.05
		)
	end
	make.lamp(head, color, 6, 1)
end

local function volt(make: Maker): Animate?
	local torso = make.limb("UpperTorso")
	if not torso then
		return nil
	end
	local ink = make.ink
	eyes(make, ink.glow, 0.05)
	local dark = ink.accent:Lerp(Color3.fromRGB(26, 28, 40), 0.7)
	local tips: { Part } = {}
	local rods: { { weld: Weld, side: number, fork: number } } = {}
	for side = -1, 1, 2 do
		-- a rod up from behind the shoulder and its shorter fork
		for fork = 0, 1 do
			local long = if fork == 0 then 3.4 else 1.7
			local rod, weld = make.hang(
				"Rod",
				torso,
				CFrame.identity,
				Vector3.new(0.16, long, 0.16),
				dark,
				METAL,
				0
			)
			table.insert(rods, { weld = weld, side = side, fork = fork })
			local tip = make.hang(
				"RodTip",
				rod,
				CFrame.new(0, long / 2, 0),
				Vector3.new(0.28, 0.34, 0.28),
				ink.glow,
				NEON,
				0.05
			)
			if fork == 0 then
				table.insert(tips, tip)
			end
		end
	end
	local shards: { Weld } = {}
	for i = 1, 3 do
		local _, weld = make.hang(
			"Shard",
			torso,
			CFrame.identity,
			Vector3.new(0.22, 0.9, 0.22),
			if i == 2 then ink.core else ink.glow,
			NEON,
			0.15
		)
		shards[i] = weld
	end
	make.lamp(torso, ink.glow, 9, 1.1)
	for _, name in { "LeftHand", "RightHand" } do
		local hand = make.limb(name)
		if hand then
			make.dust(
				hand,
				14,
				ink.core,
				ink.accent,
				{ size = 0.16, speed = 6, life = 0.25, spread = 180 }
			)
		end
	end
	local arcAt = 0
	return function(t, flare, running)
		for _, rod in rods do
			local open = 24 + 16 * flare + (if running then 10 else 0)
			local lean = CFrame.new(rod.side * 0.75, 0.5, 0.62)
				* CFrame.Angles(math.rad(26), 0, math.rad(-rod.side * (open + rod.fork * 34)))
			rod.weld.C0 = lean * CFrame.new(0, if rod.fork == 0 then 1.7 else 1.5, 0)
		end
		for i, weld in shards do
			-- they lag, catch up, and lag again
			local jump = math.floor(t * 2.2 + i / 3) / 2.2
			local late = jump + math.min(1, (t - jump) * 6) / 2.2
			local angle = late * 2.6 + i * math.pi * 2 / 3
			weld.C0 = CFrame.new(
				math.cos(angle) * (2.5 + flare),
				0.4 + math.sin(t * 3 + i) * 0.5,
				math.sin(angle) * (2.5 + flare)
			) * CFrame.Angles(t * 5, 0, t * 3 + i)
		end
		if t >= arcAt and #tips == 2 then
			arcAt = t + 0.09 + math.random() * 0.12
			local one, two = tips[1].Position, tips[2].Position
			local middle = (one + two) / 2
				+ Vector3.new(math.random() - 0.5, math.random() * 0.8, math.random() - 0.5)
			FxParts.bar(one, middle, 0.1, ink.core, 90, 0.05)
			FxParts.bar(middle, two, 0.1, ink.glow, 90, 0.05)
		end
	end
end

local function rime(make: Maker): Animate?
	local torso, head = make.limb("UpperTorso"), make.limb("Head")
	if not (torso and head) then
		return nil
	end
	local ink = make.ink
	eyes(make, ink.core, 0.07)
	-- the crown: seven spikes standing free of the head, tallest in front
	for i = -3, 3 do
		local angle = math.rad(i * 26)
		local tall = 1.15 - math.abs(i) * 0.18
		make.hang(
			"Crown",
			head,
			CFrame.new(
				math.sin(angle) * 0.78,
				head.Size.Y * 0.5 + tall * 0.45,
				-math.cos(angle) * 0.7
			)
				* CFrame.Angles(0, -angle, 0)
				* CFrame.Angles(math.rad(-16), 0, 0)
				* CFrame.Angles(0, math.rad(45), 0),
			Vector3.new(0.2, tall, 0.2),
			if i % 2 == 0 then ink.core else ink.glow,
			GLASS,
			0.2
		)
	end
	-- plates on the shoulders, three deep
	for _, name in { "LeftUpperArm", "RightUpperArm" } do
		local arm = make.limb(name)
		if arm then
			local side = if name == "LeftUpperArm" then -1 else 1
			for i = 1, 3 do
				make.hang(
					"Plate",
					arm,
					CFrame.new(side * (0.18 + i * 0.2), arm.Size.Y * 0.55 - i * 0.06, 0)
						* CFrame.Angles(0, 0, math.rad(-side * (18 + i * 22))),
					Vector3.new(0.18, 1.5 - i * 0.26, 1.35 - i * 0.2),
					if i == 1 then ink.accent elseif i == 2 then ink.glow else ink.core,
					GLASS,
					0.15 + i * 0.08
				)
			end
		end
	end
	-- the coat: four panes that hang and barely stir
	local panes: { Weld } = {}
	for i = 1, 4 do
		local _, weld = make.hang(
			"Pane",
			torso,
			CFrame.identity,
			Vector3.new(0.72, 3.6 - math.abs(i - 2.5) * 0.5, 0.08),
			if i % 2 == 0 then ink.glow else ink.accent,
			GLASS,
			0.3
		)
		panes[i] = weld
	end
	make.lamp(torso, ink.glow, 8, 0.8)
	-- breath, and cold falling off the hands
	make.dust(head, 6, ink.core, ink.glow, {
		size = 0.5,
		speed = 2,
		life = 0.9,
		spread = 14,
		front = true,
		soft = true,
	})
	for _, name in { "LeftHand", "RightHand" } do
		local hand = make.limb(name)
		if hand then
			make.dust(hand, 9, ink.core, ink.glow, {
				size = 0.45,
				speed = 1,
				life = 0.9,
				spread = 30,
				fall = 5,
				soft = true,
			})
		end
	end
	return function(t, flare, running)
		local lift = (if running then 34 else 7) + 26 * flare
		for i, weld in panes do
			local out = i - 2.5
			local stir = math.sin(t * 0.9 + i * 0.8) * 2
			weld.C0 = CFrame.new(out * 0.5, 0.55, 0.56)
				* CFrame.Angles(
					math.rad(lift + stir),
					math.rad(-out * 6),
					math.rad(out * (4 + 9 * flare))
				)
				* CFrame.new(0, -1.75, 0)
		end
	end
end

local function dawn(make: Maker): Animate?
	local torso, head = make.limb("UpperTorso"), make.limb("Head")
	if not (torso and head) then
		return nil
	end
	local ink = make.ink
	eyes(make, ink.glow, 0.08)
	-- the ring behind the head: twelve short bars, never a disc, so the head stays in front of open sky
	local halo: { Weld } = {}
	for i = 1, 12 do
		local _, weld = make.hang(
			"Halo",
			head,
			CFrame.identity,
			Vector3.new(0.62, 0.1, 0.1),
			if i % 3 == 0 then ink.core else ink.glow,
			NEON,
			0.1
		)
		halo[i] = weld
	end
	-- six blades, three a side, points down and out
	local blades: { { weld: Weld, side: number, row: number, long: number } } = {}
	for side = -1, 1, 2 do
		for row = 1, 3 do
			local long = 4.2 - row * 0.6
			local blade, weld = make.hang(
				"Blade",
				torso,
				CFrame.identity,
				Vector3.new(0.42, long, 0.08),
				if row == 2 then ink.core else ink.glow,
				NEON,
				0.28
			)
			make.hang(
				"Spine",
				blade,
				CFrame.new(0, 0, 0.06),
				Vector3.new(0.1, long * 1.04, 0.08),
				ink.accent,
				METAL,
				0
			)
			table.insert(blades, { weld = weld, side = side, row = row, long = long })
		end
	end
	for _, name in { "LeftLowerArm", "RightLowerArm" } do
		local arm = make.limb(name)
		if arm then
			make.hang(
				"Bracer",
				arm,
				CFrame.new(0, 0.1, 0),
				Vector3.new(arm.Size.X * 1.2, 0.5, arm.Size.Z * 1.2),
				ink.accent,
				METAL,
				0
			)
			make.hang(
				"BracerLight",
				arm,
				CFrame.new(0, -0.2, 0),
				Vector3.new(arm.Size.X * 1.24, 0.08, arm.Size.Z * 1.24),
				ink.core,
				NEON,
				0.05
			)
		end
	end
	make.lamp(torso, ink.glow, 11, 1.1)
	make.dust(
		torso,
		8,
		ink.core,
		ink.glow,
		{ size = 0.14, speed = 2, life = 1.4, spread = 180, fall = -1.5 }
	)
	return function(t, flare, running)
		for i, weld in halo do
			local angle = i / 12 * math.pi * 2 + t * 0.35
			local radius = 1.2 + 0.25 * flare
			weld.C0 = CFrame.new(math.cos(angle) * radius, 0.2 + math.sin(angle) * radius, 0.85)
				* CFrame.Angles(0, 0, angle + math.pi / 2)
		end
		local open = math.min(1, flare) + (if running then 0.25 else 0)
		for _, blade in blades do
			-- folded they point at the ground like a cloak; opened they stand out like a sunrise
			local folded, spread = 158 - blade.row * 13, 96 - blade.row * 30
			local turn = folded + (spread - folded) * math.min(1, open)
			local breath = math.sin(t * 1.3 + blade.row) * 2
			blade.weld.C0 = CFrame.new(blade.side * 0.35, 0.55, 0.62)
				* CFrame.Angles(math.rad(10), 0, math.rad(-blade.side * (turn + breath)))
				* CFrame.new(0, blade.long / 2 + 0.3, 0)
		end
	end
end

local function tidal(make: Maker): Animate?
	local torso = make.limb("UpperTorso")
	if not torso then
		return nil
	end
	local ink = make.ink
	eyes(make, ink.glow, 0.07)
	local beads: { Weld } = {}
	for i = 1, 14 do
		local _, weld = make.hang(
			"Ribbon",
			torso,
			CFrame.identity,
			Vector3.new(0.7, 0.34, 0.12),
			if i % 2 == 0 then ink.glow else ink.accent,
			GLASS,
			0.25
		)
		beads[i] = weld
	end
	make.lamp(torso, ink.glow, 8, 0.8)
	return function(t, flare)
		for i, weld in beads do
			local strand = i % 2
			local angle = t * 2.2 + i * 0.28 + strand * math.pi
			local wide = 2 + 0.6 * flare + 0.2 * math.sin(t * 3 + i)
			weld.C0 = CFrame.new(
				math.cos(angle) * wide,
				-1.4 + (i / 14) * 3.2,
				math.sin(angle) * wide
			) * CFrame.Angles(0, -angle + math.pi / 2, 0.25)
		end
	end
end

AwakenedForms.OF = table.freeze({
	VoltHerald = volt,
	RimeWarden = rime,
	DawnTemplar = dawn,
	TidalDuelist = tidal,
}) :: { [string]: Build }

return table.freeze(AwakenedForms)
