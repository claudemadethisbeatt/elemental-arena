--!strict
--[[
	Ribbons of light: a soft band between two places that always faces the eye, straight or bowed, and fades along its
	length. Parts (Vfx/FxParts) are the hard shapes of an effect, its core; this is what is round and between them: the halo
	of a bolt, a sheet of flame, a trail that is drawn inward. Engine beams without a texture.

	Made once, used in turn, the oldest first; the preset says how many (`effectBeams`, none on Low and Medium).
]]

local RunService = game:GetService("RunService")

local Quality = require("../World/Quality")

export type Spec = {
	from: Vector3,
	to: Vector3,
	color: Color3,
	tail: Color3?, -- its colour at `to`
	width: number,
	widthEnd: number?,
	alpha: number, -- transparency where it is most solid
	ms: number,
	waitMs: number?,
	bow: Vector3?, -- how far, and which way, it leaves the straight line
	draw: ("out" | "in")?, -- it grows from `from`, or is drawn into `to`
}
type Slot = { a: Attachment, b: Attachment, beam: Beam, spec: Spec?, bornAt: number }

local BeamFx = {}

local folder: Folder? = nil
local host: Part? = nil
local slots: { Slot } = {}
local nextSlot = 0
local stepping: RBXScriptConnection? = nil

local function at(attachment: Attachment, place: Vector3, along: Vector3)
	-- a beam leaves an attachment along its X axis
	local side = if math.abs(along.Unit.Y) > 0.95 then Vector3.xAxis else Vector3.yAxis
	attachment.CFrame =
		CFrame.fromMatrix(place, along.Unit, side:Cross(along).Unit:Cross(along).Unit)
end

local function put(slot: Slot, spec: Spec, t: number)
	local from, to = spec.from, spec.to
	local eased = 1 - (1 - t) ^ 3
	if spec.draw == "out" then
		to = from:Lerp(to, math.max(0.05, eased))
	elseif spec.draw == "in" then
		from = from:Lerp(to, math.min(0.95, t * t))
	end
	local along = to - from
	if along.Magnitude < 0.05 then
		slot.beam.Enabled = false
		return
	end
	local bow = spec.bow or Vector3.zero
	local first, last = along / 3 + bow, along / 3 - bow
	at(slot.a, from, first)
	at(slot.b, to, last)
	slot.beam.CurveSize0 = first.Magnitude
	slot.beam.CurveSize1 = last.Magnitude
	local thin = 1 - 0.7 * t
	slot.beam.Width0 = spec.width * thin
	slot.beam.Width1 = (spec.widthEnd or spec.width) * thin
	local alpha = spec.alpha + (1 - spec.alpha) * t * t
	slot.beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, math.min(1, alpha + 0.25 * (1 - alpha))),
		NumberSequenceKeypoint.new(0.3, alpha),
		NumberSequenceKeypoint.new(1, 1 - (1 - alpha) * 0.35),
	})
	slot.beam.Enabled = true
end

local function step()
	local now = os.clock()
	local busy = false
	for _, slot in slots do
		local spec = slot.spec
		if not spec then
			continue
		end
		local t = (now - slot.bornAt) * 1000 / spec.ms
		if t >= 1 then
			slot.spec = nil
			slot.beam.Enabled = false
			continue
		end
		busy = true
		if t >= 0 then
			put(slot, spec, t)
		end
	end
	if not busy and stepping then
		stepping:Disconnect()
		stepping = nil
	end
end

local function slotOf(index: number): Slot
	local known = slots[index]
	if known then
		return known
	end
	local home = host
	if home == nil or home.Parent == nil then
		local f = Instance.new("Folder")
		f.Name = "ElementalBeams"
		f.Parent = workspace
		folder = f
		local part = Instance.new("Part")
		part.Name = "BeamHost"
		part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow =
			true, false, false, false, false
		part.Transparency = 1
		part.Size = Vector3.one
		part.CFrame = CFrame.new() -- so that an attachment's own place is its place in the world
		part.Parent = f
		host = part
		home = part
	end
	local a, b = Instance.new("Attachment"), Instance.new("Attachment")
	a.Parent, b.Parent = home, home
	local beam = Instance.new("Beam")
	beam.Attachment0, beam.Attachment1 = a, b
	beam.FaceCamera = true
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.Segments = 12
	beam.Enabled = false
	beam.Parent = home
	local made: Slot = { a = a, b = b, beam = beam, spec = nil, bornAt = 0 }
	slots[index] = made
	return made
end

function BeamFx.show(spec: Spec)
	local most = Quality.preset.effectBeams
	if most <= 0 or (spec.to - spec.from).Magnitude < 0.05 then
		return
	end
	nextSlot = nextSlot % most + 1
	local slot = slotOf(nextSlot)
	slot.spec = spec
	slot.bornAt = os.clock() + (spec.waitMs or 0) / 1000
	slot.beam.Enabled = false
	slot.beam.Color = ColorSequence.new(spec.color, spec.tail or spec.color)
	if (spec.waitMs or 0) <= 0 then
		put(slot, spec, 0)
	end
	if not stepping then
		stepping = RunService.Heartbeat:Connect(Quality.paced(step))
	end
end

-- How many are shown or about to be, and how many were made.
function BeamFx.counts(): (number, number)
	local busy = 0
	for _, slot in slots do
		busy += if slot.spec then 1 else 0
	end
	return busy, #slots
end

function BeamFx.clearAll()
	if stepping then
		stepping:Disconnect()
		stepping = nil
	end
	if folder then
		folder:Destroy()
		folder = nil
	end
	host = nil
	table.clear(slots)
	nextSlot = 0
end

return BeamFx
