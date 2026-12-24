--!strict
--[[
	Simple people, made once and used again wherever somebody is needed. A plain one (the crowd of a duel) is a coat, a head
	and two arms, six parts in all. One of the shrine's own (`take(true)`) is seen from near: two legs that walk, a face, hair
	and the clothes of a trade.

	  traveller  a straw hat, a scarf down the back, a satchel
	  keeper     a headband, a sash and a long robe, and a lantern that is always lit
	  merchant   a bun, an apron, and everything they own on their back
	  elder      a white beard, a shawl and a stick

	They are scenery on this screen only: nothing collides, nothing is a Humanoid, and all of them are moved together in one
	call.
]]

local Figures = {}

type Limb = "body" | "head" | "legs" | "leftLeg" | "rightLeg" | "leftArm" | "rightArm"
type Paint = "coat" | "dark" | "shade" | "skin" | "hair" | "trim" | "straw" | "eye" | "glow"
type Row = { limb: Limb, size: Vector3, at: CFrame, paint: Paint, shape: string? }
type Piece = { part: Part, limb: Limb, at: CFrame }
export type Figure = {
	pieces: { Piece },
	tall: number,
	inUse: boolean,
	rich: boolean,
	trade: number, -- of the four; 0 for a plain one
}
-- What a body does beside standing: the turn and tilt of the head, how far the legs swing, an arm of its own. Radians, and
-- `right` like `arms`.
export type Life = { yaw: number?, nod: number?, swing: number?, right: number? }

local COATS = {
	Color3.fromRGB(120, 46, 40),
	Color3.fromRGB(58, 72, 110),
	Color3.fromRGB(92, 98, 66),
	Color3.fromRGB(150, 118, 66),
	Color3.fromRGB(70, 62, 74),
	Color3.fromRGB(58, 104, 102),
}
local SKINS =
	{ Color3.fromRGB(226, 188, 158), Color3.fromRGB(176, 128, 96), Color3.fromRGB(116, 80, 60) }
local HAIRS =
	{ Color3.fromRGB(46, 34, 30), Color3.fromRGB(112, 70, 40), Color3.fromRGB(24, 26, 34) }
local TRIMS = {
	Color3.fromRGB(214, 170, 82),
	Color3.fromRGB(196, 92, 60),
	Color3.fromRGB(222, 214, 196),
	Color3.fromRGB(96, 148, 140),
}
local PAINT: { [string]: Color3 } = {
	straw = Color3.fromRGB(206, 178, 118),
	eye = Color3.fromRGB(28, 24, 26),
	glow = Color3.fromRGB(255, 206, 128),
}
local WHITE = Color3.fromRGB(226, 224, 218)
local AWAY = CFrame.new(0, -950, 0)
local FLAT = CFrame.Angles(0, 0, math.pi / 2) -- a cylinder standing on its end
local ELDER = 4

local function row(limb: Limb, size: Vector3, at: CFrame, paint: Paint, shape: string?): Row
	return { limb = limb, size = size, at = at, paint = paint, shape = shape }
end
local at = CFrame.new
local v = Vector3.new

local PLAIN = {
	row("legs", v(1, 1.7, 0.7), at(), "dark"),
	row("body", v(1.5, 2, 0.95), at(), "coat"),
	row("head", v(0.95, 1, 0.95), at(), "skin"),
	row("head", v(1.1, 0.4, 1.1), at(0, 0.5, 0.05), "shade"),
	row("leftArm", v(0.4, 1.7, 0.4), at(), "coat"),
	row("rightArm", v(0.4, 1.7, 0.4), at(), "coat"),
}
-- what everybody seen from near has
local NEAR = {
	row("leftLeg", v(0.46, 1.7, 0.56), at(), "dark"),
	row("rightLeg", v(0.46, 1.7, 0.56), at(), "dark"),
	row("body", v(1.45, 1.9, 0.85), at(0, 0.05, 0), "coat"),
	row("body", v(1.52, 0.24, 0.92), at(0, -0.62, 0), "trim"),
	row("head", v(0.9, 0.96, 0.9), at(), "skin"),
	row("head", v(0.11, 0.17, 0.06), at(-0.2, 0.04, -0.46), "eye"),
	row("head", v(0.11, 0.17, 0.06), at(0.2, 0.04, -0.46), "eye"),
	row("leftArm", v(0.4, 1.6, 0.42), at(), "coat"),
	row("rightArm", v(0.4, 1.6, 0.42), at(), "coat"),
	row("leftArm", v(0.3, 0.3, 0.32), at(0, -0.86, 0), "skin"),
	row("rightArm", v(0.3, 0.3, 0.32), at(0, -0.86, 0), "skin"),
}
local TRADES: { { Row } } = {
	{ -- traveller
		row("head", v(0.96, 0.3, 0.96), at(0, 0.38, 0.04), "hair"),
		row("head", v(0.12, 2.2, 2.2), at(0, 0.56, 0) * FLAT, "straw", "Cylinder"),
		row("head", v(0.42, 1.05, 1.05), at(0, 0.78, 0) * FLAT, "straw", "Cylinder"),
		row("body", v(1.2, 0.34, 1.1), at(0, 1.02, 0), "trim"),
		row("body", v(0.36, 1.5, 0.1), at(0.3, 0.2, 0.54) * CFrame.Angles(0.12, 0, 0.08), "trim"),
		row("body", v(0.34, 0.6, 0.72), at(-0.86, -0.7, 0.05), "shade"),
	},
	{ -- keeper
		row("head", v(0.96, 0.46, 0.5), at(0, 0.3, 0.26), "hair"),
		row("head", v(0.95, 0.15, 0.95), at(0, 0.27, 0), "trim"),
		row("body", v(1.62, 1.5, 1.05), at(0, -1.45, 0), "coat"),
		row("body", v(0.26, 1.1, 0.1), at(-0.5, -1.2, -0.56) * CFrame.Angles(0, 0, 0.08), "trim"),
		row("body", v(0.22, 0.8, 0.1), at(-0.26, -1.05, -0.56) * CFrame.Angles(0, 0, -0.1), "trim"),
		row("leftArm", v(0.42, 0.52, 0.42), at(0, -1.36, -0.1), "glow"),
		row("leftArm", v(0.5, 0.1, 0.5), at(0, -1.06, -0.1), "shade"),
	},
	{ -- merchant
		row("head", v(0.98, 0.5, 0.98), at(0, 0.34, 0.05), "hair"),
		row("head", v(0.5, 0.5, 0.5), at(0, 0.76, 0.2), "hair", "Ball"),
		row("body", v(1.16, 1.9, 0.1), at(0, -0.72, -0.5), "trim"),
		row("body", v(1.3, 1.5, 0.75), at(0, 0.3, 0.82), "shade"),
		row("body", v(0.42, 1.5, 0.42), at(0, 1.2, 0.86) * FLAT, "straw"),
	},
	{ -- elder
		row("head", v(0.94, 0.34, 0.5), at(0, 0.36, 0.26), "hair"),
		row("head", v(0.6, 0.62, 0.22), at(0, -0.5, -0.42), "hair"),
		row("body", v(1.7, 0.8, 1.15), at(0, 0.72, 0), "trim"),
		row("body", v(1.5, 1.2, 1), at(0, -1.3, 0), "coat"),
		row("rightArm", v(0.14, 3.1, 0.14), at(0, -0.9, -0.24), "straw"),
	},
}

local pool: { Figure } = {}
local folder: Folder? = nil
local moved: { BasePart }, frames: { CFrame } = {}, {}

local function home(): Folder
	local made = folder
	if made == nil or made.Parent == nil then
		local fresh = Instance.new("Folder")
		fresh.Name = "ElementalFigures"
		fresh.Parent = workspace
		folder = fresh
		made = fresh
	end
	return made :: Folder
end

local function make(index: number, rich: boolean): Figure
	local pieces: { Piece } = {}
	local coat, skin = COATS[index % #COATS + 1], SKINS[index % #SKINS + 1]
	local trade = if rich then index % #TRADES + 1 else 0
	local function colour(paint: Paint): Color3
		if paint == "skin" then
			return skin
		elseif paint == "dark" then
			return coat:Lerp(Color3.new(), 0.45)
		elseif paint == "shade" then
			return coat:Lerp(Color3.new(), 0.25)
		elseif paint == "hair" then
			return if trade == ELDER then WHITE else HAIRS[index // 2 % #HAIRS + 1]
		elseif paint == "trim" then
			return TRIMS[index % #TRIMS + 1]
		end
		return PAINT[paint] or coat
	end
	local function add(rows: { Row })
		for _, entry in rows do
			local part = Instance.new("Part")
			part.Name = "Figure"
			part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow =
				true, false, false, false, false
			if entry.shape then
				part.Shape = (Enum.PartType :: any)[entry.shape]
			end
			part.Material = if entry.paint == "glow"
				then Enum.Material.Neon
				elseif
					entry.paint == "skin" or entry.paint == "eye"
				then Enum.Material.SmoothPlastic
				else Enum.Material.Fabric
			part.Color = colour(entry.paint)
			part.Size = entry.size
			part.CFrame = AWAY
			part.Parent = home()
			table.insert(pieces, { part = part, limb = entry.limb, at = entry.at })
		end
	end
	if rich then
		add(NEAR)
		add(TRADES[trade])
	else
		add(PLAIN)
	end
	return {
		pieces = pieces,
		tall = 0.88 + (index * 37 % 25) / 100,
		inUse = false,
		rich = rich,
		trade = trade,
	}
end

function Figures.take(rich: boolean?): Figure
	local wanted, alike = rich == true, 0
	for _, figure in pool do
		if figure.rich == wanted then
			if not figure.inUse then
				figure.inUse = true
				return figure
			end
			alike += 1
		end
	end
	local made = make(alike, wanted)
	made.inUse = true
	table.insert(pool, made)
	return made
end

function Figures.give(figure: Figure)
	figure.inUse = false
	for _, piece in figure.pieces do
		piece.part.CFrame = AWAY
	end
end

-- Put a figure on its feet at `ground`. `arms` 0 hang, 1 straight up; `hop` studs off the ground; `lean` radians forward.
function Figures.pose(
	figure: Figure,
	ground: CFrame,
	arms: number,
	hop: number,
	lean: number,
	life: Life?
)
	local base = ground * CFrame.new(0, hop, 0) * CFrame.Angles(-lean, 0, 0)
	local k = figure.tall
	local own: Life = life or {}
	local swing = own.swing or 0
	local function arm(side: number, raised: number, stride: number): CFrame
		return base
			* CFrame.new(side * 0.95, 3.4 * k, 0)
			* CFrame.Angles(raised * 2.9 + stride, 0, -side * 0.12)
			* CFrame.new(0, -0.75, 0)
	end
	local function leg(side: number, stride: number): CFrame
		return base
			* CFrame.new(side * 0.3, 1.7 * k, 0)
			* CFrame.Angles(stride, 0, 0)
			* CFrame.new(0, -0.85 * k, 0)
	end
	local limbs: { [string]: CFrame } = {
		legs = base * CFrame.new(0, 0.85 * k, 0),
		body = base * CFrame.new(0, 2.6 * k, 0),
		head = base * CFrame.new(0, 4.1 * k, 0) * CFrame.Angles(own.nod or 0, own.yaw or 0, 0),
		leftLeg = leg(-1, swing),
		rightLeg = leg(1, -swing),
		leftArm = arm(-1, arms, -swing * 0.7),
		rightArm = arm(1, own.right or arms, swing * 0.7),
	}
	for _, piece in figure.pieces do
		table.insert(moved, piece.part)
		table.insert(frames, limbs[piece.limb] * piece.at)
	end
end

-- Move everybody posed since the last call.
function Figures.flush()
	if #moved > 0 then
		workspace:BulkMoveTo(moved, frames, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(moved)
		table.clear(frames)
	end
end

function Figures.count(): (number, number)
	local busy = 0
	for _, figure in pool do
		busy += if figure.inUse then 1 else 0
	end
	return #pool, busy
end

function Figures.clearAll()
	table.clear(pool)
	table.clear(moved)
	table.clear(frames)
	if folder then
		folder:Destroy()
		folder = nil
	end
end

return Figures
