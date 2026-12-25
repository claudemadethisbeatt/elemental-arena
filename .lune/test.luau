--!strict
--[[
	Unit test runner. Usage (from the repo root): lune run test
	Runs every tests/*.spec.luau. Each spec returns { [testName]: () -> () }; a test fails by erroring.
	Name specs to run only those, or put ! before a name to leave it out: lune run test World, lune run test !World
	Several specs run side by side, each in a process of its own (--spec=<file>), one per processor: the
	ones that start whole games would otherwise outlast CI's time limit on a single core.
	Only pure modules (nothing that touches game, workspace or Instance when required) can run here.
]]

local fs = require("@lune/fs")
local process = require("@lune/process")
local task = require("@lune/task")

local SPEC_SUFFIX = ".spec.luau"
local ONE_SPEC = "--spec="
-- shortcut: only Windows names its processor count in the environment; elsewhere 4, what CI's machine has.
local WORKERS = tonumber(process.env.NUMBER_OF_PROCESSORS) or 4
-- The specs that play whole fights take a minute and more each. Started first, they run beside the short ones; started in
-- the order of the alphabet, the longest began last and ran on alone, while the other workers had nothing left to do.
local LONGEST = {
	"UltShow",
	"HudPaper",
	"Fidelity",
	"Places",
	"Soak",
	"WorldBuild",
	"Rematch",
	"Ambience",
	"Leaks",
	"LivingWorld",
	"Weather",
	"SfxPools",
}

local passed, failed = 0, 0

local function runSpec(file: string)
	local specName = string.sub(file, 1, -#".luau" - 1)
	local loaded, suiteOrErr = pcall(require, "../tests/" .. specName)
	if not loaded then
		failed += 1
		print(string.format("FAIL  %s (could not load)\n      %s", file, tostring(suiteOrErr)))
		return
	end
	local names = {}
	for name in suiteOrErr do
		table.insert(names, name)
	end
	table.sort(names)
	for _, name in names do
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
local function runApart(file: string)
	local started, result = pcall(process.exec, "lune", { "run", "test", ONE_SPEC .. file })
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
	for _, argument in process.args do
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

local files = {}
local first = process.args[1]
if first and string.sub(first, 1, #ONE_SPEC) == ONE_SPEC then
	files = { string.sub(first, #ONE_SPEC + 1) }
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

if #files == 1 then
	runSpec(files[1])
else
	local taken, finished = 0, 0
	for _ = 1, math.min(WORKERS, #files) do
		task.spawn(function()
			while taken < #files do
				taken += 1
				runApart(files[taken])
				finished += 1
			end
		end)
	end
	while finished < #files do
		task.wait(0.05)
	end
end

print(string.format("\n%d passed, %d failed", passed, failed))
if failed > 0 or passed == 0 then
	process.exit(1)
end
