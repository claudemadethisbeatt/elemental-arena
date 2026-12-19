--!strict
--[[
	Setup and guaranteed cleanup for the Studio self-test (src/server/SelfTest). Studio only.

	Every test gets a Context. A test never creates an instance, connection or anchored character that the
	Context does not know about, so `finish` can undo all of it however the test ended (it ran out, a check
	failed or it raised an error). Isolation between tests comes from `fresh`: each test respawns the players
	it uses, which gives 100 health, no state, no cooldown, no combo and an unanchored character.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Report = require(script.Parent.Report)

-- Temporary: how long a respawn may take before the test is abandoned (it normally takes under 4 s).
local RESPAWN_TIMEOUT = 10
-- Temporary: the engine's own limit for a kicked player to be removed is not documented; give it this long.
local LEAVE_TIMEOUT = 3

-- The Studio-only hook of Server/Combat: (command, player name, argument) -> result.
export type Invoke = (command: string, playerName: string, argument: any?) -> any

export type Context = {
	-- The command hook of Server/Combat, the same entry point the manual scripts use.
	invoke: Invoke,
	-- The players present when the test started, sorted by name.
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
	-- A connection that is disconnected when the test ends.
	track: (connection: RBXScriptConnection) -> (),
	-- Run when the test ends, last registered first.
	defer: (cleanup: () -> ()) -> (),
	waitUntil: (condition: () -> boolean, timeout: number) -> boolean,
	-- Kick a player and wait for the server to remove it: the time it was removed, or nil if it was not.
	leave: (player: Player) -> number?,
}

export type Test = {
	id: string,
	title: string,
	-- How many players the test needs; fewer present and the test is skipped, not passed.
	players: number,
	-- Removes a player from the server: only runs when asked for, and after every other test.
	destructive: boolean?,
	run: (ctx: Context) -> (),
}

local Fixture = {}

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

local function fresh(player: Player, anchored: boolean): Model
	local old = player.Character
	player:LoadCharacterAsync()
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

-- Make the Context of one test. `finish` undoes everything the test did through it and never raises.
function Fixture.begin(
	test: Test,
	report: Report.Recorder,
	invoke: Invoke,
	players: { Player }
): (Context, () -> ())
	local cleanups: { () -> () } = {}

	local function defer(cleanup: () -> ())
		table.insert(cleanups, cleanup)
	end

	local function record(sub: string, status: Report.Status, detail: string)
		report.record(test.id .. "." .. sub, status, detail)
	end

	local context: Context = {
		invoke = invoke,
		players = players,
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
			local attacker, target = fresh(players[1], true), fresh(players[2], true)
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
			local removal: { at: number? } = { at = nil }
			local connection = Players.PlayerRemoving:Connect(function(leaving: Player)
				if leaving == player then
					removal.at = os.clock()
				end
			end)
			player:Kick("self-test " .. test.id .. ": leave test")
			waitUntil(function()
				return removal.at ~= nil
			end, LEAVE_TIMEOUT)
			connection:Disconnect()
			return removal.at
		end,
	}

	local function finish()
		local firstError: string? = nil
		for index = #cleanups, 1, -1 do
			xpcall(cleanups[index], function(err: any)
				if firstError == nil then
					firstError = tostring(err)
				end
			end)
		end
		table.clear(cleanups)
		-- Players who stayed are left standing free, whatever the test did to them.
		for _, player in players do
			local character = player.Character
			if player.Parent == Players and character then
				local root = character:FindFirstChild("HumanoidRootPart")
				if root and root:IsA("BasePart") then
					root.Anchored = false
				end
			end
		end
		if firstError then
			record("cleanup", "failed", firstError)
		end
	end

	return context, finish
end

return Fixture
