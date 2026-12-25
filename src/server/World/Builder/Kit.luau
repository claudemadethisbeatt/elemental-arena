--!strict
--[[
	The building kit every other builder module uses: one way to make a part, with collision hygiene, weathering
	and the map's origin handled here and nowhere else.

	Coordinates are map space (WorldShape's); `Kit.begin` sets where that space sits in the world. Inside `Kit.within` they
	are those of a realm's own drawing (Shared/World/Realms), and all that is made or asked there is where the realm stands. A decorative
	part (`solid = false`) never collides, is never touched and never found by a raycast, so detail cannot catch
	a fighter, a dash sweep or the drop-in.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Realms = require(ReplicatedStorage.Shared.World.Realms)
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)
local WorldShape = require(ReplicatedStorage.Shared.World.WorldShape)

export type Skin = { material: Enum.Material, color: Color3, vary: number? }

export type Options = {
	solid: boolean?, -- default true
	shadow: boolean?, -- default: same as solid
	transparency: number?,
	reflectance: number?,
	shape: Enum.PartType?,
}

export type RingSpec = {
	x: number,
	z: number,
	radius: number, -- to the middle of the band
	depth: number, -- of the band, across the radius
	top: number,
	height: number,
	segments: number, -- even, so neighbours alternate all the way round
	skip: ((degrees: number, index: number) -> boolean)?,
	rise: ((degrees: number, index: number) -> number)?, -- extra height per segment
	tilt: number?, -- degrees, outward lean
	overlap: number?,
	step: number?, -- height difference between neighbours, so their tops never share a plane
}

local Kit = {}

-- The shadow of anything shorter than this is lost under it, and costs as much as a wall's.
Kit.SHADOW_LEAST = 2.65
-- Between the tops of two stones that overlap in a ring, and between those of two rings that touch at their corners: what
-- Separate would ask for, given here so that paving is level by plan and not by repair.
Kit.STEP = 0.06
Kit.BAND = 0.12

local origin = CFrame.new()
local shift = Vector3.zero -- from the drawing now built from to the map
local rng = Random.new(7)
local count = 0

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local M = Enum.Material

local function finish(material: Enum.Material, color: Color3, vary: number?): Skin
	return { material = material, color = color, vary = vary }
end

local SKIN = {
	stone = finish(M.Limestone, rgb(158, 150, 140), 0.06),
	stoneLight = finish(M.Limestone, rgb(188, 180, 166), 0.05),
	stoneDark = finish(M.Slate, rgb(88, 88, 100), 0.07),
	flag = finish(M.Slate, rgb(122, 119, 124), 0.09),
	flagWarm = finish(M.Slate, rgb(140, 130, 120), 0.08),
	granite = finish(M.Granite, rgb(112, 110, 118), 0.05),
	grout = finish(M.Slate, rgb(52, 52, 60)),
	basalt = finish(M.Basalt, rgb(98, 88, 94), 0.09),
	basaltLight = finish(M.Basalt, rgb(138, 122, 118), 0.07),
	obsidian = finish(M.Slate, rgb(52, 46, 60), 0.05),
	iron = finish(M.CorrodedMetal, rgb(98, 74, 62), 0.06),
	ironDark = finish(M.Metal, rgb(52, 48, 54), 0.05),
	bronze = finish(M.Metal, rgb(168, 126, 68), 0.04),
	wood = finish(M.WoodPlanks, rgb(116, 78, 54), 0.07),
	woodDark = finish(M.Wood, rgb(66, 44, 38), 0.06),
	lacquer = finish(M.Wood, rgb(158, 50, 38), 0.05),
	lacquerDark = finish(M.Wood, rgb(108, 34, 32), 0.05),
	bark = finish(M.Wood, rgb(78, 58, 50), 0.08),
	barkPale = finish(M.Wood, rgb(124, 108, 96), 0.07),
	roof = finish(M.Slate, rgb(48, 56, 72), 0.05),
	roofTeal = finish(M.Slate, rgb(38, 78, 82), 0.05),
	plaster = finish(M.Plaster, rgb(206, 196, 178), 0.03),
	rope = finish(M.Fabric, rgb(196, 172, 128), 0.03),
	paper = finish(M.Fabric, rgb(238, 232, 216)),
	moss = finish(M.LeafyGrass, rgb(84, 104, 54), 0.1),
	ash = finish(M.Sand, rgb(96, 90, 92), 0.06),
	ashStone = finish(M.Limestone, rgb(136, 126, 120), 0.08),
	ashDark = finish(M.Slate, rgb(78, 72, 76), 0.07),
	root = finish(M.Wood, rgb(70, 52, 44), 0.08),
	rock = finish(M.Rock, rgb(104, 100, 108), 0.07),
	ice = finish(M.Ice, rgb(168, 204, 222), 0.05),
	iceDeep = finish(M.Glacier, rgb(116, 164, 196), 0.06),
	snow = finish(M.Snow, rgb(228, 234, 244), 0.02),
	sandstone = finish(M.Sandstone, rgb(188, 146, 100), 0.06),
	sandstoneDark = finish(M.Sandstone, rgb(138, 100, 70), 0.06),
	sandstoneLight = finish(M.Sandstone, rgb(214, 178, 130), 0.05),
	verdigris = finish(M.CorrodedMetal, rgb(92, 130, 112), 0.06),
	mud = finish(M.Mud, rgb(76, 64, 54), 0.06),
	fungus = finish(M.Sand, rgb(172, 132, 104), 0.06),
	fungusPale = finish(M.Sand, rgb(214, 200, 176), 0.04),
	crystal = finish(M.Glass, rgb(150, 120, 214), 0.1),
	frostGlow = finish(M.Neon, rgb(150, 214, 255)),
	fenGlow = finish(M.Neon, rgb(176, 226, 118)),
	sunGlow = finish(M.Neon, rgb(255, 196, 92)),
	rootGlow = finish(M.Neon, rgb(172, 128, 255)),
	water = finish(M.Glass, rgb(146, 214, 214)),
	foam = finish(M.Snow, rgb(226, 246, 246)),
	lava = finish(M.CrackedLava, rgb(206, 82, 36)),
	warmGlow = finish(M.Neon, rgb(255, 178, 96)),
	emberGlow = finish(M.Neon, rgb(255, 104, 38)),
	spiritGlow = finish(M.Neon, rgb(88, 224, 214)),
	windGlow = finish(M.Neon, rgb(168, 206, 255)),
	ashGlow = finish(M.Neon, rgb(224, 74, 58)),
	goldGlow = finish(M.Neon, rgb(255, 214, 128)),
}
Kit.SKIN = SKIN

function Kit.cloth(color: Color3): Skin
	return { material = M.Fabric, color = color, vary = 0.04 }
end

function Kit.begin(at: Vector3)
	origin = CFrame.new(at)
	shift = Vector3.zero
	rng = Random.new(7)
	count = 0
end

-- Runs `work` in a realm's own drawing: it writes and asks for places as they were drawn.
function Kit.within(realm: string, work: () -> ())
	local place = Realms.PLACE[realm]
	local home = origin
	shift = Vector3.new(place.x, -Realms.DROP, place.z)
	origin = home + shift
	work()
	origin, shift = home, Vector3.zero
end

function Kit.partCount(): number
	return count
end

-- A number in [low, high] from the build's own seeded stream: every build of the world is the same world.
function Kit.random(low: number, high: number): number
	return rng:NextNumber(low, high)
end

-- Runs `work` on a stream of its own, then moves the common one on by `draws`, as if `work` had drawn that many numbers
-- from it. So a tree can be made of more or other pieces, and nothing built after it is anywhere else.
function Kit.aside(seed: number, draws: number, work: () -> ())
	local common = rng
	rng = Random.new(seed)
	work()
	rng = common
	for _ = 1, draws do
		rng:NextNumber()
	end
end

function Kit.world(x: number, y: number, z: number): Vector3
	return (origin * CFrame.new(x, y, z)).Position
end

function Kit.worldFrame(frame: CFrame): CFrame
	return origin * frame
end

function Kit.ground(x: number, z: number): number
	return WorldShape.height(x + shift.X, z + shift.Z) - shift.Y
end

-- May scenery stand here (WorldShape.isOpenGround)?
function Kit.open(x: number, z: number, clearance: number): boolean
	return WorldShape.isOpenGround(x + shift.X, z + shift.Z, clearance)
end

-- Is this place at least `margin` studs inside the ring nobody leaves?
function Kit.inside(x: number, z: number, margin: number): boolean
	return WorldShape.reach(x + shift.X, z + shift.Z) < WorldShape.PLAY_RADIUS - margin
end

function Kit.realm(x: number, z: number): WorldShape.Realm
	return WorldShape.realm(x + shift.X, z + shift.Z)
end

-- A frame standing on the ground at (x, z), turned `degrees` about the vertical.
function Kit.stand(x: number, z: number, degrees: number?, sink: number?): CFrame
	return CFrame.new(x, Kit.ground(x, z) - (sink or 0), z)
		* CFrame.Angles(0, math.rad(degrees or 0), 0)
end

function Kit.tag(instance: Instance, name: string)
	if instance:IsA("Model") then
		-- in a place where streaming was left on, a model must still reach a client whole
		instance.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	end
	CollectionService:AddTag(instance, name)
end

function Kit.folder(parent: Instance, name: string): Folder
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

-- A folder inside a zone, for parts that belong together and move apart from nothing.
Kit.group = Kit.folder

-- A model that would stream in whole, so the runtime never sees half a lantern.
function Kit.model(parent: Instance, name: string): Model
	local model = Instance.new("Model")
	model.Name = name
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model.Parent = parent
	return model
end

local function weathered(skin: Skin): Color3
	local vary = skin.vary
	if vary == nil then
		return skin.color
	end
	local shade = 1 + rng:NextNumber(-vary, vary)
	local warm = rng:NextNumber(-vary, vary) * 0.25
	local c = skin.color
	return Color3.new(
		math.clamp(c.R * (shade + warm), 0, 1),
		math.clamp(c.G * shade, 0, 1),
		math.clamp(c.B * (shade - warm), 0, 1)
	)
end

function Kit.part(
	parent: Instance,
	name: string,
	frame: CFrame,
	size: Vector3,
	skin: Skin,
	options: Options?
): Part
	local opts: Options = options or {}
	local solid = opts.solid ~= false
	local made = Instance.new("Part")
	made.Name = name
	if opts.shape then
		made.Shape = opts.shape
	end
	made.Anchored = true
	made.Size = size
	made.CFrame = origin * frame
	made.Material = skin.material
	made.Color = weathered(skin)
	made.TopSurface = Enum.SurfaceType.Smooth
	made.BottomSurface = Enum.SurfaceType.Smooth
	made.Transparency = opts.transparency or 0
	made.Reflectance = opts.reflectance or 0
	made.CanCollide = solid
	made.CanTouch = false
	made.CanQuery = solid
	made.CastShadow = (if opts.shadow ~= nil then opts.shadow else solid)
		and math.max(size.X, size.Y, size.Z) >= Kit.SHADOW_LEAST
	made.Parent = parent
	count += 1
	return made
end

-- A box given by its centre offset inside a frame: the shorthand all masonry is written in.
function Kit.box(
	parent: Instance,
	name: string,
	frame: CFrame,
	x: number,
	y: number,
	z: number,
	sx: number,
	sy: number,
	sz: number,
	skin: Skin,
	options: Options?
): Part
	return Kit.part(
		parent,
		name,
		frame * CFrame.new(x, y, z),
		Vector3.new(sx, sy, sz),
		skin,
		options
	)
end

local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2) -- a cylinder's axis is X

-- An upright cylinder whose underside is centred on the frame.
function Kit.drum(
	parent: Instance,
	name: string,
	frame: CFrame,
	height: number,
	diameter: number,
	skin: Skin,
	options: Options?
): Part
	local opts: Options = table.clone(options or {} :: Options)
	opts.shape = Enum.PartType.Cylinder
	return Kit.part(
		parent,
		name,
		frame * CFrame.new(0, height / 2, 0) * UPRIGHT,
		Vector3.new(height, diameter, diameter),
		skin,
		opts
	)
end

function Kit.ball(
	parent: Instance,
	name: string,
	at: Vector3,
	diameter: number,
	skin: Skin,
	options: Options?
): Part
	local opts: Options = table.clone(options or {} :: Options)
	opts.shape = Enum.PartType.Ball
	return Kit.part(
		parent,
		name,
		CFrame.new(at) * CFrame.Angles(rng:NextNumber(0, 6), rng:NextNumber(0, 6), 0),
		Vector3.new(diameter, diameter, diameter),
		skin,
		opts
	)
end

local function along(from: Vector3, to: Vector3): CFrame
	local direction = to - from
	local up = if math.abs(direction.Unit.Y) > 0.98 then Vector3.xAxis else Vector3.yAxis
	return CFrame.lookAt((from + to) / 2, to, up)
end

-- A box from one point to another; `width` is across, `thick` is up.
function Kit.span(
	parent: Instance,
	name: string,
	from: Vector3,
	to: Vector3,
	width: number,
	thick: number,
	skin: Skin,
	options: Options?
): Part
	return Kit.part(
		parent,
		name,
		along(from, to),
		Vector3.new(width, thick, (to - from).Magnitude),
		skin,
		options
	)
end

-- A round bar from one point to another.
function Kit.rod(
	parent: Instance,
	name: string,
	from: Vector3,
	to: Vector3,
	diameter: number,
	skin: Skin,
	options: Options?
): Part
	local opts: Options = table.clone(options or {} :: Options)
	opts.shape = Enum.PartType.Cylinder
	return Kit.part(
		parent,
		name,
		along(from, to) * CFrame.Angles(0, math.pi / 2, 0),
		Vector3.new((to - from).Magnitude, diameter, diameter),
		skin,
		opts
	)
end

-- A wedge standing on the frame: full height at the back (+Z), sloping to nothing at the front (-Z).
function Kit.wedge(
	parent: Instance,
	name: string,
	frame: CFrame,
	size: Vector3,
	skin: Skin,
	options: Options?
): Part
	local opts: Options = table.clone(options or {} :: Options)
	opts.shape = Enum.PartType.Wedge
	return Kit.part(parent, name, frame * CFrame.new(0, size.Y / 2, 0), size, skin, opts)
end

-- A circle of blocks. Neighbours overlap at their inner corners, so alternate ones stand a little higher.
function Kit.ring(
	parent: Instance,
	name: string,
	spec: RingSpec,
	skin: Skin,
	options: Options?
): { Part }
	local made: { Part } = {}
	local step = spec.step or Kit.STEP
	local outer = spec.radius + spec.depth / 2
	local width = 2 * outer * math.tan(math.pi / spec.segments) + (spec.overlap or 0.05)
	for index = 0, spec.segments - 1 do
		local degrees = index * 360 / spec.segments
		if not (spec.skip and spec.skip(degrees, index)) then
			local extra = if spec.rise then spec.rise(degrees, index) else 0
			local height = spec.height + extra + (index % 2) * step
			local frame = CFrame.new(spec.x, 0, spec.z)
				* CFrame.Angles(0, -math.rad(degrees), 0)
				* CFrame.new(spec.radius, spec.top + extra + (index % 2) * step - height / 2, 0)
				* CFrame.Angles(0, 0, -math.rad(spec.tilt or 0))
			table.insert(
				made,
				Kit.part(parent, name, frame, Vector3.new(spec.depth, height, width), skin, options)
			)
		end
	end
	return made
end

-- How far a bearing is from another, 0..180.
function Kit.bearingGap(a: number, b: number): number
	return math.abs((a - b + 180) % 360 - 180)
end

-- Is this bearing within `half` degrees of a compass point? The four gates of the shrine stay open there.
function Kit.nearCardinal(degrees: number, half: number): boolean
	local quarter = degrees % 90
	return math.min(quarter, 90 - quarter) < half
end

-- A light the client switches off when it is far away.
function Kit.light(parent: BasePart, color: Color3, brightness: number, range: number): PointLight
	local light = Instance.new("PointLight")
	light.Color = color
	light.Brightness = brightness
	light.Range = range
	light.Shadows = false
	light:SetAttribute("Base", brightness)
	light.Parent = parent
	Kit.tag(light, WorldConfig.TAGS.light)
	return light
end

export type EmitterSpec = {
	texture: string, -- a file name under rbxasset://textures/particles/
	colors: { Color3 },
	sizes: { number }, -- start, middle, end
	alpha: { number }, -- start, middle, end
	rate: number,
	life: { number },
	speed: { number },
	spread: number?,
	push: Vector3?,
	drag: number?,
	spin: number?,
	glow: number?,
	lit: number?, -- LightInfluence
	squash: number?,
	direction: Enum.NormalId?,
}

local function curve(values: { number }): NumberSequence
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, values[1]),
		NumberSequenceKeypoint.new(0.45, values[2]),
		NumberSequenceKeypoint.new(1, values[3]),
	})
end

-- An ambient emitter. The client scales its rate by the quality preset and stops it when it is far away.
function Kit.emitter(parent: Instance, name: string, spec: EmitterSpec): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = name
	emitter.Texture = "rbxasset://textures/particles/" .. spec.texture
	emitter.Color = ColorSequence.new(spec.colors[1], spec.colors[#spec.colors])
	emitter.Size = curve(spec.sizes)
	emitter.Transparency = curve(spec.alpha)
	emitter.Rate = spec.rate
	emitter.Lifetime = NumberRange.new(spec.life[1], spec.life[2])
	emitter.Speed = NumberRange.new(spec.speed[1], spec.speed[2])
	local spread = spec.spread or 20
	emitter.SpreadAngle = Vector2.new(spread, spread)
	emitter.Acceleration = spec.push or Vector3.zero
	emitter.Drag = spec.drag or 0
	local spin = spec.spin or 0
	emitter.RotSpeed = NumberRange.new(-spin, spin)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.LightEmission = spec.glow or 0
	emitter.LightInfluence = spec.lit or 1
	emitter.EmissionDirection = spec.direction or Enum.NormalId.Top
	emitter:SetAttribute("Base", spec.rate)
	emitter.Parent = parent
	Kit.tag(emitter, WorldConfig.TAGS.emitter)
	return emitter
end

-- An invisible box that only carries emitters or a beam end.
function Kit.anchor(parent: Instance, name: string, frame: CFrame, size: Vector3): Part
	return Kit.part(parent, name, frame, size, SKIN.stone, { solid = false, transparency = 1 })
end

-- Marks a model as swaying. `pivot` is in map space; `kind` picks the motion on the client.
function Kit.sway(model: Model, kind: string, pivot: Vector3, amount: number)
	model:SetAttribute("Kind", kind)
	model:SetAttribute("Pivot", (origin * CFrame.new(pivot)).Position)
	model:SetAttribute("Amount", amount)
	model:SetAttribute("Phase", rng:NextNumber(0, 6.28))
	Kit.tag(model, WorldConfig.TAGS.sway)
end

return Kit
