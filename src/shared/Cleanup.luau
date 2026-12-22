--!strict
--[[
	One owner for things that must end together: connections, instances, threads, functions, and tables with a
	`destroy`/`stop` of their own. `add` hands the thing back, `clean` ends everything, newest first, and may be called again.
	Something added after `clean` belongs to the next round, so a system can stop and start.
]]

export type Cleanup = {
	add: <T>(thing: T) -> T,
	clean: () -> (),
	count: () -> number,
}

local Cleanup = {}

local function finish(thing: any)
	local kind = typeof(thing)
	if kind == "function" then
		thing()
	elseif kind == "RBXScriptConnection" then
		thing:Disconnect()
	elseif kind == "Instance" then
		thing:Destroy()
	elseif kind == "thread" then
		if thing ~= coroutine.running() then
			pcall(task.cancel, thing) -- one that has already ended refuses
		end
	elseif kind == "table" then
		if type(thing.Disconnect) == "function" then
			thing:Disconnect()
		elseif type(thing.Destroy) == "function" then
			thing:Destroy()
		end
	end
end

function Cleanup.new(): Cleanup
	local things: { any } = {}
	return {
		add = function(thing)
			table.insert(things, thing)
			return thing
		end,
		clean = function()
			local ending = things
			things = {}
			for i = #ending, 1, -1 do
				finish(ending[i])
			end
		end,
		count = function()
			return #things
		end,
	}
end

return table.freeze(Cleanup)
