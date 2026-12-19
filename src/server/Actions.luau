--!strict
--[[
	Turns an accepted ActionRequest into combat execution. Network.luau already rate limited and
	validated the payload; this module adds the two server-side checks the payload cannot carry:

	1. Sequence (Shared.Net.Sequence): drop duplicates, replays and late requests.
	2. Dispatch: hand the player and the request to the executor registered for the action. An executor decides
	   against the fighter's authoritative state whether the action may run (alive, state, cooldown),
	   and returns whether it did. The request carries only intent; nothing in it is trusted.

	A request that fails a step is dropped without a reply, like every other drop in the pipeline.
	In Studio only, outcomes are counted in attributes on the ActionRequest RemoteEvent (Stale,
	NoExecutor, Refused, Executed) so docs/STUDIO_TEST_PLAN.md can observe them. Live servers skip
	this, because every attribute write would replicate to every client.

	Sequence state is per player and lives as long as the player is in the server: the client's
	counter does too, so a respawn changes neither. It is removed on PlayerRemoving.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Contract = require(ReplicatedStorage.Shared.Net.Contract)
local Network = require(script.Parent.Network)
local Sequence = require(ReplicatedStorage.Shared.Net.Sequence)

-- `payload` is the validated request: an action that needs more than the player (a dash's direction)
-- reads it from there, and treats it as a hint, never as a fact.
export type Executor = (player: Player, payload: Contract.ActionPayload) -> boolean

-- Temporary: a player whose request counter is behind (a bug) is accepted again after this long
-- without an accepted request. See Shared/Net/Sequence.
local RESYNC_SECONDS = 30

local Actions = {}

local executors: { [string]: Executor } = {}
local gate = Sequence.new(RESYNC_SECONDS)
local started = false

-- Register the one executor for an ActionRequest action. Each combat task calls this at startup.
function Actions.register(action: string, executor: Executor)
	assert(Contract.ACTIONS[action], "not a Contract action: " .. action)
	assert(executors[action] == nil, "action already has an executor: " .. action)
	executors[action] = executor
end

function Actions.start()
	assert(not started, "Actions.start was already called")
	started = true
	Network.handle("ActionRequest", function(player: Player, payload: any)
		if not gate.accept(player, payload.seq, os.clock()) then
			Network.count("ActionRequest", "Stale")
			return
		end
		local executor = executors[payload.action]
		if not executor then
			Network.count("ActionRequest", "NoExecutor")
			return
		end
		Network.count("ActionRequest", if executor(player, payload) then "Executed" else "Refused")
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		gate.forget(player)
	end)
end

return Actions
