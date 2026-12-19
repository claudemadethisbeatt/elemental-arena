--!strict
--[[
	The client half of the request layer: numbers every ActionRequest and sends it. It sends intent
	only, never a result: the server decides whether the action happens.

	The counter starts at 1 when the client script starts and never goes back, so the server's
	sequence gate (Shared/Net/Sequence) sees strictly increasing numbers. It lives as long as the
	script, which is as long as the player is in the server, and a respawn does not reset it.
]]

local Requests = {}

local remote: RemoteEvent? = nil
local seq = 0

function Requests.start(actionRequest: RemoteEvent)
	assert(remote == nil, "Requests.start was already called")
	remote = actionRequest
end

-- `action` is an ActionRequest action name from Shared/Net/Contract.
function Requests.send(action: string)
	local event = assert(remote, "Requests.start was not called")
	seq += 1
	event:FireServer({ action = action, seq = seq })
end

return Requests
