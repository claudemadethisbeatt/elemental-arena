--!strict
--[[
	The HUD's hit counter, pure: how many hits in a row the local fighter has landed, counted only from what the server
	confirmed (a Hit event by them, not blocked), and what the counter shows at a moment. Presentation only: the count
	and its tiers change nothing in combat, and nothing here is sent anywhere.

	A combo ends when no counted hit comes for GAP seconds, when the local fighter takes an unblocked hit, or when the
	widget calls `finish` (a death, a new life). An ended combo keeps its last count on screen while it fades.
]]

local Presentation = require("./Presentation")

export type State = {
	-- Hits in the current (or last) combo.
	count: number,
	-- When the last counted hit landed.
	lastAt: number,
	-- When the combo was broken before its gap ran out (nil while it runs, or once it ran out on its own).
	brokenAt: number?,
}

export type View = {
	-- Shown from MIN_SHOWN hits, through the fade after the combo ends.
	visible: boolean,
	-- Two digits ("03"), capped at 99.
	text: string,
	-- 0 hidden, 1 plain, 2 COMBO, 3 a stronger COMBO. Visual only.
	tier: number,
	-- 0 at a new hit to 1 a POP later (the pop has settled).
	pop: number,
	-- What is left of the gap for the next hit: 1 just hit, 0 when the combo ends.
	window: number,
	-- 0 while the combo runs, rising to 1 over FADE once it ends (1 is gone).
	fade: number,
}

local HitCount = {}

-- Seconds without a counted hit that end a combo (presentation only; the server's light combo has its own window).
HitCount.GAP = 2.5
-- Seconds of the pop after each counted hit, and of the fade once a combo ends.
HitCount.POP = 0.28
HitCount.FADE = 0.4
-- One hit is not a combo: the counter shows from the second.
HitCount.MIN_SHOWN = 2
-- The hit counts where the COMBO tag appears and where it grows stronger.
HitCount.TIER2_AT = 5
HitCount.TIER3_AT = 10
-- The most the text shows; the count itself keeps going.
HitCount.TEXT_CAP = 99

local HIDDEN: View = table.freeze({
	visible = false,
	text = "",
	tier = 0,
	pop = 1,
	window = 0,
	fade = 1,
})

local function finite(value: unknown): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

function HitCount.new(): State
	return { count = 0, lastAt = -math.huge, brokenAt = nil }
end

-- When the current combo ends (or ended): broken early, or GAP after its last hit.
local function endsAt(state: State): number
	return state.brokenAt or state.lastAt + HitCount.GAP
end

-- End the combo now (the local fighter died, or a new life began). A combo that already ended stays as it is.
function HitCount.finish(state: State, now: number)
	if not finite(now) then
		return
	end
	if state.count > 0 and now < endsAt(state) then
		state.brokenAt = now
	end
end

-- Count `event` if it is a confirmed hit by `localId`; break the combo if it is an unblocked hit on them. Anything
-- else, a malformed event included, changes nothing. Returns whether a hit was counted.
function HitCount.register(
	state: State,
	event: Presentation.Event,
	localId: number,
	now: number
): boolean
	if
		type(event) ~= "table"
		or event.kind ~= "Hit"
		or not finite(event.who)
		-- A fighter id is a whole number (negative for Studio dummies).
		or math.floor(event.who :: number) ~= event.who
		or not finite(event.amount)
		or (event.amount :: number) < 0
		or type(event.blocked) ~= "boolean"
		or not finite(now)
	then
		return false
	end
	if event.blocked then
		return false
	end
	if event.who == localId then
		HitCount.finish(state, now)
		return false
	end
	if event.by ~= localId or (event.amount :: number) <= 0 then
		return false
	end
	if now >= endsAt(state) then
		state.count = 0
		state.brokenAt = nil
	end
	state.count += 1
	state.lastAt = now
	return true
end

local function tierOf(count: number): number
	if count >= HitCount.TIER3_AT then
		return 3
	elseif count >= HitCount.TIER2_AT then
		return 2
	end
	return 1
end

-- The pop's extras at `pop` (View.pop): `flash` is the number's white flash (1 at the hit, gone half way through),
-- `tilt` its lean (1 at the hit, one small swing back, 0 at rest). Anything outside a running pop is rest.
function HitCount.reaction(pop: number): (number, number)
	if not (pop >= 0 and pop < 1) then
		return 0, 0
	end
	return math.max(0, 1 - 2 * pop), math.cos(pop * 1.5 * math.pi) * (1 - pop)
end

function HitCount.text(count: number): string
	return string.format("%02d", math.clamp(math.floor(count), 0, HitCount.TEXT_CAP))
end

-- What the counter shows at `now`.
function HitCount.view(state: State, now: number): View
	if state.count < HitCount.MIN_SHOWN or not finite(now) then
		return HIDDEN
	end
	local ends = endsAt(state)
	local fade = if now < ends then 0 else (now - ends) / HitCount.FADE
	if fade >= 1 then
		return HIDDEN
	end
	return {
		visible = true,
		text = HitCount.text(state.count),
		tier = tierOf(state.count),
		pop = math.clamp((now - state.lastAt) / HitCount.POP, 0, 1),
		window = if fade > 0 then 0 else math.clamp((ends - now) / HitCount.GAP, 0, 1),
		fade = fade,
	}
end

return table.freeze(HitCount)
