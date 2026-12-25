--!strict
-- The Ashen Colosseum and the Forgotten Vault (south): a sunken arena under broken arcades, half taken back by
-- roots, a roofed passage to the sealed Inner Vault, and a hidden sanctuary behind a wall that can be broken.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Architecture = require("../Architecture")
local Buildings = require("../Buildings")
local Flora = require("../Flora")
local Interactives = require("../Interactives")
local Kit = require("../Kit")
local Props = require("../Props")
local Realms = require(ReplicatedStorage.Shared.World.Realms)

local SKIN = Kit.SKIN
local RUIN = Architecture.RUIN
local box = Kit.box
local TRIM = { solid = false, shadow = false } :: Kit.Options
local GROUND = { shadow = false } :: Kit.Options

local CX, CZ = -10, 250
local EAST = CFrame.Angles(0, -math.pi / 2, 0)
local SOUTH = CFrame.Angles(0, math.pi, 0)

local Colosseum = {}

local function spot(degrees: number, radius: number, y: number): CFrame
	local angle = math.rad(degrees)
	local at = Vector3.new(CX + math.cos(angle) * radius, y, CZ + math.sin(angle) * radius)
	return CFrame.lookAt(at, Vector3.new(CX, y, CZ))
end

-- The two lanes through the bowl: north (270) to the road, south (90) to the vault.
local function lane(half: number): (number) -> boolean
	return function(degrees: number): boolean
		return Kit.bearingGap(degrees, 270) < half or Kit.bearingGap(degrees, 90) < half
	end
end

local function arena(folder: Instance)
	Kit.drum(folder, "ArenaBed", CFrame.new(CX, 0, CZ), 3.7, 91, SKIN.ash, GROUND)
	for band = 0, 5 do
		local radius = 7 + band * 6.6
		Kit.ring(folder, "ArenaFlag", {
			x = CX,
			z = CZ,
			radius = radius,
			depth = 6.2,
			top = 4 + band % 2 * Kit.BAND,
			step = Kit.STEP,
			height = 0.8,
			segments = math.max(8, math.floor(math.pi * radius / 7.6 + 0.5) * 2),
			overlap = -0.5,
			skip = function(_, index)
				return band > 0 and (index * 7 + band * 3) % 9 == 0
			end,
		}, if band % 2 == 0 then SKIN.ashStone else SKIN.ashDark, GROUND)
	end
	Kit.drum(folder, "ArenaSeal", CFrame.new(CX, 3.5, CZ), 0.54, 7.4, SKIN.ashDark, GROUND)
	for i = 0, 5 do
		local spoke = CFrame.new(CX, 4, CZ) * CFrame.Angles(0, i * math.pi / 3, 0)
		box(folder, "ArenaRune", spoke, 0, 0.08, -2.1, 0.2, 0.08, 2.2, SKIN.ashGlow, TRIM)
	end
	-- old battle damage: scorched gouges with ash drifted into them
	for i = 1, 9 do
		local at = spot(Kit.random(0, 360), Kit.random(12, 38), 4.05 + i * 0.02)
			* CFrame.Angles(0, Kit.random(0, 3), 0)
		box(
			folder,
			"Gouge",
			at,
			0,
			0,
			0,
			Kit.random(5, 10),
			0.08,
			Kit.random(0.5, 1.2),
			SKIN.obsidian,
			TRIM
		)
	end
end

local function stands(folder: Instance)
	Kit.ring(folder, "PodiumWall", {
		x = CX,
		z = CZ,
		radius = 45.4,
		depth = 2.6,
		top = 9.6,
		height = 11,
		segments = 48,
		skip = lane(12),
	}, RUIN.dark, nil)
	Kit.ring(folder, "PodiumCap", {
		x = CX,
		z = CZ,
		radius = 45.2,
		depth = 3.6,
		top = 10.2,
		height = 0.7,
		segments = 48,
		skip = lane(12),
	}, RUIN.trim, nil)
	for tier = 0, 2 do
		local radius = 50.4 + tier * 6.9
		Kit.ring(folder, "SeatTier", {
			x = CX,
			z = CZ,
			radius = radius,
			depth = 6.9,
			top = 10 + tier * 3.4,
			height = 5,
			segments = 48,
			skip = lane(11.5 - tier),
			rise = function(_, index)
				-- whole blocks have slumped
				return if (index * 5 + tier * 11) % 13 == 0 then -1.6 else 0
			end,
		}, if tier == 1 then RUIN.trim else RUIN.body, nil)
		Kit.ring(folder, "SeatLip", {
			x = CX,
			z = CZ,
			radius = radius - 3.3,
			depth = 0.7,
			top = 10.25 + tier * 3.4,
			height = 0.5,
			segments = 48,
			skip = function(degrees, index)
				return lane(11.5 - tier)(degrees) or (index * 5 + tier * 11) % 13 == 0
			end,
		}, RUIN.dark, TRIM)
	end
end

local function arcade(folder: Instance)
	for bay = 0, 23 do
		local degrees = bay * 15 + 7.5
		if not lane(15)(degrees) then
			local at = spot(degrees, 72, 8.6 + bay % 2 * 0.03)
			-- the ring has fallen away in two places; the rest still soars
			local ruined = bay == 3 or bay == 4 or bay == 14 or bay == 20
			Architecture.arch(folder, at, 13, 15, 5, 3, RUIN, if ruined then 0.45 else nil)
			if not ruined then
				box(folder, "ArcadeEntablature", at, 0, 27.4, 0, 19.6, 2, 5.6, RUIN.trim)
				box(folder, "ArcadeFrieze", at, 0, 25.6, 0, 19.2, 1.8, 4.6, RUIN.body)
				if bay % 2 == 0 or bay > 15 then
					Architecture.arch(
						folder,
						at * CFrame.new(0, 28.4, 0),
						11,
						9,
						4,
						2.6,
						RUIN,
						if bay % 4 == 1 then 0.6 elseif bay % 3 == 0 then 0.75 else nil
					)
				end
			else
				Architecture.rubble(folder, at.X, at.Z, Kit.ground(at.X, at.Z), 7, 6, RUIN.body)
			end
		end
	end
end

local function passage(folder: Instance)
	-- walls down the north ramp, and the great entrance over it
	for _, side in { -1, 1 } do
		Architecture.wall(
			folder,
			Vector3.new(CX + side * 11, 2, 184),
			Vector3.new(CX + side * 11, 2, 206),
			13,
			2.6,
			RUIN,
			true
		)
		Interactives.brazier(
			folder,
			CFrame.new(CX + side * 15, Kit.ground(CX + side * 15, 172), 172),
			1.3,
			SKIN.ashGlow,
			RUIN
		)
		Architecture.banner(
			folder,
			Kit.stand(CX + side * 19, 176, 180),
			20,
			Color3.fromRGB(108, 32, 36),
			SKIN.bronze
		)
	end
	Architecture.arch(folder, CFrame.new(CX, 11, 180), 22, 13, 6, 4, RUIN)
	-- one unbroken slope under the arch and out onto the sand, from the level of the road: nothing to trip on,
	-- nothing to climb. The land beneath it is cut away (Realms.ENTRY).
	local ramp = Realms.ENTRY
	local wide = ramp.half * 2
	box(
		folder,
		"EntryThreshold",
		CFrame.new(CX, ramp.top, ramp.from - 6),
		0,
		-0.6,
		0,
		wide,
		1.2,
		12.4,
		RUIN.trim,
		GROUND
	)
	local high = Vector3.new(CX, ramp.top, ramp.from)
	local low = Vector3.new(CX, ramp.foot, ramp.to)
	local slope = CFrame.lookAt((high + low) / 2, low)
	Kit.part(
		folder,
		"EntryRamp",
		slope * CFrame.new(0, -0.6, 0),
		Vector3.new(wide, 1.2, (low - high).Magnitude),
		RUIN.body,
		GROUND
	)
	for i = 0, 6 do
		-- worn courses, too low to catch a foot
		box(
			folder,
			"EntryCourse",
			slope,
			0,
			0.02,
			(i / 6 - 0.5) * (low - high).Magnitude * 0.92,
			wide - 0.6,
			0.08,
			0.5,
			RUIN.dark,
			TRIM
		)
	end
	local lintel =
		box(folder, "EntranceName", CFrame.new(CX, 29.4, 177.6), 0, 0, 0, 15, 3.2, 1, RUIN.dark)
	Interactives.engrave(
		lintel,
		"Engraving",
		"ASHEN COLOSSEUM",
		SKIN.ashGlow.color:Lerp(Color3.new(1, 1, 1), 0.45)
	)
	box(folder, "EntranceAttic", CFrame.new(CX, 41.6, 180), 0, 0, 0, 31, 3, 7, RUIN.trim)
	box(
		folder,
		"EntranceCornice",
		CFrame.new(CX, 43.5, 180),
		0,
		0,
		0,
		33,
		0.9,
		8.4,
		RUIN.dark,
		TRIM
	)
	-- over the cornice the attic goes on in two lower steps, and under it runs a row of blocks
	box(folder, "EntranceStep", CFrame.new(CX, 44.6, 180), 0, 0, 0, 25, 1.5, 6.2, RUIN.body, TRIM)
	box(folder, "EntranceStep", CFrame.new(CX, 45.9, 180), 0, 0, 0, 15, 1.3, 5, RUIN.trim, TRIM)
	for i = 0, 8 do
		local x = CX + (i / 8 - 0.5) * 28.6
		box(folder, "Dentil", CFrame.new(x, 42.55, 180), 0, 0, 0, 1.3, 1, 7.7, RUIN.body, TRIM)
	end
	-- a raised edge round the name
	for _, side in { -1, 1 } do
		local edge = CFrame.new(CX, 29.4 + side * 1.8, 177.6)
		box(folder, "NameEdge", edge, 0, 0, 0, 16.2, 0.5, 1.5, RUIN.trim, TRIM)
		local stop = CFrame.new(CX + side * 7.8, 29.4, 177.6)
		box(folder, "NameEnd", stop, 0, 0, 0, 0.6, 3.2, 1.4, RUIN.trim, TRIM)
	end
	for _, side in { -1, 1 } do
		box(
			folder,
			"EntranceSpandrel",
			CFrame.new(CX + side * 11.6, 33.4, 180),
			0,
			0,
			0,
			7,
			13.6,
			4.4,
			RUIN.body
		)
		box(
			folder,
			"EntranceRoundel",
			CFrame.new(CX + side * 11.6, 36, 180) * CFrame.Angles(0, 0, math.rad(45)),
			0,
			0,
			0,
			2.6,
			2.6,
			5,
			RUIN.trim,
			TRIM
		)
	end
	-- the roofed way south, lit only by its torches
	for i = 0, 3 do
		local z = 299 + i * 7
		for _, side in { -1, 1 } do
			box(
				folder,
				"PassageWall",
				CFrame.new(CX + side * 7.4, 0, z),
				0,
				9,
				0,
				3,
				18,
				7.05,
				RUIN.body
			)
			box(
				folder,
				"PassagePier",
				CFrame.new(CX + side * 5.9, 0, z),
				0,
				9,
				0,
				1,
				14,
				1.8,
				RUIN.trim
			)
			if i % 2 == 0 then
				local torch = CFrame.new(CX + side * 5.4, 11, z)
				box(folder, "TorchArm", torch, 0, 0, 0, 0.5, 2, 0.5, SKIN.ironDark, TRIM)
				local cup =
					box(folder, "TorchCup", torch, 0, 1.2, 0, 0.9, 0.5, 0.9, SKIN.ashGlow, TRIM)
				Kit.light(cup, SKIN.ashGlow.color, 1.6, 18)
			end
		end
		box(
			folder,
			"PassageRoof",
			CFrame.new(CX, 17.8, z),
			0,
			0,
			0,
			18,
			1.8 + (i % 2) * 0.1,
			7.05,
			RUIN.dark
		)
		box(
			folder,
			"PassageFloor",
			CFrame.new(CX, 3.4, z),
			0,
			-1.2,
			0,
			13,
			3.2 + (i % 2) * 0.08,
			7.02,
			RUIN.body,
			GROUND
		)
	end
end

function Colosseum.build(root: Instance)
	local folder = Kit.folder(root, "AshenColosseum")
	arena(folder)
	stands(folder)
	arcade(folder)
	passage(folder)

	for i = 0, 7 do
		Architecture.column(folder, spot(i * 45 + 22.5, 30, 3.9), 19, 3.4, RUIN, i % 3 ~= 0)
	end
	Architecture.fallenColumn(
		folder,
		CFrame.new(CX - 17, 4, CZ + 7) * CFrame.Angles(0, 0.5, 0),
		17,
		3.4,
		RUIN
	)
	Architecture.fallenColumn(
		folder,
		CFrame.new(CX + 14, 4, CZ - 17) * CFrame.Angles(0, -0.7, 0),
		15,
		3.4,
		RUIN
	)
	Architecture.fallenColumn(
		folder,
		CFrame.new(CX + 20, 4, CZ + 19) * CFrame.Angles(0, 1.9, 0),
		13,
		3.2,
		RUIN
	)
	for i = 0, 5 do
		Props.pillar(folder, spot(i * 60 + 5, 19, 3.9), 7.5, 2.5, RUIN, SKIN.ash)
	end
	Props.crackedWall(folder, spot(200, 37, 3.9), 9, 6.5, RUIN)
	Props.crackedWall(folder, spot(340, 37, 3.9), 9, 6.5, RUIN)
	Props.barricade(folder, spot(130, 38, 4), 9)
	Props.barricade(folder, spot(50, 38, 4), 9)
	for i = 0, 4 do
		Props.urn(
			folder,
			spot(228 + i * 4, 41, 4),
			0.8 + (i % 3) * 0.15,
			Color3.fromRGB(132, 92, 74)
		)
	end
	Props.dummy(folder, spot(150, 26, 4))
	Props.dummy(folder, spot(30, 25, 4))

	-- the twin ash braziers burn (or do not) high on the east and west stands
	Interactives.brazier(
		folder,
		spot(0, 57.5, 13.4),
		1.4,
		SKIN.ashGlow,
		RUIN,
		{ gate = "Inner Vault", action = "Rekindle the ash" }
	)
	Interactives.brazier(
		folder,
		spot(180, 57.5, 13.4),
		1.4,
		SKIN.ashGlow,
		RUIN,
		{ gate = "Inner Vault", action = "Rekindle the ash" }
	)

	-- the Inner Vault
	local vault = CFrame.new(CX, 3.9, 343)
	Buildings.hall(folder, vault, {
		width = 36,
		depth = 30,
		height = 22,
		door = 10,
		doorHeight = 12.6,
		masonry = RUIN,
		runes = SKIN.ashGlow,
		skylight = true,
	})
	Interactives.gate(
		folder,
		"Inner Vault",
		"INNER VAULT",
		vault * CFrame.new(0, 0.1, -16.6),
		10,
		12.4,
		SKIN.ashGlow,
		2
	)
	local tomb = vault * CFrame.new(0, 0, 5)
	box(folder, "TombStep", tomb, 0, 0.5, 0, 14, 1.2, 9, RUIN.dark)
	box(folder, "TombStep", tomb, 0, 1.4, 0, 11, 0.8, 6.6, RUIN.trim)
	box(folder, "Tomb", tomb, 0, 3, 0, 8.4, 2.6, 4, RUIN.body)
	box(
		folder,
		"TombLid",
		tomb * CFrame.new(0.4, 4.6, 0) * CFrame.Angles(0, 0.09, 0),
		0,
		0,
		0,
		9,
		0.8,
		4.6,
		RUIN.trim
	)
	box(folder, "TombSeam", tomb, 0, 4.18, 0, 8.5, 0.12, 4.1, SKIN.lava, TRIM)
	local blade = tomb * CFrame.new(0, 5, 0) * CFrame.Angles(0, 0, 0.09)
	box(folder, "BuriedBlade", blade, 0, 3.2, 0, 0.9, 6.4, 0.24, SKIN.ironDark, TRIM)
	box(folder, "BuriedGuard", blade, 0, 6.5, 0, 2.8, 0.4, 0.7, SKIN.bronze, TRIM)
	box(folder, "BuriedGrip", blade, 0, 7.9, 0, 0.45, 2.4, 0.45, SKIN.lacquerDark, TRIM)
	local ember = box(folder, "BuriedEmber", blade, 0, 3.4, 0, 0.16, 5.2, 0.32, SKIN.ashGlow, TRIM)
	Kit.light(ember, SKIN.ashGlow.color, 3.4, 40)
	Kit.emitter(ember, "Ash", {
		texture = "sparkles_main.dds",
		colors = { Color3.fromRGB(255, 160, 120), Color3.fromRGB(150, 50, 44) },
		sizes = { 0.24, 0.2, 0.05 },
		alpha = { 0.1, 0.2, 1 },
		rate = 12,
		life = { 2, 4 },
		speed = { 1, 3 },
		spread = 180,
		push = Vector3.new(0, 1.2, 0),
		glow = 0.9,
		lit = 0,
	})
	for _, side in { -1, 1 } do
		Architecture.guardian(folder, vault * CFrame.new(side * 13, 0, 8), 17, RUIN, SKIN.ashGlow)
		Architecture.column(folder, vault * CFrame.new(side * 9, 0, -7), 20, 3, RUIN, false)
	end
	Interactives.beacon(
		folder,
		"InnerVault",
		vault * CFrame.new(-13, 0.1, -6) * SOUTH,
		SKIN.ashGlow,
		RUIN
	)

	-- the hidden sanctuary: its only door is a cracked wall
	local cell = CFrame.new(-106, 12.4, 262) * EAST
	Buildings.hall(folder, cell, {
		width = 13,
		depth = 12,
		height = 10,
		door = 7,
		doorHeight = 8,
		masonry = RUIN,
		runes = SKIN.goldGlow,
	})
	Props.crackedWall(folder, cell * CFrame.new(0, 0, -7.6), 6.9, 7.9, RUIN)
	local stele = cell * CFrame.new(0, 0, 4)
	box(folder, "SteleFoot", stele, 0, 0.5, 0, 7, 1, 2.2, RUIN.dark)
	local slab = box(folder, "Stele", stele, 0, 4, 0, 5.6, 6, 0.9, RUIN.dark)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Lore"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 60
	gui.LightInfluence = 0.3
	local words = Instance.new("TextLabel")
	words.Size = UDim2.fromScale(1, 1)
	words.BackgroundTransparency = 1
	words.FontFace = Font.fromEnum(Enum.Font.Fondamento)
	words.TextScaled = true
	words.TextWrapped = true
	words.TextColor3 = Color3.fromRGB(255, 214, 140)
	words.Text =
		"Four roads met where the sky was torn.\nFire kept the wound open. Water kept it clean.\nWind kept it a secret.\nAsh is what stayed to watch."
	words.Parent = gui
	gui.Parent = slab
	for _, side in { -1, 1 } do
		for i = 0, 2 do
			local candle = stele * CFrame.new(side * (2.2 + i * 0.7), 1, -1.4 - i * 0.3)
			Kit.drum(folder, "Candle", candle, 0.7 + i * 0.3, 0.36, SKIN.paper, TRIM)
			local wick = Kit.ball(
				folder,
				"CandleFlame",
				(candle * CFrame.new(0, 1 + i * 0.3, 0)).Position,
				0.28,
				SKIN.warmGlow,
				TRIM
			)
			if i == 1 then
				Kit.light(wick, SKIN.warmGlow.color, 1.6, 13)
			end
		end
	end
	Interactives.beacon(
		folder,
		"Sanctuary",
		cell * CFrame.new(-3.6, 0.1, 0.5) * CFrame.Angles(0, -math.pi / 2, 0),
		SKIN.goldGlow,
		RUIN
	)
	Interactives.beacon(folder, "AshenArena", spot(270 + 26, 40, 4), SKIN.ashGlow, RUIN)

	-- roots pour over the stands and trees have taken the seats
	for i, d in { 28, 62, 118, 152, 214, 318 } do
		local points = {
			spot(d, 80, Kit.ground(spot(d, 80, 0).X, spot(d, 80, 0).Z) + 1).Position,
			spot(d + 3, 73, 22).Position,
			spot(d + 7, 66, 18.4).Position,
			spot(d + 5, 58, 14.6).Position,
			spot(d + 10, 50, 11).Position,
			spot(d + 8, 44, 9).Position,
			spot(d + 11, 41, 4.4).Position,
		}
		Flora.root(folder, points, 2.6 - i % 3 * 0.4)
	end
	for i, d in { 38, 142, 226, 332 } do
		local at = spot(d, 84, 0)
		Flora.tree(folder, at.X, at.Z, {
			height = 30 + i * 2,
			spread = 15,
			tone = if i % 2 == 0 then Flora.CHARRED else Flora.GINKGO,
			lean = 9,
			turn = d + 180,
			petals = i % 2 == 1,
		})
	end
	Kit.emitter(
		Kit.anchor(folder, "AshSky", CFrame.new(CX, 34, CZ), Vector3.new(90, 2, 90)),
		"AshFall",
		{
			texture = "smoke_main.dds",
			colors = { Color3.fromRGB(170, 158, 156), Color3.fromRGB(110, 100, 104) },
			sizes = { 0.2, 0.26, 0.14 },
			alpha = { 0.35, 0.3, 1 },
			rate = 26,
			life = { 9, 13 },
			speed = { 1.4, 2.8 },
			spread = 30,
			push = Vector3.new(0.4, -0.2, 0.2),
			spin = 60,
			direction = Enum.NormalId.Bottom,
		}
	)
end

return Colosseum
