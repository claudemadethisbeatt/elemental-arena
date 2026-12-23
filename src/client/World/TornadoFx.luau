--!strict
--[[
	A tornado, drawn. Its path comes from Shared/World/TornadoRules with the seed and the start the server published, so it
	stands where it pulls without anything being sent. Bands of dust turn faster near the ground, broken things fly round
	it, the ground throws up dust under it, and it is heard long before it is close (Audio/Beds asks `loudness`).

	One set of parts, made at the first tornado, moved in one call, parked when it is over.
]]

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CameraFx = require("../Vfx/CameraFx")
local ConserveMotion = require("../Settings/ConserveMotion")
local FxPool = require("./FxPool")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Quality = require("./Quality")
local TornadoRules = require(ReplicatedStorage.Shared.World.TornadoRules)

type Band = { part: Part, layer: number, turn: number, size: Vector3 }
type Scrap = { part: Part, far: number, high: number, turn: number, pace: number }

local TornadoFx = {}

local LAYERS, SIDES, SCRAPS = 13, 6, 26
local AWAY = CFrame.new(0, -980, 0)
local HEARD = 420
local FLASH_MS = 90

local parent: Instance
local bands: { Band } = {}
local scraps: { Scrap } = {}
local parts: { BasePart } = {}
local frames: { CFrame } = {}
local clock, dustAt, flashAt, shakeAt = 0, 0, 0, 0
local up = false
local flash: ColorCorrectionEffect? = nil
local centre = Vector3.zero

function TornadoFx.start(effects: Instance)
	parent = effects
end

local function radiusAt(share: number): number
	return 4 + 30 * share ^ 1.6
end

local function make()
	for layer = 1, LAYERS do
		local share = (layer - 1) / (LAYERS - 1)
		local radius = radiusAt(share)
		for side = 1, SIDES do
			local part = FxPool.plain("TornadoBand")
			part.Material = Enum.Material.SmoothPlastic
			part.Color = Color3.fromRGB(126, 120, 112):Lerp(Color3.fromRGB(78, 82, 86), share)
			part.Transparency = 0.5 + 0.18 * share + (side % 2) * 0.12
			local size = Vector3.new(
				radius * 1.12,
				TornadoRules.HEIGHT / LAYERS * (0.75 + side % 3 * 0.2),
				0.5
			)
			part.Size = size
			part.CFrame = AWAY
			part.Parent = parent
			table.insert(bands, {
				part = part,
				layer = layer,
				turn = side / SIDES * math.pi * 2 + layer * 0.5,
				size = size,
			})
		end
	end
	for i = 1, SCRAPS do
		local part = FxPool.plain("TornadoScrap")
		part.Material = if i % 2 == 0 then Enum.Material.Wood else Enum.Material.Slate
		part.Color = if i % 2 == 0 then Color3.fromRGB(96, 70, 50) else Color3.fromRGB(94, 92, 92)
		part.Transparency = 0
		part.Size = Vector3.new(0.6 + i % 4 * 0.5, 0.4 + i % 3 * 0.3, 0.8 + i % 5 * 0.5)
		part.CFrame = AWAY
		part.Parent = parent
		table.insert(scraps, {
			part = part,
			far = 6 + i % 7 * 4,
			high = 3 + (i * 13 % 60),
			turn = i * 1.7,
			pace = 1.5 + i % 5 * 0.35,
		})
	end
end

local function park()
	up = false
	for _, band in bands do
		band.part.CFrame = AWAY
	end
	for _, scrap in scraps do
		scrap.part.CFrame = AWAY
	end
end

-- The path the server published, or nil.
local function published(): (TornadoRules.Path?, number)
	local at = workspace:GetAttribute("TornadoPath")
	local from = workspace:GetAttribute("TornadoFrom")
	local seed = workspace:GetAttribute("TornadoSeed")
	if typeof(at) ~= "Vector3" or type(from) ~= "number" or type(seed) ~= "number" then
		return nil, 0
	end
	return { x = at.X, z = at.Z, seed = seed, startedAt = from }, at.Y
end

-- How loud it is here, 0 to 1.
function TornadoFx.loudness(): number
	local camera = workspace.CurrentCamera
	if not (up and camera) then
		return 0
	end
	local far = (camera.CFrame.Position - centre).Magnitude
	return math.clamp(1.1 - far / HEARD, 0, 1)
end

function TornadoFx.isUp(): boolean
	return up
end

local function near(dt: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local close = 1 - (camera.CFrame.Position - centre).Magnitude / 130
	shakeAt += dt
	if close > 0 and shakeAt > 0.4 then
		shakeAt = 0
		CameraFx.shake(ConserveMotion.shake(0.5 * close), 0.5)
	end
	-- lightning somewhere behind it: a breath of light, never a flash
	flashAt -= dt
	if flashAt <= 0 then
		flashAt = 4 + math.random() * 7
		if not ConserveMotion.isOn() and Quality.preset.name ~= "Low" then
			-- an effect of its own: the scene's light has one writer (LightingRig)
			local breath = flash or Instance.new("ColorCorrectionEffect")
			flash = breath
			breath.Name = "TornadoFlash"
			breath.Brightness = 0.03 -- as much as the lighting guide lets anything lift the picture
			breath.Parent = Lighting
			task.delay(Ms.seconds(FLASH_MS), function()
				breath.Brightness = 0
			end)
		end
	end
end

function TornadoFx.step(dt: number)
	local path, floorY = published()
	if path == nil then
		if up then
			park()
		end
		return
	end
	if #bands == 0 then
		make()
	end
	up = true
	clock += dt
	local now = workspace:GetServerTimeNow()
	local x, z = TornadoRules.at(path, now)
	centre = Vector3.new(x, floorY, z)
	local risen = math.clamp((now - path.startedAt) / 3, 0, 1)
	local still = ConserveMotion.isOn()
	local thin = Quality.preset.name == "Low" or Quality.relief > 1
	table.clear(parts)
	table.clear(frames)
	for i, band in bands do
		local share = (band.layer - 1) / (LAYERS - 1)
		if (thin and i % 2 == 0) or share > risen then
			table.insert(parts, band.part)
			table.insert(frames, AWAY)
			continue
		end
		-- the top lags behind the foot
		local lagX, lagZ = TornadoRules.at(path, now - share * 1.6)
		local pace = (if still then 1.1 else 3.4) * (1.5 - share)
		local turn = band.turn + clock * pace
		local radius = radiusAt(share)
		local at = Vector3.new(lagX, floorY + share * TornadoRules.HEIGHT, lagZ)
		table.insert(parts, band.part)
		table.insert(
			frames,
			CFrame.new(at)
				* CFrame.Angles(0, turn, 0)
				* CFrame.new(0, 0, radius)
				* CFrame.Angles(0.2, 0, 0.16)
		)
	end
	for i, scrap in scraps do
		table.insert(parts, scrap.part)
		if thin and i % 3 ~= 0 then
			table.insert(frames, AWAY)
			continue
		end
		local turn = scrap.turn + clock * scrap.pace * (if still then 0.5 else 1.4)
		local high = (scrap.high + clock * 6 * (i % 3 + 1)) % 66
		local far = scrap.far + high * 0.22
		table.insert(
			frames,
			CFrame.new(centre + Vector3.new(math.cos(turn) * far, 2 + high, math.sin(turn) * far))
				* CFrame.Angles(turn * 2, turn, turn * 1.3)
		)
	end
	workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	dustAt += dt
	if dustAt > 0.18 then
		dustAt = 0
		FxPool.burst("Dust", centre + Vector3.new(0, 1, 0), 14)
	end
	near(dt)
end

return TornadoFx
