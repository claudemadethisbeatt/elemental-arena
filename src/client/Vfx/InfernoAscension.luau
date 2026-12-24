--!strict
--[[
	The overlay an awakened fighter wears, for every class: this module starts it, keeps its time, pulses it before the
	end, dissolves it and removes it. What it looks like is the class's. The Volt Herald, the Rime Warden and the Dawn
	Templar have theirs in Vfx/AwakenedForms; the Inferno Brawler's, Inferno Ascension, is here:
	  - half-scaled crimson left arm and leg: dark armour sleeves, layered scale plates with glowing edges
	    and a claw silhouette on the hand and foot
	  - a left-cheek scale mark and glowing crimson eyes with soft sparks
	  - ONE tattered, blazing dragon wing on the left shoulder: three struts and ragged membranes that
	    breathe in idle and flare wide on a dash, a jump or a MeleeHit4 (InfernoAscension.flare)
	  - a blazing scarf: an ember ribbon trailing from the neck while sprinting or dashing
	Everything is parts, welds, trails and emitters (no assets), built from the character's own limbs, so it
	follows every animation. It ends when the time is up, the server's CombatAwakeningUntil (server clock) passes,
	the character dies or leaves, or clearAll(); nothing is left behind.
	The head, face and hair are never covered: only small eye glows and a cheek mark sit on the face.
]]

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Presentation = require(ReplicatedStorage.Shared.Presentation)
local UltRules = require(ReplicatedStorage.Shared.UltRules)

local AwakenedForms = require("./AwakenedForms")
local CharacterWatch = require("./CharacterWatch")
local FxTint = require("./FxTint")
local GroundFx = require("./GroundFx")
local OwnerLook = require("./OwnerLook")

-- The attribute the server publishes while a fighter is Awakened (server time): every client, the local one too,
-- puts the Inferno Ascension on a fighter from it, so nobody has to be told twice.
local AWAKENED_UNTIL = Presentation.awakeningUntilAttribute()
-- How long it is worn: from the moment the power lets go to the end of the Awakening. The attribute is there from the cast.
local WORN_SECONDS = UltRules.AWAKENED_SECONDS - UltRules.chargeSeconds("Heavy")

local InfernoAscension = {}

type Wing = {
	struts: { Part },
	strutWelds: { Weld },
	membranes: { Part },
	membraneWelds: { Weld },
}

type State = {
	character: Model,
	endsAt: number,
	folder: Folder,
	extras: { Instance },
	died: RBXScriptConnection?, -- one a form: a body puts on many before it falls
	baseTransp: { [BasePart]: number },
	baseLight: { [PointLight]: number },
	emitters: { ParticleEmitter },
	wing: Wing?,
	torso: BasePart?,
	scarf: Trail?,
	scarfEmbers: ParticleEmitter?,
	flare: number,
	dashUntil: number,
	t0: number,
	lastPulseBeat: number,
	dissolving: boolean,
	dissolveStart: number,
	nextRippleAt: number,
	nextStepEmberAt: number,
	-- what falls off it and what glows under its feet
	light: Color3,
	deep: Color3,
	animate: AwakenedForms.Animate?, -- a form of Vfx/AwakenedForms; nil for the Brawler's own
}

local CRIMSON = Color3.fromRGB(190, 24, 36)
local DARK_RED = Color3.fromRGB(70, 9, 14)
local WING_RED = Color3.fromRGB(112, 12, 22)
local GOLD = Color3.fromRGB(255, 196, 70)

local WARNING_SECONDS = 2.5
local DISSOLVE_SECONDS = 0.75
local PULSE_BEATS = 3

local STRUT_ANGLES = { 24, 54, 88 } -- degrees from straight up, outward
local STRUT_LENGTHS = { 5.8, 5.2, 4.0 }

local states: { [Model]: State } = {}
local stopWatching: (() -> ())? = nil
local watched: { [Model]: { RBXScriptConnection } } = {}
local loop: RBXScriptConnection? = nil
local lastStep = os.clock()

local function limb(character: Model, name: string): BasePart?
	local part = character:FindFirstChild(name)
	return if part and part:IsA("BasePart") then part else nil
end

local function weld(a: BasePart, b: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0, w.Part1 = a, b
	w.Parent = b
end

local function newPart(
	parent: Instance,
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	transparency: number
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material
	p.Transparency = transparency
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Massless = true
	p.Parent = parent
	return p
end

-- Armour on one limb segment: a slightly larger dark sleeve, two overlapping scale plates and a glowing edge
local function armour(state: State, segment: BasePart)
	local s = segment.Size
	local sleeve = newPart(
		state.folder,
		"DFSleeve",
		Vector3.new(s.X * 1.14, s.Y * 0.9, s.Z * 1.14),
		DARK_RED,
		Enum.Material.Metal,
		0
	)
	sleeve.CFrame = segment.CFrame
	weld(segment, sleeve)
	for i = -1, 1, 2 do
		local plate = newPart(
			state.folder,
			"DFPlate",
			Vector3.new(s.X * 1.26, s.Y * 0.2, s.Z * 1.26),
			Color3.fromRGB(104, 14, 20),
			Enum.Material.Metal,
			0
		)
		plate.CFrame = segment.CFrame
			* CFrame.new(0, i * s.Y * 0.2, 0)
			* CFrame.Angles(math.rad(6 * i), 0, 0)
		weld(segment, plate)
		local edge = newPart(
			state.folder,
			"DFEdge",
			Vector3.new(s.X * 1.28, 0.05, s.Z * 1.28),
			CRIMSON,
			Enum.Material.Neon,
			0.1
		)
		edge.CFrame = plate.CFrame * CFrame.new(0, -s.Y * 0.1, 0)
		weld(segment, edge)
	end
end

local function claws(state: State, hand: BasePart, count: number)
	local s = hand.Size
	for i = 1, count do
		local x = (i - (count + 1) / 2) * (s.X / count) * 1.1
		local claw = Instance.new("WedgePart")
		claw.Name = "DFClaw"
		claw.Size = Vector3.new(0.1, 0.14, 0.72)
		claw.Color = DARK_RED
		claw.Material = Enum.Material.Metal
		claw.CanCollide, claw.CanQuery, claw.CanTouch, claw.CastShadow = false, false, false, false
		claw.Massless = true
		claw.CFrame = hand.CFrame
			* CFrame.new(x, -s.Y / 2 - 0.22, -0.12)
			* CFrame.Angles(math.rad(-100), 0, 0)
		claw.Parent = state.folder
		weld(hand, claw)
	end
end

local function face(state: State, head: BasePart)
	local hs = head.Size
	local function onHead(
		offset: CFrame,
		name: string,
		size: Vector3,
		color: Color3,
		material: Enum.Material,
		transparency: number
	): Part
		local p = newPart(state.folder, name, size, color, material, transparency)
		p.CFrame = head.CFrame * offset
		weld(head, p)
		return p
	end
	-- glowing crimson eyes, just proud of the face so the face texture stays readable around them
	for side = -1, 1, 2 do
		local eye = onHead(
			CFrame.new(side * hs.X * 0.26, hs.Y * 0.12, -hs.Z * 0.51),
			"DFEye",
			Vector3.new(0.22, 0.09, 0.04),
			CRIMSON,
			Enum.Material.Neon,
			0.05
		)
		local a = Instance.new("Attachment")
		a.Parent = eye
		local sparks = Instance.new("ParticleEmitter")
		sparks.Color = ColorSequence.new(CRIMSON, GOLD)
		sparks.Rate = 7
		sparks.Lifetime = NumberRange.new(0.4, 0.7)
		sparks.Speed = NumberRange.new(0.6, 1.6)
		sparks.EmissionDirection = Enum.NormalId.Front
		sparks.SpreadAngle = Vector2.new(40, 40)
		sparks.LightEmission = 1
		sparks.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.12),
			NumberSequenceKeypoint.new(1, 0),
		})
		sparks.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.2),
			NumberSequenceKeypoint.new(1, 1),
		})
		sparks.Parent = a
	end
	local glow = Instance.new("PointLight")
	glow.Color = CRIMSON
	glow.Range = 7
	glow.Brightness = 1.4
	glow.Shadows = false
	glow.Parent = head
	table.insert(state.extras, glow)
	-- left cheek scale mark: three slanted bars (the character's left is -X)
	for i = 0, 2 do
		onHead(
			CFrame.new(-hs.X * 0.4, -hs.Y * 0.06 - i * 0.07, -hs.Z * 0.505)
				* CFrame.Angles(0, 0, math.rad(-24)),
			"DFCheek",
			Vector3.new(0.2 - i * 0.03, 0.035, 0.03),
			if i == 1 then CRIMSON else DARK_RED,
			if i == 1 then Enum.Material.Neon else Enum.Material.Metal,
			0.05
		)
	end
end

local function buildWing(state: State, torso: BasePart)
	local wing: Wing = { struts = {}, strutWelds = {}, membranes = {}, membraneWelds = {} }
	local function joint(part: Part): Weld
		local w = Instance.new("Weld")
		w.Part0 = torso
		w.Part1 = part
		w.Parent = part
		return w
	end
	for i = 1, 3 do
		local strut = newPart(
			state.folder,
			"DFWingStrut" .. i,
			Vector3.new(0.17, STRUT_LENGTHS[i], 0.17),
			Color3.fromRGB(92, 10, 18),
			Enum.Material.Metal,
			0
		)
		table.insert(wing.struts, strut)
		table.insert(wing.strutWelds, joint(strut))
		-- ember flames licking from the tip
		local tip = Instance.new("Attachment")
		tip.Position = Vector3.new(0, STRUT_LENGTHS[i] / 2, 0)
		tip.Parent = strut
		local flames = Instance.new("ParticleEmitter")
		flames.Color = ColorSequence.new(GOLD, CRIMSON)
		flames.Rate = 12
		flames.Lifetime = NumberRange.new(0.4, 0.8)
		flames.Speed = NumberRange.new(1, 3)
		flames.EmissionDirection = Enum.NormalId.Top
		flames.SpreadAngle = Vector2.new(30, 30)
		flames.LightEmission = 1
		flames.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.55),
			NumberSequenceKeypoint.new(1, 0),
		})
		flames.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.25),
			NumberSequenceKeypoint.new(1, 1),
		})
		flames.Parent = tip
	end
	-- ragged membranes: body-to-strut1, strut1-2, strut2-3, each a different length
	for i = 1, 3 do
		local m = newPart(
			state.folder,
			"DFWingMembrane" .. i,
			Vector3.new(1, 1, 0.04),
			WING_RED,
			Enum.Material.SmoothPlastic,
			0.12 + 0.08 * i
		)
		table.insert(wing.membranes, m)
		table.insert(wing.membraneWelds, joint(m))
	end
	state.wing = wing
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 90, 40)
	light.Range = 9
	light.Brightness = 1.1
	light.Shadows = false
	light.Parent = wing.struts[2]
	table.insert(state.extras, light)
end

local function buildScarf(state: State, torso: BasePart)
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Name, a1.Name = "DFScarf0", "DFScarf1"
	a0.Position = Vector3.new(0, torso.Size.Y * 0.5 + 0.1, torso.Size.Z * 0.45)
	a1.Position = Vector3.new(0, torso.Size.Y * 0.5 - 0.5, torso.Size.Z * 0.45)
	a0.Parent, a1.Parent = torso, torso
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = a0, a1
	trail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, GOLD),
		ColorSequenceKeypoint.new(0.5, CRIMSON),
		ColorSequenceKeypoint.new(1, DARK_RED),
	})
	trail.LightEmission = 1
	trail.Lifetime = 0.7
	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.6),
		NumberSequenceKeypoint.new(1, 0.2),
	})
	trail.Transparency =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	trail.Enabled = false
	trail.Parent = torso
	local embers = Instance.new("ParticleEmitter")
	embers.Color = ColorSequence.new(GOLD, CRIMSON)
	embers.Rate = 0
	embers.Lifetime = NumberRange.new(0.5, 0.9)
	embers.Speed = NumberRange.new(2, 5)
	embers.EmissionDirection = Enum.NormalId.Back
	embers.SpreadAngle = Vector2.new(25, 25)
	embers.LightEmission = 1
	embers.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.28),
		NumberSequenceKeypoint.new(1, 0),
	})
	embers.Transparency =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	embers.Parent = a0
	state.scarf, state.scarfEmbers = trail, embers
	table.insert(state.extras, a0)
	table.insert(state.extras, a1)
	table.insert(state.extras, trail)
end

local function remove(character: Model)
	local state = states[character]
	if not state then
		return
	end
	states[character] = nil
	if state.died then
		state.died:Disconnect()
	end
	for _, inst in state.extras do
		inst:Destroy()
	end
	state.folder:Destroy()
	if next(states) == nil and loop then
		loop:Disconnect()
		loop = nil
	end
end

local function updateWing(state: State, t: number)
	local wing = state.wing
	if not wing then
		return
	end
	local flare = state.flare
	local breathe = math.sin(t * 1.5)
	local back = math.rad(24 - 15 * math.min(flare, 1.2))
	local root = CFrame.new(-0.95, 0.45, 0.55) * CFrame.Angles(back, 0, 0)
	local spread = 1 + 0.32 * flare
	local lengths: { number } = {}
	local angles: { number } = {}
	for i = 1, 3 do
		local len = STRUT_LENGTHS[i] * (1 + 0.38 * flare) * (1 + 0.025 * math.sin(t * 1.5 + i))
		local phi = math.rad(STRUT_ANGLES[i] * spread + 3 * breathe * i)
		lengths[i], angles[i] = len, phi
		local strut = wing.struts[i]
		strut.Size = Vector3.new(0.17, len, 0.17)
		wing.strutWelds[i].C0 = root * CFrame.Angles(0, 0, phi) * CFrame.new(0, len / 2, 0)
	end
	local edges = { 0, angles[1], angles[2], angles[3] }
	local lens = { lengths[1] * 0.7, lengths[1], lengths[2], lengths[3] }
	local raggedness = { 0.78, 0.7, 0.62 }
	for i = 1, 3 do
		local a, b = edges[i], edges[i + 1]
		local reach = math.min(lens[i], lens[i + 1]) * raggedness[i]
		local mid = (a + b) / 2
		local base = reach * 0.3
		local width = math.max(0.4, 2 * (base + reach * 0.5) * math.sin(math.max(b - a, 0.05) / 2))
		local m = wing.membranes[i]
		m.Size = Vector3.new(width, reach * 0.8, 0.04)
		wing.membraneWelds[i].C0 = root
			* CFrame.Angles(0, 0, mid)
			* CFrame.new(0, base + reach * 0.4, 0)
	end
end

local function emitBurst(parent: Instance, color0: Color3, color1: Color3, count: number)
	local att = Instance.new("Attachment")
	att.Parent = parent
	local em = Instance.new("ParticleEmitter")
	em.Color = ColorSequence.new(color0, color1)
	em.LightEmission = 0.9
	em.Lifetime = NumberRange.new(0.45, 0.85)
	em.Speed = NumberRange.new(3, 8)
	em.SpreadAngle = Vector2.new(180, 180)
	em.Acceleration = Vector3.new(0, 7, 0)
	em.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.42),
		NumberSequenceKeypoint.new(1, 0),
	})
	em.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	em.Rate = 0
	em.Parent = att
	em:Emit(count)
	Debris:AddItem(att, 1.0)
end

local function shedFromBody(state: State, perLimb: number, includeAsh: boolean)
	for _, name in { "LeftUpperArm", "LeftUpperLeg", "UpperTorso", "RightUpperArm" } do
		local seg = limb(state.character, name)
		if seg then
			emitBurst(seg, state.light, state.deep, perLimb)
			if includeAsh and state.animate == nil then
				emitBurst(
					seg,
					Color3.fromRGB(120, 30, 26),
					Color3.fromRGB(28, 22, 22),
					math.max(3, math.floor(perLimb * 0.6))
				)
			end
		end
	end
	if state.wing then
		for _, strut in state.wing.struts do
			if strut.Parent then
				emitBurst(strut, GOLD, CRIMSON, perLimb)
			end
		end
	end
end

local function spawnFootEmber(position: Vector3, light: Color3, deep: Color3)
	local p = Instance.new("Part")
	p.Name = "DFFootEmber"
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow =
		true, false, false, false, false
	p.Material = Enum.Material.Neon
	p.Shape = Enum.PartType.Ball
	p.Color = if math.random() > 0.4 then deep else light
	p.Transparency = 0.25
	p.Size = Vector3.new(0.45, 0.12, 0.45)
	p.Position = position
		+ Vector3.new((math.random() - 0.5) * 0.8, -2.75, (math.random() - 0.5) * 0.8)
	p.Parent = workspace
	Debris:AddItem(p, 0.65)
	task.delay(0.15, function()
		if p.Parent then
			p.Transparency = 0.72
			p.Size = Vector3.new(0.18, 0.08, 0.18)
		end
	end)
end

local function step()
	local now = os.clock()
	local dt = math.min(now - lastStep, 0.1)
	lastStep = now
	for character, state in states do
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local root = character:FindFirstChild("HumanoidRootPart")
		if
			not character.Parent
			or not humanoid
			or humanoid.Health <= 0
			or not (root and root:IsA("BasePart"))
		then
			remove(character)
		elseif state.dissolving then
			local alpha = math.clamp((now - state.dissolveStart) / DISSOLVE_SECONDS, 0, 1)
			if alpha >= 1 then
				remove(character)
			else
				for p, baseT in state.baseTransp do
					if p.Parent then
						p.Transparency = baseT + (1 - baseT) * alpha
					end
				end
				for light, baseB in state.baseLight do
					if light.Parent then
						light.Brightness = baseB * (1 - alpha)
					end
				end
				if state.scarf then
					state.scarf.Enabled = false
				end
				if state.scarfEmbers then
					state.scarfEmbers.Rate = 0
				end
			end
		elseif now >= state.endsAt then
			-- Begin smooth particle dissolve outro instead of abruptly popping off
			state.dissolving = true
			state.dissolveStart = now
			state.flare = 1.15
			shedFromBody(state, 10, true)
			for _, em in state.emitters do
				if em.Parent then
					em.Rate = 0
				end
			end
		else
			local t = now - state.t0
			local remaining = state.endsAt - now
			state.flare = math.max(0, state.flare - 1.7 * dt)

			-- Final ~2.5s rhythmic heartbeat warning pulses
			local pulseGlow = 0
			if remaining <= WARNING_SECONDS then
				local u = 1 - (remaining / WARNING_SECONDS) -- 0..1
				local beatWave = math.sin(u * math.pi * 2 * PULSE_BEATS)
				pulseGlow = math.max(0, beatWave)
				local beatIndex = math.floor(u * PULSE_BEATS) + 1
				if beatIndex > state.lastPulseBeat then
					state.lastPulseBeat = beatIndex
					state.flare = math.max(state.flare, 0.95)
					shedFromBody(state, 5, false)
				end
			end

			for p, baseT in state.baseTransp do
				if p.Parent then
					if p.Material == Enum.Material.Neon then
						p.Transparency = math.clamp(baseT - pulseGlow * 0.25, 0, 1)
					elseif remaining <= WARNING_SECONDS then
						p.Transparency = math.clamp(baseT + (1 - pulseGlow) * 0.14, 0, 1)
					end
				end
			end
			for light, baseB in state.baseLight do
				if light.Parent then
					light.Brightness = baseB * (1 + pulseGlow * 1.1)
				end
			end

			updateWing(state, t)
			local rootPart = root :: BasePart
			local speed = rootPart.AssemblyLinearVelocity.Magnitude
			local running = speed > 18 or now < state.dashUntil
			if state.animate then
				state.animate(t, state.flare, running)
			end
			if state.scarf then
				state.scarf.Enabled = running
			end
			if state.scarfEmbers then
				state.scarfEmbers.Rate = if running then 40 else 0
			end

			-- Living ground: periodic lightweight heat-ripple fissure under awakened caster
			if now >= state.nextRippleAt then
				state.nextRippleAt = now + 2.4
				GroundFx.crack(rootPart.Position, 0.85, state.light)
			end
			-- Footstep scorch/ember trail while sprinting awakened
			if speed > 18 and now >= state.nextStepEmberAt then
				state.nextStepEmberAt = now + 0.18
				spawnFootEmber(rootPart.Position, state.light, state.deep)
			end
		end
	end
end

function InfernoAscension.isActive(character: Model): boolean
	return states[character] ~= nil
end

-- Awakened = the overlay is on. Used by the ability visuals ("showcase" flair) and the block cue.
function InfernoAscension.isAwakened(character: Model): boolean
	return states[character] ~= nil
end

-- The Inferno Brawler's own: the armoured left side, the face, the wing and the scarf.
local function buildInferno(state: State)
	local character = state.character
	for _, name in
		{ "LeftUpperArm", "LeftLowerArm", "LeftHand", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot" }
	do
		local segment = limb(character, name)
		if segment then
			armour(state, segment)
		end
	end
	local hand, foot = limb(character, "LeftHand"), limb(character, "LeftFoot")
	if hand then
		claws(state, hand, 3)
	end
	if foot then
		claws(state, foot, 3)
	end
	local head = limb(character, "Head")
	if head then
		face(state, head)
	end
	local torso = limb(character, "UpperTorso")
	if torso then
		state.torso = torso
		buildWing(state, torso)
		buildScarf(state, torso)
	end
end

-- What a form may ask for: parts on this fighter's limbs, a light, a trickle of particles, all of them this overlay's.
local function makerFor(state: State, ink: AwakenedForms.Ink): AwakenedForms.Maker
	return {
		ink = ink,
		limb = function(name)
			return limb(state.character, name)
		end,
		hang = function(name, to, offset, size, color, material, transparency)
			local made = newPart(state.folder, "Form" .. name, size, color, material, transparency)
			made.CFrame = to.CFrame * offset
			local w = Instance.new("Weld")
			w.Part0, w.Part1 = to, made
			w.C0 = offset
			w.Parent = made
			return made, w
		end,
		lamp = function(to, color, range, brightness)
			local light = Instance.new("PointLight")
			light.Color = color
			light.Range = range
			light.Brightness = brightness
			light.Shadows = false
			light.Parent = to
			table.insert(state.extras, light)
		end,
		dust = function(to, rate, from, into, options)
			local at = Instance.new("Attachment")
			at.Name = "FormDust"
			at.Parent = to
			table.insert(state.extras, at)
			local e = Instance.new("ParticleEmitter")
			e.Color = ColorSequence.new(from, into)
			e.Rate = rate
			e.Lifetime = NumberRange.new(options.life * 0.6, options.life)
			e.Speed = NumberRange.new(options.speed * 0.4, options.speed)
			e.SpreadAngle = Vector2.new(options.spread, options.spread)
			e.EmissionDirection = if options.front
				then Enum.NormalId.Front
				else Enum.NormalId.Bottom
			e.Acceleration = Vector3.new(0, -(options.fall or 0), 0)
			e.LightEmission = if options.soft then 0.2 else 1
			e.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, options.size),
				NumberSequenceKeypoint.new(1, if options.soft then options.size * 2 else 0),
			})
			e.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, if options.soft then 0.65 else 0.15),
				NumberSequenceKeypoint.new(1, 1),
			})
			e.Parent = at
			table.insert(state.emitters, e)
		end,
	}
end

function InfernoAscension.activate(character: Model, seconds: number)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	local existing = states[character]
	if existing and not existing.dissolving then
		existing.endsAt = math.max(existing.endsAt, os.clock() + seconds)
		return
	end
	remove(character) -- one that is already dissolving cannot be put on again
	local form = AwakenedForms.OF[OwnerLook.classOf(character) or ""]
	local tint = FxTint.forPlayer(Players:GetPlayerFromCharacter(character))
	local state: State = {
		character = character,
		endsAt = os.clock() + math.clamp(seconds, 0.5, 60),
		folder = Instance.new("Folder"),
		extras = {},
		died = nil,
		baseTransp = {},
		baseLight = {},
		emitters = {},
		wing = nil,
		torso = nil,
		scarf = nil,
		scarfEmbers = nil,
		flare = 0.6,
		dashUntil = 0,
		t0 = os.clock(),
		lastPulseBeat = 0,
		dissolving = false,
		dissolveStart = 0,
		nextRippleAt = os.clock() + 1.8,
		nextStepEmberAt = 0,
		light = if form then tint.glow else GOLD,
		deep = if form then tint.accent else CRIMSON,
		animate = nil,
	}
	state.folder.Name = "InfernoAscension"
	state.folder.Parent = character
	states[character] = state

	if form then
		state.animate =
			form(makerFor(state, { core = tint.core, glow = tint.glow, accent = tint.accent }))
		if state.animate then
			state.animate(0, state.flare, false) -- in place before the first frame
		end
	else
		buildInferno(state)
	end

	-- Snapshot initial transparencies, lights, and emitters for smooth pulse & dissolve outro
	for _, desc in state.folder:GetDescendants() do
		if desc:IsA("BasePart") then
			state.baseTransp[desc] = desc.Transparency
		elseif desc:IsA("ParticleEmitter") then
			table.insert(state.emitters, desc)
		end
	end
	for _, inst in state.extras do
		if inst:IsA("PointLight") then
			state.baseLight[inst] = inst.Brightness
		end
	end
	if not loop then
		loop = RunService.RenderStepped:Connect(step)
	end
	state.died = humanoid.Died:Once(function()
		remove(character)
	end)
end

function InfernoAscension.deactivate(character: Model)
	remove(character)
end

-- Wing flare (dash, jump, MeleeHit4, roar); `strength` 0.5 small .. 1.5 huge
function InfernoAscension.flare(character: Model, strength: number)
	local state = states[character]
	if state then
		state.flare = math.clamp(math.max(state.flare, strength), 0, 1.5)
	end
end

-- A dash keeps the scarf trailing a little after the speed drops
function InfernoAscension.dash(character: Model, seconds: number)
	local state = states[character]
	if state then
		state.dashUntil = os.clock() + seconds
		InfernoAscension.flare(character, 1.2)
	end
end

local function unwatch(character: Model)
	local list = watched[character]
	if list then
		for _, c in list do
			c:Disconnect()
		end
	end
	watched[character] = nil
	remove(character)
end

local function sync(character: Model)
	local until_ = character:GetAttribute(AWAKENED_UNTIL)
	if type(until_) ~= "number" then
		return
	end
	local remaining = until_ - workspace:GetServerTimeNow()
	local early = remaining - WORN_SECONDS
	if early > 0.05 then
		-- still gathering: the change belongs to the release, on this screen as on the fighter's own
		task.delay(early, function()
			if watched[character] and character:GetAttribute(AWAKENED_UNTIL) == until_ then
				sync(character)
			end
		end)
	elseif remaining > 0.5 then
		InfernoAscension.activate(character, remaining)
	end
end

local function watch(character: Model)
	unwatch(character)
	watched[character] = {
		character:GetAttributeChangedSignal(AWAKENED_UNTIL):Connect(function()
			sync(character)
		end),
		character.AncestryChanged:Connect(function()
			if not character:IsDescendantOf(game) then
				unwatch(character)
			end
		end),
	}
	sync(character)
end

function InfernoAscension.start()
	if stopWatching == nil then
		stopWatching = CharacterWatch.start(function(_, character)
			watch(character)
		end)
	end
end

function InfernoAscension.clearAll()
	if stopWatching then
		stopWatching()
		stopWatching = nil
	end
	for character in watched do
		unwatch(character)
	end
	for character in states do
		remove(character)
	end
end

return InfernoAscension
