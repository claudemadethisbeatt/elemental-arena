--!strict
--[[
	The drop-in blast as everyone sees it. The server (DropBlastService) bumps DropBlastSeq on the dropper's
	character after it has resolved the blast; this module reacts on every client:
	  everyone  1-3 expanding shock rings, radial sparks, a light flash and a vertical energy/ember column
	            (14 studs at Lv 1, 120 at Lv 250), and on the ground a scorch
	            mark that glows then fades, a main crack plus branching cracks, and chunks of the arena floor
	            thrown outward (colour and material copied from the ground). All sizes and counts come from
	            DropBlastRules.impactProfile(level): a Lv 1 tremor, a Lv 100 slam, a Lv 250 earthquake with a
	            rolling aftershock. Capped (8 scorch marks, 36 live chunks), all on timers
	  you / near you  a FOV snap and a rolling camera rumble that fades with distance (25 studs at Lv 1 up
	            to 125 at Lv 250); each pulse skips a scripted camera (the Awakening cutscene)
	Parts are destroyed by their own timers; connections and pending pulses are released by clearAll() and
	when a character leaves.
]]

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local DropBlastRules = require(ReplicatedStorage.Shared.DropBlastRules)
local PlayerLevel = require(ReplicatedStorage.Shared.PlayerLevel)

local CameraFx = require("./CameraFx")
local Chunks = require("./Chunks")
local FxTint = require("./FxTint")
local GroundFx = require("./GroundFx")
local InfernoVfx = require("./InfernoVfx")
local SfxController = require("../Audio/SfxController")

local DropBlastFx = {}

local connections: { RBXScriptConnection } = {}
local watched: { [Model]: RBXScriptConnection } = {}
local handled: { [Model]: number } = {}
local predictedAt = -math.huge
local generation = 0 -- bumped by clearAll so pulses scheduled before it never fire

local function ring(
	position: Vector3,
	color: Color3,
	diameter: number,
	seconds: number,
	delay: number
)
	task.delay(delay, function()
		local r = Instance.new("Part")
		r.Name = "DropBlastRing"
		r.Anchored, r.CanCollide, r.CanQuery, r.CanTouch, r.CastShadow =
			true, false, false, false, false
		r.Shape = Enum.PartType.Cylinder
		r.Material = Enum.Material.Neon
		r.Color = color
		r.Transparency = 0.15
		r.Size = Vector3.new(0.4, 2, 2)
		r.CFrame = CFrame.new(position + Vector3.new(0, 0.5, 0)) * CFrame.Angles(0, 0, math.rad(90))
		r.Parent = workspace
		TweenService
			:Create(r, TweenInfo.new(seconds, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
				Size = Vector3.new(0.12, diameter, diameter),
				Transparency = 1,
			})
			:Play()
		Debris:AddItem(r, seconds + 0.1)
	end)
end

local MAX_SCORCH = 8
local MAX_DEBRIS_ALIVE = 36
local DEBRIS_SECONDS = 1.9
local SCORCH_HOLD_SECONDS = 3
local SCORCH_FADE_SECONDS = 5

local scorchMarks: { Part } = {}
local debrisAlive = 0

-- The ground under the blast: its colour and material, so debris and dust match the arena floor.
local function groundLook(point: Vector3): (Color3, Enum.Material)
	local params = RaycastParams.new()
	params.RespectCanCollide = true
	local hit = workspace:Raycast(point + Vector3.new(0, 4, 0), Vector3.new(0, -10, 0), params)
	if hit then
		if hit.Instance:IsA("BasePart") and hit.Instance ~= workspace.Terrain then
			return hit.Instance.Color, hit.Instance.Material
		end
		if hit.Material ~= Enum.Material.Water and hit.Material ~= Enum.Material.Air then
			return workspace.Terrain:GetMaterialColor(hit.Material), hit.Material
		end
	end
	return Color3.fromRGB(110, 100, 92), Enum.Material.Slate
end

-- A scorched disc that glows, then cools, then fades; the oldest marks are removed past MAX_SCORCH
local function scorch(ground: Vector3, diameter: number, glow: Color3)
	while #scorchMarks >= MAX_SCORCH do
		local oldest = table.remove(scorchMarks, 1)
		if oldest then
			oldest:Destroy()
		end
	end
	local mark = Instance.new("Part")
	mark.Name = "DropBlastScorch"
	mark.Anchored, mark.CanCollide, mark.CanQuery, mark.CanTouch, mark.CastShadow =
		true, false, false, false, false
	mark.Shape = Enum.PartType.Cylinder
	mark.Material = Enum.Material.SmoothPlastic
	mark.Color = Color3.fromRGB(22, 10, 8)
	mark.Transparency = 0.2
	mark.Size = Vector3.new(0.12, diameter * 0.4, diameter * 0.4)
	mark.CFrame = CFrame.new(ground + Vector3.new(0, 0.07, 0)) * CFrame.Angles(0, 0, math.rad(90))
	mark.Parent = workspace
	table.insert(scorchMarks, mark)

	local core = Instance.new("Part")
	core.Name = "DropBlastScorchGlow"
	core.Anchored, core.CanCollide, core.CanQuery, core.CanTouch, core.CastShadow =
		true, false, false, false, false
	core.Shape = Enum.PartType.Cylinder
	core.Material = Enum.Material.Neon
	core.Color = glow
	core.Transparency = 0.35
	core.Size = Vector3.new(0.1, diameter * 0.3, diameter * 0.3)
	core.CFrame = CFrame.new(ground + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.rad(90))
	core.Parent = mark

	TweenService:Create(
		mark,
		TweenInfo.new(0.35, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
		{ Size = Vector3.new(0.12, diameter, diameter) }
	):Play()
	TweenService:Create(
		core,
		TweenInfo.new(0.35, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
		{ Size = Vector3.new(0.1, diameter * 0.7, diameter * 0.7) }
	):Play()
	-- the glow cools first, then the whole mark fades; Debris removes it even if a tween never finishes
	TweenService:Create(
		core,
		TweenInfo.new(SCORCH_HOLD_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ Transparency = 1 }
	):Play()
	task.delay(SCORCH_HOLD_SECONDS, function()
		if mark.Parent then
			TweenService:Create(
				mark,
				TweenInfo.new(SCORCH_FADE_SECONDS, Enum.EasingStyle.Linear),
				{ Transparency = 1 }
			):Play()
		end
	end)
	Debris:AddItem(mark, SCORCH_HOLD_SECONDS + SCORCH_FADE_SECONDS + 0.5)
	task.delay(SCORCH_HOLD_SECONDS + SCORCH_FADE_SECONDS + 0.6, function()
		local at = table.find(scorchMarks, mark)
		if at then
			table.remove(scorchMarks, at)
		end
	end)
end

-- Chunks of the arena floor thrown outward and up; they never collide, fade, and die on a timer
local function debrisBurst(
	ground: Vector3,
	chunks: number,
	reach: number,
	color: Color3,
	material: Enum.Material
)
	local count = math.min(chunks, MAX_DEBRIS_ALIVE - debrisAlive)
	if count <= 0 then
		return
	end
	debrisAlive += count
	task.delay(DEBRIS_SECONDS + 0.2, function()
		debrisAlive = math.max(0, debrisAlive - count)
	end)
	local rng = Random.new()
	for i = 1, count do
		local angle = (i / count) * math.pi * 2 + rng:NextNumber(-0.2, 0.2)
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local chunk = Instance.new("Part")
		chunk.Name = "DropBlastDebris"
		chunk.Anchored = false
		chunk.CanCollide, chunk.CanQuery, chunk.CanTouch, chunk.CastShadow =
			false, false, false, false
		chunk.Material = material
		chunk.Color = color
		local girth = 0.8 + 0.2 * reach -- bigger slabs when the slam is bigger
		chunk.Size = Vector3.new(
			rng:NextNumber(0.5, 1.4) * girth,
			rng:NextNumber(0.4, 1) * girth,
			rng:NextNumber(0.5, 1.4) * girth
		)
		chunk.CFrame = CFrame.new(ground + out * rng:NextNumber(2, 4) + Vector3.new(0, 0.8, 0))
			* CFrame.Angles(rng:NextNumber(0, 6), rng:NextNumber(0, 6), 0)
		chunk.Parent = workspace
		Chunks.fling(
			chunk,
			out * rng:NextNumber(26, 48) * reach
				+ Vector3.new(0, rng:NextNumber(30, 56) * (0.7 + 0.3 * reach), 0),
			Vector3.new(rng:NextNumber(-12, 12), rng:NextNumber(-12, 12), rng:NextNumber(-12, 12)),
			ground.Y
		)
		TweenService:Create(
			chunk,
			TweenInfo.new(DEBRIS_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Transparency = 1 }
		):Play()
		Debris:AddItem(chunk, DEBRIS_SECONDS + 0.1)
	end
end

local MAX_PILLARS = 3
local pillars: { Part } = {}

-- A vertical column of energy and rising embers from the landing point: a bright neon shaft with a white-hot
-- core that stretches up, thins out and fades, with sparks climbing it. Height, width and life come from the
-- level (a stub at Lv 1, towering at Lv 250); `scale` shrinks it for the aftershock. Capped and on timers.
local function pillar(
	base: Vector3,
	profile: DropBlastRules.ImpactProfile,
	glow: Color3,
	scale: number
)
	while #pillars >= MAX_PILLARS do
		local oldest = table.remove(pillars, 1)
		if oldest then
			oldest:Destroy()
		end
	end
	local height = profile.pillarHeight * scale
	local width = profile.pillarWidth * scale
	local seconds = profile.pillarSeconds

	local function shaft(name: string, color: Color3, girth: number, transparency: number): Part
		local part = Instance.new("Part")
		part.Name = name
		part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow =
			true, false, false, false, false
		part.Shape = Enum.PartType.Cylinder
		part.Material = Enum.Material.Neon
		part.Color = color
		part.Transparency = transparency
		part.Size = Vector3.new(height * 0.35, girth, girth)
		part.CFrame = CFrame.new(base + Vector3.new(0, height * 0.175, 0))
			* CFrame.Angles(0, 0, math.rad(90))
		part.Parent = workspace
		return part
	end
	local column = shaft("DropBlastPillar", glow, width, 0.3)
	local core = shaft("DropBlastPillarCore", Color3.fromRGB(255, 244, 214), width * 0.45, 0.1)
	core.Parent = column -- one Destroy removes both
	table.insert(pillars, column)

	-- shoots up to full height fast, then thins out and fades
	local rise = TweenInfo.new(seconds * 0.35, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
	local fade = TweenInfo.new(seconds * 0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	for _, part in { column, core } do
		TweenService:Create(part, rise, {
			Size = Vector3.new(height, part.Size.Y, part.Size.Z),
			CFrame = CFrame.new(base + Vector3.new(0, height / 2, 0))
				* CFrame.Angles(0, 0, math.rad(90)),
		}):Play()
		task.delay(seconds * 0.35, function()
			if part.Parent then
				TweenService:Create(part, fade, {
					Size = Vector3.new(height, part.Size.Y * 0.2, part.Size.Z * 0.2),
					Transparency = 1,
				}):Play()
			end
		end)
	end

	local anchor = Instance.new("Part")
	anchor.Name = "DropBlastPillarEmbers"
	anchor.Anchored, anchor.CanCollide, anchor.CanQuery, anchor.CanTouch, anchor.CastShadow =
		true, false, false, false, false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.Position = base + Vector3.new(0, 1, 0)
	anchor.Parent = workspace
	local embers = Instance.new("ParticleEmitter")
	embers.Color = ColorSequence.new(Color3.fromRGB(255, 226, 150), glow)
	embers.Rate = 0
	embers.Lifetime = NumberRange.new(seconds * 0.8, seconds * 1.3)
	embers.Speed = NumberRange.new(height / seconds * 0.5, height / seconds * 1.1)
	embers.EmissionDirection = Enum.NormalId.Top
	embers.SpreadAngle = Vector2.new(5, 5)
	embers.Shape = Enum.ParticleEmitterShape.Cylinder
	embers.LightEmission = 1
	embers.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, math.clamp(width * 0.12, 0.4, 1.6)),
		NumberSequenceKeypoint.new(1, 0),
	})
	embers.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	embers.Parent = anchor
	embers:Emit(math.floor(18 + height * 0.7))

	Debris:AddItem(column, seconds + 0.3)
	Debris:AddItem(anchor, seconds * 1.3 + 0.3)
	task.delay(seconds + 0.4, function()
		local at = table.find(pillars, column)
		if at then
			table.remove(pillars, at)
		end
	end)
end

-- Radial sparks and a short light flash at the blast
local function emberSpray(
	origin: Vector3,
	radius: number,
	glow: Color3,
	count: number,
	brightness: number
)
	local anchor = Instance.new("Part")
	anchor.Name = "DropBlastEmbers"
	anchor.Anchored, anchor.CanCollide, anchor.CanQuery, anchor.CanTouch, anchor.CastShadow =
		true, false, false, false, false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.Position = origin + Vector3.new(0, 1.2, 0)
	anchor.Parent = workspace
	local sparks = Instance.new("ParticleEmitter")
	sparks.Color = ColorSequence.new(Color3.fromRGB(255, 226, 150), glow)
	sparks.Rate = 0
	sparks.Lifetime = NumberRange.new(0.6, 1.3)
	sparks.Speed = NumberRange.new(radius * 1.4, radius * 3)
	sparks.SpreadAngle = Vector2.new(70, 70)
	sparks.EmissionDirection = Enum.NormalId.Top
	sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.7),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparks.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	sparks.LightEmission = 1
	sparks.Acceleration = Vector3.new(0, -45, 0)
	sparks.Parent = anchor
	sparks:Emit(count)
	local flash = Instance.new("PointLight")
	flash.Color = glow
	flash.Range = radius * 1.6
	flash.Brightness = brightness
	flash.Parent = anchor
	TweenService:Create(flash, TweenInfo.new(0.4), { Brightness = 0 }):Play()
	Debris:AddItem(anchor, 1.6)
end

-- Camera feel: a FOV snap, then a rolling rumble of pulses that fades with time and with distance from the
-- landing. Each pulse re-checks the camera, so a scripted one (the Awakening cutscene) is never touched.
local function cameraFeel(position: Vector3, profile: DropBlastRules.ImpactProfile, token: number)
	local pulses = math.max(1, math.ceil(profile.shakeSeconds / DropBlastRules.ROLL_PULSE_SECONDS))
	local function pulse(i: number)
		if token ~= generation then
			return
		end
		local camera = workspace.CurrentCamera
		if not camera or camera.CameraType == Enum.CameraType.Scriptable then
			return
		end
		local strength = DropBlastRules.shakeStrength(
			profile,
			(camera.CFrame.Position - position).Magnitude
		) * (1 - i / pulses)
		if strength > 0.02 then
			if i == 0 then
				CameraFx.impact(profile.fovKick * strength / profile.shakeIntensity)
			end
			CameraFx.shake(strength, 0.7)
		end
	end
	pulse(0) -- the first hit lands on the same frame as the rings, not one frame later
	for i = 1, pulses - 1 do
		task.delay(i * DropBlastRules.ROLL_PULSE_SECONDS, function()
			pulse(i)
		end)
	end
end

-- Lv 250: a second, rolling pulse shortly after the landing
local function aftershock(
	ground: Vector3,
	radius: number,
	profile: DropBlastRules.ImpactProfile,
	glow: Color3,
	token: number
)
	task.delay(profile.aftershockDelay, function()
		if token ~= generation then
			return
		end
		ring(ground, Color3.fromRGB(215, 38, 61), radius * profile.ringScale * 1.15, 0.9, 0)
		GroundFx.crack(ground, profile.crackScale * 0.8, glow)
		emberSpray(ground, radius, glow, math.floor(profile.sparks * 0.4 * profile.aftershock), 0)
		pillar(ground, profile, glow, 0.6 * profile.aftershock)
		local camera = workspace.CurrentCamera
		if camera and camera.CameraType ~= Enum.CameraType.Scriptable then
			local strength = DropBlastRules.shakeStrength(
				profile,
				(camera.CFrame.Position - ground).Magnitude
			) * 0.9 * profile.aftershock
			if strength > 0.02 then
				CameraFx.shake(strength, 0.9)
			end
		end
	end)
end

local RING_COLORS =
	{ Color3.fromRGB(255, 120, 40), Color3.fromRGB(255, 214, 120), Color3.new(1, 1, 1) }

local function play(player: Player?, character: Model, level: unknown, blastRadius: unknown)
	local root = character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return
	end
	local radius = if type(blastRadius) == "number" and blastRadius == blastRadius
		then math.clamp(blastRadius, 4, 60)
		else 16
	-- how big it all is comes from the dropper's level, from a Lv 1 tremor to a Lv 250 earthquake
	local profile = DropBlastRules.impactProfile(level)
	local tint = FxTint.forPlayer(player)
	local ground = GroundFx.groundPoint(root.Position)
	SfxController.playAtPosition("SkyDropImpact", ground)
	-- a blast in mid-dive has no floor to scar: the rings and sparks burst around the diver instead
	local airborne = root.Position.Y - ground.Y > 10
	local origin = if airborne then root.Position else ground
	local token = generation

	for i = 1, profile.rings do
		local color = if i == 1 then tint.glow else RING_COLORS[i]
		ring(
			origin,
			color,
			radius * profile.ringScale * (1 - 0.28 * (i - 1)),
			0.45 + 0.1 * i,
			(i - 1) * 0.03
		)
	end
	emberSpray(origin, radius, tint.glow, profile.sparks, profile.flash)
	if profile.rings >= 2 then
		InfernoVfx.playEmberBurst(CFrame.new(origin + Vector3.new(0, 1.5, 0)), radius, character)
	end

	if not airborne then
		local color, material = groundLook(ground)
		scorch(ground, radius * profile.scorchScale, tint.glow)
		GroundFx.crack(ground, profile.crackScale, tint.glow)
		for _ = 1, profile.branches do
			GroundFx.crack(ground, profile.crackScale * 0.6, Color3.fromRGB(255, 190, 90))
		end
		debrisBurst(ground, profile.chunks, profile.debrisReach, color, material)
		pillar(ground, profile, tint.glow, 1)
		if profile.aftershock > 0 then
			aftershock(ground, radius, profile, tint.glow, token)
		end
	end

	cameraFeel(root.Position, profile, token)
end

local function react(player: Player?, character: Model)
	local seq = character:GetAttribute("DropBlastSeq")
	if type(seq) ~= "number" or handled[character] == seq then
		return
	end
	handled[character] = seq
	-- your own blast already played the moment you clicked (predictLocal); the server's echo is skipped
	if player == Players.LocalPlayer and os.clock() - predictedAt < 2 then
		predictedAt = -math.huge
		return
	end
	play(
		player,
		character,
		character:GetAttribute("DropBlastLevel"),
		character:GetAttribute("DropBlastRadius")
	)
end

-- Client-side prediction for your own blast: play it at the click with the same level math the server uses,
-- instead of after the round trip. The server still decides damage and who gets knocked back.
function DropBlastFx.predictLocal()
	local player = Players.LocalPlayer
	local character = player.Character
	if not character then
		return
	end
	predictedAt = os.clock()
	local level = PlayerLevel.get(player)
	play(player, character, level, DropBlastRules.radius(level))
end

local function unwatch(character: Model)
	local conn = watched[character]
	if conn then
		conn:Disconnect()
		watched[character] = nil
	end
	handled[character] = nil
end

local function watch(player: Player?, character: Model)
	unwatch(character)
	-- a blast that happened before we joined is not replayed
	local current = character:GetAttribute("DropBlastSeq")
	if type(current) == "number" then
		handled[character] = current
	end
	watched[character] = character:GetAttributeChangedSignal("DropBlastSeq"):Connect(function()
		react(player, character)
	end)
	character.AncestryChanged:Once(function()
		if not character:IsDescendantOf(game) then
			unwatch(character)
		end
	end)
end

function DropBlastFx.start()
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

function DropBlastFx.clearAll()
	generation += 1
	Chunks.clearAll()
	for _, conn in connections do
		conn:Disconnect()
	end
	table.clear(connections)
	for character in watched do
		unwatch(character)
	end
end

return DropBlastFx
