--!strict
--[[
	Craters and scorch marks. Each scar is a pooled set of thin pieces laid on the surface that was hit, along its
	normal: a scorched core, crooked radial cracks, heaved rubble and a glow that cools. The preset caps how many
	exist; a new one over the cap replaces the oldest. Slots sit at slightly different heights, so overlapping
	scars never share a plane.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FxPool = require("./FxPool")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Quality = require("./Quality")
local Timings = require(ReplicatedStorage.Shared.Config.Timings)

local CRACKS = 9
local RUBBLE = 7
local LIFE = Ms.seconds(Timings.scarMs)
local FADE = Ms.seconds(Timings.scarFadeMs)
local GLOW = Ms.seconds(3200) -- how long the cracks take to cool

type Slot = {
	core: Part,
	cracks: { Part },
	glows: { Part },
	rubble: { Part },
	age: number,
	bornAt: number,
	live: boolean,
	heat: number,
	lift: number,
}

local GroundScars = {}

local folder: Instance
local slots: { Slot } = {}
local sinceFade = 0

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.IgnoreWater = true
params.RespectCanCollide = true -- decoration and effects are looked through

function GroundScars.start(parent: Instance)
	folder = parent
end

local function piece(name: string, material: Enum.Material, color: Color3): Part
	local part = FxPool.plain(name)
	part.Material = material
	part.Color = color
	part.Transparency = 1
	part.Parent = folder
	return part
end

local function newSlot(index: number): Slot
	local core = piece("ScarCore", Enum.Material.Slate, Color3.fromRGB(34, 28, 30))
	core.Shape = Enum.PartType.Cylinder
	local slot: Slot = {
		core = core,
		cracks = {},
		glows = {},
		rubble = {},
		age = 0,
		bornAt = 0,
		live = false,
		heat = 0,
		lift = 0.05 + (index % 8) * 0.024,
	}
	for _ = 1, CRACKS do
		table.insert(
			slot.cracks,
			piece("ScarCrack", Enum.Material.Slate, Color3.fromRGB(26, 22, 26))
		)
		table.insert(
			slot.glows,
			piece("ScarGlow", Enum.Material.Neon, Color3.fromRGB(255, 120, 44))
		)
	end
	for _ = 1, RUBBLE do
		table.insert(
			slot.rubble,
			piece("ScarRubble", Enum.Material.Slate, Color3.fromRGB(96, 90, 92))
		)
	end
	return slot
end

-- Places where scars stay for as long as somebody keeps them (a duel's floor).
local keeping: { [{}]: { at: Vector3, radius: number, since: number } } = {}

local function kept(slot: Slot): boolean
	local at = slot.core.CFrame.Position
	for _, place in keeping do
		if slot.bornAt >= place.since and (at - place.at).Magnitude < place.radius then
			return true
		end
	end
	return false
end

-- Keep every scar made from now on within `radius` of `at` until the returned function is called; then they fade like
-- the rest.
function GroundScars.keep(at: Vector3, radius: number): () -> ()
	local key = {}
	keeping[key] = { at = at, radius = radius, since = os.clock() }
	return function()
		keeping[key] = nil
	end
end

local function take(): Slot
	local cap = Quality.preset.maxScars
	local oldest: Slot? = nil
	local live = 0
	for _, slot in slots do
		if slot.live then
			live += 1
			if oldest == nil or slot.age > (oldest :: Slot).age then
				oldest = slot
			end
		end
	end
	if live >= cap and oldest then
		return oldest
	end
	for _, slot in slots do
		if not slot.live then
			return slot
		end
	end
	local made = newSlot(#slots)
	table.insert(slots, made)
	return made
end

-- Stamp a scar on whatever is under `at`. Returns where it landed, or nil over water or empty air.
function GroundScars.stamp(
	at: Vector3,
	radius: number,
	heat: number,
	ignore: { Instance }
): RaycastResult?
	params.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(at + Vector3.new(0, 1, 0), Vector3.new(0, -12, 0), params)
	if not hit or hit.Normal.Y < 0.35 then
		return nil
	end
	local slot = take()
	slot.age = 0
	slot.bornAt = os.clock()
	slot.live = true
	slot.heat = heat
	local up = hit.Normal
	local side = if math.abs(up.X) > 0.9 then Vector3.zAxis else Vector3.xAxis
	local right = side:Cross(up).Unit
	local frame = CFrame.fromMatrix(hit.Position + up * slot.lift, right, up)
		* CFrame.Angles(0, math.random() * 6.28, 0)

	slot.core.Size = Vector3.new(0.06, radius * 0.85, radius * 0.85)
	slot.core.CFrame = frame * CFrame.new(0, -0.02, 0) * CFrame.Angles(0, 0, math.pi / 2)
	slot.core.Transparency = 0.35
	for i = 1, CRACKS do
		local turn = (i + math.random() * 0.5) / CRACKS * math.pi * 2
		local long = radius * (0.55 + math.random() * 0.5)
		local arm = frame
			* CFrame.Angles(0, turn, 0)
			* CFrame.new(0, i % 2 * 0.012, -radius * 0.12 - long / 2)
			* CFrame.Angles(0, (math.random() - 0.5) * 0.35, 0)
		slot.cracks[i].Size = Vector3.new(radius * (0.05 + math.random() * 0.05), 0.08, long)
		slot.cracks[i].CFrame = arm
		slot.cracks[i].Transparency = 0.05
		slot.glows[i].Size = Vector3.new(radius * 0.018 + 0.03, 0.09, long * 0.72)
		slot.glows[i].CFrame = arm * CFrame.new(0, 0.012, long * 0.1)
		slot.glows[i].Transparency = if heat > 0 then 0.1 else 1
	end
	local stone = hit.Material
	local tint = if hit.Instance:IsA("Terrain")
		then workspace.Terrain:GetMaterialColor(stone)
		else (hit.Instance :: BasePart).Color
	for i, rock in slot.rubble do
		local turn = (i + math.random() * 0.6) / RUBBLE * math.pi * 2
		local big = radius * (0.09 + math.random() * 0.1)
		rock.Size = Vector3.new(big * 1.3, big, big * 1.1)
		rock.CFrame = frame
			* CFrame.Angles(0, turn, 0)
			* CFrame.new(0, big * 0.12, -radius * (0.72 + math.random() * 0.25))
			* CFrame.Angles(0.5 + math.random() * 0.5, math.random() * 3, math.random())
		rock.Color = tint
		rock.Transparency = if radius > 3 then 0 else 1
	end
	return hit
end

function GroundScars.step(dt: number)
	sinceFade += dt
	if sinceFade < 0.08 then
		return
	end
	local passed = sinceFade
	sinceFade = 0
	for _, slot in slots do
		if slot.live then
			slot.age += passed
			if next(keeping) and slot.age > LIFE - FADE and kept(slot) then
				slot.age = LIFE - FADE -- cooled, but not going
			end
			local cooled = math.clamp(slot.age / GLOW, 0, 1)
			local gone = math.clamp((slot.age - (LIFE - FADE)) / FADE, 0, 1)
			if slot.heat > 0 and slot.age < GLOW + 0.3 then
				for _, glow in slot.glows do
					glow.Transparency = 0.1 + 0.9 * cooled
				end
			end
			if gone > 0 then
				slot.core.Transparency = 0.35 + 0.65 * gone
				for _, crack in slot.cracks do
					crack.Transparency = 0.05 + 0.95 * gone
				end
				for _, rock in slot.rubble do
					rock.Transparency = math.max(rock.Transparency, gone)
				end
			end
			if gone >= 1 then
				slot.live = false
			end
		end
	end
end

return GroundScars
