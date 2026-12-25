--!strict
--[[
	Unit test runner. Usage (from the repo root): lune run test
	Runs every tests/*.spec.luau. Each spec returns { [testName]: () -> () }; a test fails by erroring.
	Name specs to run only those, or put ! before a name to leave it out: lune run test World, lune run test !World
	--part=1/2 runs the first of two parts, for CI, which gives each part a machine of its own.
	Several specs run side by side, each in a process of its own (--spec=<file>), one per processor: the
	ones that start whole games would otherwise outlast CI's time limit on a single core. Those that look at the whole
	built valley share one process (TOGETHER), because building it is most of what each of them takes.
	Only pure modules (nothing that touches game, workspace or Instance when required) can run here.
]]

local fs = require("@lune/fs")
local process = require("@lune/process")
local task = require("@lune/task")

local SPEC_SUFFIX = ".spec.luau"
local ONE_SPEC = "--spec="
local PART = "^%-%-part=(%d+)/(%d+)$"
-- shortcut: only Windows names its processor count in the environment; elsewhere 4, what CI's machine has.
local WORKERS = tonumber(process.env.NUMBER_OF_PROCESSORS) or 4
-- The specs that play whole fights take a minute and more each. Started first, they run beside the short ones; started in
-- the order of the alphabet, the longest began last and ran on alone, while the other workers had nothing left to do.
local LONGEST = {
	"WorldBuild",
	"UltShow",
	"HudPaper",
	"Fidelity",
	"Soak",
	"Rematch",
	"Ambience",
	"Leaks",
	"Weather",
	"SfxPools",
}
-- What tests/support/BuiltWorld made for the first of them it still has for the others.
local TOGETHER = { "WorldBuild", "Tours", "Places", "LivingWorld" }

local passed, failed = 0, 0

-- Which part of how many. Taken out of the arguments, so that what is left are names of specs.
local part, parts = 1, 1
local names: { string } = {}
for _, argument in process.args do
	if string.sub(argument, 1, #"--part") == "--part" then
		local which, count = string.match(argument, PART)
		part, parts = tonumber(which) or 0, tonumber(count) or 0
		assert(part >= 1 and part <= parts, "a part is written --part=1/2, not " .. argument)
	else
		table.insert(names, argument)
	end
end

local function runSpec(file: string)
	local specName = string.sub(file, 1, -#".luau" - 1)
	local loaded, suiteOrErr = pcall(require, "../tests/" .. specName)
	if not loaded then
		failed += 1
		print(string.format("FAIL  %s (could not load)\n      %s", file, tostring(suiteOrErr)))
		return
	end
	local tests = {}
	for name in suiteOrErr do
		table.insert(tests, name)
	end
	table.sort(tests)
	for _, name in tests do
		local ok, err = pcall(suiteOrErr[name])
		if ok then
			passed += 1
			print(string.format("ok    %s > %s", specName, name))
		else
			failed += 1
			print(string.format("FAIL  %s > %s\n      %s", specName, name, tostring(err)))
		end
	end
end

-- A process that dies, or ends without its totals, is a failure of its own: silence never passes.
local function runApart(group: { string })
	local file = table.concat(group, " ")
	local arguments = { "run", "test" }
	for _, one in group do
		table.insert(arguments, ONE_SPEC .. one)
	end
	local started, result = pcall(process.exec, "lune", arguments)
	if not started then
		failed += 1
		print(string.format("FAIL  %s (could not start)\n      %s", file, tostring(result)))
		return
	end
	local body, good, bad = string.match(result.stdout, "^(.-)%s*(%d+) passed, (%d+) failed%s*$")
	print(body or result.stdout)
	passed += tonumber(good) or 0
	failed += tonumber(bad) or 0
	if not body or (not result.ok and bad == "0") then
		failed += 1
		print(
			string.format("FAIL  %s (stopped, exit %d)\n      %s", file, result.code, result.stderr)
		)
	end
end

-- Whether the arguments ask for this spec: named by one (when any names are given) and excluded by none.
local function wanted(file: string): boolean
	local named, matched = false, false
	for _, argument in names do
		if string.sub(argument, 1, 1) == "!" then
			if string.find(file, string.sub(argument, 2), 1, true) then
				return false
			end
		else
			named = true
			matched = matched or string.find(file, argument, 1, true) ~= nil
		end
	end
	return matched or not named
end

local files: { string } = {}
local first = names[1]
local here = first ~= nil and string.sub(first, 1, #ONE_SPEC) == ONE_SPEC
if here then
	for _, argument in names do
		table.insert(files, string.sub(argument, #ONE_SPEC + 1))
	end
else
	for _, file in fs.readDir("tests") do
		if string.sub(file, -#SPEC_SUFFIX) == SPEC_SUFFIX and wanted(file) then
			table.insert(files, file)
		end
	end
	local function rank(file: string): number
		return table.find(LONGEST, string.sub(file, 1, -#SPEC_SUFFIX - 1)) or math.huge
	end
	table.sort(files, function(a, b)
		local first_, second = rank(a), rank(b)
		return if first_ == second then a < b else first_ < second
	end)
end

if here or (#files == 1 and parts == 1) then
	for _, file in files do
		runSpec(file)
	end
else
	local groups: { { string } } = {}
	local shared: { string }? = nil
	for _, file in files do
		if table.find(TOGETHER, string.sub(file, 1, -#SPEC_SUFFIX - 1)) == nil then
			table.insert(groups, { file })
		elseif shared then
			table.insert(shared, file)
		else
			shared = { file }
			table.insert(groups, shared :: { string })
		end
	end
	-- Dealt out like cards, longest first, so that each part gets its share of the long ones and every group is in one part.
	local dealt = {}
	for index, group in groups do
		if (index - 1) % parts == part - 1 then
			table.insert(dealt, group)
		end
	end
	groups = dealt
	local taken, finished = 0, 0
	for _ = 1, math.min(WORKERS, #groups) do
		task.spawn(function()
			while taken < #groups do
				taken += 1
				runApart(groups[taken])
				finished += 1
			end
		end)
	end
	while finished < #groups do
		task.wait(0.05)
	end
end

print(string.format("\n%d passed, %d failed", passed, failed))
if failed > 0 or passed == 0 then
	process.exit(1)
end
