--!strict
--[[
	Breakable cover, decided on the server. A prop loses health to impacts, cracks, shatters (its parts are
	hidden and stop colliding) and reforms after a while, never around somebody standing in its place. Clients
	draw all of it from the attributes Stage, HitSeq, HitX, HitZ and HitKind.

]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ImpactRules = require(ReplicatedStorage.Shared.World.ImpactRules)
local Ms = require(ReplicatedStorage.Shared.Ms)
local Timings = require(ReplicatedStorage.Shared.Config.Timings)
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)

type Piece = { part: BasePart, transparency: number, collide: boolean, query: boolean }
type Entry = {
	model: Model,
	centre: Vector3,
	reach: number, -- horizontal radius of its bounding box
	half: number, -- half its height
	maxHealth: number,
	health: number,
	stage: number,
	pieces: { Piece },
	lights: { PointLight },
	touchedAt: number,
	brokenAt: number,
	regenMs: number,
}

local PropService = {}

local props: { Entry } = {}
local dummies: { { model: Model, centre: Vector3, lastHit: number } } = {}

local function hide(entry: Entry, hidden: boolean)
	for _, piece in entry.pieces do
		piece.part.Transparency = if hidden then 1 else piece.transparency
		piece.part.CanCollide = piece.collide and not hidden
		piece.part.CanQuery = piece.query and not hidden
	end
	for _, light in entry.lights do
		light:SetAttribute("Off", hidden)
		light.Enabled = not hidden
	end
end

local function damage(entry: Entry, amount: number, dx: number, dz: number, now: number)
	if entry.stage == 2 or amount <= 0 or amount ~= amount then
		return
	end
	entry.health = math.max(0, entry.health - amount)
	entry.touchedAt = now
	local model = entry.model
	model:SetAttribute("Health", entry.health)
	model:SetAttribute("HitX", dx)
	model:SetAttribute("HitZ", dz)
	model:SetAttribute("HitSeq", ((model:GetAttribute("HitSeq") :: number?) or 0) + 1)
	local stage = ImpactRules.stage(entry.health, entry.maxHealth, WorldConfig.CRACKED_AT)
	if stage ~= entry.stage then
		entry.stage = stage
		if stage == 2 then
			entry.brokenAt = now
			hide(entry, true)
		end
		model:SetAttribute("Stage", stage)
	end
end

local function mend(entry: Entry)
	entry.health = entry.maxHealth
	if entry.stage == 2 then
		hide(entry, false)
	end
	entry.stage = 0
	entry.model:SetAttribute("Health", entry.maxHealth)
	entry.model:SetAttribute("Stage", 0)
end

local function outward(from: Vector3, to: Vector3): (number, number)
	local dx, dz = to.X - from.X, to.Z - from.Z
	local long = math.sqrt(dx * dx + dz * dz)
	if long < 0.01 then
		return 0, 1
	end
	return dx / long, dz / long
end

-- Everything breakable within `radius` of a point is hit; the edge of the circle does less.
function PropService.impact(
	at: Vector3,
	radius: number,
	amount: number,
	dx: number,
	dz: number,
	now: number,
	kind: string?
)
	if radius ~= radius or amount ~= amount then
		return
	end
	for _, entry in props do
		local offset = entry.centre - at
		local flat = math.max(0, math.sqrt(offset.X ^ 2 + offset.Z ^ 2) - entry.reach)
		if flat < radius and math.abs(offset.Y) < entry.half + math.min(radius, 8) then
			local px, pz = dx, dz
			if px == 0 and pz == 0 then
				px, pz = outward(at, entry.centre)
			end
			-- contact counts in full; only the outer half of a shockwave weakens
			local share = math.min(1, ImpactRules.falloff(flat, radius) * 1.35)
			damage(entry, amount * share, px, pz, now)
		end
	end
	for _, dummy in dummies do
		local offset = dummy.centre - at
		if offset.Magnitude < radius + 2 and now - dummy.lastHit > 0.12 then
			dummy.lastHit = now
			local px, pz = dx, dz
			if px == 0 and pz == 0 then
				px, pz = outward(at, dummy.centre)
			end
			dummy.model:SetAttribute("HitKind", kind)
			dummy.model:SetAttribute("HitX", px)
			dummy.model:SetAttribute("HitZ", pz)
			dummy.model:SetAttribute(
				"HitSeq",
				((dummy.model:GetAttribute("HitSeq") :: number?) or 0) + 1
			)
		end
	end
end

-- Regrowth. `bodies` are the fighters' positions: a wall never closes on one.
function PropService.step(now: number, bodies: { Vector3 })
	for _, entry in props do
		if entry.stage == 2 and now - entry.brokenAt >= Ms.seconds(entry.regenMs) then
			local clear = true
			for _, body in bodies do
				local offset = body - entry.centre
				if
					math.sqrt(offset.X ^ 2 + offset.Z ^ 2) < entry.reach + 3
					and math.abs(offset.Y) < entry.half + 5
				then
					clear = false
					break
				end
			end
			if clear then
				mend(entry)
			end
		elseif entry.stage == 1 and now - entry.touchedAt >= Ms.seconds(Timings.propHealMs) then
			mend(entry)
		end
	end
end

function PropService.start(world: Instance)
	for _, model in CollectionService:GetTagged(WorldConfig.TAGS.prop) do
		if model:IsA("Model") and model:IsDescendantOf(world) then
			local frame, size = model:GetBoundingBox()
			local pieces: { Piece } = {}
			local lights: { PointLight } = {}
			for _, item in model:GetDescendants() do
				if item:IsA("BasePart") then
					table.insert(pieces, {
						part = item,
						transparency = item.Transparency,
						collide = item.CanCollide,
						query = item.CanQuery,
					})
				elseif item:IsA("PointLight") then
					table.insert(lights, item)
				end
			end
			local maxHealth = (model:GetAttribute("MaxHealth") :: number?) or 100
			local entry: Entry = {
				model = model,
				centre = frame.Position,
				reach = math.max(size.X, size.Z) / 2,
				half = size.Y / 2,
				maxHealth = maxHealth,
				health = maxHealth,
				stage = 0,
				pieces = pieces,
				lights = lights,
				touchedAt = 0,
				brokenAt = 0,
				regenMs = (model:GetAttribute("RegenMs") :: number?) or Timings.propRegenMs,
			}
			table.insert(props, entry)
		end
	end
	for _, model in CollectionService:GetTagged(WorldConfig.TAGS.dummy) do
		if model:IsA("Model") and model:IsDescendantOf(world) then
			table.insert(
				dummies,
				{ model = model, centre = (model:GetBoundingBox()).Position, lastHit = 0 }
			)
		end
	end
end

return PropService
