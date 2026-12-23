--!strict
--[[
	Cosmetic debris that flies on a simple arc and lands, moved by hand instead of by the physics engine. A client
	never gives a part a velocity (tests/ClientBoundaries.spec: the server owns motion), and a decoration that
	cannot collide, hurt or block anyone does not need to simulate. The caller makes the part (size, colour,
	fade, Debris lifetime) and parents it; this only moves it: one Heartbeat connection for all chunks, which
	ends when the last chunk has landed or been destroyed. Capping how many exist is the caller's job.
]]

local RunService = game:GetService("RunService")

local Chunks = {}

type Flight = {
	part: BasePart,
	velocity: Vector3,
	spin: Vector3,
	floorY: number,
}

local flights: { Flight } = {}
local connection: RBXScriptConnection? = nil

local function step(dt: number)
	local gravity = workspace.Gravity
	for i = #flights, 1, -1 do
		local flight = flights[i]
		local part = flight.part
		if not part.Parent then
			table.remove(flights, i)
			continue
		end
		flight.velocity -= Vector3.new(0, gravity * dt, 0)
		local position = part.Position + flight.velocity * dt
		if position.Y <= flight.floorY and flight.velocity.Y < 0 then
			table.remove(flights, i) -- landed: it rests where it came down, and fades with its own tween
			part.CFrame = part.CFrame.Rotation + Vector3.new(position.X, flight.floorY, position.Z)
			continue
		end
		part.CFrame = (
			part.CFrame.Rotation
			* CFrame.Angles(flight.spin.X * dt, flight.spin.Y * dt, flight.spin.Z * dt)
		) + position
	end
	if #flights == 0 and connection then
		connection:Disconnect()
		connection = nil
	end
end

-- Throw `part` from where it is with `velocity` (studs/s) and `spin` (radians/s per axis) until it reaches
-- `floorY`.
function Chunks.fling(part: BasePart, velocity: Vector3, spin: Vector3, floorY: number)
	part.Anchored = true
	table.insert(flights, { part = part, velocity = velocity, spin = spin, floorY = floorY })
	if connection == nil then
		connection = RunService.Heartbeat:Connect(step)
	end
end

-- Stop all flights now (the effects' clearAll): the parts stay where they are for their own cleanup.
function Chunks.clearAll()
	table.clear(flights)
	if connection then
		connection:Disconnect()
		connection = nil
	end
end

return Chunks
