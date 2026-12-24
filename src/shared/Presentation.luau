--!strict
--[[
	What the server tells clients so they can show combat, pure. Two parts, both read-only for clients (they
	never change an outcome):

	State, as attributes on the character: how long until an ability is ready and until a status ends, in
	SERVER time (workspace:GetServerTimeNow(), the same clock on every client), so a client animates a
	cooldown or a status icon without any per-frame replication. A value is computed once, when the cooldown
	or status starts, and written only then; a time in the past means "ready" or "ended".
	  CombatAbility<slot>ReadyAt   absent before the first cast of that slot; a new life is a new character
	  CombatDashReadyAt            the same for the dash and the block, written when their cooldown starts
	  CombatSlideReadyAt           and for the slide and the landing strike
	  CombatLandingReadyAt
	  CombatBlockReadyAt           (a block's starts when it is raised, so it can be past before it is lowered)
	  CombatAwakeningUntil         present while the fighter is Awakened (Inferno Awakening); cleared once it
	                               ends, by defeat or by time, at the next write
	  CombatAwakeningMeter         the meter in coarse steps (Config/Awakening publicStep), written when a step changes
	  CombatEnergy, CombatEnergyAt Elemental Energy: its exact value at server time CombatEnergyAt, written only when it
	                               changes other than by regenerating (spent, earned, charging started or stopped, a new
	                               life); clients add the regeneration themselves with Shared/Energy.predict
	  CombatChargeGainAt           present while charging: the server time energy starts to come in (after the startup)
	  CombatStamina, CombatStaminaAt, CombatStaminaRate, CombatStaminaRegenAt
	                               stamina at a server time, how fast it moves from there (negative while it drains) and
	                               when it begins to come back; written when a dash, a guard, a sprint or a blow changes
	                               it. Clients draw it with Shared/Stamina.predict
	  InCombatUntil                the server time the fighter counts as out of combat (Shared/CombatLock)
	  CombatStatus<kind>Until      present while the status is active at the last write; cleared when it ends
	                               or is used up by a reaction (a status that simply runs out keeps its past time
	                               until it is applied again or used up)

	Events, on one server-to-client remote (Contract: CombatHappened): something happened that a client wants to
	show once (a cast, a swing, a dash, a launch, a hit, a reaction, a cloud). Small flat tables; `check` says whether a table
	is a well-formed event, for clients that want to trust nothing and for tests.

	Provisional (docs/INTEGRATION_CONTRACTS.md): Developer 2 builds against it; changes go through a PR both see.
]]

export type Event = {
	kind: string,
	who: number?, -- the fighter it happened to or the one acting (a UserId)
	by: number?, -- the one who caused it
	ability: string?,
	amount: number?, -- health a hit removed
	blocked: boolean?,
	reaction: string?,
	lethal: boolean?, -- the hit that defeated the fighter
	guard: string?, -- what a guard did about a blocked hit beyond stopping it: "Parry" or "Break"
	reason: string?, -- why a charge ended: "Released", "Full" or "Interrupted"
	id: number?, -- a cloud's id
	stage: number?, -- a light combo stage, 1 up
	seconds: number?,
	x: number?,
	y: number?,
	z: number?,
	dx: number?, -- a unit direction on the ground plane
	dz: number?,
	range: number?, -- how far an effect can travel, studs (already cut short by a wall)
	move: string?, -- which of an Awakened fighter's own moves (UltMove), and where it goes
	tx: number?,
	ty: number?,
	tz: number?,
}

type Kind = { required: { string }, optional: { string } }

-- Which fields each kind has. Anything else is malformed.
local KINDS: { [string]: Kind } = {
	-- `who` started casting `ability`.
	Cast = { required = { "who", "ability" }, optional = {} },
	-- `who`'s cast of `ability` was cancelled before it left (a stun or a death).
	Interrupted = { required = { "who", "ability" }, optional = {} },
	-- `who` began light combo stage `stage`.
	Swing = { required = { "who", "stage" }, optional = {} },
	-- `who`'s dash began, along (dx, dz).
	Dash = { required = { "who", "dx", "dz" }, optional = {} },
	-- `who` went down into a slide along (dx, dz). How long it lasts is CombatState's to say.
	Slide = { required = { "who", "dx", "dz" }, optional = {} },
	-- `who` turned a hard landing into a blow at (x, y, z). Its reach is Config/Landing.
	Shockwave = { required = { "who", "x", "y", "z" }, optional = {} },
	-- `who`'s ability left from (x, y, z) along (dx, dz) for at most `range` studs. Speed and width are Config.
	Launch = {
		required = { "who", "ability", "x", "y", "z", "dx", "dz", "range" },
		optional = {},
	},
	-- `who` was hit for `amount` (after any block) by `by`, with `ability` unless it was a melee hit.
	-- `lethal` is on the blow that ended the fighter: the server's word, the same for everyone who draws it.
	Hit = {
		required = { "who", "amount", "blocked" },
		optional = { "by", "ability", "guard", "lethal" },
	},
	-- `who` was defeated, by `by` (nil: nobody, a fall). Once per life, after the Hit that did it.
	Defeat = { required = { "who" }, optional = { "by", "ability" } },
	-- `by`'s hit made `reaction` on `who`, at (x, y, z).
	Reaction = { required = { "reaction", "who", "by", "x", "y", "z" }, optional = {} },
	-- A cloud `id` appeared at (x, y, z), made by `by`, for `seconds`.
	CloudStart = { required = { "id", "by", "x", "y", "z", "seconds" }, optional = {} },
	-- Cloud `id` lasts `seconds` more from now.
	CloudRefresh = { required = { "id", "seconds" }, optional = {} },
	CloudEnd = { required = { "id" }, optional = {} },
	-- `who` became Awakened (the end of the activation cast).
	Awakened = { required = { "who" }, optional = {} },
	-- `who` began charging Elemental Energy (its startup runs first: CombatChargeGainAt says when energy comes in).
	ChargeStart = { required = { "who" }, optional = {} },
	-- `who`'s charge ended, for `reason`.
	ChargeEnd = { required = { "who", "reason" }, optional = {} },
	-- An Awakened fighter's own move (Config/UltModes): "Mark", "Slam", "Boost", "Zip", "Arc", "Shatter" or "Vesper", at
	-- (x, y, z), to (tx, ty, tz) if it goes somewhere, taking `seconds` if it takes any.
	UltMove = {
		required = { "who", "move", "x", "y", "z" },
		optional = { "tx", "ty", "tz", "seconds" },
	},
}

local NUMBER_FIELDS: { [string]: boolean } = {
	who = true,
	by = true,
	amount = true,
	id = true,
	stage = true,
	seconds = true,
	x = true,
	y = true,
	z = true,
	dx = true,
	dz = true,
	range = true,
	tx = true,
	ty = true,
	tz = true,
}
local STRING_FIELDS: { [string]: boolean } =
	{ ability = true, reaction = true, reason = true, guard = true, move = true }

local Presentation = {}

function Presentation.readyAttribute(slot: number): string
	return "CombatAbility" .. slot .. "ReadyAt"
end

function Presentation.statusAttribute(kind: string): string
	return "CombatStatus" .. kind .. "Until"
end

function Presentation.dashReadyAttribute(): string
	return "CombatDashReadyAt"
end

function Presentation.slideReadyAttribute(): string
	return "CombatSlideReadyAt"
end

function Presentation.landingReadyAttribute(): string
	return "CombatLandingReadyAt"
end

function Presentation.blockReadyAttribute(): string
	return "CombatBlockReadyAt"
end

-- The id of the fighter's style (Config/Styles): what a client needs to draw its combo and its colors.
function Presentation.styleAttribute(): string
	return "CombatStyle"
end

function Presentation.awakeningUntilAttribute(): string
	return "CombatAwakeningUntil"
end

function Presentation.awakeningMeterAttribute(): string
	return "CombatAwakeningMeter"
end

function Presentation.energyAttribute(): string
	return "CombatEnergy"
end

function Presentation.energyAtAttribute(): string
	return "CombatEnergyAt"
end

function Presentation.chargeGainAtAttribute(): string
	return "CombatChargeGainAt"
end

function Presentation.staminaAttribute(): string
	return "CombatStamina"
end

function Presentation.staminaAtAttribute(): string
	return "CombatStaminaAt"
end

function Presentation.staminaRateAttribute(): string
	return "CombatStaminaRate"
end

function Presentation.staminaRegenAtAttribute(): string
	return "CombatStaminaRegenAt"
end

local function round(value: number): number
	return math.floor(value * 1000 + 0.5) / 1000
end

-- The server time `seconds` from now, to the millisecond.
function Presentation.after(serverNow: number, seconds: number): number
	return round(serverNow + seconds)
end

export type Cache = { [string]: { endsAt: number, until_: number } }

-- The server time a status ends, stable while its end does not change (so an unchanged status writes nothing).
-- `endsAt` is on the local clock `now`; nil clears.
function Presentation.statusUntil(
	cache: Cache,
	kind: string,
	endsAt: number?,
	now: number,
	serverNow: number
): number?
	if endsAt == nil then
		cache[kind] = nil
		return nil
	end
	local known = cache[kind]
	if known and known.endsAt == endsAt then
		return known.until_
	end
	local value = Presentation.after(serverNow, endsAt - now)
	cache[kind] = { endsAt = endsAt, until_ = value }
	return value
end

local function finite(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

-- Is `value` a well-formed event: a known kind, every required field, no unknown field, right types.
function Presentation.check(value: unknown): boolean
	if type(value) ~= "table" then
		return false
	end
	local event = value :: { [any]: any }
	local kind = KINDS[event.kind]
	if type(event.kind) ~= "string" or not kind then
		return false
	end
	local allowed: { [string]: boolean } = { kind = true }
	for _, name in kind.required do
		allowed[name] = true
		if event[name] == nil then
			return false
		end
	end
	for _, name in kind.optional do
		allowed[name] = true
	end
	for key, field in event do
		if type(key) ~= "string" or not allowed[key] then
			return false
		end
		if key == "kind" then
			continue
		elseif key == "blocked" or key == "lethal" then
			if type(field) ~= "boolean" then
				return false
			end
		elseif NUMBER_FIELDS[key] then
			if not finite(field) then
				return false
			end
		elseif STRING_FIELDS[key] then
			if type(field) ~= "string" or field == "" then
				return false
			end
		else
			return false
		end
	end
	return true
end

local function make(kind: string, fields: { [string]: any }): Event
	fields.kind = kind
	assert(Presentation.check(fields), "malformed " .. kind .. " event")
	return table.freeze(fields) :: any
end

function Presentation.cast(who: number, ability: string): Event
	return make("Cast", { who = who, ability = ability })
end

function Presentation.interrupted(who: number, ability: string): Event
	return make("Interrupted", { who = who, ability = ability })
end

function Presentation.swing(who: number, stage: number): Event
	return make("Swing", { who = who, stage = stage })
end

function Presentation.dash(who: number, dx: number, dz: number): Event
	return make("Dash", { who = who, dx = dx, dz = dz })
end

function Presentation.slide(who: number, dx: number, dz: number): Event
	return make("Slide", { who = who, dx = dx, dz = dz })
end

-- A hard landing turned into a blow, at the feet.
function Presentation.shockwave(who: number, x: number, y: number, z: number): Event
	return make("Shockwave", { who = who, x = x, y = y, z = z })
end

function Presentation.launch(
	who: number,
	ability: string,
	x: number,
	y: number,
	z: number,
	dx: number,
	dz: number,
	range: number
): Event
	return make(
		"Launch",
		{ who = who, ability = ability, x = x, y = y, z = z, dx = dx, dz = dz, range = range }
	)
end

function Presentation.hit(
	who: number,
	by: number?,
	ability: string?,
	amount: number,
	blocked: boolean,
	guard: string?,
	lethal: boolean?
): Event
	return make("Hit", {
		who = who,
		by = by,
		ability = ability,
		amount = amount,
		blocked = blocked,
		guard = guard,
		lethal = lethal,
	})
end

function Presentation.defeat(who: number, by: number?, ability: string?): Event
	return make("Defeat", { who = who, by = by, ability = ability })
end

function Presentation.reaction(
	reaction: string,
	who: number,
	by: number,
	x: number,
	y: number,
	z: number
): Event
	return make("Reaction", { reaction = reaction, who = who, by = by, x = x, y = y, z = z })
end

function Presentation.cloudStart(
	id: number,
	by: number,
	x: number,
	y: number,
	z: number,
	seconds: number
): Event
	return make("CloudStart", { id = id, by = by, x = x, y = y, z = z, seconds = seconds })
end

function Presentation.cloudRefresh(id: number, seconds: number): Event
	return make("CloudRefresh", { id = id, seconds = seconds })
end

function Presentation.cloudEnd(id: number): Event
	return make("CloudEnd", { id = id })
end

function Presentation.awakened(who: number): Event
	return make("Awakened", { who = who })
end

function Presentation.chargeStart(who: number): Event
	return make("ChargeStart", { who = who })
end

function Presentation.chargeEnd(who: number, reason: string): Event
	return make("ChargeEnd", { who = who, reason = reason })
end

function Presentation.ultMove(
	who: number,
	move: string,
	x: number,
	y: number,
	z: number,
	tx: number?,
	ty: number?,
	tz: number?,
	seconds: number?
): Event
	return make("UltMove", {
		who = who,
		move = move,
		x = x,
		y = y,
		z = z,
		tx = tx,
		ty = ty,
		tz = tz,
		seconds = seconds,
	})
end

return Presentation
