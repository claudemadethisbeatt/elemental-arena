--!strict
--[[
	Server combat core: one Fighter (Shared.Fighter) per living character, the lifecycle around it,
	and the actions that act on fighters. The server decides health, state, cooldowns and hits.
	Clients only read the result, from attributes on their character (CombatState, CombatHealth,
	CombatMaxHealth, CombatDashDirection and the Combat* energy, ability and Awakening ones in
	Shared.Presentation). An attribute is written only when its value changed
	(Shared.Published), so an operation that changes nothing writes nothing. Nothing here trusts a
	client.

	Lifecycle. A character appearing creates a fresh Fighter and a fresh combo Memory, so nothing from
	a previous life survives. Humanoid.Died (a hit, a fall, a kill plane) kills the Fighter. Roblox
	then respawns the player on its own, with its default respawn time. The Fighter is dropped when its
	character is removed and when the player leaves, together with its connections; the shared timer
	is then re-armed for whoever is left. A Studio training dummy (S18) is the same Fighter with no Player: its
	Entry is keyed by its Model, its defeat runs the same die(), and a few seconds later the body is replaced by a
	fresh one with a fresh Entry, at its home.

	Time is events, not a per-frame loop: one task.delay for the whole server, armed for the next moment
	anything is due (a state ending, a hit landing, a held attack starting) and re-armed after every
	change. Every entry point first runs sync, which brings ALL fighters up to date together, in time
	order, and resolves the hits that landed, so nothing acts on stale state and a hit never lands
	after something that happened later (a victim's own counterattack, for one).

	Humanoid.Health is NOT the health of record. The stock Roblox health bar and its regeneration do not
	follow CombatHealth; the HUD (T1.8) reads CombatHealth. -- shortcut: no spawn protection yet.

	Hits. When a combo stage's hit lands, the attacker's root position and facing and the other living
	fighters' root positions go to Shared.Hit, which picks who is reached; each of them takes the stage's
	damage and, for a stunning stage, a stun. Hit volumes can be drawn in Studio (HitDebug): drawing
	changes nothing. Two hits that land at the same instant are both resolved, in player id order: a
	trade, neither spared. -- shortcut: positions are read when the hit is resolved (a frame or so
	after its moment), not as they were at that moment; no hit reaction or knockback yet.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Abilities = require(ReplicatedStorage.Shared.Abilities)
local AbilitiesConfig = require(ReplicatedStorage.Shared.Config.Abilities)
local Awakening = require(ReplicatedStorage.Shared.Awakening)
local AwakeningConfig = require(ReplicatedStorage.Shared.Config.Awakening)
local BlockConfig = require(ReplicatedStorage.Shared.Config.Block)
local BlockRules = require(ReplicatedStorage.Shared.Block)
local CombatConfig = require(ReplicatedStorage.Shared.Config.Combat)
local CombatLock = require(ReplicatedStorage.Shared.CombatLock)
local Contract = require(ReplicatedStorage.Shared.Net.Contract)
local DashConfig = require(ReplicatedStorage.Shared.Config.Dash)
local DashRules = require(ReplicatedStorage.Shared.Dash)
local Elemental = require(script.Parent.Elemental)
local Energy = require(ReplicatedStorage.Shared.Energy)
local EnergyConfig = require(ReplicatedStorage.Shared.Config.Energy)
local Fighter = require(ReplicatedStorage.Shared.Fighter)
local FighterSensor = require(ReplicatedStorage.Shared.World.FighterSensor)
local Hit = require(ReplicatedStorage.Shared.Hit)
local HitDebug = require(script.Parent.HitDebug)
local HoldRules = require(ReplicatedStorage.Shared.HoldRules)
local Invulnerable = require(script.Parent.Invulnerable)
local LandingConfig = require(ReplicatedStorage.Shared.Config.Landing)
local LandingRules = require(ReplicatedStorage.Shared.LandingRules)
local LightCombo = require(ReplicatedStorage.Shared.LightCombo)
local Movement = require(script.Parent.Movement)
local MovementConfig = require(ReplicatedStorage.Shared.Config.Movement)
local Ms = require(ReplicatedStorage.Shared.Ms)
local Network = require(script.Parent.Network)
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local Published = require(ReplicatedStorage.Shared.Published)
local Reactions = require(ReplicatedStorage.Shared.Config.Reactions)
local SlideConfig = require(ReplicatedStorage.Shared.Config.Slide)
local SlideRules = require(ReplicatedStorage.Shared.SlideRules)
local Stamina = require(ReplicatedStorage.Shared.Stamina)
local StaminaConfig = require(ReplicatedStorage.Shared.Config.Stamina)
local Status = require(ReplicatedStorage.Shared.Status)
local Statuses = require(ReplicatedStorage.Shared.Config.Statuses)
local SteamField = require(ReplicatedStorage.Shared.SteamField)
local Stride = require(ReplicatedStorage.Shared.Stride)
local StyleRules = require(ReplicatedStorage.Shared.Styles)
local StylesConfig = require(ReplicatedStorage.Shared.Config.Styles)
local Timings = require(ReplicatedStorage.Shared.Config.Timings)
local TrainingDummy = require(script.Parent.TrainingDummy)
local UltBroadcast = require(script.Parent.UltBroadcast)
local UltRules = require(ReplicatedStorage.Shared.UltRules)

-- The Awakening cutscene's length: once the activation cast ends, the caster stands still, cannot be hurt and cannot
-- act for all of it (UltRules.CUTSCENE_SECONDS).
local AWAKEN_HOLD_SECONDS = UltRules.CUTSCENE_SECONDS

type Entry = {
	slot: LightCombo.Slot, -- the Fighter and the combo, with the player's UserId (a dummy's own negative id)
	-- A key of Config/Styles: this life's abilities and light combo.
	style: string,
	character: Model,
	humanoid: Humanoid,
	connections: { RBXScriptConnection },
	-- The unit direction of the dash in progress, for presentation to read; nil otherwise.
	dashDirection: Vector3?,
	-- What was last written to the character's attributes. A new life starts with nothing written.
	published: Published.Record,
	-- The cast, the effects in flight and the statuses: one per life, dropped with the entry.
	elemental: Elemental.State,
	-- The character's WalkSpeed from before anything slowed it (Steam, a frost trail), while it is slowed, and by how much.
	slowBase: number?,
	slowShare: number,
	-- A slow that lasts for a time and not for a place (Combat.slow).
	chill: { share: number, untilTime: number, told: number }?,
	-- The pace of an Awakened way of moving (Server/UltModes) instead of the walk and the sprint.
	paceInstead: number?,
	-- The server times last written for each status (Shared/Presentation), so an unchanged status writes nothing.
	statusUntil: Presentation.Cache,
	-- The last light combo attack id announced to clients as a Swing, so each stage is announced once.
	swingSeen: number,
	-- Elemental Energy, one per life (a new life starts at the spawn value).
	energy: Energy.Energy,
	-- Bumped by every change to the energy other than regenerating; published when it moved since the last write.
	energyVersion: number,
	energyWritten: number,
	-- While charging: the WalkSpeed to give back when the charge ends (the fighter stands still meanwhile).
	chargeWalk: number?,
	-- While charging: the jump to give back. A charge is a planted stance, so jumping is off too (both properties:
	-- which one the Humanoid reads depends on UseJumpPower).
	chargeJump: { height: number, power: number }?,
	-- Why the charge in progress is ending, set by whoever ends it; nil means a stun or a death did.
	chargeEnd: string?,
	-- When the recovery after a charge ends (os.clock): no light attack before it.
	chargeRecoveryUntil: number?,
	-- Stamina, one per life; published when its version moved since the last write, like the energy.
	stamina: Stamina.Stamina,
	staminaWritten: number,
	-- Whether the player holds sprint. Whether the fighter sprints also depends on its state and its stamina.
	wantsSprint: boolean,
	-- The pace now, before any slow or hold: walking toward Stride.target. The one source of WalkSpeed.
	pace: number,
	pacing: thread?,
	-- When the guard now up was raised (os.clock): a blow soon after it is a parry.
	guardRaisedAt: number?,
	-- The last blow somebody landed, so a fighter who burns out or falls soon after is still that one's defeat.
	lastBlow: { by: number, ability: string?, at: number }?,
	defeatTold: boolean,
}

local Combat = {}

-- The style a fighter has when it spawns: the shipped one, or what a Studio command set (the Fire and Water pair
-- that Steam needs, or the Tidal Vanguard); `chosen` holds a player's own, kept across lives.
-- shortcut: a style is only set by a Studio command, until a fighter can choose (Q-03, PHASE3_PLAN A6).
local defaultStyle: string = StylesConfig.default
local chosen: { [number]: string } = {}

-- Declared here so a melee hit can use it; assigned below, with the other things the elemental rules ask of us.
local world: Elemental.World

-- Keyed by the Player, or by a training dummy's Model (a dummy has no Player).
local entries: { [Instance]: Entry } = {}
-- The style data of a fighter's style; Combat.start has checked every style, so this cannot miss.
local function styleOf(entry: Entry): StylesConfig.StyleDef
	return StylesConfig.defs[entry.style]
end
-- Inferno Awakening replaces abilities of the Brawler's kit; a style with none of them has nothing to awaken, so its
-- fighters neither fill the meter nor activate it (PHASE3_PLAN A5 makes forms per style). The self-test's duo pair
-- is such a style, and no check used its Awakening.
local function canAwaken(entry: Entry): boolean
	for _, id in styleOf(entry).loadout do
		if AbilitiesConfig.awakened[id] ~= nil then
			return true
		end
	end
	return false
end
-- A character whose Humanoid has not arrived yet: the listener that waits for it.
local waiting: { [Player]: RBXScriptConnection } = {}
local playerConnections: { [Player]: { RBXScriptConnection } } = {}
-- Inferno Awakening, by UserId. Outside the per-life Entry on purpose: the meter survives a defeat (capped).
-- Dropped when the player leaves.
local awakening: { [number]: Awakening.State } = {}
local started = false

-- Studio training dummies (CombatDebug "dummy"): a practice target that is an ordinary fighter to every rule here,
-- with no Player, so it never acts and never has an Awakening state (awakeningOf finds no Player for its id). Ids
-- count down from DUMMY_FIRST_ID, far below the negative UserIds of Studio's test players (-1, -2, ...).
-- shortcut: Movement's sweep ignores player characters only, so a dash, lunge or push toward a dummy stops short of
-- it where against a player it would run into them; exclude the dummies' folder there if that skews practice.
type Dummy = {
	home: CFrame, -- where every life of it starts, facing whoever it was placed in front of
	guard: boolean, -- hold a block: raised again whenever the fighter is Idle
	model: Model?, -- the current life's body; nil while it is being built or after it was removed
	respawn: thread?, -- the pending respawn after a defeat
}
local DUMMY_FIRST_ID = -1000001
local DUMMY_RESPAWN_SECONDS = 3 -- Temporary: long enough to see the defeat
local dummies: { [number]: Dummy } = {}
local nextDummyId = DUMMY_FIRST_ID
-- The one timer: armed for the soonest moment anything is due. Owned here, replaced on every arm.
local timer: thread? = nil

-- The awakening state of a player who is in the server, made on first use; nil for anyone else.
local function awakeningOf(id: number): Awakening.State?
	local state = awakening[id]
	if state == nil and Players:GetPlayerByUserId(id) ~= nil then
		state = Awakening.new()
		awakening[id] = state
	end
	return state
end

local function write(entry: Entry, name: string, value: any)
	if Published.changed(entry.published, name, value) then
		entry.character:SetAttribute(name, value)
		Published.remember(entry.published, name, value)
	end
end

-- Other services on this server that follow the fight (knockouts, duels, the crowd). They are told what happened; they
-- never change it.
local observers: { (Presentation.Event) -> () } = {}

-- Tell every client something to show once. Clients never change an outcome with it.
local function emit(event: Presentation.Event)
	Network.broadcast("CombatHappened", event)
	for _, observer in observers do
		task.spawn(observer, event)
	end
end

-- Say once per life that a fighter is defeated, after the hit that did it.
local function tellDefeat(entry: Entry)
	if entry.defeatTold or entry.slot.fighter.state ~= "Dead" then
		return
	end
	entry.defeatTold = true
	local blow = entry.lastBlow
	if blow and os.clock() - blow.at > Ms.seconds(Timings.koWindowMs) then
		blow = nil
	end
	emit(
		Presentation.defeat(
			entry.slot.id,
			if blow then blow.by else nil,
			if blow then blow.ability else nil
		)
	)
end

local function publish(entry: Entry)
	local fighter = entry.slot.fighter
	if fighter.state ~= "Dashing" then
		entry.dashDirection = nil -- a direction belongs to its dash only
	end
	-- A combo stage began since the last publish (a request, or a held one starting): tell clients once, if its
	-- swing ran and nothing cancelled it (a late frame can already be in its recovery). If a late frame began
	-- several, only the latest is told.
	local combo = entry.slot.combo
	if combo.attackId ~= entry.swingSeen then
		entry.swingSeen = combo.attackId
		if combo.stage > 0 and (fighter.state == "Attacking" or fighter.state == "Recovering") then
			emit(Presentation.swing(entry.slot.id, combo.stage))
		end
	end
	write(entry, "CombatState", fighter.state)
	write(entry, Presentation.styleAttribute(), entry.style)
	write(entry, "CombatHealth", fighter.health)
	write(entry, "CombatMaxHealth", fighter.maxHealth)
	write(entry, "CombatDashDirection", entry.dashDirection)
	local now, serverNow = os.clock(), workspace:GetServerTimeNow()
	local awake = awakening[entry.slot.id]
	local awakeUntil = if awake
			and fighter.state ~= "Dead"
			and Awakening.isActive(awake, now)
		then awake.activeUntil
		else nil
	write(
		entry,
		Presentation.awakeningUntilAttribute(),
		Presentation.statusUntil(entry.statusUntil, "Awakening", awakeUntil, now, serverNow)
	)
	write(
		entry,
		Presentation.awakeningMeterAttribute(),
		if awake then Awakening.publicMeter(awake, AwakeningConfig) else 0
	)
	-- Energy is written only when it changed other than by regenerating: clients add the regeneration
	-- (Shared/Energy.predict), so a fighter regenerating writes nothing.
	if entry.energyWritten ~= entry.energyVersion then
		entry.energyWritten = entry.energyVersion
		write(entry, Presentation.energyAttribute(), Energy.get(entry.energy, EnergyConfig, now))
		write(entry, Presentation.energyAtAttribute(), serverNow)
		local since = entry.energy.chargingSince
		write(
			entry,
			Presentation.chargeGainAtAttribute(),
			if since then serverNow + (since + EnergyConfig.chargeStartupSeconds - now) else nil
		)
	end
	if entry.staminaWritten ~= entry.stamina.version then
		local value = Stamina.get(entry.stamina, StaminaConfig, now)
		entry.staminaWritten = entry.stamina.version
		write(entry, Presentation.staminaAttribute(), value)
		write(entry, Presentation.staminaAtAttribute(), serverNow)
		write(
			entry,
			Presentation.staminaRateAttribute(),
			Stamina.rate(entry.stamina, StaminaConfig)
		)
		write(
			entry,
			Presentation.staminaRegenAtAttribute(),
			Presentation.after(serverNow, entry.stamina.regenAt - now)
		)
	end
	for kind in Statuses do
		-- A dead fighter shows no status: nothing ticks on a corpse. The set stays for a hit of the same instant.
		local endsAt = if fighter.state == "Dead"
			then nil
			else Status.endsAt(entry.elemental.statuses, kind)
		local until_ = Presentation.statusUntil(entry.statusUntil, kind, endsAt, now, serverNow)
		write(entry, Presentation.statusAttribute(kind), until_)
	end
end

local refresh: () -> ()

-- The Steam clouds of the whole server: one field, one tick for all of them (Shared/SteamField).
local STEAM = Reactions.Steam
local steam = SteamField.new()

-- When the charge in progress has nothing left to give: the energy bar is full, and the Awakening meter too for a fighter
-- who has one to fill. nil when not charging.
local function chargeFullAt(entry: Entry): number?
	local full = Energy.fullAt(entry.energy, EnergyConfig)
	local state = awakening[entry.slot.id]
	if full and state and canAwaken(entry) and not Awakening.isActive(state, os.clock()) then
		local meterAt = Energy.meterFullAt(
			entry.energy,
			EnergyConfig,
			state.meter,
			AwakeningConfig.meterMax
		) :: number
		return math.max(full, meterAt)
	end
	return full
end

-- Arm the timer for the soonest moment anything about any fighter is due.
local function rearm()
	if timer then
		task.cancel(timer)
		timer = nil
	end
	local soonest: number? = nil
	for _, entry in entries do
		local due = LightCombo.nextEventAt(entry.slot.fighter, entry.slot.combo)
		if due ~= nil and (soonest == nil or due < soonest) then
			soonest = due
		end
		local elementalDue = Elemental.nextEventAt(entry.elemental)
		if elementalDue ~= nil and (soonest == nil or elementalDue < soonest) then
			soonest = elementalDue
		end
		local full = chargeFullAt(entry)
		if full ~= nil and (soonest == nil or full < soonest) then
			soonest = full
		end
		local tired = Stamina.nextEventAt(entry.stamina, StaminaConfig)
		if tired ~= nil and (soonest == nil or tired < soonest) then
			soonest = tired
		end
	end
	local steamDue = SteamField.nextEventAt(steam, STEAM)
	if steamDue ~= nil and (soonest == nil or steamDue < soonest) then
		soonest = steamDue
	end
	if soonest == nil then
		return
	end
	timer = task.delay(math.max(0, soonest - os.clock()), function()
		timer = nil
		refresh()
	end)
end

local function stopWaiting(player: Player)
	local connection = waiting[player]
	if connection then
		waiting[player] = nil
		connection:Disconnect()
	end
end

-- Give back the walk and the jump a charge took (idempotent): at the charge's end, and when the entry goes.
local function unplant(entry: Entry)
	if entry.chargeWalk ~= nil then
		entry.humanoid.WalkSpeed = entry.chargeWalk :: number
		entry.chargeWalk = nil
	end
	local jump = entry.chargeJump
	if jump then
		entry.humanoid.JumpHeight = jump.height
		entry.humanoid.JumpPower = jump.power
		entry.chargeJump = nil
	end
end

-- Give the fighter a pace. A slow, a charge or a hold sits on top of it and is kept.
local function writePace(entry: Entry, pace: number)
	entry.pace = pace
	local value = pace
	if entry.slowBase ~= nil then
		entry.slowBase = pace
		value = pace * (1 - entry.slowShare)
	end
	local hold = Invulnerable.holding(entry.humanoid)
	if entry.chargeWalk ~= nil then
		entry.chargeWalk = value
	elseif hold then
		hold.walk = value
	else
		entry.humanoid.WalkSpeed = value
	end
end

local function endPacing(entry: Entry)
	if entry.pacing then
		task.cancel(entry.pacing)
		entry.pacing = nil
	end
end

-- A slide that was left for something else hands its speed to that: a strike is carried forward by it, a guard is not.
local CARRIED: { [string]: number } = table.freeze({
	Attacking = SlideConfig.strikeCarrySeconds,
	Blocking = SlideConfig.guardCarrySeconds,
})
local function settleSlide(entry: Entry)
	local state = entry.slot.fighter.state
	if state ~= "Sliding" then
		Movement.carry(entry.character, CARRIED[state] or 0, SlideConfig.peakSpeed)
	end
end

-- Bring stamina in line with what the fighter is doing, and set its pace walking toward what that calls for.
local function settleStride(entry: Entry, now: number)
	local state = entry.slot.fighter.state
	local stamina = entry.stamina
	Stamina.setGuarding(stamina, StaminaConfig, state == "Blocking", now)
	if state ~= "Blocking" then
		entry.guardRaisedAt = nil
	end
	if state == "Dead" then
		Stamina.setSprinting(stamina, StaminaConfig, false, now)
		endPacing(entry)
		return
	end
	local sprinting =
		Stamina.setSprinting(stamina, StaminaConfig, entry.wantsSprint and state == "Idle", now)
	if not sprinting and stamina.value <= 0 then
		entry.wantsSprint = false -- ran dry: the player has to ask again
	end
	local function wanted(): number
		local now_ = entry.slot.fighter.state
		return if entry.paceInstead and now_ ~= "Blocking"
			then entry.paceInstead
			else Stride.target(MovementConfig, now_, entry.stamina.sprinting)
	end
	local target = wanted()
	if entry.pace == target or entry.pacing then
		return -- there, or on the way (the walk below looks at the target afresh at each step)
	end
	local step = Ms.seconds(MovementConfig.rampStepMs)
	local function walk()
		entry.pacing = nil
		local goal = wanted()
		writePace(entry, Stride.step(MovementConfig, entry.pace, goal, step))
		if entry.pace ~= goal then
			entry.pacing = task.delay(step, walk)
		end
	end
	walk()
end

local function drop(key: Instance)
	local entry = entries[key]
	if not entry then
		return
	end
	entries[key] = nil
	for _, connection in entry.connections do
		connection:Disconnect()
	end
	endPacing(entry)
	-- A body removed mid-charge without dying (reset by a script, kept somewhere) must not stay planted.
	unplant(entry)
	Movement.stop(entry.character, false)
	rearm() -- nothing of this fighter is due any more
end

local function remove(player: Player)
	stopWaiting(player)
	drop(player)
end

-- A cast that is cancelled before it leaves (a stun or a death): tell clients, so its wind-up can stop.
local function interruptCast(entry: Entry)
	local casting = entry.elemental.casting
	if casting then
		emit(Presentation.interrupted(entry.slot.id, casting.def.id))
	end
end

-- End a charge the Fighter has left (let go, the time limit, a stun, a death) or that has filled the bar.
local function settleCharge(entry: Entry, now: number)
	local energy = entry.energy
	-- A charge whose energy was already stopped at the moment of its hit still has its WalkSpeed to give back.
	if not Energy.isCharging(energy) and entry.chargeWalk == nil then
		return
	end
	local fighter = entry.slot.fighter
	Fighter.update(fighter, now)
	local reason: string? = nil
	if fighter.state ~= "Charging" then
		reason = entry.chargeEnd
			or (if fighter.state == "Recovering" then "Released" else "Interrupted")
	else
		local full = chargeFullAt(entry)
		if full and now >= full - 1e-6 then
			Fighter.release(fighter, now, "Charging")
			reason = "Full"
		end
	end
	if reason == nil then
		return
	end
	Energy.stopCharging(energy, EnergyConfig, now)
	entry.chargeEnd = nil
	-- what the charge gave the Awakening meter, up to the moment it ended
	local state = awakening[entry.slot.id]
	if state and fighter.state ~= "Dead" and canAwaken(entry) then
		Awakening.focus(state, Energy.meterEarned(energy, EnergyConfig), now, AwakeningConfig)
	end
	-- The charge's own recovery is a real punish window: a light attack may not cut it (D-021 lets one cut a dash's
	-- or an ability's recovery, not this one).
	entry.chargeRecoveryUntil = if fighter.state == "Recovering" then fighter.stateEndsAt else nil
	unplant(entry)
	entry.energyVersion += 1
	emit(Presentation.chargeEnd(entry.slot.id, reason :: string))
end

-- A fighter who dashes, strikes, guards or casts out of a charge leaves it for that at once. A hit still catches it: the
-- recovery after letting go, and after a blow, is unchanged.
local function leaveCharge(entry: Entry, now: number)
	if entry.slot.fighter.state == "Charging" and Fighter.breakCharge(entry.slot.fighter, now) then
		entry.chargeEnd = "Released"
		settleCharge(entry, now)
	end
end

-- Defeat ends Awakening and caps the meter (idempotent: a defeat is reported more than once).
local function defeated(entry: Entry)
	local state = awakening[entry.slot.id]
	if state then
		Awakening.onDefeat(state, AwakeningConfig)
	end
end

local function die(entry: Entry)
	defeated(entry)
	Fighter.kill(entry.slot.fighter)
	LightCombo.interrupt(entry.slot.combo)
	interruptCast(entry)
	Elemental.onDeath(entry.elemental)
	Movement.stop(entry.character, false)
	settleCharge(entry, os.clock())
	publish(entry)
	rearm()
	-- deferred: when a blow killed it, that blow's Hit event goes out first
	task.defer(tellDefeat, entry)
end

-- Humanoid.Died can be delivered after the Health write that caused it (deferred events), so an
-- entry point must not trust the Fighter alone: a dead Humanoid means a dead Fighter.
local function reconcile(entry: Entry)
	if entry.humanoid.Health <= 0 then
		die(entry)
	end
end

local function toVec(vector: Vector3): Hit.Vec
	return { x = vector.X, y = vector.Y, z = vector.Z }
end

-- A NaN or infinite coordinate has a NaN or infinite length.
local function isFiniteVector(vector: Vector3): boolean
	local length = vector.Magnitude
	return length == length and length ~= math.huge
end

local function rootOf(entry: Entry): BasePart?
	local root = entry.character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

-- Whether an attack can reach this fighter. A protected one is not a target at all, so a hit leaves no status,
-- reaction or block reward on it. A Humanoid already at 0 is dead even if its Died event has not run yet.
local function targetable(entry: Entry): boolean
	return entry.slot.fighter.state ~= "Dead"
		and entry.humanoid.Health > 0
		and not Invulnerable.isOn(entry.character)
end

-- Remove health and, for a stunning hit, stun from `at`. Returns the health removed. A lethal hit
-- kills the character: Humanoid.Died then runs die() again, which is harmless.
local function hurt(entry: Entry, amount: number, stunSeconds: number, at: number): number
	if Invulnerable.isOn(entry.character) then
		return 0 -- a sky-drop dive or landing, an Awakening cast: nothing damages or stuns
	end
	local fighter = entry.slot.fighter
	local applied, died = Fighter.damage(fighter, amount)
	if died or (stunSeconds > 0 and fighter.state == "Charging") then
		Energy.stopCharging(entry.energy, EnergyConfig, at) -- no charging energy after the blow that ended it
	end
	if died then
		defeated(entry)
		LightCombo.interrupt(entry.slot.combo)
		interruptCast(entry)
		Elemental.onDeath(entry.elemental)
		Movement.stop(entry.character, false)
		entry.humanoid.Health = 0
	elseif stunSeconds > 0 and Fighter.stun(fighter, stunSeconds, at) then
		LightCombo.interrupt(entry.slot.combo)
		interruptCast(entry)
		Elemental.cancelCast(entry.elemental) -- a stunned caster's ability never leaves
		Movement.stop(entry.character, true)
	end
	return applied
end

local function entryById(id: number): Entry?
	for _, entry in entries do
		if entry.slot.id == id then
			return entry
		end
	end
	return nil
end

-- One hit on `victim` from `from`: a block in front cuts the damage and the stun (unless the hit is damage over
-- time), then health, stun and death as everywhere. Returns the health removed and whether the victim lives.
local function strike(
	victim: Entry,
	from: Hit.Vec,
	damage: number,
	stunSeconds: number,
	at: number,
	blockable: boolean,
	cause: Elemental.Cause?
): (number, boolean, boolean)
	-- An Awakened attacker hits harder. Damage over time has no cause, so it is never scaled.
	local attacker = if cause then awakeningOf(cause.by) else nil
	if attacker then
		damage *= Awakening.damageScale(attacker, at, AwakeningConfig)
	end
	local root = rootOf(victim)
	local blocked = false
	local guard: string? = nil
	if blockable and root and not Invulnerable.isOn(victim.character) then
		local fullDamage, fullStun = damage, stunSeconds
		damage, stunSeconds = BlockRules.resolve(
			victim.slot.fighter.state,
			toVec(root.Position),
			toVec(root.CFrame.LookVector),
			from,
			BlockConfig,
			damage,
			stunSeconds
		)
		blocked = damage < fullDamage or stunSeconds < fullStun
		local raisedAt = victim.guardRaisedAt
		if blocked and raisedAt and BlockRules.isParry(BlockConfig, raisedAt, at) then
			-- timed: nothing gets through, not even what breaks a guard
			guard = "Parry"
			damage, stunSeconds = 0, 0
			Stamina.parried(victim.stamina, StaminaConfig, at)
		elseif blocked then
			if cause and cause.breaksGuard then
				stunSeconds = fullStun -- Breaker Fist: the block cut the damage, not the stun
			end
			if not Stamina.absorb(victim.stamina, StaminaConfig, fullDamage, at) then
				guard = "Break"
				stunSeconds = math.max(stunSeconds, Ms.seconds(BlockConfig.guardBreakMs))
			end
		end
	end
	-- A damaging hit ends a charge (into its recovery, which a stun then cuts). Damage over time does not.
	if cause and damage > 0 then
		if victim.slot.fighter.state == "Charging" then
			victim.chargeEnd = "Interrupted"
			Fighter.release(victim.slot.fighter, at, "Charging")
		end
		-- Also when the charge has just ended: a blow of the same late frame that was earlier in time, but is
		-- resolved after a later one (melee first), moves the end of the charge back to its own moment.
		Energy.stopCharging(victim.energy, EnergyConfig, at)
	end
	if cause and damage > 0 then
		victim.lastBlow = { by = cause.by, ability = cause.ability, at = os.clock() }
	end
	local applied = hurt(victim, damage, stunSeconds, at)
	if cause and (applied > 0 or blocked) then
		-- both are in combat from now for a while: no travel, no photo mode (Shared/CombatLock)
		local untilTime = workspace:GetServerTimeNow() + Ms.seconds(Timings.outOfCombatMs)
		victim.character:SetAttribute(CombatLock.ATTRIBUTE, untilTime)
		local by = entryById(cause.by)
		if by and by ~= victim then
			by.character:SetAttribute(CombatLock.ATTRIBUTE, untilTime)
			-- a parry turns a blow struck with the body on whoever struck it; a wave or a thrown thing just ends
			if guard == "Parry" and cause.ability == nil then
				hurt(by, 0, Ms.seconds(BlockConfig.parryStunMs), at)
			end
		end
	end
	-- Hits fill the meter, damage over time and Steam do not (they have no cause). The victim of a lethal hit
	-- gains nothing: defeat has just capped their meter.
	if cause then
		local taken = if victim.slot.fighter.state ~= "Dead" and canAwaken(victim)
			then awakeningOf(victim.slot.id)
			else nil
		local half = applied * AwakeningConfig.gainPerHealth
		-- A dead attacker (its wave or Burning outlived it) gains nothing: defeat capped its meter.
		local by = if cause then entryById(cause.by) else nil
		if attacker and by and by.slot.fighter.state ~= "Dead" and canAwaken(by) then
			Awakening.gain(attacker, half, at, AwakeningConfig)
		end
		if taken then
			Awakening.gain(
				taken,
				half + (if blocked then AwakeningConfig.gainPerBlock else 0),
				at,
				AwakeningConfig
			)
		end
	end
	if applied > 0 or blocked then
		emit(
			Presentation.hit(
				victim.slot.id,
				if cause then cause.by else nil,
				if cause then cause.ability else nil,
				applied,
				blocked,
				guard,
				if victim.slot.fighter.state == "Dead" then true else nil
			)
		)
	end
	return applied, victim.slot.fighter.state ~= "Dead" and victim.humanoid.Health > 0, blocked
end

-- A combo stage's hit landed: pick who it reaches and hurt them. The attacker is not checked for being
-- dead: a hit that landed at the same instant as the blow that killed it is a trade, and one that was
-- cancelled earlier never reached here.
local function resolveHit(attacker: Entry, event: LightCombo.Event)
	local combo = styleOf(attacker).combo
	local stage = combo.stages[event.stage]
	local root = rootOf(attacker)
	if not (root and stage) then
		return
	end
	local origin, look = root.Position, root.CFrame.LookVector
	if not (isFiniteVector(origin) and isFiniteVector(look)) then
		return -- a broken character: no hit, and nothing for the timer to trip over
	end

	local targets: { Hit.Target } = {}
	local byId: { [number]: Entry } = {}
	for _, other in entries do
		local otherRoot = rootOf(other)
		local id = other.slot.id
		if id ~= attacker.slot.id and otherRoot then
			table.insert(targets, {
				id = id,
				position = toVec(otherRoot.Position),
				alive = targetable(other),
			})
			byId[id] = other
		end
	end

	local ids =
		Hit.select(toVec(origin), toVec(look), targets, stage, combo.maxTargets, attacker.slot.id)
	HitDebug.draw(origin, look, stage.range, stage.halfAngleDegrees)
	-- A stage with a status carries its element, so the hit leaves the status and can start a reaction.
	local status = stage.status
	local source: Elemental.Source? = if status
		then { element = Statuses[status].element, status = status }
		else nil
	local connected = false
	for _, id in ids do
		local victim = byId[id]
		if victim then
			if source then
				Elemental.settle(victim.elemental, id, world, event.at)
			end
			local applied, survives, blocked = strike(
				victim,
				toVec(origin),
				stage.damage,
				stage.stunSeconds,
				event.at,
				true,
				{ by = attacker.slot.id, ability = nil }
			)
			connected = connected or (applied > 0 and not blocked)
			if source then
				Elemental.landed(
					victim.elemental,
					id,
					attacker.slot.id,
					source,
					{ applied = applied, survives = survives, blocked = blocked },
					world,
					event.at
				)
			end
		end
	end
	-- A hit that did damage and was not blocked opens the attacker's cancel window (Shared/LightCombo).
	if connected then
		LightCombo.connected(attacker.slot.fighter, attacker.slot.combo, combo, event)
		-- A melee hit that landed and did damage earns energy by its stage, once per swing (not per target). A
		-- dead attacker's trade earns nothing.
		if attacker.slot.fighter.state ~= "Dead" then
			Energy.reward(
				attacker.energy,
				EnergyConfig,
				event.stage,
				event.stage == #combo.stages,
				event.at
			)
			attacker.energyVersion += 1
		end
	end
end

local NOWHERE: Hit.Vec = { x = 0, y = 0, z = 0 }

-- A fighter is slowed while it stands in any cloud, by the cloud's slowFraction, never stacking across clouds, and for as
-- long as a chill lasts; the stronger of the two counts. Checked when a cloud appears, ticks or goes and when a chill
-- begins or ends, so the slow follows a fighter within one tick (0.5 s).
local function updateSlow()
	for _, entry in entries do
		local root = rootOf(entry)
		local alive = entry.slot.fighter.state ~= "Dead" and entry.humanoid.Health > 0
		local inside = alive
			and root ~= nil
			and SteamField.anyInside(
				steam,
				root.Position.X,
				root.Position.Y,
				root.Position.Z,
				STEAM,
				AbilitiesConfig.heightStuds
			)
		-- A charging or planted fighter stands still: its slow applies to the speed it gets back.
		local hold = Invulnerable.holding(entry.humanoid)
		local walk = entry.chargeWalk or (if hold then hold.walk else entry.humanoid.WalkSpeed)
		local chill = entry.chill
		local share = if inside then STEAM.slowFraction else 0
		if chill and alive and chill.untilTime > os.clock() then
			share = math.max(share, chill.share)
		end
		if share ~= entry.slowShare then
			local value, base = HoldRules.slow(entry.slowBase or walk, nil, share > 0, share)
			entry.slowBase, entry.slowShare = base, share
			if entry.chargeWalk ~= nil then
				entry.chargeWalk = value
			elseif hold then
				hold.walk = value
			else
				entry.humanoid.WalkSpeed = value
			end
		end
	end
end

-- One tick of one cloud: everyone alive inside it is hurt, its creator too (row 7). Not blockable.
local function tickCloud(zone: SteamField.Zone, at: number)
	local hit: { Entry } = {}
	for _, entry in entries do
		local root = rootOf(entry)
		if
			root
			and entry.slot.fighter.state ~= "Dead"
			and entry.humanoid.Health > 0
			and SteamField.inside(
				zone,
				root.Position.X,
				root.Position.Y,
				root.Position.Z,
				STEAM,
				AbilitiesConfig.heightStuds
			)
		then
			table.insert(hit, entry)
		end
	end
	for _, entry in hit do
		strike(entry, NOWHERE, STEAM.tickDamage, 0, at, false, nil)
	end
end

-- What Shared-side elemental rules need from the world: where fighters are, where a wall is, how a hit lands.
world = {
	targets = function()
		local targets: { Hit.Target } = {}
		for _, entry in entries do
			local root = rootOf(entry)
			if root then
				table.insert(targets, {
					id = entry.slot.id,
					position = toVec(root.Position),
					alive = targetable(entry),
				})
			end
		end
		return targets
	end,
	state = function(id)
		local entry = entryById(id)
		return if entry then entry.elemental else nil
	end,
	launch = function(owner, dx, dz, range)
		local entry = entryById(owner)
		local root = if entry then rootOf(entry) else nil
		if not (entry and root) then
			return nil
		end
		-- A cast's only movement is its own lunge, due to end now. End it first, so its overshoot correction
		-- runs before the origin is read: a Strike at the end of a lunge must not land from where a late frame
		-- carried the caster past the planned 12 studs.
		Movement.stop(entry.character, false)
		local origin, look = root.Position, root.CFrame.LookVector
		if not (isFiniteVector(origin) and isFiniteVector(look)) then
			return nil
		end
		local x, z = DashRules.direction(dx, dz, toVec(look))
		if x == nil or z == nil then
			return nil
		end
		-- Walls stop it; fighters do not (a hit is decided by the sweep, not by the ray).
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.RespectCanCollide = true
		local characters: { Instance } = {}
		for _, other in entries do
			table.insert(characters, other.character)
		end
		params.FilterDescendantsInstances = characters
		local wall = workspace:Raycast(origin, Vector3.new(x, 0, z) * range, params)
		local free = if wall then math.max(0, wall.Distance - DashConfig.wallSkinStuds) else range
		return { origin = toVec(origin), direction = { x = x, y = 0, z = z }, freeStuds = free }
	end,
	reachable = function(from, id)
		local entry = entryById(id)
		local root = if entry then rootOf(entry) else nil
		-- A broken character must not make Raycast throw inside sync, which would stop the timer.
		if not root or not isFiniteVector(root.Position) then
			return false
		end
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.RespectCanCollide = true
		local characters: { Instance } = {}
		for _, other in entries do
			table.insert(characters, other.character)
		end
		params.FilterDescendantsInstances = characters
		local origin = Vector3.new(from.x, from.y, from.z)
		return workspace:Raycast(origin, root.Position - origin, params) == nil
	end,
	reacted = function(owner, victim, reaction, at)
		local entry = entryById(victim)
		local root = if entry then rootOf(entry) else nil
		if not root or not isFiniteVector(root.Position) then
			return
		end
		local p = root.Position
		emit(Presentation.reaction(reaction.id, victim, owner, p.X, p.Y, p.Z))
		if reaction.id == STEAM.id then
			local newId = steam.nextId
			local decision = SteamField.admit(steam, owner, p.X, p.Y, p.Z, at, STEAM)
			if decision.kind == "create" then
				if decision.evictId then
					emit(Presentation.cloudEnd(decision.evictId))
				end
				emit(Presentation.cloudStart(newId, owner, p.X, p.Y, p.Z, STEAM.durationSeconds))
			elseif decision.kind == "refresh" and decision.zoneId then
				emit(Presentation.cloudRefresh(decision.zoneId, STEAM.durationSeconds))
			end
			updateSlow()
		end
	end,
	launched = function(owner, ability, origin, direction, range)
		emit(
			Presentation.launch(
				owner,
				ability,
				origin.x,
				origin.y,
				origin.z,
				direction.x,
				direction.z,
				range
			)
		)
	end,
	strike = function(id, from, damage, stunSeconds, at, blockable, cause)
		local victim = entryById(id)
		if not victim then
			return nil
		end
		local applied, survives, blocked =
			strike(victim, from, damage, stunSeconds, at, blockable, cause)
		return { applied = applied, survives = survives, blocked = blocked }
	end,
	push = function(id, from, def)
		local victim = entryById(id)
		local root = if victim then rootOf(victim) else nil
		-- Only a fighter the hit left stunned is pushed. One that was dashing or lunging was stopped by the stun
		-- (hurt) and is pushed instead, once that movement is ended below.
		if not (victim and root) or victim.slot.fighter.state ~= "Stunned" then
			return
		end
		-- End the stunned fighter's own dash or lunge first (its end check may move the character), so the push
		-- starts from where the character really is.
		Movement.stop(victim.character, false)
		local at = root.Position
		if not isFiniteVector(at) then
			return
		end
		-- Away from where the ability left, along the ground (toward it, for a pull). A victim right on top of it
		-- has no direction.
		local dx, dz = at.X - from.x, at.Z - from.z
		local studs = def.knockbackStuds or 0
		if def.knockbackToward then
			local gap = math.sqrt(dx * dx + dz * dz)
			-- A pull is the Roar's own full push turned around, and the caster's body stops it. Every shorter or
			-- slower pull tried failed in Studio (S17-7): 2 studs in 0.3 s and 4 studs in 0.3 s (8 and 15 studs a
			-- second) never moved the victim, and 2 studs in 0.1 s moved it once in two runs. Only the full push
			-- (6 studs in 0.3 s, about 23 a second) has moved a character every time (S15-4).
			-- shortcut: a victim closer than the push's length runs into the caster and may shove them; measure
			-- in Studio and give the pull its own stop if that feels wrong.
			if gap <= AwakeningConfig.hookStopStuds then
				return
			end
			dx, dz = -dx, -dz
		end
		local x, z = DashRules.direction(dx, dz, { x = 0, y = 0, z = 0 })
		if x == nil or z == nil or studs <= 0 then
			return
		end
		local seconds = AbilitiesConfig.knockbackSeconds
		local push = Abilities.knockback(def, DashConfig, seconds, studs)
		local clear = Movement.clearDistance(victim.character, root, x, z, push)
		local plan = if clear ~= nil then DashRules.plan(push, clear) else nil
		-- The force bound and the easing are the player's dash's: a push is as strong a drive as a dash, just
		-- shorter, so it moves a character at rest the same way (Dash.maxSpeed).
		local run = if plan then Movement.prepare(root, x, z, plan, DashConfig) else nil
		if run then
			Movement.begin(victim.character, run, os.clock() + seconds)
		end
	end,
	awakened = function(owner, at)
		-- A style switched during the activation cast (Studio only) must not start a state it cannot have.
		local by = entryById(owner)
		local state = if by and canAwaken(by) then awakeningOf(owner) else nil
		if by and state and Awakening.activate(state, at, AwakeningConfig) then
			emit(Presentation.awakened(owner))
			-- The cutscene starts only now, so a stun during the cast still stops it and keeps the meter.
			LightCombo.interrupt(by.slot.combo)
			Invulnerable.set(by.character, AWAKEN_HOLD_SECONDS)
			Invulnerable.holdStill(by.humanoid, AWAKEN_HOLD_SECONDS)
			local player = Players:GetPlayerByUserId(owner)
			if player then
				UltBroadcast.publish(player, "Heavy") -- clients play the level's halo and environment
			end
		end
	end,
	burnScale = function(owner, at)
		local state = awakeningOf(owner)
		return if state then Awakening.burnScale(state, at, AwakeningConfig) else 1
	end,
}

-- Bring every fighter up to date: a dead Humanoid means a dead Fighter, then everything due runs in
-- time order across all of them and the hits that landed are resolved as they come.
local function sync(now: number)
	local slots: { LightCombo.Slot } = {}
	local byId: { [number]: Entry } = {}
	for _, entry in entries do
		reconcile(entry)
		table.insert(slots, entry.slot)
		byId[entry.slot.id] = entry
	end
	LightCombo.advanceAll(
		slots,
		function(slot)
			return styleOf(byId[slot.id]).combo
		end,
		now,
		function(slot, event)
			local attacker = byId[slot.id]
			if attacker then
				resolveHit(attacker, event)
			end
		end
	)
	-- Casts that leave, effects that arrive and Burning ticks that are due, in time order across all fighters (a
	-- late frame must not let a later stun cancel a cast that had already left), equal moments lowest id first.
	-- Each pass brings one fighter up to its own soonest moment, so that moment is consumed.
	-- Not the melee hits above: those all resolve first (shortcut, see Elemental).
	while true do
		local next: Entry? = nil
		local nextAt = math.huge
		local steamAt = SteamField.nextEventAt(steam, STEAM)
		for _, entry in entries do
			local at = Elemental.nextEventAt(entry.elemental)
			if
				at ~= nil
				and at <= now
				and (at < nextAt or (at == nextAt and next ~= nil and entry.slot.id < next.slot.id))
			then
				next, nextAt = entry, at
			end
		end
		if steamAt ~= nil and steamAt <= now and steamAt < nextAt then
			SteamField.advance(steam, STEAM, steamAt, tickCloud, function(zone)
				emit(Presentation.cloudEnd(zone.id))
			end)
			updateSlow()
		elseif next ~= nil then
			Elemental.advance(next.elemental, next.slot.id, world, nextAt)
		else
			break
		end
	end
	-- Charges the Fighter has left by now (its time limit, a stun) end before any request is judged.
	for _, entry in entries do
		settleCharge(entry, now)
	end
end

-- Everything that follows an entry point: publish what clients read, and arm the timer.
local function settle()
	local now = os.clock()
	for _, entry in entries do
		settleCharge(entry, now)
		settleSlide(entry)
		settleStride(entry, now)
	end
	for _, entry in entries do
		local dummy = dummies[entry.slot.id]
		if dummy and dummy.guard then
			-- shortcut: a raise refused by the block cooldown (a stun shorter than 0.6 s broke it) waits for the
			-- next event to be tried again; give the guard its own timer if a held block must never drop.
			BlockRules.raise(entry.slot.fighter, entry.slot.combo, BlockConfig, os.clock())
		end
		publish(entry)
	end
	rearm()
	for _, entry in entries do
		tellDefeat(entry)
	end
end

function refresh()
	sync(os.clock())
	settle()
end

-- `key` is the Player, or a dummy's Model; `id` the fighter's slot id.
local function adopt(key: Instance, id: number, character: Model, humanoid: Humanoid)
	-- Everything due before this life began is settled first: a new fighter must not take a blow that
	-- landed before it existed, even if the timer for it ran late.
	sync(os.clock())
	local entry: Entry = {
		slot = {
			id = id,
			fighter = Fighter.new(CombatConfig.maxHealth),
			combo = LightCombo.new(),
		},
		style = chosen[id] or defaultStyle,
		character = character,
		humanoid = humanoid,
		connections = {},
		dashDirection = nil,
		published = Published.new(),
		statusUntil = {},
		swingSeen = 0,
		elemental = Elemental.new(),
		energy = Energy.new(EnergyConfig, os.clock()),
		energyVersion = 1,
		energyWritten = 0,
		chargeWalk = nil,
		chargeJump = nil,
		chargeEnd = nil,
		chargeRecoveryUntil = nil,
		stamina = Stamina.new(StaminaConfig, os.clock()),
		staminaWritten = 0,
		slowShare = 0,
		chill = nil,
		paceInstead = nil,
		wantsSprint = false,
		pace = MovementConfig.walk,
		pacing = nil,
		guardRaisedAt = nil,
		lastBlow = nil,
		defeatTold = false,
	}
	entries[key] = entry
	writePace(entry, MovementConfig.walk)
	-- Clients find a fighter's character from an event's `who` by this, players and dummies alike.
	write(entry, "CombatFighterId", id)
	-- A life that ended without a Died event (a respawn on request) must not hand its Awakening to the next.
	local carried = awakening[id]
	if carried then
		carried.activeUntil = nil
	end
	table.insert(
		entry.connections,
		humanoid.Died:Connect(function()
			die(entry)
		end)
	)
	reconcile(entry) -- already dead before we connected
	settle()
end

local function onCharacter(player: Player, character: Model)
	remove(player) -- belt and braces: CharacterRemoving normally did this already
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		adopt(player, player.UserId, character, humanoid)
		return
	end
	-- The Humanoid can arrive after the character. Wait for it with a listener that remove() ends
	-- when the character goes away or the player leaves.
	waiting[player] = character.ChildAdded:Connect(function()
		-- Look the Humanoid up now rather than trusting the child that fired the event: with deferred
		-- events it may already have been replaced.
		local found = character:FindFirstChildOfClass("Humanoid")
		if found and player.Character == character then
			stopWaiting(player)
			adopt(player, player.UserId, character, found)
		end
	end)
end

local function onPlayer(player: Player)
	if playerConnections[player] then
		return
	end
	local connections: { RBXScriptConnection } = {}
	playerConnections[player] = connections
	table.insert(
		connections,
		player.CharacterAdded:Connect(function(character)
			onCharacter(player, character)
		end)
	)
	table.insert(
		connections,
		player.CharacterRemoving:Connect(function()
			remove(player)
		end)
	)
	if player.Character then
		task.spawn(onCharacter, player, player.Character)
	end
end

local function onPlayerRemoving(player: Player)
	remove(player)
	awakening[player.UserId] = nil
	chosen[player.UserId] = nil
	-- The owner left: their clouds go at once (a cloud outlives its owner's death, not their leaving).
	for _, id in SteamField.removeOwner(steam, player.UserId) do
		emit(Presentation.cloudEnd(id))
	end
	updateSlow()
	rearm()
	local connections = playerConnections[player]
	if connections then
		playerConnections[player] = nil
		for _, connection in connections do
			connection:Disconnect()
		end
	end
end

-- End a dummy's current life now: its pending respawn, its entry (connections, movement) and its body.
local function endDummyLife(dummy: Dummy)
	if dummy.respawn then
		task.cancel(dummy.respawn)
		dummy.respawn = nil
	end
	local model = dummy.model
	if model then
		dummy.model = nil
		drop(model)
		model:Destroy()
	end
end

-- A new life for dummy `id` at its home, at full health: a fresh Entry through adopt, as a respawned player gets.
-- Building the body yields, so a dummy cleared or given another life meanwhile throws this body away.
local function liveDummy(id: number)
	local dummy = dummies[id]
	if not dummy then
		return
	end
	local model, humanoid = TrainingDummy.build()
	if dummies[id] ~= dummy or dummy.model ~= nil then
		model:Destroy()
		return
	end
	dummy.model = model
	-- The id goes on before the body is parented: a client that sees the body appear must already find it
	-- (Animation/AnimationController attaches dummies on sight).
	model:SetAttribute("CombatFighterId", id)
	TrainingDummy.place(model, dummy.home)
	adopt(model, id, model, humanoid)
	local entry = entries[model]
	-- Defeat runs Combat's own die() (connected by adopt); the body then stays down a moment and is replaced.
	table.insert(
		entry.connections,
		humanoid.Died:Connect(function()
			if dummy.respawn == nil then
				dummy.respawn = task.delay(DUMMY_RESPAWN_SECONDS, function()
					dummy.respawn = nil -- this thread: endDummyLife must not cancel it
					endDummyLife(dummy)
					liveDummy(id)
				end)
			end
		end)
	)
	-- Deleted by hand in Studio: the fighter goes, like a removed character, and so does the dummy (no respawn, no
	-- longer counted by dummyclear). A body this module replaces is never its dummy's model any more by then.
	table.insert(
		entry.connections,
		model.AncestryChanged:Connect(function()
			if dummy.model == model and not model:IsDescendantOf(workspace) then
				dummy.model = nil
				if dummy.respawn then
					task.cancel(dummy.respawn)
					dummy.respawn = nil
				end
				if dummies[id] == dummy then
					dummies[id] = nil
				end
				drop(model)
			end
		end)
	)
end

local function clearDummies(): number
	local count = 0
	for _, dummy in dummies do
		endDummyLife(dummy)
		count += 1
	end
	table.clear(dummies)
	TrainingDummy.removeFolder()
	return count
end

-- Studio-only reading of the Steam clouds, for the self-test.
function Combat.steamZones(): { SteamField.Zone }
	return table.clone(steam.zones)
end

-- Remove health from a player's fighter. Returns the health actually removed: 0 for the dead and
-- for a player with no living character. A lethal hit kills the character.
function Combat.damage(player: Player, amount: number): number
	local entry = entries[player]
	if not entry then
		return 0
	end
	local now = os.clock() -- one reading for the whole operation: nothing may fall between two of them
	sync(now)
	local applied = hurt(entry, amount, 0, now)
	settle()
	return applied
end

-- Stun a player's fighter. Returns whether it was stunned (a dodge, and the dead, cannot be).
function Combat.stun(player: Player, seconds: number): boolean
	local entry = entries[player]
	if not entry then
		return false
	end
	local now = os.clock()
	sync(now)
	if Invulnerable.isOn(entry.character) then
		return false
	end
	local stunned = Fighter.stun(entry.slot.fighter, seconds, now)
	if stunned then
		Energy.stopCharging(entry.energy, EnergyConfig, now)
		LightCombo.interrupt(entry.slot.combo)
		interruptCast(entry)
		Elemental.cancelCast(entry.elemental)
		Movement.stop(entry.character, true)
	end
	settle()
	return stunned
end

-- The fighter's combat state ("Idle", "Attacking", "Stunned", "Dead"...), nil without a living entry.
function Combat.getState(player: Player): string?
	local entry = entries[player]
	if not entry then
		return nil
	end
	sync(os.clock())
	settle()
	return entry.slot.fighter.state
end

-- Hear every CombatHappened event on the server, after it went out to the clients.
function Combat.observe(listener: (Presentation.Event) -> ())
	table.insert(observers, listener)
end

-- A practice dummy that stays: an ordinary fighter to every rule here, back at `home` a moment after each defeat. Returns
-- its fighter id. The body takes a moment to build.
function Combat.addDummy(home: CFrame): number
	local id = nextDummyId
	nextDummyId -= 1
	dummies[id] = { home = home, guard = false, model = nil, respawn = nil }
	liveDummy(id)
	return id
end

-- Have a dummy throw its next light attack, if it can.
function Combat.dummyStrike(id: number): boolean
	local dummy = dummies[id]
	local entry = if dummy and dummy.model then entries[dummy.model] else nil
	if not entry then
		return false
	end
	local now = os.clock()
	sync(now)
	local outcome =
		LightCombo.request(entry.slot.fighter, entry.slot.combo, styleOf(entry).combo, now)
	settle()
	return outcome ~= "refused"
end

-- Throw a fighter back from a point by up to `studs`, stunned for a moment: no damage and no block. For a clash.
function Combat.shove(id: number, from: Vector3, studs: number, stunSeconds: number)
	local entry = entryById(id)
	if not entry or not isFiniteVector(from) then
		return
	end
	local now = os.clock()
	sync(now)
	if Fighter.stun(entry.slot.fighter, stunSeconds, now) then
		LightCombo.interrupt(entry.slot.combo)
		interruptCast(entry)
		Elemental.cancelCast(entry.elemental)
		world.push(id, toVec(from), { knockbackStuds = studs } :: any)
	end
	settle()
end

-- Slow a fighter by `share` for `seconds`, wherever it goes. A weaker or shorter one never replaces what is running.
function Combat.slow(id: number, share: number, seconds: number)
	local entry = entryById(id)
	if not entry or not targetable(entry) then
		return
	end
	local untilTime = os.clock() + seconds
	local running = entry.chill
	if running and running.untilTime > os.clock() and running.share > share then
		return
	end
	local fresh = running == nil or running.untilTime <= os.clock()
	-- told again only when it has moved on enough to matter to whoever draws it
	local told = if running and not fresh then running.told else -math.huge
	if untilTime - told > 0.3 then
		told = untilTime
		write(entry, "ChilledUntil", Presentation.after(workspace:GetServerTimeNow(), seconds))
	end
	entry.chill = { share = share, untilTime = untilTime, told = told }
	if fresh then
		updateSlow()
		local function thaw()
			local chill = entry.chill
			if chill then
				local left = chill.untilTime - os.clock()
				if left > 0 then
					task.delay(left, thaw)
				else
					entry.chill = nil
					updateSlow()
				end
			end
		end
		task.delay(seconds, thaw)
	end
end

-- The pace of a fighter who has another way of moving for a while; nil gives the walk and the sprint back.
function Combat.setPace(player: Player, pace: number?)
	local entry = entries[player]
	if entry then
		entry.paceInstead = pace
		settle()
	end
end

-- Turn every wave and bolt of somebody else's that is within `radius` of `centre` back the way it came, as `owner`'s own.
-- Returns how many.
function Combat.deflect(owner: number, centre: Vector3, radius: number): number
	local mine = entryById(owner)
	if not mine or not isFiniteVector(centre) then
		return 0
	end
	local now = os.clock()
	sync(now)
	local turned = 0
	for _, entry in entries do
		if entry ~= mine then
			for _, effect in Elemental.turnBack(entry.elemental, toVec(centre), radius, owner, now) do
				table.insert(mine.elemental.effects, effect)
				turned += 1
				emit(
					Presentation.launch(
						owner,
						effect.def.id,
						effect.origin.x,
						effect.origin.y,
						effect.origin.z,
						effect.direction.x,
						effect.direction.z,
						effect.def.rangeStuds
					)
				)
			end
		end
	end
	if turned > 0 then
		settle()
	end
	return turned
end

-- What a dash request does instead for a fighter who is not on their feet: true or false when it was that one's to answer,
-- nil for an ordinary dash. One owner (Server/UltModes).
local dashInstead: ((player: Player) -> boolean?)? = nil
function Combat.setDashInstead(answer: (player: Player) -> boolean?)
	dashInstead = answer
end

-- End whatever a fighter is doing (a cast, a combo) without hurting it. The caller holds it still.
function Combat.breakOff(id: number)
	local entry = entryById(id)
	if entry then
		sync(os.clock())
		LightCombo.interrupt(entry.slot.combo)
		interruptCast(entry)
		Elemental.cancelCast(entry.elemental)
		settle()
	end
end

-- Tell every client and every observer of something that is not the fight core's own (Server/UltModes' specials).
function Combat.announce(event: Presentation.Event)
	emit(event)
end

-- Who is listening, for a test that wants to tell them something.
function Combat.observers(): { (Presentation.Event) -> () }
	return table.clone(observers)
end

-- The body of a fighter, player or dummy, by its id.
function Combat.modelOf(id: number): Model?
	local entry = entryById(id)
	return if entry then entry.character else nil
end

export type AreaTarget = { id: number, model: Model, root: BasePart }

-- Every living fighter (players and training dummies) except `except`, for an area effect such as the sky-drop
-- blast. It reads positions only; hurting someone goes through areaHit.
function Combat.fightersExcept(except: Player?): { AreaTarget }
	local list: { AreaTarget } = {}
	sync(os.clock())
	for _, entry in entries do
		local root = rootOf(entry)
		if
			root
			and entry.character ~= (if except then except.Character else nil)
			and targetable(entry)
		then
			table.insert(list, { id = entry.slot.id, model = entry.character, root = root })
		end
	end
	return list
end

-- One blow (past any guard, unless `blockable`) from `attacker` on the fighter `victimId` (see fightersExcept), through the same hit
-- path as every other hit: damage, stun, Awakening gain and the CombatHappened event. Returns the health
-- removed and whether the victim lives.
function Combat.areaHit(
	attacker: Player,
	victimId: number,
	from: Vector3,
	damage: number,
	stunSeconds: number,
	blockable: boolean?
): (number, boolean)
	local victim = entryById(victimId)
	if not victim or not isFiniteVector(from) then
		return 0, false
	end
	local now = os.clock()
	sync(now)
	local applied, survives =
		strike(victim, toVec(from), damage, stunSeconds, now, blockable == true, {
			by = attacker.UserId,
		})
	settle()
	return applied, survives
end

-- Start a timed action if the fighter may. Returns whether it started.
function Combat.startAction(player: Player, spec: Fighter.ActionSpec): boolean
	local entry = entries[player]
	if not entry then
		return false
	end
	local now = os.clock()
	sync(now)
	local began = Fighter.start(entry.slot.fighter, spec, now)
	if began then
		entry.dashDirection = nil -- a debug Dashing state has no direction of its own to show
	end
	settle()
	return began
end

-- An Ability request: the Fighter decides whether the cast may start (alive, Idle, the ability off cooldown; or,
-- for an ability that cancels, an open window after a light attack that connected); a
-- cast that started ends the combo, like a dash. The ability leaves when the cast ends, unless a stun or a
-- death came first. `payload.slot` names the ability in the player's own list and `dx`, `dz` are the aim hint,
-- normalized when it leaves. Returns whether the cast started.
function Combat.ability(player: Player, payload: Contract.ActionPayload): boolean
	local entry = entries[player]
	if not entry then
		return false
	end
	local slotDef = if payload.slot
		then Abilities.inSlot(payload.slot, styleOf(entry).loadout)
		else nil
	if not slotDef then
		return false
	end
	local now = os.clock()
	sync(now)
	-- A fighter who cannot be hurt does not act. Checked after sync, which may be what starts that protection.
	if Invulnerable.isOn(entry.character) then
		settle()
		return false
	end
	-- An Awakened fighter casts what the slot becomes (the same id, so the same cooldown).
	local awake = awakeningOf(player.UserId)
	local def = if awake and Awakening.isActive(awake, now)
		then AbilitiesConfig.awakened[slotDef.id] or slotDef
		else slotDef
	local fighter = entry.slot.fighter
	local spec = Abilities.spec(def)
	-- Energy first: a cast that cannot be paid for is refused with nothing spent and nothing prepared. The cost
	-- is the slot's base id, so an Awakened form costs the same.
	local cost = Energy.costOf(EnergyConfig, def.id)
	if not Energy.canSpend(entry.energy, EnergyConfig, cost, now) then
		settle()
		return false
	end
	-- A lunge is prepared before the Fighter commits, like a dash, so a failure leaves nothing behind. One that
	-- cannot be made (a wall right ahead, a character that cannot be driven) is skipped: the cast still goes.
	local run: Movement.Run? = nil
	local root = rootOf(entry)
	if def.lungeStuds ~= nil and root and Fighter.canStart(fighter, spec, now) then
		local look = root.CFrame.LookVector
		if isFiniteVector(root.Position) and isFiniteVector(look) then
			local x, z = DashRules.direction(payload.dx, payload.dz, toVec(look))
			if x ~= nil and z ~= nil then
				local lunge = Abilities.lunge(def, DashConfig)
				local clear = Movement.clearDistance(entry.character, root, x, z, lunge)
				local plan = if clear ~= nil then DashRules.plan(lunge, clear) else nil
				run = if plan then Movement.prepare(root, x, z, plan, lunge) else nil
			end
		end
	end
	leaveCharge(entry, now)
	-- Ignition Fist may also start out of the recovery of a light attack that connected (D-022); the rest need Idle.
	local began = if def.cancelsRecovery
			and LightCombo.cancelRecovery(fighter, entry.slot.combo, spec, now)
		then true
		else Fighter.start(fighter, spec, now)
	if run then
		if began then
			Movement.begin(entry.character, run, fighter.stateEndsAt :: number)
		else
			Movement.discard(run)
		end
	end
	if began then
		-- Paid only now that the cast started, at the same instant it was checked, so it cannot fail.
		Energy.spend(entry.energy, EnergyConfig, cost, now)
		if cost > 0 then
			entry.energyVersion += 1
		end
		LightCombo.interrupt(entry.slot.combo)
		entry.dashDirection = nil
		Elemental.beginCast(entry.elemental, def, fighter.at, payload.dx, payload.dz)
		-- Server time of the cooldown's end, written once now: the HUD animates it with no per-frame traffic.
		local readyIn = (fighter.cooldownEnds[def.id] or fighter.at) - now
		write(
			entry,
			Presentation.readyAttribute(payload.slot :: number),
			Presentation.after(workspace:GetServerTimeNow(), readyIn)
		)
		emit(Presentation.cast(entry.slot.id, def.id))
	end
	settle()
	return began
end

-- An Awaken request: spend a full meter on the activation cast, from Idle. The cast can be stunned; the meter
-- is spent, and the state starts, only when it ends (Elemental, World.awakened). Returns whether the cast started.
function Combat.awaken(player: Player): boolean
	local entry = entries[player]
	local state = awakeningOf(player.UserId)
	if not entry or not state or not canAwaken(entry) then
		return false
	end
	local now = os.clock()
	sync(now)
	-- A fighter who cannot be hurt does not act. Checked after sync, which may be what starts that protection.
	if Invulnerable.isOn(entry.character) then
		settle()
		return false
	end
	leaveCharge(entry, now) -- the meter it has given so far counts
	local fighter = entry.slot.fighter
	local def = AwakeningConfig.cast
	if not Awakening.canActivate(state, now, AwakeningConfig) then
		settle() -- sync may have moved something due (a full charge); publish it like every other refusal
		return false
	end
	local began = Fighter.start(fighter, Abilities.spec(def), now)
	if began then
		LightCombo.interrupt(entry.slot.combo)
		entry.dashDirection = nil
		Elemental.beginCast(entry.elemental, def, fighter.at, nil, nil)
		emit(Presentation.cast(entry.slot.id, def.id))
	end
	settle()
	return began
end

-- A fighter's style changes (Studio only): its combo ends, because a stage it held or buffered may not exist in
-- the new style's combo. An Awakening already running keeps running (shortcut: 20 s at most, Studio only).
local function setEntryStyle(entry: Entry, id: string)
	if entry.style ~= id then
		local before = styleOf(entry).loadout
		entry.style = id
		write(entry, Presentation.styleAttribute(), id) -- an idle fighter publishes nothing else, and clients draw from this
		LightCombo.interrupt(entry.slot.combo)
		-- Each slot now shows its new ability's own cooldown, or none: the old style's slot times do not carry over.
		local after = styleOf(entry).loadout
		local now, serverNow = os.clock(), workspace:GetServerTimeNow()
		for slot = 1, math.max(#before, #after) do
			local abilityId = after[slot]
			local endsAt = if abilityId then entry.slot.fighter.cooldownEnds[abilityId] else nil
			write(
				entry,
				Presentation.readyAttribute(slot),
				if endsAt and endsAt > now then Presentation.after(serverNow, endsAt - now) else nil
			)
		end
	end
end
-- Studio only: with a player, that player's style, now and in every later life; without one, the style every
-- fighter has now and every new one will have, and every player's own choice is dropped ("duo" is the Fire and Water
-- pair of the self-test). Switch at rest: a combo or a cast in progress was started under the old style (a hit whose
-- stage the new combo lacks is dropped by resolveHit). An unknown id is an error (the caller is the self-test or a
-- human at the Command Bar).
function Combat.useStyle(id: string, player: Player?)
	assert(StylesConfig.defs[id] ~= nil, "unknown style " .. tostring(id))
	sync(os.clock()) -- what is due under the old style lands first
	if player then
		chosen[player.UserId] = id
		local entry = entries[player]
		if entry then
			setEntryStyle(entry, id)
		end
		return
	end
	defaultStyle = id
	table.clear(chosen)
	for _, entry in entries do
		setEntryStyle(entry, id)
	end
end

-- A LightAttack request: start the next stage of the combo, or hold it for the end of the swing.
-- Returns whether the request was taken (started or held), not whether it will hit anyone.
function Combat.lightAttack(player: Player): boolean
	local entry = entries[player]
	if not entry then
		return false
	end
	local now = os.clock()
	sync(now)
	-- A fighter who cannot be hurt does not act. Checked after sync, which may be what starts that protection.
	if Invulnerable.isOn(entry.character) then
		settle()
		return false
	end
	local slot = entry.slot
	if entry.chargeRecoveryUntil and now < entry.chargeRecoveryUntil then
		settle()
		return false
	end
	leaveCharge(entry, now)
	local outcome = LightCombo.request(slot.fighter, slot.combo, styleOf(entry).combo, now)
	settle()
	return outcome ~= "refused"
end

-- Strike the ground at `at` with a hard landing. Server/LandingStrikeService has seen that landing; whether this fighter may
-- act, whom it reaches and what it does to them is decided here, the same for everybody. A guard stops it like any blow.
-- Returns whether it was struck; on false nothing has changed.
function Combat.landingStrike(player: Player, at: Vector3): boolean
	local entry = entries[player]
	if not entry or not isFiniteVector(at) then
		return false
	end
	local now = os.clock()
	sync(now)
	if
		Invulnerable.isOn(entry.character)
		or not Fighter.start(entry.slot.fighter, LandingRules.spec(LandingConfig), now)
	then
		settle()
		return false
	end
	LightCombo.interrupt(entry.slot.combo)
	write(
		entry,
		Presentation.landingReadyAttribute(),
		Presentation.after(workspace:GetServerTimeNow(), Ms.seconds(LandingConfig.cooldownMs))
	)
	emit(Presentation.shockwave(entry.slot.id, at.X, at.Y, at.Z))
	local from = toVec(at)
	local reached: { { victim: Entry, far: number } } = {}
	for _, victim in entries do
		local root = rootOf(victim)
		local far = if victim ~= entry
				and root
				and targetable(victim)
			then LandingRules.reach(LandingConfig, from, toVec(root.Position))
			else nil
		if far then
			table.insert(reached, { victim = victim, far = far })
		end
	end
	table.sort(reached, function(a, b)
		return if a.far == b.far then a.victim.slot.id < b.victim.slot.id else a.far < b.far
	end)
	for i = 1, math.min(#reached, LandingConfig.maxTargets) do
		local victim = reached[i].victim
		local applied, lives, blocked = strike(
			victim,
			from,
			LandingConfig.damage,
			Ms.seconds(LandingConfig.stunMs),
			now,
			true,
			{ by = entry.slot.id }
		)
		if applied > 0 and lives and not blocked then
			world.push(victim.slot.id, from, { knockbackStuds = LandingConfig.pushStuds } :: any)
		end
	end
	settle()
	return true
end

-- A BlockStart request: raise the block if the fighter may (alive, Idle, off cooldown). Raising it ends
-- the combo, like a dash. Returns whether it was raised.
function Combat.blockStart(player: Player): boolean
	local entry = entries[player]
	if not entry then
		return false
	end
	local now = os.clock()
	sync(now)
	-- A fighter who cannot be hurt does not act. Checked after sync, which may be what starts that protection.
	if Invulnerable.isOn(entry.character) then
		settle()
		return false
	end
	leaveCharge(entry, now)
	local raised = Stamina.canGuard(entry.stamina, StaminaConfig, now)
		and BlockRules.raise(entry.slot.fighter, entry.slot.combo, BlockConfig, now)
	if raised then
		entry.guardRaisedAt = entry.slot.fighter.at
		-- Written once, like an ability's: the cooldown runs from the raise, so it can be over before the release.
		write(
			entry,
			Presentation.blockReadyAttribute(),
			Presentation.after(workspace:GetServerTimeNow(), BlockConfig.cooldownSeconds)
		)
	end
	settle()
	return raised
end

-- A BlockEnd request: lower the block. Returns whether there was one to lower: a release that arrives
-- late, twice or after a stun is refused and changes nothing.
function Combat.blockEnd(player: Player): boolean
	local entry = entries[player]
	if not entry then
		return false
	end
	local now = os.clock()
	sync(now)
	local lowered = Fighter.release(entry.slot.fighter, now)
	settle()
	return lowered
end

-- The charge: an action like a block (held, from Idle, ended by letting go), with no cooldown. It gives energy and
-- Awakening meter, ends by itself when neither has room or after chargeMaxSeconds, and a damaging hit ends it. Refused
-- when there is nothing to fill.
local CHARGE_SPEC: Fighter.ActionSpec = {
	state = "Charging" :: Fighter.State,
	activeSeconds = EnergyConfig.chargeMaxSeconds,
	recoverySeconds = EnergyConfig.chargeRecoverySeconds,
}
table.freeze(CHARGE_SPEC)

-- A ChargeStart request (R pressed). Returns whether a charge began.
function Combat.chargeStart(player: Player): boolean
	local entry = entries[player]
	if not entry then
		return false
	end
	local now = os.clock()
	sync(now)
	-- A fighter who cannot be hurt does not act. Checked after sync, which may be what starts that protection.
	-- the hold has its own timer: a charge started while it still reads 0 would give 0 back
	if Invulnerable.isOn(entry.character) or Invulnerable.holding(entry.humanoid) ~= nil then
		settle()
		return false
	end
	local fighter = entry.slot.fighter
	local state = awakeningOf(player.UserId)
	local room = Energy.get(entry.energy, EnergyConfig, now) < EnergyConfig.max
		or (
			state ~= nil
			and canAwaken(entry)
			and not Awakening.isActive(state, now)
			and state.meter < AwakeningConfig.meterMax
		)
	local began = room and Fighter.start(fighter, CHARGE_SPEC, now)
	if began then
		Energy.startCharging(entry.energy, EnergyConfig, fighter.at, true)
		LightCombo.interrupt(entry.slot.combo)
		entry.dashDirection = nil
		entry.chargeWalk = entry.humanoid.WalkSpeed
		entry.humanoid.WalkSpeed = 0
		entry.chargeJump = { height = entry.humanoid.JumpHeight, power = entry.humanoid.JumpPower }
		entry.humanoid.JumpHeight = 0
		entry.humanoid.JumpPower = 0
		entry.energyVersion += 1
		emit(Presentation.chargeStart(entry.slot.id))
	end
	settle()
	return began
end

-- A ChargeEnd request (R let go). Returns whether there was a charge to end: a release that arrives late, twice
-- or after a hit is refused and changes nothing.
function Combat.chargeEnd(player: Player): boolean
	local entry = entries[player]
	if not entry then
		return false
	end
	local now = os.clock()
	sync(now)
	local released = entry.slot.fighter.state == "Charging"
	if released then
		entry.chargeEnd = "Released"
		Fighter.release(entry.slot.fighter, now, "Charging")
	end
	settle()
	return released
end

-- A Dash request: the Fighter decides whether it may start (alive, Idle, off cooldown), the sweep decides
-- how far it may go, and Movement drives it. `payload` carries the aim, a hint: it is normalized here and
-- nothing in it can lengthen the dash. A dash that a wall leaves too short, or that the character cannot be
-- driven for, is refused with nothing spent: the constraint is built before the Fighter commits, so a
-- failure in building it leaves no state, cooldown or combo changed. Returns whether the dash started.
function Combat.dash(player: Player, payload: Contract.ActionPayload): boolean
	local entry = entries[player]
	if not entry then
		return false
	end
	local answered = if dashInstead then dashInstead(player) else nil
	if answered ~= nil then
		return answered
	end
	local now = os.clock()
	sync(now)
	-- A fighter who cannot be hurt does not act. Checked after sync, which may be what starts that protection.
	if Invulnerable.isOn(entry.character) then
		settle()
		return false
	end
	local dashed = false
	leaveCharge(entry, now)
	local fighter = entry.slot.fighter
	local spec = DashRules.spec(DashConfig)
	local root = rootOf(entry)
	if
		root
		and Fighter.canStart(fighter, spec, now)
		and Stamina.canDash(entry.stamina, StaminaConfig, now)
	then
		local origin, look = root.Position, root.CFrame.LookVector
		local x, z = DashRules.direction(payload.dx, payload.dz, toVec(look))
		if x ~= nil and z ~= nil and isFiniteVector(origin) and isFiniteVector(look) then
			local clear = Movement.clearDistance(entry.character, root, x, z, DashConfig)
			local plan = if clear ~= nil then DashRules.plan(DashConfig, clear) else nil
			if plan then
				plan =
					Movement.footing(entry.character, entry.humanoid, root, x, z, plan, DashConfig)
			end
			local run = if plan then Movement.prepare(root, x, z, plan, DashConfig) else nil
			if run then
				if Fighter.start(fighter, spec, now) then
					dashed = true
					Stamina.dash(entry.stamina, StaminaConfig, now)
					-- A dash ends the combo: the next light attack is stage 1 again.
					LightCombo.interrupt(entry.slot.combo)
					entry.dashDirection = Vector3.new(x, 0, z)
					Movement.begin(entry.character, run, fighter.stateEndsAt :: number)
					write(
						entry,
						Presentation.dashReadyAttribute(),
						Presentation.after(workspace:GetServerTimeNow(), DashConfig.cooldownSeconds)
					)
					emit(Presentation.dash(entry.slot.id, x, z))
				else
					-- Cannot happen (canStart passed on this very reading), but a constraint must never be
					-- left behind by a future change that lets the two disagree.
					Movement.discard(run)
				end
			end
		end
	end
	settle()
	return dashed
end

-- A Slide request: from the ground only, on its own feet, for stamina and on its own cooldown. The aim is a hint, as for a
-- dash; how fast, how far and how sharply it bends is Shared/SlideRules'. Returns whether the slide started.
function Combat.slide(player: Player, payload: Contract.ActionPayload): boolean
	local entry = entries[player]
	if not entry then
		return false
	end
	local now = os.clock()
	sync(now)
	local root = rootOf(entry)
	local seen = if root then FighterSensor.sense(entry.character) else nil
	-- A fighter who cannot be hurt does not act; one who is held still, or rides an Awakening, has no feet to slide on.
	if
		not (root and seen and seen.grounded)
		or Invulnerable.isOn(entry.character)
		or Invulnerable.holding(entry.humanoid) ~= nil
		or entry.paceInstead ~= nil
		or not Stamina.canSlide(entry.stamina, StaminaConfig, now)
	then
		settle()
		return false
	end
	leaveCharge(entry, now)
	local fighter = entry.slot.fighter
	local spec = SlideRules.spec(SlideConfig)
	local slid = false
	if Fighter.canStart(fighter, spec, now) then
		local origin, look = root.Position, root.CFrame.LookVector
		local x, z = DashRules.direction(payload.dx, payload.dz, toVec(look))
		if x ~= nil and z ~= nil and isFiniteVector(origin) and isFiniteVector(look) then
			local clear = Movement.clearDistance(entry.character, root, x, z, DashConfig)
			slid = clear ~= nil
				and clear >= SlideConfig.minClearStuds
				and Movement.slide(
					entry.character,
					entry.humanoid,
					root,
					x,
					z,
					if entry.slowBase then 1 - entry.slowShare else 1,
					SlideConfig,
					function()
						-- jumped: the slide is over and the air keeps some of it
						local at = os.clock()
						sync(at)
						if Fighter.release(fighter, at, "Sliding") then
							Movement.carry(
								entry.character,
								SlideConfig.hopCarrySeconds,
								SlideConfig.hopSpeedMost
							)
						end
						settle()
					end
				)
			if slid then
				Fighter.start(fighter, spec, now)
				Stamina.slide(entry.stamina, StaminaConfig, now)
				LightCombo.interrupt(entry.slot.combo)
				write(
					entry,
					Presentation.slideReadyAttribute(),
					Presentation.after(workspace:GetServerTimeNow(), SlideConfig.cooldownSeconds)
				)
				emit(Presentation.slide(entry.slot.id, x, z))
			end
		end
	end
	settle()
	return slid
end

-- SprintStart and SprintEnd: the player holds or lets go of sprint. The fighter sprints whenever it is held, the fighter
-- is doing nothing else and there is stamina. Returns whether it is sprinting afterwards.
local function sprint(player: Player, on: boolean): boolean
	local entry = entries[player]
	if not entry then
		return false
	end
	sync(os.clock())
	entry.wantsSprint = on
	settle()
	return entry.stamina.sprinting
end

function Combat.sprintStart(player: Player): boolean
	return sprint(player, true)
end

function Combat.sprintEnd(player: Player): boolean
	sprint(player, false)
	return true
end

-- Studio only (/cd): every cooldown over, energy, stamina and the Awakening meter full.
function Combat.debugRefill(player: Player)
	local entry = entries[player]
	if not RunService:IsStudio() or not entry then
		return
	end
	local now = os.clock()
	sync(now)
	table.clear(entry.slot.fighter.cooldownEnds)
	for slot = 1, Contract.MAX_SLOT do
		write(entry, Presentation.readyAttribute(slot), nil)
	end
	write(entry, Presentation.dashReadyAttribute(), nil)
	write(entry, Presentation.slideReadyAttribute(), nil)
	write(entry, Presentation.landingReadyAttribute(), nil)
	write(entry, Presentation.blockReadyAttribute(), nil)
	Energy.update(entry.energy, EnergyConfig, now)
	entry.energy.value = EnergyConfig.max
	entry.energyVersion += 1
	local fresh = Stamina.new(StaminaConfig, now)
	fresh.version = entry.stamina.version + 1
	entry.stamina = fresh
	local meter = awakeningOf(player.UserId)
	if meter and not Awakening.isActive(meter, now) then
		meter.meter = AwakeningConfig.meterMax
	end
	settle()
end

function Combat.start()
	assert(not started, "Combat.start was already called")
	started = true
	DashRules.check(DashConfig)
	LandingRules.check(LandingConfig, 196.2, 7.2) -- Roblox's own gravity and jump
	SlideRules.check(
		SlideConfig,
		MovementConfig.walk,
		MovementConfig.sprint,
		DashRules.maxSpeed(DashConfig)
	)
	BlockRules.check(BlockConfig)
	Stamina.check(StaminaConfig)
	Stride.check(MovementConfig)
	Awakening.check(AwakeningConfig)
	local abilities: Abilities.Config = {
		defs = AbilitiesConfig.defs,
		awakened = AbilitiesConfig.awakened,
		knockbackSeconds = AbilitiesConfig.knockbackSeconds,
		statuses = Statuses,
		maxSlot = Contract.MAX_SLOT,
		bodyRadiusStuds = AbilitiesConfig.bodyRadiusStuds,
		heightStuds = AbilitiesConfig.heightStuds,
	}
	Abilities.check(abilities)
	StyleRules.check(StylesConfig, abilities)
	Energy.check(EnergyConfig)
	for id in EnergyConfig.costs do
		assert(AbilitiesConfig.defs[id] ~= nil, "Config/Energy costs: no ability " .. id) -- a typo would be free
	end
	Players.PlayerAdded:Connect(onPlayer)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end

	-- Studio only: lets a human drive the server from the Command Bar (docs/STUDIO_TEST_PLAN.md S7, S9).
	-- Not created on live servers.
	if RunService:IsStudio() then
		local hook = Instance.new("BindableFunction")
		hook.Name = "CombatDebug"
		local function command(name: string, playerName: string, argument: any): any
			if name == "selftest" then
				-- The self-test needs no target player and is loaded only here, on a human's explicit call
				-- (docs/STUDIO_TEST_PLAN.md SA). `playerName` is ignored; `argument` holds its options.
				return require(script.Parent.SelfTest).run(argument, command)
			end
			if name == "zones" then
				return Combat.steamZones()
			end
			if name == "style" then
				-- argument: a key of Config/Styles. With a `playerName`, only that player's (their later lives
				-- too); with "", everyone's, and the default for new fighters.
				if playerName == "" then
					Combat.useStyle(argument)
					return true
				end
				local chooser = Players:FindFirstChild(playerName)
				if not chooser or not chooser:IsA("Player") then
					return "no such player"
				end
				Combat.useStyle(argument, chooser)
				return true
			end
			-- Training dummies (docs/STUDIO_TEST_PLAN.md S18). `playerName` is ignored by these three.
			if name == "dummyreset" then
				-- every dummy back home at full health, now: a new life, as after a defeat
				local ids: { number } = {}
				for id in dummies do
					table.insert(ids, id)
				end
				for _, id in ids do
					local dummy = dummies[id] -- a clear can land while an earlier body is being built
					if dummy then
						endDummyLife(dummy)
						liveDummy(id)
					end
				end
				return #ids
			elseif name == "dummyblock" then
				-- argument: true holds every dummy's block up (raised again whenever it can be), false lowers it
				if type(argument) ~= "boolean" then
					return "the argument must be true or false"
				end
				local now = os.clock()
				sync(now)
				for _, dummy in dummies do
					dummy.guard = argument
					local entry = if dummy.model then entries[dummy.model] else nil
					if entry and not argument then
						Fighter.release(entry.slot.fighter, now)
					end
				end
				settle()
				return true
			elseif name == "dummyclear" then
				return clearDummies()
			end
			local player = Players:FindFirstChild(playerName)
			if not player or not player:IsA("Player") then
				return "no such player"
			elseif name == "dummy" then
				-- argument: nil or { distance = number }: a new dummy that many studs (default 6) in front of the
				-- player, facing them. Returns its fighter id.
				local distance = if type(argument) == "table" and argument.distance ~= nil
					then argument.distance
					else 6
				if type(distance) ~= "number" or not (distance >= 2 and distance <= 50) then
					return "distance must be 2 to 50 studs"
				end
				local entry = entries[player]
				local root = if entry then rootOf(entry) else nil
				if not root or not isFiniteVector(root.Position) then
					return "the player has no character"
				end
				local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
				if look.Magnitude < 0.1 or not isFiniteVector(look) then
					return "the player is not facing along the ground"
				end
				local at = root.Position + look.Unit * distance
				local id = nextDummyId
				nextDummyId -= 1
				dummies[id] = {
					home = CFrame.lookAt(at, Vector3.new(root.Position.X, at.Y, root.Position.Z)),
					guard = false,
					model = nil,
					respawn = nil,
				}
				liveDummy(id)
				return id
			elseif name == "damage" then
				return Combat.damage(player, argument)
			elseif name == "act" then
				return Combat.startAction(player, argument)
			elseif name == "awakening" then
				-- argument: nil reads { meter, active }; a number starts the player's state afresh with that
				-- meter (not Awakened, no recent gains), which is how the self-test fills or empties it
				local state = awakeningOf(player.UserId)
				if not state then
					return "no state"
				end
				if type(argument) == "number" then
					state = Awakening.new()
					state.meter = argument
					awakening[player.UserId] = state
				end
				return { meter = state.meter, active = Awakening.isActive(state, os.clock()) }
			elseif name == "awaken" then
				return Combat.awaken(player)
			elseif name == "energy" then
				-- argument: nil reads { value, charging }; a number sets the value (clamped), for the self-test
				local entry = entries[player]
				if not entry then
					return "no fighter"
				end
				local now = os.clock()
				if type(argument) == "number" and argument == argument then
					Energy.update(entry.energy, EnergyConfig, now)
					entry.energy.value = math.clamp(argument, 0, EnergyConfig.max)
					entry.energyVersion += 1
					settle()
				end
				return {
					value = Energy.get(entry.energy, EnergyConfig, now),
					charging = Energy.isCharging(entry.energy),
				}
			elseif name == "stamina" then
				-- argument: nil reads { value, sprinting }; a number sets the value and forgets the dash burst, so a
				-- check can dash again at the plain price
				local entry = entries[player]
				if not entry then
					return "no fighter"
				end
				local now = os.clock()
				if type(argument) == "number" and argument == argument then
					local fresh = Stamina.new(StaminaConfig, now)
					fresh.value = math.clamp(argument, 0, StaminaConfig.max)
					fresh.version = entry.stamina.version + 1
					entry.stamina = fresh
					settle()
				end
				return {
					value = Stamina.get(entry.stamina, StaminaConfig, now),
					sprinting = entry.stamina.sprinting,
				}
			elseif name == "sprint" then
				return sprint(player, argument == true)
			elseif name == "charge" then
				return Combat.chargeStart(player)
			elseif name == "uncharge" then
				return Combat.chargeEnd(player)
			elseif name == "light" then
				return Combat.lightAttack(player)
			elseif name == "stun" then
				return Combat.stun(player, argument)
			elseif name == "block" then
				-- argument: nil raises a guard that has stood a while, so a check of plain blocking is never a parry;
				-- "timed" raises one like a key press
				local raised = Combat.blockStart(player)
				local entry = entries[player]
				if raised and entry and entry.guardRaisedAt and argument ~= "timed" then
					entry.guardRaisedAt -= Ms.seconds(BlockConfig.parryWindowMs) * 2
				end
				return raised
			elseif name == "unblock" then
				return Combat.blockEnd(player)
			elseif name == "ability" then
				-- argument: { slot = number, dx = number?, dz = number? }
				local aim = if type(argument) == "table" then argument else {}
				return Combat.ability(
					player,
					{ action = "Ability", seq = 0, slot = aim.slot, dx = aim.dx, dz = aim.dz }
				)
			elseif name == "dash" then
				-- argument: nil (dash the way the character faces) or { dx = number, dz = number }
				local aim = if type(argument) == "table" then argument else {}
				return Combat.dash(player, { action = "Dash", seq = 0, dx = aim.dx, dz = aim.dz })
			end
			return "unknown command"
		end
		hook.OnInvoke = command
		hook.Parent = ServerStorage
	end
end

return Combat
