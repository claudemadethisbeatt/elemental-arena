--!strict
-- Lets Studio breathe during a long build: yields for a frame whenever a slice of work has run long enough, so
-- the script never hits the execution time limit and the window stays responsive.

local Pace = {}

local SLICE = 0.12
local last = os.clock()

function Pace.breathe()
	if os.clock() - last > SLICE then
		task.wait()
		last = os.clock()
	end
end

return Pace
