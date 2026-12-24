--!strict
--[[
	The ten lessons, as data: what the game really asks of a fighter, in the order it comes up, each made of drills that are
	done and not read. Shared/LessonRules counts them and client Tutorial/Tutorial shows them. They are for whoever wants
	them: nothing is locked behind one and nothing is given for one.

	`signal` is what the player does that counts (Tutorial/Tutorial says where each is heard), `count` how often. In `text`,
	{Dash} is the key or the button of that action. `at` names a place the marker points to.
]]

export type Drill = { signal: string, text: string, count: number }
export type Lesson = {
	id: string,
	title: string,
	line: string, -- why it matters, in a sentence
	drills: { Drill },
	at: "Dojo"?,
}

local function drill(signal: string, text: string, count: number?): Drill
	return table.freeze({ signal = signal, text = text, count = count or 1 })
end

local Lessons: { Lesson } = {
	{
		id = "Class",
		title = "Who you are",
		line = "Four fighters, each with moves, a level and looks of their own.",
		drills = {
			drill("FightersOpen", "Look at the four: {Slots}"),
			drill("FightersClosed", "Choose one, or stay who you are"),
		},
	},
	{
		id = "Move",
		title = "On your feet",
		line = "A dash costs stamina. A second jump, in the air, goes where you steer it.",
		drills = {
			drill("Walk", "Walk about", 40),
			drill("AirJump", "Jump, and jump again in the air"),
			drill("Dash", "Dash: {Dash}", 2),
		},
	},
	{
		id = "Slide",
		title = "The slide",
		line = "Low and fast, and any strike or guard may follow out of it.",
		drills = { drill("Slide", "Slide while you run: {Slide}", 2) },
	},
	{
		id = "Strike",
		title = "Four strikes",
		line = "The fourth of a string hits hardest and stuns.",
		drills = {
			drill("Hit", "Strike the dummy: {LightAttack}", 3),
			drill("Fourth", "Land the fourth strike of a string"),
		},
		at = "Dojo",
	},
	{
		id = "Guard",
		title = "Guard and parry",
		line = "A guard raised just before the blow is a parry: it stops all of it.",
		drills = {
			drill("Recorded", "Press RECORD, then strike: the dummy learns it"),
			drill("Guarded", "Hold {Block} against its blows", 2),
			drill("Parry", "Raise the guard just before a blow"),
		},
		at = "Dojo",
	},
	{
		id = "Timing",
		title = "Early is on time",
		line = "A press in the last moment of a stun is kept, and goes out by itself.",
		drills = {
			drill("Stunned", "Record four strikes, and let the dummy's fourth hit you"),
			drill("Buffered", "Strike just before the stun is over: {LightAttack}"),
		},
		at = "Dojo",
	},
	{
		id = "Ability",
		title = "Your element",
		line = "Abilities cost energy. Hold {Charge} to gather it.",
		drills = {
			drill("Cast1", "First ability: {Ability1}"),
			drill("Cast2", "Second ability: {Ability2}"),
			drill("Cast3", "Third ability: {Ability3}"),
			drill("Shockwave", "Jump twice, and strike as you land: {LightAttack}"),
		},
		at = "Dojo",
	},
	{
		id = "Awaken",
		title = "The Awakening",
		line = "Fighting fills the meter, and so does gathering energy.",
		drills = {
			drill("Meter", "Hold {Charge} until the meter is full"),
			drill("Awakened", "Awaken: {Awaken}"),
		},
	},
	{
		id = "Travel",
		title = "Shrines",
		line = "One you have found is a way back to it, but not in a fight or while Awakened.",
		drills = {
			drill("TravelOpen", "Open the shrines: {Travel}"),
			drill("Journey", "Press RETURN TO HUB"),
		},
	},
	{
		id = "Yours",
		title = "What is yours",
		line = "Levels open things to wear and do. They never make anybody stronger.",
		drills = {
			drill("WardrobeOpen", "Open the wardrobe: {Wardrobe}"),
			drill("ProfileOpen", "Open your profile, with your last duels: {Profile}"),
		},
	},
}
for _, lesson in Lessons do
	table.freeze(lesson.drills)
	table.freeze(lesson)
end

return table.freeze(Lessons)
