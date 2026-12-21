--!strict
--[[
	Studio self-test: runs the server-side checks of docs/STUDIO_TEST_PLAN.md S7, S9 to S15 in one go and
	reports each check by id. STUDIO ONLY and MANUAL: Server/Combat loads this module only when the Studio-only
	CombatDebug hook receives the command "selftest" from a human; nothing runs it on its own, and a live server
	never even requires it.

	    game.ServerStorage.CombatDebug:Invoke("selftest", "", { destructive = true, verbose = true })

	Options (all optional, any other key is refused): `only` = { "S9", "S10-1" } selects tests by id prefix
	(each prefix must select something); `destructive` = true also runs the tests that kick a player (after every
	other test); `verbose` = true prints every check, not only the ones that did not pass.

	What it touches: the characters of the players in the server (respawned, moved, anchored for the length of
	a test, released at its end; players a test does not use wait far away and are put back), temporary Parts in
	the Workspace, and the Studio-only hook. Nothing is saved or published: this game has no data stores, and the
	harness refuses to run outside Studio.

	Tests are isolated: each respawns the players it uses and registers everything else it makes with its
	Context (Fixture.luau), which removes it when the test ends however it ended. A test that raises an error,
	or that does not finish within TEST_TIMEOUT_SECONDS (it is cancelled), is a failed check, not a crash of the
	run. After the last test the players are respawned fresh and that is checked too (RESTORE), so the verdict
	covers every error line logged during the run.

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
	require(script.ElementalChecks),
	require(script.SteamChecks),
	require(script.PresentationChecks),
	require(script.InfernoChecks),
	require(script.AwakeningChecks),
	require(script.DummyChecks),
	require(script.EnergyChecks),
	require(script.VanguardChecks),
	require(script.FeelChecks),
}

export type Options = { only: { string }?, destructive: boolean?, verbose: boolean? }

-- Temporary: longest message shown, and most error lines listed, per check.
local MESSAGE_LIMIT = 220
local MESSAGES_SHOWN = 3
-- Temporary: the engine delivers log lines a little after the code that caused them.
local LOG_SETTLE_SECONDS = 0.2
-- Temporary: the longest test (S7-1, S11-3) takes about 45 s; a test that is still going after this has hung.
local TEST_TIMEOUT_SECONDS = 150
local OPTION_KEYS = { only = true, destructive = true, verbose = true }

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

-- The last test: everybody who is still in the server gets a fresh character, so a human finds the place as
-- they would after a normal respawn, and the verdict covers any error that respawn logs.
local restore: Fixture.Test = {
	id = "RESTORE",
	title = "Players respawned fresh at the end",
	players = 0,
	run = function(ctx: Fixture.Context)
		local players = Players:GetPlayers()
		local waiting = #players
		local failures: { string } = {}
		-- A respawn still going after 10 s is not cancelled (the engine call would go on regardless): it is
		-- counted by Fixture until it returns, and the next run is refused until then.
		for _, player in players do
			task.spawn(function()
				local failure = Fixture.respawn(player)
				if failure then
					table.insert(failures, player.Name .. ": " .. failure)
				end
				waiting -= 1
			end)
		end
		local finished = ctx.waitUntil(function()
			return waiting == 0
		end, 10)
		ctx.check(
			"respawned",
			finished and #failures == 0,
			if #failures > 0
				then table.concat(failures, " | ")
				elseif finished then "every player respawned"
				else "a respawn was still going after 10 s"
		)
	end,
}

local function readOptions(argument: any): (Options?, string?)
	if argument == nil then
		return {}, nil
	end
	if type(argument) ~= "table" then
		return nil, "the argument must be a table or nil"
	end
	for key in argument do
		if not OPTION_KEYS[key] then
			return nil, "unknown option " .. tostring(key) .. " (known: only, destructive, verbose)"
		end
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
		local list = argument.only
		if type(list) ~= "table" or #list == 0 then
			return nil, "only must be a non-empty list of id prefixes"
		end
		-- Every key must be an integer in 1..#list, which (with that many keys) means no gaps and no extras.
		local count = 0
		for key in list do
			if type(key) ~= "number" or key < 1 or key > #list or key % 1 ~= 0 then
				return nil, "only must be a plain list, without gaps or keys"
			end
			count += 1
		end
		if count ~= #list then
			return nil, "only must be a plain list, without gaps or keys"
		end
		local only: { string } = {}
		for _, prefix in list do
			if type(prefix) ~= "string" or #prefix == 0 then
				return nil, "only must hold non-empty strings"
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

-- Non-destructive tests first, in the order they are declared, then the destructive ones. Each destructive
-- test kicks a player, so the ones that need the most players go first: four players are then enough for all
-- four (S9-4f and S13-3 need two, S10-4e and S11-4f one), where the declared order needed five. Among equals
-- the later declared goes first: S9-4f aims its swing by the measured kick latency, so another kick (S13-3)
-- runs before it to measure that, and it is not left with the default.
local function queue(): { Fixture.Test }
	local ordered: { Fixture.Test } = {}
	local kicking: { Fixture.Test } = {}
	local declared: { [Fixture.Test]: number } = {}
	for _, suite in SUITES do
		for _, test in suite do
			if test.destructive == true then
				table.insert(kicking, test)
				declared[test] = #kicking
			else
				table.insert(ordered, test)
			end
		end
	end
	table.sort(kicking, function(a: Fixture.Test, b: Fixture.Test)
		if a.players ~= b.players then
			return a.players > b.players
		end
		return declared[a] > declared[b]
	end)
	return table.move(kicking, 1, #kicking, #ordered + 1, ordered)
end

-- The players a test uses and the rest. A destructive test uses the last ones, so the first stay for the next.
local function split(
	present: { Player },
	wanted: number,
	fromTheEnd: boolean
): ({ Player }, { Player })
	local used, rest = {}, {}
	for index, player in present do
		local isUsed = if fromTheEnd then index > #present - wanted else index <= wanted
		table.insert(if isUsed then used else rest, player)
	end
	return used, rest
end

local function shorten(message: string): string
	if #message > MESSAGE_LIMIT then
		return string.sub(message, 1, MESSAGE_LIMIT) .. "..."
	end
	return message
end

local function listed(lines: { string }): string
	local shown = {}
	for index = 1, math.min(#lines, MESSAGES_SHOWN) do
		table.insert(shown, shorten(lines[index]))
	end
	return table.concat(shown, " | ")
end

-- The error lines logged while the test ran, as two checks: one fails if any names project code, the other
-- is inconclusive if some name no project script (the engine logs errors of its own: a human classifies
-- them). Both are recorded whatever the other found, so neither hides the other.
local function recordLog(test: Fixture.Test, report: Report.Recorder, lines: { string })
	local project, other = {}, {}
	for _, line in lines do
		table.insert(if Report.isProjectError(line) then project else other, line)
	end
	report.record(
		test.id .. ".log_project",
		if #project > 0 then "failed" else "passed",
		if #project > 0
			then string.format(
				"%d error line(s) name project code, first: %s",
				#project,
				listed(project)
			)
			else "no error line names project code"
	)
	report.record(
		test.id .. ".log_other",
		if #other > 0 then "inconclusive" else "passed",
		if #other > 0
			then string.format(
				"%d error line(s) name no project script; classify them (project or Roblox) before trusting this run: %s",
				#other,
				listed(other)
			)
			else "no other error line"
	)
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
			"%-14s %s %s (%d of %d checks passed)",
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

-- Run the test body in its own thread and give up on it after TEST_TIMEOUT_SECONDS, so a yield that never
-- returns (a respawn that stalls) cannot hold the run, the log connection or the anchored characters.
local function runBounded(test: Fixture.Test, context: Fixture.Context): string?
	local failure: string? = nil
	local finished = false
	local thread = task.spawn(function()
		xpcall(test.run, function(err: any)
			failure = tostring(err)
		end, context)
		finished = true
	end)
	local deadline = os.clock() + TEST_TIMEOUT_SECONDS
	while not finished and os.clock() < deadline do
		task.wait(0.1)
	end
	if not finished then
		task.cancel(thread)
		return string.format(
			"the test did not finish within %d s and was cancelled",
			TEST_TIMEOUT_SECONDS
		)
	end
	return failure
end

-- Returns whether the test entered its fixture (and so may have changed anything).
local function runTest(
	test: Fixture.Test,
	options: Options,
	report: Report.Recorder,
	invoke: Fixture.Invoke,
	errors: { string },
	claimed: { upTo: number }
): boolean
	local first = #report.entries() + 1
	local present = sortedPlayers()
	local entered = false
	if Fixture.outstandingRespawns() > 0 then
		-- A respawn call of an earlier test never returned (that test was cancelled in the middle of it):
		-- it may replace a character at any moment, so nothing more is run and nothing is respawned.
		report.record(
			test.id,
			"skipped",
			"not run: a respawn call of an earlier test has not returned; restart the test server"
		)
	elseif test.destructive == true and options.destructive ~= true then
		report.record(test.id, "skipped", "it removes a player: pass destructive = true to run it")
	elseif #present < test.players then
		report.record(
			test.id,
			"skipped",
			string.format("needs %d player(s), %d present", test.players, #present)
		)
	else
		local problem = if test.players > 0 then Fixture.settle() else nil
		if problem then
			-- Nothing was changed yet: the test is reported as not run, not as passed.
			report.record(test.id .. ".settle", "inconclusive", "not run: " .. problem)
			local entries = report.entries()
			show(test, table.move(entries, first, #entries, 1, {}), options.verbose == true)
			return false
		end
		-- Whoever joined while the others settled is part of the roster now, and is parked like any other
		-- player the test does not use.
		present = sortedPlayers()
		if #present < test.players then
			report.record(
				test.id,
				"skipped",
				string.format(
					"needs %d player(s), %d present after settling",
					test.players,
					#present
				)
			)
			local entries = report.entries()
			show(test, table.move(entries, first, #entries, 1, {}), options.verbose == true)
			return false
		end
		entered = true
		say("running " .. test.id .. " " .. test.title)
		local used, rest = split(present, test.players, test.destructive == true)
		if test.players == 0 then
			rest = {} -- a test that uses nobody has nobody to park
		end
		local context, finish = Fixture.begin(test, report, invoke, used, rest)
		-- finish runs whatever happened above: an error, a cancelled test, a thrown failure of the watchdog.
		local failure: string? = nil
		xpcall(function()
			failure = runBounded(test, context)
		end, function(err: any)
			failure = tostring(err)
		end)
		xpcall(finish, function(err: any)
			report.record(test.id .. ".finish", "failed", shorten(tostring(err)))
		end)
		if failure then
			report.record(test.id .. ".error", "failed", shorten(failure))
		end
		task.wait(LOG_SETTLE_SECONDS)
		-- The error lines since the last test ended, so none falls between two tests unseen.
		recordLog(test, report, table.move(errors, claimed.upTo + 1, #errors, 1, {}))
		claimed.upTo = #errors
	end
	local entries = report.entries()
	show(test, table.move(entries, first, #entries, 1, {}), options.verbose == true)
	return entered
end

local function execute(options: Options, invoke: Fixture.Invoke, errors: { string }): string
	local report = Report.new()
	local claimed = { upTo = 0 }
	local selected: { Fixture.Test } = {}
	for _, test in queue() do
		if Report.matches(test.id, options.only) then
			table.insert(selected, test)
		end
	end
	local entered = false
	for _, test in selected do
		if runTest(test, options, report, invoke, errors, claimed) then
			entered = true
		end
	end
	-- Only a run that touched a player leaves anything to put back.
	if entered then
		table.insert(selected, restore)
		runTest(restore, options, report, invoke, errors, claimed)
	end

	local summary = report.summary(#selected)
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
	if Fixture.outstandingRespawns() > 0 then
		return "SELFTEST refused: a respawn from an earlier run has not returned (the engine call hung or its test was cancelled); restart the test server"
	end
	local options, problem = readOptions(argument)
	if not options then
		return "SELFTEST refused: " .. tostring(problem)
	end
	if options.only then
		-- A prefix that selects nothing is a typo; a run must not go ahead as if it meant something else.
		local all = queue()
		for _, prefix in options.only do
			local found = false
			for _, test in all do
				if Report.matches(test.id, { prefix }) then
					found = true
					break
				end
			end
			if not found then
				return "SELFTEST refused: no test id starts with " .. prefix
			end
		end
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
	invoke("style", "", "duo") -- S7 to S14 were written for Ember Burst and Tidal Pulse
	-- A training dummy is a fighter every hit and wave can reach: the checks written for players alone run without
	-- one. The S18 checks make their own and remove them.
	invoke("dummyclear", "")
	local ok, result = pcall(execute, options, invoke, errors)
	invoke("style", "", "inferno_brawler")
	connection:Disconnect()
	running = false
	if not ok then
		say("aborted: " .. tostring(result))
		return "SELFTEST aborted: " .. tostring(result)
	end
	return result
end

return SelfTest
