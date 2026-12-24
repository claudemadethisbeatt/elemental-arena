--!strict
--[[
	The land beyond the valley: three ranges of mountains, one behind the other, each higher, paler and bluer than the one
	before, all the way round. Nobody ever gets there, so they are two wedges to a peak, still, unlit by any lamp and found
	by no ray. How many ranges there are, and how many peaks to a range, is the preset's detail; on Low there is one.

	Their colour is the air's: the further away, the more of the sky's own tone they have taken on. When the light of the
	valley changes, theirs follows a little at a time.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BiomeController = require("./BiomeController")
local FxPool = require("./FxPool")
local Quality = require("./Quality")
local WorldShape = require(ReplicatedStorage.Shared.World.WorldShape)

type Range = {
	out: number, -- studs beyond the valley's own rim
	low: number, -- the height of its lowest and its highest peak
	high: number,
	share: number, -- of the peaks
	air: number, -- how much of the air's colour it has taken on
}
type Face = { part: Part, base: Color3, air: number }

local Ridges = {}

local RANGES: { Range } = {
	{ out = 520, low = 170, high = 300, share = 0.28, air = 0.42 },
	{ out = 1050, low = 280, high = 470, share = 0.33, air = 0.62 },
	{ out = 1750, low = 420, high = 700, share = 0.39, air = 0.8 },
}
local PEAKS = 66 -- in all, with every range there
local FOOT = -90 -- they rise from below the valley's floor: no gap shows under them
local ROCK_LIT, ROCK_DARK = Color3.fromRGB(104, 112, 104), Color3.fromRGB(70, 80, 84)
local FOLLOW_EVERY, FOLLOW = 0.5, 0.25

local folder: Folder? = nil
local faces: { Face } = {}
local built = ""
local origin = Vector3.zero
local waited = 0

-- The ranges a preset has: one on Low, two on Medium, all three above.
local function rangesOf(): number
	local far = Quality.preset.detailDistance
	return if far < 200 then 1 elseif far < 400 then 2 else 3
end

local function airOf(): Color3
	local tone = BiomeController.current.air
	return Color3.fromRGB(tone[1], tone[2], tone[3])
end

local function colour(face: Face, air: Color3): Color3
	return face.base:Lerp(air, face.air)
end

-- One side of a peak: a wedge whose tall edge stands on the ridge line.
local function face(at: CFrame, size: Vector3, base: Color3, air: number)
	local part = FxPool.plain("Ridge") :: Part
	part.Shape = Enum.PartType.Wedge
	part.Material = Enum.Material.Slate
	part.Size = size
	part.CFrame = at
	part.Transparency = 0
	local made: Face = { part = part, base = base, air = air }
	part.Color = colour(made, airOf())
	part.Parent = folder
	table.insert(faces, made)
end

local function build()
	for _, old in faces do
		old.part:Destroy()
	end
	table.clear(faces)
	local roll = Random.new(4127) -- the same mountains for everybody, every time
	for index = 1, rangesOf() do
		local range = RANGES[index]
		local count = math.floor(PEAKS * range.share + 0.5)
		for i = 1, count do
			local step = i + (index % 2) * 0.5 + roll:NextNumber(-0.22, 0.22)
			local angle = step / count * math.pi * 2
			local far = WorldShape.edge(angle) + range.out + roll:NextNumber(-90, 90)
			-- every third or fourth stands above its neighbours, so the line of them has a rhythm
			local rise = roll:NextNumber() * 0.55 + (if i % 4 == 1 then 0.45 else 0)
			local tall = range.low + (range.high - range.low) * rise
			local wide = 2 * math.pi * far / count * roll:NextNumber(0.72, 1.02)
			local deep = tall * roll:NextNumber(0.7, 1)
			local middle = origin + Vector3.new(0, FOOT + tall / 2, 0)
			local place = middle + Vector3.new(math.cos(angle), 0, math.sin(angle)) * far
			local inward = CFrame.lookAt(place, middle)
				* CFrame.Angles(0, roll:NextNumber(-0.35, 0.35), 0)
			-- seen from the valley a peak is two slopes that meet: one in the light, one not
			for side = -1, 1, 2 do
				local half = inward * CFrame.new(side * wide / 4, 0, 0)
				face(
					half * CFrame.Angles(0, -side * math.pi / 2, 0),
					Vector3.new(deep, tall, wide / 2),
					if side < 0 then ROCK_LIT else ROCK_DARK,
					range.air
				)
			end
		end
	end
	built = Quality.preset.name
end

function Ridges.start(effects: Instance, world: Instance)
	local at = world:GetAttribute("Origin")
	origin = if typeof(at) == "Vector3" then at else Vector3.zero
	local made = Instance.new("Folder")
	made.Name = "Ridges"
	made.Parent = effects
	folder = made
	built = ""
end

function Ridges.step(dt: number)
	if folder == nil then
		return
	end
	if built ~= Quality.preset.name then
		build()
	end
	waited += dt
	if waited < FOLLOW_EVERY then
		return
	end
	waited = 0
	local air = airOf()
	for _, item in faces do
		local wanted = colour(item, air)
		local now = item.part.Color
		local off = math.abs(now.R - wanted.R) + math.abs(now.G - wanted.G)
		if off + math.abs(now.B - wanted.B) > 0.01 then
			item.part.Color = now:Lerp(wanted, FOLLOW)
		end
	end
end

function Ridges.count(): number
	return #faces
end

function Ridges.clearAll()
	for _, item in faces do
		item.part:Destroy()
	end
	table.clear(faces)
	if folder then
		folder:Destroy()
		folder = nil
	end
	built = ""
end

return Ridges
