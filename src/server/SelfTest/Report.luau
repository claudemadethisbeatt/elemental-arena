--!strict
--[[
	The outcome of every Studio self-test check (src/server/SelfTest). Pure: no Roblox APIs, so Lune tests it.

	A check ends passed, failed, skipped or inconclusive. Only "passed" is a pass. A skipped check never ran
	(too few players, not requested) and an inconclusive one ran but could not test what it is for (a timing
	window was missed, the engine did not deliver an event); neither is ever counted as a pass, and a run
	with any of them is INCOMPLETE, not PASS.
]]

export type Status = "passed" | "failed" | "skipped" | "inconclusive"
export type Verdict = "PASS" | "FAIL" | "INCOMPLETE"
export type Entry = { id: string, status: Status, detail: string }
export type Counts = { passed: number, failed: number, skipped: number, inconclusive: number }
export type Recorder = {
	record: (id: string, status: Status, detail: string) -> (),
	entries: () -> { Entry },
	counts: () -> Counts,
	verdict: () -> Verdict,
	summary: (testCount: number) -> string,
}

local STATUSES: { [string]: boolean } = {
	passed = true,
	failed = true,
	skipped = true,
	inconclusive = true,
}

-- Error text that names code of this project (a stack line or a message from a script in the
-- server or shared tree). Anything else logged as an error may be the engine's: it is reported for a
-- human to classify, never counted as a project failure by itself.
local PROJECT_MARKERS = { "ServerScriptService.Server", "ReplicatedStorage.Shared" }

local Report = {}

function Report.new(): Recorder
	local list: { Entry } = {}
	local seen: { [string]: boolean } = {}

	local function counts(): Counts
		local result: Counts = { passed = 0, failed = 0, skipped = 0, inconclusive = 0 }
		for _, entry in list do
			result[entry.status] += 1
		end
		return result
	end

	local function verdict(): Verdict
		local c = counts()
		if c.failed > 0 then
			return "FAIL"
		elseif c.skipped > 0 or c.inconclusive > 0 or c.passed == 0 then
			return "INCOMPLETE"
		end
		return "PASS"
	end

	return {
		record = function(id: string, status: Status, detail: string)
			assert(#id > 0, "a check needs an id")
			assert(STATUSES[status], "unknown status: " .. tostring(status))
			assert(not seen[id], "check id recorded twice: " .. id)
			seen[id] = true
			table.insert(list, { id = id, status = status, detail = detail })
		end,
		entries = function(): { Entry }
			local copy: { Entry } = {}
			for _, entry in list do
				table.insert(copy, table.clone(entry))
			end
			return copy
		end,
		counts = counts,
		verdict = verdict,
		summary = function(testCount: number): string
			local c = counts()
			return string.format(
				"SELFTEST %s: %d passed, %d failed, %d skipped, %d inconclusive (%d checks in %d tests)",
				verdict(),
				c.passed,
				c.failed,
				c.skipped,
				c.inconclusive,
				#list,
				testCount
			)
		end,
	}
end

-- Whether a check id is selected by the `only` filter: no filter selects everything, otherwise an id
-- is selected when it starts with one of the prefixes ("S9" selects S9-1 and S9-2, "S9-1" only S9-1 and
-- its checks). Prefixes are matched at an id boundary, so "S1" does not select "S10-1".
function Report.matches(id: string, only: { string }?): boolean
	if only == nil or #only == 0 then
		return true
	end
	for _, prefix in only do
		if id == prefix then
			return true
		end
		local rest = string.sub(id, #prefix + 1)
		if string.sub(id, 1, #prefix) == prefix and (rest:match("^[%-%.]") ~= nil) then
			return true
		end
	end
	return false
end

function Report.isProjectError(message: string): boolean
	for _, marker in PROJECT_MARKERS do
		if string.find(message, marker, 1, true) then
			return true
		end
	end
	return false
end

return Report
