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

-- `action` is an ActionRequest action name from Shared/Net/Contract. `aim` is the world direction the
-- player is moving or aiming in, for a Dash; the server normalizes it and falls back to the character's
-- facing when there is none.
function Requests.send(action: string, aim: Vector3?)
	local event = assert(remote, "Requests.start was not called")
	seq += 1
	if aim then
		event:FireServer({ action = action, seq = seq, dx = aim.X, dz = aim.Z })
	else
		event:FireServer({ action = action, seq = seq })
	end
end

return Requests
