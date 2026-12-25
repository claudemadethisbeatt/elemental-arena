--!strict
--[[
	What people left behind. Built last, into whatever room the other zones left: heaps of crates, broken field walls and
	banners along the ring roads; one lantern for each outland that is found nowhere else; a small scene in each of them
	that somebody walked away from; a stepped overlook; a great stone for each of the four classes; the towers and the
	inlaid stones that say which way a shrine lies; and the thing under the water of Mirrormere.

	Nothing here is placed by eye alone. `free` asks the land (Shared/World/WorldShape) and every solid part that already
	stands, so nothing is set on a road, in a doorway, in the throw of a wind pad or into another building, and a duel
	lane stays a lane. All of it comes from the kit's own seeded numbers: every build is the same build.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Architecture = require("../Architecture")
local Flora = require("../Flora")
local Kit = require("../Kit")
local Props = require("../Props")
local Shrines = require(ReplicatedStorage.Shared.Config.Shrines)
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)
local WorldShape = require(ReplicatedStorage.Shared.World.WorldShape)

type Look = {
	masonry: Architecture.Masonry,
	glow: Kit.Skin,
	leaves: any,
	cloth: Color3,
	growth: Kit.Skin,
}

local SKIN = Kit.SKIN
local TAGS = WorldConfig.TAGS
local box = Kit.box
local TRIM = { solid = false, shadow = false } :: Kit.Options
local DETAIL = { solid = false, shadow = true } :: Kit.Options
local GROUND = { shadow = false } :: Kit.Options

local Dressing = {}

local PLAIN: Look = {
	masonry = Architecture.SHRINE,
	glow = SKIN.warmGlow,
	leaves = Flora.JADE,
	cloth = Color3.fromRGB(150, 62, 44),
	growth = SKIN.moss,
}
local LOOKS: { [string]: Look } = {
	Moor = {
		masonry = Architecture.CLIFF,
		glow = SKIN.windGlow,
		leaves = Flora.DRY,
		cloth = Color3.fromRGB(70, 86, 148),
		growth = SKIN.moss,
	},
	Mere = {
		masonry = Architecture.SHRINE,
		glow = SKIN.spiritGlow,
		leaves = Flora.FEN,
		cloth = Color3.fromRGB(58, 116, 122),
		growth = SKIN.moss,
	},
	Vale = {
		masonry = Architecture.SHRINE,
		glow = SKIN.warmGlow,
		leaves = Flora.GINKGO,
		cloth = Color3.fromRGB(206, 158, 62),
		growth = SKIN.moss,
	},
	Flats = {
		masonry = Architecture.FORGE,
		glow = SKIN.emberGlow,
		leaves = Flora.CHARRED,
		cloth = Color3.fromRGB(96, 40, 34),
		growth = SKIN.ash,
	},
}

--------------------------------------------------------------------------------
-- Room
--------------------------------------------------------------------------------

local CELL = 16
local MOST_STEEP = 0.22
type Block = { x: number, z: number, r: number }
local blocks: { [string]: { Block } } = {}
local keepOff: { Block } = {}

local function cellOf(x: number, z: number): string
	return math.floor(x / CELL) .. "," .. math.floor(z / CELL)
end

local function claim(x: number, z: number, r: number)
	local block = { x = x, z = z, r = r }
	local reach = math.ceil(r / CELL)
	for i = -reach, reach do
		for k = -reach, reach do
			local key = cellOf(x + i * CELL, z + k * CELL)
			local list = blocks[key] or {}
			blocks[key] = list
			table.insert(list, block)
		end
	end
end

-- Everything solid that stands already, and what must have air round it.
local function survey(root: Instance)
	table.clear(blocks)
	table.clear(keepOff)
	for _, item in root:GetDescendants() do
		if item:IsA("BasePart") and item.CanCollide then
			local at, size = item.Position, item.Size
			if at.Y < 300 then
				claim(at.X, at.Z, math.min(40, math.sqrt(size.X * size.X + size.Z * size.Z) / 2))
			end
		end
	end
	for tag, room in
		{
			[TAGS.launch] = 26,
			[TAGS.updraft] = 14,
			[TAGS.treasure] = 9,
			[TAGS.beacon] = 13,
			[TAGS.gate] = 16,
			[TAGS.switch] = 8,
			[TAGS.secret] = 9,
			[TAGS.dummy] = 9,
			[TAGS.path] = 5,
		}
	do
		for _, item in CollectionService:GetTagged(tag) do
			if item:IsDescendantOf(root) then
				local at = if item:IsA("BasePart")
					then item.Position
					elseif item:IsA("Model") then (item:GetBoundingBox()).Position
					else nil
				if at then
					table.insert(keepOff, { x = at.X, z = at.Z, r = room })
				end
			end
		end
	end
end

local function free(x: number, z: number, r: number): boolean
	if not WorldShape.isOpenGround(x, z, r) or WorldShape.slope(x, z) > MOST_STEEP then
		return false
	end
	for _, one in keepOff do
		if (one.x - x) ^ 2 + (one.z - z) ^ 2 < (one.r + r) ^ 2 then
			return false
		end
	end
	local here = blocks[cellOf(x, z)]
	if here == nil then
		return true
	end
	for _, block in here do
		if (block.x - x) ^ 2 + (block.z - z) ^ 2 < (block.r + r + 1) ^ 2 then
			return false
		end
	end
	return true
end

-- The nearest free spot to a wanted one, looked for outwards; nil when the place is full.
local function near(x: number, z: number, r: number, reach: number): (number?, number?)
	for step = 0, math.floor(reach / 4) do
		local turns = math.max(1, step * 6)
		for i = 0, turns - 1 do
			local angle = i / turns * math.pi * 2
			local px, pz = x + math.cos(angle) * step * 4, z + math.sin(angle) * step * 4
			if free(px, pz, r) then
				claim(px, pz, r)
				return px, pz
			end
		end
	end
	return nil, nil
end

local function lookAt(x: number, z: number): (Look, string)
	local realm = WorldShape.realm(x, z) :: string
	return LOOKS[realm] or PLAIN, realm
end

--------------------------------------------------------------------------------
-- Lanterns: one kind for each outland
--------------------------------------------------------------------------------

local LANTERNS: { [string]: (parent: Instance, frame: CFrame, lit: boolean) -> () } = {
	-- Moor: a caged light on a pole the wind has bent, with three pipes under it
	Moor = function(parent, frame, lit)
		local model = Props.minor(parent, "GaleLantern", "Metal")
		local foot = frame.Position
		local head = (frame * CFrame.new(1.5, 7.4, 0)).Position
		box(model, "LampFoot", frame, 0, 0.2, 0, 1.6, 1.2, 1.6, SKIN.granite)
		Kit.rod(model, "LampPole", foot, head, 0.4, SKIN.ironDark)
		local cage = CFrame.new(head)
		local core = Kit.drum(
			model,
			"LanternCore",
			cage * CFrame.new(0, -0.5, 0),
			1.3,
			0.8,
			SKIN.windGlow,
			TRIM
		)
		for i = 0, 3 do
			local turn = cage * CFrame.Angles(0, i * math.pi / 2, 0)
			box(model, "CageBar", turn, 0.72, 0.2, 0, 0.14, 1.9, 0.14, SKIN.iron, TRIM)
		end
		Kit.drum(model, "CageCap", cage * CFrame.new(0, 1.1, 0), 0.3, 1.8, SKIN.ironDark, TRIM)
		for i = -1, 1 do
			Kit.drum(
				model,
				"WindPipe",
				cage * CFrame.new(i * 0.42, -2.2 - math.abs(i) * 0.4, 0),
				1.5 + math.abs(i) * 0.4,
				0.2,
				SKIN.bronze,
				TRIM
			)
		end
		if lit then
			Kit.light(core, SKIN.windGlow.color, 1.4, 17)
		end
	end,
	-- Mere: a bowl of light held up by three reeds
	Mere = function(parent, frame, lit)
		local model = Props.minor(parent, "ReedLantern", "Wood")
		for i = 0, 2 do
			local turn = frame * CFrame.Angles(0, i * math.pi * 2 / 3, 0)
			Kit.rod(
				model,
				"Reed",
				(turn * CFrame.new(1.3, -0.4, 0)).Position,
				(turn * CFrame.new(0.5, 4.2, 0)).Position,
				0.3,
				SKIN.barkPale
			)
		end
		Kit.drum(model, "Bowl", frame * CFrame.new(0, 3.9, 0), 0.7, 2.6, SKIN.verdigris)
		local core = Kit.ball(
			model,
			"LanternCore",
			(frame * CFrame.new(0, 4.9, 0)).Position,
			1.5,
			SKIN.spiritGlow,
			TRIM
		)
		Kit.drum(model, "BowlLip", frame * CFrame.new(0, 4.5, 0), 0.2, 2.9, SKIN.bronze, TRIM)
		if lit then
			Kit.light(core, SKIN.spiritGlow.color, 1.5, 18)
		end
	end,
	-- Vale: three paper gourds down one leaning cane
	Vale = function(parent, frame, lit)
		local model = Props.minor(parent, "GourdLantern", "Wood")
		local top = (frame * CFrame.new(1.8, 8, 0)).Position
		Kit.rod(model, "Cane", (frame * CFrame.new(0, -0.5, 0)).Position, top, 0.34, SKIN.wood)
		for i = 1, 3 do
			local at = (frame * CFrame.new(1.5 - i * 0.1, 8.1 - i * 1.75, 0)).Position
			local wide = 1.7 - i * 0.22
			local core = Kit.ball(model, "LanternCore", at, wide, SKIN.warmGlow, TRIM)
			core.Transparency = 0.1
			Kit.drum(
				model,
				"GourdBand",
				CFrame.new(at - Vector3.new(0, 0.1, 0)),
				0.2,
				wide + 0.1,
				SKIN.lacquerDark,
				TRIM
			)
			if lit and i == 2 then
				Kit.light(core, SKIN.warmGlow.color, 1.5, 18)
			end
		end
	end,
	-- Flats: a splinter of black glass with the fire still in it
	Flats = function(parent, frame, lit)
		local model = Props.minor(parent, "PrismLantern", "Stone")
		box(model, "PrismFoot", frame, 0, 0.1, 0, 2.4, 1.2, 2.4, SKIN.basalt)
		local core = box(
			model,
			"LanternCore",
			frame * CFrame.Angles(0, 0.5, 0.12),
			0,
			2.7,
			0,
			0.5,
			3.8,
			0.5,
			SKIN.emberGlow,
			TRIM
		)
		for i = 0, 2 do
			local turn = frame
				* CFrame.Angles(0, i * 2.1, 0)
				* CFrame.new(0.55, 0, 0)
				* CFrame.Angles(0, 0, -0.1)
			box(
				model,
				"PrismGlass",
				turn,
				0,
				2.6 + i * 0.4,
				0,
				0.6,
				4.4 + i * 0.8,
				1.1,
				SKIN.obsidian,
				DETAIL
			)
		end
		if lit then
			Kit.light(core, SKIN.emberGlow.color, 1.6, 17)
		end
	end,
}

local function lantern(parent: Instance, realm: string, frame: CFrame, lit: boolean)
	local make = LANTERNS[realm]
	if make then
		make(parent, frame, lit)
	else
		Props.stoneLantern(parent, frame, 0.95, SKIN.warmGlow, lit)
	end
end

--------------------------------------------------------------------------------
-- The roads
--------------------------------------------------------------------------------

local CLUSTER_ROOM = 7

-- What a traveller passes: never the same three things twice running.
local function cluster(folder: Instance, x: number, z: number, turn: number, index: number)
	local look, realm = lookAt(x, z)
	local at = Kit.stand(x, z, turn)
	local kind = index % 5
	local function stand(dx: number, dz: number, degrees: number, sink: number?): CFrame
		local spot = (at * CFrame.new(dx, 0, dz)).Position
		return Kit.stand(spot.X, spot.Z, turn + degrees, sink)
	end
	if kind == 0 then
		-- somebody's goods, waiting
		Props.crate(folder, stand(-1.4, 0, 8), 2.6)
		Props.crate(folder, stand(1.5, 0.6, -20), 2.2)
		Props.crate(folder, stand(-1.3, 0.1, 31) * CFrame.new(0, 2.6, 0), 1.8)
		Props.barrel(folder, stand(0.4, -2.6, 0), 0.85)
		lantern(folder, realm, stand(4, 1, 0), index % 2 == 0)
	elseif kind == 1 then
		-- a wall that kept something in, once
		local a, b = stand(-6, 1, 0, 0.7).Position, stand(4, 1, 0, 0.7).Position
		Architecture.wall(folder, a, b, 4.4, 1.6, look.masonry, true)
		Architecture.rubble(
			folder,
			stand(4, -2, 0).X,
			stand(4, -2, 0).Z,
			stand(4, -2, 0).Y,
			2.4,
			4,
			look.masonry.body
		)
		Flora.shrub(folder, stand(-3, -2, 0).X, stand(-3, -2, 0).Z, 3, look.leaves)
	elseif kind == 2 then
		-- a standard and what grew round it
		Architecture.banner(folder, stand(0, 0, 0, 0.3), 12, look.cloth, look.glow)
		Props.cairn(folder, stand(-3.4, -1, 0), look.masonry.body)
		Flora.grass(folder, stand(2.6, 1.4, 0).X, stand(2.6, 1.4, 0).Z, 3.4, look.leaves)
		Flora.grass(folder, stand(-1.8, 2, 0).X, stand(-1.8, 2, 0).Z, 2.8, look.leaves)
	elseif kind == 3 then
		-- lanterns kept lit by nobody in particular
		for i = -1, 1 do
			lantern(folder, realm, stand(i * 2.9, math.abs(i) * 1.4, i * 40), i == 0)
		end
		Props.urn(folder, stand(0, -2.8, 0), 0.8, look.cloth)
	else
		-- a stop for the tired: a bench, a stone, a pot
		box(folder, "BenchSeat", stand(0, 0, 0), 0, 1.5, 0, 5.4, 0.4, 1.5, SKIN.wood)
		for _, side in { -2, 2 } do
			box(folder, "BenchFoot", stand(0, 0, 0), side, 0.6, 0, 0.7, 1.7, 1.3, look.masonry.dark)
		end
		Props.boulder(folder, stand(-4.6, 0.6, 30, 0.5), 3, SKIN.rock)
		lantern(folder, realm, stand(4, 0.4, 0), true)
		Architecture.overgrow(folder, stand(-4.2, -2.4, 0), 4, 3, look.growth, 2)
	end
end

local function roads(folder: Instance)
	local index = 0
	for _, path in WorldShape.PATHS do
		if string.sub(path.name, 1, 4) == "Ring" then
			for i = 5, #path.points - 3, 5 do
				local a, b = path.points[i], path.points[i + 1]
				local long = math.max(0.1, math.sqrt((b.x - a.x) ^ 2 + (b.z - a.z) ^ 2))
				local side = if index % 2 == 0 then 1 else -1
				local out = side * (path.width / 2 + CLUSTER_ROOM + 1.5)
				local x, z = near(
					a.x - (b.z - a.z) / long * out,
					a.z + (b.x - a.x) / long * out,
					CLUSTER_ROOM,
					12
				)
				if x and z then
					-- its face to the road
					local turn = math.deg(math.atan2(x - a.x, z - a.z))
					cluster(folder, x, z, turn, index)
					index += 1
				end
			end
		end
	end
end

--------------------------------------------------------------------------------
-- Which way: inlaid stones in the ring roads, and towers of pipes by the shrines
--------------------------------------------------------------------------------

local RUNE_EVERY = 42 -- studs

local function runes(folder: Instance)
	for _, path in WorldShape.PATHS do
		if string.sub(path.name, 1, 4) ~= "Ring" then
			continue
		end
		local walked = RUNE_EVERY / 2
		for i = 1, #path.points - 1 do
			local a, b = path.points[i], path.points[i + 1]
			local long = math.sqrt((b.x - a.x) ^ 2 + (b.z - a.z) ^ 2)
			walked += long
			if walked >= RUNE_EVERY and long > 0.1 then
				walked = 0
				local glow = lookAt(a.x, a.z).glow
				local ground = Kit.ground(a.x, a.z)
				-- the arrow points out of the middle of the road's run, to the outland at its end
				local frame =
					CFrame.lookAt(Vector3.new(a.x, ground, a.z), Vector3.new(b.x, ground, b.z))
				Kit.drum(
					folder,
					"RuneStone",
					frame * CFrame.new(0, -1.3, 0),
					1.42,
					3.2,
					SKIN.flag,
					GROUND
				)
				for _, side in { -1, 1 } do
					local arm = frame
						* CFrame.new(side * 0.42, 0.14, -0.1)
						* CFrame.Angles(0, side * 0.72, 0)
					local inlay =
						box(folder, "RuneInlay", arm, 0, 0, 0, 0.16, 0.06, 1.5, glow, TRIM)
					inlay.Transparency = 0.45
				end
				local dot = Kit.drum(
					folder,
					"RuneInlay",
					frame * CFrame.new(0, 0.1, 0.95),
					0.06,
					0.4,
					glow,
					TRIM
				)
				dot.Transparency = 0.45
			end
		end
	end
end

local function chimeTower(folder: Instance, x: number, z: number, shrine: Shrines.Shrine)
	local look = lookAt(x, z)
	local frame = Kit.stand(x, z, math.deg(math.atan2(x - shrine.x, z - shrine.z)))
	local model = Kit.model(folder, "ChimeTower")
	Kit.drum(model, "TowerFoot", frame * CFrame.new(0, -1, 0), 1.9, 3.4, look.masonry.dark)
	Kit.drum(model, "TowerStep", frame * CFrame.new(0, 0.9, 0), 0.5, 2.6, look.masonry.trim)
	for _, side in { -1, 1 } do
		box(model, "TowerPost", frame, side * 1.05, 6.1, 0, 0.5, 10.8, 0.6, SKIN.woodDark)
	end
	box(model, "TowerBeam", frame, 0, 11.4, 0, 4, 0.6, 1, SKIN.lacquerDark)
	box(model, "TowerCap", frame, 0, 11.95, 0, 5, 0.4, 1.8, SKIN.roof, TRIM)
	for i = -2, 2 do
		local long = 3 + (2 - math.abs(i)) * 0.9
		local pipe = Kit.drum(
			model,
			"Pipe",
			frame * CFrame.new(i * 0.36, 10.9 - long, 0),
			long,
			0.26,
			SKIN.bronze,
			TRIM
		)
		pipe:SetAttribute("Swings", true)
	end
	Kit.ball(model, "TowerLight", (frame * CFrame.new(0, 5.4, 0)).Position, 0.7, look.glow, TRIM)
	model:SetAttribute(
		"Centre",
		Kit.world(frame.Position.X, frame.Position.Y + 8.4, frame.Position.Z)
	)
	model:SetAttribute("Toward", Kit.world(shrine.x, shrine.y + 4, shrine.z))
	Kit.tag(model, TAGS.way)
end

local function towers(folder: Instance)
	for _, shrine in Shrines.LIST do
		-- a hidden one is a secret, and the shrine's own terrace needs no telling
		if not shrine.hidden and shrine.x * shrine.x + shrine.z * shrine.z > 150 * 150 then
			local flat = math.sqrt(shrine.x * shrine.x + shrine.z * shrine.z)
			-- toward the middle of the valley, where people come from
			local x, z =
				near(shrine.x - shrine.x / flat * 22, shrine.z - shrine.z / flat * 22, 3.4, 26)
			if x and z then
				chimeTower(folder, x, z, shrine)
			end
		end
	end
end

--------------------------------------------------------------------------------
-- What somebody walked away from
--------------------------------------------------------------------------------

local SCENE_ROOM = 9

local SCENES: { { x: number, z: number, build: (folder: Instance, at: (number, number, number?) -> CFrame) -> () } } =
	{
		{
			-- Moor: a kite-flyer's camp. The kite is still up there, in a manner of speaking
			x = -112,
			z = -526,
			build = function(folder, at)
				for _, side in { -1, 1 } do
					Kit.span(
						folder,
						"TentCloth",
						(at(side * 3.4, 0) * CFrame.new(0, 0.1, 0)).Position,
						(at(0, 0) * CFrame.new(0, 5, 0)).Position,
						7.4,
						0.2,
						Kit.cloth(Color3.fromRGB(70, 86, 148)),
						DETAIL
					)
				end
				Kit.rod(
					folder,
					"TentPole",
					(at(0, -3.7) * CFrame.new(0, 5.1, 0)).Position,
					(at(0, 3.7) * CFrame.new(0, 5.1, 0)).Position,
					0.36,
					SKIN.woodDark
				)
				for i = 0, 6 do
					local angle = i / 7 * math.pi * 2
					Props.stone(
						folder,
						at(5.6 + math.cos(angle) * 1.7, -5 + math.sin(angle) * 1.7),
						0.9
					)
				end
				Kit.drum(
					folder,
					"ColdAsh",
					at(5.6, -5) * CFrame.new(0, -0.3, 0),
					0.46,
					2.6,
					SKIN.ash,
					GROUND
				)
				Props.crate(folder, at(-6, -3, 24), 2.2)
				local kite = at(-3, -8) * CFrame.new(0, 1.4, 0) * CFrame.Angles(0.5, 0.4, 0.3)
				box(folder, "KiteSpar", kite, 0, 0, 0, 0.24, 5.4, 0.24, SKIN.wood, TRIM)
				box(folder, "KiteSpar", kite, 0, 0.9, 0.05, 4.4, 0.24, 0.24, SKIN.wood, TRIM)
				box(
					folder,
					"KitePaper",
					kite * CFrame.Angles(0, 0, math.pi / 4),
					0.6,
					0.6,
					0.1,
					2.9,
					2.9,
					0.08,
					SKIN.paper,
					DETAIL
				)
			end,
		},
		{
			-- Mere: a boat drawn up, and the nets hung out to dry
			x = 534,
			z = -100,
			build = function(folder, at)
				local hull = at(0, 0, 30) * CFrame.new(0, 0.6, 0) * CFrame.Angles(0, 0, 0.16)
				box(folder, "BoatFloor", hull, 0, 0, 0, 3, 0.4, 9, SKIN.woodDark)
				for _, side in { -1, 1 } do
					box(
						folder,
						"BoatSide",
						hull * CFrame.new(side * 1.7, 0.8, 0) * CFrame.Angles(0, 0, side * -0.3),
						0,
						0,
						0,
						0.3,
						1.8,
						9.2,
						SKIN.wood
					)
					for i = 0, 1 do
						box(
							folder,
							"BoatBow",
							hull
								* CFrame.new(side * 0.9, 0.9, (i * 2 - 1) * 5.4)
								* CFrame.Angles(0, side * (1 - i * 2) * -0.6, side * -0.2),
							0,
							0,
							0,
							0.3,
							1.9,
							3.2,
							SKIN.wood
						)
					end
				end
				box(folder, "Thwart", hull, 0, 0.9, 1, 3.4, 0.24, 1, SKIN.barkPale, TRIM)
				Kit.rod(
					folder,
					"Oar",
					(at(4, -3) * CFrame.new(0, 0.3, 0)).Position,
					(at(2.4, 4) * CFrame.new(0, 1.8, 0)).Position,
					0.3,
					SKIN.barkPale,
					DETAIL
				)
				for _, x in { -6.6, -2 } do
					Kit.drum(
						folder,
						"NetPost",
						at(x, -5) * CFrame.new(0, -0.6, 0),
						6.4,
						0.46,
						SKIN.woodDark
					)
				end
				for i = 0, 4 do
					box(
						folder,
						"Net",
						at(-6.2 + i * 0.96, -5),
						0,
						3.9,
						0,
						0.08,
						3.4 - i % 2 * 0.5,
						0.08,
						SKIN.rope,
						TRIM
					)
					box(
						folder,
						"Net",
						at(-4.3, -5),
						0,
						2.6 + i * 0.7,
						0,
						4.4,
						0.08,
						0.08,
						SKIN.rope,
						TRIM
					)
				end
				Props.barrel(folder, at(-6, 2), 0.8)
			end,
		},
		{
			-- Vale: a cart that lost an argument with a ditch
			x = 104,
			z = 542,
			build = function(folder, at)
				local bed = at(0, 0, 14) * CFrame.new(0, 1.8, 0) * CFrame.Angles(0.1, 0, -0.34)
				box(folder, "CartBed", bed, 0, 0, 0, 5, 0.4, 8, SKIN.wood)
				for _, side in { -1, 1 } do
					box(folder, "CartRail", bed, side * 2.4, 1, 0, 0.3, 1.4, 8, SKIN.woodDark)
				end
				Kit.part(
					folder,
					"CartWheel",
					bed * CFrame.new(-3, 0.2, 1.6),
					Vector3.new(0.5, 4.4, 4.4),
					SKIN.woodDark,
					{ shape = Enum.PartType.Cylinder }
				)
				Kit.part(
					folder,
					"CartHub",
					bed * CFrame.new(-3.3, 0.2, 1.6),
					Vector3.new(0.4, 1.1, 1.1),
					SKIN.iron,
					{ shape = Enum.PartType.Cylinder, solid = false }
				)
				-- the other wheel went on without it
				Kit.part(
					folder,
					"CartWheel",
					at(7, 3) * CFrame.new(0, 0.24, 0) * CFrame.Angles(0, 0, math.pi / 2),
					Vector3.new(0.5, 4.4, 4.4),
					SKIN.woodDark,
					{ shape = Enum.PartType.Cylinder }
				)
				Kit.rod(
					folder,
					"CartShaft",
					(bed * CFrame.new(-1, 0, -4)).Position,
					(at(-2, -8) * CFrame.new(0, 0.3, 0)).Position,
					0.36,
					SKIN.wood
				)
				Props.crate(folder, at(4.4, -2.6, 20), 2)
				Props.crate(folder, at(6.4, -0.6, 60), 1.7)
				for i = 0, 6 do
					Kit.ball(
						folder,
						"Squash",
						(at(3 + i * 0.7, 0.6 + i % 3 * 1.1) * CFrame.new(0, 0.35, 0)).Position,
						0.9 - i % 3 * 0.12,
						SKIN.fungus,
						TRIM
					)
				end
			end,
		},
		{
			-- Flats: a smith who tried to work the glass, and the row of what came of it
			x = -540,
			z = -58,
			build = function(folder, at)
				box(folder, "AnvilBlock", at(0, 0), 0, 0.7, 0, 2.6, 2.4, 2.6, SKIN.basalt)
				box(folder, "AnvilWaist", at(0, 0), 0, 2.3, 0, 1.3, 1, 1, SKIN.ironDark)
				box(folder, "AnvilFace", at(0, 0), 0, 3.05, 0, 3.4, 0.7, 1.4, SKIN.ironDark)
				for i = 0, 4 do
					local blade = at(-5 + i * 1.7, -4.4)
						* CFrame.Angles(0.1 * (i % 3 - 1), 0, 0.08 * (i - 2))
					box(
						folder,
						"FailedBlade",
						blade,
						0,
						2.2,
						0,
						0.7,
						4.4 - i % 2 * 1.4,
						0.16,
						SKIN.obsidian,
						DETAIL
					)
					box(
						folder,
						"FailedGuard",
						blade,
						0,
						4.4 - i % 2 * 0.7,
						0,
						1.6,
						0.3,
						0.4,
						SKIN.bronze,
						TRIM
					)
				end
				box(folder, "QuenchTrough", at(4.6, 1), 0, 0.6, 0, 2.4, 1.8, 5, SKIN.basaltLight)
				box(
					folder,
					"QuenchGlass",
					at(4.6, 1),
					0,
					1.52,
					0,
					1.8,
					0.1,
					4.4,
					SKIN.emberGlow,
					TRIM
				)
				Props.crate(folder, at(-5.4, 2.6, 12), 2)
			end,
		},
	}

local function scenes(folder: Instance)
	for _, scene in SCENES do
		local x, z = near(scene.x, scene.z, SCENE_ROOM, 48)
		if x and z then
			local home = Kit.group(folder, "Scene")
			local base = Kit.stand(x, z, 0)
			scene.build(home, function(dx, dz, degrees)
				local spot = (base * CFrame.new(dx, 0, dz)).Position
				return Kit.stand(spot.X, spot.Z, degrees)
			end)
		end
	end
end

-- Three wide steps up to a floor with a rail on the far side: somewhere to look out from. One to an outland.
local OVERLOOKS = { { 128, -544, 200 }, { 662, 82, 60 }, { -132, 616, 300 }, { -516, 122, 130 } }

local function overlooks(folder: Instance)
	for _, place in OVERLOOKS do
		local x, z = near(place[1], place[2], 10, 40)
		if x and z then
			local look = lookAt(x, z)
			local m = look.masonry
			-- level with the highest ground under it, so it is a floor all round
			local high = -math.huge
			for i = 0, 7 do
				local angle = i / 8 * math.pi * 2
				high = math.max(high, Kit.ground(x + math.cos(angle) * 8, z + math.sin(angle) * 8))
			end
			local base = CFrame.new(x, high, z) * CFrame.Angles(0, math.rad(place[3]), 0)
			for i = 0, 2 do
				Kit.drum(
					folder,
					"OverlookStep",
					base * CFrame.new(0, -5 + i * 0.9, 0),
					5.9,
					19 - i * 3,
					if i % 2 == 0 then m.body else m.trim,
					GROUND
				)
			end
			local floor = base * CFrame.new(0, 2.7, 0)
			for i = -3, 3 do
				local post = floor * CFrame.Angles(0, math.rad(i * 24), 0) * CFrame.new(0, 0, -5.7)
				box(folder, "OverlookPost", post, 0, 1.2, 0, 0.7, 2.8, 0.7, m.dark, GROUND)
				if i < 3 then
					local mid = floor
						* CFrame.Angles(0, math.rad(i * 24 + 12), 0)
						* CFrame.new(0, 0, -5.6)
					box(folder, "OverlookRail", mid, 0, 2.2, 0, 2.3, 0.4, 0.4, m.trim)
				end
			end
			lantern(folder, WorldShape.realm(x, z), floor * CFrame.new(-4.4, 0, 2.6), true)
			box(folder, "OverlookBench", floor, 3.4, 0.7, 1.8, 1.3, 1.4, 4, m.trim)
		end
	end
end

--------------------------------------------------------------------------------
-- The four stones: a class's own sign, cut deep and inlaid, on each diagonal of the shrine's hill
--------------------------------------------------------------------------------

type Stroke = { number } -- x, y, length, degrees: a bar of the sign on the face of the stone
local SIGNS: { { skin: Kit.Skin, masonry: Architecture.Masonry, strokes: { Stroke }, x: number, z: number } } =
	{
		{ -- Inferno: a flame that splits
			skin = SKIN.emberGlow,
			masonry = Architecture.FORGE,
			x = -112,
			z = 112,
			strokes = {
				{ 0, 0, 5, 90 },
				{ -1, 0.6, 3.4, 118 },
				{ 1, 0.6, 3.4, 62 },
				{ -1.2, -2, 2.4, 62 },
				{ 1.2, -2, 2.4, 118 },
				{ 0, 3.3, 1.4, 90 },
			},
		},
		{ -- Volt: one stroke that turns back on itself, twice
			skin = SKIN.windGlow,
			masonry = Architecture.CLIFF,
			x = -112,
			z = -112,
			strokes = {
				{ -0.5, 2.3, 3, 64 },
				{ 0, 0.7, 2.4, 160 },
				{ 0.2, -0.9, 3, 64 },
				{ 0.5, -2.4, 2.2, 160 },
				{ 0.3, -3.6, 1.8, 64 },
			},
		},
		{ -- Rime: a crystal of six arms, exact
			skin = SKIN.frostGlow,
			masonry = Architecture.FROST,
			x = 112,
			z = -112,
			strokes = {
				{ 0, 0, 6, 90 },
				{ 0, 0, 6, 30 },
				{ 0, 0, 6, 150 },
				{ 0, 2, 1.5, 0 },
				{ 0, -2, 1.5, 0 },
				{ 1.7, 1, 1.5, 120 },
				{ -1.7, -1, 1.5, 120 },
			},
		},
		{ -- Dawn: half a sun over a level line
			skin = SKIN.goldGlow,
			masonry = Architecture.DUNE,
			x = 112,
			z = 112,
			strokes = {
				{ 0, -1.6, 6.4, 0 },
				{ 0, 1.9, 3, 90 },
				{ 1.7, 1.1, 2.6, 48 },
				{ -1.7, 1.1, 2.6, 132 },
				{ 2.5, -0.4, 2, 14 },
				{ -2.5, -0.4, 2, 166 },
				{ 0, -2.6, 4, 0 },
			},
		},
	}

local function stones(folder: Instance)
	for _, sign in SIGNS do
		local x, z = near(sign.x, sign.z, 6, 48)
		if x and z then
			local model = Kit.model(folder, "ClassStone")
			local frame = Kit.stand(x, z, math.deg(math.atan2(x, z)), 0) -- its face to the middle of the valley
			local m = sign.masonry
			box(model, "StoneBase", frame, 0, 0.2, 0, 9, 2.4, 5, m.dark)
			box(model, "StoneStep", frame, 0, 1.7, 0, 7.8, 0.8, 4, m.trim)
			box(model, "GreatStone", frame, 0, 7.4, 0, 6.6, 11, 2.2, m.body)
			box(model, "StoneBrow", frame, 0, 13.3, 0, 7.4, 0.9, 2.8, m.trim)
			box(model, "StoneField", frame, 0, 7.7, -1.12, 5.6, 8.6, 0.12, m.dark, TRIM)
			for _, stroke in sign.strokes do
				local bar = frame
					* CFrame.new(stroke[1], 7.7 + stroke[2], -1.2)
					* CFrame.Angles(0, 0, math.rad(stroke[4]))
				box(model, "Inlay", bar, 0, 0, 0, stroke[3], 0.34, 0.12, sign.skin, TRIM)
			end
			for _, side in { -1, 1 } do
				local at = (frame * CFrame.new(side * 6, 0, 0.6)).Position
				Architecture.overgrow(
					folder,
					Kit.stand(at.X, at.Z, side * 30),
					3.4,
					3,
					SKIN.moss,
					2
				)
			end
		end
	end
end

--------------------------------------------------------------------------------
-- Under the mere
--------------------------------------------------------------------------------

-- A ring that stood once, and stands on its side now in knee-deep water, with something in the middle of it that is
-- still awake. Nobody can use it, and nothing says what it was. The client gives it its pulse (World/TideFx).
local function drowned(folder: Instance)
	local x, z = 616, 37
	local bed = Kit.ground(x, z)
	local level = WorldShape.waterLevel(x, z) or bed
	local model = Kit.model(folder, "DrownedShrine")
	model:SetAttribute("Centre", Kit.world(x, level, z))
	model:SetAttribute("Radius", 11)
	Kit.tag(model, TAGS.tide)
	local base = CFrame.new(x, bed, z) * CFrame.Angles(0, 0.7, 0)
	local wet: Kit.Skin =
		{ material = Enum.Material.Slate, color = Color3.fromRGB(62, 92, 98), vary = 0.07 }
	local deep: Kit.Skin =
		{ material = Enum.Material.Basalt, color = Color3.fromRGB(38, 62, 72), vary = 0.05 }
	local tide: Kit.Skin = { material = Enum.Material.Neon, color = Color3.fromRGB(25, 199, 184) }
	Kit.drum(model, "DrownedFloor", base * CFrame.new(0, -1.6, 0), 2, 19, deep, GROUND)
	-- the ring, leaning, most of it above the water and a piece of it gone
	local ring = base * CFrame.new(0, 5.2, 0) * CFrame.Angles(0.22, 0, 0.3)
	for i = 0, 15 do
		if i ~= 3 and i ~= 4 and i ~= 11 then
			local arm = ring * CFrame.Angles(0, 0, i / 16 * math.pi * 2)
			box(model, "DrownedRing", arm, 6.9, 0, 0, 1.7, 2.9, 2 + i % 2 * 0.14, wet)
			box(model, "DrownedLine", arm, 5.98, 0, 0, 0.12, 2, 0.34, tide, TRIM)
		end
	end
	-- the pieces that are gone, where they went
	for i, spot in { { 8, 3, 0.4 }, { -7, 6, 1.1 }, { -9, -3, 2.2 } } do
		local at = base * CFrame.new(spot[1], 0.2, spot[2]) * CFrame.Angles(0.3, spot[3], 0.2 * i)
		box(model, "DrownedPiece", at, 0, 0, 0, 1.7, 1.9, 3, wet)
	end
	-- what it was built for: a drop of stone that has never touched the floor
	local heart =
		Kit.ball(model, "TideHeart", (base * CFrame.new(0, 5, 0)).Position, 2.4, tide, TRIM)
	heart.Transparency = 0.25
	Kit.light(heart, tide.color, 1.3, 20)
	for i = 0, 3 do
		local foot = base * CFrame.Angles(0, i * math.pi / 2 + 0.4, 0) * CFrame.new(0, 0, -8.4)
		box(
			model,
			"DrownedStele",
			foot * CFrame.Angles(0.1 * (i - 1), 0, 0.12 * (1 - i)),
			0,
			1.2,
			0,
			1.4,
			4.4 + i % 2,
			0.8,
			wet
		)
		box(
			model,
			"SteleLine",
			foot * CFrame.Angles(0.1 * (i - 1), 0, 0.12 * (1 - i)),
			0,
			1.6,
			-0.42,
			0.18,
			2.6,
			0.06,
			tide,
			TRIM
		)
	end
end

function Dressing.build(root: Instance)
	survey(root)
	local folder = Kit.folder(root, "Dressing")
	drowned(folder)
	stones(folder)
	towers(folder)
	scenes(folder)
	overlooks(folder)
	roads(folder)
	runes(folder)
	table.clear(blocks)
	table.clear(keepOff)
end

return Dressing
