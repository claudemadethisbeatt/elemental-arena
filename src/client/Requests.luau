--!strict
--[[
	The client half of the request layer: numbers every ActionRequest and sends it. It sends intent
	only, never a result: the server decides whether the action happens.

	The counter starts at 1 when the client script starts and never goes back, so the server's
	sequence gate (Shared/Net/Sequence) sees strictly increasing numbers. It lives as long as the
	script, which is as long as the player is in the server, and a respawn does not reset it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Contract = require(ReplicatedStorage.Shared.Net.Contract)

local Requests = {}

local remote: RemoteEvent? = nil
local seq = 0

function Requests.start(actionRequest: RemoteEvent)
	assert(remote == nil, "Requests.start was already called")
	remote = actionRequest
end

-- `action` is an ActionRequest action name from Shared/Net/Contract. `aim` is the world direction the
-- player is moving or aiming in, for a Dash or an Ability; the server normalizes it and falls back to the
-- character's facing when there is none. `slot` is the ability slot, for an Ability only.
function Requests.send(action: string, aim: Vector3?, slot: number?)
	local event = assert(remote, "Requests.start was not called")
	seq += 1
	local payload: { [string]: any } = { action = action, seq = seq, slot = slot }
	if aim then
		payload.dx, payload.dz = aim.X, aim.Z
	end
	event:FireServer(payload)
end

-- Every other client-to-server request declared in Net/Contract (SkyDropRequest, DropBlastRequest,
-- StudioDebugRequest). They carry no sequence number: each has its own validator and rate limit on the
-- server. A remote that is not there (a Studio-only request on a live server, a switched-off feature) is
-- skipped quietly; returns whether it was sent.
function Requests.fire(name: string, payload: { [string]: any }?): boolean
	local declared = Contract.remotes[name]
	assert(
		declared and declared.direction == "ClientToServer" and name ~= "ActionRequest",
		"not a request declared in Net/Contract: " .. name
	)
	local folder = assert(remote, "Requests.start was not called").Parent
	local event = folder and folder:FindFirstChild(name)
	if event and event:IsA("RemoteEvent") then
		event:FireServer(payload or {})
		return true
	end
	return false
end

return Requests
