--!strict
--[[
	Passive idle aura on every fighter, by level tier (SpawnDropRules.auraTier, colours from the class):
	  Lv 1-99    Burst   a few soft wisps curling off the shoulders
	  Lv 100-249 Vortex  rising embers
	  Lv 250+    Boss    embers, two slim translucent orbital rings (outlines, never discs) drifting round the shoulders and feet and a faint pressure
	                     shimmer (a pulsing outline)
	It rebuilds when the player's level or class changes and is removed with the character. Only the rings
	need a per-frame update; one shared loop turns them, for at most RING_LIMIT fighters.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local FxTint = require("./FxTint")

local IdleAura = {}

local RING_LIMIT = 12
local RING_SEGMENTS = 18

-- A thin, see-through orbital ring: a hidden anchor welded to the root, with a polygon of slim glowing
-- Beams between attachments. It is a ring OUTLINE (no disc), wider than the body and tilted, so it can
-- never cut through the head, face or torso.
type Ring = {
	weld: Weld,
	height: number,
	tiltX: number,
	tiltZ: number,
	spin: number,
	bobPhase: number,
}

type Aura = {
	folder: Folder,
	attachment: Attachment,
	rings: { Ring },
	shimmer: Highlight?,
	t0: number,
}

local connections: { RBXScriptConnection } = {}
local watched: { [Model]: { RBXScriptConnection } } = {}
local auras: { [Model]: Aura } = {}
local loop: RBXScriptConnection? = nil
local ringCount = 0

local function destroyAura(character: Model)
	local aura = auras[character]
	auras[character] = nil
	if aura then
		ringCount -= #aura.rings
		aura.folder:Destroy()
		aura.attachment:Destroy() -- takes its emitters with it
		if aura.shimmer then
			aura.shimmer:Destroy()
		end
	end
	if next(auras) == nil and loop then
		loop:Disconnect()
		loop = nil
	end
end

local function wisps(
	parent: Instance,
	color: Color3,
	rate: number,
	speed: number,
	size: number,
	life: number
)
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(color)
	e.Rate = rate
	e.Lifetime = NumberRange.new(life * 0.7, life)
	e.Speed = NumberRange.new(speed * 0.6, speed)
	e.EmissionDirection = Enum.NormalId.Top
	e.SpreadAngle = Vector2.new(30, 30)
	e.LightEmission = 0.9
	e.LightInfluence = 0
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size),
		NumberSequenceKeypoint.new(1, 0),
	})
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Parent = parent
end

local function ensureLoop()
	if loop then
		return
	end
	loop = RunService.RenderStepped:Connect(function()
		local now = os.clock()
		for _, aura in auras do
			local t = now - aura.t0
			for _, ring in aura.rings do
				-- gentle drift: a slow bob and a slow spin, the tilt rocking a few degrees
				local bob = math.sin(t * 1.1 + ring.bobPhase) * 0.18
				local rock = math.sin(t * 0.7 + ring.bobPhase) * math.rad(3)
				ring.weld.C0 = CFrame.new(0, ring.height + bob, 0)
					* CFrame.Angles(ring.tiltX + rock, t * ring.spin, ring.tiltZ - rock)
			end
			if aura.shimmer then
				aura.shimmer.OutlineTransparency = 0.86 + math.sin(t * 3) * 0.08
			end
		end
	end)
end

local function build(player: Player?, character: Model)
	destroyAura(character)
	local root = character:FindFirstChild("HumanoidRootPart")
	local torso = character:FindFirstChild("UpperTorso")
		or character:FindFirstChild("Torso")
		or root
	if not (root and root:IsA("BasePart") and torso and torso:IsA("BasePart")) then
		return
	end
	local tint = FxTint.forPlayer(player)
	local folder = Instance.new("Folder")
	folder.Name = "IdleAura"
	folder.Parent = character
	local a = Instance.new("Attachment")
	a.Name = "IdleAuraAttachment"
	a.Parent = torso
	local aura: Aura =
		{ folder = folder, attachment = a, rings = {}, shimmer = nil, t0 = os.clock() }

	if tint.tier == "Burst" then
		wisps(a, tint.glow, 4, 2.5, 0.6, 1.4)
	else
		wisps(a, tint.glow, 12, 5, 0.5, 1.6)
		wisps(a, tint.accent, 6, 8, 0.3, 1.2)
	end
	if tint.tier == "Boss" and ringCount + 2 <= RING_LIMIT then
		-- a shoulder-height halo and a lower ember ring round the feet, both well outside the body
		local specs = {
			{
				radius = 3.3,
				height = 0.9,
				tiltX = math.rad(13),
				tiltZ = math.rad(7),
				spin = 0.8,
				color = tint.glow,
			},
			{
				radius = 3.8,
				height = -2.1,
				tiltX = math.rad(-9),
				tiltZ = math.rad(-6),
				spin = -0.6,
				color = tint.accent,
			},
		}
		for i, spec in specs do
			local anchor = Instance.new("Part")
			anchor.Name = "AuraRing" .. i
			anchor.Transparency = 1
			anchor.Size = Vector3.new(0.2, 0.2, 0.2)
			anchor.CanCollide, anchor.CanQuery, anchor.CanTouch, anchor.CastShadow =
				false, false, false, false
			anchor.Massless = true
			anchor.Parent = folder
			local weld = Instance.new("Weld")
			weld.Part0 = root
			weld.Part1 = anchor
			weld.Parent = anchor
			local points: { Attachment } = {}
			for k = 0, RING_SEGMENTS - 1 do
				local angle = k / RING_SEGMENTS * math.pi * 2
				local point = Instance.new("Attachment")
				point.Position =
					Vector3.new(math.cos(angle) * spec.radius, 0, math.sin(angle) * spec.radius)
				point.Parent = anchor
				points[k + 1] = point
			end
			for k = 1, RING_SEGMENTS do
				local beam = Instance.new("Beam")
				beam.Attachment0 = points[k]
				beam.Attachment1 = points[k % RING_SEGMENTS + 1]
				beam.Color = ColorSequence.new(spec.color)
				beam.Width0, beam.Width1 = 0.07, 0.07
				beam.Transparency = NumberSequence.new(0.62)
				beam.LightEmission = 1
				beam.LightInfluence = 0
				beam.FaceCamera = true
				beam.Segments = 1
				beam.Parent = anchor
			end
			-- rising ember wisps shed from the ring
			local embers = Instance.new("ParticleEmitter")
			embers.Color = ColorSequence.new(spec.color, tint.core)
			embers.Rate = 5
			embers.Lifetime = NumberRange.new(1.2, 2)
			embers.Speed = NumberRange.new(0.8, 1.8)
			embers.EmissionDirection = Enum.NormalId.Top
			embers.SpreadAngle = Vector2.new(20, 20)
			embers.LightEmission = 1
			embers.LightInfluence = 0
			embers.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.22),
				NumberSequenceKeypoint.new(1, 0),
			})
			embers.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.35),
				NumberSequenceKeypoint.new(1, 1),
			})
			embers.Parent = points[1]
			table.insert(aura.rings, {
				weld = weld,
				height = spec.height,
				tiltX = spec.tiltX,
				tiltZ = spec.tiltZ,
				spin = spec.spin,
				bobPhase = i * 1.7,
			})
			ringCount += 1
		end
		local h = Instance.new("Highlight")
		h.Name = "PressureShimmer"
		h.FillTransparency = 1 -- no fill at all: the avatar stays fully readable
		h.FillColor = tint.glow
		h.OutlineColor = tint.glow
		h.OutlineTransparency = 0.85
		h.DepthMode = Enum.HighlightDepthMode.Occluded
		h.Adornee = character
		h.Parent = character
		aura.shimmer = h
	end
	auras[character] = aura
	ensureLoop()
end

local function unwatch(character: Model)
	local list = watched[character]
	if list then
		for _, c in list do
			c:Disconnect()
		end
	end
	watched[character] = nil
	destroyAura(character)
end

local function watch(player: Player, character: Model)
	unwatch(character)
	local function rebuild()
		task.defer(function()
			if character.Parent then
				build(player, character)
			end
		end)
	end
	watched[character] = {
		player:GetAttributeChangedSignal("PlayerLevel"):Connect(rebuild),
		player:GetAttributeChangedSignal("Level"):Connect(rebuild),
		player:GetAttributeChangedSignal("ClassId"):Connect(rebuild),
		character.AncestryChanged:Connect(function()
			if not character:IsDescendantOf(game) then
				unwatch(character)
			end
		end),
	}
	task.spawn(function()
		character:WaitForChild("HumanoidRootPart", 5)
		if character.Parent then
			build(player, character)
		end
	end)
end

function IdleAura.start()
	if #connections > 0 then
		return
	end
	local function hook(player: Player)
		if player.Character then
			watch(player, player.Character)
		end
		table.insert(
			connections,
			player.CharacterAdded:Connect(function(character)
				watch(player, character)
			end)
		)
	end
	for _, player in Players:GetPlayers() do
		hook(player)
	end
	table.insert(connections, Players.PlayerAdded:Connect(hook))
end

function IdleAura.clearAll()
	for _, c in connections do
		c:Disconnect()
	end
	table.clear(connections)
	for character in watched do
		unwatch(character)
	end
end

return IdleAura
