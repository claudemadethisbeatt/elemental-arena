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

	A slide (Shared/SlideRules) is driven the same way, by a constraint on the root bounded by the slide's own force, but
	its speed and its heading change all the way along: the server works both out at every step, from the speed the body
	came in with, the clock, the fall of the ground and the direction the player holds. It pushes along the ground only, so
	gravity, slopes and jumping are the body's own. A body that jumps out of it is told to `onHop`. What is left of the
	speed when it is cut short is `carry`.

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
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Dash = require(ReplicatedStorage.Shared.Dash)
local DashConfig = require(ReplicatedStorage.Shared.Config.Dash)
local MotionGuard = require(script.Parent.MotionGuard)
local SlideRules = require(ReplicatedStorage.Shared.SlideRules)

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

export type Glide = {
	humanoid: Humanoid,
	root: BasePart,
	attachment: Attachment,
	velocity: LinearVelocity,
	config: SlideRules.Config,
	start: Vector3,
	x: number,
	z: number,
	scale: number, -- a slowed fighter slides slower
	motion: SlideRules.Motion,
	ground: (dx: number, dz: number, fall: number) -> number?,
	speed: number, -- what drives it now
	since: number, -- and since when (os.clock)
	sent: number, -- how far it was driven until then
	climb: number, -- how fast the ground takes it up, or did just now
	teleportedAt: unknown,
	onHop: () -> (),
	hopped: boolean,
	carry: { speed: number, from: number, seconds: number }?,
}

-- A push goes on being the server's doing for a moment after it ends: the body still slides, and its owner's
-- positions arrive late.
local GRANT_AFTER_SECONDS = 0.5
local LOOK_STUDS = 2 -- the fall of the ground is read this far before and behind the one who slides

local Movement = {}

local active: { [Model]: Run } = {}
local glides: { [Model]: Glide } = {}
local gliding: RBXScriptConnection? = nil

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

-- What finds the ground under this body, wherever it is by then: its height (dx, dz) from the root, or nil when there is none
-- within `fall` studs under the feet.
local function groundUnder(
	character: Model,
	humanoid: Humanoid,
	root: BasePart
): (dx: number, dz: number, fall: number) -> number?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	params.FilterDescendantsInstances = { character }
	local feet = humanoid.HipHeight + root.Size.Y / 2
	local above = DashConfig.bodyHeightStuds / 2
	return function(dx, dz, fall)
		local hit = workspace:Raycast(
			root.Position + Vector3.new(dx, above, dz),
			Vector3.new(0, -(above + feet + fall), 0),
			params
		)
		return if hit then hit.Position.Y else nil
	end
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
	local ground = groundUnder(character, humanoid, root)
	return Dash.footing(config, plan, function(d)
		-- where it stands now must be right under it; ahead, a slope may have taken the ground some way up or down
		return ground(x * d, z * d, if d == 0 then 1.5 else d + config.edgeDropStuds)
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

-- Lets go of a slide. The body keeps what speed it has: its own feet, or the air, take it from there.
local function endGlide(character: Model, glide: Glide)
	if glides[character] == glide then
		glides[character] = nil
	end
	glide.velocity:Destroy()
	glide.attachment:Destroy()
	local root = glide.root
	if
		not root:IsDescendantOf(workspace)
		or character:GetAttribute("TeleportedAt") ~= glide.teleportedAt
	then
		return -- gone, or taken somewhere else by the server itself
	end
	local gone = (root.Position - glide.start) * Vector3.new(1, 0, 1)
	local sent = glide.sent + glide.speed * (os.clock() - glide.since)
	if SlideRules.isOver(glide.config, gone.Magnitude, sent) then
		character:PivotTo(CFrame.new(glide.start) * root.CFrame.Rotation)
		root.AssemblyLinearVelocity = Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
	end
end

-- How steeply the ground rises along the way: 0 over an edge or in the air, where no floor pushes.
local function gradeAlong(glide: Glide): number
	local x, z = glide.x * LOOK_STUDS, glide.z * LOOK_STUDS
	local ahead = glide.ground(x, z, DashConfig.edgeDropStuds)
	local behind = glide.ground(-x, -z, DashConfig.edgeDropStuds)
	return if ahead and behind
		then math.clamp((ahead - behind) / (2 * LOOK_STUDS), -Dash.MOST_GRADE, Dash.MOST_GRADE)
		else 0
end

local function driveGlides()
	local now = os.clock()
	for character, glide in glides do
		local carry = glide.carry
		local dt = now - glide.since
		glide.sent += glide.speed * dt
		glide.since = now
		local speed: number
		if carry then
			local left = 1 - (now - carry.from) / carry.seconds
			speed = carry.speed * math.max(0, left)
		else
			local held = glide.humanoid.MoveDirection
			glide.x, glide.z = SlideRules.turn(glide.config, glide.x, glide.z, held.X, held.Z, dt)
			local grade = gradeAlong(glide)
			SlideRules.advance(glide.config, glide.motion, grade, dt)
			speed = SlideRules.speed(glide.config, glide.motion) * glide.scale
			-- over the top of a rise a body still flies up for a moment, as gravity lets it: that is no jump
			glide.climb = math.max(grade * speed, glide.climb - workspace.Gravity * dt)
		end
		if speed <= 0 or not glide.root:IsDescendantOf(workspace) then
			endGlide(character, glide)
			continue
		end
		glide.speed = speed
		glide.velocity.VectorVelocity = Vector3.new(glide.x, 0, glide.z) * speed
		if
			not glide.hopped
			and carry == nil
			and SlideRules.hasJumped(glide.config, glide.root.AssemblyLinearVelocity.Y, glide.climb)
		then
			glide.hopped = true
			glide.onHop()
		end
	end
	if next(glides) == nil and gliding then
		gliding:Disconnect()
		gliding = nil
	end
end

-- What `character` brings into a slide along the unit direction (x, z): how fast it goes that way now, and the speed the
-- slide lives on. `pace` is the fastest its own feet may take it. A dash counts in full until it is over: its last moments
-- are a brake, and a slide lets go of that.
local function brought(
	character: Model,
	root: BasePart,
	x: number,
	z: number,
	pace: number,
	config: SlideRules.Config
): (number, number)
	local run = active[character]
	if run then
		-- the server drives this one, and knows
		local now, whole = run.velocity.VectorVelocity, run.plan.speed
		return SlideRules.incoming(config, x, z, now.X, now.Z, whole),
			SlideRules.incoming(config, x, z, run.x * whole, run.z * whole, whole)
	end
	local seen = root.AssemblyLinearVelocity
	local speed =
		SlideRules.incoming(config, x, z, seen.X, seen.Z, MotionGuard.fastest(character, pace))
	return speed, speed
end

-- Send `character` sliding along the unit direction (x, z), at the speed it has. Returns false, with nothing left behind,
-- when the body cannot be driven (as for a dash). `onHop` is called once if it jumps out of it.
function Movement.slide(
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	x: number,
	z: number,
	scale: number,
	config: SlideRules.Config,
	onHop: () -> ()
): boolean
	-- a slowed fighter brings what they really have, and gets less of everything else
	local entry, carried = brought(character, root, x, z, humanoid.WalkSpeed, config)
	local motion = SlideRules.new(config, entry / scale, carried / scale)
	local first = SlideRules.speed(config, motion) * scale
	local mass = root.AssemblyMass
	local force = mass * motion.peak / config.forceRampSeconds
	if
		root.Anchored
		or root.AssemblyRootPart.Anchored
		or not isPositiveFinite(Vector3.new(force, 0, 0).X)
	then
		return false
	end
	Movement.stop(character, false)
	local attachment = Instance.new("Attachment")
	attachment.Name = "SlideAttachment"
	attachment.Parent = root
	local velocity = Instance.new("LinearVelocity")
	velocity.Name = "SlideVelocity"
	velocity.Attachment0 = attachment
	velocity.RelativeTo = Enum.ActuatorRelativeTo.World
	velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	velocity.VectorVelocity = Vector3.new(x, 0, z) * first
	velocity.ForceLimitsEnabled = true
	velocity.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	velocity.MaxAxesForce = Vector3.new(force, 0, force)
	velocity.Parent = root
	glides[character] = {
		humanoid = humanoid,
		root = root,
		attachment = attachment,
		velocity = velocity,
		config = config,
		start = root.Position,
		x = x,
		z = z,
		scale = scale,
		motion = motion,
		ground = groundUnder(character, humanoid, root),
		speed = first,
		since = os.clock(),
		sent = 0,
		climb = 0,
		teleportedAt = character:GetAttribute("TeleportedAt"),
		onHop = onHop,
		hopped = false,
		carry = nil,
	}
	MotionGuard.grant(
		character,
		config.durationSeconds + config.hopCarrySeconds + GRANT_AFTER_SECONDS
	)
	if gliding == nil then
		gliding = RunService.Heartbeat:Connect(driveGlides)
	end
	return true
end

-- The slide was left for something else: what speed it had, up to `most`, dies away over `seconds`. 0 ends it now. A slide
-- that is already dying away goes on doing so. Safe on a body that does not slide.
function Movement.carry(character: Model, seconds: number, most: number)
	local glide = glides[character]
	if glide == nil or glide.carry then
		return
	end
	if seconds <= 0 then
		endGlide(character, glide)
	else
		glide.carry = { speed = math.min(most, glide.speed), from = os.clock(), seconds = seconds }
	end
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

-- Stop a character's dash or slide, if it has one. `eased`: slow to a stop first (a stun); otherwise end it at
-- once (death, the character leaving).
function Movement.stop(character: Model, eased: boolean)
	local glide = glides[character]
	if glide then
		endGlide(character, glide)
	end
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
