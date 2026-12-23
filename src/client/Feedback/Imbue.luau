--!strict
--[[
	Elemental imbuement on fighters' bodies: flames on the hands and arms that brighten with each strike, gather
	during a wind-up, flare as an ability leaves, gutter out when a cast is cancelled, and stay lit low for as long
	as a fighter is Awakened. Shared/Imbuement decides which limbs, how strongly and for how long; Feedback/Rig
	gives the points; this file only draws. It reads the server's events and attributes and never changes an
	outcome.
	TEMPORARY LOOK: each lit limb is three procedural ParticleEmitters (a white-hot core, a body of flame, rising
	embers) and, on the hands and chest, a PointLight. They use the engine's own particle sprites, no asset ids.
	Every number is in Config/ImbuementLook; Developer 2's art replaces that file's textures and `flameFor` only,
	and the timing and the limbs stay in Config/Imbuement (docs/DEVELOPER2_PHASE2_HANDOFF.md).
	Bounded: at most six lit limbs per character (18 emitters, 3 lights), made on first use and reused for the
	whole life, each particle short-lived (Config/ImbuementLook.liveBudget caps what one fighter may have alive).
	Everything goes with the character and on stop(); a defeat turns every layer and light off (a light has no
	fade-out, so it must be switched off by hand).
	shortcut: every fighter in view is imbued at full rate; if many fighters strain phones, lower the rate for
	fighters far from the camera (measure first).
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Effects = require(script.Parent.Effects)
local FeedbackLook = require(ReplicatedStorage.Shared.FeedbackLook)
local Fighters = require(script.Parent.Fighters)
local Imbuement = require(ReplicatedStorage.Shared.Imbuement)
local ImbuementConfig = require(ReplicatedStorage.Shared.Config.Imbuement)
local ImbuementLook = require(ReplicatedStorage.Shared.Config.ImbuementLook)
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local Rig = require(script.Parent.Rig)
local Sounds = require(script.Parent.Sounds)
local NAME = "EA_Imbue_TEMP"
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)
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
-- What one lit limb is made of.
type Flame = { layers: { [string]: ParticleEmitter }, light: PointLight? }
type Held = {
	-- A key is a limb that can be lit (it has its rig point); a limb with no rig point yet has no key.
	flames: { [string]: Flame },
	-- Bumped by every cue on a limb, so a cue that has been replaced never turns it off when it runs out.
	tokens: { [string]: number },
	awakened: boolean,
	dead: boolean,
	watchers: { RBXScriptConnection },
}
local Imbue = {}
local held: { [Model]: Held } = {}
local function tintsOf(element: string?): ImbuementLook.TintSet
	if element then
		return ImbuementLook.tints[element] or ImbuementLook.neutral
	end
	return ImbuementLook.neutral
end
local function colorsOf(stops: { ImbuementLook.Stop }, set: ImbuementLook.TintSet): ColorSequence
	local points: { ColorSequenceKeypoint } = {}
	for _, stop in stops do
		local base = Color3.fromHex(set[stop.tint])
		local shaded = if stop.shade >= 0
			then base:Lerp(WHITE, stop.shade)
			else base:Lerp(BLACK, -stop.shade)
		table.insert(points, ColorSequenceKeypoint.new(stop.t, shaded))
	end
	return ColorSequence.new(points)
end
local function sequenceOf(curve: { { number } }, scale: number): NumberSequence
	local points: { NumberSequenceKeypoint } = {}
	for _, point in curve do
		table.insert(points, NumberSequenceKeypoint.new(point[1], point[2] * scale))
	end
	return NumberSequence.new(points)
end
-- The fighter's style, which says what it glows at rest (nil until the server's attribute has replicated).
local function styleOf(character: Model): string?
	local style = character:GetAttribute(Presentation.styleAttribute())
	return if type(style) == "string" then style else nil
end
-- A flame whose limb was replaced (a new avatar description) died with the old attachment.
-- shortcut: it is rebuilt at the fighter's next cue or state change, not the moment the limb is replaced;
-- upgrade by watching the character's descendants if a game flow replaces limbs mid-life.
local function alive(flame: Flame?): boolean
	return flame ~= nil and flame.layers.body.Parent ~= nil
end
local function flameFor(state: Held, character: Model, limb: string): Flame?
	local existing = state.flames[limb]
	if existing and alive(existing) then
		return existing
	end
	state.flames[limb] = nil -- a dead record must not look built to restWhenReady
	local point = Rig.point(character, limb)
	if point == nil then
		return nil
	end
	local layers: { [string]: ParticleEmitter } = {}
	for _, name in ImbuementLook.layers do
		local shape = ImbuementLook.shapes[name]
		local made = Instance.new("ParticleEmitter")
		made.Name = NAME .. "_" .. name
		made.Enabled = false
		made.Rate = 0
		made.Texture = shape.texture
		made.LockedToPart = shape.locked
		made.LightInfluence = 0 -- the default (1) dims additive fire in a dark arena
		made.LightEmission = shape.lightEmission
		made.ZOffset = shape.zOffset
		made.Drag = shape.drag
		made.Rotation = NumberRange.new(0, 360)
		made.RotSpeed = NumberRange.new(-shape.spin, shape.spin)
		made.Transparency = sequenceOf(shape.transparency, 1)
		made.Parent = point
		layers[name] = made
	end
	local light: PointLight? = nil
	if ImbuementLook.lightLimbs[limb] then
		local made = Instance.new("PointLight")
		made.Name = NAME
		made.Enabled = false
		made.Shadows = false
		made.Parent = point
		light = made
	end
	local flame: Flame = { layers = layers, light = light }
	state.flames[limb] = flame
	return flame
end
local function show(flame: Flame, level: ImbuementConfig.Level, element: string?)
	local look = ImbuementLook.levels[level]
	local set = tintsOf(element)
	for name, made in flame.layers do
		local shape, layer = ImbuementLook.shapes[name], look.layers[name]
		local texture = shape.texture
		if name == "body" and element then
			texture = ImbuementLook.bodyTextures[element] or texture
		end
		if made.Texture ~= texture then
			made.Texture = texture
		end
		made.Color = colorsOf(shape.colors, set)
		made.Size = sequenceOf(shape.size, layer.size)
		made.Speed = NumberRange.new(layer.speed * 0.25, layer.speed)
		made.Lifetime = NumberRange.new(layer.life * 0.7, layer.life)
		made.SpreadAngle = Vector2.new(layer.spread, layer.spread)
		made.Acceleration = Vector3.new(0, layer.rise, 0) -- flames rise
		made.Rate = layer.rate
		made.Enabled = layer.rate > 0
	end
	local light = flame.light
	if light then
		light.Color = Color3.fromHex(set.hot)
		light.Brightness = look.light.brightness
		light.Range = look.light.range
		light.Enabled = look.light.brightness > 0
	end
end
local function off(flame: Flame)
	for _, made in flame.layers do
		made.Enabled = false
	end
	local light = flame.light
	if light then
		light.Enabled = false
	end
end
-- A strong cue's one-off puff, after `show` so the new particles have this strength's look.
local function burst(flame: Flame, level: ImbuementConfig.Level)
	local look = ImbuementLook.levels[level]
	for name, made in flame.layers do
		local count = look.layers[name].burst
		if count > 0 then
			made:Emit(count)
		end
	end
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
	local flame: Flame? = state.flames[limb]
	if flame == nil then
		return
	end
	local plan: Imbuement.Plan? = nil
	if not state.dead then
		if state.awakened and isSustained(limb) then
			plan = Imbuement.sustained(styleOf(character))
		elseif isResting(limb) then
			plan = Imbuement.resting(styleOf(character))
		end
	end
	if plan == nil then
		off(flame)
		return
	end
	local live = if alive(flame) then flame else flameFor(state, character, limb)
	if live then
		show(live, plan.level, plan.element)
	end
end
local function apply(character: Model, state: Held, plan: Imbuement.Plan)
	for _, limb in plan.limbs do
		local flame = flameFor(state, character, limb)
		if flame then
			show(flame, plan.level, plan.element)
			if plan.phase == "Release" or plan.phase == "Activate" then
				burst(flame, plan.level)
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
					-- The limb may have been rebuilt since: look it up again, never reuse the first flame.
					local live = flameFor(state, character, limb)
					if live then
						show(live, step, plan.element)
					end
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
	for limb in state.flames do
		state.tokens[limb] = (state.tokens[limb] or 0) + 1
		settle(character, state, limb)
	end
end
-- The resting glow needs the hands, which may not have replicated when the character first appears: look
-- again a few times, building and lighting only the limbs still missing (a cue on a limb that is there is
-- none of this function's business).
local function restWhenReady(character: Model, state: Held, tries: number)
	local missing = false
	for _, limb in ImbuementConfig.resting.limbs do
		if not alive(state.flames[limb]) then
			if flameFor(state, character, limb) then
				settle(character, state, limb)
			else
				missing = true
			end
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
			apply(character, state, Imbuement.sustained(styleOf(character)))
		elseif was and not now then
			settleAll(character, state)
			-- Running out flares; a defeat just goes dark.
			if character:GetAttribute("CombatState") ~= "Dead" then
				apply(character, state, Imbuement.expired(styleOf(character)))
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
				if not dead then
					-- A fighter that was defeated when it appeared has no flames yet to settle.
					restWhenReady(character, state, REST_TRIES)
				end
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
	for _, flame in state.flames do
		for _, made in flame.layers do
			made:Destroy()
		end
		local light = flame.light
		if light then
			light:Destroy()
		end
	end
end
-- Start imbuing a fighter character (each new life is a new character).
function Imbue.attach(character: Model)
	if held[character] then
		return
	end
	local state: Held = {
		flames = {},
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
	-- A body part that replicates later than the retries look lights when it arrives, however late.
	table.insert(
		state.watchers,
		character.ChildAdded:Connect(function(child)
			if not state.dead and child:IsA("BasePart") then
				restWhenReady(character, state, 0)
			end
		end)
	)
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
