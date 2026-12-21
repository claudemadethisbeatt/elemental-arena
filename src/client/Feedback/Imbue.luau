--!strict
--[[
	Elemental imbuement on fighters' bodies: flames on the hands and arms that brighten with each strike, gather
	during a wind-up, flare as an ability leaves, gutter out when a cast is cancelled, and stay lit low for as long
	as a fighter is Awakened. Shared/Imbuement decides which limbs, how strongly and for how long; Feedback/Rig
	gives the points; this file only draws. It reads the server's events and attributes and never changes an
	outcome.

	TEMPORARY LOOK: every flame here is a procedural ParticleEmitter (no texture, no asset ID), named
	EA_Imbue_TEMP so it is easy to find and replace. Developer 2's art replaces LOOKS and `emitterFor` only;
	the timing and the limbs stay in Config/Imbuement (docs/DEVELOPER2_PHASE2_HANDOFF.md).

	Bounded: at most one emitter per limb per character (six), reused for the whole life, each with a short
	lifetime, so a fighter never holds more than a few dozen particles. Everything goes with the character,
	at defeat (lights out), and on stop().
	shortcut: every fighter in view is imbued at full rate; if many fighters strain phones, lower the rate for
	fighters far from the camera (measure first).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Elements = require(ReplicatedStorage.Shared.Config.Elements)
local FeedbackLook = require(ReplicatedStorage.Shared.FeedbackLook)
local Imbuement = require(ReplicatedStorage.Shared.Imbuement)
local ImbuementConfig = require(ReplicatedStorage.Shared.Config.Imbuement)
local Presentation = require(ReplicatedStorage.Shared.Presentation)

local Effects = require(script.Parent.Effects)
local Fighters = require(script.Parent.Fighters)
local Rig = require(script.Parent.Rig)
local Sounds = require(script.Parent.Sounds)

local NAME = "EA_Imbue_TEMP"
local NEUTRAL = Color3.fromRGB(255, 225, 190)

type Look = { rate: number, size: number, speed: number, lifetime: number, burst: number }

-- A strong cue does not drop to the resting glow in one frame: it steps down a level first.
local function cooler(level: ImbuementConfig.Level): ImbuementConfig.Level?
	if level == "Blaze" then
		return "Flare"
	elseif level == "Flare" then
		return "Ember"
	end
	return nil
end
local AFTERGLOW_SECONDS = 0.18
local REST_TRIES = 8
local REST_RETRY_SECONDS = 0.5

-- TEMPORARY numbers for the procedural flame of each level.
local LOOKS: { [ImbuementConfig.Level]: Look } = {
	Smolder = { rate = 5, size = 0.28, speed = 1, lifetime = 0.3, burst = 0 },
	Ember = { rate = 10, size = 0.35, speed = 1.5, lifetime = 0.35, burst = 0 },
	Flare = { rate = 35, size = 0.6, speed = 3, lifetime = 0.3, burst = 8 },
	Blaze = { rate = 60, size = 0.9, speed = 4.5, lifetime = 0.35, burst = 16 },
}

type Held = {
	emitters: { [string]: ParticleEmitter },
	-- Bumped by every cue on a limb, so a cue that has been replaced never turns it off when it runs out.
	tokens: { [string]: number },
	awakened: boolean,
	dead: boolean,
	watchers: { RBXScriptConnection },
}

local Imbue = {}

local held: { [Model]: Held } = {}

local function colorsOf(element: string?): (Color3, Color3)
	local data = if element then (Elements :: any)[element] :: Elements.Element? else nil
	if data == nil then
		return NEUTRAL, NEUTRAL
	end
	local palette = data.palette
	return Color3.fromHex(palette[1]), Color3.fromHex(palette[#palette])
end

-- The fighter's style, which says what it glows at rest (nil until the server's attribute has replicated).
local function styleOf(character: Model): string?
	local style = character:GetAttribute(Presentation.styleAttribute())
	return if type(style) == "string" then style else nil
end
local function emitterFor(state: Held, character: Model, limb: string): ParticleEmitter?
	local existing = state.emitters[limb]
	if existing and existing.Parent then
		return existing
	end
	local point = Rig.point(character, limb)
	if point == nil then
		return nil
	end
	local made = Instance.new("ParticleEmitter")
	made.Name = NAME
	made.Enabled = false
	made.LightEmission = 1
	made.SpreadAngle = Vector2.new(30, 30)
	made.Acceleration = Vector3.new(0, 6, 0) -- flames rise
	made.Parent = point
	state.emitters[limb] = made
	return made
end

local function show(emitter: ParticleEmitter, level: ImbuementConfig.Level, element: string?)
	local look = LOOKS[level]
	local core, edge = colorsOf(element)
	emitter.Color = ColorSequence.new(core, edge)
	emitter.Rate = look.rate
	emitter.Speed = NumberRange.new(look.speed * 0.5, look.speed)
	emitter.Lifetime = NumberRange.new(look.lifetime * 0.6, look.lifetime)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, look.size),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Enabled = true
end

local function isSustained(limb: string): boolean
	return table.find(ImbuementConfig.sustained.limbs, limb) ~= nil
end

local function isResting(limb: string): boolean
	return table.find(ImbuementConfig.resting.limbs, limb) ~= nil
end

-- What a limb shows when no cue is on it: the Awakened glow, else the hands smouldering, else nothing.
-- A defeated fighter shows nothing.
local function settle(character: Model, state: Held, limb: string)
	local emitter: ParticleEmitter? = state.emitters[limb]
	if emitter == nil then
		return
	end
	local plan: Imbuement.Plan? = nil
	if not state.dead then
		if state.awakened and isSustained(limb) then
			plan = Imbuement.sustained()
		elseif isResting(limb) then
			plan = Imbuement.resting(styleOf(character))
		end
	end
	if plan then
		show(emitter, plan.level, plan.element)
	else
		emitter.Enabled = false
	end
end

local function apply(character: Model, state: Held, plan: Imbuement.Plan)
	local burst = LOOKS[plan.level].burst
	for _, limb in plan.limbs do
		local emitter = emitterFor(state, character, limb)
		if emitter then
			show(emitter, plan.level, plan.element)
			if burst > 0 and (plan.phase == "Release" or plan.phase == "Activate") then
				emitter:Emit(burst)
			end
			local token = (state.tokens[limb] or 0) + 1
			state.tokens[limb] = token
			local function current(): boolean
				return state.tokens[limb] == token and held[character] == state
			end
			task.delay(plan.seconds, function()
				if not current() then
					return
				end
				local step: ImbuementConfig.Level? = cooler(plan.level)
				if step and not state.dead then
					show(emitter, step, plan.element)
					task.delay(AFTERGLOW_SECONDS, function()
						if current() then
							settle(character, state, limb)
						end
					end)
				else
					settle(character, state, limb)
				end
			end)
		end
	end
end

-- Every limb back to rest at once (a cancelled cast, a defeat).
local function settleAll(character: Model, state: Held)
	for limb in state.emitters do
		state.tokens[limb] = (state.tokens[limb] or 0) + 1
		settle(character, state, limb)
	end
end

local function awakenedNow(character: Model): boolean
	return FeedbackLook.statusOn(
		character:GetAttribute(Presentation.awakeningUntilAttribute()),
		Workspace:GetServerTimeNow()
	)
end

-- Follow the character's Awakening (on, then off by time or by defeat) and its defeat.
local function follow(character: Model, state: Held)
	local check = 0
	local function refresh()
		local was = state.awakened
		local now = awakenedNow(character) and character:GetAttribute("CombatState") ~= "Dead"
		state.awakened = now
		if now and not was then
			apply(character, state, Imbuement.sustained())
		elseif was and not now then
			settleAll(character, state)
			-- Running out flares; a defeat just goes dark.
			if character:GetAttribute("CombatState") ~= "Dead" then
				apply(character, state, Imbuement.expired())
				Sounds.play(character, "AwakenExpire")
				Effects.play(character, "AwakenExpire")
			end
		end
		-- The attribute is only cleared at the server's next write: look again when it says it ends.
		check += 1
		local mine = check
		local untilTime = character:GetAttribute(Presentation.awakeningUntilAttribute())
		if now and type(untilTime) == "number" then
			task.delay(math.max(0, untilTime - Workspace:GetServerTimeNow()) + 0.05, function()
				if check == mine and held[character] == state then
					refresh()
				end
			end)
		end
	end
	table.insert(
		state.watchers,
		character:GetAttributeChangedSignal(Presentation.awakeningUntilAttribute()):Connect(refresh)
	)
	table.insert(
		state.watchers,
		character:GetAttributeChangedSignal("CombatState"):Connect(function()
			local dead = character:GetAttribute("CombatState") == "Dead"
			if dead then
				state.awakened = false
			end
			if dead ~= state.dead then
				state.dead = dead
				settleAll(character, state) -- out at a defeat, smouldering again when the fighter is back
			end
		end)
	)
	-- A style chosen in Studio mid-life changes the colour of the resting glow.
	table.insert(
		state.watchers,
		character:GetAttributeChangedSignal(Presentation.styleAttribute()):Connect(function()
			settleAll(character, state)
		end)
	)
	refresh()
end

local function drop(character: Model)
	local state = held[character]
	if state == nil then
		return
	end
	held[character] = nil
	for _, watcher in state.watchers do
		watcher:Disconnect()
	end
	for _, emitter in state.emitters do
		emitter:Destroy()
	end
end

-- The resting glow needs the hands, which may not have replicated when the character first appears: look
-- again a few times (each look is a plan on the limbs still missing) until they are all there.
local function restWhenReady(character: Model, state: Held, tries: number)
	apply(character, state, Imbuement.resting(styleOf(character)))
	local missing = false
	for _, limb in ImbuementConfig.resting.limbs do
		local made: ParticleEmitter? = state.emitters[limb]
		if made == nil then
			missing = true
		end
	end
	if missing and tries > 0 then
		task.delay(REST_RETRY_SECONDS, function()
			if held[character] == state and not state.dead then
				restWhenReady(character, state, tries - 1)
			end
		end)
	end
end

-- Start imbuing a fighter character (each new life is a new character).
function Imbue.attach(character: Model)
	if held[character] then
		return
	end
	local state: Held = {
		emitters = {},
		tokens = {},
		awakened = false,
		dead = character:GetAttribute("CombatState") == "Dead",
		watchers = {},
	}
	held[character] = state
	table.insert(
		state.watchers,
		character.Destroying:Once(function()
			drop(character)
		end)
	)
	follow(character, state)
	if not state.dead then
		restWhenReady(character, state, REST_TRIES)
	end
end

function Imbue.onEvent(event: Presentation.Event)
	local who = event.who
	local character = if who then Fighters.characterOf(who) else nil
	local state = if character then held[character] else nil
	if character == nil or state == nil or character:GetAttribute("CombatState") == "Dead" then
		return
	end
	local plan = Imbuement.forEvent(event, state.awakened, styleOf(character))
	if plan == nil then
		return
	end
	if plan.phase == "Fizzle" then
		settleAll(character, state)
	end
	apply(character, state, plan)
end

function Imbue.stop()
	local characters: { Model } = {}
	for character in held do
		table.insert(characters, character)
	end
	for _, character in characters do
		drop(character)
		Rig.clear(character)
	end
end

return Imbue
