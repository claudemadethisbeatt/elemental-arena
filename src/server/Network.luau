--!strict
--[[
	Creates the remotes declared in Shared.Net.Contract and guards every client-to-server request:
	rate limit -> validate -> handler. A request that fails any step is dropped without a reply,
	so a misbehaving client learns nothing and cannot make the server do work.
	Handlers receive only validated payloads; they must still check the payload against the
	player's authoritative server state (alive, current CombatState, cooldowns).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Contract = require(ReplicatedStorage.Shared.Net.Contract)
local RateLimiter = require(ReplicatedStorage.Shared.Net.RateLimiter)

export type Handler = (player: Player, payload: any) -> ()

local Network = {}

local handlers: { [string]: Handler } = {}
local events: { [string]: RemoteEvent } = {}
local limiters: { RateLimiter.RateLimiter } = {}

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
				if not limiter.take(player, os.clock()) or not validate(payload) then
					return
				end
				local handler = handlers[name]
				if handler then
					handler(player, payload)
				end
			end)
		end
	end

	Players.PlayerRemoving:Connect(function(player)
		for _, limiter in limiters do
			limiter.forget(player)
		end
	end)

	-- Parent last so clients never see a half-built folder.
	folder.Parent = ReplicatedStorage
end

return Network
