--!strict
--[[
	Turns what can be seen of a fighter (speed, ground contact, the combat attributes the game publishes) into
	impacts on the world, pure. The server uses them to damage props, every client uses the same ones for
	scars, swaying leaves and splashes, so both sides agree without a message being sent.
]]

export type Snapshot = {
	x: number,
	y: number,
	z: number,
	vx: number,
	vy: number,
	vz: number,
	facingX: number,
	facingZ: number,
	grounded: boolean,
	combatState: string?,
	dropState: string?,
	ultSeq: number?,
	awakenedUntil: number?, -- server time
	serverNow: number,
}

export type Kind = "Dash" | "Slam" | "SkyLanding" | "Strike" | "Cast" | "Ultimate" | "Awaken"

export type Impact = {
	kind: Kind,
	x: number,
	y: number,
	z: number,
	dx: number, -- unit push direction on the ground plane; 0, 0 is outward from the centre
	dz: number,
	radius: number,
	damage: number, -- to props
	power: number, -- 0..1, how strongly the scenery answers
	scar: number, -- radius of the mark left in the ground, 0 for none
}

export type Memory = {
	last: Snapshot?,
	fall: number, -- fastest downward speed since leaving the ground
	awakened: boolean,
}

type Shape = { radius: number, damage: number, power: number, scar: number, ahead: number }

local ImpactRules = {}

local SHAPES: { [Kind]: Shape } = {
	Dash = { radius = 7, damage = 35, power = 0.45, scar = 0, ahead = 2 },
	Slam = { radius = 9, damage = 45, power = 0.6, scar = 4, ahead = 0 },
	SkyLanding = { radius = 20, damage = 100, power = 1, scar = 9, ahead = 0 },
	Strike = { radius = 5.5, damage = 22, power = 0.25, scar = 0, ahead = 4 },
	Cast = { radius = 9, damage = 40, power = 0.5, scar = 3.5, ahead = 6 },
	Ultimate = { radius = 26, damage = 100, power = 1, scar = 10, ahead = 0 },
	Awaken = { radius = 24, damage = 100, power = 1, scar = 9, ahead = 0 },
}

ImpactRules.SLAM_SPEED = 62 -- studs/s downward; an ordinary jump lands at about 53

local STATE_IMPACTS: { [string]: Kind } = {
	Attacking = "Strike",
	Dashing = "Dash",
	Dodging = "Dash",
	Casting = "Cast",
}

function ImpactRules.newMemory(): Memory
	return { last = nil, fall = 0, awakened = false }
end

local function impact(kind: Kind, now: Snapshot, scale: number): Impact
	local shape = SHAPES[kind]
	local flat = math.sqrt(now.vx * now.vx + now.vz * now.vz)
	local dx, dz = now.facingX, now.facingZ
	if kind == "Dash" and flat > 4 then
		dx, dz = now.vx / flat, now.vz / flat
	end
	local pushed = shape.ahead > 0
	return {
		kind = kind,
		x = now.x + dx * shape.ahead,
		y = now.y,
		z = now.z + dz * shape.ahead,
		dx = if pushed then dx else 0,
		dz = if pushed then dz else 0,
		radius = shape.radius * scale,
		damage = shape.damage * scale,
		power = math.min(1, shape.power * scale),
		scar = shape.scar * scale,
	}
end

-- Compare a new look at a fighter with the last one. Returns what it did to the world; mutates `memory`.
function ImpactRules.observe(memory: Memory, now: Snapshot): { Impact }
	local out: { Impact } = {}
	local last = memory.last
	memory.last = now
	local awakened = now.awakenedUntil ~= nil and now.awakenedUntil > now.serverNow
	if last == nil then
		memory.awakened = awakened
		return out
	end
	local diving = now.dropState == "Diving"

	if now.combatState ~= last.combatState and now.combatState ~= nil then
		local kind: Kind? = STATE_IMPACTS[now.combatState :: string]
		if kind then
			table.insert(out, impact(kind, now, 1))
		end
	end
	if now.dropState == "Landed" and last.dropState ~= "Landed" then
		table.insert(out, impact("SkyLanding", now, 1))
		memory.fall = 0
	end
	if now.ultSeq ~= nil and now.ultSeq ~= last.ultSeq then
		table.insert(out, impact("Ultimate", now, 1))
	end
	if awakened and not memory.awakened then
		table.insert(out, impact("Awaken", now, 1))
	end
	memory.awakened = awakened

	if now.grounded then
		if not last.grounded and memory.fall >= ImpactRules.SLAM_SPEED and not diving then
			table.insert(out, impact("Slam", now, math.clamp(memory.fall / 85, 0.75, 1.5)))
		end
		memory.fall = 0
	else
		memory.fall = math.max(memory.fall, -now.vy)
	end
	return out
end

-- 1 at the centre, 0 at the edge and beyond.
function ImpactRules.falloff(distance: number, radius: number): number
	if radius <= 0 or distance >= radius then
		return 0
	end
	local t = 1 - distance / radius
	return t * (2 - t)
end

-- The stage a prop shows at this health: 0 whole, 1 cracked, 2 shattered.
function ImpactRules.stage(health: number, maxHealth: number, crackedAt: number): number
	if health <= 0 then
		return 2
	end
	return if health <= maxHealth * crackedAt then 1 else 0
end

return table.freeze(ImpactRules)
