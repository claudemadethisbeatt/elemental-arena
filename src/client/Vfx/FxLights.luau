--!strict
--[[
	Light that a blow, a cast or an Awakening throws on what stands round it: real light, on stone, bark and ground. A few
	lamps made once and lent out, the oldest taken back when all are lit; the preset says how many (`combatLights`, none on
	Low) and whether the strongest of them cast shadows. One loop dims them, and it stops when none is lit.

	A flash is one swell and one fall, never a flicker, and half as strong under reduced motion.
]]

local RunService = game:GetService("RunService")

local ConserveMotion = require("../Settings/ConserveMotion")
local Quality = require("../World/Quality")

export type Spec = {
	at: Vector3,
	color: Color3,
	range: number,
	brightness: number,
	ms: number,
	waitMs: number?,
	rise: number?, -- the share of its time it takes to come up; 0.12 when left out
	opacity: number?, -- how solid the viewer has other people's effects drawn
}
type Lamp = { part: Part, light: PointLight, spec: Spec?, bornAt: number }

local FxLights = {}

FxLights.BRIGHTEST = 6 -- nothing turns the ground white
FxLights.WIDEST = 60 -- the engine's own limit
local FAR = 260 -- studs from the camera: beyond, nobody sees what it falls on
local SHADOWED = 3 -- lamps of the showcase that cast shadows

local folder: Folder? = nil
local lamps: { Lamp } = {}
local nextLamp = 0
local stepping: RBXScriptConnection? = nil

local function put(out: Lamp)
	out.spec = nil
	out.light.Enabled = false
end

local function step()
	local now = os.clock()
	local lit = false
	for _, lamp in lamps do
		local spec = lamp.spec
		if not spec then
			continue
		end
		local t = (now - lamp.bornAt) * 1000 / spec.ms
		if t >= 1 then
			put(lamp)
			continue
		end
		lit = true
		if t >= 0 then
			local rise = spec.rise or 0.12
			local share = if t < rise then t / rise else 1 - (t - rise) / (1 - rise)
			lamp.light.Brightness = spec.brightness * share * share
			lamp.light.Enabled = true
		end
	end
	if not lit and stepping then
		stepping:Disconnect()
		stepping = nil
	end
end

local function lampOf(index: number): Lamp
	local known = lamps[index]
	if known then
		return known
	end
	local home = folder
	if home == nil or home.Parent == nil then
		local made = Instance.new("Folder")
		made.Name = "ElementalFxLights"
		made.Parent = workspace
		folder = made
		home = made
	end
	local part = Instance.new("Part")
	part.Name = "Lamp"
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow =
		true, false, false, false, false
	part.Transparency = 1
	part.Size = Vector3.one * 0.2
	part.Parent = home
	local light = Instance.new("PointLight")
	light.Enabled = false
	light.Parent = part
	local made: Lamp = { part = part, light = light, spec = nil, bornAt = 0 }
	lamps[index] = made
	return made
end

function FxLights.flash(spec: Spec)
	local most = Quality.preset.combatLights
	local camera = workspace.CurrentCamera
	if most <= 0 or not camera or (camera.CFrame.Position - spec.at).Magnitude > FAR then
		return
	end
	nextLamp = nextLamp % most + 1
	local lamp = lampOf(nextLamp)
	local copy = table.clone(spec)
	copy.brightness = math.min(FxLights.BRIGHTEST, spec.brightness)
		* (spec.opacity or 1)
		* (if ConserveMotion.isOn() then 0.5 else 1)
	lamp.spec = copy
	lamp.bornAt = os.clock() + (spec.waitMs or 0) / 1000
	lamp.part.CFrame = CFrame.new(spec.at)
	lamp.light.Enabled = false
	lamp.light.Color = spec.color
	lamp.light.Range = math.min(FxLights.WIDEST, spec.range)
	lamp.light.Shadows = Quality.preset.lightShadows and nextLamp <= SHADOWED
	if not stepping then
		stepping = RunService.Heartbeat:Connect(Quality.paced(step))
	end
end

-- How many are lit or about to be, and how many were made.
function FxLights.counts(): (number, number)
	local lit = 0
	for _, lamp in lamps do
		lit += if lamp.spec then 1 else 0
	end
	return lit, #lamps
end

function FxLights.clearAll()
	if stepping then
		stepping:Disconnect()
		stepping = nil
	end
	if folder then
		folder:Destroy()
		folder = nil
	end
	table.clear(lamps)
	nextLamp = 0
end

return FxLights
