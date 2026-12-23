--!strict
--[[
	Which way, without a word: a tower of pipes near every shrine that is no secret (Builder/Zones/Dressing) hums, louder
	the nearer it is, and now and then the wind leaves it as a ribbon of light toward its shrine. A second thing lives here,
	because it is made of the same two: the drowned ring in Mirrormere, whose heart beats very slowly, sends a ripple over
	the water and rings once under it.

	The hum is an ordinary sound in the world on the tower itself, so it needs no reckoning of distance here; only towers
	within HEAR of the camera have one. The ribbons and ripples are Vfx/FxParts'.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FxParts = require("../Vfx/FxParts")
local SfxController = require("../Audio/SfxController")
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)

type Tower = {
	at: Vector3,
	toward: Vector3,
	pipes: { { part: BasePart, rest: CFrame } },
	host: BasePart?,
	hum: SfxController.Loop?,
	nextAt: number,
	color: Color3,
}
type Heart = {
	at: Vector3,
	radius: number,
	part: BasePart?,
	light: PointLight?,
	rest: CFrame,
	base: number,
	beat: number,
}

local HEAR = 130
local RIBBON_EVERY = 5 -- seconds, and up to half as much again
local PIECES = 14
local BEAT = 4.6 -- seconds of the drowned heart
local TIDE = Color3.fromRGB(25, 199, 184)

local WayFx = {}

local towers: { Tower } = {}
local hearts: { Heart } = {}
local clock, waited = 0, 0

function WayFx.start(world: Instance)
	table.clear(towers)
	table.clear(hearts)
	for _, model in CollectionService:GetTagged(WorldConfig.TAGS.way) do
		local at, toward = model:GetAttribute("Centre"), model:GetAttribute("Toward")
		if
			model:IsDescendantOf(world)
			and typeof(at) == "Vector3"
			and typeof(toward) == "Vector3"
		then
			local pipes = {}
			for _, part in model:GetDescendants() do
				if part:IsA("BasePart") and part:GetAttribute("Swings") then
					table.insert(pipes, { part = part, rest = part.CFrame })
				end
			end
			local light = model:FindFirstChild("TowerLight")
			table.insert(towers, {
				at = at,
				toward = toward,
				pipes = pipes,
				host = if light and light:IsA("BasePart") then light else nil,
				hum = nil,
				nextAt = #towers * 0.7,
				color = if light and light:IsA("BasePart") then light.Color else TIDE,
			})
		end
	end
	for _, model in CollectionService:GetTagged(WorldConfig.TAGS.tide) do
		local at, radius = model:GetAttribute("Centre"), model:GetAttribute("Radius")
		if model:IsDescendantOf(world) and typeof(at) == "Vector3" then
			local part = model:FindFirstChild("TideHeart")
			local heart = if part and part:IsA("BasePart") then part else nil
			local light = if heart then heart:FindFirstChildOfClass("PointLight") else nil
			table.insert(hearts, {
				at = at,
				radius = if type(radius) == "number" then radius else 10,
				part = heart,
				light = light,
				rest = if heart then heart.CFrame else CFrame.new(at),
				base = if light then light.Brightness else 0,
				beat = 0,
			})
		end
	end
end

local function listen(tower: Tower, near: boolean)
	if near and tower.hum == nil and tower.host then
		tower.hum = SfxController.loopOn(tower.host, "WayHum")
	elseif not near and tower.hum then
		tower.hum.stop(1)
		tower.hum = nil
	end
end

-- A ribbon of wind from the tower toward its shrine: it bellies out, dips and is gone before it gets there.
local function ribbon(tower: Tower)
	local gap = tower.toward - tower.at
	local long = math.min(gap.Magnitude * 0.85, 46)
	if gap.Magnitude < 4 then
		return
	end
	local way = gap.Unit
	local side = way:Cross(Vector3.yAxis)
	local function on(t: number): Vector3
		return tower.at
			+ way * (long * t)
			+ side * (math.sin(t * 5.2) * 2.4 * t)
			+ Vector3.new(0, math.sin(t * 3.4) * 1.6 - t * 2, 0)
	end
	for i = 0, PIECES - 1 do
		FxParts.bar(
			on(i / PIECES),
			on((i + 1) / PIECES),
			0.16 * (1 - i / PIECES) + 0.05,
			tower.color,
			900,
			0.55,
			i * 70
		)
	end
end

function WayFx.step(dt: number)
	clock += dt
	waited += dt
	if waited < 1 / 20 then
		return
	end
	waited = 0
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	for _, tower in towers do
		local near = (tower.at - eye).Magnitude < HEAR
		listen(tower, near)
		if near then
			for i, pipe in tower.pipes do
				pipe.part.CFrame = pipe.rest
					* CFrame.Angles(
						0,
						math.sin(clock * 1.3 + i) * 0.06,
						math.sin(clock * 1.7 + i * 0.8) * 0.05
					)
			end
			if clock >= tower.nextAt then
				tower.nextAt = clock + RIBBON_EVERY * (1 + math.random() * 0.5)
				ribbon(tower)
			end
		end
	end
	for _, heart in hearts do
		if (heart.at - eye).Magnitude > HEAR then
			continue
		end
		-- up quickly, away slowly: a pulse, twice over
		local t = clock % BEAT / BEAT
		local swell = math.exp(-t * 7) + 0.6 * math.exp(-math.abs(t - 0.16) * 16)
		if heart.part then
			heart.part.CFrame = heart.rest + Vector3.new(0, math.sin(clock * 0.8) * 0.35, 0)
			heart.part.Transparency = math.clamp(0.45 - swell * 0.3, 0, 1)
		end
		if heart.light then
			heart.light.Brightness = heart.base * (0.6 + swell * 0.9)
		end
		local beat = math.floor(clock / BEAT)
		if beat ~= heart.beat then
			heart.beat = beat
			for i = 1, 3 do
				FxParts.show({
					shape = "Cylinder",
					color = TIDE,
					from = CFrame.new(heart.at + Vector3.new(0, 0.06 + i * 0.02, 0))
						* CFrame.Angles(0, 0, math.pi / 2),
					size = Vector3.new(0.04, 3, 3),
					grow = Vector3.new(
						0.04,
						heart.radius * (1.6 + i * 0.5),
						heart.radius * (1.6 + i * 0.5)
					),
					alpha = 0.8,
					ms = 2400,
					waitMs = i * 380,
					material = Enum.Material.Glass,
				})
			end
			SfxController.playAtPosition("TideChime", heart.at)
		end
	end
end

function WayFx.count(): (number, number)
	return #towers, #hearts
end

return WayFx
