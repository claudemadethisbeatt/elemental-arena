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

local ClipFamilies = require("./ClipFamilies")
local ClipLibrary = require("./ClipLibrary")
local OwnerLook = require("../Vfx/OwnerLook")
local PoseBuilder = require("./PoseBuilder")
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local RemotePoser = require("./RemotePoser")
local StylesConfig = require(ReplicatedStorage.Shared.Config.Styles)
local Tempo = require("./Tempo")

local NEAR, FAR = 90, 240 -- studs from the camera
local GUARD_SECONDS = 12 -- of one guard pose, before it is taken up afresh
local ABILITY_CLIPS = { "Fire1EmberBurst", "Fire2BrawlerRush", "Fire3FlameUpper" }

type Body = {
	joints: { [string]: any },
	root: BasePart,
	idle: number,
	phase: number,
	run: number,
	air: number,
	owed: number, -- seconds since this body was last posed
	blocking: boolean,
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

-- Play the named clip, as this fighter's class and health do it, once (or for `seconds`).
function RemoteAnimator.play(character: Model, name: string, seconds: number?)
	local clip, resolved = ClipFamilies.resolve(name, context(character))
	if clip then
		RemotePoser.play(character, resolved, seconds or clip.duration)
	end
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
		air = 0,
		owed = 0,
		blocking = false,
	}
end

local function pose(character: Model, body: Body, dt: number)
	local class = OwnerLook.classOf(character) or "InfernoBrawler"
	local velocity = body.root.AssemblyLinearVelocity
	local speed = math.sqrt(velocity.X * velocity.X + velocity.Z * velocity.Z)
	body.idle += dt
	local wanted = if speed > 1.5 then math.clamp((speed - 1.5) / 14, 0, 1) else 0
	if speed > 1.5 then
		body.phase += dt * math.clamp(speed * 0.62, 5.5, 13)
	end
	body.run += math.clamp(wanted - body.run, -dt * 6, dt * 6)
	body.air += math.clamp((if math.abs(velocity.Y) > 9 then 1 else 0) - body.air, -dt * 9, dt * 9)

	local awake = character:GetAttribute(Presentation.awakeningUntilAttribute())
	local lit = if type(awake) == "number" and awake > workspace:GetServerTimeNow() then 1 else 0
	local stance =
		ClipLibrary.computeCombatIdlePose(body.idle, lit, ClipFamilies.getStancePatch(class))
	local weight = body.run * body.run * (3 - 2 * body.run)
	local run: PoseBuilder.Pose? = if weight > 0.01
		then ClipLibrary.computeRunPose(
			body.phase,
			0.55 + 0.45 * body.run,
			ClipFamilies.getGait(class)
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
		pose(character, body, math.min(body.owed, 0.1) * Tempo.scale())
		body.owed = 0
		local blocking = character:GetAttribute("CombatState") == "Blocking"
		if blocking ~= body.blocking then
			body.blocking = blocking
			if not blocking then
				RemotePoser.stop(character)
			end
		end
		if blocking and not RemotePoser.isPlaying(character) then
			-- up when it is raised, and up again after a blow it took: down only when the server says so
			RemoteAnimator.play(character, "Block", GUARD_SECONDS)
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

function RemoteAnimator.count(): number
	local n = 0
	for _ in bodies do
		n += 1
	end
	return n
end

return RemoteAnimator
