--!strict
--[[
	How a fighter shows who they are beyond their armour, as data: hair, gestures, the way they stand, enter, win and slide,
	and the card their name is written on. Each list is a kind of Shared/Cosmetics, which says who may wear what; levels open
	them from 1 to 1,000 (Shared/PlayerLevel) and none of them carries a combat number.

	`clip` names a clip of Animation/ExpressionClips. `classId`: only that class can earn and wear it. The first of each list
	is what everybody has. Ids are saved in profiles: never rename or reuse one.
]]

export type Item = {
	id: string,
	name: string,
	level: number,
	hint: string?,
	hex: string?,
	clip: string?,
	classId: string?,
	ink: string?, -- of a card: what the drawing on it is drawn in
}

local Expression = {}

local function items(list: { Item }): { Item }
	for _, item in list do
		table.freeze(item)
	end
	return table.freeze(list) :: any
end

-- Config/Hairs has their pieces.
Expression.HAIRS = items({
	{ id = "Own", name = "Your class's own", level = 1 },
	{ id = "Cropped", name = "Cropped", level = 8 },
	{ id = "Swept", name = "Windswept", level = 28 },
	{ id = "Tied", name = "Tied high", level = 55 },
	{ id = "Cloud", name = "Cloud curls", level = 85 },
	{ id = "Twin", name = "Twin tails", level = 145 },
	{ id = "Braid", name = "Long braid", level = 240 },
	{ id = "Mane", name = "Wild mane", level = 375 },
	{ id = "River", name = "River of hair", level = 525 },
	{ id = "Crest", name = "Battle crest", level = 700 },
	{ id = "Wreath", name = "Braided wreath", level = 900 },
})

-- Signature emotes. The first six are in the six places of the row from the start.
Expression.EMOTES = items({
	{ id = "bow", name = "Bow", level = 1, clip = "EmoteBow" },
	{ id = "flex", name = "Flex", level = 1, clip = "EmoteFlex" },
	{ id = "ignite", name = "Ignite", level = 1, clip = "EmoteIgnite" },
	{ id = "roar", name = "Roar", level = 1, clip = "EmoteRoar" },
	{ id = "cheer", name = "Cheer", level = 1, clip = "EmoteCheer" },
	{ id = "flare", name = "Flare", level = 1, clip = "EmoteFlare" },
	{ id = "wave", name = "Wave", level = 5, clip = "EmoteWave" },
	{ id = "salute", name = "Salute", level = 12, clip = "EmoteSalute" },
	{ id = "beckon", name = "Come On", level = 20, clip = "EmoteBeckon" },
	{ id = "clap", name = "Slow Clap", level = 30, clip = "EmoteClap" },
	{ id = "shrug", name = "Shrug", level = 45, clip = "EmoteShrug" },
	{ id = "laugh", name = "Laugh", level = 60, clip = "EmoteLaugh" },
	{ id = "stretch", name = "Stretch", level = 80, clip = "EmoteStretch" },
	{ id = "sit", name = "Sit Down", level = 100, clip = "EmoteSit" },
	{ id = "shadowbox", name = "Shadowbox", level = 130, clip = "EmoteShadowbox" },
	{
		id = "stoke",
		name = "Stoke",
		level = 150,
		clip = "EmoteStoke",
		classId = "InfernoBrawler",
	},
	{
		id = "conduct",
		name = "Conduct",
		level = 150,
		clip = "EmoteConduct",
		classId = "VoltHerald",
	},
	{
		id = "firstsnow",
		name = "First Snow",
		level = 150,
		clip = "EmoteFirstSnow",
		classId = "RimeWarden",
	},
	{
		id = "raisesun",
		name = "Daybreak",
		level = 150,
		clip = "EmoteRaiseSun",
		classId = "DawnTemplar",
	},
	{ id = "ponder", name = "Ponder", level = 170, clip = "EmotePonder" },
	{ id = "kneel", name = "Kneel", level = 200, clip = "EmoteKneel" },
	{ id = "groove", name = "Groove", level = 250, clip = "EmoteGroove" },
	{ id = "pushups", name = "Push-ups", level = 320, clip = "EmotePushups" },
	{ id = "stillness", name = "Stillness", level = 420, clip = "EmoteStillness" },
	{ id = "twostep", name = "Two-Step", level = 500, clip = "EmoteTwoStep" },
	{ id = "whirl", name = "Whirl", level = 625, clip = "EmoteWhirl" },
	{
		id = "rekindle",
		name = "Rekindle",
		level = 750,
		clip = "EmoteRekindle",
		classId = "InfernoBrawler",
	},
	{ id = "encore", name = "Encore", level = 750, clip = "EmoteEncore", classId = "VoltHerald" },
	{
		id = "stilllife",
		name = "Still Life",
		level = 750,
		clip = "EmoteStillLife",
		classId = "RimeWarden",
	},
	{
		id = "highnoon",
		name = "High Noon",
		level = 750,
		clip = "EmoteHighNoon",
		classId = "DawnTemplar",
	},
	{ id = "nap", name = "Nap", level = 825, clip = "EmoteNap" },
	{ id = "throne", name = "Take a Seat", level = 1000, clip = "EmoteThrone" },
})

-- How a fighter stands who has been left in peace (Animation/ClassIdle).
Expression.IDLES = items({
	{ id = "Own", name = "Your class's own", level = 1 },
	{ id = "Folded", name = "Arms folded", level = 35 },
	{ id = "Behind", name = "Hands behind the back", level = 110 },
	{ id = "Hips", name = "Hands on the hips", level = 210 },
	{ id = "Lounge", name = "Not a care", level = 350 },
	{ id = "Prowl", name = "On the prowl", level = 575 },
	{ id = "Weightless", name = "Weightless", level = 800 },
})

-- After a duel is won.
Expression.VICTORIES = items({
	{ id = "Own", name = "Your class's own", level = 1, clip = "Victory" },
	{ id = "Courteous", name = "Well fought", level = 40, clip = "VictoryCourteous" },
	{ id = "Crowd", name = "For the crowd", level = 115, clip = "VictoryCrowd" },
	{ id = "Knee", name = "On one knee", level = 225, clip = "VictoryKnee" },
	{ id = "Dust", name = "Dust off", level = 340, clip = "VictoryDust" },
	{ id = "Turned", name = "Walk away", level = 500, clip = "VictoryTurned" },
	{ id = "Ascend", name = "Ascension", level = 750, clip = "VictoryAscend" },
	{ id = "Eternal", name = "Unshaken", level = 1000, clip = "VictoryEternal" },
})

-- Stepping into the ring, before the first bell.
Expression.ENTRANCES = items({
	{ id = "Plain", name = "Straight to it", level = 1 },
	{ id = "Knuckles", name = "Crack the knuckles", level = 25, clip = "EnterKnuckles" },
	{ id = "Stomp", name = "Stomp", level = 75, clip = "EnterStomp" },
	{ id = "Twirl", name = "Turn on the heel", level = 140, clip = "EnterTwirl" },
	{ id = "Rise", name = "Rise from the knee", level = 260, clip = "EnterRise" },
	{ id = "Kindle", name = "Element in hand", level = 400, clip = "EnterKindle" },
	{ id = "Descend", name = "Down from above", level = 750, clip = "EnterDescend" },
	{ id = "Sovereign", name = "The ground gives way", level = 950, clip = "EnterSovereign" },
})

-- What a slide or a dash leaves behind, over what the class leaves (Vfx/TrailFx).
Expression.TRAILS = items({
	{ id = "None", name = "Nothing more", level = 1 },
	{ id = "Petals", name = "Petals", level = 40, hex = "FFB7CF" },
	{ id = "Ink", name = "Brush strokes", level = 125, hex = "2B2430" },
	{ id = "Leaves", name = "Autumn leaves", level = 190, hex = "E58A2E" },
	{ id = "Motes", name = "Fireflies", level = 300, hex = "CFF27A" },
	{ id = "Feathers", name = "Feathers", level = 450, hex = "F4F1EA" },
	{ id = "Prism", name = "Prism", level = 650, hex = "8FE3FF" },
	{ id = "Stardust", name = "Stardust", level = 850, hex = "FFE9A0" },
	{ id = "Comet", name = "Comet", level = 1000, hex = "FFFFFF" },
})

-- The card a name is written on: over a fighter's head, on the profile, and at the end of a duel. The paper's tint, and the
-- ink of the drawing on it (client Hud/CardArt), which goes by the card's id.
local function card(id: string, name: string, level: number, hex: string, ink: string): Item
	return { id = id, name = name, level = level, hex = hex, ink = ink }
end
Expression.CARDS = items({
	card("Plain", "Plain paper", 1, "FFFCF6", "D9C7AD"),
	card("Ruled", "Ruled", 15, "FFF3DC", "E8893A"),
	card("Waves", "Waves", 70, "E6F3FA", "4C93C4"),
	card("Chevrons", "Chevrons", 100, "FFEFD2", "D9911F"),
	card("Petals", "Falling petals", 180, "FDEBF0", "D9708F"),
	card("Storm", "Storm front", 250, "ECE8FA", "6A55C9"),
	card("Peaks", "Far peaks", 360, "E8F0EC", "5B8A78"),
	card("Stars", "Constellation", 500, "E9ECF8", "44549C"),
	card("Fracture", "Fracture", 675, "F6E4E0", "B7352B"),
	card("Sunburst", "Sunburst", 750, "FFF0C2", "E0A11B"),
	card("Eternal", "Eternal", 1000, "FFFBEF", "8A6A1E"),
})

return table.freeze(Expression)
