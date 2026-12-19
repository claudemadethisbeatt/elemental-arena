--!strict
--[[
	Unit test runner. Usage (from the repo root): lune run test
	Runs every tests/*.spec.luau. Each spec returns { [testName]: () -> () }; a test fails by erroring.
	Only pure modules (nothing that touches game, workspace or Instance when required) can run here.
]]

local fs = require("@lune/fs")
local process = require("@lune/process")

local SPEC_SUFFIX = ".spec.luau"

local files = fs.readDir("tests")
table.sort(files)

local passed, failed = 0, 0
for _, file in files do
	if string.sub(file, -#SPEC_SUFFIX) ~= SPEC_SUFFIX then
		continue
	end
	local specName = string.sub(file, 1, -#".luau" - 1)
	local loaded, suiteOrErr = pcall(require, "../tests/" .. specName)
	if not loaded then
		failed += 1
		print(string.format("FAIL  %s (could not load)\n      %s", file, tostring(suiteOrErr)))
		continue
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

print(string.format("\n%d passed, %d failed", passed, failed))
if failed > 0 or passed == 0 then
	process.exit(1)
end
