--!strict
--[[
	Where a body will be in a moment, pure: how far ahead to look, when a fall ends, and what is worth being ready for.
	Nothing is planned or searched: it is the way it is going now, carried a few tenths of a second on.
]]

local PathModel = {}

PathModel.LEAST_MS, PathModel.MOST_MS = 150, 400
PathModel.WALK, PathModel.RUN = 8, 40 -- studs/s over which the look grows from least to most

-- How far ahead to look at a speed, in ms: a sprint reaches the next ground sooner than its sound would.
function PathModel.lookMs(speed: number): number
	local share = math.clamp((speed - PathModel.WALK) / (PathModel.RUN - PathModel.WALK), 0, 1)
	return PathModel.LEAST_MS + (PathModel.MOST_MS - PathModel.LEAST_MS) * share
end

-- Seconds until a body that is `drop` studs above the ground, moving at `vy`, touches it. nil when it never does.
function PathModel.landsIn(drop: number, vy: number, gravity: number): number?
	if drop <= 0 then
		return 0
	end
	if gravity <= 0 then
		return if vy < 0 then drop / -vy else nil
	end
	return (vy + math.sqrt(vy * vy + 2 * gravity * drop)) / gravity
end

-- How fast it will be falling then.
function PathModel.landingSpeed(drop: number, vy: number, gravity: number): number
	return math.sqrt(math.max(0, vy * vy + 2 * gravity * math.max(0, drop)))
end

-- Is `foe`'s blow of this kind worth making room for before it lands? `far` is the distance between the two.
function PathModel.worthBracing(
	kind: string,
	stage: number?,
	far: number,
	guarding: boolean
): boolean
	if far > 14 then
		return false
	end
	return kind == "Cast" or (kind == "Swing" and (guarding or (stage or 0) >= 4))
end

return table.freeze(PathModel)
