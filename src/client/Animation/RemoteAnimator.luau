--!strict
--[[
	How everybody else's fighter moves on this screen. The procedural poses are written into joints, and joints do not
	replicate, so without this another player would slide about with straight limbs. Here every other fighter in view gets
	its class's stance, its run and its fall, worked out from how its body moves, and on top of that the clip of whatever the
	server says it is doing (RemotePoser).

	Cheap on purpose: one loop, nothing for a body past FAR, every third frame past NEAR, and nothing for a body that was
	let fall.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ClassIdle = require("./ClassIdle")
local ClipFamilies = require("./ClipFamilies")
local ClipLibrary = require("./ClipLibrary")
local CombatLock = require(ReplicatedStorage.Shared.CombatLock)
local FootstepModel = require("../Audio/FootstepModel")
local OwnerLook = require("../Vfx/OwnerLook")
local PoseBuilder = require("./PoseBuilder")
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local RemotePoser = require("./RemotePoser")
local Secondary = require("./Secondary")
local StylesConfig = require(ReplicatedStorage.Shared.Config.Styles)
local Tempo = require("./Tempo")
local UltModeRules = require(ReplicatedStorage.Shared.UltModeRules)
local UltStances = require("./UltStances")

local NEAR, FAR = 90, 240 -- studs from the camera
local HOLD_SECONDS = 12 -- of one held pose, before it is taken up afresh
-- What a body holds for as long as the server says this is its state.
local HELD: { [string]: string } =
	{ Blocking = "Block", Charging = "EnergyCharge", Sliding = "Slide", Stunned = "Stagger" }
local ABILITY_CLIPS = { "Fire1EmberBurst", "Fire2BrawlerRush", "Fire3FlameUpper" }

type Body = {
	joints: { [string]: any },
	root: BasePart,
	idle: number,
	phase: number,
	run: number,
	haste: number, -- how much of a run its pace is
	air: number,
	owed: number, -- seconds since this body was last posed
	held: string?,
	still: number, -- seconds stood still and in peace
	calm: number,
	sway: Secondary.State,
	mode: string?, -- the Awakened stance last ridden, and how far it is in
	ride: number,
}

local RemoteAnimator = {}

local bodies: { [Model]: Body } = {}
local stepping: RBXScriptConnection? = nil
local frames = 0

local function context(character: Model): ClipFamilies.Context
	local health, most =
		character:GetAttribute("CombatHealth"), character:GetAttribute("CombatMaxHealth")
	return {
		tier = if type(health) == "number"
				and type(most) == "number"
				and most > 0
			then ClipFamilies.tierForHealth(health / most, nil)
			else "High",
		style = "Classic",
		class = OwnerLook.classOf(character) or "InfernoBrawler",
	}
end

-- Play the named clip, as this fighter's class and health do it, once (or for `seconds`). Returns how long it takes, nil
-- when it cannot be played.
function RemoteAnimator.play(character: Model, name: string, seconds: number?): number?
	local clip, resolved = ClipFamilies.resolve(name, context(character))
	local span = if clip then seconds or clip.duration else 0
	return if clip and RemotePoser.play(character, resolved, span) then span else nil
end

local function adopt(character: Model)
	local root = character:FindFirstChild("HumanoidRootPart")
	if bodies[character] or not (root and root:IsA("BasePart")) then
		return
	end
	bodies[character] = {
		joints = RemotePoser.jointsOf(character),
		root = root,
		idle = math.random() * 4, -- not all breathing together
		phase = 0,
		run = 0,
		haste = 0,
		air = 0,
		owed = 0,
		held = nil,
		still = 0,
		calm = 0,
		sway = Secondary.new(),
		mode = nil,
		ride = 0,
	}
end

local function pose(character: Model, body: Body, dt: number, near: boolean)
	local class = OwnerLook.classOf(character) or "InfernoBrawler"
	local velocity = body.root.AssemblyLinearVelocity
	local speed = math.sqrt(velocity.X * velocity.X + velocity.Z * velocity.Z)
	body.idle += dt
	local wanted = if speed > 1.5 then math.clamp((speed - 1.5) / 14, 0, 1) else 0
	body.haste += math.clamp(ClipFamilies.haste(speed) - body.haste, -8 * dt, 8 * dt)
	if speed > 1.5 then
		body.phase += dt * FootstepModel.turning(speed)
	end
	body.run += math.clamp(wanted - body.run, -dt * 6, dt * 6)
	body.air += math.clamp((if math.abs(velocity.Y) > 9 then 1 else 0) - body.air, -dt * 9, dt * 9)

	local awake = character:GetAttribute(Presentation.awakeningUntilAttribute())
	local lit = if type(awake) == "number" and awake > workspace:GetServerTimeNow() then 1 else 0
	local peace = wanted == 0
		and body.air <= 0
		and lit == 0
		and character:GetAttribute("CombatState") == "Idle"
		and CombatLock.isPeaceful(character, workspace:GetServerTimeNow())
	body.still = if peace then body.still + dt else 0
	body.calm = math.clamp(
		body.calm
			+ (
				if body.still > ClassIdle.SETTLE_SECONDS
					then dt / ClassIdle.EASE_SECONDS
					else -dt / ClassIdle.LEAVE_SECONDS
			),
		0,
		1
	)
	local stance = ClipLibrary.computeCombatIdlePose(
		body.idle,
		lit,
		ClipFamilies.getStancePatch(class),
		class,
		body.calm,
		if body.calm > 0 then OwnerLook.idleOf(character) else nil
	)
	local weights: { [string]: CFrame }? = nil
	if near then
		local along = body.root.CFrame:VectorToObjectSpace(velocity)
		local look = body.root.CFrame.LookVector
		Secondary.step(body.sway, class, along.X, along.Z, math.atan2(-look.X, -look.Z), dt)
		weights = Secondary.offsets(body.sway)
	end
	local mode = UltModeRules.stanceOf(character)
	body.ride = math.clamp(body.ride + (if mode then dt else -dt) / 0.28, 0, 1)
	body.mode = mode or body.mode
	local ride: PoseBuilder.Pose? = nil
	if body.ride > 0 and body.mode then
		local along = body.root.CFrame:VectorToObjectSpace(velocity) / 46
		ride = UltStances.pose(
			body.mode,
			body.idle,
			math.clamp(-along.Z, -1, 1),
			math.clamp(along.X, -1, 1),
			math.clamp(along.Y, -1, 1),
			math.clamp(-body.sway.yaw.at / 6, -1, 1)
		)
	end
	local weight = body.run * body.run * (3 - 2 * body.run)
	local run: PoseBuilder.Pose? = if weight > 0.01
		then ClipLibrary.computeRunPose(
			body.phase,
			0.55 + 0.45 * body.run,
			ClipFamilies.getGait(class),
			ClipFamilies.getWalk(class),
			body.haste
		)
		else nil
	for key, joint in body.joints do
		if joint.Parent then
			local at = stance[key] or CFrame.identity
			if run then
				at = at:Lerp(run[key] or CFrame.identity, weight)
			end
			if body.air > 0.01 then
				at = at:Lerp(ClipLibrary.FALL[key] or CFrame.identity, body.air)
			end
			if ride then
				at = at:Lerp(ride[key] or CFrame.identity, body.ride)
			end
			local carried = if weights then weights[key] else nil
			if carried then
				at = at * carried
			end
			joint.Transform = at
		end
	end
end

local function step(dt: number)
	frames += 1
	local camera = workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else Vector3.zero
	local mine = Players.LocalPlayer.Character
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character and character ~= mine and bodies[character] == nil then
			adopt(character)
		end
	end
	for character, body in bodies do
		if not character.Parent or character == mine then
			bodies[character] = nil
			continue
		end
		body.owed += dt
		local distance = (body.root.Position - eye).Magnitude
		if
			distance > FAR
			or (distance > NEAR and frames % 3 ~= 0)
			or character:GetAttribute("RagdollSeq") ~= nil
		then
			continue
		end
		pose(character, body, math.min(body.owed, 0.1) * Tempo.scale(), distance <= NEAR)
		body.owed = 0
		local held = if character:GetAttribute("RingOut") ~= nil
				and body.root.AssemblyLinearVelocity.Y < -4
			then "RingOutFall"
			else HELD[tostring(character:GetAttribute("CombatState"))]
		if held ~= body.held then
			if body.held then
				RemotePoser.stop(character)
			end
			body.held = held
		end
		if held and not RemotePoser.isPlaying(character) then
			-- up when it is raised, and up again after a blow it took: down only when the server says so
			RemoteAnimator.play(character, held, HOLD_SECONDS)
		end
	end
	RemotePoser.step() -- the clips, over what was just posed
end

-- A server event about somebody else's fighter (Feedback/FeedbackController routes it).
function RemoteAnimator.onEvent(event: Presentation.Event, characterOf: (id: number) -> Model?)
	local who = event.who
	local character = if who then characterOf(who) else nil
	if not character or bodies[character] == nil then
		return
	end
	local kind = event.kind
	if kind == "Swing" then
		RemoteAnimator.play(character, "MeleeHit" .. math.clamp(event.stage :: number, 1, 4))
	elseif kind == "Cast" then
		for _, style in StylesConfig.defs do
			local slot = table.find(style.loadout, event.ability :: string)
			if slot then
				RemoteAnimator.play(character, ABILITY_CLIPS[slot])
				return
			end
		end
	elseif kind == "Dash" then
		local way = Vector3.new(event.dx :: number, 0, event.dz :: number)
		local along = bodies[character].root.CFrame:VectorToObjectSpace(way)
		RemoteAnimator.play(character, ClipFamilies.dashClipFor(along.X, along.Z))
	elseif kind == "Shockwave" then
		RemoteAnimator.play(character, "LandingStrike")
	elseif kind == "UltMove" then
		local clip = UltModeRules.CLIPS[event.move :: string]
		if clip then
			RemoteAnimator.play(character, clip)
		end
	elseif kind == "Awakened" then
		-- the whole of it, as its owner sees it: they stand there for as long (Animation/ClassMoves)
		RemoteAnimator.play(
			character,
			if ClipFamilies.hasClip("AwakeningSlamLong")
				then "AwakeningSlamLong"
				else "AwakeningSlam"
		)
	elseif kind == "Hit" and event.by ~= nil and not event.lethal then
		if event.blocked then
			RemoteAnimator.play(character, "BlockHit")
		else
			RemoteAnimator.play(
				character,
				if (event.amount :: number) >= 9 then "HitHeavy" else "HitLight"
			)
		end
	end
end

function RemoteAnimator.start()
	if stepping then
		return
	end
	RemotePoser.driven = true
	stepping = RunService.PreSimulation:Connect(step)
end

function RemoteAnimator.stop()
	if stepping then
		stepping:Disconnect()
		stepping = nil
	end
	RemotePoser.driven = false
	RemotePoser.clearAll()
	table.clear(bodies)
end

-- How far another fighter's legs have turned; still for a body nobody poses.
function RemoteAnimator.stride(character: Model): number
	local body = bodies[character]
	return if body then body.phase else 0
end

-- How far another fighter has settled into its idle, 0 to 1.
function RemoteAnimator.calmOf(character: Model): number
	local body = bodies[character]
	return if body then body.calm else 0
end

function RemoteAnimator.count(): number
	local n = 0
	for _ in bodies do
		n += 1
	end
	return n
end

return RemoteAnimator
