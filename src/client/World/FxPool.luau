--!strict
--[[
	Pooled one-shot effects: particle bursts and expanding rings. Nothing here is created per use once the pools
	are warm. All of it lives under one client-only folder inside the world, so it goes when the world goes.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ms = require(ReplicatedStorage.Shared.Ms)
local Quality = require("./Quality")

type Recipe = {
	texture: string,
	color: Color3,
	size: { number },
	alpha: { number },
	life: { number },
	speed: { number },
	spread: number,
	push: Vector3,
	drag: number,
	spin: number,
	glow: number,
}

export type RingSpec = {
	frame: CFrame, -- the ring lies in its XZ plane
	from: number,
	to: number,
	ms: number,
	width: number,
	height: number,
	color: Color3,
	alpha: number, -- transparency at birth
	neon: boolean?,
}

type Ring = { parts: { BasePart }, spec: RingSpec?, age: number }

local FxPool = {}

local SEGMENTS = 18
local MAX_RINGS = 10
local HOSTS = 4

local RECIPES: { [string]: Recipe } = {
	Dust = {
		texture = "smoke_main.dds",
		color = Color3.fromRGB(176, 162, 148),
		size = { 1.2, 3.6, 5 },
		alpha = { 0.35, 0.66, 1 },
		life = { 0.7, 1.4 },
		speed = { 7, 17 },
		spread = 180,
		push = Vector3.new(0, 1.5, 0),
		drag = 4,
		spin = 70,
		glow = 0,
	},
	Sparks = {
		texture = "sparkles_main.dds",
		color = Color3.fromRGB(255, 206, 128),
		size = { 0.4, 0.26, 0 },
		alpha = { 0, 0.05, 1 },
		life = { 0.25, 0.6 },
		speed = { 16, 34 },
		spread = 180,
		push = Vector3.new(0, -50, 0),
		drag = 2,
		spin = 200,
		glow = 1,
	},
	Leaves = {
		texture = "sparkles_main.dds",
		color = Color3.fromRGB(206, 90, 60),
		size = { 0.42, 0.4, 0.2 },
		alpha = { 0, 0.05, 1 },
		life = { 1.4, 3 },
		speed = { 6, 15 },
		spread = 110,
		push = Vector3.new(1.5, -5, 1),
		drag = 2.4,
		spin = 260,
		glow = 0,
	},
	-- leaves that let go in still air: they take their time
	Falling = {
		texture = "sparkles_main.dds",
		color = Color3.fromRGB(206, 120, 60),
		size = { 0.36, 0.36, 0.22 },
		alpha = { 0, 0.05, 1 },
		life = { 4, 7 },
		speed = { 0.5, 3 },
		spread = 180,
		push = Vector3.new(1.4, -1.6, 0.7),
		drag = 0.8,
		spin = 160,
		glow = 0,
	},
	-- what hangs over a place after a blow, by element (Vfx/Layers)
	Smoke = {
		texture = "smoke_main.dds",
		color = Color3.fromRGB(74, 62, 60),
		size = { 1, 3.4, 5.6 },
		alpha = { 0.6, 0.78, 1 },
		life = { 1.2, 2.6 },
		speed = { 1, 4 },
		spread = 40,
		push = Vector3.new(0.6, 3.2, 0.3),
		drag = 1.2,
		spin = 40,
		glow = 0,
	},
	Cinders = {
		texture = "fire_main.dds",
		color = Color3.fromRGB(255, 122, 44),
		size = { 0.3, 0.22, 0 },
		alpha = { 0, 0.1, 1 },
		life = { 1, 2.4 },
		speed = { 2, 9 },
		spread = 60,
		push = Vector3.new(0.8, 3, 0.4),
		drag = 1.4,
		spin = 160,
		glow = 1,
	},
	Mist = {
		texture = "smoke_main.dds",
		color = Color3.fromRGB(222, 238, 248),
		size = { 1.6, 4.4, 6.6 },
		alpha = { 0.72, 0.84, 1 },
		life = { 1.4, 2.8 },
		speed = { 1.5, 5 },
		spread = 180,
		push = Vector3.new(0, -0.9, 0), -- cold air is heavy: it lies on the ground
		drag = 2,
		spin = 20,
		glow = 0.1,
	},
	Static = {
		texture = "sparkles_main.dds",
		color = Color3.fromRGB(190, 214, 255),
		size = { 0.14, 0.3, 0 },
		alpha = { 0, 0.1, 1 },
		life = { 0.12, 0.34 },
		speed = { 10, 26 },
		spread = 180,
		push = Vector3.new(0, 4, 0),
		drag = 5,
		spin = 400,
		glow = 1,
	},
	GoldDust = {
		texture = "sparkles_main.dds",
		color = Color3.fromRGB(255, 222, 150),
		size = { 0.1, 0.22, 0 },
		alpha = { 0.4, 0.1, 1 },
		life = { 1.6, 3.4 },
		speed = { 0.6, 2.6 },
		spread = 70,
		push = Vector3.new(0, 1.3, 0),
		drag = 0.8,
		spin = 60,
		glow = 1,
	},
	Splash = {
		texture = "smoke_main.dds",
		color = Color3.fromRGB(226, 246, 250),
		size = { 0.5, 0.9, 0.2 },
		alpha = { 0.2, 0.35, 1 },
		life = { 0.35, 0.75 },
		speed = { 9, 20 },
		spread = 42,
		push = Vector3.new(0, -55, 0),
		drag = 0.4,
		spin = 60,
		glow = 0.15,
	},
	Embers = {
		texture = "fire_main.dds",
		color = Color3.fromRGB(255, 138, 60),
		size = { 0.9, 0.7, 0.1 },
		alpha = { 0.1, 0.25, 1 },
		life = { 0.6, 1.5 },
		speed = { 7, 19 },
		spread = 75,
		push = Vector3.new(0, 7, 0),
		drag = 2.5,
		spin = 120,
		glow = 0.95,
	},
	Wind = {
		texture = "smoke_main.dds",
		color = Color3.fromRGB(232, 242, 255),
		size = { 0.8, 2.3, 3 },
		alpha = { 0.5, 0.76, 1 },
		life = { 0.22, 0.5 },
		speed = { 14, 26 },
		spread = 180,
		push = Vector3.new(0, -8, 0),
		drag = 5,
		spin = 240,
		glow = 0.35,
	},
	Shimmer = {
		texture = "sparkles_main.dds",
		color = Color3.fromRGB(190, 230, 255),
		size = { 0.1, 0.5, 0 },
		alpha = { 0.3, 0, 1 },
		life = { 0.5, 1.2 },
		speed = { 1, 6 },
		spread = 180,
		push = Vector3.new(0, 6, 0),
		drag = 1,
		spin = 120,
		glow = 1,
	},
	Blast = {
		texture = "explosion01_core_main.dds",
		color = Color3.fromRGB(255, 238, 214),
		size = { 2, 7, 9 },
		alpha = { 0.25, 0.6, 1 },
		life = { 0.18, 0.32 },
		speed = { 0, 2 },
		spread = 180,
		push = Vector3.zero,
		drag = 0,
		spin = 60,
		glow = 0.7,
	},
}

local folder: Folder? = nil
local host: Part
local emitters: { [string]: { ParticleEmitter } } = {}
local turns: { [string]: number } = {}
local rings: { Ring } = {}

local function plain(name: string): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	return part
end
FxPool.plain = plain

local function curve(values: { number }): NumberSequence
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, values[1]),
		NumberSequenceKeypoint.new(0.4, values[2]),
		NumberSequenceKeypoint.new(1, values[3]),
	})
end

local kinds: { string } = {}
for kind in RECIPES do
	table.insert(kinds, kind)
end
table.sort(kinds)
FxPool.KINDS = table.freeze(kinds)

function FxPool.start(world: Instance): Folder
	-- a world that stood here before took its emitters and rings with it
	table.clear(emitters)
	table.clear(turns)
	table.clear(rings)
	local made = Instance.new("Folder")
	made.Name = "ClientEffects"
	made.Parent = world
	folder = made
	host = plain("EffectHost")
	host.Transparency = 1
	host.Size = Vector3.new(1, 1, 1)
	host.CFrame = CFrame.new()
	host.Parent = made
	return made
end

local function emitterFor(kind: string): ParticleEmitter
	local pool = emitters[kind]
	if pool == nil then
		pool = {}
		emitters[kind] = pool
		local recipe = RECIPES[kind]
		for _ = 1, HOSTS do
			local attachment = Instance.new("Attachment")
			attachment.Name = kind
			attachment.Parent = host
			local emitter = Instance.new("ParticleEmitter")
			emitter.Texture = "rbxasset://textures/particles/" .. recipe.texture
			emitter.Size = curve(recipe.size)
			emitter.Transparency = curve(recipe.alpha)
			emitter.Lifetime = NumberRange.new(recipe.life[1], recipe.life[2])
			emitter.Speed = NumberRange.new(recipe.speed[1], recipe.speed[2])
			emitter.SpreadAngle = Vector2.new(recipe.spread, recipe.spread)
			emitter.Acceleration = recipe.push
			emitter.Drag = recipe.drag
			emitter.RotSpeed = NumberRange.new(-recipe.spin, recipe.spin)
			emitter.Rotation = NumberRange.new(0, 360)
			emitter.LightEmission = recipe.glow
			emitter.LightInfluence = 1 - recipe.glow
			emitter.Rate = 0
			emitter.Enabled = false
			emitter.Parent = attachment
			table.insert(pool, emitter)
		end
	end
	local turn = (turns[kind] or 0) % HOSTS + 1
	turns[kind] = turn
	return pool[turn]
end

-- Throw `wanted` particles (scaled by the preset) out of a point, along `up`.
function FxPool.burst(kind: string, at: Vector3, wanted: number, color: Color3?, up: Vector3?)
	if folder == nil or folder.Parent == nil then
		return -- no world: effects of a fight may come before it stands, or after it is gone
	end
	local emitter = emitterFor(kind)
	local attachment = emitter.Parent :: Attachment
	local axis = up or Vector3.yAxis
	local side = if math.abs(axis.Unit.X) > 0.9 then Vector3.zAxis else Vector3.xAxis
	-- particles leave along the attachment's +Y
	attachment.WorldCFrame =
		CFrame.fromMatrix(at, side:Cross(axis).Unit:Cross(axis).Unit * -1, axis.Unit)
	emitter.Color = ColorSequence.new(color or RECIPES[kind].color)
	emitter:Emit(Quality.count(wanted))
end

function FxPool.ring(spec: RingSpec)
	local chosen: Ring? = nil
	local oldest: Ring? = nil
	for _, ring in rings do
		if ring.spec == nil then
			chosen = ring
			break
		end
		if oldest == nil or ring.age > (oldest :: Ring).age then
			oldest = ring
		end
	end
	if chosen == nil and #rings < MAX_RINGS then
		local parts: { BasePart } = {}
		for _ = 1, SEGMENTS do
			local part = plain("RingArc")
			part.Transparency = 1
			part.Parent = folder
			table.insert(parts, part)
		end
		chosen = { parts = parts, spec = nil, age = 0 }
		table.insert(rings, chosen :: Ring)
	end
	local ring = chosen or oldest :: Ring
	ring.spec = spec
	ring.age = 0
	for _, part in ring.parts do
		part.Material = if spec.neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
		part.Color = spec.color
	end
end

function FxPool.step(dt: number)
	for _, ring in rings do
		local spec = ring.spec
		if spec then
			ring.age += dt
			local t = ring.age / Ms.seconds(spec.ms)
			if t >= 1 then
				ring.spec = nil
				for _, part in ring.parts do
					part.Transparency = 1
				end
			else
				local eased = 1 - (1 - t) ^ 3
				local radius = spec.from + (spec.to - spec.from) * eased
				local long = 2 * radius * math.tan(math.pi / SEGMENTS) * 1.03
				local size = Vector3.new(
					spec.width * (1 - 0.6 * t),
					spec.height * (1 - 0.7 * t) + 0.02,
					long
				)
				local alpha = spec.alpha + (1 - spec.alpha) * t * t
				local frames = table.create(SEGMENTS)
				for i, part in ring.parts do
					frames[i] = spec.frame
						* CFrame.Angles(0, i / SEGMENTS * math.pi * 2, 0)
						* CFrame.new(radius, 0, 0)
					part.Size = size
					part.Transparency = alpha
				end
				workspace:BulkMoveTo(ring.parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
			end
		end
	end
end

return FxPool
