--!strict
--[[
	Which sound, mesh effect and trail of a fighting style a CombatHappened event calls for, pure: from an event to
	an event key (the names in the header of Config/Style), and from a key to the profile's definition. Presentation
	only: the server already decided everything these show. The client's Feedback/Sounds and Feedback/Effects
	turn the answers into instances.

	Rules (Provisional):
	  - An Awakened fighter plays the key plus "Awakened" when the profile defines it, else the plain key.
	  - A hit with no attacker (Burning, a cloud) or no damage has no key; a blocked one is HitBlocked; the rest is
	    HitHeavy or HitLight by the same rule as the animations (AnimationCues), never a second copy of it.
	  - A charge's loop is not an event key: ChargeStart starts it and ChargeEnd stops it.
	  - Two keys are played by client code, not by an event: AwakenExpire (Feedback/Imbue, when Awakening runs out)
	    and ChargeLoop (the loop).
]]

local AnimationCues = require("./AnimationCues")
local Presentation = require("./Presentation")
local Style = require("./Config/Style")

export type Profile = Style.StyleProfile

local function hitKey(event: Presentation.Event): string?
	if event.blocked then
		return "HitBlocked"
	end
	local amount = event.amount :: number
	if event.by == nil or not (amount > 0) then
		return nil
	end
	local cue = AnimationCues.forEvent(event, false)
	return if cue then cue.play else nil
end

local StyleCues = {}

-- The event key for a CombatHappened event, or nil for nothing to play (including a malformed or an unknown
-- event). `_awakened` is accepted so callers pass the fighter's state the same way to every cue module; the
-- Awakened form is chosen by the lookups below, because it depends on what the profile defines.
function StyleCues.key(event: unknown, _awakened: boolean): string?
	if not Presentation.check(event) then
		return nil
	end
	local checked = event :: Presentation.Event
	local kind = checked.kind
	if kind == "Swing" then
		return "Swing" .. (checked.stage :: number)
	elseif kind == "Cast" then
		return "Cast" .. (checked.ability :: string)
	elseif kind == "Launch" then
		return "Launch" .. (checked.ability :: string)
	elseif kind == "Dash" then
		return "Dash"
	elseif kind == "Hit" then
		return hitKey(checked)
	elseif kind == "Interrupted" then
		return "Fizzle"
	elseif kind == "Awakened" then
		return "Awaken"
	elseif kind == "ChargeStart" then
		return "ChargeStart"
	elseif kind == "ChargeEnd" and checked.reason == "Full" then
		return "ChargeFull"
	end
	return nil
end

-- The key and entry of `entries` for the event: the Awakened form first while Awakened, else the plain key.
local function pick<T>(entries: { [string]: T }, event: unknown, awakened: boolean): (string?, T?)
	local key = StyleCues.key(event, awakened)
	if key == nil then
		return nil, nil
	end
	local form = key .. "Awakened"
	if awakened and entries[form] ~= nil then
		return form, entries[form]
	end
	local entry = entries[key]
	return (if entry ~= nil then key else nil), entry
end

function StyleCues.sound(
	profile: Profile,
	event: unknown,
	awakened: boolean
): (string?, Style.SoundDef?)
	return pick(profile.sounds, event, awakened)
end

function StyleCues.effect(
	profile: Profile,
	event: unknown,
	awakened: boolean
): (string?, Style.EffectDef?)
	return pick(profile.effects, event, awakened)
end

function StyleCues.trail(
	profile: Profile,
	event: unknown,
	awakened: boolean
): (string?, Style.TrailDef?)
	return pick(profile.trails, event, awakened)
end

-- Whether the event starts or ends the charge loop (ChargeLoop), or nil.
function StyleCues.loop(event: unknown): ("start" | "stop")?
	if not Presentation.check(event) then
		return nil
	end
	local kind = (event :: Presentation.Event).kind
	if kind == "ChargeStart" then
		return "start"
	elseif kind == "ChargeEnd" then
		return "stop"
	end
	return nil
end

return table.freeze(StyleCues)
