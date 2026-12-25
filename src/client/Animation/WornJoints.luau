--!strict
--[[
	The joints of what is worn (Cosmetics/Dresser), kept here with every other joint. A piece hangs on its limb by exactly one.
	What lies still is welded, and the weld is written once. What moves is on a Motor6D and moves by its Transform alone:
	rewriting the offset of a weld every frame would have the physics put the whole body together anew each time, which shows
	as a tremble.
]]

local WornJoints = {}

-- Hangs `part` on `limb` at `place`. For a piece that moves, returns how to put it elsewhere (a frame from the limb's middle).
function WornJoints.hang(
	limb: BasePart,
	part: BasePart,
	place: CFrame,
	moves: boolean
): ((CFrame) -> ())?
	if not moves then
		local weld = Instance.new("Weld")
		weld.Part0, weld.Part1, weld.C0 = limb, part, place
		weld.Parent = part
		return nil
	end
	local motor = Instance.new("Motor6D")
	motor.Name = "Worn"
	motor.Part0, motor.Part1, motor.C0 = limb, part, place
	motor.Transform = CFrame.identity
	motor.Parent = part
	local back = place:Inverse()
	return function(frame)
		motor.Transform = back * frame
	end
end

return WornJoints
