--!strict
--[[
	Studio self-test: runs the server-side checks of docs/STUDIO_TEST_PLAN.md S7, S9, S10 and S11 in one go and
	reports each check by id. STUDIO ONLY and MANUAL: Server/Combat loads this module only when the Studio-only
	CombatDebug hook receives the command "selftest" from a human; nothing runs it on its own, and a live server
	never even requires it.

	    game.ServerStorage.CombatDebug:Invoke("selftest", "", { destructive = true })

	Options (all optional): `only` = { "S9", "S10-1" } selects tests by id prefix; `destructive` = true also runs
	the tests that kick a player (after every other test); `verbose` = true prints every check, not only the
	ones that did not pass.

	What it touches: the characters of the players in the server (respawned, moved, anchored for the length of
	a test, released at its end), temporary Parts in the Workspace, and the Studio-only hook. Nothing is saved or
	published: this game has no data stores, and the harness refuses to run outside Studio.

	Tests are isolated: each respawns the players it uses and registers everything else it makes with its
	Context (Fixture.luau), which removes it when the test ends however it ended. A test that raises an error is
	a failed check, not a crash of the run.

	A check ends passed, failed, skipped or inconclusive (Report.luau). Skipped and inconclusive are never passes;
	a run with any of them reports INCOMPLETE, not PASS. The manual scripts in the test plan stay valid and are
	the fallback for anything this run reports as inconclusive.
]]

local LogService = game:GetService("LogService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Fixture = require(script.Fixture)
local Report = require(script.Report)

local SUITES: { { Fixture.Test } } = {
	require(script.LifecycleChecks),
	require(script.ComboChecks),
	require(script.DashChecks),
	require(script.BlockChecks),
}

export type Options = { only: { string }?, destructive: boolean?, verbose: boolean? }

-- Temporary: longest message shown, and most error lines listed, per test.
local MESSAGE_LIMIT = 220
local MESSAGES_SHOWN = 3
-- Temporary: the engine delivers log lines a little after the code that caused them.
local LOG_SETTLE_SECONDS = 0.2

local TAGS: { [string]: string } = {
	passed = "ok",
	failed = "FAIL",
	skipped = "SKIP",
	inconclusive = "INCONCLUSIVE",
}
-- Which status describes a whole test when its checks differ: the worst one.
local SEVERITY: { [string]: number } = { passed = 0, skipped = 1, inconclusive = 2, failed = 3 }

local SelfTest = {}

local running = false

local function say(text: string)
	print("[selftest] " .. text)
end

local function readOptions(argument: any): (Options?, string?)
	if argument == nil then
		return {}, nil
	end
	if type(argument) ~= "table" then
		return nil, "the argument must be a table or nil"
	end
	local options: Options = {}
	if argument.destructive ~= nil then
		if type(argument.destructive) ~= "boolean" then
			return nil, "destructive must be a boolean"
		end
		options.destructive = argument.destructive
	end
	if argument.verbose ~= nil then
		if type(argument.verbose) ~= "boolean" then
			return nil, "verbose must be a boolean"
		end
		options.verbose = argument.verbose
	end
	if argument.only ~= nil then
		if type(argument.only) ~= "table" then
			return nil, "only must be a list of id prefixes"
		end
		local only: { string } = {}
		for _, prefix in argument.only do
			if type(prefix) ~= "string" then
				return nil, "only must be a list of id prefixes"
			end
			table.insert(only, prefix)
		end
		options.only = only
	end
	return options, nil
end

local function sortedPlayers(): { Player }
	local list = Players:GetPlayers()
	table.sort(list, function(a: Player, b: Player)
		return a.Name < b.Name
	end)
	return list
end

-- Non-destructive tests first, in the order they are declared, then the destructive ones.
local function queue(): { Fixture.Test }
	local ordered: { Fixture.Test } = {}
	for _, destructive in { false, true } do
		for _, suite in SUITES do
			for _, test in suite do
				if (test.destructive == true) == destructive then
					table.insert(ordered, test)
				end
			end
		end
	end
	return ordered
end

local function shorten(message: string): string
	if #message > MESSAGE_LIMIT then
		return string.sub(message, 1, MESSAGE_LIMIT) .. "..."
	end
	return message
end

-- The error lines logged while the test ran: one check, failed if any names project code, inconclusive if
-- there are only others (the engine logs errors of its own: a human classifies them), passed if none.
local function recordLog(test: Fixture.Test, report: Report.Recorder, lines: { string })
	local project, other = {}, {}
	for _, line in lines do
		table.insert(if Report.isProjectError(line) then project else other, shorten(line))
	end
	local id = test.id .. ".log"
	if #project > 0 then
		report.record(
			id,
			"failed",
			string.format(
				"%d error line(s) name project code, first: %s",
				#project,
				table.concat(
					table.move(project, 1, math.min(#project, MESSAGES_SHOWN), 1, {}),
					" | "
				)
			)
		)
	elseif #other > 0 then
		report.record(
			id,
			"inconclusive",
			string.format(
				"%d error line(s) name no project script; classify them (project or Roblox) before trusting this run: %s",
				#other,
				table.concat(table.move(other, 1, math.min(#other, MESSAGES_SHOWN), 1, {}), " | ")
			)
		)
	else
		report.record(id, "passed", "no error output while the test ran")
	end
end

local function show(test: Fixture.Test, entries: { Report.Entry }, verbose: boolean)
	local worst = "passed"
	local passed = 0
	for _, entry in entries do
		if entry.status == "passed" then
			passed += 1
		end
		if SEVERITY[entry.status] > SEVERITY[worst] then
			worst = entry.status
		end
	end
	say(
		string.format(
			"%-12s %s %s (%d of %d checks passed)",
			"[" .. TAGS[worst] .. "]",
			test.id,
			test.title,
			passed,
			#entries
		)
	)
	for _, entry in entries do
		if verbose or entry.status ~= "passed" then
			say(string.format("    %-12s %s: %s", TAGS[entry.status], entry.id, entry.detail))
		end
	end
end

local function runTest(
	test: Fixture.Test,
	options: Options,
	report: Report.Recorder,
	invoke: Fixture.Invoke,
	errors: { string }
)
	local first = #report.entries() + 1
	local present = sortedPlayers()
	if test.destructive == true and options.destructive ~= true then
		report.record(test.id, "skipped", "it removes a player: pass destructive = true to run it")
	elseif #present < test.players then
		report.record(
			test.id,
			"skipped",
			string.format("needs %d player(s), %d present", test.players, #present)
		)
	else
		say("running " .. test.id .. " " .. test.title)
		local errorMark = #errors
		local context, finish = Fixture.begin(test, report, invoke, present)
		local failure: string? = nil
		xpcall(test.run, function(err: any)
			failure = tostring(err)
		end, context)
		finish()
		if failure then
			report.record(test.id .. ".error", "failed", shorten(failure))
		end
		task.wait(LOG_SETTLE_SECONDS)
		recordLog(test, report, table.move(errors, errorMark + 1, #errors, 1, {}))
	end
	local entries = report.entries()
	show(test, table.move(entries, first, #entries, 1, {}), options.verbose == true)
end

-- `errors` collects every error line the engine logs while the run lasts (see `run`).
local function execute(options: Options, invoke: Fixture.Invoke, errors: { string }): string
	local report = Report.new()
	local testCount = 0
	for _, test in queue() do
		if Report.matches(test.id, options.only) then
			testCount += 1
			runTest(test, options, report, invoke, errors)
		end
	end

	-- Leave the server as a human found it: everybody who stayed is back on a fresh character.
	for _, player in Players:GetPlayers() do
		pcall(player.LoadCharacterAsync, player)
	end

	local summary = report.summary(testCount)
	if options.only and #options.only > 0 then
		summary ..= " [only: " .. table.concat(options.only, ", ") .. "]"
	end
	say(summary)
	return summary
end

-- `argument` comes from a human at the Command Bar, but is checked anyway. Returns the summary line.
function SelfTest.run(argument: any, invoke: Fixture.Invoke): string
	if not RunService:IsStudio() or not RunService:IsRunning() then
		return "SELFTEST refused: it runs only in Studio, in a running Play or server test"
	end
	if running then
		return "SELFTEST refused: a run is already in progress"
	end
	local options, problem = readOptions(argument)
	if not options then
		return "SELFTEST refused: " .. tostring(problem)
	end
	running = true
	local errors: { string } = {}
	local connection = LogService.MessageOut:Connect(
		function(message: string, messageType: Enum.MessageType)
			if messageType == Enum.MessageType.MessageError then
				table.insert(errors, message)
			end
		end
	)
	local ok, result = pcall(execute, options, invoke, errors)
	connection:Disconnect()
	running = false
	if not ok then
		say("aborted: " .. tostring(result))
		return "SELFTEST aborted: " .. tostring(result)
	end
	return result
end

return SelfTest
