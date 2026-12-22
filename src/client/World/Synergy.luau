--!strict
--[[
	The ground knows who walks on it. A fighter's element leaves a small mark where they land, sprint or strike: fire chars
	grass and makes water steam, lightning crackles over stone and metal, ice frosts the skin of shallow water, the sun
	leaves a warm ring where a Templar comes down. Sprinting leaves footprints for a few seconds.

	Marks are one ring of parts, the oldest used again; the preset says how many. Nothing here touches a fighter.
]]

local FootstepModel = require("../Audio/FootstepModel")
local FxParts = require("../Vfx/FxParts")
local FxPool = require("./FxPool")
local Palette = require("../Hud/Palette")
local Quality = require("./Quality")

type Mark = { part: Part, age: number, life: number, alpha: number, live: boolean }

local Synergy = {}

local MOST = 64
local PRINT_LIFE, SCORCH_LIFE, FROST_LIFE = 7, 12, 4.5
local AWAY = CFrame.new(0, -960, 0)
local STEAM = Color3.fromRGB(226, 232, 236)
local CHAR = Color3.fromRGB(30, 24, 22)
local FROST = Color3.fromRGB(206, 238, 255)
local HARD: { [string]: boolean } = { Stone = true, Metal = true }
local GREEN: { [string]: boolean } = { Grass = true, Wood = true, Mud = true }

local parent: Instance? = nil
local marks: { Mark } = {}
local nextMark, side = 0, 1

function Synergy.start(effects: Instance)
	parent = effects
end

function Synergy.count(): number
	local n = 0
	for _, mark in marks do
		n += if mark.live then 1 else 0
	end
	return n
end

local function mark(frame: CFrame, size: Vector3, color: Color3, alpha: number, life: number)
	local home = parent
	if not home then
		return
	end
	local limit = math.max(8, math.floor(MOST * math.min(1, Quality.preset.maxScars / 24)))
	nextMark = nextMark % limit + 1
	local slot: Mark? = marks[nextMark]
	if slot == nil then
		local part = FxPool.plain("GroundMark")
		part.Parent = home
		slot = { part = part, age = 0, life = 1, alpha = 1, live = false }
		marks[nextMark] = slot :: Mark
	end
	local used = slot :: Mark
	used.part.Size, used.part.CFrame, used.part.Color, used.part.Transparency =
		size, frame, color, alpha
	used.part.Material = Enum.Material.SmoothPlastic
	used.age, used.life, used.alpha, used.live = 0, life, alpha, true
end

local function static(at: Vector3, color: Color3, many: number)
	for i = 1, many do
		local angle = math.random() * math.pi * 2
		local along = CFrame.new(at + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, angle, 0)
		FxParts.show({
			shape = "Block",
			color = color,
			from = along * CFrame.new(0, 0, -0.6),
			to = along * CFrame.new(0, 0.2 * (i % 2), -2 - math.random() * 1.6),
			size = Vector3.new(0.09, 0.09, 1.3),
			grow = Vector3.new(0.03, 0.03, 0.3),
			ms = 200 + i * 30,
		})
	end
end

-- A foot, a landing or a blow at `at` on `surface`. `weight` is 1 for a landing or a heavy blow, less for a step.
function Synergy.touch(
	classId: string?,
	at: Vector3,
	surface: FootstepModel.Surface,
	weight: number
)
	local id = classId or "InfernoBrawler"
	local glow = Palette.accent(id).glow
	local flat = CFrame.new(at + Vector3.new(0, 0.04, 0))
		* CFrame.Angles(0, math.random() * math.pi, 0)
	local heavy = weight >= 0.8
	if id == "InfernoBrawler" then
		if surface == "Water" then
			FxPool.burst("Dust", at + Vector3.new(0, 0.6, 0), 3 + 10 * weight, STEAM)
		elseif GREEN[surface] and heavy then
			local wide = 2.4 + 2 * weight
			mark(flat, Vector3.new(wide, 0.05, wide), CHAR, 0.35, SCORCH_LIFE)
			mark(
				flat * CFrame.Angles(0, 0.78, 0) + Vector3.new(0, 0.012, 0),
				Vector3.new(wide * 0.8, 0.05, wide * 0.8),
				CHAR,
				0.35,
				SCORCH_LIFE
			)
			FxPool.burst("Embers", at, 5)
		end
	elseif id == "VoltHerald" then
		if HARD[surface] then
			static(at, glow, if heavy then 7 else 2)
		end
	elseif id == "RimeWarden" then
		if surface == "Water" then
			local wide = 2 + 4 * weight
			for i = 0, 1 do
				mark(
					flat * CFrame.Angles(0, i * 0.6, 0) + Vector3.new(0, 0.1 + i * 0.015, 0),
					Vector3.new(wide, 0.06, wide * 0.8),
					FROST,
					0.4,
					FROST_LIFE
				)
			end
		elseif heavy then
			FxPool.burst("Shimmer", at, 8, FROST)
		end
	elseif id == "DawnTemplar" and heavy then
		FxParts.ring(at + Vector3.new(0, 0.1, 0), 6, glow, 900, 0.35)
	end
end

-- One footprint of a sprint, pressed into soft ground.
function Synergy.print(at: Vector3, along: Vector3, surface: FootstepModel.Surface)
	if surface == "Water" or HARD[surface] or surface == "Wood" then
		return
	end
	side = -side
	local flat = Vector3.new(along.X, 0, along.Z)
	if flat.Magnitude < 0.1 then
		return
	end
	local frame = CFrame.lookAt(at, at + flat) * CFrame.new(side * 0.45, 0.03, 0)
	mark(frame, Vector3.new(0.6, 0.04, 1.3), CHAR, 0.62, PRINT_LIFE)
end

function Synergy.step(dt: number)
	for _, item in marks do
		if item.live then
			item.age += dt
			local gone = item.age / item.life
			if gone >= 1 then
				item.live = false
				item.part.CFrame = AWAY
				item.part.Transparency = 1
			elseif gone > 0.6 then
				item.part.Transparency = item.alpha + (1 - item.alpha) * (gone - 0.6) / 0.4
			end
		end
	end
end

return Synergy
