--!strict
--[[
	Everything the wind moves: canopies, shrubs, grass, ivy, cloth, hanging lanterns and floating stone. One loop,
	one BulkMoveTo. Each swaying model turns about its pivot by an ambient breeze plus a damped spring; a
	shockwave or a runner kicks the spring and shakes leaves loose.

	Only models within the preset's distance move, and the far half of those only every third frame.

	The wind comes in gusts that travel over the land, so a field bends in waves and not all at once. `hang` lets another
	module (World/LeafDressing) fix parts of its own to a crown: they go with it.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FxPool = require("./FxPool")
local ImpactRules = require(ReplicatedStorage.Shared.World.ImpactRules)
local Quality = require("./Quality")
local SfxController = require("../Audio/SfxController")
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)

type Style = {
	breeze: number,
	pace: number,
	stiffness: number,
	damping: number,
	limit: number,
	give: number,
}

type Unit = {
	model: Model,
	kind: string,
	pivot: Vector3,
	amount: number,
	phase: number,
	leaf: Color3?,
	parts: { BasePart },
	rest: { CFrame },
	hung: { BasePart }?, -- not the world's: put there by `hang`
	hungRest: { CFrame }?,
	rows: { number },
	rowCount: number,
	drop: number,
	side: Vector3,
	-- spring: lean along X and Z, radians, and its speed
	x: number,
	z: number,
	vx: number,
	vz: number,
	active: boolean,
	shedAt: number,
	centre: Vector3, -- of what hangs there
	boopedAt: number, -- when somebody last ran into it (hanging lanterns)
}

local STYLES: { [string]: Style } = {
	Canopy = { breeze = 0.014, pace = 0.9, stiffness = 26, damping = 3.2, limit = 0.2, give = 0.9 },
	Shrub = { breeze = 0.03, pace = 1.5, stiffness = 60, damping = 5, limit = 0.5, give = 3 },
	Grass = { breeze = 0.1, pace = 1.9, stiffness = 70, damping = 6, limit = 1, give = 6 },
	Ivy = { breeze = 0.05, pace = 1.1, stiffness = 40, damping = 4, limit = 0.4, give = 2 },
	Banner = { breeze = 0.16, pace = 2.1, stiffness = 22, damping = 2.2, limit = 1.1, give = 5 },
	Lantern = { breeze = 0.06, pace = 1.3, stiffness = 18, damping = 1.2, limit = 0.9, give = 3.4 },
	Float = { breeze = 0.03, pace = 0.45, stiffness = 14, damping = 2, limit = 0.25, give = 0.6 },
}

local GUST_LONG = 0.045 -- a crest every 140 studs or so
local SHED_EVERY = 1.1 -- seconds between two crowns letting a few leaves go, on the presets that show it

local FoliageSway = {}

local units: { [Model]: Unit } = {}
local list: { Unit } = {}
local cursor = 0
local frameCount = 0
local shedding = 0
local sinceShed = 0

local function add(model: Instance, float: boolean)
	if not model:IsA("Model") or units[model] then
		return
	end
	local parts: { BasePart } = {}
	local rest: { CFrame } = {}
	local rows: { number } = {}
	local middle = Vector3.zero
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			middle += item.CFrame.Position
			table.insert(parts, item)
			table.insert(rest, item.CFrame)
			table.insert(rows, (item:GetAttribute("Row") :: number?) or 1)
		end
	end
	if #parts == 0 then
		return
	end
	local pivot = model:GetAttribute("Pivot")
	local side = model:GetAttribute("Side")
	local leaf = model:GetAttribute("Leaf")
	local kind = if float then "Float" else (model:GetAttribute("Kind") :: string?) or "Shrub"
	local unit: Unit = {
		model = model,
		kind = if STYLES[kind] then kind else "Shrub",
		pivot = if typeof(pivot) == "Vector3" then pivot else rest[1].Position,
		amount = (model:GetAttribute("Amount") :: number?) or 1,
		phase = (model:GetAttribute("Phase") :: number?) or 0,
		leaf = if typeof(leaf) == "Color3" then leaf else nil,
		parts = parts,
		rest = rest,
		hung = nil,
		hungRest = nil,
		rows = rows,
		rowCount = (model:GetAttribute("Rows") :: number?) or 1,
		drop = (model:GetAttribute("Drop") :: number?) or 1,
		side = if typeof(side) == "Vector3" then side else Vector3.xAxis,
		x = 0,
		z = 0,
		vx = 0,
		vz = 0,
		active = false,
		shedAt = 0,
		centre = middle / #parts,
		boopedAt = -math.huge,
	}
	units[model] = unit
	table.insert(list, unit)
end

local function remove(model: Instance)
	local unit = units[model :: Model]
	if unit then
		units[model :: Model] = nil
		local index = table.find(list, unit)
		if index then
			list[index] = list[#list]
			table.remove(list)
		end
	end
end

function FoliageSway.start()
	for tag, float in { [WorldConfig.TAGS.sway] = false, [WorldConfig.TAGS.float] = true } do
		for _, model in CollectionService:GetTagged(tag) do
			add(model, float)
		end
		-- streaming brings models in and out for as long as the player moves
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(model)
			task.defer(add, model, float)
		end)
		CollectionService:GetInstanceRemovedSignal(tag):Connect(remove)
	end
end

export type Crown = { model: Model, pivot: Vector3, parts: { BasePart }, rest: { CFrame } }

-- The crowns of the trees within `reach` of a place, as they stand in still air.
function FoliageSway.crowns(at: Vector3, reach: number): { Crown }
	local out: { Crown } = {}
	for _, unit in list do
		if unit.kind == "Canopy" and (unit.pivot - at).Magnitude < reach then
			table.insert(out, unit)
		end
	end
	return out
end

-- Parts that move with a crown from now on, each from its own `rest`; nil lets go of them. False when it is not there.
function FoliageSway.hang(model: Model, parts: { BasePart }?, rest: { CFrame }?): boolean
	local unit = units[model]
	if unit == nil then
		return false
	end
	unit.hung, unit.hungRest = parts, rest
	return true
end

local function kick(unit: Unit, dx: number, dz: number, force: number)
	local style = STYLES[unit.kind]
	unit.vx += dx * force * style.give
	unit.vz += dz * force * style.give
end

local function shed(unit: Unit, force: number, now: number)
	local leaf = unit.leaf
	if leaf == nil or force < 0.14 or now < unit.shedAt or shedding >= 5 then
		return
	end
	unit.shedAt = now + 0.7
	shedding += 1
	local high = if unit.kind == "Canopy" then 7 else 1.5
	FxPool.burst("Leaves", unit.pivot + Vector3.new(0, high, 0), 12 * force + 3, leaf)
end

-- A shockwave: everything within `radius` is thrown outward (or along dx, dz) and springs back.
function FoliageSway.shock(at: Vector3, radius: number, power: number, dx: number, dz: number)
	local now = os.clock()
	for _, unit in list do
		if unit.active then
			local ox, oz = unit.pivot.X - at.X, unit.pivot.Z - at.Z
			local distance = math.sqrt(ox * ox + oz * oz)
			local reach = radius + (if unit.kind == "Canopy" then 7 else 0)
			local force = ImpactRules.falloff(distance, reach) * power
			if force > 0 and math.abs(unit.pivot.Y - at.Y) < 34 then
				local px, pz = dx, dz
				if px == 0 and pz == 0 then
					local long = math.max(0.1, distance)
					px, pz = ox / long, oz / long
				end
				kick(unit, px, pz, force)
				shed(unit, force, now)
			end
		end
	end
end

-- Runners part the grass and shrubs they pass through. `bodies` holds position and velocity in pairs.
function FoliageSway.brush(bodies: { { at: Vector3, velocity: Vector3 } }, dt: number)
	local now = os.clock()
	for _, unit in list do
		if
			unit.active and (unit.kind == "Grass" or unit.kind == "Shrub" or unit.kind == "Banner")
		then
			for _, body in bodies do
				local ox, oz = unit.pivot.X - body.at.X, unit.pivot.Z - body.at.Z
				local squared = ox * ox + oz * oz
				if squared < 20 and math.abs(unit.pivot.Y - body.at.Y) < 7 then
					local speed = Vector3.new(body.velocity.X, 0, body.velocity.Z).Magnitude
					if speed > 5 then
						local long = math.max(0.4, math.sqrt(squared))
						local force = math.min(1.6, speed / 24) * dt * 9
						kick(
							unit,
							ox / long + body.velocity.X / speed * 0.5,
							oz / long + body.velocity.Z / speed * 0.5,
							force
						)
						if speed > 26 then
							shed(unit, 0.3, now)
						end
					end
				end
			end
		end
	end
end

-- A hanging lantern somebody runs, dashes or swings into: it goes off its hook's plumb line and swings itself out, with a
-- clink and a spark or two. Only the picture moves.
FoliageSway.BOOP_SPEED = 24 -- studs a second: a walk past does nothing
FoliageSway.MOST_BOOPED = 10 -- swinging from it at once
local BOOP_REACH, BOOP_EVERY, BOOP_LASTS = 4.2, 0.7, 4

function FoliageSway.booped(): number
	local now, n = os.clock(), 0
	for _, unit in list do
		n += if now - unit.boopedAt < BOOP_LASTS then 1 else 0
	end
	return n
end

-- `reach` is for a swing, which is longer than a body. Returns how many lanterns it set going.
function FoliageSway.boop(at: Vector3, velocity: Vector3, reach: number?): number
	local flat = Vector3.new(velocity.X, 0, velocity.Z)
	local speed = flat.Magnitude
	if speed < FoliageSway.BOOP_SPEED then
		return 0
	end
	local way = flat / speed
	local far = reach or BOOP_REACH
	local now = os.clock()
	local set = 0
	for _, unit in list do
		if not unit.active or unit.kind ~= "Lantern" or now - unit.boopedAt < BOOP_EVERY then
			continue
		end
		local lamp = unit.centre
		local ox, oz = lamp.X - at.X, lamp.Z - at.Z
		if
			ox * ox + oz * oz > far * far
			or math.abs(lamp.Y - at.Y) > 7.5
			or FoliageSway.booped() >= FoliageSway.MOST_BOOPED
		then
			continue
		end
		unit.boopedAt = now
		set += 1
		kick(unit, way.X, way.Z, math.clamp(speed / 70, 0.4, 1.1) * unit.amount ^ 0.5)
		FxPool.burst("Sparks", lamp, 3)
		SfxController.playAtPosition("LanternClang", lamp, {
			pitch = 0.92 + (unit.phase % 1) * 0.2, -- each lantern has its own note
			volume = math.clamp(speed / 60, 0.5, 1),
		})
	end
	return set
end

local function pose(
	unit: Unit,
	now: number,
	wind: Vector3,
	dt: number,
	parts: { BasePart },
	frames: { CFrame }
)
	local style = STYLES[unit.kind]
	unit.vx += (-style.stiffness * unit.x - style.damping * unit.vx) * dt
	unit.vz += (-style.stiffness * unit.z - style.damping * unit.vz) * dt
	unit.x = math.clamp(unit.x + unit.vx * dt, -style.limit, style.limit)
	unit.z = math.clamp(unit.z + unit.vz * dt, -style.limit, style.limit)

	local gale = 1 + Quality.resonance * 1.2
	local wave = now * style.pace + unit.phase
	local breeze = style.breeze * unit.amount * gale
	local way = wind.Unit
	local crest = math.sin(now * 0.9 - (unit.pivot.X * way.X + unit.pivot.Z * way.Z) * GUST_LONG)
	local gust = 0.6
		+ math.sin(wave) * 0.4
		+ math.sin(wave * 2.7 + 1.3) * 0.2
		+ crest * 0.22 * math.min(1.6, wind.Magnitude)
	local leanX = wind.X * breeze * gust + unit.x
	local leanZ = wind.Z * breeze * gust + math.cos(wave * 0.8) * breeze * 0.35 + unit.z

	if unit.kind == "Banner" then
		-- cloth: each strip hangs from the one above, so the wave travels down it
		local axis = unit.side
		local out = axis:Cross(Vector3.yAxis)
		local push = leanX * out.X + leanZ * out.Z
		local offset = Vector3.zero
		local bend = 0
		local frameOf: { CFrame } = table.create(unit.rowCount)
		for row = 1, unit.rowCount do
			local t = row / unit.rowCount
			local angle = push * (0.4 + t)
				+ math.sin(wave * 1.6 - row * 0.85) * breeze * (0.35 + t) * 0.9
			bend = math.clamp(angle, -1.25, 1.25)
			local turned = CFrame.fromAxisAngle(axis, -bend)
			local hang = turned:VectorToWorldSpace(Vector3.new(0, -unit.drop, 0))
			local straight = Vector3.new(0, -unit.drop * (row - 0.5), 0)
			frameOf[row] = CFrame.new(unit.pivot + offset + hang / 2)
				* turned
				* CFrame.new(-(unit.pivot + straight))
			offset += hang
		end
		for i, part in unit.parts do
			table.insert(parts, part)
			table.insert(frames, frameOf[math.min(unit.rows[i], unit.rowCount)] * unit.rest[i])
		end
		return
	end
	local turn: CFrame
	if unit.kind == "Float" then
		local rise = math.sin(wave) * 0.9 * unit.amount
		turn = CFrame.new(unit.pivot + Vector3.new(0, rise, 0))
			* CFrame.Angles(leanZ * 0.4, math.sin(wave * 0.6) * 0.16 * unit.amount, -leanX * 0.4)
			* CFrame.new(-unit.pivot)
	else
		turn = CFrame.new(unit.pivot) * CFrame.Angles(leanZ, 0, -leanX) * CFrame.new(-unit.pivot)
	end
	-- something hanging swings the other way about its hook than something standing leans about its foot
	if unit.kind == "Lantern" or unit.kind == "Ivy" then
		turn = CFrame.new(unit.pivot) * CFrame.Angles(-leanZ, 0, leanX) * CFrame.new(-unit.pivot)
	end
	for i, part in unit.parts do
		table.insert(parts, part)
		table.insert(frames, turn * unit.rest[i])
	end
	local hung, hungRest = unit.hung, unit.hungRest
	if hung and hungRest then
		for i, part in hung do
			table.insert(parts, part)
			table.insert(frames, turn * hungRest[i])
		end
	end
end

-- Now and then a crown near the camera lets a few leaves go of itself.
local function loose(eye: Vector3, dt: number)
	sinceShed += dt
	if sinceShed < SHED_EVERY or Quality.preset.cinema <= 0 or Quality.relief > 0 then
		return
	end
	sinceShed = 0
	local from = math.random(#list)
	for i = 0, math.min(#list, 60) - 1 do
		local unit = list[(from + i - 1) % #list + 1]
		if
			unit.kind == "Canopy"
			and unit.active
			and unit.leaf
			and (unit.pivot - eye).Magnitude < 90
		then
			FxPool.burst("Falling", unit.centre, 3, unit.leaf)
			return
		end
	end
end

function FoliageSway.step(dt: number)
	local camera = workspace.CurrentCamera
	if not camera or #list == 0 then
		return
	end
	local eye = camera.CFrame.Position
	local reach = Quality.reach(Quality.preset.swayDistance)
	frameCount += 1
	shedding = 0
	-- refresh who is near, a slice per frame
	for _ = 1, math.min(#list, 90) do
		cursor = cursor % #list + 1
		local unit = list[cursor]
		unit.active = (unit.pivot - eye).Magnitude < reach
	end
	loose(eye, dt)
	local gustWind = workspace.GlobalWind
	local wind = if gustWind.Magnitude > 0.5
		then gustWind.Unit * math.clamp(gustWind.Magnitude / 10, 0.4, 2.2)
		else Vector3.new(0.4, 0, 0.2)
	local parts: { BasePart } = {}
	local frames: { CFrame } = {}
	local now = os.clock()
	local slow = math.min(dt, 0.05)
	for index, unit in list do
		if unit.active then
			local near = (unit.pivot - eye).Magnitude < reach * 0.5
			if near then
				pose(unit, now, wind, slow, parts, frames)
			elseif (index + frameCount) % 3 == 0 then
				pose(unit, now, wind, math.min(slow * 3, 0.06), parts, frames)
			end
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

return FoliageSway
