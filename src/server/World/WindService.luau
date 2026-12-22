--!strict
--[[
	Wind currents and launch pads. A player's character is simulated by its own client, so, like the game's own
	dash, the server moves it with a LinearVelocity constraint: it replicates and the owner's physics obeys it.
	Each constraint belongs to one ride and is destroyed when that ride ends.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LaunchMath = require(ReplicatedStorage.Shared.World.LaunchMath)
local MotionGuard = require(script.Parent.Parent.MotionGuard)
local Ms = require(ReplicatedStorage.Shared.Ms)
local Timings = require(ReplicatedStorage.Shared.Config.Timings)
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)

type Updraft = { at: Vector3, radius: number, bottom: number, top: number, speed: number }
type Pad = { at: Vector3, target: Vector3, arc: number }
type Ride = { attachment: Attachment, force: LinearVelocity }

local WindService = {}

local updrafts: { Updraft } = {}
local pads: { Pad } = {}
local rising: { [BasePart]: Ride } = {}
local launchedAt: { [BasePart]: number } = {}

local function drive(root: BasePart, name: string, vertical: boolean): Ride
	local attachment = Instance.new("Attachment")
	attachment.Name = name .. "Attachment"
	attachment.Parent = root
	local force = Instance.new("LinearVelocity")
	force.Name = name
	force.Attachment0 = attachment
	force.RelativeTo = Enum.ActuatorRelativeTo.World
	if vertical then
		force.VelocityConstraintMode = Enum.VelocityConstraintMode.Line
		force.LineDirection = Vector3.yAxis
	else
		force.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
		force.PrimaryTangentAxis = Vector3.xAxis
		force.SecondaryTangentAxis = Vector3.zAxis
	end
	return { attachment = attachment, force = force }
end

local function finish(ride: Ride)
	ride.force:Destroy()
	ride.attachment:Destroy()
end

local AFTER_FLIGHT_MS = 700
local IN_WIND_MS = 900
local TOSS_MS = 160

local function launch(root: BasePart, pad: Pad)
	local aim = pad.target + Vector3.new(0, 3, 0) - root.Position
	local plan = LaunchMath.solve(aim.X, aim.Y, aim.Z, pad.arc, workspace.Gravity)
	local character = root.Parent
	if character and character:IsA("Model") then
		MotionGuard.grant(character, plan.flight + Ms.seconds(AFTER_FLIGHT_MS))
	end
	local up = drive(root, "ValleyLaunch", true)
	up.force.MaxForce = root.AssemblyMass * 4000
	up.force.LineVelocity = plan.vy
	up.force.Parent = root
	-- held for the whole flight: in the air a Humanoid brakes to its own walking speed
	local across = drive(root, "ValleyGlide", false)
	across.force.MaxForce = root.AssemblyMass * 900
	across.force.PlaneVelocity = Vector2.new(plan.vx, plan.vz)
	across.force.Parent = root
	task.delay(plan.hold, finish, up)
	task.delay(plan.flight * 0.96, finish, across)
end

local dragged: { [BasePart]: Ride } = {}

-- Carry a body along the ground at this velocity until it is called again with nil.
function WindService.drag(root: BasePart, velocity: Vector2?)
	local ride = dragged[root]
	if velocity == nil then
		if ride then
			finish(ride)
			dragged[root] = nil
		end
		return
	end
	if ride == nil then
		ride = drive(root, "ValleyDrag", false)
		ride.force.MaxForce = root.AssemblyMass * 500
		ride.force.Parent = root
		dragged[root] = ride
	end
	(ride :: Ride).force.PlaneVelocity = velocity
end

-- Throw a body: up for a moment, across for the whole flight.
function WindService.toss(root: BasePart, velocity: Vector3)
	local up = drive(root, "ValleyLaunch", true)
	up.force.MaxForce = root.AssemblyMass * 4000
	up.force.LineVelocity = velocity.Y
	up.force.Parent = root
	local across = drive(root, "ValleyGlide", false)
	across.force.MaxForce = root.AssemblyMass * 900
	across.force.PlaneVelocity = Vector2.new(velocity.X, velocity.Z)
	across.force.Parent = root
	local flight = 2 * velocity.Y / workspace.Gravity
	local character = root.Parent
	if character and character:IsA("Model") then
		MotionGuard.grant(character, flight + Ms.seconds(AFTER_FLIGHT_MS))
	end
	task.delay(Ms.seconds(TOSS_MS), finish, up)
	task.delay(flight, finish, across)
end

local function currentAt(body: Vector3): Updraft?
	for _, updraft in updrafts do
		local dx, dz = body.X - updraft.at.X, body.Z - updraft.at.Z
		if
			dx * dx + dz * dz < updraft.radius ^ 2
			and body.Y > updraft.bottom
			and body.Y < updraft.top
		then
			return updraft
		end
	end
	return nil
end

function WindService.step(root: BasePart, free: boolean, now: number)
	local body = root.Position
	local updraft = if free then currentAt(body) else nil
	local ride = rising[root]
	if updraft and not ride then
		local made = drive(root, "ValleyUpdraft", true)
		made.force.MaxForce = root.AssemblyMass * (workspace.Gravity + 260)
		made.force.LineVelocity = updraft.speed
		made.force.Parent = root
		rising[root] = made
	end
	if updraft and root.Parent and root.Parent:IsA("Model") then
		MotionGuard.grant(root.Parent, Ms.seconds(IN_WIND_MS))
	end
	if ride and not updraft then
		finish(ride)
		rising[root] = nil
	end
	if free and now - (launchedAt[root] or 0) > Ms.seconds(Timings.launchCooldownMs) then
		for _, pad in pads do
			local offset = body - pad.at
			if offset.X ^ 2 + offset.Z ^ 2 < 3.6 ^ 2 and offset.Y > 0 and offset.Y < 4.6 then
				launchedAt[root] = now
				launch(root, pad)
				break
			end
		end
	end
end

function WindService.forget(root: BasePart)
	local ride = rising[root]
	if ride then
		finish(ride)
		rising[root] = nil
	end
	launchedAt[root] = nil
	WindService.drag(root, nil)
end

function WindService.start(world: Instance)
	for _, part in CollectionService:GetTagged(WorldConfig.TAGS.updraft) do
		if part:IsA("BasePart") and part:IsDescendantOf(world) then
			table.insert(updrafts, {
				at = part.Position,
				radius = (part:GetAttribute("Radius") :: number?) or 4,
				bottom = part.Position.Y - part.Size.Y / 2,
				top = part.Position.Y + part.Size.Y / 2,
				speed = (part:GetAttribute("Speed") :: number?) or 50,
			})
		end
	end
	for _, part in CollectionService:GetTagged(WorldConfig.TAGS.launch) do
		local target = part:GetAttribute("Target")
		if part:IsA("BasePart") and part:IsDescendantOf(world) and typeof(target) == "Vector3" then
			table.insert(pads, {
				at = part.Position,
				target = target,
				arc = (part:GetAttribute("Arc") :: number?) or 8,
			})
		end
	end
end

return WindService
