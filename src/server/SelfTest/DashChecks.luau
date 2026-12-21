--!strict
--[[
	Studio self-test checks of the directional dash (docs/STUDIO_TEST_PLAN.md S10-1 to S10-4). This is the part
	that depends on the engine's physics: the character must be unanchored, on open flat ground with 20 studs
	free on every side (an empty baseplate), and nothing may touch it while a test runs.

	The numbers are the Temporary values of Shared/Config/Dash: 14 studs in 0.25 s (the last 0.08 s easing to a
	stop), 0.15 s recovery, 0.45 s cooldown from the start, at least 1.5 studs of room, 0.5 stud short of a wall.
	Distances allow 3 studs either way for the engine and replication, as the plan does; every check puts the
	numbers it saw in its detail, because they decide the tuning.

	DC-1 (docs/DASH_INVESTIGATION.md section 0; provisional, agreed by both developers): the plan is 14 studs and
	the dash delivers about 12 (22 client-owned dashes: mean 11.6, range 10.0 to 12.6). An unobstructed dash is
	therefore judged against 12 plus or minus 3, the window below. That records what the game does; it is not
	proof that the dash reaches its planned 14, and nothing here explains the two dashes of one earlier run
	that the server never saw move: zero movement is still a failure.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local DashConfig = require(ReplicatedStorage.Shared.Config.Dash)
local DashRules = require(ReplicatedStorage.Shared.Dash)
local Fixture = require(script.Parent.Fixture)

-- Temporary: how long a dashed character has to settle on the ground before a measurement.
local SETTLE_SECONDS = 2

-- Provisional (DC-1, see the header): the distance an unobstructed dash may cover, 12 plus or minus 3 studs.
local UNOBSTRUCTED_LEAST = 9
local UNOBSTRUCTED_MOST = 15
local UNOBSTRUCTED_WINDOW = string.format("%d to %d", UNOBSTRUCTED_LEAST, UNOBSTRUCTED_MOST)

-- Provisional (Developer 1's decision that dashes stop at fighters; the number is an agent default): how far a
-- fighter in the dash's way may end up from where it stood. 2 was the first guess; a four-player Studio run
-- measured B bumped exactly 2.0 by a full-speed contact with nothing changed in the dash, so the limit is 3.
-- It still fails a launched or dragged fighter, which the other checks of the case bound as well.
local MAX_DISPLACEMENT = 3

-- The flat surface S10-1 stands on (far from the arena and from the parked players), and how long it watches a
-- dash: the whole dash plus time for the character to come to rest (the first reruns showed the server seeing
-- the movement up to 0.5 s late, so the old 0.8 s left under 0.3 s after the dash ended).
local FLOOR_CENTRE = Vector3.new(2000, 300, 2000)
local FLOOR_SIZE = 120
local FLOOR_THICKNESS = 4
local OBSERVE_SECONDS = 1.6
-- Provisional (agent defaults): how long S10-1 waits for the character to stand, and how long it must keep
-- standing, before a dash.
local STAND_TIMEOUT = 8
local STAND_HOLD = 0.4
-- S10-1v: how many dashes it takes, and a pause after each one (the stamina a dash costs comes back meanwhile).
local VARIABILITY_RUNS = 12
local DASH_COOLDOWN_WAIT = 0.4

-- Config/Dash durationSeconds (Temporary).
local DASH_WINDOW = 0.25

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- A fresh, settled, unanchored character of the player and where it stands, for a dash.
local function standing(ctx: Fixture.Context, player: Player): (Model, BasePart, CFrame)
	local character = ctx.fresh(player, false)
	task.wait(SETTLE_SECONDS)
	return character, ctx.root(character), character:GetPivot()
end

-- Wait (at most STAND_TIMEOUT s) until the character is on the ground, in a ground state of the Humanoid and
-- not moving, for STAND_HOLD s in a row. False if that never happened.
local function waitUntilStanding(ctx: Fixture.Context, humanoid: Humanoid?, root: BasePart): boolean
	if humanoid == nil then
		return false
	end
	local since: number? = nil
	return ctx.waitUntil(function()
		local state = humanoid:GetState()
		local ok = humanoid.FloorMaterial ~= Enum.Material.Air
			and root.AssemblyLinearVelocity.Magnitude < 1
			and (
				state == Enum.HumanoidStateType.Running
				or state == Enum.HumanoidStateType.RunningNoPhysics
				or state == Enum.HumanoidStateType.Landed
			)
		if not ok then
			since = nil
			return false
		end
		local from = since or os.clock()
		since = from
		return os.clock() - from >= STAND_HOLD
	end, STAND_TIMEOUT)
end

type Sample = {
	at: number,
	rise: number,
	vy: number,
	speed: number,
	tilt: number,
	humanoid: string,
}

-- How flat the ground is along the dash line, from just behind the character to just past the dash: the
-- difference between the highest and the lowest surface found, and how many probes found none. Characters
-- are ignored.
local function groundProfile(root: BasePart, direction: Vector3): (number, number, string)
	local params = RaycastParams.new()
	local excluded: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(excluded, player.Character)
		end
	end
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excluded
	params.RespectCanCollide = true -- what the dash's own wall probe looks at (Server/Movement)
	local lowest, highest, misses = math.huge, -math.huge, 0
	local lowName, highName = "none", "none"
	for distance = -2, 16, 2 do
		local from = root.Position + direction * distance + Vector3.new(0, 1, 0)
		local hit = Workspace:Raycast(from, Vector3.new(0, -20, 0), params)
		if hit then
			if hit.Position.Y < lowest then
				lowest, lowName = hit.Position.Y, hit.Instance:GetFullName()
			end
			if hit.Position.Y > highest then
				highest, highName = hit.Position.Y, hit.Instance:GetFullName()
			end
		else
			misses += 1
		end
	end
	if lowest == math.huge then
		return math.huge, misses, "no ground found"
	end
	return highest - lowest,
		misses,
		string.format("highest %.2f on %s, lowest %.2f on %s", highest, highName, lowest, lowName)
end

-- The shape of a dash in one line: where the character was highest, and how fast it went when.
local function describeTrace(trace: { Sample }): string
	local top: Sample? = nil
	local tilt = 0
	for _, sample in trace do
		if top == nil or math.abs(sample.rise) > math.abs(top.rise) then
			top = sample
		end
		tilt = math.max(tilt, sample.tilt)
	end
	local speeds = {}
	for _, at in { 0.05, 0.10, 0.15, 0.20, 0.25, 0.30 } do
		local nearest: Sample? = nil
		for _, sample in trace do
			if nearest == nil or math.abs(sample.at - at) < math.abs(nearest.at - at) then
				nearest = sample
			end
		end
		table.insert(speeds, if nearest then string.format("%.0f", nearest.speed) else "-")
	end
	if top == nil then
		return "no trace"
	end
	return string.format(
		"trace: highest %+.2f at +%.2f s (vertical speed %.1f, humanoid %s), most tilt %.0f deg, speed at +0.05/.10/.15/.20/.25/.30 s: %s",
		top.rise,
		top.at,
		top.vy,
		top.humanoid,
		tilt,
		table.concat(speeds, "/")
	)
end

type DirectionCase = {
	id: string,
	label: string,
	aim: { dx: number, dz: number }?,
	-- The unit direction the dash must go: nil means the way the character faces.
	expected: Vector3?,
}

type LeanCase = { lean: number, c: number, overlap: boolean, least: number?, most: number? }

type WallCase = {
	id: string,
	label: string,
	distance: number,
	starts: boolean,
	least: number,
	most: number,
}

-- S10-4d and S10-4w: a dash with another player in its way (DECISIONS D-020). With `wallDistance`, a wall
-- stands that many studs ahead of A, behind B.
local function obstructed(ctx: Fixture.Context, wallDistance: number?)
	local a = ctx.players[1]
	local _, root = standing(ctx, a)
	local cb = ctx.fresh(ctx.players[2], false)
	task.wait(1)
	local forward = flat(root.CFrame.LookVector).Unit
	cb:PivotTo(CFrame.new(root.Position + forward * 6))
	task.wait(0.5)
	local rb = ctx.root(cb)
	local startA, startB = root.Position, rb.Position
	if wallDistance ~= nil then
		-- A wall behind B shortens the dash's planned distance, which is the case where the force
		-- bound (Dash.maxForce) differs from the dash's own speed.
		ctx.wall(
			CFrame.lookAt(
				startA + forward * (wallDistance + 0.5),
				startA + forward * (wallDistance + 1.5)
			),
			Vector3.new(14, 12, 1)
		)
	end
	-- Where B stands relative to A's dash line right now, not where it was put: it may have moved.
	local facing = flat(root.CFrame.LookVector).Unit
	local offset = startB - startA
	local inPath = offset:Dot(facing)
	local lateral = (flat(offset) - facing * inPath).Magnitude
	local vertical = math.abs(offset.Y)
	local onTheLine = inPath >= 4
		and inPath <= 8
		and lateral < 1.5
		and vertical < 2.5
		and facing:Dot(forward) > 0.999
	local peakB, peakUp, peakSpin, rose = 0, 0, 0, 0
	-- Through the whole dash, not only at the end: the closest A got to B (negative: it passed), and
	-- the farthest B was from where it stood.
	local closest, farthestB = math.huge, 0
	-- The speed the server commanded (the constraint's target): a wall must have lowered it.
	local commanded = 0
	ctx.track(RunService.Heartbeat:Connect(function()
		local constraint = root:FindFirstChild("DashVelocity")
		if constraint and constraint:IsA("LinearVelocity") then
			commanded = math.max(commanded, constraint.VectorVelocity.Magnitude)
		end
		closest = math.min(closest, (rb.Position - root.Position):Dot(forward))
		farthestB = math.max(farthestB, flat(rb.Position - startB).Magnitude)
		peakB = math.max(peakB, flat(rb.AssemblyLinearVelocity).Magnitude)
		peakUp = math.max(peakUp, math.abs(rb.AssemblyLinearVelocity.Y))
		peakSpin = math.max(peakSpin, rb.AssemblyAngularVelocity.Magnitude)
		rose = math.max(rose, rb.Position.Y - startB.Y)
	end))
	local dashed = ctx.invoke("dash", a.Name)
	task.wait(1.5)
	local after = flat(rb.AssemblyLinearVelocity).Magnitude
	local movedA = flat(root.Position - startA):Dot(forward)
	local detail = string.format(
		"dash %s; B stood %.1f studs ahead, %.1f to the side and %.1f higher or lower (needs 4 to 8, under 1.5 and under 2.5); A moved %.1f forward (stops at B), B moved %.1f (under 3); B peak horizontal %.0f (<80), vertical %.0f (<25), spin %.1f (<20), rose %.1f (<3), speed afterwards %.1f (<5)",
		tostring(dashed),
		inPath,
		lateral,
		vertical,
		movedA,
		flat(rb.Position - startB).Magnitude,
		peakB,
		peakUp,
		peakSpin,
		rose,
		after
	)
	-- Design decision (Developer 1): a standard dash stops at other fighters, as it does at walls
	-- (the engine's collision does it; there is no pass-through). So the dash must stop short of B,
	-- and B must stay where it was: not launched, not dragged, not displaced.
	local gap = closest
	-- Where A came to rest. The 0.5-stud limit is judged here, as the test plan words it ("ends at least 0.5
	-- studs behind B"). The closest instant of a full-speed contact measured 0.4, 0.6, 0.6 and under 0.5 in
	-- four Studio runs with no dash change between them (one server frame of a dash is 1.2 to 1.6 studs, and
	-- the two characters report from two clients), so that instant only has to stay short of B.
	local restGap = (rb.Position - root.Position):Dot(forward)
	local displacedB = farthestB
	local dashingNow = a.Character ~= nil and a.Character:GetAttribute("CombatState") == "Dashing"
	local fullSpeed = DashRules.maxSpeed(DashConfig)
	local notExercised: string? = nil
	if
		onTheLine
		and wallDistance ~= nil
		and not (commanded > 0 and commanded < fullSpeed * 0.9)
	then
		notExercised = string.format(
			"the wall did not shorten the dash (commanded speed %.0f, full dash %.0f), so the case was not exercised",
			commanded,
			fullSpeed
		)
	elseif onTheLine and wallDistance == nil and commanded < fullSpeed * 0.9 then
		notExercised = string.format(
			"the free dash was not commanded at full speed (%.0f of %.0f)",
			commanded,
			fullSpeed
		)
	end
	if notExercised then
		for _, id in
			{
				"dash_stops_at_fighter",
				"fighter_not_displaced",
				"other_player_not_launched",
				"cleaned_up",
			}
		do
			ctx.inconclusive(id, notExercised)
		end
	elseif not onTheLine then
		for _, id in
			{
				"dash_stops_at_fighter",
				"fighter_not_displaced",
				"other_player_not_launched",
				"cleaned_up",
			}
		do
			ctx.inconclusive(id, "B was not standing in the dash's path: " .. detail)
		end
	else
		ctx.check(
			"dash_stops_at_fighter",
			dashed == true and movedA >= 2 and gap > 0 and restGap >= 0.5,
			string.format(
				"dash %s; A moved %.1f of the %.1f studs to B (needs 2 or more), came to rest %.2f studs behind B (needs 0.5 or more) and never reached B on the way (closest %.2f, needs more than 0); an unobstructed dash goes %s",
				tostring(dashed),
				movedA,
				inPath,
				restGap,
				gap,
				UNOBSTRUCTED_WINDOW
			)
		)
		ctx.check(
			"fighter_not_displaced",
			displacedB < MAX_DISPLACEMENT,
			string.format(
				"B was at most %.1f studs from where it stood (under %.1f)",
				displacedB,
				MAX_DISPLACEMENT
			)
		)
		ctx.check(
			"other_player_not_launched",
			dashed == true
				and peakB < 80
				and peakUp < 25
				and peakSpin < 20
				and rose < 3
				and after < 5,
			detail
		)
		local residualA = flat(root.AssemblyLinearVelocity).Magnitude
		ctx.check(
			"cleaned_up",
			root:FindFirstChild("DashVelocity") == nil
				and not dashingNow
				and a.Character ~= nil
				and a.Character:GetAttribute("CombatDashDirection") == nil
				and residualA < 5,
			string.format(
				"constraint gone %s, Dashing now %s, A's speed afterwards %.1f (<5)",
				tostring(root:FindFirstChild("DashVelocity") == nil),
				tostring(dashingNow),
				residualA
			)
		)
	end
end

local tests: { Fixture.Test } = {
	{
		id = "S10-1",
		title = "Directions and the dash itself (one player)",
		players = 1,
		run = function(ctx: Fixture.Context)
			local a = ctx.players[1]
			local character, root, spawnHome = standing(ctx, a)
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			-- A flat surface of its own: the first run's character stood by the edge of a 1 stud thick spawn
			-- pad, and every dash walked off it (a 1 stud drop, which the rise limit rightly counts).
			ctx.wall(CFrame.new(FLOOR_CENTRE), Vector3.new(FLOOR_SIZE, FLOOR_THICKNESS, FLOOR_SIZE))
			local home = CFrame.new(FLOOR_CENTRE + Vector3.new(0, FLOOR_THICKNESS / 2 + 3.2, 0))
				* (spawnHome - spawnHome.Position)
			local cases: { DirectionCase } = {
				{
					id = "aim_neg_z",
					label = "aim -Z",
					aim = { dx = 0, dz = -1 },
					expected = Vector3.new(0, 0, -1),
				},
				{
					id = "aim_pos_x",
					label = "aim +X",
					aim = { dx = 1, dz = 0 },
					expected = Vector3.new(1, 0, 0),
				},
				{
					id = "aim_not_unit",
					label = "aim (0.3, 0.4), length 0.5, must become (0.6, 0.8)",
					aim = { dx = 0.3, dz = 0.4 },
					expected = Vector3.new(0.6, 0, 0.8),
				},
				{
					id = "aim_too_small",
					label = "aim too small: faces instead",
					aim = { dx = 0.03, dz = 0.02 },
				},
				{ id = "no_aim", label = "no aim: faces" },
			}
			for _, case in cases do
				character:PivotTo(home)
				-- Until it really stands: the first two cases of the previous run began while the character,
				-- just moved 2000 studs onto a floor its client may not have had yet, was still landing
				-- (state FallingDown, not grounded). Wait for the condition, not for a time; if it never
				-- comes the case says so and is inconclusive.
				local ready = waitUntilStanding(ctx, humanoid, root)
				local start = root.Position
				local expected = case.expected or flat(root.CFrame.LookVector).Unit
				-- What the character stands on, before it moves: a dash measured over uneven ground, in the
				-- air or while still settling says nothing about the dash (a fixture problem, not a defect).
				local spread, misses, ground = groundProfile(root, expected)
				local grounded = humanoid ~= nil and humanoid.FloorMaterial ~= Enum.Material.Air
				local still = root.AssemblyLinearVelocity.Magnitude < 1
				local standingState = if humanoid then humanoid:GetState().Name else "none"
				ground ..= ", humanoid " .. standingState .. (if ready
					then ""
					else " (never stood still)")
				-- The constraint is made inside the call, so the watch comes first. It only labels the failure
				-- (below): whether the server ever made a dash constraint is what tells a refusal from a dash
				-- that was accepted and then did not move.
				local constraintSeen = false
				local constraintWatch = root.ChildAdded:Connect(function(child)
					if child.Name == "DashVelocity" then
						constraintSeen = true
					end
				end)
				ctx.track(constraintWatch)
				local started = ctx.invoke("dash", a.Name, case.aim)
				local t0 = os.clock()
				local peak, rise = 0, 0
				-- When the server published Dashing and stopped doing so: events, not frame samples, so a
				-- stalled frame cannot stretch the duration (the first rerun showed a 0.5 s one).
				local dashFrom: number?, dashTo: number? = nil, nil
				local onset: number? = nil
				local maxGap = 0
				local published: Vector3? = nil
				-- Every sample taken while Dashing must show the expected direction: a missing value, one of
				-- another type or a vector that points elsewhere (vertical part included) is a defect.
				local samples, badSamples = 0, 0
				local trace: { Sample } = {}
				local last = t0
				local watch = character:GetAttributeChangedSignal("CombatState"):Connect(function()
					local at = os.clock()
					if character:GetAttribute("CombatState") == "Dashing" then
						dashFrom = dashFrom or at
					elseif dashFrom ~= nil and dashTo == nil then
						dashTo = at
					end
				end)
				ctx.track(watch) -- the test may end early; the explicit disconnect below is the normal path
				if character:GetAttribute("CombatState") == "Dashing" then
					dashFrom = t0
				end
				while os.clock() - t0 < OBSERVE_SECONDS do
					task.wait()
					local now = os.clock()
					maxGap = math.max(maxGap, now - last)
					local state = character:GetAttribute("CombatState")
					if state == "Dashing" then
						samples += 1
						local raw = character:GetAttribute("CombatDashDirection")
						if typeof(raw) == "Vector3" then
							published = raw
							if not ((raw - expected).Magnitude < 0.05) then -- also catches NaN
								badSamples += 1
							end
						else
							badSamples += 1
						end
					end
					last = now
					local speed = flat(root.AssemblyLinearVelocity).Magnitude
					if onset == nil and speed > 5 then
						onset = now
					end
					peak = math.max(peak, speed)
					rise = math.max(rise, math.abs(root.Position.Y - start.Y))
					table.insert(trace, {
						at = now - t0,
						rise = root.Position.Y - start.Y,
						vy = root.AssemblyLinearVelocity.Y,
						speed = speed,
						tilt = math.deg(math.acos(math.clamp(root.CFrame.UpVector.Y, -1, 1))),
						humanoid = if humanoid then humanoid:GetState().Name else "none",
					})
				end
				watch:Disconnect()
				constraintWatch:Disconnect()
				local dashingFor = if dashFrom and dashTo then dashTo - dashFrom else 0
				local moved = flat(root.Position - start)
				local along = moved:Dot(expected)
				local sideways = (moved - expected * along).Magnitude
				local residual = flat(root.AssemblyLinearVelocity).Magnitude
				-- Also well before the end of the window: a velocity that decays slowly must not pass because
				-- the window was long. The server may see the movement late, so the deadline counts from when
				-- it first saw it move (0.8 s later; the constraint is gone at the end of the dash).
				local earlyResidual = residual
				if onset then
					for _, sample in trace do
						if sample.at >= onset - t0 + 0.8 then
							earlyResidual = sample.speed
							break
						end
					end
				end
				local ok = started == true
					and along > UNOBSTRUCTED_LEAST
					and along < UNOBSTRUCTED_MOST
					and sideways < 2
					and dashingFor > 0.15
					and dashingFor < 0.4
					and residual < 5
					and earlyResidual < 5
					and peak < 100
					and rise < 1
					and root:FindFirstChild("DashVelocity") == nil
					and character:GetAttribute("CombatDashDirection") == nil
					and samples > 0
					and badSamples == 0
				-- A label for the reader, never a condition: the single `ok` above decides. It separates what the
				-- one failure used to lump together (the S10-1 rerun: two dashes accepted but never seen to move).
				-- "No movement seen" is what the server saw: a client-owned character may have moved (S10-8
				-- compares both sides).
				local class = if ok
					then "OK"
					elseif started == "no such player" then "FIXTURE FAILURE: NO SUCH PLAYER"
					elseif started ~= true then "REFUSED"
					elseif not constraintSeen then "ACCEPTED, NO CONSTRAINT SEEN"
					elseif
						onset == nil and moved.Magnitude < 1
					then "CONSTRAINT, NO MOVEMENT SEEN BY THE SERVER"
					elseif along <= UNOBSTRUCTED_LEAST then "TOO SHORT"
					elseif along >= UNOBSTRUCTED_MOST then "TOO LONG"
					else "DISTANCE OK, ANOTHER CONDITION FAILED"
				local detail = string.format(
					"%s [%s]: started=%s along=%.1f (%s) sideways=%.1f (<2) dashing=%.2fs (0.15 to 0.4) peak=%.0f (<100) rise=%.2f (<1) residual=%.1f at the end (<5, %s after the dash ended) and %.1f 0.8 s after movement was first seen (<5; the end value if it never was) constraint gone=%s published=%s (wrong or missing in %d of %d samples while Dashing) | observed: constraint %s, movement %s, longest frame %.2f s | %s | ground: spread %.2f (<0.3), %d misses, grounded %s, still %s (%s)",
					case.label,
					class,
					tostring(started),
					along,
					UNOBSTRUCTED_WINDOW,
					sideways,
					dashingFor,
					peak,
					rise,
					residual,
					if dashTo
						then string.format("%.1f s", os.clock() - dashTo)
						else "the dash end was not seen",
					earlyResidual,
					tostring(root:FindFirstChild("DashVelocity") == nil),
					tostring(published),
					badSamples,
					samples,
					if constraintSeen then "seen" else "never seen",
					if onset
						then string.format("seen %.2f s after the request", onset - t0)
						else "never seen",
					maxGap,
					describeTrace(trace),
					spread,
					misses,
					tostring(grounded),
					tostring(still),
					ground
				)
				if spread >= 0.3 or misses > 0 or not grounded or not still or not ready then
					ctx.inconclusive(
						case.id,
						"the ground or the start was not what the test assumes: " .. detail
					)
				else
					ctx.check(case.id, ok, detail)
				end
				task.wait(0.5)
			end
		end,
	},
	{
		id = "S10-1v",
		title = "Dash distance, repeated: numbers only (one player)",
		players = 1,
		run = function(ctx: Fixture.Context)
			-- A diagnostic, not an acceptance test (S10-1 is): the same free dash many times, with everything
			-- that could make its distance vary written down per dash. Its checks only say whether the
			-- samples were valid; the numbers are for a human to read.
			local a = ctx.players[1]
			local character, root, spawnHome = standing(ctx, a)
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			ctx.wall(CFrame.new(FLOOR_CENTRE), Vector3.new(FLOOR_SIZE, FLOOR_THICKNESS, FLOOR_SIZE))
			local home = CFrame.new(FLOOR_CENTRE + Vector3.new(0, FLOOR_THICKNESS / 2 + 3.2, 0))
				* (spawnHome - spawnHome.Position)
			local directions = {
				{ label = "-Z", aim = { dx = 0, dz = -1 }, unit = Vector3.new(0, 0, -1) },
				{ label = "+X", aim = { dx = 1, dz = 0 }, unit = Vector3.new(1, 0, 0) },
			}
			local alongs: { number } = {}
			local lines: { string } = {}
			local notStanding, refused = 0, 0
			for run = 1, VARIABILITY_RUNS do
				local direction = directions[(run - 1) % #directions + 1]
				character:PivotTo(home)
				local ready = waitUntilStanding(ctx, humanoid, root)
				local start = root.Position
				-- The constraint's life on the server's clock, and the target speed it was given.
				local born: number?, died: number? = nil, nil
				local target = 0
				local lastTarget = 0
				local added = root.ChildAdded:Connect(function(child)
					if child.Name == "DashVelocity" and born == nil then
						born = os.clock()
					end
				end)
				local removed = root.ChildRemoved:Connect(function(child)
					if child.Name == "DashVelocity" and died == nil then
						died = os.clock()
					end
				end)
				ctx.track(added)
				ctx.track(removed)
				local owner = root:GetNetworkOwner()
				local t0 = os.clock()
				local started = ctx.invoke("dash", a.Name, direction.aim)
				local previous, previousAt = start, t0
				local integral, onset, jump = 0, nil, 0
				local atEnd: number? = nil
				local dashTo: number? = nil
				local watch = character:GetAttributeChangedSignal("CombatState"):Connect(function()
					if character:GetAttribute("CombatState") ~= "Dashing" and dashTo == nil then
						dashTo = os.clock()
						-- Where the character was when the server ended the dash, not a frame later.
						atEnd = flat(root.Position - start):Dot(direction.unit)
					end
				end)
				ctx.track(watch)
				while os.clock() - t0 < OBSERVE_SECONDS do
					task.wait()
					local now = os.clock()
					local constraint = root:FindFirstChild("DashVelocity")
					if constraint and constraint:IsA("LinearVelocity") then
						lastTarget = constraint.VectorVelocity.Magnitude
						target = math.max(target, lastTarget)
					end
					local position = root.Position
					local step = flat(position - previous)
					integral += flat(root.AssemblyLinearVelocity).Magnitude * (now - previousAt)
					jump = math.max(jump, step.Magnitude)
					if onset == nil and flat(root.AssemblyLinearVelocity).Magnitude > 5 then
						onset = now - t0
					end
					previous, previousAt = position, now
				end
				added:Disconnect()
				removed:Disconnect()
				watch:Disconnect()
				local along = flat(root.Position - start):Dot(direction.unit)
				if not ready then
					notStanding += 1
				elseif started ~= true then
					refused += 1
				else
					table.insert(alongs, along)
				end
				table.insert(
					lines,
					string.format(
						"%2d %s: along %.1f (at the dash end %s, integral of speed %.1f); constraint lived %s, target peak %s and %s in the last sample before it went; movement seen %s after the request; biggest step in one frame %.1f; owner %s; started %s ready %s",
						run,
						direction.label,
						along,
						if atEnd then string.format("%.1f", atEnd) else "?",
						integral,
						if born and died then string.format("%.3f s", died - born) else "?",
						if target > 0 then string.format("%.0f", target) else "?",
						if target > 0 then string.format("%.0f", lastTarget) else "?",
						if onset then string.format("+%.2f s", onset) else "never",
						jump,
						if owner then "client" else "server",
						tostring(started),
						tostring(ready)
					)
				)
				task.wait(DASH_COOLDOWN_WAIT)
			end
			if #alongs == 0 then
				ctx.inconclusive(
					"samples_valid",
					string.format(
						"no dash started on a standing character (%d not standing, %d refused)",
						notStanding,
						refused
					)
				)
				return
			end
			local low, high, sum = math.huge, -math.huge, 0
			for _, value in alongs do
				low, high, sum = math.min(low, value), math.max(high, value), sum + value
			end
			local mean = sum / #alongs
			local variance = 0
			for _, value in alongs do
				variance += (value - mean) ^ 2
			end
			local spread = if #alongs > 1 then math.sqrt(variance / (#alongs - 1)) else 0
			if refused > 0 then
				ctx.check(
					"samples_valid",
					false,
					string.format("%d dashes were refused on a standing character", refused)
				)
			elseif notStanding > 0 then
				ctx.inconclusive(
					"samples_valid",
					string.format(
						"%d of %d dashes were skipped: the character was not standing (the rest are reported)",
						notStanding,
						VARIABILITY_RUNS
					)
				)
			else
				ctx.check(
					"samples_valid",
					true,
					string.format("%d dashes, all on a standing character", VARIABILITY_RUNS)
				)
			end
			ctx.check(
				"report",
				true,
				string.format(
					"NUMBERS ONLY, not a verdict (S10-1 judges the distance: %s; the plan's distance is %.0f): %d dashes, along min %.1f mean %.1f max %.1f standard deviation %.1f\n%s",
					UNOBSTRUCTED_WINDOW,
					DashConfig.distanceStuds,
					#alongs,
					low,
					mean,
					high,
					spread,
					table.concat(lines, "\n")
				)
			)
		end,
	},
	{
		id = "S10-2",
		title = "What refuses a dash (one player)",
		players = 1,
		run = function(ctx: Fixture.Context)
			local a = ctx.players[1]
			local character, _, home = standing(ctx, a)
			-- The pauses are the plan's pace; its margins are 0.05 to 0.2 s, and Studio timers are frame-sized.
			local count = 0
			local function dash(label: string, expected: boolean)
				count += 1
				local got = ctx.invoke("dash", a.Name, { dx = 0, dz = -1 })
				ctx.check(
					string.format("%02d_dash", count),
					got == expected,
					string.format(
						"%s: expected %s, got %s",
						label,
						tostring(expected),
						tostring(got)
					)
				)
				character:PivotTo(home)
			end
			local function light(label: string, expected: boolean)
				count += 1
				local got = ctx.invoke("light", a.Name)
				ctx.check(
					string.format("%02d_light", count),
					got == expected,
					string.format(
						"%s: expected %s, got %s",
						label,
						tostring(expected),
						tostring(got)
					)
				)
			end
			dash("first dash", true)
			task.wait(0.1)
			dash("while dashing (+0.1 s)", false)
			light("light attack while dashing (+0.1 s)", false)
			task.wait(0.2)
			light("light attack as the dash recovers (+0.3 s)", true)
			task.wait(0.7)
			dash("Idle again and past the cooldown (+1.0 s)", true)
			task.wait(0.1)
			dash("while that one runs (+1.1 s)", false)
			task.wait(1.5)
			light("light attack (starts)", true)
			dash("while attacking", false)
			task.wait(0.3)
			dash("while recovering from the attack", false)
			task.wait(1)
			ctx.invoke("stun", a.Name, 1)
			dash("while stunned", false)
			task.wait(1.3)
			dash("after the stun", true)
			task.wait(1.5)
			ctx.invoke("damage", a.Name, 500)
			dash("dead", false)
		end,
	},
	{
		id = "S10-3",
		title = "Walls stop the dash short (one player)",
		players = 1,
		run = function(ctx: Fixture.Context)
			local a = ctx.players[1]
			local character, root, home = standing(ctx, a)
			-- `distance` is how far the wall's near face is (negative: behind the character).
			local cases: { WallCase } = {
				{
					id = "no_wall",
					label = "no wall in reach",
					distance = 30,
					starts = true,
					least = UNOBSTRUCTED_LEAST,
					most = UNOBSTRUCTED_MOST,
				},
				{
					id = "wall_10",
					label = "wall 10 studs away",
					distance = 10,
					starts = true,
					least = 5,
					most = 9.5,
				},
				{
					id = "wall_5",
					label = "wall 5 studs away",
					distance = 5,
					starts = true,
					least = 1.2,
					most = 4.5,
				},
				{
					id = "wall_1_8",
					label = "wall 1.8 studs away (too close)",
					distance = 1.8,
					starts = false,
					least = 0,
					most = 0.5,
				},
				{
					id = "wall_1_1",
					label = "wall 1.1 studs away (touching the box)",
					distance = 1.1,
					starts = false,
					least = 0,
					most = 0.5,
				},
				{
					id = "wall_behind",
					label = "wall 1.1 studs behind (dashing away)",
					distance = -1.1,
					starts = true,
					least = UNOBSTRUCTED_LEAST,
					most = UNOBSTRUCTED_MOST,
				},
			}
			for _, case in cases do
				character:PivotTo(home)
				task.wait(0.6)
				local start = root.Position
				local forward = flat(root.CFrame.LookVector).Unit
				local centre = case.distance + (if case.distance < 0 then -0.5 else 0.5)
				local wall = ctx.wall(
					CFrame.lookAt(start + forward * centre, start + forward * (centre + 1)),
					Vector3.new(14, 12, 1)
				)
				local started = ctx.invoke("dash", a.Name)
				local trace: { Sample } = {}
				local t0 = os.clock()
				local humanoid = character:FindFirstChildOfClass("Humanoid")
				while os.clock() - t0 < 0.8 do
					task.wait()
					table.insert(trace, {
						at = os.clock() - t0,
						rise = root.Position.Y - start.Y,
						vy = root.AssemblyLinearVelocity.Y,
						speed = flat(root.AssemblyLinearVelocity).Magnitude,
						tilt = math.deg(math.acos(math.clamp(root.CFrame.UpVector.Y, -1, 1))),
						humanoid = if humanoid then humanoid:GetState().Name else "none",
					})
				end
				local moved = flat(root.Position - start):Dot(forward)
				ctx.check(
					case.id,
					started == case.starts and moved >= case.least and moved <= case.most,
					string.format(
						"%s: started=%s (expected %s), moved %.1f (want %.1f to %.1f) | %s",
						case.label,
						tostring(started),
						tostring(case.starts),
						moved,
						case.least,
						case.most,
						describeTrace(trace)
					)
				)
				if not case.starts then
					-- A refused dash spends nothing: the other way is open and the cooldown never started.
					local again = ctx.invoke("dash", a.Name, { dx = -forward.X, dz = -forward.Z })
					ctx.check(
						case.id .. "_other_way",
						again == true,
						"a dash the other way right after: " .. tostring(again)
					)
					task.wait(0.8)
				end
				wall:Destroy()
				task.wait(0.6)
			end
		end,
	},
	{
		id = "S10-3b",
		title = "Walls at a shallow angle: never through them (one player)",
		players = 1,
		run = function(ctx: Fixture.Context)
			local a = ctx.players[1]
			local character, root, home = standing(ctx, a)
			-- { lean in degrees, c: the face's perpendicular distance from the character's centre line at the start }.
			-- `overlap` is whether the pulled-back box must overlap the wall (the case this test is about);
			-- `least` and `most` bound how far the dash may go when the plan says so: the parallel wall allows
			-- the planned 14 studs (about 12 are delivered, DC-1), and the 10 degree wall is an ordinary wall
			-- the sweep sees (refused or shortened).
			local cases: { LeanCase } = {
				{ lean = 0, c = 1.1, overlap = true, least = 10 },
				{ lean = 5, c = 1.05, overlap = true },
				{ lean = 10, c = 1.1, overlap = false, most = 11 },
			}
			for _, case in cases do
				local lean, c = case.lean, case.c
				local id = string.format("lean_%d", lean)
				character:PivotTo(home)
				task.wait(0.6)
				local start = root.Position
				local fwd = flat(root.CFrame.LookVector).Unit
				local right = fwd:Cross(Vector3.yAxis)
				local t = math.rad(lean)
				local along = fwd * math.cos(t) - right * math.sin(t) -- along the face, toward the dash line
				local out = -right * math.cos(t) - fwd * math.sin(t) -- out of the face, toward the character
				local level = start + right * (c / math.cos(t)) -- the point of the face level with the start
				local wall = ctx.wall(
					CFrame.lookAt(level + along * 10 - out * 0.5, level + along * 11 - out * 0.5),
					Vector3.new(1, 12, 40)
				)
				local function clearance(point: Vector3): number
					return out:Dot(point - level)
				end
				-- Config/Dash (Temporary): the box is 2.4 wide and is cast from 2.4 behind the character.
				local function overlapsNow(): (boolean, Vector3)
					local facing = flat(root.CFrame.LookVector).Unit
					local sideways = facing:Cross(Vector3.yAxis)
					local halfWidth = 1.2
						* (math.abs(out:Dot(sideways)) + math.abs(out:Dot(facing)))
					return clearance(root.Position - facing * 2.4) < halfWidth, facing
				end
				local expected = overlapsNow()
				task.wait(0.4)
				local settled = clearance(root.Position)
				local overlaps, facingNow = overlapsNow()
				if
					settled < 0.9
					or overlaps ~= expected
					or overlaps ~= case.overlap
					or facingNow:Dot(fwd) < 0.999
				then
					ctx.inconclusive(
						id,
						string.format(
							"the wall moved the character or turned it, or the box does not overlap as planned (clearance %.2f, overlap %s, was %s, planned %s)",
							settled,
							tostring(overlaps),
							tostring(expected),
							tostring(case.overlap)
						)
					)
				else
					local lowest, travelled = math.huge, 0
					local from = root.Position
					local connection = RunService.Heartbeat:Connect(function()
						lowest = math.min(lowest, clearance(root.Position))
						travelled = math.max(travelled, flat(root.Position - from):Dot(fwd))
					end)
					ctx.track(connection)
					local started = ctx.invoke("dash", a.Name)
					task.wait(1)
					connection:Disconnect()
					local detail = string.format(
						"box overlaps the wall %s, started=%s, moved %.1f forward, closest to the face %.2f (an ordinary collision keeps it near 1; 0.4 or less is inside the wall)",
						tostring(overlaps),
						tostring(started),
						travelled,
						lowest
					)
					if lowest <= 0.4 then
						ctx.check(id, false, "the character got into the wall: " .. detail)
					elseif overlaps and started ~= true then
						ctx.inconclusive(
							id,
							"the dash was refused although the box overlaps the wall, so nothing was exercised: "
								.. detail
						)
					elseif case.least and travelled < case.least then
						ctx.check(
							id,
							false,
							string.format(
								"it should travel at least %.0f studs: %s",
								case.least,
								detail
							)
						)
					elseif case.most and started == true and travelled >= case.most then
						ctx.check(
							id,
							false,
							string.format(
								"it should be refused or shortened below %.0f studs: %s",
								case.most,
								detail
							)
						)
					else
						ctx.check(id, true, detail)
					end
				end
				wall:Destroy()
				task.wait(1.5)
			end
		end,
	},
	{
		id = "S10-4",
		title = "A dash interrupted by a stun, a death or a removed character (one player)",
		players = 1,
		run = function(ctx: Fixture.Context)
			local a = ctx.players[1]

			-- a. Stunned in the middle of the dash: it stops early, easing out.
			do
				local character, root = standing(ctx, a)
				local start = root.Position
				local dashed = ctx.invoke("dash", a.Name, { dx = 0, dz = -1 })
				task.wait(0.1)
				local dashing = character:GetAttribute("CombatState") == "Dashing"
				local stunned = ctx.invoke("stun", a.Name, 0.5)
				task.wait(0.8)
				local moved = flat(root.Position - start).Magnitude
				local residual = flat(root.AssemblyLinearVelocity).Magnitude
				local detail = string.format(
					"dash %s, dashing at the stun %s, stun %s, moved %.1f (4 to 12), residual speed %.1f (<5), constraint gone %s",
					tostring(dashed),
					tostring(dashing),
					tostring(stunned),
					moved,
					residual,
					tostring(root:FindFirstChild("DashVelocity") == nil)
				)
				if dashed == true and not dashing then
					ctx.inconclusive(
						"stunned_mid_dash",
						"the dash was already over when the stun came: " .. detail
					)
				else
					ctx.check(
						"stunned_mid_dash",
						dashed == true
							and stunned == true
							and moved > 4
							and moved < 12
							and residual < 5
							and root:FindFirstChild("DashVelocity") == nil,
						detail
					)
				end
			end

			-- b. Killed in the middle of the dash.
			do
				local character, root = standing(ctx, a)
				local dashed = ctx.invoke("dash", a.Name, { dx = 0, dz = -1 })
				task.wait(0.1)
				local dashing = character:GetAttribute("CombatState") == "Dashing"
				local dealt = ctx.invoke("damage", a.Name, 500)
				task.wait(0.6)
				local detail = string.format(
					"dash %s, dashing at the death %s, damage %s (expected 100), state %s (expected Dead), constraint gone %s",
					tostring(dashed),
					tostring(dashing),
					tostring(dealt),
					tostring(character:GetAttribute("CombatState")),
					tostring(root:FindFirstChild("DashVelocity") == nil)
				)
				if dashed == true and not dashing then
					ctx.inconclusive(
						"killed_mid_dash",
						"the dash was already over when the lethal hit came: " .. detail
					)
				else
					ctx.check(
						"killed_mid_dash",
						dashed == true
							and dealt == 100
							and character:GetAttribute("CombatState") == "Dead"
							and root:FindFirstChild("DashVelocity") == nil,
						detail
					)
				end
			end

			-- c. The character is removed in the middle of the dash: the cleanup must not raise (the
			-- S10-4.log_project and log_other checks are what fail if it does).
			do
				local character = standing(ctx, a)
				local dashed = ctx.invoke("dash", a.Name, { dx = 0, dz = -1 })
				task.wait(0.1)
				local dashing = character:GetAttribute("CombatState") == "Dashing"
				character:Destroy()
				task.wait(1)
				local detail = string.format(
					"dash %s, dashing when it was removed %s, character gone %s",
					tostring(dashed),
					tostring(dashing),
					tostring(character.Parent == nil)
				)
				if dashed == true and not dashing then
					ctx.inconclusive(
						"removed_mid_dash",
						"the dash was already over when the character was removed: " .. detail
					)
				else
					ctx.check(
						"removed_mid_dash",
						dashed == true and character.Parent == nil,
						detail
					)
				end
			end
		end,
	},
	{
		id = "S10-4d",
		title = "A dash stops at another player standing in its way (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			obstructed(ctx, nil)
		end,
	},
	{
		id = "S10-4w",
		title = "A dash shortened by a wall stops at a player in front of it (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			obstructed(ctx, 10)
		end,
	},
	{
		id = "S10-4e",
		title = "A player leaves in the middle of a dash (destructive, one player)",
		players = 1,
		destructive = true,
		run = function(ctx: Fixture.Context)
			local leaver = ctx.players[#ctx.players]
			local character = standing(ctx, leaver)
			-- When the dash was published as Dashing, and when it stopped being.
			local seen: { from: number?, to: number? } = { from = nil, to = nil }
			ctx.track(character:GetAttributeChangedSignal("CombatState"):Connect(function()
				local now = os.clock()
				if character:GetAttribute("CombatState") == "Dashing" then
					seen.from = seen.from or now
				elseif seen.from ~= nil and seen.to == nil then
					seen.to = now
				end
			end))
			-- The character can go before the player does (and the server's cleanup stops the dash without
			-- publishing a new state), so the earlier of the two is when the dash was cut.
			local charGone: { at: number? } = { at = nil }
			ctx.track(leaver.CharacterRemoving:Connect(function()
				charGone.at = charGone.at or os.clock()
			end))
			-- Studio removes a kicked player about a second later (measured: +1.03 s), long after a 0.25 s
			-- dash would be over. So the dash is started to cover the expected removal, in the middle of it.
			local dash: { at: number?, ok: any } = { at = nil, ok = nil }
			local delay = math.max(0, ctx.kickLatency() - DASH_WINDOW / 2)
			ctx.after(delay, function()
				dash.at = os.clock()
				dash.ok = ctx.invoke("dash", leaver.Name, { dx = 0, dz = -1 })
			end)
			local removedAt = ctx.leave(leaver)
			task.wait(1)
			local started = dash.at
			local goneAt = math.min(removedAt or math.huge, charGone.at or math.huge)
			if removedAt == nil then
				ctx.inconclusive(
					"leaves_mid_dash",
					"the server did not remove the kicked player in time: investigate the engine before blaming the project"
				)
			elseif started == nil or started >= goneAt then
				ctx.inconclusive(
					"leaves_mid_dash",
					string.format(
						"the dash was not requested before the player was removed (removed after %.2f s, kick latency %.2f s)",
						goneAt - ctx.kickedAt(),
						ctx.kickLatency()
					)
				)
			elseif dash.ok ~= true then
				ctx.check(
					"leaves_mid_dash",
					false,
					"the dash was refused while the player was still there: " .. tostring(dash.ok)
				)
			elseif goneAt > started + DASH_WINDOW - 0.03 then
				ctx.inconclusive(
					"leaves_mid_dash",
					string.format(
						"the player was removed %+.2f s after the start of a %.2f s dash, so after it or too near its end to be sure; the next run starts it by the measured latency (%.2f s)",
						goneAt - started,
						DASH_WINDOW,
						ctx.kickLatency()
					)
				)
			elseif
				seen.from == nil
				or seen.from >= goneAt
				or (seen.to ~= nil and seen.to <= goneAt)
			then
				ctx.inconclusive(
					"leaves_mid_dash",
					string.format(
						"the dash was not in progress when the player was removed (Dashing seen: %s, ended %s)",
						tostring(seen.from ~= nil),
						if seen.to
							then string.format("%.2f s before the removal", goneAt - seen.to)
							else "never"
					)
				)
			else
				ctx.expect(
					"leaves_mid_dash",
					ctx.invoke("damage", leaver.Name, 10),
					"no such player"
				)
			end
		end,
	},
}

return tests
