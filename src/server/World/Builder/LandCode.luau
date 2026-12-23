--!strict
--!native
--[[
	The surveyed land as text, so that `lune run build` can put it into the place file and a server only has to read it.
	Working the land out of WorldShape is most of what building it costs; this skips that. Pure.

	Every column of the height map takes five characters, 6 bits each: three for the height (1/256 stud, far finer than a
	voxel's own occupancy), one for the material, one for the water that stands there. Characters are 48 to 111, which any
	text property holds as they are. The first string is the header; each further one is a strip of the map.
]]

export type Ball = { x: number, y: number, z: number, radius: number, material: string }
export type Land = {
	columns: number, -- on a side
	heights: buffer, -- f32 per column, row after row along z
	materials: buffer, -- u8 per column: a place in `names`
	waters: buffer, -- u8 per column: a place in `levels`, 0 for dry
	names: { string },
	levels: { number },
	balls: { Ball },
}

local LandCode = {}

local STRIP = 16 -- rows in one string: about 38,000 characters, well under what a StringValue holds
local ZERO = 48
local LOW = 256 -- added to a height before it is written, so that none is negative
local FINE = 256

local function digits(out: buffer, at: number, value: number)
	buffer.writeu8(out, at, ZERO + value // 4096)
	buffer.writeu8(out, at + 1, ZERO + value // 64 % 64)
	buffer.writeu8(out, at + 2, ZERO + value % 64)
end

function LandCode.encode(land: Land): { string }
	assert(#land.names <= 64 and #land.levels < 64, "one character holds 64 of a kind")
	local balls = table.create(#land.balls)
	for i, ball in land.balls do
		balls[i] = string.format(
			"%.2f,%.2f,%.2f,%.2f,%s",
			ball.x,
			ball.y,
			ball.z,
			ball.radius,
			ball.material
		)
	end
	local levels = table.create(#land.levels)
	for i, level in land.levels do
		levels[i] = string.format("%.4f", level)
	end
	local out = {
		table.concat({
			tostring(land.columns),
			table.concat(land.names, ","),
			table.concat(levels, ","),
			table.concat(balls, ";"),
		}, "|"),
	}
	local columns = land.columns
	for row = 0, columns - 1, STRIP do
		local rows = math.min(STRIP, columns - row)
		local text = buffer.create(rows * columns * 5)
		for i = 0, rows * columns - 1 do
			local index = row * columns + i
			local height = math.round((buffer.readf32(land.heights, index * 4) + LOW) * FINE)
			assert(height >= 0 and height < 262144, "a height the code cannot hold")
			digits(text, i * 5, height)
			buffer.writeu8(text, i * 5 + 3, ZERO + buffer.readu8(land.materials, index))
			buffer.writeu8(text, i * 5 + 4, ZERO + buffer.readu8(land.waters, index))
		end
		table.insert(out, buffer.tostring(text))
	end
	return out
end

-- The land again, or nil when the text is not whole (a place somebody edited): then it has to be surveyed anew.
function LandCode.decode(strings: { string }): Land?
	local header = if strings[1] then string.split(strings[1], "|") else {}
	local columns = tonumber(header[1])
	if #header ~= 4 or columns == nil or columns < 1 then
		return nil
	end
	local land: Land = {
		columns = columns,
		heights = buffer.create(columns * columns * 4),
		materials = buffer.create(columns * columns),
		waters = buffer.create(columns * columns),
		names = string.split(header[2], ","),
		levels = {},
		balls = {},
	}
	for text in string.gmatch(header[3], "[^,]+") do
		local level = tonumber(text)
		if level == nil then
			return nil
		end
		table.insert(land.levels, level)
	end
	for text in string.gmatch(header[4], "[^;]+") do
		local fields = string.split(text, ",")
		local x, y, z, radius =
			tonumber(fields[1]), tonumber(fields[2]), tonumber(fields[3]), tonumber(fields[4])
		if not (x and y and z and radius and fields[5]) then
			return nil
		end
		table.insert(land.balls, { x = x, y = y, z = z, radius = radius, material = fields[5] })
	end
	local index = 0
	for i = 2, #strings do
		local text = buffer.fromstring(strings[i])
		local held = buffer.len(text) / 5
		if held % 1 ~= 0 or index + held > columns * columns then
			return nil
		end
		for at = 0, held - 1 do
			local a = buffer.readu8(text, at * 5) - ZERO
			local b = buffer.readu8(text, at * 5 + 1) - ZERO
			local c = buffer.readu8(text, at * 5 + 2) - ZERO
			local material = buffer.readu8(text, at * 5 + 3) - ZERO
			local water = buffer.readu8(text, at * 5 + 4) - ZERO
			if material < 0 or material >= #land.names or water < 0 or water > #land.levels then
				return nil
			end
			buffer.writef32(land.heights, index * 4, (a * 4096 + b * 64 + c) / FINE - LOW)
			buffer.writeu8(land.materials, index, material)
			buffer.writeu8(land.waters, index, water)
			index += 1
		end
	end
	return if index == columns * columns then land else nil
end

return LandCode
