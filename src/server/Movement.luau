--!strict
--[[
	Moves a character for the server's authoritative dash. The rules (direction, distance, speed, when a
	dash may start) are Shared/Dash and the Fighter; this module is only the Roblox half: sweeping ahead for
	walls, driving the character, and stopping it.

	How it moves a character. A player's character is simulated by its own client, so the server does not
	write positions or velocities every frame (they would be overwritten). It creates one LinearVelocity
	constraint on the character's root; the constraint replicates and the owner's physics honours it, with
	collisions, so walls and floors still stop the character. The constraint is bounded on purpose: its
	force is limited to mass * speed / forceRampSeconds on the horizontal axes only, so a dash can never
	push with more than it needs, never lifts anything, and leaves gravity and jumping alone. It runs at a
	constant speed, eases to zero over the last exitSeconds, and is destroyed at the end of the dash: no
	momentum is left behind. The sweep is made first, so a dash toward a wall is shortened to stop before
	it, and refused when almost nothing is left (Shared/Dash.plan).

	The server checks the result: at the end of the dash it compares where the character is with where it
	started and puts it back if it got farther than the dash allowed plus a tolerance (Shared/Dash.overshoot).

	Cleanup. One dash per character at a time. A stun or death stops it (stun eases out, death does not), and
	so does the character being removed; the constraint, its attachment and the timer all go with it.
	-- shortcut: the check at the end runs once, not along the way; a client that is moved far by something
	else during a dash is also pulled back. Revisit with anti-exploit work (a later phase).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Dash = require(ReplicatedStorage.Shared.Dash)

type Run = {
	root: BasePart,
	attachment: Attachment,
	velocity: LinearVelocity,
	start: Vector3,
	plan: Dash.Plan,
	config: Dash.Config,
	easing: boolean,
	thread: thread?,
	tween: Tween?,
}

local Movement = {}

local active: { [Model]: Run } = {}

local function toVec(vector: Vector3): Dash.Vec
	return { x = vector.X, y = vector.Y, z = vector.Z }
end

-- How far the way ahead is clear for a body-sized box, along (x, z) from the root: math.huge if nothing
-- blocks the whole dash plus its skin. Characters never block: a dash goes through other players.
function Movement.clearDistance(
	character: Model,
	root: BasePart,
	x: number,
	z: number,
	config: Dash.Config
): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	local excluded: { Instance } = { character }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(excluded, player.Character)
		end
	end
	params.FilterDescendantsInstances = excluded

	local direction = Vector3.new(x, 0, z)
	local size = Vector3.new(config.bodyWidthStuds, config.bodyHeightStuds, config.bodyWidthStuds)
	local from = CFrame.lookAt(root.Position, root.Position + direction)
	local reach = config.distanceStuds + config.wallSkinStuds
	local hit = workspace:Blockcast(from, size, direction * reach, params)
	if hit then
		return hit.Distance
	end
	return math.huge
end

local function finish(character: Model, run: Run)
	active[character] = nil
	if run.thread then
		task.cancel(run.thread)
		run.thread = nil
	end
	if run.tween then
		run.tween:Cancel()
		run.tween = nil
	end
	run.velocity:Destroy()
	run.attachment:Destroy()
	if not run.root:IsDescendantOf(workspace) then
		return -- the character is leaving: nothing to check
	end
	local fixed = Dash.overshoot(toVec(run.start), toVec(run.root.Position), run.plan, run.config)
	if fixed then
		character:PivotTo(CFrame.new(fixed.x, fixed.y, fixed.z) * run.root.CFrame.Rotation)
		run.root.AssemblyLinearVelocity = Vector3.zero
	end
end

-- Slow the dash to zero over `seconds`, then end it.
local function ease(character: Model, run: Run, seconds: number)
	run.easing = true
	local info = TweenInfo.new(seconds, Enum.EasingStyle.Linear)
	local tween = TweenService:Create(run.velocity, info, { VectorVelocity = Vector3.zero })
	run.tween = tween
	tween:Play()
	run.thread = task.delay(seconds, function()
		run.thread = nil
		finish(character, run)
	end)
end

-- Start driving `character` along the unit direction (x, z) by `plan`. The caller has already started the
-- Fighter's Dashing state, which is what decides whether this may run at all.
function Movement.start(
	character: Model,
	root: BasePart,
	x: number,
	z: number,
	plan: Dash.Plan,
	config: Dash.Config
)
	local previous = active[character]
	if previous then
		finish(character, previous)
	end

	local attachment = Instance.new("Attachment")
	attachment.Name = "DashAttachment"
	attachment.Parent = root

	local velocity = Instance.new("LinearVelocity")
	velocity.Name = "DashVelocity"
	velocity.Attachment0 = attachment
	velocity.RelativeTo = Enum.ActuatorRelativeTo.World
	velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	velocity.VectorVelocity = Vector3.new(x, 0, z) * plan.speed
	velocity.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	local force = root.AssemblyMass * plan.speed / config.forceRampSeconds
	velocity.MaxAxesForce = Vector3.new(force, 0, force)
	velocity.Parent = root

	local run: Run = {
		root = root,
		attachment = attachment,
		velocity = velocity,
		start = root.Position,
		plan = plan,
		config = config,
		easing = false,
		thread = nil,
		tween = nil,
	}
	active[character] = run
	run.thread = task.delay(config.durationSeconds - config.exitSeconds, function()
		run.thread = nil
		ease(character, run, config.exitSeconds)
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
		ease(character, run, run.config.exitSeconds)
	end
end

return table.freeze(Movement)
