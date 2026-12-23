--!strict
--[[
	Simple people: a coat, a head, two arms, six parts in all, made once and used again wherever somebody is needed (the
	crowd of a duel, the shrine's walkers). They are scenery on this screen only: nothing collides, nothing is a Humanoid,
	and all of them are moved together in one call.
]]

local Figures = {}

export type Figure = { parts: { Part }, tall: number, inUse: boolean }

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
-- legs, coat, head, hood, left arm, right arm
local SIZES = {
	Vector3.new(1, 1.7, 0.7),
	Vector3.new(1.5, 2, 0.95),
	Vector3.new(0.95, 1, 0.95),
	Vector3.new(1.1, 0.4, 1.1),
	Vector3.new(0.4, 1.7, 0.4),
	Vector3.new(0.4, 1.7, 0.4),
}
local AWAY = CFrame.new(0, -950, 0)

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

local function make(index: number): Figure
	local parts = {}
	local coat, skin = COATS[index % #COATS + 1], SKINS[index % #SKINS + 1]
	for i, size in SIZES do
		local part = Instance.new("Part")
		part.Name = "Figure"
		part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow =
			true, false, false, false, false
		part.Material = if i == 3 then Enum.Material.SmoothPlastic else Enum.Material.Fabric
		part.Color = if i == 3
			then skin
			elseif i == 1 then coat:Lerp(Color3.new(), 0.45)
			elseif i == 4 then coat:Lerp(Color3.new(), 0.25)
			else coat
		part.Size = size
		part.CFrame = AWAY
		part.Parent = home()
		table.insert(parts, part)
	end
	return { parts = parts, tall = 0.88 + (index * 37 % 25) / 100, inUse = false }
end

function Figures.take(): Figure
	for _, figure in pool do
		if not figure.inUse then
			figure.inUse = true
			return figure
		end
	end
	local made = make(#pool)
	made.inUse = true
	table.insert(pool, made)
	return made
end

function Figures.give(figure: Figure)
	figure.inUse = false
	for _, part in figure.parts do
		part.CFrame = AWAY
	end
end

-- Put a figure on its feet at `ground`. `arms` 0 hang, 1 straight up; `hop` studs off the ground; `lean` radians forward.
function Figures.pose(figure: Figure, ground: CFrame, arms: number, hop: number, lean: number)
	local base = ground * CFrame.new(0, hop, 0) * CFrame.Angles(-lean, 0, 0)
	local k = figure.tall
	local raise = arms * 2.9
	local places = {
		base * CFrame.new(0, 0.85 * k, 0),
		base * CFrame.new(0, 2.6 * k, 0),
		base * CFrame.new(0, 4.1 * k, 0),
		base * CFrame.new(0, 4.6 * k, 0.05),
		base
			* CFrame.new(-0.95, 3.4 * k, 0)
			* CFrame.Angles(raise, 0, 0.12)
			* CFrame.new(0, -0.75, 0),
		base
			* CFrame.new(0.95, 3.4 * k, 0)
			* CFrame.Angles(raise, 0, -0.12)
			* CFrame.new(0, -0.75, 0),
	}
	for i, part in figure.parts do
		table.insert(moved, part)
		table.insert(frames, places[i])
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
