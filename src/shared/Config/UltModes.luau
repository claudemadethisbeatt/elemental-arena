--!strict
--[[
	What an Awakened fighter can do that nobody else can, by class: a way of moving that lasts until the Awakening ends, and
	one special on the key that lit it (G), with a cooldown and no other cost. Shared/UltModeRules holds the rules,
	Server/UltModes the bodies. Every number is Provisional: nobody has played them.

	  Flight  Inferno Brawler  flies: rise, sink, boost on the dash key; Meteor Dive onto a marked spot
	  Signal  Volt Herald      runs on the beat the whole arena hears; Tether zips to a fighter or a lantern
	  Skate   Rime Warden      skates on frost that slows whoever crosses it; Shatter breaks the trail open
	  Vigil   Dawn Templar     hovers behind an aura that pushes back and turns shots at every chime; Vesper strikes it early
]]

export type Mode = {
	id: string,
	name: string,
	hint: string, -- how to use it, for the player whose it is; %s is the key of the special
	special: string,
	specialCooldown: number, -- seconds
	-- The pace on foot (studs/s) while it lasts, and how far off the ground a hovering body rides.
	pace: number,
	lift: number?,
	-- Seconds from one beat of the class to the next (the pulse, the hum), counted from the mode's start.
	beat: number?,
}

local Modes: { [string]: Mode } = {
	InfernoBrawler = {
		id = "Flight",
		name = "Thermal Flight",
		hint = "Jump: rise   Sink: descend   Dash: boost   %s: Meteor Dive",
		special = "Meteor Dive",
		specialCooldown = 5,
		pace = 24,
	},
	VoltHerald = {
		id = "Signal",
		name = "Signal Takeover",
		hint = "%s: Tether, to a fighter or a lantern",
		special = "Tether",
		specialCooldown = 1.1,
		pace = 34,
		beat = 1.2,
	},
	RimeWarden = {
		id = "Skate",
		name = "Black Ice",
		hint = "Your trail slows whoever crosses it   %s: Shatter it",
		special = "Shatter",
		specialCooldown = 3.5,
		pace = 44,
	},
	DawnTemplar = {
		id = "Vigil",
		name = "Vanguard Aura",
		hint = "Every chime pushes back and turns shots   %s: Vesper",
		special = "Vesper",
		specialCooldown = 4,
		pace = 28,
		lift = 2.2,
		beat = 2.4,
	},
}
for _, mode in Modes do
	table.freeze(mode)
end

return table.freeze({
	modes = table.freeze(Modes) :: { [string]: Mode },
	flight = table.freeze({
		speed = 46,
		boostSpeed = 92,
		boostSeconds = 0.45,
		boostCooldown = 1.4,
		rise = 28,
		sink = 32,
		accel = 150, -- studs/s2 of any change of course, so it swings round and does not snap
		ceiling = 34, -- above the ground under it
		cruise = 7, -- where it settles after taking off with nothing pressed
		least = 3.4, -- the feet this close to the ground while sinking: down
	}),
	dive = table.freeze({
		reach = 62, -- the furthest spot
		least = 10,
		cone = 0.55, -- a fighter this near the aim (cosine) is the spot
		markSeconds = 0.38, -- it hangs still over its mark: the warning
		speed = 150,
		mostSeconds = 0.9,
		radius = 15,
		damage = 22, -- at the middle; half of it at the rim
		stunSeconds = 0.6,
		knockback = 15,
	}),
	tether = table.freeze({
		reach = 48,
		cone = 0.35,
		freeStuds = 24, -- with nobody and nothing to hold on to
		speed = 230,
		stopShort = 4,
		arcRadius = 13,
		arcs = 3,
		damage = 7,
		stunSeconds = 0.22,
	}),
	frost = table.freeze({
		everyStuds = 4.5,
		seconds = 4,
		width = 3.4, -- half of it: how far from a mark counts as on it
		most = 40,
		slow = 0.38,
		slowSeconds = 0.9,
		burstRadius = 5,
		damage = 9,
		stunSeconds = 0.35,
	}),
	aura = table.freeze({
		radius = 13,
		knockback = 8,
		pushSeconds = 0.18, -- the shortest stun a push needs to move somebody
		vesperRadius = 19,
		vesperKnockback = 14,
		vesperDamage = 10,
		vesperStun = 0.4,
	}),
})
