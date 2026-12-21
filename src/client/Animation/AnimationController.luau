--!strict
--[[
	Combat animations (docs/ANIMATION_INTEGRATION.md, Provisional): plays Config/Animations on the fighters this
	client owns the animation of, when Shared/AnimationCues says a CombatHappened event or a CombatState change
	calls for it. Presentation only: it never sends anything, and the server has already decided the outcome.

	Whose: the local player's own character only (its Animator replicates the tracks to everyone, so playing
	another player's here would double them up), and the training dummies (Models under
	Workspace.TrainingDummies with a CombatFighterId attribute; nobody owns their Animator, so their tracks are
	seen only by this client, which is enough for practice). Every other fighter's event is ignored.

	Tracks load lazily per character from its Animator, the first time a key with an id plays, and are
	destroyed with the character and on stop(). A key with no id plays nothing (in Studio, one line per key per
	session says so). onEvent never yields: waiting for a respawned character's Animator runs on its own thread.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local AnimationCues = require(ReplicatedStorage.Shared.AnimationCues)
local Animations = require(ReplicatedStorage.Shared.Config.Animations)
local FeedbackLook = require(ReplicatedStorage.Shared.FeedbackLook)
local Presentation = require(ReplicatedStorage.Shared.Presentation)

local LocomotionPlayer = require(script.Parent.LocomotionPlayer)

local DUMMIES = "TrainingDummies"
local STATE = "CombatState"
local ANIMATOR_WAIT_SECONDS = 10 -- a character with no Animator by then is not animated

type Rig = {
	animator: Animator?,
	tracks: { [string]: AnimationTrack },
	state: unknown, -- the CombatState last acted on, recorded once the Animator exists
	connections: { RBXScriptConnection },
	waiter: thread?,
	-- The local fighter's body-following stances (nil for a dummy, and while the style has no whole set).
	locomotion: LocomotionPlayer.Handle?,
}

local AnimationController = {}

local player = Players.LocalPlayer
local find: ((id: number) -> Model?)? = nil
local rigs: { [Model]: Rig } = {}
local connections: { RBXScriptConnection } = {}
local noted: { [string]: true } = {}

local function note(key: string)
	if noted[key] then
		return
	end
	noted[key] = true
	if RunService:IsStudio() then
		print(string.format("[Animation] %s has no id yet, so nothing plays", key))
	end
end

local function trackFor(rig: Rig, key: string): AnimationTrack?
	local loaded = rig.tracks[key]
	if loaded then
		return loaded
	end
	local entry = Animations.moves[key]
	local animator = rig.animator
	if animator == nil or entry == nil or entry.id == nil then
		return nil
	end
	local animation = Instance.new("Animation")
	animation.AnimationId = entry.id
	local track = animator:LoadAnimation(animation)
	track.Priority = (Enum.AnimationPriority :: any)[entry.priority]
	track.Looped = entry.looped
	rig.tracks[key] = track
	return track
end

local function apply(rig: Rig, cue: AnimationCues.Cue)
	local play = if cue.play then AnimationCues.playable(cue.play, Animations.moves) else nil
	if cue.play and play == nil then
		note(cue.play)
	end
	for _, key in cue.stop or {} :: { string } do
		local resolved = AnimationCues.playable(key, Animations.moves)
		if resolved == nil or resolved == play then
			continue -- a fallback shares its base's track: never stop what is about to play
		end
		local track = rig.tracks[resolved]
		if track and track.IsPlaying then
			track:Stop(Animations.moves[resolved].fadeOut)
		end
	end
	if play == nil then
		return
	end
	local track = trackFor(rig, play)
	if track == nil then
		return
	end
	local entry = Animations.moves[play]
	if cue.rate and track.IsPlaying then
		track:AdjustSpeed(cue.rate) -- the body sped up or slowed down: no restart
		return
	end
	-- shortcut: Length is 0 until the asset has downloaded, so a fitted move's very first play runs at the
	-- authored speed; preload on attach if that shows in Studio.
	track:Play(
		entry.fadeIn,
		1,
		cue.rate or AnimationCues.speed(entry, track.Length, cue.fitSeconds)
	)
end

local function onState(character: Model, rig: Rig)
	if rig.animator == nil then
		return -- recorded once the Animator exists, so a state seen before then still plays
	end
	local state = character:GetAttribute(STATE)
	local cue = AnimationCues.forState(rig.state, state)
	rig.state = state
	if cue then
		apply(rig, cue)
	end
	-- After the cue: leaving Dead stops every track, and the stance restarted by setDead(false) must outlive it.
	if rig.locomotion then
		rig.locomotion.setDead(state == "Dead")
	end
end

local function detach(character: Model)
	local rig = rigs[character]
	if rig == nil then
		return
	end
	rigs[character] = nil
	if rig.locomotion then
		rig.locomotion.detach()
	end
	for _, connection in rig.connections do
		connection:Disconnect()
	end
	local waiter = rig.waiter
	if waiter and coroutine.status(waiter) ~= "dead" then
		task.cancel(waiter)
	end
	for _, track in rig.tracks do
		track:Stop(0)
		track:Destroy()
	end
end

-- `own`: the local player's character, whose body the style's locomotion follows.
local function attach(character: Model, own: boolean)
	if rigs[character] then
		return
	end
	local rig: Rig = { tracks = {}, state = nil, connections = {} }
	rigs[character] = rig
	table.insert(
		rig.connections,
		character:GetAttributeChangedSignal(STATE):Connect(function()
			onState(character, rig)
		end)
	)
	table.insert(
		rig.connections,
		character.Destroying:Connect(function()
			detach(character)
		end)
	)
	-- A respawned character gets its Humanoid and Animator after it appears.
	rig.waiter = task.spawn(function()
		local humanoid = character:WaitForChild("Humanoid", ANIMATOR_WAIT_SECONDS)
		local animator = if humanoid
			then humanoid:WaitForChild("Animator", ANIMATOR_WAIT_SECONDS)
			else nil
		if animator and animator:IsA("Animator") and rigs[character] == rig then
			rig.animator = animator
			if own and humanoid and humanoid:IsA("Humanoid") then
				rig.locomotion = LocomotionPlayer.attach(
					character,
					humanoid,
					animator,
					function(cue)
						apply(rig, cue)
					end
				)
			end
			if rigs[character] ~= rig then
				-- Detached while it waited for the Animate script: nothing is left to own its connections.
				if rig.locomotion then
					rig.locomotion.detach()
				end
				return
			end
			onState(character, rig)
		end
	end)
end

local function attachDummy(child: Instance)
	-- shortcut: a dummy must have CombatFighterId before it is parented to the folder; watch the attribute if
	-- the dummy builder ever sets it later.
	if child:IsA("Model") and child:GetAttribute("CombatFighterId") ~= nil then
		attach(child, false)
	end
end

local function watchDummies(folder: Instance)
	for _, child in folder:GetChildren() do
		attachDummy(child)
	end
	table.insert(connections, folder.ChildAdded:Connect(attachDummy))
	table.insert(
		connections,
		folder.ChildRemoved:Connect(function(child)
			if child:IsA("Model") then
				detach(child)
			end
		end)
	)
end

-- `characterOf` maps an event's fighter id to its character (players and dummies alike), or nil.
function AnimationController.start(characterOf: (id: number) -> Model?)
	assert(find == nil, "AnimationController is already started")
	find = characterOf
	if player.Character then
		attach(player.Character, true)
	end
	table.insert(
		connections,
		player.CharacterAdded:Connect(function(character)
			attach(character, true)
		end)
	)
	table.insert(connections, player.CharacterRemoving:Connect(detach))
	local folder = Workspace:FindFirstChild(DUMMIES)
	if folder then
		watchDummies(folder)
	end
	table.insert(
		connections,
		Workspace.ChildAdded:Connect(function(child)
			if child.Name == DUMMIES then
				watchDummies(child)
			end
		end)
	)
end

-- A dash's direction against the way the body faces, for its clip (nil for anything that is not a dash).
local function facingOf(character: Model, event: Presentation.Event): AnimationCues.Facing?
	local root = character.PrimaryPart
	if event.kind ~= "Dash" or root == nil then
		return nil
	end
	local local_ = root.CFrame:VectorToObjectSpace(Vector3.new(event.dx or 0, 0, event.dz or 0))
	return { forward = -local_.Z, right = local_.X }
end

function AnimationController.onEvent(event: Presentation.Event)
	local who = event.who
	if find == nil or who == nil then
		return
	end
	local character = (find :: (id: number) -> Model?)(who)
	local rig = if character then rigs[character] else nil
	if character == nil or rig == nil or rig.state == "Dead" then
		return -- not a fighter this client animates, or already down (Defeat holds)
	end
	local until_ = character:GetAttribute(Presentation.awakeningUntilAttribute())
	local awakened = FeedbackLook.statusOn(until_, Workspace:GetServerTimeNow())
	if rig.locomotion then
		rig.locomotion.noteCombat()
	end
	local cue = AnimationCues.forEvent(event, awakened, facingOf(character, event))
	if cue then
		apply(rig, cue)
	end
end

function AnimationController.stop()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	for character in rigs do
		detach(character)
	end
	find = nil
end

return AnimationController
