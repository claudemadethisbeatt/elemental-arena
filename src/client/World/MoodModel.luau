--!strict
--[[
	How a training dummy takes it, pure. Every blow adds to its strain; a string of light ones or one heavy one makes it
	cross, a whole combo, a great burst or a blow of an Awakening makes its head spin. Left alone it holds for a moment and
	then calms down, through cross, in a few seconds. Strain has a ceiling, so an hour of blows is over as soon as a minute.
]]

export type Mood = "Calm" | "Annoyed" | "Dizzy"
export type State = { strain: number, mood: Mood, hitAt: number }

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
MoodModel.STRAW = 7 -- what a blow counts on a dummy that has no health to lose

function MoodModel.new(): State
	return { strain = 0, mood = "Calm", hitAt = -math.huge }
end

local function up(state: State)
	if state.strain >= MoodModel.DIZZY then
		state.mood = "Dizzy"
	elseif state.strain >= MoodModel.ANNOYED and state.mood == "Calm" then
		state.mood = "Annoyed"
	end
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
