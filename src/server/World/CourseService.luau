--!strict
--[[
	The clock on Config/Courses. Server/World's one loop hands it every living body; it notices who leaves a start and who
	reaches an end. The time is the server's from end to end, so a run cannot be claimed, only run.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Courses = require(ReplicatedStorage.Shared.Config.Courses)
local ProfileService = require(script.Parent.Parent.ProfileService)

type Runner = {
	inStart: string?,
	course: string?,
	startedAt: number,
	teleportedAt: unknown,
	arrived: { [string]: boolean },
}

local CourseService = {}

local runners: { [Player]: Runner } = {}

local function inside(spot: Courses.Spot, body: Vector3): boolean
	local dx, dz = body.X - spot.x, body.Z - spot.z
	return dx * dx + dz * dz < spot.radius * spot.radius
		and body.Y > spot.y - 3
		and body.Y < spot.y + spot.height
end

function CourseService.visit(player: Player, body: Vector3, now: number)
	local runner = runners[player]
	local character = player.Character
	local teleportedAt = if character then character:GetAttribute("TeleportedAt") else nil
	if runner == nil then
		runner = {
			inStart = nil,
			course = nil,
			startedAt = 0,
			teleportedAt = teleportedAt,
			arrived = {},
		}
		runners[player] = runner
	end
	if teleportedAt ~= runner.teleportedAt then
		runner.teleportedAt = teleportedAt
		runner.course = nil -- a rescue or a journey is not a run
	end
	for _, course in Courses do
		if inside(course.from, body) then
			runner.inStart = course.id
			if runner.course == course.id then
				runner.course = nil -- back at the start: begin again
			end
		elseif runner.inStart == course.id then
			runner.inStart = nil
			runner.course = course.id
			runner.startedAt = now
		end
		if inside(course.to, body) then
			if not runner.arrived[course.id] then
				runner.arrived[course.id] = true
				if course.title then
					ProfileService.grantTitle(player, course.title)
				end
				if runner.course == course.id then
					local ms = (now - runner.startedAt) * 1000
					runner.course = nil
					ProfileService.recordRun(player, course.id, ms)
				end
			end
		else
			runner.arrived[course.id] = nil
		end
		if runner.course == course.id and (now - runner.startedAt) * 1000 > course.mostMs then
			runner.course = nil
		end
	end
end

function CourseService.forget(player: Player)
	runners[player] = nil
end

return CourseService
