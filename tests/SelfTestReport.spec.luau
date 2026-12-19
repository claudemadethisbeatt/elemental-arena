--!strict
local Report = require("../src/server/SelfTest/Report")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

suite["an empty report is incomplete, never a pass"] = function()
	local report = Report.new()
	TestKit.equal(report.verdict(), "INCOMPLETE")
end

suite["a report of only passes is a pass"] = function()
	local report = Report.new()
	report.record("A-1.x", "passed", "")
	report.record("A-1.y", "passed", "")
	TestKit.equal(report.verdict(), "PASS")
	TestKit.equal(report.counts().passed, 2)
end

suite["skipped checks are not passes and make the run incomplete"] = function()
	local report = Report.new()
	report.record("A-1.x", "passed", "")
	report.record("A-2", "skipped", "needs 2 players")
	TestKit.equal(report.verdict(), "INCOMPLETE")
	TestKit.equal(report.counts().passed, 1)
	TestKit.equal(report.counts().skipped, 1)
end

suite["inconclusive checks are not passes and make the run incomplete"] = function()
	local report = Report.new()
	report.record("A-1.x", "passed", "")
	report.record("A-1.y", "inconclusive", "timing window missed")
	TestKit.equal(report.verdict(), "INCOMPLETE")
	TestKit.equal(report.counts().passed, 1)
	TestKit.equal(report.counts().inconclusive, 1)
end

suite["a failure beats everything else"] = function()
	local report = Report.new()
	report.record("A-1.x", "passed", "")
	report.record("A-1.y", "skipped", "")
	report.record("A-1.z", "inconclusive", "")
	report.record("A-1.w", "failed", "expected 1, got 2")
	TestKit.equal(report.verdict(), "FAIL")
end

suite["the summary names the verdict and every count"] = function()
	local report = Report.new()
	report.record("A-1.x", "passed", "")
	report.record("A-1.y", "failed", "")
	report.record("A-2", "skipped", "")
	report.record("A-3", "inconclusive", "")
	TestKit.equal(
		report.summary(3),
		"SELFTEST FAIL: 1 passed, 1 failed, 1 skipped, 1 inconclusive (4 checks in 3 tests)"
	)
end

suite["a check id cannot be recorded twice"] = function()
	local report = Report.new()
	report.record("A-1.x", "passed", "")
	TestKit.falsy(pcall(report.record, "A-1.x", "failed", ""), "a duplicate id was accepted")
	TestKit.equal(#report.entries(), 1)
end

suite["an empty id and an unknown status are refused"] = function()
	local report = Report.new()
	TestKit.falsy(pcall(report.record, "", "passed", ""), "an empty id was accepted")
	TestKit.falsy(pcall(report.record, "A-1", "ok" :: any, ""), "an unknown status was accepted")
	TestKit.equal(#report.entries(), 0)
end

suite["entries come back in recording order and cannot be edited from outside"] = function()
	local report = Report.new()
	report.record("A-1.x", "passed", "one")
	report.record("A-1.y", "failed", "two")
	local entries = report.entries()
	TestKit.equal(entries[1].id, "A-1.x")
	TestKit.equal(entries[2].detail, "two")
	table.remove(entries, 1)
	TestKit.equal(#report.entries(), 2)
	-- Changing an entry that was handed out must not change the report or its verdict.
	report.entries()[2].status = "passed"
	TestKit.equal(report.entries()[2].status, "failed")
	TestKit.equal(report.verdict(), "FAIL")
end

suite["no filter selects every id"] = function()
	TestKit.truthy(Report.matches("S9-1", nil), "nil filter")
	TestKit.truthy(Report.matches("S9-1", {}), "empty filter")
end

suite["a filter prefix selects at an id boundary only"] = function()
	TestKit.truthy(Report.matches("S9-1", { "S9" }), "S9 selects S9-1")
	TestKit.truthy(Report.matches("S9-1", { "S9-1" }), "exact id")
	TestKit.truthy(Report.matches("S9-1.hits", { "S9-1" }), "a check of the test")
	TestKit.falsy(Report.matches("S10-1", { "S1" }), "S1 must not select S10-1")
	TestKit.falsy(Report.matches("S9-10", { "S9-1" }), "S9-1 must not select S9-10")
	TestKit.falsy(Report.matches("S11-1", { "S9", "S10" }), "no prefix matches")
	TestKit.truthy(Report.matches("S11-1", { "S9", "S11" }), "any prefix may match")
end

suite["errors that name project scripts are project errors, others are for a human to classify"] = function()
	TestKit.truthy(
		Report.isProjectError("ServerScriptService.Server.Combat:213: attempt to index nil"),
		"server script"
	)
	TestKit.truthy(
		Report.isProjectError("Script 'ReplicatedStorage.Shared.Fighter', Line 40"),
		"shared module"
	)
	TestKit.falsy(Report.isProjectError("CommandBar:26: attempt to index nil"), "command bar")
	TestKit.falsy(Report.isProjectError("Failed to load sound rbxassetid://203785492"), "engine")
end

return suite
