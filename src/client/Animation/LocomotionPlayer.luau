--!strict
--[[
	The local fighter's custom locomotion (Idle, Walk, Run, Jump, Fall, Land, combat stance, Awakened stances):
	follows the Humanoid and asks for the cue Shared/Locomotion picks. Presentation only: it reads the body's
	speed and state and never sets one, so WalkSpeed, combat timing and damage stay the server's.

	It takes over from Roblox's own Animate script only while the style supplies a whole set (Idle, Walk, Run,
	Jump and Fall all have an id); otherwise it does nothing and Roblox's animations stay exactly as they were.
	Taking over means switching that script off and stopping the tracks it already started, so the two never
	blend. It plays at the Idle and Movement priorities, under every combat move (Config/Animations).

	Events, not a loop: Humanoid.Running (speed), Humanoid.StateChanged (air, landing), the Awakening
	attribute, and timers for the combat stance and for Awakening running out. Each is disconnected by
	`detach`, which the AnimationController calls with the character it belongs to.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local AnimationCues = require(ReplicatedStorage.Shared.AnimationCues)
local Animations = require(ReplicatedStorage.Shared.Config.Animations)
local FeedbackLook = require(ReplicatedStorage.Shared.FeedbackLook)
local Locomotion = require(ReplicatedStorage.Shared.Locomotion)
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local Style = require(ReplicatedStorage.Shared.Config.Style)

local ANIMATE_WAIT_SECONDS = 3

export type Handle = {
	-- The fighter did something in combat: it stands in its combat stance for a while.
	noteCombat: () -> (),
	-- A defeat stops the stances (the Defeat clip holds); leaving it starts them again.
	setDead: (dead: boolean) -> (),
	detach: () -> (),
}

local LocomotionPlayer = {}

local told = false

local function has(key: string): boolean
	return AnimationCues.playable(key, Animations.moves) ~= nil
end

-- Roblox's Animate script and whatever it has started: off, so only the style's animations play. The
-- tracks of the style itself (a combat move that started while this waited for the script) stay. Returns the
-- script if this switched it off, to switch it back on.
-- Stop every playing track that is not one of the style's.
local function stopForeign(animator: Animator)
	local ours: { [string]: true } = {}
	for _, entry in Animations.moves do
		if entry.id then
			ours[entry.id] = true
		end
	end
	for _, track in animator:GetPlayingAnimationTracks() do
		if not (track.Animation and ours[track.Animation.AnimationId]) then
			track:Stop(0)
		end
	end
end

local function silenceDefaults(character: Model, animator: Animator): LocalScript?
	local animate = character:FindFirstChild("Animate")
		or character:WaitForChild("Animate", ANIMATE_WAIT_SECONDS)
	local silenced: LocalScript? = nil
	if animate and animate:IsA("LocalScript") and animate.Enabled then
		animate.Enabled = false
		silenced = animate
	end
	stopForeign(animator)
	return silenced
end

-- `play` hands a cue to the AnimationController. nil when the style has no whole set (Roblox's stay).
-- Yields (waits for the Animate script), so call it from a thread of its own.
function LocomotionPlayer.attach(
	character: Model,
	humanoid: Humanoid,
	animator: Animator,
	play: (AnimationCues.Cue) -> ()
): Handle?
	if not Locomotion.complete(has) then
		if not told and RunService:IsStudio() then
			told = true
			print(
				"[Animation] custom locomotion is off: Idle, Walk, Run, Jump and Fall all need an id"
			)
		end
		return nil
	end
	local silenced = silenceDefaults(character, animator)

	local config = Style.profile.locomotion
	local connections: { RBXScriptConnection } = {}
	local alive = true
	local dead = false
	local speed = 0
	local air: Locomotion.Air = "Ground"
	local fallStart: number? = nil
	local awakened = false
	local combatUntil = 0
	local current: string? = nil
	local applied = 1
	-- The two timers: one pending thread each, replaced when rescheduled, cancelled on detach.
	local awakenTimer: thread? = nil
	local combatTimer: thread? = nil

	local function cancel(timer: thread?)
		if timer and coroutine.status(timer) == "suspended" then
			task.cancel(timer)
		end
	end

	-- An Animate script that arrives after the wait would start Roblox's locomotion under the style's: off too.
	if silenced == nil then
		table.insert(
			connections,
			character.ChildAdded:Connect(function(child)
				if child.Name == "Animate" and child:IsA("LocalScript") and child.Enabled then
					child.Enabled = false
					silenced = child
					stopForeign(animator) -- it may have started a track already
				end
			end)
		)
	end

	local function refresh()
		if dead or not alive then
			return
		end
		local key = Locomotion.key(config, {
			speed = speed,
			air = air,
			awakened = awakened,
			combat = os.clock() < combatUntil,
		})
		local rate = Locomotion.rate(config, key, speed)
		-- A playing clip is only re-timed when the rate moved enough to matter.
		if key == current and math.abs(rate - applied) < config.rateStep then
			return
		end
		current, applied = key, rate
		local cue = AnimationCues.forStance(key, rate)
		if cue then
			play(cue)
		end
	end

	local function checkAwakened()
		local untilTime = character:GetAttribute(Presentation.awakeningUntilAttribute())
		local now = Workspace:GetServerTimeNow()
		awakened = FeedbackLook.statusOn(untilTime, now)
		cancel(awakenTimer)
		awakenTimer = nil
		-- The attribute is only cleared at the server's next write: look again when it says it ends.
		if awakened and type(untilTime) == "number" then
			awakenTimer = task.delay(math.max(0, untilTime - now) + 0.05, function()
				awakenTimer = nil
				if alive then
					checkAwakened()
				end
			end)
		end
		refresh()
	end

	local function onState(_: Enum.HumanoidStateType, new: Enum.HumanoidStateType)
		if new == Enum.HumanoidStateType.Jumping then
			air, fallStart = "Jumping", os.clock()
		elseif new == Enum.HumanoidStateType.Freefall then
			air = "Falling"
			fallStart = fallStart or os.clock()
		elseif new == Enum.HumanoidStateType.Landed then
			if fallStart and not dead and Locomotion.lands(config, os.clock() - fallStart) then
				play(AnimationCues.forLand())
			end
			air, fallStart = "Ground", nil
		elseif
			new == Enum.HumanoidStateType.Running
			or new == Enum.HumanoidStateType.RunningNoPhysics
		then
			air, fallStart = "Ground", nil
		else
			return
		end
		refresh()
	end

	local state = humanoid:GetState()
	if state == Enum.HumanoidStateType.Freefall then
		air, fallStart = "Falling", os.clock()
	elseif state == Enum.HumanoidStateType.Jumping then
		air, fallStart = "Jumping", os.clock()
	end
	table.insert(
		connections,
		humanoid.Running:Connect(function(value)
			speed = value
			refresh()
		end)
	)
	table.insert(connections, humanoid.StateChanged:Connect(onState))
	table.insert(
		connections,
		character
			:GetAttributeChangedSignal(Presentation.awakeningUntilAttribute())
			:Connect(checkAwakened)
	)
	checkAwakened()

	local handle: Handle = {
		noteCombat = function()
			combatUntil = os.clock() + config.combatIdleSeconds
			cancel(combatTimer)
			combatTimer = task.delay(config.combatIdleSeconds + 0.05, function()
				combatTimer = nil
				if alive then
					refresh()
				end
			end)
			refresh()
		end,
		setDead = function(value: boolean)
			if dead == value then
				return
			end
			dead = value
			if not value then
				current = nil -- the defeat stopped every stance: play the right one again
				refresh()
			end
		end,
		detach = function()
			alive = false
			cancel(awakenTimer)
			cancel(combatTimer)
			awakenTimer, combatTimer = nil, nil
			-- A character that outlives the controller (stop()) gets Roblox's animations back.
			if silenced and silenced.Parent then
				silenced.Enabled = true
			end
			for _, connection in connections do
				connection:Disconnect()
			end
			table.clear(connections)
		end,
	}
	return handle
end

return LocomotionPlayer
