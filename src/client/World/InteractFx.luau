--!strict
--[[
	Draws what the server decided about props, dummies, seals, switches and shrines, from their attributes alone.
	Nothing here changes an outcome: a prop is already broken when its pieces fly.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DebrisPool = require("./DebrisPool")
local FxPool = require("./FxPool")
local Ms = require(ReplicatedStorage.Shared.Ms)
local SfxController = require("../Audio/SfxController")
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)

type Moving = { parts: { BasePart }, rest: { CFrame } }
type Shake = Moving & { age: number, power: number }
type Fade = { parts: { BasePart }, age: number }
type Dummy = Moving & {
	pivot: Vector3,
	x: number,
	z: number,
	vx: number,
	vz: number,
	moving: boolean,
	bow: number, -- seconds left of one
	bx: number, -- and which way it leans
	bz: number,
}
type Shard = { part: BasePart, at: CFrame, velocity: Vector3, spin: Vector3, base: number }
type Pillar = { outer: Part, inner: Part, base: Vector3, age: number }

-- How long each motion lasts, in ms.
local SHAKE_MS = 240
local REFORM_MS = 700
local SHARDS_MS = 1800
local PILLAR_MS = 2600

-- How far a straw figure is thrown over by what struck it (HitKind, the server's word).
local SWAY: { [string]: number } =
	{ Strike = 3.2, Dash = 5, Cast = 5.5, Slam = 7, SkyLanding = 8.5, Ultimate = 9, Awaken = 9 }
local BOW_SECONDS, BOW_LEAN = 1.3, 0.46

local InteractFx = {}

local folder: Instance
local shakes: { [Model]: Shake } = {}
local fades: { [Model]: Fade } = {}
local cracks: { [Model]: { Part } } = {}
local dummies: { [Model]: Dummy } = {}
local bursts: { { shards: { Shard }, age: number } } = {}
local pillars: { Pillar } = {}

-- What this module listens to on each model. A streaming place takes models away and brings them back, so a model
-- that goes must take its connections with it.
local listening: { [Instance]: { RBXScriptConnection } } = {}

local function listen(model: Instance, attribute: string, handler: () -> ())
	local list = listening[model] or {}
	listening[model] = list
	table.insert(list, model:GetAttributeChangedSignal(attribute):Connect(handler))
end

local function forget(model: Instance)
	local list = listening[model]
	if list then
		for _, connection in list do
			connection:Disconnect()
		end
		listening[model] = nil
	end
end

local function gather(model: Model): Moving
	local parts: { BasePart } = {}
	local rest: { CFrame } = {}
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			table.insert(parts, item)
			table.insert(rest, item.CFrame)
		end
	end
	return { parts = parts, rest = rest }
end

local function body(model: Model): (Vector3, Vector3, Color3, Enum.Material)
	local frame, size = model:GetBoundingBox()
	local biggest: BasePart? = nil
	local volume = 0
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			local v = item.Size.X * item.Size.Y * item.Size.Z
			if v > volume then
				biggest, volume = item, v
			end
		end
	end
	return frame.Position,
		size,
		if biggest then biggest.Color else Color3.new(0.5, 0.5, 0.5),
		if biggest then biggest.Material else Enum.Material.Slate
end

local function push(model: Model): Vector3
	local x, z = model:GetAttribute("HitX"), model:GetAttribute("HitZ")
	return Vector3.new(
		if type(x) == "number" then x else 0,
		0,
		if type(z) == "number" then z else 0
	)
end

--------------------------------------------------------------------------------
-- Props
--------------------------------------------------------------------------------

local function clearCracks(model: Model)
	local made = cracks[model]
	if made then
		for _, part in made do
			part:Destroy()
		end
		cracks[model] = nil
	end
end

-- Hairline fractures on the faces of the prop's largest blocks.
local function crack(model: Model)
	clearCracks(model)
	local blocks: { Part } = {}
	for _, item in model:GetDescendants() do
		if item:IsA("Part") and item.Shape == Enum.PartType.Block and item.Size.Y > 1 then
			table.insert(blocks, item)
		end
	end
	table.sort(blocks, function(a, b)
		return a.Size.X * a.Size.Y * a.Size.Z > b.Size.X * b.Size.Y * b.Size.Z
	end)
	local made: { Part } = {}
	for i = 1, math.min(3, #blocks) do
		local block = blocks[i]
		for side = 0, 3 do
			local wide = side % 2 == 1
			local depth = if wide then block.Size.X else block.Size.Z
			local width = if wide then block.Size.Z else block.Size.X
			local line = FxPool.plain("Fracture")
			line.Material = Enum.Material.Neon
			line.Color = if side % 2 == 0
				then Color3.fromRGB(255, 170, 96)
				else Color3.fromRGB(26, 22, 24)
			if side % 2 == 1 then
				line.Material = Enum.Material.Slate
			end
			line.Size = Vector3.new(0.09, block.Size.Y * (0.4 + math.random() * 0.35), 0.06)
			line.CFrame = block.CFrame
				* CFrame.Angles(0, side * math.pi / 2, 0)
				* CFrame.new(
					(math.random() - 0.5) * width * 0.5,
					(math.random() - 0.5) * block.Size.Y * 0.3,
					-depth / 2 - 0.03
				)
				* CFrame.Angles(0, 0, (math.random() - 0.5) * 1.3)
			line.Parent = folder
			table.insert(made, line)
		end
	end
	cracks[model] = made
end

local function shake(model: Model, power: number)
	local running = shakes[model]
	if running then
		running.age = 0
		running.power = math.max(running.power, power)
		return
	end
	local moving = gather(model)
	shakes[model] = { parts = moving.parts, rest = moving.rest, age = 0, power = power }
end

local function settle(model: Model)
	local running = shakes[model]
	if running then
		shakes[model] = nil
		if #running.parts > 0 then
			workspace:BulkMoveTo(running.parts, running.rest, Enum.BulkMoveMode.FireCFrameChanged)
		end
	end
end

local function shatter(model: Model)
	settle(model)
	clearCracks(model)
	local at, size, color, material = body(model)
	local wood = model:GetAttribute("PropKind") == "Wood"
	local lean = push(model)
	local big = math.clamp(size.Magnitude / 9, 0.6, 1.7)
	DebrisPool.burst(at, size, 5 + math.floor(big * 3), material, color, lean)
	FxPool.burst("Dust", at, 16 * big, color:Lerp(Color3.new(0.8, 0.76, 0.72), 0.5))
	FxPool.burst("Sparks", at, 12)
	FxPool.burst("Blast", at, 1)
	FxPool.ring({
		frame = CFrame.new(at.X, at.Y - size.Y / 2 + 0.6, at.Z),
		from = 1.5,
		to = 7 + big * 3,
		ms = 450,
		width = 1.1,
		height = 0.4,
		color = Color3.fromRGB(222, 208, 190),
		alpha = 0.5,
	})
	SfxController.playAtPosition(if wood then "WorldKnock" else "WorldShatter", at)
end

local function reform(model: Model)
	clearCracks(model)
	local at, size = body(model)
	local parts = gather(model).parts
	for _, part in parts do
		part.LocalTransparencyModifier = 1
	end
	fades[model] = { parts = parts, age = 0 }
	FxPool.burst("Shimmer", at, 26)
	FxPool.ring({
		frame = CFrame.new(at.X, at.Y - size.Y / 2 + 0.4, at.Z),
		from = 6,
		to = 1,
		ms = 600,
		width = 0.35,
		height = 0.3,
		color = Color3.fromRGB(170, 220, 255),
		alpha = 0.25,
		neon = true,
	})
	SfxController.playAtPosition("WorldReform", at)
end

local function watchProp(model: Instance)
	if not model:IsA("Model") then
		return
	end
	local stage = (model:GetAttribute("Stage") :: number?) or 0
	if stage == 1 then
		crack(model)
	end
	listen(model, "HitSeq", function()
		if model:GetAttribute("Stage") == 2 then
			return
		end
		local at = (model:GetBoundingBox())
		shake(model, 0.16)
		FxPool.burst("Sparks", at.Position - push(model) * 1.5, 6)
		SfxController.playAtPosition(
			if model:GetAttribute("PropKind") == "Wood" then "WorldKnock" else "WorldCrack",
			at.Position,
			{ volume = 0.7 }
		)
	end)
	listen(model, "Stage", function()
		local now = (model:GetAttribute("Stage") :: number?) or 0
		local before = stage
		stage = now
		if now == 1 then
			local at, _, color = body(model)
			crack(model)
			shake(model, 0.34)
			FxPool.burst("Dust", at, 7, color)
			SfxController.playAtPosition("WorldCrack", at)
		elseif now == 2 then
			shatter(model)
		elseif before == 2 then
			reform(model)
		else
			clearCracks(model)
		end
	end)
end

--------------------------------------------------------------------------------
-- Dummies
--------------------------------------------------------------------------------

local function watchDummy(model: Instance)
	if not model:IsA("Model") then
		return
	end
	local moving = gather(model)
	local pivot = model:GetAttribute("Pivot")
	local dummy: Dummy = {
		parts = moving.parts,
		rest = moving.rest,
		pivot = if typeof(pivot) == "Vector3" then pivot else (model:GetBoundingBox()).Position,
		x = 0,
		z = 0,
		vx = 0,
		vz = 0,
		moving = false,
		bow = 0,
		bx = 0,
		bz = 0,
	}
	dummies[model] = dummy
	listen(model, "HitSeq", function()
		local lean = push(model)
		local force = SWAY[tostring(model:GetAttribute("HitKind"))] or 5
		dummy.vx += lean.X * force
		dummy.vz += lean.Z * force
		dummy.bow = 0
		dummy.moving = true
		local chest = dummy.pivot + Vector3.new(0, 3.4, 0) - lean
		FxPool.burst("Sparks", chest, 14)
		FxPool.burst("Leaves", chest, 6, Color3.fromRGB(206, 178, 120))
		SfxController.playAtPosition("WorldKnock", chest)
	end)
	listen(model, "BowSeq", function()
		local toward = push(model)
		dummy.bow, dummy.moving = BOW_SECONDS, true
		dummy.bx, dummy.bz = toward.X * BOW_LEAN, toward.Z * BOW_LEAN
		FxPool.burst("Leaves", dummy.pivot + Vector3.new(0, 6, 0), 8, Color3.fromRGB(206, 178, 120))
	end)
end

local function stepDummies(dt: number)
	for _, dummy in dummies do
		if dummy.moving then
			-- struck it rocks about its foot; bowing it goes down slowly and comes up again
			dummy.bow = math.max(0, dummy.bow - dt)
			local bowing = dummy.bow > 0
			local stiff, loss = if bowing then 40 else 120, if bowing then 12 else 4.2
			local tx, tz = if bowing then dummy.bx else 0, if bowing then dummy.bz else 0
			dummy.vx += (stiff * (tx - dummy.x) - loss * dummy.vx) * dt
			dummy.vz += (stiff * (tz - dummy.z) - loss * dummy.vz) * dt
			dummy.x = math.clamp(dummy.x + dummy.vx * dt, -0.7, 0.7)
			dummy.z = math.clamp(dummy.z + dummy.vz * dt, -0.7, 0.7)
			local still = not bowing
				and math.abs(dummy.x) + math.abs(dummy.z) < 0.004
				and math.abs(dummy.vx) + math.abs(dummy.vz) < 0.05
			local turn = CFrame.new(dummy.pivot)
				* CFrame.Angles(dummy.z, 0, -dummy.x)
				* CFrame.new(-dummy.pivot)
			local frames = table.create(#dummy.rest)
			for i, rest in dummy.rest do
				frames[i] = if still then rest else turn * rest
			end
			if still then
				dummy.moving = false
				dummy.x, dummy.z, dummy.vx, dummy.vz = 0, 0, 0, 0
			end
			workspace:BulkMoveTo(dummy.parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		end
	end
end

--------------------------------------------------------------------------------
-- Seals, switches and shrines
--------------------------------------------------------------------------------

local function glowOf(model: Instance): Color3
	local glow = model:GetAttribute("Glow")
	return if typeof(glow) == "Color3" then glow else Color3.new(1, 1, 1)
end

local function lightPillar(at: Vector3, color: Color3)
	local chosen: Pillar? = nil
	for _, pillar in pillars do
		if pillar.age > 90 then
			chosen = pillar
			break
		end
	end
	if chosen == nil then
		local function shaft(name: string): Part
			local part = FxPool.plain(name)
			part.Shape = Enum.PartType.Cylinder
			part.Material = Enum.Material.Neon
			part.Transparency = 1
			part.Parent = folder
			return part
		end
		chosen = { outer = shaft("PillarGlow"), inner = shaft("PillarCore"), base = at, age = 0 }
		table.insert(pillars, chosen :: Pillar)
	end
	local pillar = chosen :: Pillar
	pillar.base = at
	pillar.age = 0
	pillar.outer.Color = color
	pillar.inner.Color = color:Lerp(Color3.new(1, 1, 1), 0.6)
end

local function stepPillars(dt: number)
	for _, pillar in pillars do
		if pillar.age < 90 then
			pillar.age += dt
			local t = pillar.age / Ms.seconds(PILLAR_MS)
			if t >= 1 then
				pillar.age = 100
				pillar.outer.Transparency = 1
				pillar.inner.Transparency = 1
			else
				local rise = 1 - (1 - math.min(1, t * 3)) ^ 3
				local height = 130 * rise
				local thin = 1 - t * 0.85
				for part, width in { [pillar.outer] = 5.5, [pillar.inner] = 1.5 } do
					part.Size = Vector3.new(height, width * thin, width * thin)
					part.CFrame = CFrame.new(pillar.base + Vector3.new(0, height / 2, 0))
						* CFrame.Angles(0, 0, math.pi / 2)
				end
				pillar.outer.Transparency = 0.72 + 0.28 * t
				pillar.inner.Transparency = 0.2 + 0.8 * t * t
			end
		end
	end
end

local function watchGate(model: Instance)
	if not model:IsA("Model") then
		return
	end
	local function hide()
		for _, item in model:GetDescendants() do
			if item:IsA("BasePart") then
				item.LocalTransparencyModifier = 1
			end
		end
	end
	if model:GetAttribute("Open") == true then
		hide()
		return
	end
	listen(model, "Lit", function()
		local frame, size = model:GetBoundingBox()
		FxPool.ring({
			frame = frame * CFrame.Angles(math.pi / 2, 0, 0),
			from = 1,
			to = math.max(size.X, size.Z) * 0.7,
			ms = 800,
			width = 0.5,
			height = 0.4,
			color = glowOf(model),
			alpha = 0.1,
			neon = true,
		})
		FxPool.burst("Shimmer", frame.Position, 24, glowOf(model))
		SfxController.playAtPosition("WorldShrine", frame.Position)
	end)
	listen(model, "Open", function()
		if model:GetAttribute("Open") ~= true then
			return
		end
		local frame = model:GetBoundingBox()
		local pane = model:FindFirstChild("Barrier")
		local out = if pane and pane:IsA("BasePart") then pane.CFrame.LookVector else Vector3.zAxis
		local shards: { Shard } = {}
		for _, item in model:GetDescendants() do
			if item:IsA("BasePart") then
				if item.Name == "Shard" or item.Name == "Sigil" then
					local offset = item.Position - frame.Position
					table.insert(shards, {
						part = item,
						at = item.CFrame,
						velocity = out * (14 + math.random() * 26)
							+ offset * (1.2 + math.random())
							+ Vector3.new(0, 8 + math.random() * 10, 0),
						spin = Vector3.new(
							math.random() - 0.5,
							math.random() - 0.5,
							math.random() - 0.5
						) * 11,
						base = item.Transparency,
					})
				elseif item.Name == "Barrier" then
					item.LocalTransparencyModifier = 1
				end
			end
		end
		table.insert(bursts, { shards = shards, age = 0 })
		local color = glowOf(model)
		for i = 0, 2 do
			FxPool.ring({
				frame = frame * CFrame.Angles(math.pi / 2, 0, 0) * CFrame.new(0, i * 1.4, 0),
				from = 2,
				to = 16 + i * 8,
				ms = 700 + i * 220,
				width = 1.4 - i * 0.3,
				height = 0.6,
				color = color,
				alpha = 0.15 + i * 0.15,
				neon = i == 0,
			})
		end
		FxPool.burst("Blast", frame.Position, 3, color)
		FxPool.burst("Embers", frame.Position, 40, color)
		FxPool.burst("Dust", frame.Position - Vector3.new(0, 4, 0), 24)
		SfxController.playAtPosition("WorldSeal", frame.Position)
	end)
end

local function stepShards(dt: number)
	for index = #bursts, 1, -1 do
		local burst = bursts[index]
		burst.age += dt
		local t = burst.age / Ms.seconds(SHARDS_MS)
		local parts: { BasePart } = {}
		local frames: { CFrame } = {}
		for _, shard in burst.shards do
			shard.velocity += Vector3.new(0, -34 * dt, 0)
			shard.velocity *= 1 - 0.9 * dt
			local spin = shard.spin * dt
			shard.at = CFrame.new(shard.velocity * dt)
				* shard.at
				* CFrame.Angles(spin.X, spin.Y, spin.Z)
			shard.part.LocalTransparencyModifier = math.min(1, t * t)
			table.insert(parts, shard.part)
			table.insert(frames, shard.at)
		end
		if #parts > 0 then
			workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		end
		if t >= 1 then
			table.remove(bursts, index)
		end
	end
end

local function watchSwitch(model: Instance)
	if not model:IsA("Model") then
		return
	end
	listen(model, "Lit", function()
		local at = (model:GetBoundingBox()).Position
		FxPool.burst("Embers", at + Vector3.new(0, 1, 0), 26, glowOf(model))
		FxPool.ring({
			frame = CFrame.new(at),
			from = 1,
			to = 10,
			ms = 600,
			width = 0.7,
			height = 0.4,
			color = glowOf(model),
			alpha = 0.15,
			neon = true,
		})
		SfxController.playAtPosition("WorldFlare", at)
	end)
end

-- This player found a shrine: only their own screen celebrates it.
function InteractFx.shrineFound(id: string)
	for _, model in CollectionService:GetTagged(WorldConfig.TAGS.beacon) do
		if model:GetAttribute("BeaconId") ~= id or not model:IsA("Model") then
			continue
		end
		local at = (model:GetBoundingBox()).Position
		local color = glowOf(model)
		lightPillar(at, color)
		for i = 0, 1 do
			FxPool.ring({
				frame = CFrame.new(at + Vector3.new(0, i * 2 - 1, 0)),
				from = 1.5,
				to = 13 + i * 6,
				ms = 1000 + i * 400,
				width = 0.6,
				height = 0.4,
				color = color,
				alpha = 0.15 + 0.2 * i,
				neon = true,
			})
		end
		FxPool.burst("Leaves", at, 26, color)
		FxPool.burst("Shimmer", at, 34, color)
		FxPool.burst("Embers", at, 16, color)
		SfxController.playAtPosition("WorldShrine", at)
	end
end

--------------------------------------------------------------------------------

function InteractFx.start(parent: Instance)
	folder = parent
	local watchers: { [string]: (Instance) -> () } = {
		[WorldConfig.TAGS.prop] = watchProp,
		[WorldConfig.TAGS.dummy] = watchDummy,
		[WorldConfig.TAGS.gate] = watchGate,
		[WorldConfig.TAGS.switch] = watchSwitch,
	}
	for tag, watch in watchers do
		for _, model in CollectionService:GetTagged(tag) do
			watch(model)
		end
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(model)
			task.defer(watch, model)
		end)
		CollectionService:GetInstanceRemovedSignal(tag):Connect(function(model)
			local gone = model :: Model
			forget(gone)
			shakes[gone] = nil
			fades[gone] = nil
			dummies[gone] = nil
			clearCracks(gone)
		end)
	end
end

function InteractFx.step(dt: number)
	for model, running in shakes do
		running.age += dt
		if running.age > Ms.seconds(SHAKE_MS) then
			settle(model)
		else
			local power = running.power * (1 - running.age / Ms.seconds(SHAKE_MS))
			local jolt = CFrame.new((math.random() - 0.5) * power, 0, (math.random() - 0.5) * power)
			local frames = table.create(#running.rest)
			for i, rest in running.rest do
				frames[i] = jolt * rest
			end
			workspace:BulkMoveTo(running.parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		end
	end
	for model, fade in fades do
		fade.age += dt
		local t = math.min(1, fade.age / Ms.seconds(REFORM_MS))
		for _, part in fade.parts do
			part.LocalTransparencyModifier = 1 - t
		end
		if t >= 1 then
			fades[model] = nil
		end
	end
	stepDummies(dt)
	stepShards(dt)
	stepPillars(dt)
end

return InteractFx
