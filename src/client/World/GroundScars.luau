--!strict
--[[
	Craters and scorch marks. Each scar is a pooled set of thin pieces laid on the surface that was hit, along its
	normal: an uneven patch, crooked radial cracks, heaved rubble and a glow that cools. Whose power it was shows in how the
	same pieces are laid (LAYOUTS): Inferno's is burnt ground that licks outward, volcanic glass where there was stone;
	Volt's forks like lightning in wood and is soon gone; Rime's is a sheet of frost broken off jagged, which melts from
	its edge; Dawn's is a figure of the sun let into the stone. No patch is a disc, and no two of one class are alike but
	Dawn's. The preset caps how many exist and how long they last; a new one over the cap replaces the oldest. Slots sit at slightly different heights, so overlapping
	scars never share a plane.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FxPool = require("./FxPool")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Quality = require("./Quality")
local Timings = require(ReplicatedStorage.Shared.Config.Timings)

local CRACKS = 9
local RUBBLE = 7
local PATCHES = 6
local LIFE = Ms.seconds(Timings.scarMs)
local FADE = Ms.seconds(Timings.scarFadeMs)
local GLOW = Ms.seconds(3200) -- how long the cracks take to cool

-- Whose scar it is, and in what light. nil for one nobody's power made.
export type Look = { class: string?, core: Color3, glow: Color3 }
-- How one class's pieces lie: for crack `i` of a scar of `radius`, its frame on the ground, its length and its width.
type Arm = (i: number, radius: number) -> (CFrame, number, number)
-- And for piece `i` of the patch in its middle: its frame, its size (the first number is how thick) and its shape; nil for
-- one that is not needed.
type Patch = (i: number, radius: number) -> (CFrame?, Vector3, Enum.PartType)
type Layout = {
	arm: Arm,
	patch: Patch,
	burns: boolean, -- it takes the colour of what grew there, charred
	melts: boolean, -- it draws in as it goes
	lasts: number, -- of the time a mark stays
	coreSkin: Enum.Material,
	coreColor: Color3,
	crackSkin: Enum.Material,
	crackColor: Color3,
	rubble: boolean,
	glowWidth: number,
}

type Slot = {
	at: Vector3,
	patch: { Part },
	sizes: { Vector3 },
	lasts: number,
	melts: boolean,
	cracks: { Part },
	glows: { Part },
	rubble: { Part },
	age: number,
	bornAt: number,
	live: boolean,
	heat: number,
	lift: number,
}

local GroundScars = {}

local folder: Instance
local slots: { Slot } = {}
local sinceFade = 0

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.IgnoreWater = true
params.RespectCanCollide = true -- decoration and effects are looked through

function GroundScars.start(parent: Instance)
	folder = parent
end

local function turned(angle: number): CFrame
	return CFrame.Angles(0, angle, 0)
end

local FLAT = CFrame.Angles(0, 0, math.pi / 2) -- a piece on its side: its X is up
local BLOCK, WEDGE = Enum.PartType.Block, Enum.PartType.Wedge
local THICK = 0.06

-- Slabs thrown over one another any way, and two licks that run out past them.
local function burnt(i: number, radius: number): (CFrame?, Vector3, Enum.PartType)
	local angle = math.random() * math.pi * 2
	if i <= 4 then
		local far = if i == 1 then 0 else radius * (0.28 + math.random() * 0.22)
		local long = radius * (if i == 1 then 1.05 else 0.5 + math.random() * 0.4)
		return turned(i * 1.7 + angle * 0.2) * CFrame.new(0, 0.004 * i, -far) * turned(angle) * FLAT,
			Vector3.new(THICK, long * (0.6 + math.random() * 0.35), long),
			BLOCK
	end
	local long = radius * (0.7 + math.random() * 0.4)
	return turned(angle) * CFrame.new(0, 0.02, -radius * 0.3 - long / 2) * FLAT,
		Vector3.new(THICK, radius * (0.3 + math.random() * 0.25), long),
		WEDGE
end

local BROKEN: Layout = {
	patch = burnt,
	burns = false,
	melts = false,
	lasts = 1,
	arm = function(i, radius)
		local long = radius * (0.55 + math.random() * 0.5)
		return turned((i + math.random() * 0.5) / CRACKS * math.pi * 2) * CFrame.new(
			0,
			i % 2 * 0.012,
			-radius * 0.12 - long / 2
		) * turned((math.random() - 0.5) * 0.35),
			long,
			radius * (0.05 + math.random() * 0.05)
	end,
	coreSkin = Enum.Material.Slate,
	coreColor = Color3.fromRGB(34, 28, 30),
	crackSkin = Enum.Material.Slate,
	crackColor = Color3.fromRGB(26, 22, 26),
	rubble = true,
	glowWidth = 0.018,
}

local strokeTurn = 0

local LAYOUTS: { [string]: Layout } = {
	InfernoBrawler = {
		arm = BROKEN.arm,
		patch = burnt,
		burns = true,
		melts = false,
		lasts = 1,
		coreSkin = Enum.Material.Glass, -- the ground itself, melted and set
		coreColor = Color3.fromRGB(26, 16, 18),
		crackSkin = Enum.Material.CrackedLava,
		crackColor = Color3.fromRGB(44, 24, 22),
		rubble = true,
		glowWidth = 0.03,
	},
	VoltHerald = {
		-- three strokes, and two branches off each: no two forks at the same place
		arm = function(i, radius)
			local stroke = math.floor((i - 1) / 3)
			local part = (i - 1) % 3
			if part == 0 then
				strokeTurn = stroke * math.pi * 2 / 3 + math.random() * 0.7
			end
			local trunk = turned(strokeTurn) -- its branches come right after a stroke, and grow out of it
			if part == 0 then
				local long = radius * 1.1
				return trunk * CFrame.new(0, 0, -long / 2), long, radius * 0.045
			end
			local long = radius * (0.4 + math.random() * 0.25)
			local from = radius * (0.35 + part * 0.22)
			local lean = (if part == 1 then 1 else -1) * (0.5 + math.random() * 0.35)
			return trunk * CFrame.new(0, 0.012 * part, -from) * turned(lean) * CFrame.new(
				0,
				0,
				-long / 2
			),
				long,
				radius * 0.03
		end,
		-- hardly a patch at all: where it went in
		patch = function(i, radius)
			if i > 3 then
				return nil, Vector3.one, BLOCK
			end
			local long = radius * (0.12 + 0.1 * i)
			return turned(i * 2.1 + math.random())
				* CFrame.new(0, 0.004 * i, -radius * 0.08 * i)
				* FLAT,
				Vector3.new(THICK, long * 0.55, long),
				BLOCK
		end,
		burns = false,
		melts = false,
		lasts = 0.2,
		coreSkin = Enum.Material.Slate,
		coreColor = Color3.fromRGB(24, 26, 40),
		crackSkin = Enum.Material.Slate,
		crackColor = Color3.fromRGB(28, 30, 46),
		rubble = false,
		glowWidth = 0.024,
	},
	RimeWarden = {
		-- six arms, no two as long, and a bar across every other one
		arm = function(i, radius)
			if i <= 6 then
				local long = radius * (0.72 + math.random() * 0.4)
				local turn = i * math.pi / 3 + (math.random() - 0.5) * 0.3
				return turned(turn) * CFrame.new(0, i % 2 * 0.012, -long / 2), long, radius * 0.07
			end
			return turned((i - 6) * math.pi * 2 / 3)
				* CFrame.new(0, 0.024, -radius * 0.62)
				* turned(math.pi / 2),
				radius * 0.56,
				radius * 0.05
		end,
		-- splinters of a sheet, their points outward
		patch = function(i, radius)
			local long = radius * (0.6 + math.random() * 0.55)
			local angle = (i + (math.random() - 0.5) * 0.7) / PATCHES * math.pi * 2
			return turned(angle) * CFrame.new(0, 0.004 * i, -long / 2) * FLAT,
				Vector3.new(THICK, radius * (0.4 + math.random() * 0.35), long),
				WEDGE
		end,
		burns = false,
		melts = true,
		lasts = 0.85,
		coreSkin = Enum.Material.Ice,
		coreColor = Color3.fromRGB(196, 226, 240),
		crackSkin = Enum.Material.Glacier,
		crackColor = Color3.fromRGB(176, 214, 236),
		rubble = true,
		glowWidth = 0.02,
	},
	DawnTemplar = {
		-- a ring of nine straight pieces, inlaid
		arm = function(i, radius)
			local side = 2 * radius * 0.78 * math.tan(math.pi / CRACKS)
			return turned(i / CRACKS * math.pi * 2)
				* CFrame.new(0, i % 2 * 0.006, -radius * 0.78)
				* turned(math.pi / 2),
				side * 1.02,
				radius * 0.09
		end,
		-- two squares, one turned in the other
		patch = function(i, radius)
			if i > 2 then
				return nil, Vector3.one, BLOCK
			end
			local side = radius * 0.86
			return turned(i * math.pi / 4) * CFrame.new(0, 0.004 * i, 0) * FLAT,
				Vector3.new(THICK, side, side),
				BLOCK
		end,
		burns = false,
		melts = false,
		lasts = 0.9,
		coreSkin = Enum.Material.Marble,
		coreColor = Color3.fromRGB(214, 188, 128),
		crackSkin = Enum.Material.Marble,
		crackColor = Color3.fromRGB(196, 156, 84),
		rubble = false,
		glowWidth = 0.035,
	},
}
GroundScars.LAYOUTS = LAYOUTS

local function piece(name: string, material: Enum.Material, color: Color3): Part
	local part = FxPool.plain(name)
	part.Material = material
	part.Color = color
	part.Transparency = 1
	part.Parent = folder
	return part
end

local function newSlot(index: number): Slot
	local slot: Slot = {
		at = Vector3.zero,
		patch = {},
		sizes = {},
		lasts = 1,
		melts = false,
		cracks = {},
		glows = {},
		rubble = {},
		age = 0,
		bornAt = 0,
		live = false,
		heat = 0,
		lift = 0.05 + (index % 8) * 0.024,
	}
	for _ = 1, PATCHES do
		table.insert(
			slot.patch,
			piece("ScarPatch", Enum.Material.Slate, Color3.fromRGB(34, 28, 30))
		)
	end
	for _ = 1, CRACKS do
		table.insert(
			slot.cracks,
			piece("ScarCrack", Enum.Material.Slate, Color3.fromRGB(26, 22, 26))
		)
		table.insert(
			slot.glows,
			piece("ScarGlow", Enum.Material.Neon, Color3.fromRGB(255, 120, 44))
		)
	end
	for _ = 1, RUBBLE do
		table.insert(
			slot.rubble,
			piece("ScarRubble", Enum.Material.Slate, Color3.fromRGB(96, 90, 92))
		)
	end
	return slot
end

-- Ground that something grows on, or that takes a colour.
local GROWS: { [string]: boolean } =
	{ Grass = true, LeafyGrass = true, Ground = true, Mud = true, Sand = true }
local ASH = Color3.fromRGB(26, 20, 18)
local PATCH_CLEAR = 0.22

-- Places where scars stay for as long as somebody keeps them (a duel's floor).
local keeping: { [{}]: { at: Vector3, radius: number, since: number } } = {}

local function kept(slot: Slot): boolean
	local at = slot.at
	for _, place in keeping do
		if slot.bornAt >= place.since and (at - place.at).Magnitude < place.radius then
			return true
		end
	end
	return false
end

-- Keep every scar made from now on within `radius` of `at` until the returned function is called; then they fade like
-- the rest.
function GroundScars.keep(at: Vector3, radius: number): () -> ()
	local key = {}
	keeping[key] = { at = at, radius = radius, since = os.clock() }
	return function()
		keeping[key] = nil
	end
end

local function take(): Slot
	local cap = Quality.preset.maxScars
	local oldest: Slot? = nil
	local live = 0
	for _, slot in slots do
		if slot.live then
			live += 1
			if oldest == nil or slot.age > (oldest :: Slot).age then
				oldest = slot
			end
		end
	end
	if live >= cap and oldest then
		return oldest
	end
	for _, slot in slots do
		if not slot.live then
			return slot
		end
	end
	local made = newSlot(#slots)
	table.insert(slots, made)
	return made
end

-- Stamp a scar on whatever is under `at`. Returns where it landed, or nil over water or empty air.
function GroundScars.stamp(
	at: Vector3,
	radius: number,
	heat: number,
	ignore: { Instance },
	look: Look?
): RaycastResult?
	params.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(at + Vector3.new(0, 1, 0), Vector3.new(0, -12, 0), params)
	if not hit or hit.Normal.Y < 0.35 then
		return nil
	end
	local slot = take()
	slot.age = 0
	slot.bornAt = os.clock()
	slot.live = true
	slot.heat = heat
	local up = hit.Normal
	local side = if math.abs(up.X) > 0.9 then Vector3.zAxis else Vector3.xAxis
	local right = side:Cross(up).Unit
	local frame = CFrame.fromMatrix(hit.Position + up * slot.lift, right, up)
		* CFrame.Angles(0, math.random() * 6.28, 0)

	local layout = (if look and look.class then LAYOUTS[look.class] else nil) or BROKEN
	local lightColor = if look then look.glow else Color3.fromRGB(255, 120, 44)
	local stone = hit.Material
	local tint = if hit.Instance:IsA("Terrain")
		then workspace.Terrain:GetMaterialColor(stone)
		else (hit.Instance :: BasePart).Color
	local charred = layout.burns and GROWS[stone.Name] == true
	slot.at, slot.lasts, slot.melts = hit.Position, layout.lasts, layout.melts
	for i, part in slot.patch do
		local place, size, shape = layout.patch(i, radius)
		slot.sizes[i] = size
		part.Shape = shape
		part.Size = size
		-- what grew here is ash now; on stone the ground itself has melted and set
		part.Material = if charred then Enum.Material.Sand else layout.coreSkin
		part.Color = if charred
			then tint:Lerp(ASH, 0.8 + 0.12 * math.random())
			else layout.coreColor
		part.CFrame = if place then frame * CFrame.new(0, -0.02, 0) * place else frame
		part.Transparency = if place then PATCH_CLEAR else 1
	end
	for i = 1, CRACKS do
		local place, long, wide = layout.arm(i, radius)
		local arm = frame * place
		local crack, glow = slot.cracks[i], slot.glows[i]
		crack.Material, crack.Color = layout.crackSkin, layout.crackColor
		crack.Size = Vector3.new(wide, 0.08, long)
		crack.CFrame = arm
		crack.Transparency = 0.05
		glow.Color = lightColor
		glow.Size = Vector3.new(radius * layout.glowWidth + 0.03, 0.09, long * 0.72)
		glow.CFrame = arm * CFrame.new(0, 0.012, long * 0.1)
		glow.Transparency = if heat > 0 then 0.1 else 1
	end
	for i, rock in slot.rubble do
		local turn = (i + math.random() * 0.6) / RUBBLE * math.pi * 2
		local big = radius * (0.09 + math.random() * 0.1)
		rock.Size = Vector3.new(big * 1.3, big, big * 1.1)
		rock.CFrame = frame
			* CFrame.Angles(0, turn, 0)
			* CFrame.new(0, big * 0.12, -radius * (0.72 + math.random() * 0.25))
			* CFrame.Angles(0.5 + math.random() * 0.5, math.random() * 3, math.random())
		rock.Color = tint
		rock.Transparency = if radius > 3 and layout.rubble then 0 else 1
	end
	return hit
end

function GroundScars.step(dt: number)
	sinceFade += dt
	if sinceFade < 0.08 then
		return
	end
	local passed = sinceFade
	sinceFade = 0
	local longer = Quality.preset.scarTime
	local whole, fading, glowing = LIFE * longer, FADE * longer, GLOW * longer
	-- a lower preset has no use for the last ones: they go once they are done
	local last = slots[#slots]
	if #slots > Quality.preset.maxScars and not last.live then
		table.remove(slots)
		for _, list in { last.patch, last.cracks, last.glows, last.rubble } do
			for _, part in list do
				part:Destroy()
			end
		end
	end
	for _, slot in slots do
		if slot.live then
			slot.age += passed
			local life, fade = whole * slot.lasts, fading * slot.lasts
			if next(keeping) and slot.age > life - fade and kept(slot) then
				slot.age = life - fade -- cooled, but not going
			end
			local cooled = math.clamp(slot.age / glowing, 0, 1)
			local gone = math.clamp((slot.age - (life - fade)) / fade, 0, 1)
			if slot.heat > 0 and slot.age < glowing + 0.3 then
				for _, glow in slot.glows do
					glow.Transparency = 0.1 + 0.9 * cooled
				end
			end
			if gone > 0 then
				for i, part in slot.patch do
					part.Transparency =
						math.max(part.Transparency, PATCH_CLEAR + (1 - PATCH_CLEAR) * gone)
					if slot.melts then
						local size = slot.sizes[i]
						local left = 1 - 0.55 * gone
						part.Size = Vector3.new(size.X, size.Y * left, size.Z * left)
					end
				end
				for _, crack in slot.cracks do
					crack.Transparency = 0.05 + 0.95 * gone
				end
				for _, rock in slot.rubble do
					rock.Transparency = math.max(rock.Transparency, gone)
				end
			end
			if gone >= 1 then
				slot.live = false
			end
		end
	end
end

return GroundScars
