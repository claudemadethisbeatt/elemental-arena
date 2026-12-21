--!strict
--[[
	Pure bookkeeping of live Domain/Sky ults: who cast it, where, how far, until when. The server keeps one
	registry so a domain can never outlive its caster: it ends on its timer, when the caster dies, or when
	the caster leaves (src/server/UltService.luau drives those three; this only stores and answers).
	One live domain per caster: a new cast replaces the old one.
]]

export type Vec = { x: number, y: number, z: number }

export type Entry = {
	id: number,
	casterId: number, -- Player.UserId
	origin: Vec,
	radius: number,
	tier: string,
	endsAt: number,
}

export type Registry = {
	byCaster: { [number]: Entry },
	nextId: number,
}

local DomainRegistry = {}

function DomainRegistry.new(): Registry
	return { byCaster = {}, nextId = 1 }
end

-- Returns the new entry and the entry it replaced, if any.
function DomainRegistry.add(
	registry: Registry,
	casterId: number,
	origin: Vec,
	radius: number,
	tier: string,
	endsAt: number
): (Entry, Entry?)
	local replaced = registry.byCaster[casterId]
	local entry: Entry = {
		id = registry.nextId,
		casterId = casterId,
		origin = { x = origin.x, y = origin.y, z = origin.z },
		radius = radius,
		tier = tier,
		endsAt = endsAt,
	}
	registry.nextId += 1
	registry.byCaster[casterId] = entry
	return entry, replaced
end

function DomainRegistry.get(registry: Registry, casterId: number): Entry?
	return registry.byCaster[casterId]
end

-- Caster died or left. Returns the removed entry, nil if they had none.
function DomainRegistry.removeCaster(registry: Registry, casterId: number): Entry?
	local entry = registry.byCaster[casterId]
	registry.byCaster[casterId] = nil
	return entry
end

-- Remove and return every domain whose time is up.
function DomainRegistry.expire(registry: Registry, now: number): { Entry }
	local ended: { Entry } = {}
	for casterId, entry in registry.byCaster do
		if now >= entry.endsAt then
			table.insert(ended, entry)
			registry.byCaster[casterId] = nil
		end
	end
	return ended
end

function DomainRegistry.count(registry: Registry): number
	local n = 0
	for _ in registry.byCaster do
		n += 1
	end
	return n
end

function DomainRegistry.contains(entry: Entry, position: Vec): boolean
	local dx, dy, dz =
		position.x - entry.origin.x, position.y - entry.origin.y, position.z - entry.origin.z
	return dx * dx + dy * dy + dz * dz <= entry.radius * entry.radius
end

return DomainRegistry
