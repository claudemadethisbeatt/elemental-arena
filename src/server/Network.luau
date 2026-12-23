--!strict
--[[
	Creates the remotes declared in Shared.Net.Contract and guards every client-to-server request:
	rate limit -> validate -> handler. A request that fails any step is dropped without a reply,
	so a misbehaving client learns nothing and cannot make the server do work.
	Handlers receive only validated payloads; they must still check the payload against the
	player's authoritative server state (alive, current CombatState, cooldowns). Actions.luau is the
	handler of ActionRequest.
	In Studio only, each RemoteEvent counts outcomes in attributes (Accepted, Throttled, Invalid,
	Unhandled) so docs/STUDIO_TEST_PLAN.md S6 can observe the pipeline. Live servers skip this,
	because every attribute write would replicate to every client.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Contract = require(ReplicatedStorage.Shared.Net.Contract)
local RateLimiter = require(ReplicatedStorage.Shared.Net.RateLimiter)

export type Handler = (player: Player, payload: any) -> ()

local Network = {}

local handlers: { [string]: Handler } = {}
local events: { [string]: RemoteEvent } = {}
local limiters: { RateLimiter.RateLimiter } = {}

local COUNT_OUTCOMES = RunService:IsStudio()

local function count(event: RemoteEvent, outcome: string)
	if COUNT_OUTCOMES then
		event:SetAttribute(outcome, (event:GetAttribute(outcome) or 0) :: number + 1)
	end
end

-- Handlers record their own outcomes the same way (Studio only), for example Actions.
function Network.count(name: string, outcome: string)
	count(Network.event(name), outcome)
end

-- Register the one handler for a client-to-server remote. Phase 1 combat calls this.
function Network.handle(name: string, handler: Handler)
	local remote = Contract.remotes[name]
	assert(
		remote and remote.direction == "ClientToServer",
		"not a client-to-server remote: " .. name
	)
	assert(handlers[name] == nil, "remote already has a handler: " .. name)
	handlers[name] = handler
end

-- Send a payload to every client on a server-to-client remote. Fire and forget; clients cannot answer.
function Network.broadcast(name: string, payload: any)
	local remote = Contract.remotes[name]
	assert(
		remote and remote.direction == "ServerToClient",
		"not a server-to-client remote: " .. name
	)
	local event = Network.event(name)
	count(event, "Sent")
	event:FireAllClients(payload)
end

-- Send a payload to one client.
function Network.send(name: string, player: Player, payload: any)
	local remote = Contract.remotes[name]
	assert(
		remote and remote.direction == "ServerToClient",
		"not a server-to-client remote: " .. name
	)
	Network.event(name):FireClient(player, payload)
end

function Network.event(name: string): RemoteEvent
	return assert(events[name], "unknown remote: " .. name)
end

function Network.start()
	assert(
		ReplicatedStorage:FindFirstChild("Remotes") == nil,
		"ReplicatedStorage.Remotes already exists"
	)
	local folder = Instance.new("Folder")
	folder.Name = "Remotes"

	for name, remote in Contract.remotes do
		local event = Instance.new("RemoteEvent")
		event.Name = name
		event.Parent = folder
		events[name] = event

		if remote.direction == "ClientToServer" then
			local validate = assert(remote.validate, name .. " needs a validator")
			-- assert returns its message too, so unpack into locals before calling new().
			local perSecond = assert(remote.perSecond, name .. " needs perSecond")
			local burst = assert(remote.burst, name .. " needs burst")
			local limiter = RateLimiter.new(perSecond, burst)
			table.insert(limiters, limiter)
			event.OnServerEvent:Connect(function(player: Player, payload: unknown)
				if not limiter.take(player, os.clock()) then
					count(event, "Throttled")
					return
				end
				if not validate(payload) then
					count(event, "Invalid")
					return
				end
				local handler = handlers[name]
				if not handler then
					count(event, "Unhandled")
					return
				end
				count(event, "Accepted")
				handler(player, payload)
			end)
		end
	end

	Players.PlayerRemoving:Connect(function(player)
		for _, limiter in limiters do
			limiter.forget(player)
		end
	end)

	-- Parent last so no server code sees a half-built folder. Replication to clients is NOT atomic:
	-- a client can see the folder before its children, so clients WaitForChild each remote.
	folder.Parent = ReplicatedStorage
end

return Network
