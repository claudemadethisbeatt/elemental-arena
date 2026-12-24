--!strict
--[[
	Places to come upon: small scenes off the paths, two or three to a land, for whoever strays. Nothing in them does
	anything, is counted, or stands in anybody's way; they are there to sit down beside.

	The baked valley has none of it, so nothing is built or blocked on the server. Where each stands is worked out from the
	land itself, the first time it is wanted: the nearest open, level ground to a wish, off every path and court, and where a
	ray from above meets the bare earth. The parts are made when one comes near and given up when one is far, a preset at a
	time; Low has none.

	  watch    a bench of slabs before a low wall, facing the open: a view
	  circle   seven standing stones, one of them down, and a warm stone in the middle
	  lanterns three small stone lanterns that lead nowhere, one still lit
	  swords   five blades in the ground round a cloth on a staff
	  boat     a boat drawn up and forgotten, its oars beside it
	  bones    ribs of something very large
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Fading = require("./Fading")
local FxPool = require("./FxPool")
local Quality = require("./Quality")
local WorldShape = require(ReplicatedStorage.Shared.World.WorldShape)

type Put = (
	shape: string,
	material: string,
	color: Color3,
	size: Vector3,
	at: CFrame,
	clear: number?
) -> ()
type Scene = (put: Put, roll: Random) -> ()
type Nook = {
	kind: string,
	x: number, -- where it is wished for, in the valley's own studs
	z: number,
	place: CFrame?, -- where it stands; nil until it was looked for
	sought: boolean,
	parts: { BasePart },
}

local Nooks = {}

local NEAR, FAR = 230, 270 -- studs from the camera, level: it comes at one and goes at the other
local LOOK_EVERY = 0.5
local CLEARANCE = 9 -- studs from any path or court
local LEVEL = 0.22 -- the steepest ground it stands on
local WIDE = 6 -- studs it takes up to either side
Nooks.MOST = 24 -- parts of one scene

local STONE, PALE = Color3.fromRGB(128, 124, 122), Color3.fromRGB(196, 188, 172)
local MOSSY = Color3.fromRGB(96, 106, 74)
local WOOD, OLD = Color3.fromRGB(96, 74, 56), Color3.fromRGB(122, 108, 94)
local STEEL, CLOTH = Color3.fromRGB(136, 140, 150), Color3.fromRGB(150, 44, 40)
local WARM = Color3.fromRGB(255, 190, 110)

local v = Vector3.new

-- A place in a scene, and how a piece stands there: turned, leaning forward and to the side, in degrees.
local function on(
	x: number,
	y: number,
	z: number,
	turn: number?,
	lean: number?,
	roll: number?
): CFrame
	return CFrame.new(x, y, z)
		* CFrame.Angles(math.rad(lean or 0), math.rad(turn or 0), math.rad(roll or 0))
end

local SCENES: { [string]: Scene } = {
	watch = function(put)
		put("Block", "Slate", STONE, v(5, 0.5, 1.6), on(0, 1.2, 0.8, 0, 0, 1))
		for _, x in { -1.8, 1.8 } do
			put("Block", "Slate", STONE, v(0.8, 1, 1.3), on(x, 0.5, 0.8, x * 3))
		end
		for i = -2, 2 do
			local high, skin = 0.9 + (i % 2) * 0.25, if i % 2 == 0 then STONE else MOSSY
			put("Block", "Slate", skin, v(1.5, high, 0.9), on(i * 1.5, high / 2, -3.4, i * 4))
		end
		put("Block", "Slate", PALE, v(0.7, 0.2, 0.7), on(1.3, 1.55, 0.7, 20))
		put("Cylinder", "Slate", PALE, v(0.3, 0.34, 0.34), on(-0.6, 1.6, 0.6, 0, 0, 90))
	end,
	circle = function(put, roll)
		for i = 1, 7 do
			local angle = i / 7 * 360
			local x, z = math.cos(math.rad(angle)) * 5, math.sin(math.rad(angle)) * 5
			local tall = roll:NextNumber(2.2, 3.8)
			if i == 5 then
				put("Block", "Slate", MOSSY, v(1.1, 0.9, tall), on(x, 0.4, z, -angle + 24))
			else
				local lean, tilt = roll:NextNumber(-6, 6), roll:NextNumber(-5, 5)
				local skin = if i % 3 == 0 then MOSSY else STONE
				local at = on(x, tall / 2 - 0.2, z, 90 - angle, lean, tilt)
				put("Block", "Slate", skin, v(1.2, tall, 0.8), at)
			end
		end
		put("Block", "Slate", PALE, v(1.7, 0.7, 1.5), on(0, 0.3, 0, 31))
		put("Block", "Neon", WARM, v(0.5, 0.06, 0.5), on(0, 0.67, 0, 76), 0.35)
	end,
	lanterns = function(put)
		for i, spot in { { -3.6, 1.4 }, { 0.2, -0.6 }, { 4, 1.8 } } do
			local x, z, lean = spot[1], spot[2], if i == 1 then 9 else 0
			put("Block", "Slate", STONE, v(1.1, 0.3, 1.1), on(x, 0.15, z, i * 14))
			put("Block", "Slate", MOSSY, v(0.5, 1.2, 0.5), on(x, 0.9, z, i * 14, lean))
			put("Block", "Slate", STONE, v(0.9, 0.7, 0.9), on(x, 1.85, z, i * 14, lean))
			put("Block", "Slate", STONE, v(1.4, 0.22, 1.4), on(x, 2.3, z, i * 14 + 45, lean))
			if i == 2 then
				put("Block", "Neon", WARM, v(0.92, 0.36, 0.5), on(x, 1.85, z, i * 14), 0.2)
			end
		end
	end,
	swords = function(put, roll)
		for i = 1, 5 do
			local angle = i / 5 * math.pi * 2
			local lean, tilt = roll:NextNumber(-14, 14), roll:NextNumber(-10, 10)
			local foot = on(math.cos(angle) * 3.4, 0, math.sin(angle) * 3.4, i * 70, lean, tilt)
			put("Block", "Metal", STEEL, v(0.34, 2.4, 0.08), foot * CFrame.new(0, 1, 0))
			put("Block", "Metal", OLD, v(1, 0.14, 0.2), foot * CFrame.new(0, 2.2, 0))
			put("Block", "Wood", WOOD, v(0.18, 0.7, 0.18), foot * CFrame.new(0, 2.6, 0))
		end
		put("Block", "Wood", WOOD, v(0.24, 5.4, 0.24), on(0, 2.6, 0, 0, 3))
		put("Block", "Fabric", CLOTH, v(1.7, 2.2, 0.08), on(0.9, 3.9, 0.1, 0, 3, -5))
		put("Wedge", "Fabric", CLOTH, v(0.08, 0.8, 1), on(1.3, 2.4, 0.06, 90, 180))
	end,
	boat = function(put)
		for side = -1, 1, 2 do
			put("Block", "Wood", OLD, v(0.18, 1, 6.2), on(side * 1.1, 0.6, 0, 0, 0, side * -18))
			local bow = on(side * 0.62, 0.62, -3.8, side * 28, 0, side * -14)
			put("Wedge", "Wood", OLD, v(0.18, 1, 1.8), bow)
		end
		put("Block", "Wood", WOOD, v(2, 0.16, 6), on(0, 0.2, 0))
		for _, z in { -1.4, 1 } do
			put("Block", "Wood", OLD, v(2.3, 0.14, 0.6), on(0, 0.9, z))
		end
		put("Block", "Wood", OLD, v(2.2, 0.9, 0.18), on(0, 0.6, 3.1, 0, -8))
		put("Block", "Wood", WOOD, v(0.14, 0.14, 5.2), on(2.6, 0.2, 0.6, 12))
		put("Block", "Wood", WOOD, v(0.14, 0.14, 5), on(3.1, 0.2, 0.2, -4))
	end,
	bones = function(put)
		for i = 1, 6 do
			local tall = 3.4 - math.abs(i - 3) * 0.5
			for side = -1, 1, 2 do
				local foot = on(side * 1.9, 0, i * 1.5 - 5, 0, -8, side * -10)
				local low = foot * CFrame.new(0, tall * 0.28, 0)
				local bend = foot * CFrame.new(side * -0.42, tall * 0.74, 0)
				put("Block", "Sand", PALE, v(0.36, tall * 0.62, 0.42), low)
				put(
					"Block",
					"Sand",
					PALE,
					v(0.3, tall * 0.5, 0.36),
					bend * CFrame.Angles(0, 0, side * 0.6)
				)
			end
		end
	end,
}
Nooks.SCENES = SCENES

-- Wishes, a few to each land. (Vale and Flats are the Caldera's outlands, the Fen and the Mere the water's.)
local WISHES: { { any } } = {
	{ "watch", 232, 172 },
	{ "boat", 300, -128 },
	{ "lanterns", 352, 96 },
	{ "watch", 96, -262 },
	{ "swords", -118, -302 },
	{ "circle", 92, -372 },
	{ "bones", -262, 128 },
	{ "swords", -356, -108 },
	{ "watch", -206, -146 },
	{ "circle", 168, 268 },
	{ "lanterns", -212, 262 },
	{ "watch", -272, 312 },
}

local folder: Folder? = nil
local origin = Vector3.zero
local nooks: { Nook } = {}
local spare: { BasePart } = {}
local waited = 0
local params: RaycastParams
local fading = Fading.new(1.2)

-- The nearest open and level place to a wish, or nil when there is none within reach. Pure: only the land's own shape.
function Nooks.seek(x: number, z: number): (number?, number?)
	for ring = 0, 14 do
		local count = math.max(1, ring * 6)
		for i = 1, count do
			local angle = i / count * math.pi * 2 + ring
			local at, across = x + math.cos(angle) * ring * 6, z + math.sin(angle) * ring * 6
			if
				WorldShape.isOpenGround(at, across, CLEARANCE)
				and WorldShape.slope(at, across) < LEVEL
			then
				local height, level = WorldShape.height(at, across), true
				for _, off in { { WIDE, 0 }, { -WIDE, 0 }, { 0, WIDE }, { 0, -WIDE } } do
					local there = WorldShape.height(at + off[1], across + off[2])
					level = level
						and math.abs(there - height) < WIDE * LEVEL
						and WorldShape.isOpenGround(at + off[1], across + off[2], 2)
				end
				if level then
					return at, across
				end
			end
		end
	end
	return nil, nil
end

function Nooks.wishes(): { { any } }
	return WISHES
end

function Nooks.start(effects: Instance, world: Instance)
	local at = world:GetAttribute("Origin")
	origin = if typeof(at) == "Vector3" then at else Vector3.zero
	local made = Instance.new("Folder")
	made.Name = "Nooks"
	made.Parent = effects
	folder = made
	params = RaycastParams.new()
	params.RespectCanCollide = true
	table.clear(nooks)
	for _, wish in WISHES do
		table.insert(
			nooks,
			{ kind = wish[1], x = wish[2], z = wish[3], place = nil, sought = false, parts = {} }
		)
	end
end

-- Where a nook stands, looking downhill or, on the level, away from the middle of the valley.
local function find(nook: Nook)
	nook.sought = true
	local x, z = Nooks.seek(nook.x, nook.z)
	if not (x and z) then
		return
	end
	local from = origin + Vector3.new(x, WorldShape.height(x, z) + 30, z)
	local hit = workspace:Raycast(from, Vector3.new(0, -60, 0), params)
	if not hit or not hit.Instance:IsA("Terrain") or hit.Material == Enum.Material.Water then
		return -- something was built there after all
	end
	local down = Vector3.new(
		WorldShape.height(x - 4, z) - WorldShape.height(x + 4, z),
		0,
		WorldShape.height(x, z - 4) - WorldShape.height(x, z + 4)
	)
	local way = if down.Magnitude > 0.4 then down.Unit else Vector3.new(x, 0, z).Unit
	nook.place = CFrame.lookAt(hit.Position, hit.Position + way)
end

local function keep(part: BasePart)
	part.Parent = nil
	table.insert(spare, part)
end

local function release(nook: Nook)
	for _, part in nook.parts do
		fading.sink(part, keep)
	end
	table.clear(nook.parts)
end

local function show(nook: Nook)
	local place = nook.place
	if place == nil then
		return
	end
	SCENES[nook.kind](function(shape, material, color, size, at, clear)
		if #nook.parts >= Nooks.MOST then
			return
		end
		local part = (table.remove(spare) or FxPool.plain("Nook")) :: Part
		part.Shape = (Enum.PartType :: any)[shape]
		part.Material = (Enum.Material :: any)[material]
		part.Color, part.Size = color, size
		part.CFrame = place * at
		part.Parent = folder
		fading.rise(part, clear or 0)
		table.insert(nook.parts, part)
	end, Random.new(math.floor(math.abs(nook.x * 31 + nook.z)) + 1))
end

function Nooks.step(dt: number)
	local camera = workspace.CurrentCamera
	if folder == nil or not camera then
		return
	end
	fading.step(dt)
	waited += dt
	if waited < LOOK_EVERY then
		return
	end
	waited = 0
	local eye = camera.CFrame.Position - origin
	local wanted = Quality.preset.coverParts > 0 and Quality.relief < 2
	for _, nook in nooks do
		local at = if nook.place
			then nook.place.Position - origin
			else Vector3.new(nook.x, 0, nook.z)
		local far = math.sqrt((at.X - eye.X) ^ 2 + (at.Z - eye.Z) ^ 2)
		if #nook.parts > 0 then
			if not wanted or far > FAR or math.abs(eye.Y) > FAR then
				release(nook)
			end
		elseif wanted and far < NEAR and math.abs(eye.Y) < NEAR then
			if not nook.sought then
				find(nook)
			end
			show(nook)
			return -- one at a look
		end
	end
end

-- How many scenes stand, and of how many parts.
function Nooks.count(): (number, number)
	local n, parts = 0, 0
	for _, nook in nooks do
		n += if #nook.parts > 0 then 1 else 0
		parts += #nook.parts
	end
	return n, parts
end

function Nooks.clearAll()
	fading.clear()
	for _, nook in nooks do
		for _, part in nook.parts do
			part:Destroy()
		end
	end
	for _, part in spare do
		part:Destroy()
	end
	table.clear(nooks)
	table.clear(spare)
	if folder then
		folder:Destroy()
		folder = nil
	end
end

return Nooks
