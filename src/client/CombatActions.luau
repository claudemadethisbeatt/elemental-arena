--!strict
--[[
	Everything the player's fighter is told to do goes through here, whatever pressed it: a key, a mouse button, a touch
	button or the settings' rebinding. One press becomes at most one request (Requests) and, at once, its own animation,
	effect and sound; the server decides what happens and everybody sees that.

	A press is judged first by what the server published (ready times, stamina, energy, combat state), so nothing plays for
	a move that would be refused, and nothing waits for a cooldown the server does not have. A press a moment too early, or
	in the last moment of a stun, is kept for BUFFER_MS and goes out in the frame the fighter is free; `onQueued` says so.

	A slide is left by whatever is pressed next: a strike, a guard, a dash, an ability or a jump. Its pose is up before the
	server's word and comes down with it (SLIDE_SHOWN_MS), whichever way it ended.

	Held actions. A guard whose raise was refused (mid-swing, stunned) goes up by itself as soon as it may while the key
	is still down, and so does a charge; dashing, striking, casting or guarding ends one at once, on the server and here.
	Sprint is asked for only while the fighter is moving. A release the server never got is sent again.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ActionAnimator = require("./Animation/ActionAnimator")
local Afterimage = require("./Vfx/Afterimage")
local AwakeningConfig = require(ReplicatedStorage.Shared.Config.Awakening)
local AwakeningVoice = require("./Audio/AwakeningVoice")
local CameraFx = require("./Vfx/CameraFx")
local ChargeFx = require("./Vfx/ChargeFx")
local ClashFx = require("./Feedback/ClashFx")
local ClassFx = require("./Vfx/ClassFx")
local DashConfig = require(ReplicatedStorage.Shared.Config.Dash)
local DropBlastRules = require(ReplicatedStorage.Shared.DropBlastRules)
local DropCamera = require("./Vfx/DropCamera")
local DuelShots = require("./Duel/DuelShots")
local Energy = require(ReplicatedStorage.Shared.Energy)
local EnergyConfig = require(ReplicatedStorage.Shared.Config.Energy)
local FighterSensor = require(ReplicatedStorage.Shared.World.FighterSensor)
local FxTint = require("./Vfx/FxTint")
local GuardFx = require("./Feedback/GuardFx")
local Hit = require(ReplicatedStorage.Shared.Hit)
local InfernoMoves = require("./Vfx/InfernoMoves")
local InfernoVfx = require("./Vfx/InfernoVfx")
local LandingWatch = require("./LandingWatch")
local Layers = require("./Vfx/Layers")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local ProceduralAnimator = require("./Animation/ProceduralAnimator")
local Requests = require("./Requests")
local SfxController = require("./Audio/SfxController")
local ShockwaveFx = require("./Vfx/ShockwaveFx")
local SlideFx = require("./Vfx/SlideFx")
local SlotModel = require("./Hud/SlotModel")
local SoftTarget = require("./Feedback/SoftTarget")
local Stamina = require(ReplicatedStorage.Shared.Stamina)
local StaminaConfig = require(ReplicatedStorage.Shared.Config.Stamina)
local StyleRules = require(ReplicatedStorage.Shared.Styles)
local StylesConfig = require(ReplicatedStorage.Shared.Config.Styles)
local TrailFx = require("./Vfx/TrailFx")
local UltModeRules = require(ReplicatedStorage.Shared.UltModeRules)

local BUFFER_MS = 140
local LIGHT_LEAST_MS = 170 -- between two swings drawn ahead of the server's word, whatever the class
local COMBO_RESET_MS = 950
local GUARD_RETRY_MS = 160
local CHARGE_RETRY_MS = 200
local CHARGE_SHOWN_MS = 450 -- shown ahead of the server's word for this long at most
local SLIDE_SHOWN_MS = 400 -- the same
local RELEASE_RETRY_MS = 400
local RELEASE_RETRIES = 3
local AWAKEN_EVERY_MS = 1000
local MELEE_ARMS = table.freeze({ "R", "L", "R", "R" })
local STAGE_WEIGHT = table.freeze({ 0.55, 0.7, 0.9, 1.4 })
-- heavier swings when hurt: the camera and the impact scale with the animator's health tier
local TIER_WEIGHT: { [string]: number } = table.freeze({ High = 1, Mid = 1.15, Low = 1.3 })
local ABILITY_CLIPS = table.freeze({ "Fire1EmberBurst", "Fire2BrawlerRush", "Fire3FlameUpper" })
local SLOTS: { [string]: number } = table.freeze({ Ability1 = 1, Ability2 = 2, Ability3 = 3 })

export type Facts = {
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	state: string?,
	serverNow: number,
}

local CombatActions = {}

local started = false
local connections: { RBXScriptConnection } = {}
local used: { (action: string) -> () } = {}
local denied: { (action: string) -> () } = {}
export type Queued = "held" | "fired" | "dropped"
local queued: { (action: string, what: Queued) -> () } = {}
local swings: { (volume: Hit.Volume, after: number) -> () } = {}
local actedAt = -math.huge

local comboStage, swungAt = 1, -math.huge
local dashedAt, dashBurst = -math.huge, 0
local awakenAt = -math.huge
local slideAt, slideShown, slideSeen = -math.huge, false, false
local buffered: { action: string, untilTime: number }? = nil
local guardHeld, guardShown = false, false
local guardAskedAt = -math.huge
local chargeHeld, chargeShown = false, false
local chargeAskedAt = -math.huge
local sprintHeld, sprintSent = false, false
local releases: { [string]: number } = { ChargeEnd = 0, BlockEnd = 0 }
local steering: { [string]: boolean } = {} -- "Rise", "Sink": held, and told to the server

-- The local fighter if it can act at all, else nil.
local function facts(): Facts?
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (character and humanoid and root and root:IsA("BasePart")) or humanoid.Health <= 0 then
		return nil
	end
	local state = character:GetAttribute("CombatState")
	return {
		character = character,
		humanoid = humanoid,
		root = root,
		state = if type(state) == "string" then state else nil,
		serverNow = workspace:GetServerTimeNow(),
	}
end

local function isBlockedState(me: Facts): boolean
	-- a protected fighter is refused by the server, so nothing local plays for one either
	return me.state == "Stunned"
		or me.state == "Dead"
		or me.character:GetAttribute("Invulnerable") == true
end

local function number(character: Model, name: string, fallback: number): number
	local value = character:GetAttribute(name)
	return if type(value) == "number" and value == value then value else fallback
end

-- Stamina now, as the server would say.
function CombatActions.stamina(character: Model?): number
	if character == nil or character:GetAttribute(Presentation.staminaAttribute()) == nil then
		return StaminaConfig.max
	end
	local now = workspace:GetServerTimeNow()
	return Stamina.predict(
		StaminaConfig,
		number(character, Presentation.staminaAttribute(), StaminaConfig.max),
		number(character, Presentation.staminaAtAttribute(), now),
		number(character, Presentation.staminaRateAttribute(), 0),
		number(character, Presentation.staminaRegenAtAttribute(), now),
		now
	)
end

-- What the next dash will cost, counting the burst this client has dashed.
function CombatActions.dashCost(): number
	local tired = if os.clock() - dashedAt <= Ms.seconds(StaminaConfig.fatigueMs)
		then dashBurst
		else 0
	return StaminaConfig.dashCost + StaminaConfig.dashFatigue * tired
end

-- The ability in a slot of the local fighter's style, and its energy cost.
function CombatActions.ability(slot: number): (string?, number)
	local character = Players.LocalPlayer.Character
	local style = character and character:GetAttribute(Presentation.styleAttribute())
	local def = (if type(style) == "string" then StylesConfig.defs[style] else nil)
		or StylesConfig.defs[StylesConfig.default]
	local id = def.loadout[slot]
	return id, if id then EnergyConfig.costs[id] or 0 else 0
end

local function energy(character: Model): number
	local value = character:GetAttribute(Presentation.energyAttribute())
	if type(value) ~= "number" then
		return EnergyConfig.max
	end
	return Energy.predict(
		EnergyConfig,
		value,
		character:GetAttribute(Presentation.energyAtAttribute()),
		character:GetAttribute(Presentation.chargeGainAtAttribute()),
		workspace:GetServerTimeNow()
	)
end

-- The Awakening meter now, with what a charge has added since the server last said (0 to AwakeningConfig.meterMax).
function CombatActions.meter(character: Model?): number
	return if character
		then Energy.predictMeter(
			EnergyConfig,
			character:GetAttribute(Presentation.awakeningMeterAttribute()),
			AwakeningConfig.meterMax,
			character:GetAttribute(Presentation.chargeGainAtAttribute()),
			workspace:GetServerTimeNow()
		)
		else 0
end

local function tell(list: { (string) -> () }, action: string)
	for _, listener in list do
		listener(action)
	end
end

local function tellQueued(action: string, what: Queued)
	for _, listener in queued do
		listener(action, what)
	end
end

local function moveAim(humanoid: Humanoid): Vector3?
	local move = humanoid.MoveDirection
	return if move.Magnitude > 0.1 then move.Unit else nil
end

-- Where the camera looks, level with the ground.
-- Toward the fighter held on to, if there is one (Feedback/SoftTarget).
local function lookAim(): Vector3?
	local held = SoftTarget.aim()
	if held then
		return held
	end
	local camera = workspace.CurrentCamera
	if camera then
		local flat = camera.CFrame.LookVector * Vector3.new(1, 0, 1)
		if flat.Magnitude > 0.1 then
			return flat.Unit
		end
	end
	return nil
end

--------------------------------------------------------------------------------
-- One function per action. Each returns true when it was sent, false when it should be tried again in a moment, and nil
-- when it is refused for good.
--------------------------------------------------------------------------------

-- How long the swing of `stage` keeps the arm busy, by the class's own combo (Config/Styles), in seconds.
local function swingSeconds(character: Model, stage: number): number
	local stages = StyleRules.comboOf(character:GetAttribute(Presentation.styleAttribute())).stages
	local def = stages[math.clamp(stage, 1, #stages)]
	return math.max(Ms.seconds(LIGHT_LEAST_MS), def.startupSeconds + def.activeSeconds)
end

-- The press right after a hard landing: the ground is what it strikes (LandingWatch, Shared/LandingRules).
local function landingStrike(me: Facts): boolean
	if not LandingWatch.isOpen() or not ActionAnimator.play("LandingStrike") then
		return false
	end
	LandingWatch.use()
	Requests.send("LandingStrike")
	comboStage = 1
	ProceduralAnimator.play("LandingStrike")
	ShockwaveFx.predict(me.character, me.root.Position)
	return true
end

local function light(me: Facts): boolean?
	-- the click in the drop window is the drop-in blast (Hud/DropBlastController), not a punch
	if
		DropBlastRules.inWindow(
			me.character:GetAttribute("SpawnDropState"),
			me.character:GetAttribute("SpawnDropLandedAt"),
			me.serverNow
		)
	then
		return nil
	end
	if landingStrike(me) then
		return true
	end
	-- every press goes out: the server holds one pressed early for the end of the swing
	Requests.send("LightAttack")
	local now = os.clock()
	if now - swungAt < swingSeconds(me.character, (comboStage - 2) % 4 + 1) then
		tellQueued("LightAttack", "held")
		return true
	end
	if now - swungAt > Ms.seconds(COMBO_RESET_MS) then
		comboStage = 1
	end
	local stage = comboStage
	local clip = "MeleeHit" .. stage
	-- a swing may always follow a swing once its own time is up: the library's windows are the Brawler's
	local running = ActionAnimator.getActiveAction()
	if
		not ActionAnimator.play(clip, running ~= nil and string.sub(running, 1, 8) == "MeleeHit")
	then
		return true
	end
	swungAt = now
	comboStage = stage % 4 + 1
	local def =
		StyleRules.comboOf(me.character:GetAttribute(Presentation.styleAttribute())).stages[stage]
	for _, listener in swings do
		listener(def, def.startupSeconds)
	end
	ProceduralAnimator.play(clip)
	local weight = TIER_WEIGHT[ProceduralAnimator.getTier()] or 1
	CameraFx.strikePunch(stage, MELEE_ARMS[stage], weight)
	-- a class with shapes of its own draws those and nothing of the Brawler's
	if not ClassFx.swing(me.character, stage) then
		local front = me.root.CFrame * CFrame.new(0, 0, -3.5)
		InfernoVfx.playMeleeHit(front, stage, me.character)
		InfernoVfx.playImpactKick(front, STAGE_WEIGHT[stage] * weight, me.character)
		InfernoMoves.swing(me.character, stage)
	end
	if stage == 4 then
		Afterimage.snap(me.character, FxTint.forPlayer(Players.LocalPlayer).glow, 0.3)
	end
	return true
end

local function dash(me: Facts): boolean?
	if me.character:GetAttribute(UltModeRules.ALOFT) == true then
		-- in the air it is a boost: no stamina, and the server says when it may be had again
		Requests.send("Dash", moveAim(me.humanoid))
		ProceduralAnimator.play("UltBoost")
		return true
	end
	local affordable = CombatActions.stamina(me.character) >= CombatActions.dashCost()
	if not affordable then
		return nil
	end
	if
		not SlotModel.canAsk(
			me.character:GetAttribute(Presentation.dashReadyAttribute()),
			me.serverNow,
			true
		) or not ActionAnimator.play("DirectionalDash")
	then
		return false
	end
	local now = os.clock()
	dashBurst = if now - dashedAt <= Ms.seconds(StaminaConfig.fatigueMs) then dashBurst + 1 else 1
	dashedAt = now
	Requests.send("Dash", moveAim(me.humanoid))
	-- the clip leans the way the body goes
	local along = me.root.CFrame:VectorToObjectSpace(me.humanoid.MoveDirection)
	ProceduralAnimator.play(ProceduralAnimator.dashClipFor(along.X, along.Z))
	local direction = moveAim(me.humanoid) or me.root.CFrame.LookVector
	Afterimage.trail(me.character, FxTint.forPlayer(Players.LocalPlayer).glow, 0.35, 0.06)
	TrailFx.run(me.character, DashConfig.durationSeconds)
	if not ClassFx.dash(me.character, direction) then
		InfernoVfx.playDashBurst(me.root.CFrame, direction, me.character)
		InfernoMoves.dash(me.character, direction)
	end
	return true
end

-- Takes the slide's pose down; what replaced it, if anything did, is left alone.
local function hideSlide()
	if slideShown then
		slideShown = false
		ProceduralAnimator.stopClip("Slide")
		if ActionAnimator.getActiveAction() == "Slide" then
			ActionAnimator.stopAction()
		end
	end
end

local function slide(me: Facts): boolean?
	if
		me.character:GetAttribute(UltModeRules.MODE) ~= nil
		or CombatActions.stamina(me.character) < StaminaConfig.slideCost
	then
		return nil -- an Awakened ride has no feet on the ground
	end
	local seen = FighterSensor.sense(me.character) -- the ground, as the server will look for it
	if
		me.state == "Sliding"
		or not (seen and seen.grounded)
		or not SlotModel.canAsk(
			me.character:GetAttribute(Presentation.slideReadyAttribute()),
			me.serverNow,
			true
		)
		or not ActionAnimator.play("Slide", me.state == "Dashing") -- the one thing that may cut a dash short
	then
		return false -- pressed just before landing, it goes out on the ground
	end
	local way = moveAim(me.humanoid)
	Requests.send("Slide", way)
	slideAt, slideShown, slideSeen = os.clock(), true, false
	comboStage = 1 -- as on the server: a slide ends the combo
	ProceduralAnimator.play("Slide")
	SlideFx.begin(me.character, way or me.root.CFrame.LookVector)
	return true
end

local function ability(me: Facts, slot: number): boolean?
	local id, cost = CombatActions.ability(slot)
	if id == nil or energy(me.character) < cost then
		return nil
	end
	local ready = me.character:GetAttribute(Presentation.readyAttribute(slot))
	if not SlotModel.canAsk(ready, me.serverNow, true) then
		return if SlotModel.remaining(ready, me.serverNow) < Ms.seconds(BUFFER_MS)
			then false
			else nil
	end
	if not ActionAnimator.play(ABILITY_CLIPS[slot]) then
		return false
	end
	Requests.send("Ability", lookAim(), slot)
	ProceduralAnimator.play(ABILITY_CLIPS[slot])
	local awakenedUntil = number(me.character, Presentation.awakeningUntilAttribute(), 0)
	local awake = awakenedUntil > me.serverNow
	if not ClassFx.ability(me.character, slot, awake) then
		InfernoMoves.play(me.character, slot)
	end
	Layers.cast(me.character, slot, awake)
	return true
end

-- The class's special, on the key that lit the Awakening.
local function special(me: Facts): boolean?
	if not SlotModel.canAsk(me.character:GetAttribute(UltModeRules.READY), me.serverNow, true) then
		return nil
	end
	Requests.send("Special", lookAim())
	local mode = UltModeRules.modeOf(Players.LocalPlayer:GetAttribute("ClassId"))
	if mode.id ~= "Skate" or ActionAnimator.getActiveAction() == nil then
		ProceduralAnimator.play("UltSpecial")
	end
	return true
end

-- Up and down in flight: held, like a guard. Everything held is let go when the flight is over.
local function steer(action: "Rise" | "Sink", on: boolean)
	local character = Players.LocalPlayer.Character
	local flying = character ~= nil and character:GetAttribute(UltModeRules.MODE) == "Flight"
	if on and not flying or (steering[action] == true) == on then
		return
	end
	steering[action] = on
	Requests.send(action .. (if on then "Start" else "End"))
end

local function awaken(me: Facts): boolean?
	if me.character:GetAttribute(UltModeRules.MODE) ~= nil then
		return special(me)
	end
	local meter = CombatActions.meter(me.character)
	local now = os.clock()
	if meter < AwakeningConfig.meterMax or now - awakenAt < Ms.seconds(AWAKEN_EVERY_MS) then
		return nil
	end
	awakenAt = now
	Requests.send("Awaken") -- the cutscene starts when the server publishes the Awakening (LocalFighter)
	AwakeningVoice.press(me.character) -- but it is heard now
	return true
end

local function hideGuard()
	if guardShown then
		guardShown = false
		ProceduralAnimator.stopClip("Block")
		if ActionAnimator.getActiveAction() == "Block" then
			ActionAnimator.stopAction()
		end
	end
end

local function guard(me: Facts): boolean?
	local now = os.clock()
	if now - guardAskedAt < Ms.seconds(GUARD_RETRY_MS) then
		return false
	end
	if
		not SlotModel.canAsk(
			me.character:GetAttribute(Presentation.blockReadyAttribute()),
			me.serverNow,
			CombatActions.stamina(me.character) >= StaminaConfig.guardLeast
		)
	then
		return false
	end
	guardAskedAt = now
	if ActionAnimator.getActiveAction() == "Slide" then
		ActionAnimator.stopAction() -- a guard goes up straight out of a slide
	end
	releases.BlockEnd += 1 -- a retry of an older release must not lower this guard
	Requests.send("BlockStart")
	if not guardShown and ActionAnimator.play("Block") then
		guardShown = true
		ProceduralAnimator.play("Block")
		GuardFx.raise(me.character)
	end
	return true
end

local function hideCharge()
	if chargeShown then
		chargeShown = false
		ProceduralAnimator.stopClip("EnergyCharge")
		local character = Players.LocalPlayer.Character
		if character then
			ChargeFx.finish(character, false)
		end
	end
end

-- Is there anything for a charge to fill?
local function chargeRoom(me: Facts): boolean
	return energy(me.character) < EnergyConfig.max
		or (
			number(me.character, Presentation.awakeningUntilAttribute(), 0) <= me.serverNow
			and CombatActions.meter(me.character) < AwakeningConfig.meterMax
		)
end

local function charge(me: Facts)
	chargeAskedAt = os.clock()
	releases.ChargeEnd += 1 -- a retry of an older release must not end this charge
	Requests.send("ChargeStart")
	if not chargeShown and me.state == "Idle" then
		chargeShown = true
		ProceduralAnimator.play("EnergyCharge")
		ChargeFx.begin(me.character)
	end
end

-- Send a release, and again while the server still shows the held state: a lost one would leave a guard up.
local function release(request: string, state: string)
	Requests.send(request)
	releases[request] += 1
	local mine = releases[request]
	task.spawn(function()
		for _ = 1, RELEASE_RETRIES do
			task.wait(Ms.seconds(RELEASE_RETRY_MS))
			local character = Players.LocalPlayer.Character
			if releases[request] ~= mine then
				return
			end
			if character and character:GetAttribute("CombatState") == state then
				Requests.send(request)
			end
		end
	end)
end

local function endSprint()
	if sprintSent then
		sprintSent = false
		Requests.send("SprintEnd")
	end
end

local function perform(action: string): boolean?
	local me = facts()
	if me and me.state == "Stunned" and me.character:GetAttribute("Invulnerable") ~= true then
		return false -- it may be over within the buffer
	end
	if not me or isBlockedState(me) then
		return nil
	end
	if action == "Slide" then
		return slide(me)
	end
	if ActionAnimator.getActiveAction() == "Slide" then
		ActionAnimator.stopAction() -- anything may follow a slide; its pose stays until that brings its own
	end
	if action == "LightAttack" then
		return light(me)
	elseif action == "Dash" then
		return dash(me)
	elseif action == "Awaken" then
		return awaken(me)
	elseif action == "Jump" then
		me.humanoid.Jump = true -- the touch button for Roblox's own jump
		return true
	elseif SLOTS[action] then
		return ability(me, SLOTS[action])
	end
	return nil
end

--------------------------------------------------------------------------------

function CombatActions.press(action: string)
	local striking: boolean = action == "LightAttack"
	if striking and ClashFx.tap() then
		return -- locked in a clash: every strike is an answer to it
	end
	if action ~= "Jump" then
		actedAt = os.clock()
	end
	-- a fighter who wants to act has seen enough of the arrival: the shot gives way to the ordinary camera
	if not striking then
		DropCamera.release()
	end
	DuelShots.skip()
	if action == "Block" then
		guardHeld = true
		local charging = chargeHeld
		chargeHeld = false
		hideCharge()
		local me = facts()
		if me and not isBlockedState(me) then
			guard(me)
		end
		if charging then
			-- after the guard, which goes straight up out of a charge: but it may be on its cooldown and have asked for
			-- nothing, and the charge ends all the same
			release("ChargeEnd", "Charging")
		end
		return
	elseif action == "Sprint" then
		sprintHeld = true
		return
	elseif action == "Rise" or action == "Sink" then
		steer(action :: any, true)
		return
	elseif action == "Jump" or action == "Charge" then
		-- on a screen without those keys the jump button rises and the charge button sinks
		local character = Players.LocalPlayer.Character
		if character and character:GetAttribute(UltModeRules.MODE) == "Flight" then
			steer(if action == "Jump" then "Rise" else "Sink", true)
			return
		end
	end
	if action == "Charge" then
		local me = facts()
		if me and not isBlockedState(me) then
			if chargeRoom(me) then
				chargeHeld = true
				charge(me)
			else
				SfxController.play("UiDenied")
				tell(denied, action)
			end
		end
		return
	end
	local done = perform(action)
	if done == true and chargeHeld then
		-- out of the charge and into this: the key has to come up and go down again
		chargeHeld = false
		hideCharge() -- its pose as well: not everything that ends a charge brings a pose of its own
		release("ChargeEnd", "Charging") -- should the server refuse the move, the charge still ends
	end
	if done == true then
		buffered = nil
		tell(used, action)
	elseif done == false then
		buffered = { action = action, untilTime = os.clock() + Ms.seconds(BUFFER_MS) }
		tellQueued(action, "held")
	elseif action ~= "LightAttack" then
		SfxController.play("UiDenied")
		tell(denied, action)
	end
end

function CombatActions.release(action: string)
	if action == "LightAttack" then
		ClashFx.letGo()
	end
	if action == "Block" then
		if guardHeld then
			guardHeld = false
			hideGuard()
			release("BlockEnd", "Blocking")
		end
	elseif action == "Sprint" then
		sprintHeld = false
		endSprint()
	elseif action == "Rise" or action == "Sink" then
		steer(action :: any, false)
	elseif action == "Jump" then
		steer("Rise", false)
	elseif action == "Charge" then
		steer("Sink", false)
		if chargeHeld then
			chargeHeld = false
			hideCharge()
			release("ChargeEnd", "Charging")
		end
	end
end

-- Let go of everything held: a menu opened, the window lost focus.
function CombatActions.releaseAll()
	ClashFx.letGo()
	CombatActions.release("Block")
	CombatActions.release("Sprint")
	CombatActions.release("Charge")
	steer("Rise", false)
	steer("Sink", false)
	buffered = nil
end

-- The next light attack's stage and when the last one was thrown, for the HUD's combo marks.
function CombatActions.combo(): (number, number)
	return comboStage, swungAt
end

function CombatActions.comboWindow(): number
	return Ms.seconds(COMBO_RESET_MS)
end

-- Hear when a press has to wait for the fighter to be free, and when it goes out or is given up.
function CombatActions.onQueued(listener: (action: string, what: Queued) -> ())
	table.insert(queued, listener)
end

-- Hear every swing this client draws: what it reaches, and in how many seconds it strikes.
function CombatActions.onSwing(listener: (volume: Hit.Volume, after: number) -> ())
	table.insert(swings, listener)
end

-- When this player last asked for anything but a jump (os.clock), and whether something is held down now.
function CombatActions.activity(): (number, boolean)
	return actedAt, guardHeld or chargeHeld or sprintHeld or next(steering) ~= nil
end

function CombatActions.onUsed(listener: (action: string) -> ())
	table.insert(used, listener)
end

function CombatActions.onDenied(listener: (action: string) -> ())
	table.insert(denied, listener)
end

local function step()
	local waiting = buffered
	if waiting then
		if os.clock() > waiting.untilTime then
			buffered = nil
			tellQueued(waiting.action, "dropped")
		else
			local done = perform(waiting.action)
			if done ~= false then
				buffered = nil
				tellQueued(waiting.action, if done == true then "fired" else "dropped")
				if done == true then
					tell(used, waiting.action)
				end
			end
		end
	end
	local me = facts()
	if next(steering) and (not me or me.character:GetAttribute(UltModeRules.MODE) == nil) then
		table.clear(steering) -- the flight is over, and the server let go of these itself
	end
	if slideShown then
		slideSeen = slideSeen or (me ~= nil and me.state == "Sliding")
		if
			not me
			or (slideSeen and me.state ~= "Sliding")
			or (not slideSeen and os.clock() - slideAt > Ms.seconds(SLIDE_SHOWN_MS))
		then
			hideSlide()
		end
	end
	if not me then
		hideGuard()
		hideCharge()
		sprintSent = false
		return
	end
	if guardHeld then
		if guardShown and me.state == "Blocking" and not ProceduralAnimator.isPlaying("") then
			ProceduralAnimator.play("Block") -- something else was drawn over it, and the guard is still up
		end
		if me.state == "Idle" then
			-- refused or broken before: up again as soon as it may, for as long as the key is down
			if os.clock() - guardAskedAt > Ms.seconds(GUARD_RETRY_MS) then
				guard(me)
			end
		elseif
			me.state ~= "Blocking" and os.clock() - guardAskedAt > Ms.seconds(GUARD_RETRY_MS)
		then
			hideGuard()
		end
	end
	local asked = os.clock() - chargeAskedAt
	if chargeHeld and me.state == "Idle" and asked > Ms.seconds(CHARGE_RETRY_MS) then
		if chargeRoom(me) then
			charge(me) -- refused before (mid-swing, landing) or knocked out of it: again, while the key is down
		else
			chargeHeld = false -- it ended because everything is full
		end
	end
	if
		chargeShown
		and me.state ~= "Charging"
		and (not chargeHeld or asked > Ms.seconds(CHARGE_SHOWN_MS))
	then
		hideCharge()
	end
	local moving = me.humanoid.MoveDirection.Magnitude > 0.1
	if sprintHeld and moving and not sprintSent then
		if CombatActions.stamina(me.character) >= StaminaConfig.sprintLeast then
			sprintSent = true
			Requests.send("SprintStart")
		end
	elseif sprintSent and not moving then
		endSprint()
	elseif sprintSent and CombatActions.stamina(me.character) <= 0 then
		-- the server ended it: the key has to come up and go down again
		sprintSent, sprintHeld = false, false
	end
end

function CombatActions.start()
	if started then
		return
	end
	started = true
	table.insert(connections, RunService.Heartbeat:Connect(step))
	table.insert(
		connections,
		Players.LocalPlayer.CharacterRemoving:Connect(function()
			comboStage, swungAt = 1, -math.huge
			dashBurst, awakenAt = 0, -math.huge
			buffered = nil
			guardShown, sprintSent = false, false
			chargeHeld, chargeShown = false, false
			slideShown = false
		end)
	)
end

function CombatActions.stop()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	started = false
	guardHeld, guardShown, sprintHeld, sprintSent = false, false, false, false
	chargeHeld, chargeShown = false, false
	buffered = nil
end

return CombatActions
