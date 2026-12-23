--!strict
--[[
	The Awakened ways of moving and their specials (Config/UltModes, Shared/UltModeRules). A mode begins when the Awakening's
	cutscene lets its fighter go and ends with the Awakening, with the fighter, or with the class; whatever it changed goes
	back then: the pace, the height off the ground, the motor.

	Who moves the body. Its owner's client simulates it, as always. On the ground a mode is a pace and a hip height, which
	the owner's Humanoid follows with no delay. In the air it is one LinearVelocity on the root, bounded by the body's mass,
	which this module steers from the direction the Humanoid reports and from what the player holds (RiseStart, SinkStart).
	Every push is the server's own, so the movement check (Server/MotionGuard) is told. Clients only ask; nothing here
	takes a place, a speed or a hit from one.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ClashService = require(script.Parent.ClashService)
local Combat = require(script.Parent.Combat)
local Contract = require(ReplicatedStorage.Shared.Net.Contract)
local DashRules = require(ReplicatedStorage.Shared.Dash)
local MotionGuard = require(script.Parent.MotionGuard)
local Movement = require(script.Parent.Movement)
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local UltModeConfig = require(ReplicatedStorage.Shared.Config.UltModes)
local UltModeRules = require(ReplicatedStorage.Shared.UltModeRules)
local UltRules = require(ReplicatedStorage.Shared.UltRules)
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)
local WorldShape = require(ReplicatedStorage.Shared.World.WorldShape)

type Motor = { attachment: Attachment, drive: LinearVelocity }
type Dive = { at: Vector3, goAt: number, endsAt: number }
type Zip = { velocity: Vector3, endsAt: number }
type Frost = { at: Vector3, untilTime: number }
type Body = {
	player: Player,
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	class: string,
	mode: UltModeConfig.Mode,
	since: number, -- server time
	hip: number, -- the hip height to give back
	readyAt: number, -- os.clock of the special
	rise: boolean,
	sink: boolean,
	boostUntil: number,
	boostAt: number, -- the next boost
	motor: Motor?,
	velocity: UltModeRules.Vec,
	dive: Dive?,
	zip: Zip?,
	frost: { Frost },
	beat: number,
}

local STEP = 1 / 30 -- a rate, not a delay
local FORCE_PER_MASS = 1400
local GRANT = 0.6 -- seconds past every push that travel is still the server's doing
local RIM = 26 -- studs inside the valley's ring where a flight is turned back

local UltModes = {}

local bodies: { [Player]: Body } = {}
local starting: { [Player]: thread } = {}
local waited = 0

local function vec(v: Vector3): UltModeRules.Vec
	return { x = v.X, y = v.Y, z = v.Z }
end

local function tell(body: Body, move: string, at: Vector3, to: Vector3?, seconds: number?)
	Combat.announce(
		Presentation.ultMove(
			body.player.UserId,
			move,
			at.X,
			at.Y,
			at.Z,
			if to then to.X else nil,
			if to then to.Y else nil,
			if to then to.Z else nil,
			seconds
		)
	)
end

local function rays(body: Body): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	params.IgnoreWater = true
	local out: { Instance } = { body.character }
	for _, one in Combat.fightersExcept(body.player) do
		table.insert(out, one.model)
	end
	params.FilterDescendantsInstances = out
	return params
end

-- The ground straight below a point, within `reach` studs.
local function groundUnder(body: Body, at: Vector3, reach: number): Vector3?
	local hit =
		workspace:Raycast(at + Vector3.new(0, 1, 0), Vector3.new(0, -reach - 1, 0), rays(body))
	return if hit then hit.Position else nil
end

local function feet(body: Body): number
	return body.humanoid.HipHeight + body.root.Size.Y / 2
end

local function stopMotor(body: Body)
	local motor = body.motor
	if motor then
		body.motor = nil
		motor.drive:Destroy()
		motor.attachment:Destroy()
		body.character:SetAttribute(UltModeRules.ALOFT, nil)
		MotionGuard.grant(body.character, GRANT)
	end
end

local function motorOf(body: Body): Motor?
	local known = body.motor
	if known then
		return known
	end
	local mass = body.root.AssemblyMass
	if body.root.Anchored or not (mass > 0 and mass < math.huge) then
		return nil
	end
	Movement.stop(body.character, false)
	local attachment = Instance.new("Attachment")
	attachment.Name = "UltMotorAttachment"
	attachment.Parent = body.root
	local drive = Instance.new("LinearVelocity")
	drive.Name = "UltMotor"
	drive.Attachment0 = attachment
	drive.RelativeTo = Enum.ActuatorRelativeTo.World
	drive.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	drive.MaxForce = mass * FORCE_PER_MASS
	drive.VectorVelocity = body.root.AssemblyLinearVelocity
	drive.Parent = body.root
	local made = { attachment = attachment, drive = drive }
	body.motor = made
	body.velocity = vec(body.root.AssemblyLinearVelocity)
	body.character:SetAttribute(UltModeRules.ALOFT, true)
	return made
end

local function push(body: Body, velocity: Vector3)
	local motor = motorOf(body)
	if motor then
		motor.drive.VectorVelocity = velocity
		body.velocity = vec(velocity)
		MotionGuard.grant(body.character, GRANT)
	end
end

local function finish(player: Player)
	local body = bodies[player]
	if not body then
		return
	end
	bodies[player] = nil
	stopMotor(body)
	Combat.setPace(player, nil)
	if body.humanoid.Parent then
		body.humanoid.HipHeight = body.hip
	end
	for _, name in { UltModeRules.MODE, UltModeRules.SINCE, UltModeRules.READY } do
		body.character:SetAttribute(name, nil)
	end
end

local function awakenedUntil(character: Model): number
	local value = character:GetAttribute(Presentation.awakeningUntilAttribute())
	return if type(value) == "number" then value else 0
end

local function begin(player: Player)
	starting[player] = nil
	finish(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local now = workspace:GetServerTimeNow()
	if
		not (character and humanoid and root and root:IsA("BasePart"))
		or humanoid.Health <= 0
		or awakenedUntil(character) <= now
	then
		return
	end
	local class = player:GetAttribute("ClassId")
	local id = if type(class) == "string" and UltModeConfig.modes[class]
		then class
		else "InfernoBrawler"
	local mode = UltModeConfig.modes[id]
	bodies[player] = {
		player = player,
		character = character,
		humanoid = humanoid,
		root = root,
		class = id,
		mode = mode,
		since = now,
		hip = humanoid.HipHeight,
		readyAt = 0,
		rise = false,
		sink = false,
		boostUntil = 0,
		boostAt = 0,
		motor = nil,
		velocity = { x = 0, y = 0, z = 0 },
		dive = nil,
		zip = nil,
		frost = {},
		beat = 0,
	}
	Combat.setPace(player, mode.pace)
	if mode.lift then
		humanoid.HipHeight += mode.lift
	end
	character:SetAttribute(UltModeRules.SINCE, now)
	character:SetAttribute(UltModeRules.MODE, mode.id)
	if mode.id == "Flight" then
		motorOf(bodies[player]) -- the heat takes him up by itself
	end
end

local function able(body: Body): boolean
	local state = body.character:GetAttribute("CombatState")
	return state ~= "Stunned" and state ~= "Dead"
end

--------------------------------------------------------------------------------
-- Flight
--------------------------------------------------------------------------------

local function slam(body: Body)
	body.dive = nil
	local C = UltModeConfig.dive
	push(body, Vector3.zero)
	stopMotor(body)
	-- where he really came down: something may have stopped him on the way
	local down = groundUnder(body, body.root.Position, feet(body) + 8)
	local at = down or body.root.Position - Vector3.new(0, feet(body), 0)
	tell(body, "Slam", at)
	for _, one in Combat.fightersExcept(body.player) do
		local share = UltModeRules.diveShare((one.root.Position - at).Magnitude)
		if share > 0 then
			local _, lives =
				Combat.areaHit(body.player, one.id, at, C.damage * share, C.stunSeconds, true)
			if lives then
				Combat.shove(one.id, at, C.knockback * share, C.stunSeconds)
			end
		end
	end
end

local function flightStep(body: Body, now: number, dt: number)
	local dive = body.dive
	if dive then
		if not able(body) then
			body.dive = nil -- knocked out of it
			stopMotor(body)
			return
		end
		if now < dive.goAt then
			push(body, Vector3.zero)
			return
		end
		local gap = dive.at + Vector3.new(0, feet(body), 0) - body.root.Position
		if gap.Magnitude < 5 or now >= dive.endsAt then
			slam(body)
			return
		end
		push(body, gap.Unit * UltModeConfig.dive.speed)
		return
	end
	if not able(body) then
		stopMotor(body)
		return
	end
	local under = groundUnder(body, body.root.Position, UltModeConfig.flight.ceiling + 60)
	local height = if under then body.root.Position.Y - feet(body) - under.Y else nil
	if body.motor == nil then
		if not body.rise then
			return -- on foot, until he jumps
		end
		motorOf(body)
	end
	if body.sink and not body.rise and height and height < UltModeConfig.flight.least then
		stopMotor(body)
		return
	end
	local way = body.humanoid.MoveDirection
	local x, z = way.X, way.Z
	local at = body.root.Position
	local reach = WorldShape.reach(at.X, at.Z)
	if at.Y < 300 and reach > WorldShape.PLAY_RADIUS - RIM and x * at.X + z * at.Z > 0 then
		x, z = 0, 0 -- the valley is walled on foot; it is in the air too
	end
	body.velocity = UltModeRules.fly(body.velocity, {
		x = x,
		z = z,
		rise = body.rise,
		sink = body.sink,
		boost = now < body.boostUntil,
	}, height, dt)
	push(body, Vector3.new(body.velocity.x, body.velocity.y, body.velocity.z))
end

local function dive(body: Body, x: number, z: number, now: number): boolean
	local C = UltModeConfig.dive
	local from = body.root.Position
	local foes: { UltModeRules.Candidate } = {}
	for _, one in Combat.fightersExcept(body.player) do
		local at = one.root.Position
		table.insert(foes, { id = one.id, x = at.X, y = at.Y, z = at.Z })
	end
	local found = UltModeRules.pick(vec(from), x, z, C.reach, C.cone, foes)
	local above: Vector3
	if found then
		above = Vector3.new(found.x, found.y + 2, found.z)
	else
		local ground = groundUnder(body, from, 120)
		local far = UltModeRules.diveStuds(if ground then from.Y - ground.Y else 0)
		local wall = workspace:Raycast(from, Vector3.new(x, 0, z) * far, rays(body))
		above = from + Vector3.new(x, 0, z) * (if wall then math.max(0, wall.Distance - 3) else far)
	end
	local at = groundUnder(body, above, 140)
	if at == nil then
		return false -- nothing down there to land on
	end
	motorOf(body)
	body.dive = {
		at = at,
		goAt = now + C.markSeconds,
		endsAt = now + C.markSeconds + C.mostSeconds,
	}
	tell(body, "Mark", at, body.root.Position, C.markSeconds)
	return true
end

--------------------------------------------------------------------------------
-- Tether
--------------------------------------------------------------------------------

local function arc(body: Body)
	local C = UltModeConfig.tether
	local from = body.root.Position
	local near: { { at: number, one: Combat.AreaTarget } } = {}
	for _, one in Combat.fightersExcept(body.player) do
		local far = (one.root.Position - from).Magnitude
		if far <= C.arcRadius then
			table.insert(near, { at = far, one = one })
		end
	end
	table.sort(near, function(a, b)
		return a.at < b.at
	end)
	local last = from
	for i = 1, math.min(C.arcs, #near) do
		local one = near[i].one
		tell(body, "Arc", last, one.root.Position)
		last = one.root.Position
		Combat.areaHit(body.player, one.id, from, C.damage, C.stunSeconds, true)
	end
end

local function tether(body: Body, x: number, z: number, now: number): boolean
	local C = UltModeConfig.tether
	local from = body.root.Position
	local points: { UltModeRules.Candidate } = {}
	for _, one in Combat.fightersExcept(body.player) do
		local at = one.root.Position
		table.insert(points, { id = one.id, x = at.X, y = at.Y, z = at.Z })
	end
	local found = UltModeRules.pick(vec(from), x, z, C.reach, C.cone, points)
	if found == nil then
		-- no fighter there: the nearest lantern will carry him
		table.clear(points)
		for _, light in CollectionService:GetTagged(WorldConfig.TAGS.light) do
			local part = light:FindFirstAncestorWhichIsA("BasePart")
			if part and (part.Position - from).Magnitude < C.reach then
				local at = part.Position
				table.insert(points, { id = part, x = at.X, y = at.Y, z = at.Z })
			end
		end
		found = UltModeRules.pick(vec(from), x, z, C.reach, C.cone, points)
	end
	local to = if found
		then Vector3.new(found.x, found.y, found.z)
		else from + Vector3.new(x, 0, z) * C.freeStuds
	local gap = to - from
	if gap.Magnitude < 1 then
		return false
	end
	local way = gap.Unit
	local wall = workspace:Raycast(from, gap, rays(body))
	local far = if wall
			and (found == nil or typeof(found.id) ~= "Instance" or wall.Instance ~= found.id)
		then wall.Distance - 2.5
		else gap.Magnitude - (if found then C.stopShort else 0)
	if far < 2 then
		if found and gap.Magnitude <= C.stopShort + 2 then
			arc(body) -- already there: the arcs alone
			return true
		end
		return false
	end
	body.zip = { velocity = way * C.speed, endsAt = now + far / C.speed }
	motorOf(body)
	push(body, way * C.speed)
	tell(body, "Zip", from, from + way * far, far / C.speed)
	return true
end

local function signalStep(body: Body, now: number)
	local zip = body.zip
	if not zip then
		return
	end
	if now >= zip.endsAt or not able(body) then
		body.zip = nil
		push(body, Vector3.zero)
		stopMotor(body)
		if able(body) then
			arc(body)
		end
	else
		push(body, zip.velocity)
	end
end

--------------------------------------------------------------------------------
-- Frost
--------------------------------------------------------------------------------

local function skateStep(body: Body, now: number)
	local C = UltModeConfig.frost
	local at = body.root.Position
	for i = #body.frost, 1, -1 do
		if body.frost[i].untilTime <= now then
			table.remove(body.frost, i)
		end
	end
	local last = body.frost[#body.frost]
	if
		(last == nil or (last.at - at).Magnitude >= C.everyStuds)
		and groundUnder(body, at, feet(body) + 2) -- not across the air
	then
		table.insert(body.frost, { at = at, untilTime = now + C.seconds })
		if #body.frost > C.most then
			table.remove(body.frost, 1)
		end
	end
	for _, one in Combat.fightersExcept(body.player) do
		local there = one.root.Position
		for _, mark in body.frost do
			local gap = there - mark.at
			if math.abs(gap.Y) < 4 and gap.X * gap.X + gap.Z * gap.Z < C.width * C.width then
				Combat.slow(one.id, C.slow, C.slowSeconds)
				break
			end
		end
	end
end

local function shatter(body: Body): boolean
	local C = UltModeConfig.frost
	if #body.frost == 0 then
		return false
	end
	local marks = body.frost
	body.frost = {}
	for i = #marks, 1, -3 do
		tell(body, "Shatter", marks[i].at - Vector3.new(0, feet(body), 0))
	end
	for _, one in Combat.fightersExcept(body.player) do
		local nearest: Vector3?, best = nil, C.burstRadius
		for _, mark in marks do
			local far = (one.root.Position - mark.at).Magnitude
			if far < best then
				nearest, best = mark.at, far
			end
		end
		if nearest then
			Combat.areaHit(body.player, one.id, nearest, C.damage, C.stunSeconds, true)
		end
	end
	return true
end

--------------------------------------------------------------------------------
-- Aura
--------------------------------------------------------------------------------

local function pulse(body: Body, radius: number, studs: number, damage: number, stun: number)
	local at = body.root.Position
	Combat.deflect(body.player.UserId, at, radius)
	for _, one in Combat.fightersExcept(body.player) do
		local far = (one.root.Position - at).Magnitude
		if far <= radius then
			local lives = true
			if damage > 0 then
				local _, still = Combat.areaHit(body.player, one.id, at, damage, stun, true)
				lives = still
			end
			if lives then
				-- stronger the nearer, so nobody is thrown who was already leaving
				Combat.shove(one.id, at, studs * (1 - 0.5 * far / radius), stun)
			end
		end
	end
end

local function vigilStep(body: Body)
	local count = UltModeRules.beats(body.mode, body.since, workspace:GetServerTimeNow())
	if count and count > body.beat then
		body.beat = count
		local C = UltModeConfig.aura
		if able(body) then
			pulse(body, C.radius, C.knockback, 0, C.pushSeconds)
		end
	end
end

--------------------------------------------------------------------------------

-- The Special action (the Awakening's own key, once Awakened). Returns whether it went off.
function UltModes.special(player: Player, payload: Contract.ActionPayload): boolean
	local body = bodies[player]
	local now = os.clock()
	if not body or now < body.readyAt or not able(body) or body.dive or body.zip then
		return false
	end
	local look = body.root.CFrame.LookVector
	local x, z = DashRules.direction(payload.dx, payload.dz, vec(look))
	if x == nil or z == nil then
		return false
	end
	local id = body.mode.id
	local done = false
	if id == "Flight" then
		done = dive(body, x, z, now)
	elseif id == "Signal" then
		done = tether(body, x, z, now)
	elseif id == "Skate" then
		done = shatter(body)
	else
		local C = UltModeConfig.aura
		tell(body, "Vesper", body.root.Position)
		pulse(body, C.vesperRadius, C.vesperKnockback, C.vesperDamage, C.vesperStun)
		done = true
	end
	if done then
		body.readyAt = now + body.mode.specialCooldown
		body.character:SetAttribute(
			UltModeRules.READY,
			Presentation.after(workspace:GetServerTimeNow(), body.mode.specialCooldown)
		)
	end
	return done
end

-- A dash asked for in the air is a boost. nil: not flying, so it is an ordinary dash.
local function boost(player: Player): boolean?
	local body = bodies[player]
	if not body then
		return nil
	end
	if body.dive or body.zip then
		return false
	end
	if body.mode.id ~= "Flight" or body.motor == nil then
		return nil
	end
	local now = os.clock()
	if now < body.boostAt or not able(body) then
		return false
	end
	local C = UltModeConfig.flight
	body.boostAt = now + C.boostCooldown
	body.boostUntil = now + C.boostSeconds
	tell(body, "Boost", body.root.Position)
	return true
end

local function hold(field: "rise" | "sink", on: boolean): (Player) -> boolean
	return function(player)
		local body = bodies[player]
		if not body or body.mode.id ~= "Flight" then
			return false
		end
		(body :: any)[field] = on
		return true
	end
end
UltModes.riseStart, UltModes.riseEnd = hold("rise", true), hold("rise", false)
UltModes.sinkStart, UltModes.sinkEnd = hold("sink", true), hold("sink", false)

-- What a player's mode is, for a test and for the services that must keep their hands off a flying body.
function UltModes.of(player: Player): string?
	local body = bodies[player]
	return if body then body.mode.id else nil
end

local function step(dt: number)
	waited += dt
	if waited < STEP then
		return
	end
	local passed = math.min(waited, 0.1)
	waited = 0
	local now, serverNow = os.clock(), workspace:GetServerTimeNow()
	for player, body in bodies do
		if
			player.Character ~= body.character
			or body.humanoid.Health <= 0
			or awakenedUntil(body.character) <= serverNow
			or (player:GetAttribute("ClassId") or "InfernoBrawler") ~= body.class
			or body.character:GetAttribute("SpawnDropState") == "Diving"
		then
			finish(player)
			continue
		end
		if ClashService.isClashing(player.UserId) then
			-- locked with another: held where he is, in the air too, and what he had begun is over
			body.dive, body.zip = nil, nil
			if body.motor then
				push(body, Vector3.zero)
			end
			continue
		end
		local id = body.mode.id
		if id == "Flight" then
			flightStep(body, now, passed)
		elseif id == "Signal" then
			signalStep(body, now)
		elseif id == "Skate" then
			skateStep(body, now)
		else
			vigilStep(body)
		end
	end
end

function UltModes.start()
	Combat.setDashInstead(boost)
	Combat.observe(function(event)
		if event.kind ~= "Awakened" then
			return
		end
		local player = Players:GetPlayerByUserId(event.who :: number)
		if player then
			local before = starting[player]
			if before then
				task.cancel(before)
			end
			-- a moment after the cutscene's hold, which gives the walk back first
			starting[player] = task.delay(UltRules.CUTSCENE_SECONDS + 0.05, begin, player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		local waiting = starting[player]
		if waiting then
			task.cancel(waiting)
			starting[player] = nil
		end
		bodies[player] = nil -- the body goes with everything on it
	end)
	RunService.Heartbeat:Connect(step)
end

return UltModes
