--!strict
--[[
	Climbs and runs against the clock, as data: the clock starts at the leaving of `from` and stops inside `to`. Best times
	are kept per class (Shared/ClassSlot `runs`), give nothing in a fight, and end when the runner is teleported or takes
	longer than `mostMs`. `title` is earned by simply arriving, timed or not. Map space, like Config/Shrines; an id is
	saved in profiles: never rename or reuse one.
]]

export type Spot = { x: number, y: number, z: number, radius: number, height: number }
export type Course = {
	id: string,
	name: string,
	from: Spot,
	to: Spot,
	mostMs: number,
	title: string?,
}

local function spot(x: number, y: number, z: number, radius: number, height: number): Spot
	return table.freeze({ x = x, y = y, z = z, radius = radius, height = height })
end

local COURSES: { Course } = {
	{
		id = "SkybreakClimb",
		name = "Skybreak Climb",
		from = spot(0, 14, -186, 12, 9), -- under the broken torii at the foot of the cliffs
		to = spot(62, 151, -352, 12, 14), -- on the North spire, where the shaft ends
		mostMs = 600000,
		title = "SkyWalker",
	},
	{
		id = "SourceRun",
		name = "Run to the Source",
		from = spot(108, 10, 0, 11, 9), -- the shrine's east gate
		to = spot(362, 64, 14, 11, 12), -- the Silent Source
		mostMs = 300000,
	},
}
for _, course in COURSES do
	table.freeze(course)
end

return table.freeze(COURSES)
