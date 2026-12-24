--!strict
--[[
	How a training dummy takes it, pure. Every blow adds to its strain; a string of light ones or one heavy one makes it
	cross, a whole combo, a great burst or a blow of an Awakening makes its head spin. Left alone it holds for a moment and
	then calms down, through cross, in a few seconds. Strain has a ceiling, so an hour of blows is over as soon as a minute.
]]

export type Mood = "Calm" | "Annoyed" | "Dizzy"
-- What it makes of one blow, for a moment, over the mood it is in.
export type Kind = "Light" | "Heavy" | "Shockwave" | "Awakened" | "Bow"
export type Look = Mood | "Wince" | "Shock" | "Blown" | "Awe" | "Glad"
export type State = {
	strain: number,
	mood: Mood,
	hitAt: number,
	flash: Look?,
	flashUntil: number,
	blows: number,
}

local MoodModel = {}

MoodModel.MOST = 60
MoodModel.ANNOYED = 14 -- strain from which it is cross
MoodModel.DIZZY = 34
-- it goes back below a little less than it took to get there, so a face does not flicker
local BACK: { [string]: number } = { Dizzy = 20, Annoyed = 5 }
local HEAVY = 9 -- damage from which one blow counts for more
local HEAVY_EXTRA = 10
local HOLD = 1.6 -- seconds of peace before it begins to calm
local EASE = 14 -- strain a second
local FLASH: { [string]: Look } =
	{ Light = "Wince", Heavy = "Shock", Shockwave = "Blown", Awakened = "Awe", Bow = "Glad" }
local FLASH_SECONDS: { [string]: number } =
	{ Light = 0.45, Heavy = 0.8, Shockwave = 1.2, Awakened = 1.6, Bow = 2.4 }
MoodModel.RARE = 37 -- one blow in so many it rather enjoyed
MoodModel.STRAW = 7 -- what a blow counts on a dummy that has no health to lose

function MoodModel.new(): State
	return {
		strain = 0,
		mood = "Calm",
		hitAt = -math.huge,
		flash = nil,
		flashUntil = -math.huge,
		blows = 0,
	}
end

local function up(state: State)
	if state.strain >= MoodModel.DIZZY then
		state.mood = "Dizzy"
	elseif state.strain >= MoodModel.ANNOYED and state.mood == "Calm" then
		state.mood = "Annoyed"
	end
end

-- The face for one moment: `kind` of blow, or a bow. A greater one is not cut short by a lesser.
local RANK: { [string]: number } = { Wince = 1, Glad = 2, Shock = 2, Blown = 3, Awe = 4 }
function MoodModel.react(state: State, kind: Kind, now: number)
	local look: Look = FLASH[kind]
	if kind ~= "Bow" then
		state.blows += 1
		if state.blows % MoodModel.RARE == 0 and (kind == "Light" or kind == "Heavy") then
			look = "Glad"
		end
	end
	local shown = state.flash
	if shown and now < state.flashUntil and RANK[shown] > RANK[look] then
		return
	end
	state.flash, state.flashUntil = look, now + FLASH_SECONDS[kind]
end

-- What is on its face now.
function MoodModel.look(state: State, now: number): Look
	local flash = state.flash
	return if flash and now < state.flashUntil then flash else state.mood :: any
end

-- What kind of blow one of `amount` is, for a fighter's body.
function MoodModel.kindOf(amount: number, awakened: boolean, wave: boolean): Kind
	return if awakened
		then "Awakened"
		elseif wave then "Shockwave"
		elseif amount >= HEAVY then "Heavy"
		else "Light"
end

-- A blow of `amount`; `awakened` when the one who struck it is.
function MoodModel.hit(state: State, amount: number, awakened: boolean, now: number)
	if not (amount > 0) or amount == math.huge then
		return
	end
	local add = amount + (if amount >= HEAVY then HEAVY_EXTRA else 0)
	if awakened then
		add = math.max(add, MoodModel.DIZZY)
	end
	state.strain = math.min(MoodModel.MOST, state.strain + add)
	state.hitAt = now
	up(state)
end

function MoodModel.step(state: State, dt: number, now: number)
	if state.strain <= 0 or now - state.hitAt < HOLD then
		return
	end
	state.strain = math.max(0, state.strain - EASE * dt)
	if state.mood == "Dizzy" and state.strain < BACK.Dizzy then
		state.mood = "Annoyed"
	end
	if state.mood == "Annoyed" and state.strain < BACK.Annoyed then
		state.mood = "Calm"
	end
end

return table.freeze(MoodModel)
