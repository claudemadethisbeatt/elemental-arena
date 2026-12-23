--!strict
--!native
--[[
	Writes WorldShape's land into Terrain, and takes it away again. It goes in two steps: `survey` works the land out,
	`build` writes what was surveyed. A place made by `lune run build` carries the survey (LandCode) and only does the second.

	The land itself is written as voxels, block by block: that is what gives continuous ridges, soft riverbanks
	and exact ground under every wall. Fill calls then add what a height map cannot hold: overhanging outcrops
	and the crooked basalt fangs of the caldera's rim. Only a skin about 20 studs deep is solid (the
	whole hill, where a cavern is cut into it), so a world 1,920 studs wide stays light.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LandCode = require("./LandCode")
local Pace = require("./Pace")
local WorldShape = require(ReplicatedStorage.Shared.World.WorldShape)

local CELL = 4
local BLOCK = 16 -- columns on a side of one written block
local SKIN_DEPTH = 20
local FLOOR = -64 -- world space covered, relative to the origin
local CEILING = 448

local TerrainBuilder = {}

-- The palette is tuned to the moods; the original colours are saved by the caller.
local TINTS: { [string]: Color3 } = {
	LeafyGrass = Color3.fromRGB(92, 112, 56),
	Grass = Color3.fromRGB(110, 118, 66),
	Ground = Color3.fromRGB(110, 90, 72),
	Mud = Color3.fromRGB(84, 72, 62),
	Rock = Color3.fromRGB(104, 100, 110),
	Slate = Color3.fromRGB(96, 94, 104),
	Limestone = Color3.fromRGB(172, 160, 146),
	Basalt = Color3.fromRGB(86, 77, 84),
	CrackedLava = Color3.fromRGB(236, 92, 34),
	Cobblestone = Color3.fromRGB(112, 104, 102),
	Pavement = Color3.fromRGB(138, 128, 118),
	Sand = Color3.fromRGB(196, 164, 122),
	Snow = Color3.fromRGB(226, 230, 244),
	Ice = Color3.fromRGB(158, 196, 218),
	Glacier = Color3.fromRGB(122, 168, 200),
	Sandstone = Color3.fromRGB(176, 132, 90),
}
TerrainBuilder.TINTS = TINTS

local function material(name: string): Enum.Material
	return (Enum.Material :: any)[name]
end

function TerrainBuilder.paint(terrain: Terrain)
	for name, tint in TINTS do
		terrain:SetMaterialColor(material(name), tint)
	end
end

local function write(
	terrain: Terrain,
	region: Region3,
	solid: any,
	occupancy: any,
	liquid: any,
	size: Vector3
)
	local ok = pcall(function()
		(terrain :: any):WriteVoxelChannels(region, CELL, {
			SolidMaterial = solid,
			SolidOccupancy = occupancy,
			LiquidOccupancy = liquid,
		})
	end)
	if ok then
		return
	end
	-- older engines: one material per voxel, so water takes the voxels the ground leaves mostly empty
	for x = 1, size.X do
		for y = 1, size.Y do
			for z = 1, size.Z do
				if liquid[x][y][z] > 0 and occupancy[x][y][z] < 0.5 then
					solid[x][y][z] = Enum.Material.Water
					occupancy[x][y][z] = liquid[x][y][z]
				end
			end
		end
	end
	terrain:WriteVoxels(region, CELL, solid, occupancy)
end

-- Fill calls that finish the silhouette. `ball` is terrain:FillBall in map space.
function TerrainBuilder.features(
	random: Random,
	ball: (
		x: number,
		y: number,
		z: number,
		radius: number,
		material: string
	) -> ()
)
	-- outcrops: boulders the size of houses, two thirds sunk into steep ground
	local made, tries = 0, 0
	while made < 80 and tries < 6000 do
		tries += 1
		local x, z = random:NextNumber(-860, 860), random:NextNumber(-860, 860)
		local reach = WorldShape.reach(x, z)
		local slope = WorldShape.slope(x, z)
		if reach > WorldShape.PLAY_RADIUS - 40 and slope > 0.8 and slope < 3 then
			local y = WorldShape.height(x, z)
			local radius = random:NextNumber(7, 15)
			local name = if x < -260 and math.abs(z) < 200 then "Basalt" else "Rock"
			ball(x, y - radius * 0.62, z, radius, name)
			ball(x + radius * 0.7, y - radius * 0.66, z + radius * 0.5, radius * 0.8, name)
			ball(x - radius * 0.5, y - radius * 0.5, z - radius * 0.7, radius * 0.6, name)
			made += 1
		end
	end
	-- basalt fangs round the caldera: tapering, leaning inward
	for i = 0, 8 do
		local side = if i % 2 == 0 then 1 else -1
		local x = -176 - i * 21
		local z = side * (118 + (i * 13) % 17)
		local base = WorldShape.height(x, z)
		for step = 0, 19 do
			local t = step / 19
			ball(
				x + t * 7,
				base + t * (34 + i % 3 * 9),
				z - side * t * t * 13,
				10 * (1 - t) + 2.6,
				"Basalt"
			)
		end
	end
end

-- Cuts the Hollow's cavern out of its hill: a domed chamber with a ragged wall, a flat floor, a pool, and the tunnel
-- that leads out to the valley. The hill was written solid for this.
local function cavern(terrain: Terrain, origin: Vector3)
	local cave = WorldShape.CAVE
	local air = Enum.Material.Air
	local middle = origin + Vector3.new(cave.x, 0, cave.z)
	local tall = cave.roof - cave.floor
	-- stacked discs make the dome; it overshoots downward, and the floor is laid afterwards
	local layers = math.ceil(tall / 4)
	for i = 0, layers - 1 do
		local t = (i + 0.5) / layers
		local radius = cave.radius * math.sqrt(1 - t * t)
		terrain:FillCylinder(
			CFrame.new(middle + Vector3.new(0, cave.floor + t * tall, 0)),
			5,
			radius,
			air
		)
	end
	for i = 0, 9 do
		-- bays bitten out of the wall, so that it is not a circle
		local angle = i * 0.628 + 0.2
		terrain:FillBall(
			middle
				+ Vector3.new(
					math.cos(angle) * (cave.radius - 3),
					cave.floor + 7,
					math.sin(angle) * (cave.radius - 3)
				),
			7 + i * 5 % 4,
			air
		)
	end
	local out = Vector3.new(1, 0, 1).Unit
	local from, to = cave.radius - 8, cave.mouth - 8
	local mid = middle + out * ((from + to) / 2)
	local along = CFrame.lookAt(mid, mid + out)
	terrain:FillBlock(
		along * CFrame.new(0, cave.floor + 7, 0),
		Vector3.new(cave.width, 14, to - from),
		air
	)
	-- a rounded crown over the square cut
	terrain:FillCylinder(
		along * CFrame.new(0, cave.floor + 13, 0) * CFrame.Angles(math.pi / 2, 0, 0),
		to - from,
		cave.width / 2,
		air
	)
	terrain:FillCylinder(
		CFrame.new(middle + Vector3.new(0, cave.floor - 4, 0)),
		8,
		cave.radius + 6,
		Enum.Material.Slate
	)
	terrain:FillBlock(
		along * CFrame.new(0, cave.floor - 4, 0),
		Vector3.new(cave.width + 6, 8, to - from + 12),
		Enum.Material.Ground
	)
	local pool = middle - out * 25 + Vector3.new(0, cave.floor, 0)
	terrain:FillCylinder(CFrame.new(pool - Vector3.new(0, 2, 0)), 4, 9, Enum.Material.Water)
end

-- Works out the whole land: how high, of what, and under what water every column stands.
function TerrainBuilder.survey(): LandCode.Land
	local columns = WorldShape.EXTENT * 2 / CELL
	local first = -WorldShape.EXTENT + CELL / 2
	local heights = buffer.create(columns * columns * 4)
	local materials, waters = buffer.create(columns * columns), buffer.create(columns * columns)
	for i = 0, columns - 1 do
		local x = first + i * CELL
		for k = 0, columns - 1 do
			buffer.writef32(heights, (i * columns + k) * 4, WorldShape.height(x, first + k * CELL))
		end
		Pace.breathe()
	end
	local function heightAt(i: number, k: number): number
		local row, column = math.clamp(i, 0, columns - 1), math.clamp(k, 0, columns - 1)
		return buffer.readf32(heights, (row * columns + column) * 4)
	end
	local names: { string }, levels: { number } = {}, {}
	local nameAt: { [string]: number }, levelAt: { [number]: number } = {}, {}
	for i = 0, columns - 1 do
		local x = first + i * CELL
		for k = 0, columns - 1 do
			local z = first + k * CELL
			local dx = heightAt(i + 1, k) - heightAt(i - 1, k)
			local dz = heightAt(i, k + 1) - heightAt(i, k - 1)
			local slope = math.sqrt(dx * dx + dz * dz) / (2 * CELL)
			local name = WorldShape.material(x, z, heightAt(i, k), slope)
			if nameAt[name] == nil then
				table.insert(names, name)
				nameAt[name] = #names - 1
			end
			buffer.writeu8(materials, i * columns + k, nameAt[name])
			local level = WorldShape.waterLevel(x, z)
			if level then
				if levelAt[level] == nil then
					table.insert(levels, level)
					levelAt[level] = #levels
				end
				buffer.writeu8(waters, i * columns + k, levelAt[level])
			end
		end
		Pace.breathe()
	end
	local balls: { LandCode.Ball } = {}
	TerrainBuilder.features(Random.new(41), function(x, y, z, radius, name)
		table.insert(balls, { x = x, y = y, z = z, radius = radius, material = name })
	end)
	return {
		columns = columns,
		heights = heights,
		materials = materials,
		waters = waters,
		names = names,
		levels = levels,
		balls = balls,
	}
end

-- Writes a surveyed land into Terrain. Returns how many voxels that took.
function TerrainBuilder.build(terrain: Terrain, origin: Vector3, land: LandCode.Land): number
	local columns = land.columns
	local reach = columns * CELL / 2
	local function heightAt(i: number, k: number): number
		local row, column = math.clamp(i, 0, columns - 1), math.clamp(k, 0, columns - 1)
		return buffer.readf32(land.heights, (row * columns + column) * 4)
	end
	local solids = table.create(#land.names) :: { Enum.Material }
	for i, name in land.names do
		solids[i] = material(name)
	end

	local function nearCavern(bi: number, bk: number): boolean
		local cave = WorldShape.CAVE
		local size = BLOCK * CELL
		local x, z = -reach + (bi + 0.5) * size, -reach + (bk + 0.5) * size
		return (x - cave.x) ^ 2 + (z - cave.z) ^ 2 < (cave.mouth + size) ^ 2
	end

	local cells = 0
	local air = Enum.Material.Air
	local names, tops, levels = table.create(BLOCK), table.create(BLOCK), table.create(BLOCK)
	for bi = 0, columns / BLOCK - 1 do
		for bk = 0, columns / BLOCK - 1 do
			local low, high = math.huge, -math.huge
			for i = -1, BLOCK do
				for k = -1, BLOCK do
					local h = heightAt(bi * BLOCK + i, bk * BLOCK + k)
					low, high = math.min(low, h), math.max(high, h)
				end
			end
			-- water can stand above the highest ground of a block that is all pool
			local y0 = math.floor((low - SKIN_DEPTH) / CELL) * CELL
			if nearCavern(bi, bk) then
				y0 = math.min(y0, math.floor((WorldShape.CAVE.floor - 16) / CELL) * CELL)
			end
			local y1 = math.ceil((high + 12) / CELL) * CELL
			local ny = (y1 - y0) / CELL
			local solid, occupancy, liquid =
				table.create(BLOCK), table.create(BLOCK), table.create(BLOCK)
			for i = 1, BLOCK do
				local row = (bi * BLOCK + i - 1) * columns + bk * BLOCK
				for k = 1, BLOCK do
					local index = row + k - 1
					names[k] = solids[buffer.readu8(land.materials, index) + 1]
					tops[k] = buffer.readf32(land.heights, index * 4)
					levels[k] = land.levels[buffer.readu8(land.waters, index)] or -math.huge
				end
				local solidX, occupancyX, liquidX =
					table.create(ny), table.create(ny), table.create(ny)
				for j = 1, ny do
					local centre = y0 + (j - 0.5) * CELL
					local solidY, occupancyY, liquidY =
						table.create(BLOCK), table.create(BLOCK), table.create(BLOCK)
					for k = 1, BLOCK do
						local fill = math.clamp((tops[k] - centre) / CELL + 0.5, 0, 1)
						solidY[k] = if fill > 0 then names[k] else air
						occupancyY[k] = fill
						liquidY[k] = if fill >= 1
							then 0
							else math.clamp((levels[k] - centre) / CELL + 0.5, 0, 1)
					end
					solidX[j], occupancyX[j], liquidX[j] = solidY, occupancyY, liquidY
				end
				solid[i], occupancy[i], liquid[i] = solidX, occupancyX, liquidX
			end
			local corner = origin
				+ Vector3.new(-reach + bi * BLOCK * CELL, y0, -reach + bk * BLOCK * CELL)
			local span = Vector3.new(BLOCK * CELL, ny * CELL, BLOCK * CELL)
			write(
				terrain,
				Region3.new(corner, corner + span),
				solid,
				occupancy,
				liquid,
				Vector3.new(BLOCK, ny, BLOCK)
			)
			cells += BLOCK * BLOCK * ny
			Pace.breathe()
		end
	end
	for _, ball in land.balls do
		terrain:FillBall(
			origin + Vector3.new(ball.x, ball.y, ball.z),
			ball.radius,
			material(ball.material)
		)
	end
	cavern(terrain, origin)
	return cells
end

-- Everything this module may have written, as terrain cells.
function TerrainBuilder.region(origin: Vector3): Region3int16
	local extent = WorldShape.EXTENT
	local low = (origin + Vector3.new(-extent, FLOOR, -extent)) / CELL
	local high = (origin + Vector3.new(extent, CEILING, extent)) / CELL
	return Region3int16.new(
		Vector3int16.new(low.X, low.Y, low.Z),
		Vector3int16.new(high.X, high.Y, high.Z)
	)
end

-- Empties that same region, tile by tile. Terrain outside it is not touched.
function TerrainBuilder.clear(terrain: Terrain, origin: Vector3)
	local tile = 128
	local extent = WorldShape.EXTENT
	local tall = CEILING - FLOOR
	for x = -extent, extent - 1, tile do
		for z = -extent, extent - 1, tile do
			local size = Vector3.new(math.min(tile, extent - x), tall, math.min(tile, extent - z))
			local centre = origin + Vector3.new(x + size.X / 2, FLOOR + tall / 2, z + size.Z / 2)
			terrain:FillBlock(CFrame.new(centre), size, Enum.Material.Air)
		end
		Pace.breathe()
	end
end

return TerrainBuilder
