--!strict
--[[
	Setup and guaranteed cleanup for the Studio self-test (src/server/SelfTest). Studio only.

	Every test gets a Context. A test never creates an instance, connection or anchored character that the
	Context does not know about, so `finish` can undo all of it however the test ended (it ran out, a check
	failed, it raised an error or the runner cancelled it). Isolation between tests comes from two things:
	`fresh` respawns the players a test uses (100 health, no state, no cooldown, no combo, unanchored), and
	the players a test does not use are parked, anchored, far from the measurement area, and put back after.

	Checks are buffered and handed to the report by `finish`. If a player the test uses left without the test
	asking for it, whatever the test saw about that player cannot be trusted: its checks are then recorded as
	inconclusive, never as passes.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Report = require(script.Parent.Report)

-- Temporary: how long a respawn may take before the test is abandoned (it normally takes under 4 s).
local RESPAWN_TIMEOUT = 10
-- Temporary: the engine's own limit for a kicked player to be removed is not documented; give it this long.
local LEAVE_TIMEOUT = 3
-- Temporary: how long a player who died (or has no character yet) gets to come back before a test, and how
-- long everything stays quiet after, so that no automatic respawn lands in the middle of the next test.
local SETTLE_TIMEOUT = 15
local SETTLE_QUIET = 0.4
local SETTLE_GRACE = 1.5
-- How long Studio takes to remove a kicked player, measured (S9-4f and S10-4e of the first run: +1.03 s,
-- twice). Updated by every kick of the run.
local DEFAULT_KICK_LATENCY = 1.03
-- Where a player who is not part of a test waits, anchored: far from the arena, above the void's kill height.
local PARKING_ORIGIN = Vector3.new(4000, 300, 4000)
local PARKING_SPACING = 60

-- The Studio-only hook of Server/Combat: (command, player name, argument) -> result.
export type Invoke = (command: string, playerName: string, argument: any?) -> any

export type Context = {
	-- The command hook of Server/Combat, the same entry point the manual scripts use.
	invoke: Invoke,
	-- The players this test uses, sorted by name. A test with `players = 2` gets two. A destructive test gets
	-- the LAST ones, so the first players stay for the tests that follow; the last of them is the one it removes.
	players: { Player },
	-- Record one check of this test under the id "<test id>.<sub>".
	check: (sub: string, ok: boolean, detail: string) -> (),
	expect: (sub: string, got: any, expected: any) -> (),
	-- The check ran but could not test what it is for: not a pass, not a failure.
	inconclusive: (sub: string, why: string) -> (),
	-- Respawn a player and return the new character, anchored on request.
	fresh: (player: Player, anchored: boolean) -> Model,
	-- Respawn the first two players anchored; the second stands 4 studs in front of the first. `turn` is how many
	-- degrees the second has turned away from facing the first (nil: it keeps the first player's orientation).
	duel: (turn: number?) -> (Model, Model),
	root: (character: Model) -> BasePart,
	-- An anchored part in the Workspace, destroyed when the test ends.
	wall: (cframe: CFrame, size: Vector3) -> Part,
	-- A connection that is disconnected when the test ends. Register one the moment it is made.
	track: (connection: RBXScriptConnection) -> (),
	-- Run when the test ends, last registered first.
	defer: (cleanup: () -> ()) -> (),
	waitUntil: (condition: () -> boolean, timeout: number) -> boolean,
	-- Kick a player and wait for the server to remove it: the time it was removed, or nil if it was not. The
	-- departure is expected, so it does not invalidate the test.
	leave: (player: Player) -> number?,
	-- How long Studio takes to remove a kicked player: the default, then the last one measured. A test that
	-- needs something to happen while the kick takes effect schedules it by this (see `after`).
	kickLatency: () -> number,
	-- When the last `leave` of this test called Kick (os.clock time).
	kickedAt: () -> number,
	-- Run an action after this many seconds, on its own thread; cancelled if the test ends first.
	after: (seconds: number, action: () -> ()) -> (),
}

export type Test = {
	id: string,
	title: string,
	-- How many players the test needs; fewer present and the test is skipped, not passed.
	players: number,
	-- Removes a player from the server: only runs when asked for, and after every other test.
	destructive: boolean?,
	-- False for a test whose checks are about server state only (no positions, no hits, nobody in the way):
	-- the players it does not use are then left alone. Default true.
	spatial: boolean?,
	run: (ctx: Context) -> (),
}

type Pending = { sub: string, status: Report.Status, detail: string }
type Parked = { character: Model, root: BasePart, pivot: CFrame, anchored: boolean }

local Fixture = {}

-- Respawn calls that have not returned yet. A call whose thread was cancelled never returns, and the
-- engine gives no signal when it is really done, so a run that finds one outstanding refuses to start.
local outstanding = 0
local kickLatency = DEFAULT_KICK_LATENCY

function Fixture.outstandingRespawns(): number
	return outstanding
end

-- Respawn a player with the engine's asynchronous call; the error message if it raised, else nil.
function Fixture.respawn(player: Player): string?
	outstanding += 1
	local failure: string? = nil
	xpcall(player.LoadCharacterAsync, function(err: any)
		failure = tostring(err)
	end, player)
	outstanding -= 1
	return failure
end

local function rootOf(character: Model): BasePart
	local root = character:FindFirstChild("HumanoidRootPart")
	assert(root and root:IsA("BasePart"), "character has no HumanoidRootPart")
	return root
end

local function waitUntil(condition: () -> boolean, timeout: number): boolean
	local deadline = os.clock() + timeout
	while not condition() do
		if os.clock() > deadline then
			return false
		end
		task.wait()
	end
	return true
end

-- Before a test: every player in the server has a living character with its combat state published, and
-- none is waiting to respawn (the engine respawns a dead player on its own after a few seconds, which would
-- otherwise land in the middle of the next test). All of them must stay that way, with the same characters,
-- for SETTLE_QUIET seconds, within SETTLE_TIMEOUT seconds in all. A player with no character at all (one a
-- test destroyed: the engine only respawns a player whose character died, not one whose character was
-- destroyed) is respawned once, after SETTLE_GRACE seconds so that a load already under way is not doubled.
-- Returns what is wrong, or nil.
function Fixture.settle(): string?
	local deadline = os.clock() + SETTLE_TIMEOUT
	local quietSince: number? = nil
	local seen: { [Player]: Model } = {}
	local missingSince: { [Player]: number } = {}
	local respawned: { [Player]: boolean } = {}
	local respawnFailure: string? = nil
	local waitingFor = ""
	while os.clock() < deadline do
		if respawnFailure then
			return respawnFailure
		end
		local players = Players:GetPlayers() -- looked up again every time: players come and go
		local ready = true
		local changed = false
		waitingFor = ""
		for known in seen do
			if known.Parent ~= Players then
				seen[known] = nil
				changed = true
			end
		end
		for _, player in players do
			local character = player.Character
			local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
			if character == nil or character.Parent == nil then
				local since = missingSince[player] or os.clock()
				missingSince[player] = since
				if os.clock() - since >= SETTLE_GRACE and not respawned[player] then
					respawned[player] = true
					-- On its own thread: a load that stalls must not stall the poll or outlive its deadline
					-- unseen (Fixture.respawn counts it as outstanding, and the runner then runs nothing more).
					task.spawn(function()
						local failure = Fixture.respawn(player)
						if failure then
							respawnFailure = "could not respawn " .. player.Name .. ": " .. failure
						end
					end)
				end
			else
				missingSince[player] = nil
			end
			if
				character == nil
				or character.Parent == nil
				or humanoid == nil
				or humanoid.Health <= 0
				or character:GetAttribute("CombatHealth") == nil
			then
				ready = false
				waitingFor ..= (if waitingFor == "" then "" else ", ") .. player.Name
			elseif seen[player] ~= character then
				seen[player] = character
				changed = true
			end
		end
		if not ready or changed or outstanding > 0 then -- a respawn call still running is not settled
			quietSince = nil
		else
			local since = quietSince or os.clock()
			quietSince = since
			if os.clock() - since >= SETTLE_QUIET then
				return nil
			end
		end
		task.wait(0.05)
	end
	return string.format(
		"no stable living characters within %d s (waiting for: %s)",
		SETTLE_TIMEOUT,
		if waitingFor == "" then "none stable for the quiet interval" else waitingFor
	)
end

local function fresh(player: Player, anchored: boolean): Model
	local old = player.Character
	local failure = Fixture.respawn(player)
	assert(failure == nil, "respawn failed for " .. player.Name .. ": " .. tostring(failure))
	local character: Model? = nil
	waitUntil(function()
		local candidate = player.Character
		if candidate and candidate ~= old and candidate:GetAttribute("CombatHealth") ~= nil then
			character = candidate
			return true
		end
		return false
	end, RESPAWN_TIMEOUT)
	assert(character, "respawn timed out for " .. player.Name)
	if anchored then
		rootOf(character).Anchored = true
	end
	return character
end

-- Make the Context of one test. `participants` are the players it uses and `others` every other player
-- in the server. Nothing in here raises: a step that fails is remembered and recorded as a failed
-- `.setup` or `.cleanup` check, and `finish` (which the caller always calls) undoes everything that was
-- done, however far setup got, and never raises either.
function Fixture.begin(
	test: Test,
	report: Report.Recorder,
	invoke: Invoke,
	participants: { Player },
	others: { Player }
): (Context, () -> ())
	local cleanups: { () -> () } = {}
	local pending: { Pending } = {}
	local parked: { Parked } = {}
	local departed: { string } = {}
	local disturbed: { string } = {}
	local setupErrors: { string } = {}
	local expectedToLeave: { [Player]: boolean } = {}
	local isParticipant: { [Player]: boolean } = {}
	local slot = 0
	local finished = false
	local lastKick = 0
	for _, player in participants do
		isParticipant[player] = true
	end
	-- No sky-drop while a test runs: a diving or landing fighter is protected and may not act.
	local skyDrop = workspace:GetAttribute("SkyDropEnabled")
	workspace:SetAttribute("SkyDropEnabled", false)

	local function defer(cleanup: () -> ())
		table.insert(cleanups, cleanup)
	end

	local function record(sub: string, status: Report.Status, detail: string)
		table.insert(pending, { sub = sub, status = status, detail = detail })
	end

	local function guarded(label: string, step: () -> ())
		xpcall(step, function(err: any)
			table.insert(setupErrors, label .. ": " .. tostring(err))
		end)
	end

	-- The entry is registered before the character is changed, so `finish` puts it back even if the
	-- next line fails.
	local function park(character: Model)
		local root = character:FindFirstChild("HumanoidRootPart")
		if not (root and root:IsA("BasePart")) then
			return
		end
		slot += 1
		table.insert(parked, {
			character = character,
			root = root,
			pivot = character:GetPivot(),
			anchored = root.Anchored,
		})
		root.Anchored = true
		character:PivotTo(CFrame.new(PARKING_ORIGIN + Vector3.new(PARKING_SPACING * slot, 0, 0)))
	end

	-- A player who is not part of this test waits out of the way for as long as the test lasts, also if
	-- they respawn (a new character appears at the spawn, where a test may be measuring) or arrive late.
	-- The new character is parked as soon as it has a root part, and the disturbance is recorded: the
	-- first moments of that character were not isolated, so the test cannot be trusted.
	local handled: { [Model]: boolean } = {}
	local function handle(player: Player, character: Model)
		if handled[character] then
			return
		end
		handled[character] = true
		if character:FindFirstChild("HumanoidRootPart") then
			guarded("park " .. player.Name, function()
				park(character)
			end)
			return
		end
		-- Still loading: park it the moment its root part exists, however long that takes. The wait is
		-- cancelled when the test ends.
		local worker = task.spawn(function()
			local root = character:WaitForChild("HumanoidRootPart")
			if root and not finished and player.Character == character then
				guarded("park " .. player.Name, function()
					park(character)
				end)
			end
		end)
		defer(function()
			pcall(task.cancel, worker)
		end)
	end

	local function watchBystander(player: Player)
		local connection = player.CharacterAdded:Connect(function(character: Model)
			table.insert(disturbed, player.Name .. " got a new character during the test")
			handle(player, character)
		end)
		defer(function()
			connection:Disconnect()
		end)
		local existing = player.Character
		if existing then
			if not existing:FindFirstChild("HumanoidRootPart") then
				table.insert(disturbed, player.Name .. " was still loading at the start")
			end
			handle(player, existing)
		end
	end

	if test.spatial ~= false then
		for _, player in others do
			guarded("watch " .. player.Name, function()
				watchBystander(player)
			end)
		end
		guarded("arrivals", function()
			local connection = Players.PlayerAdded:Connect(function(player: Player)
				table.insert(disturbed, player.Name .. " joined during the test")
				guarded("watch " .. player.Name, function()
					watchBystander(player)
				end)
			end)
			defer(function()
				connection:Disconnect()
			end)
		end)
	end

	-- A participant who leaves without the test asking invalidates what the test saw.
	guarded("departures", function()
		local watch = Players.PlayerRemoving:Connect(function(leaving: Player)
			if isParticipant[leaving] and not expectedToLeave[leaving] then
				table.insert(departed, leaving.Name)
			end
		end)
		defer(function()
			watch:Disconnect()
		end)
	end)

	local context: Context = {
		invoke = invoke,
		players = participants,
		check = function(sub: string, ok: boolean, detail: string)
			record(sub, if ok then "passed" else "failed", detail)
		end,
		expect = function(sub: string, got: any, expected: any)
			local detail = string.format("expected %s, got %s", tostring(expected), tostring(got))
			record(sub, if got == expected then "passed" else "failed", detail)
		end,
		inconclusive = function(sub: string, why: string)
			record(sub, "inconclusive", why)
		end,
		fresh = fresh,
		duel = function(turn: number?): (Model, Model)
			local attacker, target = fresh(participants[1], true), fresh(participants[2], true)
			task.wait(0.5)
			local facing = if turn
				then CFrame.Angles(0, math.pi + math.rad(turn), 0)
				else CFrame.identity
			target:PivotTo(attacker:GetPivot() * CFrame.new(0, 0, -4) * facing)
			task.wait(0.4)
			return attacker, target
		end,
		root = rootOf,
		wall = function(cframe: CFrame, size: Vector3): Part
			local part = Instance.new("Part")
			part.Anchored = true
			part.Size = size
			part.CFrame = cframe
			part.Parent = Workspace
			defer(function()
				part:Destroy()
			end)
			return part
		end,
		track = function(connection: RBXScriptConnection)
			defer(function()
				connection:Disconnect()
			end)
		end,
		defer = defer,
		waitUntil = waitUntil,
		leave = function(player: Player): number?
			expectedToLeave[player] = true
			local removal: { at: number? } = { at = nil }
			lastKick = os.clock()
			local connection = Players.PlayerRemoving:Connect(function(leaving: Player)
				if leaving == player then
					removal.at = os.clock()
				end
			end)
			defer(function()
				connection:Disconnect()
			end)
			player:Kick("self-test " .. test.id .. ": leave test")
			waitUntil(function()
				return removal.at ~= nil
			end, LEAVE_TIMEOUT)
			connection:Disconnect()
			local removedAt = removal.at
			if removedAt then
				kickLatency = removedAt - lastKick
			end
			return removedAt
		end,
		kickLatency = function(): number
			return kickLatency
		end,
		kickedAt = function(): number
			return lastKick
		end,
		after = function(seconds: number, action: () -> ())
			local worker = task.delay(seconds, action)
			defer(function()
				pcall(task.cancel, worker)
			end)
		end,
	}

	local function finish()
		if finished then
			return
		end
		finished = true
		workspace:SetAttribute("SkyDropEnabled", skyDrop)
		local firstError: string? = nil
		local function note(err: any)
			if firstError == nil then
				firstError = tostring(err)
			end
		end
		for index = #cleanups, 1, -1 do
			xpcall(cleanups[index], note)
		end
		table.clear(cleanups)
		-- Everyone goes back to where and how they were, or stands free if the test used them. Each is its
		-- own step, so one that fails does not leave the others anchored.
		for _, entry in parked do
			xpcall(function()
				if entry.character.Parent then
					entry.character:PivotTo(entry.pivot)
				end
			end, note)
			xpcall(function()
				if entry.root.Parent then
					entry.root.Anchored = entry.anchored
				end
			end, note)
		end
		for _, player in participants do
			xpcall(function()
				local character = player.Character
				if player.Parent == Players and character then
					local root = character:FindFirstChild("HumanoidRootPart")
					if root and root:IsA("BasePart") then
						root.Anchored = false
					end
				end
			end, note)
		end

		-- What the test measured cannot be trusted if a participant left unasked, a bystander was in the
		-- arena, or isolation could not be set up: none of its checks is then a pass.
		local gone = #departed > 0
		local reason: string? = nil
		if gone then
			reason = "a player of this test left without being asked to ("
				.. table.concat(departed, ", ")
				.. ")"
		elseif #disturbed > 0 then
			reason = "a player outside this test appeared in the arena ("
				.. table.concat(disturbed, ", ")
				.. ")"
		elseif #setupErrors > 0 then
			reason = "setup failed (" .. table.concat(setupErrors, " | ") .. ")"
		end
		for _, entry in pending do
			local status: Report.Status = entry.status
			local detail = entry.detail
			if reason then
				status = "inconclusive"
				detail = reason .. ", so this cannot be trusted: " .. detail
			end
			report.record(test.id .. "." .. entry.sub, status, detail)
		end
		if gone then
			report.record(
				test.id .. ".participants",
				"inconclusive",
				"left unexpectedly: " .. table.concat(departed, ", ")
			)
		end
		if #disturbed > 0 then
			report.record(
				test.id .. ".isolation",
				"inconclusive",
				"a player who is not part of this test appeared or respawned: "
					.. table.concat(disturbed, ", ")
					.. "; they may not have been isolated from the first moment"
			)
		end
		if #setupErrors > 0 then
			report.record(test.id .. ".setup", "failed", table.concat(setupErrors, " | "))
		end
		if firstError then
			report.record(test.id .. ".cleanup", "failed", firstError)
		end
	end

	return context, finish
end

return Fixture
