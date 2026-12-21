--!strict
--[[
	Which combat animation a fighter plays, pure: from a Presentation event or a CombatState change to a cue
	(the key to play, how long the move lasts, the keys to fade out). Presentation only: the server already
	decided everything the cue shows. The client's Animation/AnimationController turns cues into tracks.

	Rules (Provisional, docs/ANIMATION_INTEGRATION.md):
	  - A fighter plays one move at a time (light stages, the dash, casts): starting one fades the others.
	  - An Awakened caster plays the Awakened form; it falls back to the base move while it has no id.
	  - A hit reaction plays on top of a move; a blocked hit, and a tick with no attacker (Burning, a cloud),
	    plays none. A heavy hit is a big one or one from an ability with knockback.
	  - Blocking holds Block; Stunned fades every move and Block (not a hit reaction); Dead fades everything
	    and plays Defeat; leaving Dead (a respawn in place) fades everything.
	  - Locomotion (Shared/Locomotion) is no move: it follows the body, plays under every move (lower
	    priority) and only a defeat fades it. A dash plays the clip of the way the body went.
]]

local Abilities = require("./Config/Abilities")
local Animations = require("./Config/Animations")
local Awakening = require("./Config/Awakening")
local CombatState = require("./CombatState")
local DashConfig = require("./Config/Dash")
local LightCombo = require("./Config/LightCombo")
local Locomotion = require("./Locomotion")
local Presentation = require("./Presentation")

export type Cue = {
	play: string?,
	-- How long the move lasts, for a key whose entry has fitTo (the controller stretches the clip to it).
	fitSeconds: number?,
	-- Keys to fade out first. The controller skips the track it is about to play.
	stop: { string }?,
	-- Playback speed for a key that follows the body (Locomotion.rate): applied to a clip already playing.
	rate: number?,
}

-- Which way a dash went, relative to the way the body faces (forward and right components).
export type Facing = { forward: number, right: number }

local REACTIONS = table.freeze({ HitLight = true, HitHeavy = true, Defeat = true })

local function keys(keep: (string) -> boolean): { string }
	local list = {}
	for key in Animations.moves do
		if keep(key) then
			table.insert(list, key)
		end
	end
	table.sort(list) -- stable order, for tests
	return table.freeze(list)
end

local function isMove(key: string): boolean
	return key ~= "Block"
		and key ~= "Charge"
		and not REACTIONS[key]
		and not Locomotion.isLocomotion(key)
end

local ALL = keys(function()
	return true
end)
local NOT_REACTIONS = keys(function(key)
	return not REACTIONS[key] and not Locomotion.isLocomotion(key)
end)
local MOVES = keys(isMove)

local OTHER_MOVES: { [string]: { string } } = {}
for _, key in MOVES do
	OTHER_MOVES[key] = keys(function(other)
		return isMove(other) and other ~= key
	end)
end

local function playMove(key: string, fitSeconds: number): Cue?
	if OTHER_MOVES[key] == nil then
		return nil
	end
	return table.freeze({ play = key, fitSeconds = fitSeconds, stop = OTHER_MOVES[key] })
end

-- The key and the definition `who` is casting `ability` with, or nil for an ability with no animation.
local function castOf(ability: string, awakened: boolean): (string?, Abilities.AbilityDef?)
	if ability == Awakening.cast.id then
		return "Awaken", Awakening.cast
	end
	local def = Abilities.defs[ability]
	if def == nil then
		return nil, nil
	end
	local form = Animations.awakened[ability]
	if awakened and form then
		return form, Abilities.awakened[ability] or def
	end
	return ability, def
end

local function onHit(event: Presentation.Event): Cue?
	local amount = event.amount :: number
	if event.blocked or event.by == nil or not (amount > 0) then
		return nil
	end
	local def = if event.ability then Abilities.defs[event.ability] else nil
	local heavy = amount >= Animations.heavyHitAmount or (def ~= nil and def.knockbackStuds ~= nil)
	return table.freeze({ play = if heavy then "HitHeavy" else "HitLight" })
end

local AnimationCues = {}

-- The cue for a CombatHappened event on fighter `event.who`, who is Awakened or not. nil for nothing to do,
-- including a malformed event and an unknown ability.
-- `facing` is a Dash's direction against the body's, for the clip of the way it went (without it: plain Dash).
function AnimationCues.forEvent(event: unknown, awakened: boolean, facing: Facing?): Cue?
	if not Presentation.check(event) then
		return nil
	end
	local checked = event :: Presentation.Event
	local kind = checked.kind
	if kind == "Cast" then
		local key, def = castOf(checked.ability :: string, awakened)
		if key == nil or def == nil then
			return nil
		end
		return playMove(key, def.castSeconds + def.recoverySeconds)
	elseif kind == "Interrupted" then
		local ability = checked.ability :: string
		-- Both forms: Awakening may have ended between the cast and the stun.
		local stop = {}
		for _, awake in { false, true } do
			local key = castOf(ability, awake)
			if key and Animations.moves[key] and not table.find(stop, key) then
				table.insert(stop, key)
			end
		end
		return if #stop > 0 then table.freeze({ stop = table.freeze(stop) }) else nil
	elseif kind == "Swing" then
		local index = checked.stage :: number
		local stage = LightCombo.stages[index]
		if stage == nil then
			return nil
		end
		return playMove(
			"Light" .. index,
			stage.startupSeconds + stage.activeSeconds + stage.recoverySeconds
		)
	elseif kind == "Dash" then
		local key = if facing then Locomotion.dashKey(facing.forward, facing.right) else "Dash"
		return playMove(key, DashConfig.durationSeconds + DashConfig.recoverySeconds)
	elseif kind == "Hit" then
		return onHit(checked)
	end
	return nil
end

-- The cue for a fighter's CombatState attribute going from `from` (nil when first seen) to `to`.
function AnimationCues.forState(from: unknown, to: unknown): Cue?
	if not CombatState.isState(to) or from == to then
		return nil
	end
	if to == "Dead" then
		return table.freeze({ play = "Defeat", stop = ALL })
	elseif from == "Dead" then
		return table.freeze({ stop = ALL })
	elseif to == "Stunned" then
		return table.freeze({ stop = NOT_REACTIONS })
	elseif to == "Blocking" then
		return table.freeze({ play = "Block", stop = MOVES })
	elseif from == "Blocking" then
		return table.freeze({ stop = table.freeze({ "Block" }) })
	elseif to == "Charging" then
		return table.freeze({ play = "Charge", stop = MOVES })
	elseif from == "Charging" then
		return table.freeze({ stop = table.freeze({ "Charge" }) })
	end
	return nil
end

local STANCE_OTHERS: { [string]: { string } } = {}
for _, key in Locomotion.stances do
	STANCE_OTHERS[key] = keys(function(other)
		return other ~= key and table.find(Locomotion.stances, other) ~= nil
	end)
end

-- The cue for a body-following stance (a key of Locomotion.stances) at `rate`: it fades the other stances.
function AnimationCues.forStance(key: string, rate: number): Cue?
	local others = STANCE_OTHERS[key]
	if others == nil then
		return nil
	end
	return table.freeze({ play = key, stop = others, rate = rate })
end

-- Landing: the one-shot Land, and the fall it ends.
function AnimationCues.forLand(): Cue
	return table.freeze({ play = "Land", stop = table.freeze({ "Fall" }) })
end

-- The key whose track plays for `key`: itself with an id, else its fallback with an id, else nil (silent).
function AnimationCues.playable(key: string, moves: { [string]: Animations.Animation }): string?
	local entry = moves[key]
	if entry == nil then
		return nil
	elseif entry.id then
		return key
	end
	local fallback = entry.fallback
	local base = if fallback then moves[fallback] else nil
	return if base and base.id then fallback else nil
end

-- The playback speed of a clip `length` seconds long (0 while it has not loaded).
function AnimationCues.speed(
	entry: Animations.Animation,
	length: number,
	fitSeconds: number?
): number
	if entry.fitTo and fitSeconds and fitSeconds > 0 and length > 0 then
		return length / fitSeconds
	end
	return entry.speed or 1
end

return table.freeze(AnimationCues)
