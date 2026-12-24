--!strict
--[[
	A hard landing turned into a blow (Shared/LandingRules), on the ground where it was struck and nowhere above it: one
	wide ring as far as the blow reaches, a second one close behind in the class's colour, dust and splinters thrown
	outward along the floor, and the class's own mark in the middle.

	  Inferno  eight tongues of flame lying along the ground
	  Volt     forks of lightning running out over the stone
	  Rime     a crown of low shards, leaning outward
	  Dawn     rays, even and straight, like a sun drawn on the floor

	The fighter who pressed sees it at once and never twice; everybody else when the server says so. Pooled parts only.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CameraFx = require("./CameraFx")
local FxParts = require("./FxParts")
local FxPool = require("../World/FxPool")
local FxTint = require("./FxTint")
local LandingConfig = require(ReplicatedStorage.Shared.Config.Landing)
local OwnerLook = require("./OwnerLook")
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local Quality = require("../World/Quality")
local ReactiveEnvironmentClient = require("../World/ReactiveEnvironmentClient")
local SfxController = require("../Audio/SfxController")

type Ink = { core: Color3, glow: Color3, accent: Color3, alpha: number }

local ShockwaveFx = {}

local FEET = Vector3.new(0, -2.8, 0)
local RING_MS = 460
local SCAR = 4.5
local HEARD_SECONDS = 1 -- the server's word about a blow already drawn here comes within this
local FELT = 45 -- studs: a camera further away than this does not move
local OWN_WEIGHT, NEAR_WEIGHT = 0.9, 0.5

local drawnAt = -math.huge -- when the local fighter's own was last drawn ahead of the server

local function around(count: number, turn: number, draw: (way: Vector3, index: number) -> ())
	for i = 1, count do
		local angle = (i + turn) / count * math.pi * 2
		draw(Vector3.new(math.cos(angle), 0, math.sin(angle)), i)
	end
end

local MARKS: { [string]: (at: Vector3, ink: Ink) -> () } = {
	InfernoBrawler = function(at, ink)
		around(8, 0, function(way, i)
			local far = if i % 2 == 0 then 9 else 6.5
			FxParts.show({
				shape = "Wedge",
				color = if i % 2 == 0 then ink.glow else ink.core,
				from = CFrame.lookAt(at + way * 1.5, at + way * 3),
				to = CFrame.lookAt(at + way * far, at + way * (far + 1)),
				size = Vector3.new(1.1, 1.5, 2.4),
				grow = Vector3.new(0.3, 0.2, 4),
				alpha = 0.1 + ink.alpha,
				ms = 420,
				waitMs = i % 2 * 30,
			})
		end)
	end,
	VoltHerald = function(at, ink)
		around(6, 0.3, function(way, i)
			local side = way:Cross(Vector3.yAxis)
			local from = at + way * 1.2
			for bend = 1, 3 do
				local swing = if (i + bend) % 2 == 0 then 1 else -1
				local to = at + way * (1.2 + bend * 3) + side * swing * 0.9
				FxParts.bar(from, to, 0.16, ink.glow, 260, ink.alpha, bend * 22)
				from = to
			end
		end)
	end,
	RimeWarden = function(at, ink)
		around(9, 0, function(way, i)
			local foot = at + way * (3.4 + i % 3 * 1.6)
			local top = foot + (Vector3.yAxis + way * 0.9) * (1.5 + i % 2 * 0.7)
			FxParts.show({
				shape = "Block",
				color = if i % 3 == 0 then ink.core else ink.glow,
				from = CFrame.lookAt(foot, top) * CFrame.Angles(0, 0, 0.7),
				to = CFrame.lookAt((foot + top) / 2, top) * CFrame.Angles(0, 0, 0.7),
				size = Vector3.new(0.7, 0.7, 0.4),
				grow = Vector3.new(0.35, 0.35, 2.4),
				alpha = 0.2 + ink.alpha,
				ms = 640,
				waitMs = i * 10,
				material = Enum.Material.Glass,
			})
		end)
	end,
	DawnTemplar = function(at, ink)
		around(12, 0, function(way, i)
			local long = i % 3 == 0
			FxParts.bar(
				at + way * 2,
				at + way * (if long then 11 else 7),
				if long then 0.22 else 0.12,
				if long then ink.core else ink.glow,
				if long then 520 else 380,
				0.1 + ink.alpha
			)
		end)
	end,
}

local function draw(character: Model, at: Vector3)
	local class = OwnerLook.classOf(character) or "InfernoBrawler"
	local player = Players:GetPlayerFromCharacter(character)
	local tint, look = FxTint.forPlayer(player), OwnerLook.of(character)
	local ink: Ink = {
		core = tint.core,
		glow = tint.glow,
		accent = tint.accent,
		alpha = math.clamp(1 - look.opacity, 0, 0.8),
	}
	local ground = at + FEET + Vector3.new(0, 0.15, 0)
	-- as wide as it strikes: what one sees is what one has to be out of
	FxPool.ring({
		frame = CFrame.new(ground),
		from = 1.5,
		to = LandingConfig.radius,
		ms = RING_MS,
		width = 1.5,
		height = 1.3,
		color = ink.core,
		alpha = 0.12 + ink.alpha * 0.5,
		neon = true,
	})
	FxPool.ring({
		frame = CFrame.new(ground),
		from = 0.5,
		to = LandingConfig.radius * 0.72,
		ms = RING_MS * 1.25,
		width = 0.9,
		height = 0.7,
		color = ink.glow,
		alpha = 0.2 + ink.alpha * 0.5,
		neon = true,
	})
	local mark = MARKS[class] or MARKS.InfernoBrawler
	mark(ground, ink)
	around(4, math.random(), function(way)
		FxPool.burst("Dust", ground + way * 2.5, 4, nil, way + Vector3.new(0, 0.25, 0))
	end)
	-- splinters skate outward, low
	around(math.max(3, math.floor(8 * Quality.extra())), math.random(), function(way, i)
		FxParts.show({
			shape = "Block",
			color = Color3.fromRGB(92, 86, 82),
			from = CFrame.new(ground + way * 2) * CFrame.Angles(i, i * 2, 0),
			to = CFrame.new(ground + way * (7 + i % 3 * 2) + Vector3.new(0, 0.6, 0))
				* CFrame.Angles(i * 3, i, 2),
			size = Vector3.new(0.7, 0.4, 0.5),
			grow = Vector3.new(0.3, 0.2, 0.2),
			alpha = 0,
			ms = 520,
			material = Enum.Material.Slate,
		})
	end)
	ReactiveEnvironmentClient.blow(character, at, LandingConfig.radius + 2, SCAR)
	SfxController.at(character, nil, "LandingStrike")
	SfxController.at(character, nil, "LandingRumble")

	local camera = workspace.CurrentCamera
	if character == Players.LocalPlayer.Character then
		CameraFx.impact(OWN_WEIGHT)
	elseif camera then
		local far = (camera.CFrame.Position - at).Magnitude
		if far < FELT then
			CameraFx.impact(NEAR_WEIGHT * (1 - far / FELT))
		end
	end
end

-- The local fighter pressed: drawn now, where they stand.
function ShockwaveFx.predict(character: Model, at: Vector3)
	drawnAt = os.clock()
	draw(character, at)
end

function ShockwaveFx.onEvent(event: Presentation.Event, characterOf: (id: number) -> Model?)
	if event.kind ~= "Shockwave" then
		return
	end
	local character = characterOf(event.who :: number)
	if character == nil then
		return
	end
	if character == Players.LocalPlayer.Character and os.clock() - drawnAt < HEARD_SECONDS then
		drawnAt = -math.huge
		return
	end
	draw(character, Vector3.new(event.x :: number, event.y :: number, event.z :: number))
end

return ShockwaveFx
