--!strict
--[[
	Single leaves on the crowns near the camera. The baked trees are masses of leaves, cheap enough for every device
	(server Builder/Flora); a preset with `leafParts` lays small plates over the masses of the nearest ones, like shingles,
	each a little lighter or darker than what it lies on. They sway with their crown (FoliageSway.hang).

	Where a leaf lies comes from its crown's own place, so a tree looks the same whenever one returns to it. The parts are
	made once, a few a frame, and move from tree to tree; there are never more than the preset allows. A leaf comes and goes
	over a moment (Fading), so that no tree changes at a stroke. Nothing here collides, casts a shadow or is found by a ray.
]]

local Fading = require("./Fading")
local FoliageSway = require("./FoliageSway")
local FxPool = require("./FxPool")
local Quality = require("./Quality")

type Dress = { model: Model, parts: { BasePart }, rest: { CFrame }, mass: number, leaf: number }

local LeafDressing = {}

local PER_MASS = 14
local LOOK_EVERY = 0.4
local LAID = 90 -- leaves a frame, at most: a tree comes into leaf over a moment, not in one
local FAR = 130
local AWAY = CFrame.new(0, -960, 0)
local COME_SECONDS = 0.7
local GOLDEN = 2.39996

local folder: Instance? = nil
local spare: { BasePart } = {}
local every: { [BasePart]: true } = {} -- on a crown, on its way there or back, or spare
local fading = Fading.new(COME_SECONDS)
local made = 0
local dressed: { [Model]: Dress } = {}
local queue: { FoliageSway.Crown } = {}
local looked = 0

function LeafDressing.start(effects: Instance)
	folder = effects
end

local function keep(part: BasePart)
	part.CFrame = AWAY
	table.insert(spare, part)
end

local function strip(model: Model)
	local dress = dressed[model]
	if dress then
		dressed[model] = nil
		FoliageSway.hang(model, nil, nil)
		for _, part in dress.parts do
			fading.sink(part, keep)
		end
	end
end

local function take(): BasePart?
	local part = table.remove(spare)
	if part == nil and made < Quality.preset.leafParts then
		made += 1
		local new = FxPool.plain("Leaf")
		new.Material = Enum.Material.LeafyGrass
		new.CFrame = AWAY
		every[new] = true
		new.Parent = folder
		return new
	end
	return part
end

local function roundMass(part: BasePart): boolean
	return part.Name == "Leaves" and part:IsA("Part") and part.Shape == Enum.PartType.Ball
end

local function massesOf(crown: FoliageSway.Crown): number
	local n = 0
	for _, part in crown.parts do
		n += if roundMass(part) then 1 else 0
	end
	return n
end

-- One leaf: number `i` of a mass `size` wide whose middle is at `at`.
function LeafDressing.lie(
	at: Vector3,
	size: number,
	i: number,
	roll: Random
): (CFrame, Vector3, number)
	local angle, high = i * GOLDEN + at.X, 0.96 - 1.36 * (i - 0.5) / PER_MASS
	local flat = math.sqrt(math.max(0, 1 - high * high))
	local out = Vector3.new(math.cos(angle) * flat, high, math.sin(angle) * flat)
	local place = at + out * size * roll:NextNumber(0.47, 0.56)
	-- it faces outward and a little up, so its lower edge stands off the mass
	local look = out + Vector3.new(0, roll:NextNumber(0.35, 0.85), 0)
	local frame = CFrame.lookAt(place, place + look, Vector3.xAxis)
		* CFrame.Angles(
			roll:NextNumber(-0.25, 0.25),
			roll:NextNumber(-0.35, 0.35),
			roll:NextNumber(-1, 1)
		)
	local wide = size * roll:NextNumber(0.24, 0.4)
	return frame, Vector3.new(wide, wide * 1.3, 0.12), 0.84 + 0.2 * high + roll:NextNumber(0, 0.24)
end

-- Lays up to `most` leaves on a crown that was begun. Returns how many it laid, and whether the crown is done.
local function lay(crown: FoliageSway.Crown, most: number): (number, boolean)
	local dress = dressed[crown.model]
	if dress == nil then
		dress = { model = crown.model, parts = {}, rest = {}, mass = 1, leaf = 1 }
		dressed[crown.model] = dress
	end
	local laid = 0
	while dress.mass <= #crown.parts do
		local mass = crown.parts[dress.mass]
		if not roundMass(mass) then
			dress.mass += 1
			continue
		end
		local at = crown.rest[dress.mass].Position
		local seed = math.floor(math.abs(at.X * 31 + at.Y * 7 + at.Z * 17)) * 16
		while dress.leaf <= PER_MASS do
			if laid >= most then
				FoliageSway.hang(crown.model, dress.parts, dress.rest)
				return laid, false
			end
			local part = take()
			if part == nil then
				FoliageSway.hang(crown.model, dress.parts, dress.rest)
				return laid, true
			end
			local roll = Random.new(seed + dress.leaf) -- its own, whatever was laid before it
			local frame, size, light = LeafDressing.lie(at, mass.Size.X, dress.leaf, roll)
			local color = mass.Color
			part.Size = size
			part.Color = Color3.new(
				math.min(1, color.R * light),
				math.min(1, color.G * light),
				math.min(1, color.B * light)
			)
			part.CFrame = frame
			fading.rise(part, 0)
			table.insert(dress.parts, part)
			table.insert(dress.rest, frame)
			dress.leaf += 1
			laid += 1
		end
		dress.mass += 1
		dress.leaf = 1
	end
	FoliageSway.hang(crown.model, dress.parts, dress.rest)
	return laid, true
end

-- Which crowns should be in leaf now: the nearest, as many as there are parts for.
local function look(eye: Vector3)
	local budget = if Quality.relief > 0 then 0 else Quality.preset.leafParts
	local near: { FoliageSway.Crown } = if budget > 0
		then FoliageSway.crowns(eye, FAR)
		else {} :: { FoliageSway.Crown }
	table.sort(near, function(a, b)
		return (a.pivot - eye).Magnitude < (b.pivot - eye).Magnitude
	end)
	local wanted: { [Model]: boolean } = {}
	table.clear(queue)
	for _, crown in near do
		local cost = massesOf(crown) * PER_MASS
		if cost > budget then
			break
		end
		budget -= cost
		wanted[crown.model] = true
		if dressed[crown.model] == nil then
			table.insert(queue, crown)
		end
	end
	for model in dressed do
		if not wanted[model] then
			strip(model)
		end
	end
end

local laying: FoliageSway.Crown? = nil

function LeafDressing.step(dt: number)
	local camera = workspace.CurrentCamera
	if not camera or folder == nil then
		return
	end
	fading.step(dt)
	looked += dt
	if laying == nil and looked >= LOOK_EVERY then
		looked = 0
		look(camera.CFrame.Position)
		-- a preset with fewer: what is spare goes
		while made > Quality.preset.leafParts and #spare > 0 do
			local part = table.remove(spare) :: BasePart
			every[part] = nil
			part:Destroy()
			made -= 1
		end
	end
	local left = LAID
	while left > 0 do
		local crown = laying or table.remove(queue, 1)
		if crown == nil then
			return
		end
		local laid, done = lay(crown, left)
		left -= math.max(1, laid)
		laying = if done then nil else crown
	end
end

-- How many crowns are in leaf, and how many parts there are for them.
function LeafDressing.count(): (number, number)
	local crowns = 0
	for _ in dressed do
		crowns += 1
	end
	return crowns, made
end

function LeafDressing.clearAll()
	laying = nil
	table.clear(queue)
	fading.clear()
	for model in dressed do
		FoliageSway.hang(model, nil, nil)
	end
	for part in every do
		part:Destroy()
	end
	table.clear(every)
	table.clear(dressed)
	table.clear(spare)
	made = 0
	folder = nil
end

return LeafDressing
