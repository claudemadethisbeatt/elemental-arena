--!strict
--[[
	How far somebody is in the lessons (Config/Lessons), pure. A lesson is done when each of its drills is, in whatever order;
	then the next one begins. Only what the lesson at hand asks for counts, so nothing is ticked before it was read. Any
	lesson can be begun at and any can be passed over.
]]

local Lessons = require("./Config/Lessons")

export type Progress = {
	at: number, -- the lesson at hand; past the last one: all done
	counts: { number }, -- of each of its drills
	only: boolean, -- just this one: it ends with it
}
export type News = "drill" | "lesson" | "end"

local LessonRules = {}

local function enter(progress: Progress, at: number)
	progress.at = at
	table.clear(progress.counts)
	local lesson = Lessons[at]
	for i = 1, if lesson then #lesson.drills else 0 do
		progress.counts[i] = 0
	end
end

-- From a lesson on, or that one alone.
function LessonRules.new(from: number?, only: boolean?): Progress
	local progress: Progress = { at = 1, counts = {}, only = only == true }
	enter(progress, math.clamp(math.floor(from or 1), 1, #Lessons))
	return progress
end

function LessonRules.lesson(progress: Progress): Lessons.Lesson?
	return Lessons[progress.at]
end

function LessonRules.isDone(progress: Progress, drill: number): boolean
	local lesson = Lessons[progress.at]
	return lesson ~= nil and (progress.counts[drill] or 0) >= lesson.drills[drill].count
end

-- On to the next lesson, whatever is left of this one. "end": there is none.
function LessonRules.pass(progress: Progress): News
	enter(progress, if progress.only then #Lessons + 1 else progress.at + 1)
	return if Lessons[progress.at] then "lesson" else "end"
end

-- Something was done, `amount` times or studs. What that changed: a drill came to its end, or the lesson with it; nil when
-- nobody asked for it, or it only counted.
function LessonRules.feed(progress: Progress, signal: string, amount: number?): News?
	local lesson = Lessons[progress.at]
	if not lesson then
		return nil
	end
	local ended, left = false, false
	for i, drill in lesson.drills do
		if drill.signal == signal and progress.counts[i] < drill.count then
			local now = progress.counts[i] + math.max(0, amount or 1)
			progress.counts[i] = math.min(drill.count, now)
			ended = ended or progress.counts[i] >= drill.count
		end
		left = left or progress.counts[i] < drill.count
	end
	if not ended then
		return nil
	end
	return if left then "drill" else "lesson"
end

return table.freeze(LessonRules)
