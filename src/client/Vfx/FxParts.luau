--!strict
--[[
	One ring of glowing parts for every short shape the class effects draw: blocks, bars, rings, pillars, shards. The parts
	are made once and used again, oldest first when all are busy, and one loop moves them, so a long fight makes no
	instance, no tween and no thread. The size of the ring is the graphics preset's (`effectParts`); what a lower preset has
	no use for is given up as soon as it is not shown.
]]

local RunService = game:GetService("RunService")

local Quality = require("../World/Quality")

export type Ease = "out" | "in" | "line"
export type Spec = {
	shape: "Block" | "Ball" | "Cylinder" | "Wedge",
	color: Color3,
	from: CFrame,
	to: CFrame?,
	size: Vector3,
	grow: Vector3?, -- the size at the end
	alpha: number?, -- transparency at birth
	ms: number,
	waitMs: number?, -- born this much later
	ease: Ease?,
	material: Enum.Material?,
}
type Slot = { part: Part, spec: Spec?, bornAt: number }

local FxParts = {}

FxParts.MOST = 220 -- on High: a burst of moves and the ghosts of two dashes together
local AWAY = CFrame.new(0, -900, 0)

local folder: Folder? = nil
local slots: { Slot } = {}
local nextSlot = 0
local busy = 0
local stepping: RBXScriptConnection? = nil

local EASE: { [string]: (number) -> number } = {
	out = function(t)
		return 1 - (1 - t) ^ 3
	end,
	["in"] = function(t)
		return t * t
	end,
	line = function(t)
		return t
	end,
}

local function put(slot: Slot, spec: Spec, t: number)
	local eased = EASE[spec.ease or "out"](t)
	local part = slot.part
	part.CFrame = if spec.to then spec.from:Lerp(spec.to, eased) else spec.from
	part.Size = if spec.grow then spec.size:Lerp(spec.grow, eased) else spec.size
	local alpha = spec.alpha or 0.1
	part.Transparency = alpha + (1 - alpha) * t * t
end

local function rest(slot: Slot)
	slot.spec = nil
	slot.part.CFrame = AWAY
	slot.part.Transparency = 1
	busy -= 1
end

local function limit(): number
	return Quality.preset.effectParts
end

local function step()
	local now = os.clock()
	for _, slot in slots do
		local spec = slot.spec
		if spec and now >= slot.bornAt then
			local t = (now - slot.bornAt) * 1000 / spec.ms
			if t >= 1 then
				rest(slot)
			else
				put(slot, spec, t)
			end
		end
	end
	while #slots > limit() and slots[#slots].spec == nil do
		(table.remove(slots) :: Slot).part:Destroy()
	end
	if busy <= 0 and stepping then
		stepping:Disconnect()
		stepping = nil
	end
end

local function make(): Slot
	local home = folder
	if home == nil or home.Parent == nil then
		local made = Instance.new("Folder")
		made.Name = "ElementalFxParts"
		made.Parent = workspace
		folder = made
		home = made
	end
	local part = Instance.new("Part")
	part.Name = "Fx"
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow =
		true, false, false, false, false
	part.CFrame = AWAY
	part.Transparency = 1
	part.Parent = home
	return { part = part, spec = nil, bornAt = 0 }
end

function FxParts.show(spec: Spec)
	nextSlot = nextSlot % limit() + 1
	local slot = slots[nextSlot]
	if slot == nil then
		slot = make()
		slots[nextSlot] = slot
	end
	if slot.spec == nil then
		busy += 1
	end
	slot.spec = spec
	slot.bornAt = os.clock() + (spec.waitMs or 0) / 1000
	local part = slot.part
	part.Shape = (Enum.PartType :: any)[spec.shape]
	part.Color = spec.color
	part.Material = spec.material or Enum.Material.Neon
	part.Transparency = 1
	if (spec.waitMs or 0) <= 0 then
		put(slot, spec, 0)
	end
	if not stepping then
		stepping = RunService.Heartbeat:Connect(Quality.paced(step))
	end
end

-- A thin bar between two points.
function FxParts.bar(
	a: Vector3,
	b: Vector3,
	thick: number,
	color: Color3,
	ms: number,
	alpha: number?,
	waitMs: number?
)
	local along = b - a
	if along.Magnitude < 0.05 then
		return
	end
	FxParts.show({
		shape = "Block",
		color = color,
		from = CFrame.lookAt((a + b) / 2, b),
		size = Vector3.new(thick, thick, along.Magnitude),
		grow = Vector3.new(thick * 0.2, thick * 0.2, along.Magnitude),
		alpha = alpha,
		ms = ms,
		waitMs = waitMs,
	})
end

-- A flat disc opening on the ground.
function FxParts.ring(
	at: Vector3,
	radius: number,
	color: Color3,
	ms: number,
	alpha: number?,
	waitMs: number?
)
	FxParts.show({
		shape = "Cylinder",
		color = color,
		from = CFrame.new(at) * CFrame.Angles(0, 0, math.pi / 2),
		size = Vector3.new(0.3, 1, 1),
		grow = Vector3.new(0.05, radius * 2, radius * 2),
		alpha = alpha or 0.35,
		ms = ms,
		waitMs = waitMs,
	})
end

-- A standing column that thins as it goes.
function FxParts.pillar(
	at: Vector3,
	height: number,
	width: number,
	color: Color3,
	ms: number,
	alpha: number?,
	waitMs: number?
)
	local frame = CFrame.new(at + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	FxParts.show({
		shape = "Cylinder",
		color = color,
		from = frame,
		size = Vector3.new(height, width, width),
		grow = Vector3.new(height, width * 0.1, width * 0.1),
		alpha = alpha,
		ms = ms,
		waitMs = waitMs,
	})
end

function FxParts.counts(): (number, number)
	return #slots, busy
end

function FxParts.clearAll()
	if stepping then
		stepping:Disconnect()
		stepping = nil
	end
	if folder then
		folder:Destroy()
		folder = nil
	end
	table.clear(slots)
	nextSlot, busy = 0, 0
end

return FxParts
