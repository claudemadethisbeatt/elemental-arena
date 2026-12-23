--!strict
--[[
	What a settled fighter does to the thing they have settled beside: a lantern, a fire, the edge of a pond. Embers lean
	over from the flame, frost gathers on the rim, a spark finds the iron, motes take to circling. It is one more small sign
	of Vfx/IdleFx, drawn with the same parts, never for more than a few fighters at once and not at all where the preset
	draws no drifting particles.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FxParts = require("./FxParts")
local Quality = require("../World/Quality")
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)
local WorldShape = require(ReplicatedStorage.Shared.World.WorldShape)

export type Ink = { core: Color3, glow: Color3, accent: Color3 }
export type Prop = { at: Vector3, water: boolean }

local IdleProps = {}

IdleProps.REACH = 11 -- studs
IdleProps.MOST = 3 -- fighters whose surroundings answer at once
local POND = { 3, 6 } -- how far out it looks for water, all round

local origin: Vector3? = nil

local function home(): Vector3
	if origin == nil then
		local world = workspace:FindFirstChild(WorldConfig.WORLD_NAME)
		local at = world and world:GetAttribute("Origin")
		origin = if typeof(at) == "Vector3" then at else Vector3.zero
	end
	return origin :: Vector3
end

-- The lantern, fire or water nearest to a place, or nil.
function IdleProps.near(at: Vector3): Prop?
	local best: Prop? = nil
	local bestFar = IdleProps.REACH
	for _, light in CollectionService:GetTagged(WorldConfig.TAGS.light) do
		local host = light.Parent
		if host and host:IsA("BasePart") then
			local far = (host.Position - at).Magnitude
			if far < bestFar then
				best, bestFar = { at = host.Position, water = false }, far
			end
		end
	end
	if best then
		return best
	end
	local own = at - home()
	for _, reach in POND do
		for i = 0, 7 do
			local angle = i / 8 * math.pi * 2
			local x, z = own.X + math.cos(angle) * reach, own.Z + math.sin(angle) * reach
			local level = WorldShape.waterLevel(x, z)
			if level and math.abs(level - own.Y) < 7 and WorldShape.height(x, z) < level - 0.3 then
				return { at = Vector3.new(x, level, z) + home(), water = true }
			end
		end
	end
	return nil
end

local function mote(
	from: Vector3,
	to: Vector3,
	size: number,
	color: Color3,
	ms: number,
	alpha: number,
	waitMs: number?
)
	FxParts.show({
		shape = "Block",
		color = color,
		from = CFrame.new(from) * CFrame.Angles(math.random() * 3, math.random() * 3, 0),
		to = CFrame.new(to) * CFrame.Angles(math.random() * 6, math.random() * 6, 0),
		size = Vector3.one * size,
		grow = Vector3.one * size * 0.3,
		alpha = alpha,
		ms = ms,
		waitMs = waitMs,
	})
end

local function around(at: Vector3, angle: number, out: number, up: number): Vector3
	return at + Vector3.new(math.cos(angle) * out, up, math.sin(angle) * out)
end

-- One answer; returns the seconds until the next.
type Answer = (prop: Prop, body: Vector3, ink: Ink, beat: number) -> number
local ANSWERS: { [string]: Answer } = {
	InfernoBrawler = function(prop, body, ink, beat)
		-- up off the flame, and over toward him
		local way = body - prop.at
		local side = Vector3.new(-way.Z, 0, way.X) * (if beat % 2 == 0 then 0.16 else -0.16)
		local from = prop.at + Vector3.new(0, 0.5, 0)
		local bend = prop.at + way * 0.35 + side + Vector3.new(0, 1.4, 0)
		mote(from, bend, 0.14, ink.glow, 520, 0.15)
		mote(bend, prop.at + way * 0.7 + Vector3.new(0, 0.9, 0), 0.11, ink.core, 560, 0.2, 480)
		return 0.55 + math.random() * 0.5
	end,
	VoltHerald = function(prop, _, ink, beat)
		-- from the frame to nowhere in particular, and back
		local from = around(prop.at, beat * 2.4, 0.5, 0.2)
		for i = 1, 2 do
			local to =
				around(prop.at, beat * 2.4 + i * 0.7, 0.7 + i * 0.25, (math.random() - 0.4) * 0.9)
			FxParts.bar(from, to, 0.06, if i == 1 then ink.core else ink.glow, 90, 0.05, i * 40)
			from = to
		end
		return if math.random() < 0.3 then 0.18 else 1.1 + math.random() * 1.2
	end,
	RimeWarden = function(prop, _, ink, beat)
		-- crystals that stand up on the rim, or on the water's skin, and are gone
		local at = around(prop.at, beat * 2.4, if prop.water then 1.4 else 0.75, 0)
		FxParts.show({
			shape = "Wedge",
			color = ink.core,
			from = CFrame.new(at) * CFrame.Angles(0, beat, 0),
			to = CFrame.new(at + Vector3.new(0, 0.16, 0)) * CFrame.Angles(0, beat, 0),
			size = Vector3.new(0.08, 0.08, 0.08),
			grow = Vector3.new(0.14, 0.42, 0.18),
			alpha = 0.3,
			ms = 1100,
			material = Enum.Material.Glass,
		})
		mote(at, at + Vector3.new(0, 0.7, 0), 0.07, ink.glow, 900, 0.35)
		return 0.8 + math.random() * 0.5
	end,
	DawnTemplar = function(prop, _, ink, beat)
		-- a slow round, a quarter of it at a time
		local angle = beat * 1.2
		local high = 0.4 + 0.3 * math.sin(beat)
		mote(
			around(prop.at, angle, 1.3, high),
			around(prop.at, angle + 1.1, 1.3, high + 0.25),
			0.12,
			if beat % 2 == 0 then ink.core else ink.glow,
			1000,
			0.25
		)
		return 0.75
	end,
}

function IdleProps.wanted(): boolean
	return Quality.preset.ambientParticles and Quality.relief < 2
end

function IdleProps.answer(class: string, prop: Prop, body: Vector3, ink: Ink, beat: number): number
	local answer = ANSWERS[class]
	return if answer then answer(prop, body, ink, beat) else math.huge
end

return IdleProps
