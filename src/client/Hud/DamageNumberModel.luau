--!strict
--[[
	The floating damage numbers (Hud/DamageNumbers), pure, so Lune checks them: which Hit events get a number (only
	those the local fighter dealt or took), what it says and in which tone, which pool slot it takes, how many may
	start in a second, and where a number is in its short rise and fade. Presentation only: the amount is the one the
	server published, and nothing here changes an outcome.
]]

-- The fields of a Shared/Presentation Hit event this reads (a client module cannot require Shared by a relative
-- path, and Lune cannot load it by instance path, so the shape is restated; a Presentation.Event fits it).
export type HitEvent = {
	kind: string,
	who: number?,
	by: number?,
	amount: number?,
	blocked: boolean?,
}

-- "big" is dealt damage from BIG_HIT up, drawn larger in the style's highlight.
export type Tone = "dealt" | "big" | "taken" | "block"

export type Label = {
	-- The fighter the number floats over (the one hit).
	who: number,
	text: string,
	tone: Tone,
}

export type State = {
	-- When each of the numbers started in the last second (a sliding window for the rate bound).
	recent: { number },
	-- The pool slot the next number takes: round robin, so the oldest is always the one reused.
	nextSlot: number,
}

export type Motion = {
	alive: boolean,
	-- 0 at the start to 1 at the top of its rise (eased out).
	rise: number,
	-- 0 solid to 1 gone.
	fade: number,
	-- 0 to 1: how far through its brief start pop it is.
	pop: number,
}

local DamageNumberModel = {}

-- A fixed pool of BillboardGuis: never more on screen, never created after start.
DamageNumberModel.POOL = 8
-- Seconds one number rises and fades.
DamageNumberModel.LIFE = 0.7
-- The most numbers that may start in any one second, so a crowded fight never floods the screen.
DamageNumberModel.PER_SECOND = 6
-- Dealt damage from this much (after rounding) reads as a big hit. Presentation only: no combat rule uses it.
DamageNumberModel.BIG_HIT = 25
-- What a blocked hit says, in small tracked capitals (a TextLabel has no letter spacing, so the text carries it).
DamageNumberModel.BLOCK_TEXT = "B L O C K"
-- The start pop's share of the life, and the share left when the fade begins.
local POP_SHARE = 0.25
local FADE_FROM = 0.55

local function finite(value: unknown): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

function DamageNumberModel.new(): State
	return { recent = {}, nextSlot = 1 }
end

-- The number `event` gets, or nil: a Hit on or by `localId`, with a whole positive amount unless it was blocked (a
-- blocked hit says BLOCK, whoever blocked it). A hit on the local fighter is "taken", even one of their own; a hit they
-- dealt is "big" from BIG_HIT.
function DamageNumberModel.label(event: HitEvent, localId: number): Label?
	if
		type(event) ~= "table"
		or event.kind ~= "Hit"
		or not finite(event.who)
		or type(event.blocked) ~= "boolean"
	then
		return nil
	end
	local who = event.who :: number
	local taken = who == localId
	if not (taken or event.by == localId) then
		return nil
	end
	if event.blocked then
		return { who = who, text = DamageNumberModel.BLOCK_TEXT, tone = "block" }
	end
	local amount = event.amount
	if not finite(amount) then
		return nil
	end
	local whole = math.floor((amount :: number) + 0.5)
	if whole <= 0 then
		return nil
	end
	local tone: Tone = if taken
		then "taken"
		elseif whole >= DamageNumberModel.BIG_HIT then "big"
		else "dealt"
	return { who = who, text = tostring(whole), tone = tone }
end

-- The pool slot a number starting at `now` takes, or nil when PER_SECOND have started in the last second.
function DamageNumberModel.admit(state: State, now: number): number?
	if not finite(now) then
		return nil
	end
	local kept = 0
	for _, at in state.recent do
		if now - at < 1 then
			kept += 1
			state.recent[kept] = at
		end
	end
	for index = #state.recent, kept + 1, -1 do
		state.recent[index] = nil
	end
	if kept >= DamageNumberModel.PER_SECOND then
		return nil
	end
	table.insert(state.recent, now)
	local slot = state.nextSlot
	state.nextSlot = slot % DamageNumberModel.POOL + 1
	return slot
end

-- Where a number is `age` seconds after it started.
function DamageNumberModel.motion(age: number): Motion
	if not finite(age) or age < 0 or age >= DamageNumberModel.LIFE then
		return { alive = false, rise = 1, fade = 1, pop = 1 }
	end
	local u = age / DamageNumberModel.LIFE
	return {
		alive = true,
		rise = 1 - (1 - u) * (1 - u),
		fade = if u <= FADE_FROM then 0 else (u - FADE_FROM) / (1 - FADE_FROM),
		pop = math.min(1, u / POP_SHARE),
	}
end

return table.freeze(DamageNumberModel)
