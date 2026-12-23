--!strict
--[[
	Moves a character for the server's authoritative dash. The rules (direction, distance, speed, when a
	dash may start) are Shared/Dash and the Fighter; this module is only the Roblox half: sweeping ahead for
	walls, driving the character, and stopping it.

	How it moves a character. A player's character is simulated by its own client, so the server does not
	write positions or velocities every frame (they would be overwritten). It creates one LinearVelocity
	constraint on the character's root; the constraint replicates and the owner's physics honours it, with
	collisions, so walls and floors still stop the character. The constraint is bounded on purpose: its
	force is limited to mass * (the full dash's speed) / forceRampSeconds along the ground, so a dash can never push with
	more than it needs. In the air it leaves gravity and jumping alone; on the ground it is also held to the slope it runs
	along (`footing`), so that the top of a rise does not throw the body into the air. It runs at a
	constant target speed, eases the target to zero over the last exitSeconds, and is destroyed at the end of
	the dash: nothing is left pushing. The character's real speed follows the target within the force
	bound, so the timings are targets: a late scheduler or a resisting wall can delay the actual stop. The sweep is made first, so a dash toward a wall is shortened to stop before it, and
	refused when almost nothing is left (Shared/Dash.plan).

	Two steps, so that a dash is never half made. `prepare` builds the constraint switched off and says no
	(nil) if the character cannot be driven; only then does the caller commit the Fighter's action, and
	`begin` cannot fail. A dash that is not committed is `discard`ed.

	The server checks the result: at the end of the dash it compares where the character is with the line it
	was sent along and puts it back on that line if it is somewhere the dash could not have taken it
	(Shared/Dash.overshoot).

	Cleanup. One dash per character at a time. A stun or death stops it (stun eases out, death does not), and
	so does the character being removed; the constraint, its attachment and the timers all go with it.
	-- shortcut: the check at the end runs once, not along the way, and the owner may still be simulating
	after the server looked; a client that is moved far by something else during a dash is also pulled
	back. Revisit with anti-exploit work (a later phase).
	-- shortcut: the dash ends when the Fighter's deadline says so, not when the owner's physics has been
	seen to reach zero speed; whether anything is left (an airborne exit, a late replication) is measured in
	Studio (docs/STUDIO_TEST_PLAN.md S10), not guaranteed here.
	-- shortcut: Blockcast ignores a part its box already overlaps at the start, so a wall at a shallow angle
	that only grazes the start box does not shorten the dash in advance; the engine's collisions still stop
	the character at it and the end check bounds where it can finish (S10-3 observes this).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Dash = require(ReplicatedStorage.Shared.Dash)
local MotionGuard = require(script.Parent.MotionGuard)

export type Run = {
	root: BasePart,
	attachment: Attachment,
	velocity: LinearVelocity,
	start: Vector3,
	x: number,
	z: number,
	plan: Dash.Plan,
	config: Dash.Config,
	-- When the Fighter's Dashing state ends (os.clock time); set when the run begins.
	deadline: number,
	easing: boolean,
	thread: thread?,
	tween: Tween?,
}

-- A push goes on being the server's doing for a moment after it ends: the body still slides, and its owner's
-- positions arrive late.
local GRANT_AFTER_SECONDS = 0.5

local Movement = {}

local active: { [Model]: Run } = {}

local function toVec(vector: Vector3): Dash.Vec
	return { x = vector.X, y = vector.Y, z = vector.Z }
end

local function isPositiveFinite(value: number): boolean
	return value > 0 and value < math.huge
end

-- How far the way ahead is clear for a body-sized box, along (x, z) from the root: math.huge if nothing
-- blocks the whole dash plus its skin, and nil if the sweep could not be made. Characters are ignored by the sweep: a
-- dash stops at another fighter by collision (DECISIONS D-020), not by this distance. The sweep starts behind the root (Dash.sweep), so the distance is
-- measured back from there; a wall that already touches the box in front comes out small or negative.
function Movement.clearDistance(
	character: Model,
	root: BasePart,
	x: number,
	z: number,
	config: Dash.Config
): number?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	local excluded: { Instance } = { character }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(excluded, player.Character)
		end
	end
	-- Training dummies are fighters too: a dash stops at one by collision, as at a player.
	local dummies = workspace:FindFirstChild("TrainingDummies")
	if dummies then
		table.insert(excluded, dummies)
	end
	params.FilterDescendantsInstances = excluded

	local direction = Vector3.new(x, 0, z)
	local size = Vector3.new(config.bodyWidthStuds, config.bodyHeightStuds, config.bodyWidthStuds)
	local pullBack, reach = Dash.sweep(config)
	local origin = root.Position - direction * pullBack
	local ok, hit = pcall(function(): RaycastResult?
		return workspace:Blockcast(
			CFrame.lookAt(origin, origin + direction),
			size,
			direction * reach,
			params
		)
	end)
	if not ok then
		return nil
	end
	if hit then
		return (hit :: RaycastResult).Distance - pullBack
	end
	return math.huge
end

-- The plan of a dash fitted to the ground under it (Shared/Dash.footing).
function Movement.footing(
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	x: number,
	z: number,
	plan: Dash.Plan,
	config: Dash.Config
): Dash.Plan
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	params.FilterDescendantsInstances = { character }
	local feet = humanoid.HipHeight + root.Size.Y / 2
	local origin = root.Position
	local above = config.bodyHeightStuds / 2
	return Dash.footing(config, plan, function(d)
		-- where it stands now must be right under it; ahead, a slope may have taken the ground some way up or down
		local fall = if d == 0 then 1.5 else d + config.edgeDropStuds
		local hit = workspace:Raycast(
			origin + Vector3.new(x * d, above, z * d),
			Vector3.new(0, -(above + feet + fall), 0),
			params
		)
		return if hit then hit.Position.Y else nil
	end)
end

-- Tear a run down. The constraint is told to stop pushing before it goes, the check at the end runs, and
-- anything that could still fire is cancelled.
local function finish(character: Model, run: Run)
	if active[character] == run then
		active[character] = nil
	end
	if run.thread then
		task.cancel(run.thread)
		run.thread = nil
	end
	if run.tween then
		run.tween:Cancel()
		run.tween = nil
	end
	run.velocity.VectorVelocity = Vector3.zero
	run.velocity:Destroy()
	run.attachment:Destroy()
	if not run.root:IsDescendantOf(workspace) then
		return -- the character is leaving: nothing to check
	end
	local fixed = Dash.overshoot(
		toVec(run.start),
		toVec(run.root.Position),
		run.x,
		run.z,
		run.plan,
		run.config
	)
	if fixed then
		character:PivotTo(CFrame.new(fixed.x, fixed.y, fixed.z) * run.root.CFrame.Rotation)
		-- Stop what carried it too far, but leave a fall or a jump alone.
		run.root.AssemblyLinearVelocity = Vector3.new(0, run.root.AssemblyLinearVelocity.Y, 0)
	end
end

-- Slow the dash to zero and end it at `endsAt` (os.clock time). The target is an absolute time, so the
-- schedule does not drift with when this runs; a callback that runs late can still end the dash late, and
-- the character's real speed only follows the target within the force bound.
local function ease(character: Model, run: Run, endsAt: number)
	run.easing = true
	local seconds = endsAt - os.clock()
	if seconds <= 0 then
		finish(character, run)
		return
	end
	local tween = TweenService:Create(
		run.velocity,
		TweenInfo.new(seconds, Enum.EasingStyle.Linear),
		{ VectorVelocity = Vector3.zero }
	)
	run.tween = tween
	tween:Play()
	run.thread = task.delay(seconds, function()
		run.thread = nil
		finish(character, run)
	end)
end

-- Build the constraint that will drive `character` along the unit direction (x, z) by `plan`, switched
-- off. nil if the character cannot be driven: its assembly is anchored (it would count as infinitely heavy
-- and the force limit would be unbounded) or its mass is not a usable number. Nothing is left behind on
-- failure.
function Movement.prepare(
	root: BasePart,
	x: number,
	z: number,
	plan: Dash.Plan,
	config: Dash.Config
): Run?
	local assemblyRoot = root.AssemblyRootPart
	if root.Anchored or assemblyRoot.Anchored then
		return nil
	end
	local mass = root.AssemblyMass
	-- The bound is the full dash's, whatever this dash's own speed: see Dash.maxSpeed.
	local force = Dash.maxForce(config, mass)
	if not (isPositiveFinite(mass) and isPositiveFinite(force)) then
		return nil
	end

	local attachment = Instance.new("Attachment")
	local velocity = Instance.new("LinearVelocity")
	local ok = pcall(function()
		attachment.Name = "DashAttachment"
		attachment.Parent = root
		velocity.Name = "DashVelocity"
		velocity.Enabled = false
		velocity.Attachment0 = attachment
		velocity.RelativeTo = Enum.ActuatorRelativeTo.World
		velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
		local grade = plan.grade
		velocity.VectorVelocity = Vector3.new(x, grade or 0, z) * plan.speed
		velocity.ForceLimitsEnabled = true
		velocity.ForceLimitMode = Enum.ForceLimitMode.PerAxis
		velocity.MaxAxesForce =
			Vector3.new(force, if grade then mass * config.holdPerMass else 0, force)
		-- Vector3 holds single-precision numbers: a finite force or speed can still overflow to infinity,
		-- which would leave the limit unbounded. Check what the engine actually holds.
		local limit, target = velocity.MaxAxesForce, velocity.VectorVelocity
		assert(
			isPositiveFinite(limit.X)
				and isPositiveFinite(limit.Z)
				and isPositiveFinite(target.Magnitude),
			"the dash's force or speed does not fit a Vector3"
		)
		velocity.Parent = root
	end)
	if not ok then
		velocity:Destroy()
		attachment:Destroy()
		return nil
	end
	return {
		root = root,
		attachment = attachment,
		velocity = velocity,
		start = root.Position,
		x = x,
		z = z,
		plan = plan,
		config = config,
		deadline = 0,
		easing = false,
		thread = nil,
		tween = nil,
	}
end

-- Throw away a prepared run that was never begun.
function Movement.discard(run: Run)
	run.velocity:Destroy()
	run.attachment:Destroy()
end

-- Start the prepared run. `deadline` is the Fighter's own end of the Dashing state (os.clock time): the dash
-- eases out aiming to end then. Cannot fail.
function Movement.begin(character: Model, run: Run, deadline: number)
	local previous = active[character]
	if previous then
		finish(character, previous)
	end
	active[character] = run
	run.deadline = deadline
	run.velocity.Enabled = true
	MotionGuard.grant(character, math.max(0, deadline - os.clock()) + GRANT_AFTER_SECONDS)
	local easeAt = deadline - run.config.exitSeconds
	run.thread = task.delay(math.max(0, easeAt - os.clock()), function()
		run.thread = nil
		ease(character, run, deadline)
	end)
end

-- Stop a character's dash, if it has one. `eased`: slow to a stop first (a stun); otherwise end it at
-- once (death, the character leaving).
function Movement.stop(character: Model, eased: boolean)
	local run = active[character]
	if not run then
		return
	end
	if not eased then
		finish(character, run)
	elseif not run.easing then
		if run.thread then
			task.cancel(run.thread)
			run.thread = nil
		end
		-- Never past the Fighter's own deadline, even if the scheduled ease was late.
		ease(character, run, math.min(run.deadline, os.clock() + run.config.exitSeconds))
	end
end

return table.freeze(Movement)
