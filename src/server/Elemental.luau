--!strict
--[[
	The elemental half of combat on the server: casting an ability, the effect it sends out, the statuses it
	leaves and the damage of Burning. One State per fighter, owned by its Combat entry and dropped with it, so
	a new life starts with nothing. The rules are pure and tested (Shared/AbilitySweep, Status, ReactionRules);
	this module only sequences them and asks the World, which Combat provides, for positions, walls and the
	damage path (block, stun, death). It reads no Roblox state itself.

	Time is events, not a per-frame loop: nextEventAt names the soonest moment anything here is due, and
	Combat arms its one timer for it. A cast launches when its cast time ends; an effect is checked once per
	slice, when the far end of the slice arrives (AbilitySweep); Burning ticks on its own moments.
	-- shortcut: positions are read when a slice is resolved (a frame or so after its moment), and a slice
	resolves after the light-combo hits due in the same pass, as the combo's own hits do (on a late frame a
	melee hit could land after a lethal tick that was due first, or a stun from it cancel a cast whose time had ended in
	the same pass); upgrade with rewound positions and one
	merged event queue if playtests show it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AbilitiesConfig = require(ReplicatedStorage.Shared.Config.Abilities)
local AbilitySweep = require(ReplicatedStorage.Shared.AbilitySweep)
local Elements = require(ReplicatedStorage.Shared.Config.Elements)
local ReactionRules = require(ReplicatedStorage.Shared.ReactionRules)
local Reactions = require(ReplicatedStorage.Shared.Config.Reactions)
local Status = require(ReplicatedStorage.Shared.Status)
local Statuses = require(ReplicatedStorage.Shared.Config.Statuses)

type Def = AbilitiesConfig.AbilityDef
-- What a landed hit carries: an ability's, or a melee stage's.
export type Source = { element: Elements.ElementId, status: string? }

export type Casting = { def: Def, launchAt: number, dx: number?, dz: number? }

export type Effect = {
	def: Def,
	owner: number,
	origin: AbilitySweep.Vec,
	direction: AbilitySweep.Vec,
	launchAt: number,
	slices: { AbilitySweep.Slice },
	index: number, -- the next slice to check
	hit: { [number]: boolean },
}

export type State = {
	statuses: Status.Set,
	casting: Casting?,
	effects: { Effect },
	tickNextAt: { [string]: number }, -- by status, the next tick of each that hurts over time (Burning, Shocked...)
}

export type Launch = { origin: AbilitySweep.Vec, direction: AbilitySweep.Vec, freeStuds: number }

-- Who caused a hit, for presentation only: the fighter's id and the ability, if it was one.
-- `breaksGuard`: a block must not take the stun off this hit (Breaker Fist).
export type Cause = { by: number, ability: string?, breaksGuard: boolean? }

-- The health a hit removed, whether the victim lives, and whether a block cut the hit.
export type Struck = { applied: number, survives: boolean, blocked: boolean }

-- What Combat provides. Ids are the fighters' UserIds.
export type World = {
	targets: () -> { AbilitySweep.Target },
	state: (id: number) -> State?,
	-- Where an ability launched by `owner` starts, which way it goes (flat, unit) and how far it can go
	-- before a wall, up to `range`. nil when the character is gone or broken.
	launch: (owner: number, dx: number?, dz: number?, range: number) -> Launch?,
	-- A hit made a reaction (the victim's id, where they are is Combat's to read). `owner` landed the hit.
	reacted: (owner: number, victim: number, reaction: Reactions.Reaction, at: number) -> (),
	-- No wall between `from` and fighter `id`: the sweep alone picks by distance from the aim line, so a corner
	-- or a slab could otherwise be hit through.
	reachable: (from: AbilitySweep.Vec, id: number) -> boolean,
	-- An ability left: from `origin` along `direction` (flat, unit), for at most `range` studs (cut by a wall).
	launched: (
		owner: number,
		ability: string,
		origin: AbilitySweep.Vec,
		direction: AbilitySweep.Vec,
		range: number
	) -> (),
	-- One hit through the damage path. A blockable hit is cut by a block; a damage-over-time tick is not and
	-- has no origin. Returns the health removed and whether the victim lives, or nil if the victim is gone.
	strike: (
		victim: number,
		from: AbilitySweep.Vec,
		damage: number,
		stunSeconds: number,
		at: number,
		blockable: boolean,
		cause: Cause?
	) -> Struck?,
	-- Push fighter `victim` away from `from` (toward it, for a pull) as `def`'s knockback says, if a wall and its
	-- own state allow it.
	push: (victim: number, from: AbilitySweep.Vec, def: Def) -> (),
	-- `owner`'s awakening cast ended at `at`: the state starts, if the meter is still full.
	awakened: (owner: number, at: number) -> (),
	-- How much longer Burning lasts for a hit of `owner` at `at`: 1 unless they are Awakened.
	burnScale: (owner: number, at: number) -> number,
}

local Elemental = {}

local NOWHERE: AbilitySweep.Vec = { x = 0, y = 0, z = 0 }

-- Tick moments are summed from the start, so the last tick can land a hair past the end of the status.
local TICK_SLACK_SECONDS = 1e-6

function Elemental.new(): State
	return { statuses = Status.new(), casting = nil, effects = {}, tickNextAt = {} }
end

-- The fighter began casting `def` at `now`. The Fighter's own state decided that it may.
function Elemental.beginCast(state: State, def: Def, now: number, dx: number?, dz: number?)
	state.casting = { def = def, launchAt = now + def.castSeconds, dx = dx, dz = dz }
end

-- A stun or a death during the cast: the ability never leaves. What is already in flight keeps going.
function Elemental.cancelCast(state: State)
	state.casting = nil
end

-- The fighter died: no cast, no ticks. Statuses stay readable so a hit that lands at the same
-- moment still reacts (a lethal hit on a Soaked fighter still makes Steam); the entry is dropped with them.
function Elemental.onDeath(state: State)
	state.casting = nil
	table.clear(state.tickNextAt)
end

-- The soonest moment something here is due, or nil.
function Elemental.nextEventAt(state: State): number?
	local soonest: number? = nil
	local function consider(at: number?)
		if at ~= nil and (soonest == nil or at < soonest) then
			soonest = at
		end
	end
	if state.casting then
		consider(state.casting.launchAt)
	end
	for _, effect in state.effects do
		local slice = effect.slices[effect.index]
		if slice then
			consider(effect.launchAt + slice.afterSeconds)
		end
	end
	for _, at in state.tickNextAt do
		consider(at)
	end
	return soonest
end

local tickStatuses: (State, number, World, number) -> ()

-- What a landed hit does to the victim's statuses, and the tick clock of the one it leaves.
local function applyHit(
	victim: State,
	def: Source,
	survives: boolean,
	at: number
): ReactionRules.Outcome
	for kind in victim.tickNextAt do
		if not Status.isActive(victim.statuses, kind, at) then
			victim.tickNextAt[kind] = nil -- the last tick of an ended burn must not time the next one
		end
	end
	local outcome =
		ReactionRules.applyHit(victim.statuses, Statuses, def.element, def.status, survives, at)
	if outcome.consumed then
		victim.tickNextAt[outcome.consumed] = nil
	end
	local applied = outcome.applied
	if applied and victim.tickNextAt[applied] == nil then
		local tickSeconds = Statuses[applied].tickSeconds
		if tickSeconds then
			victim.tickNextAt[applied] = at + tickSeconds
		end
	end
	return outcome
end

-- Ticks due before a hit belong to the old burn: settle them first, so a stale tick time never
-- carries over into a burn the hit starts. Call before the hit's damage.
function Elemental.settle(victim: State, id: number, world: World, at: number)
	tickStatuses(victim, id, world, at)
end

-- What a hit does after its damage: the victim's statuses, and the reaction if there is one. A hit that
-- removed nothing from someone already dead makes no reaction.
function Elemental.landed(
	victim: State,
	id: number,
	owner: number,
	source: Source,
	struck: Struck,
	world: World,
	at: number
)
	if struck.survives or struck.applied > 0 then
		local outcome = applyHit(victim, source, struck.survives, at)
		-- an Awakened hit leaves its mark for longer: any that hurts over time, whatever the element
		local mark = outcome.applied
		if mark and Statuses[mark].tickDamage then
			local longer = world.burnScale(owner, at)
			if longer ~= 1 then
				Status.apply(victim.statuses, mark, at, Statuses[mark].seconds * longer)
			end
		end
		if outcome.reaction then
			world.reacted(owner, id, outcome.reaction, at)
		end
	end
end

local function launch(state: State, owner: number, world: World, now: number)
	local casting = state.casting
	if not casting or casting.launchAt > now then
		return
	end
	state.casting = nil
	local def = casting.def
	if def.awakens then
		world.awakened(owner, casting.launchAt)
		return
	end
	local start = world.launch(owner, casting.dx, casting.dz, def.rangeStuds)
	if not start then
		return
	end
	local reach = math.min(def.rangeStuds, start.freeStuds)
	-- Shared/Abilities.check: a Projectile or a Wave has a speed and slices, a Strike has neither.
	local slices = if def.shape == "Strike"
		then AbilitySweep.strike(reach)
		else AbilitySweep.plan(reach, def.speedStudsPerSecond :: number, def.slices :: number)
	if #slices == 0 then
		return -- a wall right in front: nothing to send
	end
	world.launched(
		owner,
		def.id,
		start.origin,
		start.direction,
		math.min(def.rangeStuds, start.freeStuds)
	)
	table.insert(state.effects, {
		def = def,
		owner = owner,
		origin = start.origin,
		direction = start.direction,
		launchAt = casting.launchAt, -- the moment it left, even if this ran late
		slices = slices,
		index = 1,
		hit = {},
	})
end

-- Check every slice of `effect` that is due. Returns true when the effect is finished.
local function advanceEffect(effect: Effect, world: World, now: number): boolean
	local def = effect.def
	local body: AbilitySweep.Body = {
		widthStuds = def.widthStuds,
		bodyRadiusStuds = AbilitiesConfig.bodyRadiusStuds,
		heightStuds = AbilitiesConfig.heightStuds,
	}
	while true do
		local slice = effect.slices[effect.index]
		if slice == nil then
			return true
		end
		local at = effect.launchAt + slice.afterSeconds
		if at > now then
			return false
		end
		effect.index += 1
		-- Only fighters with no wall in the way are candidates, so a hidden near one never hides a far visible one.
		local candidates: { AbilitySweep.Target } = {}
		for _, target in world.targets() do
			if target.id ~= effect.owner and world.reachable(effect.origin, target.id) then
				table.insert(candidates, target)
			end
		end
		local reached = AbilitySweep.pick(
			def.shape,
			effect.origin,
			effect.direction,
			slice,
			body,
			candidates,
			effect.hit,
			effect.owner
		)
		for _, id in reached do
			effect.hit[id] = true
			local victim = world.state(id)
			if victim then
				Elemental.settle(victim, id, world, at)
			end
			local struck = if victim
				then world.strike(
					id,
					effect.origin,
					def.damage,
					def.stunSeconds,
					at,
					true,
					{ by = effect.owner, ability = def.id, breaksGuard = def.ignoresBlockStun }
				)
				else nil
			if victim and struck then
				Elemental.landed(victim, id, effect.owner, def, struck, world, at)
				-- A block stops the push, and a dead fighter is not pushed.
				if def.knockbackStuds ~= nil and struck.survives and not struck.blocked then
					world.push(id, effect.origin, def)
				end
			end
		end
		if def.shape == "Projectile" and #reached > 0 then
			return true -- it stops at the first fighter it reaches
		end
	end
end

-- Take what `state` has in flight within `radius` of `centre` out of the air, and give it back turned round: the same thing,
-- from where it was met, along the way it came, for `owner`. A strike is an arm and not a thing in flight: it stays.
function Elemental.turnBack(
	state: State,
	centre: AbilitySweep.Vec,
	radius: number,
	owner: number,
	now: number
): { Effect }
	local kept: { Effect }, turned: { Effect } = {}, {}
	for _, effect in state.effects do
		local def = effect.def
		local speed = def.speedStudsPerSecond
		local far = if speed then (now - effect.launchAt) * speed else 0
		local x = effect.origin.x + effect.direction.x * far
		local z = effect.origin.z + effect.direction.z * far
		local dx, dz = x - centre.x, z - centre.z
		if
			speed
			and def.shape ~= "Strike"
			and math.sqrt(dx * dx + dz * dz) <= radius + def.widthStuds / 2
			and math.abs(effect.origin.y - centre.y) <= AbilitiesConfig.heightStuds
		then
			table.insert(turned, {
				def = def,
				owner = owner,
				origin = { x = x, y = effect.origin.y, z = z },
				direction = { x = -effect.direction.x, y = 0, z = -effect.direction.z },
				launchAt = now,
				slices = AbilitySweep.plan(def.rangeStuds, speed, def.slices :: number),
				index = 1,
				hit = {},
			})
		else
			table.insert(kept, effect)
		end
	end
	state.effects = kept
	return turned
end

-- The tick that is due first by `now`, of any status; equal moments go by name so every run is the same.
local function soonestTick(state: State, now: number): (string?, number)
	local kind: string?, at = nil, math.huge
	for name, due in state.tickNextAt do
		if due <= now and (due < at or (due == at and kind ~= nil and name < kind)) then
			kind, at = name, due
		end
	end
	return kind, at
end

function tickStatuses(state: State, id: number, world: World, now: number)
	while true do
		local kind, at = soonestTick(state, now)
		if kind == nil then
			return
		end
		local def = Statuses[kind]
		local tickSeconds, tickDamage = def.tickSeconds, def.tickDamage
		assert(tickSeconds and tickDamage, kind .. " is damage over time")
		local endsAt = Status.endsAt(state.statuses, kind)
		if endsAt == nil or at > endsAt + TICK_SLACK_SECONDS then
			state.tickNextAt[kind] = nil -- it ended, or was used up by a reaction
			continue
		end
		local result = world.strike(id, NOWHERE, tickDamage, 0, at, false, nil)
		if result == nil or not result.survives then
			table.clear(state.tickNextAt) -- the victim is gone, or this tick was the last it felt
			return
		end
		state.tickNextAt[kind] = at + tickSeconds
	end
end

-- Bring one fighter's elemental state up to `now`: launch a cast that is due, check the slices that are due,
-- tick Burning. Combat calls it for every fighter, lowest id first, so equal moments resolve the same way.
function Elemental.advance(state: State, id: number, world: World, now: number)
	launch(state, id, world, now)
	local kept: { Effect } = {}
	for _, effect in state.effects do
		if not advanceEffect(effect, world, now) then
			table.insert(kept, effect)
		end
	end
	state.effects = kept
	tickStatuses(state, id, world, now)
end

return Elemental
