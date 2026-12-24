--!strict
--[[
	Keeps far scenery cheap. Ambient lights and emitters are switched off beyond the preset's distances, small trim
	is taken out of the world a map cell at a time, and waterfall streaks are scrolled only when somebody is
	near. Everything is looked at in slices, never all in one frame. Lights also flare here when a shockwave
	passes, and cool back down.

	An instance whose "Off" attribute is true (an unlit brazier, a broken lantern) stays off whatever the distance.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FxPool = require("./FxPool")
local ImpactRules = require(ReplicatedStorage.Shared.World.ImpactRules)
local Quality = require("./Quality")
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)

type Lamp = { light: PointLight, base: number, flare: number, near: boolean, falterUntil: number }
type Source = { emitter: ParticleEmitter, base: number }
type Cell = { folder: Instance, home: Instance, centre: Vector3, reach: number, shown: boolean }
type Streak = {
	part: BasePart,
	rest: CFrame,
	top: number,
	foot: number,
	speed: number,
	offset: number,
}

local AmbientCulling = {}

local lamps: { Lamp } = {}
local sources: { Source } = {}
local cells: { Cell } = {}
local streaks: { Streak } = {}
local lampCursor, sourceCursor = 0, 0
local cellCursor = 0
local shelf: Folder

local CELLS_LOOKED_AT = 12 -- a frame
local CELLS_MOVED = 2 -- a frame: taking a cell in or out costs far more than looking at it

local function follow(tag: string, add: (Instance) -> (), remove: (Instance) -> ())
	for _, instance in CollectionService:GetTagged(tag) do
		add(instance)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(add)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(remove)
end

local function drop<T>(list: { T }, matches: (T) -> boolean)
	for index = #list, 1, -1 do
		if matches(list[index]) then
			list[index] = list[#list]
			table.remove(list)
			return
		end
	end
end

local function placeOf(instance: Instance): Vector3?
	local parent = instance.Parent
	return if parent and parent:IsA("BasePart") then parent.Position else nil
end

function AmbientCulling.start()
	shelf = Instance.new("Folder")
	shelf.Name = "ValleyFarDetail"
	shelf.Parent = ReplicatedStorage
	follow(WorldConfig.TAGS.light, function(light)
		if light:IsA("PointLight") then
			table.insert(lamps, {
				light = light,
				base = (light:GetAttribute("Base") :: number?) or light.Brightness,
				flare = 0,
				near = true,
				falterUntil = 0,
			})
		end
	end, function(light)
		drop(lamps, function(lamp)
			return lamp.light == light
		end)
	end)
	follow(WorldConfig.TAGS.emitter, function(emitter)
		if emitter:IsA("ParticleEmitter") then
			table.insert(sources, {
				emitter = emitter,
				base = (emitter:GetAttribute("Base") :: number?) or emitter.Rate,
			})
		end
	end, function(emitter)
		drop(sources, function(source)
			return source.emitter == emitter
		end)
	end)
	follow(WorldConfig.TAGS.falls, function(part)
		if part:IsA("BasePart") then
			table.insert(streaks, {
				part = part,
				rest = part.CFrame,
				top = (part:GetAttribute("Top") :: number?) or part.Position.Y,
				foot = (part:GetAttribute("Foot") :: number?) or part.Position.Y,
				speed = (part:GetAttribute("Speed") :: number?) or 24,
				offset = part.Position.Y,
			})
		end
	end, function(part)
		drop(streaks, function(streak)
			return streak.part == part
		end)
	end)
	-- the cells are shelved by this module itself, so only their first arrival matters
	local known: { [Instance]: boolean } = {}
	follow(WorldConfig.TAGS.detail, function(folder)
		local centre = folder:GetAttribute("Centre")
		if not known[folder] and typeof(centre) == "Vector3" and folder.Parent then
			known[folder] = true
			table.insert(cells, {
				folder = folder,
				home = folder.Parent,
				centre = centre,
				reach = (folder:GetAttribute("Reach") :: number?) or 70,
				shown = true,
			})
		end
	end, function() end)
end

-- Lights within a shockwave flare up and throw a few embers.
function AmbientCulling.flare(at: Vector3, radius: number, power: number)
	local embers = 0
	for _, lamp in lamps do
		if lamp.near and lamp.light.Enabled then
			local place = placeOf(lamp.light)
			if place then
				local force = ImpactRules.falloff((place - at).Magnitude, radius) * power
				if force > 0.05 then
					lamp.flare = math.max(lamp.flare, force)
					if embers < 4 then
						embers += 1
						FxPool.burst("Embers", place, 8 * force + 2, lamp.light.Color)
					end
				end
			end
		end
	end
end

-- The nearest lamp that is lit within `reach`, or nil.
function AmbientCulling.lampNear(at: Vector3, reach: number): Vector3?
	local best: Vector3?, closest = nil, reach
	for _, lamp in lamps do
		if lamp.near and lamp.light.Enabled then
			local place = placeOf(lamp.light)
			local far = if place then (place - at).Magnitude else math.huge
			if far < closest then
				best, closest = place, far
			end
		end
	end
	return best
end

-- Lights within `radius` lose their nerve for `seconds`: down to a flicker, each in its own time, and back.
function AmbientCulling.falter(at: Vector3, radius: number, seconds: number)
	local now = os.clock()
	for _, lamp in lamps do
		if lamp.near and lamp.light.Enabled then
			local place = placeOf(lamp.light)
			if place and (place - at).Magnitude < radius then
				lamp.falterUntil = now + seconds * (0.6 + math.random() * 0.8)
			end
		end
	end
end

function AmbientCulling.step(dt: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	local preset = Quality.preset
	for _ = 1, math.min(#lamps, 40) do
		lampCursor = lampCursor % #lamps + 1
		local lamp = lamps[lampCursor]
		local place = placeOf(lamp.light)
		lamp.near = place ~= nil and (place - eye).Magnitude < Quality.reach(preset.lightDistance)
		lamp.light.Enabled = lamp.near and lamp.light:GetAttribute("Off") ~= true
	end
	local now = os.clock()
	for _, lamp in lamps do
		local faltering = lamp.falterUntil > now
		if lamp.flare > 0 or lamp.falterUntil > 0 then
			lamp.flare = math.max(0, lamp.flare - dt * 1.4)
			local steady = lamp.base * (1 + lamp.flare * 2.2)
			lamp.light.Brightness = if faltering
				then steady * (0.1 + math.random() * 0.4)
				else steady
			if not faltering then
				lamp.falterUntil = 0
			end
		end
	end
	local reach = if preset.ambientParticles
		then Quality.reach(preset.emitterDistance)
		else Quality.reach(preset.emitterDistance * 0.6)
	for _ = 1, math.min(#sources, 30) do
		sourceCursor = sourceCursor % #sources + 1
		local source = sources[sourceCursor]
		local place = placeOf(source.emitter)
		source.emitter.Enabled = place ~= nil
			and (place - eye).Magnitude < reach
			and source.emitter:GetAttribute("Off") ~= true
		source.emitter.Rate = source.base * preset.emitterRate * (1 + Quality.resonance * 0.8)
	end
	-- (a place that streams keeps far parts away by itself)
	if not workspace.StreamingEnabled then
		local moved = 0
		for _ = 1, math.min(#cells, CELLS_LOOKED_AT) do
			cellCursor = cellCursor % #cells + 1
			local cell = cells[cellCursor]
			local dx, dz = cell.centre.X - eye.X, cell.centre.Z - eye.Z
			local distance = math.sqrt(dx * dx + dz * dz) - cell.reach
			-- a margin between hiding and showing, so standing on the line does not flicker
			local show = distance
				< Quality.reach(preset.detailDistance) + (if cell.shown then 16 else 0)
			if show ~= cell.shown then
				cell.shown = show
				cell.folder.Parent = if show then cell.home else shelf
				moved += 1
				if moved >= CELLS_MOVED then
					break
				end
			end
		end
	end
	local parts: { BasePart } = {}
	local frames: { CFrame } = {}
	for _, streak in streaks do
		if (streak.rest.Position - eye).Magnitude < preset.emitterDistance then
			local half = streak.part.Size.Y / 2
			streak.offset -= streak.speed * dt
			if streak.offset < streak.foot + half then
				streak.offset = streak.top - half
			end
			table.insert(parts, streak.part)
			table.insert(
				frames,
				streak.rest + Vector3.new(0, streak.offset - streak.rest.Position.Y, 0)
			)
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

return AmbientCulling
