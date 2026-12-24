--!strict
--[[
	The orange trail of a body in a hurry: the Brawler's dash and slide. It is drawn along the way the body has really
	gone, always behind it and below its shoulders, so it says where a fighter came from and never hides one:

	  the push    a fan of short strokes and a puff of dust where the back foot left the ground
	  the ribbon  one band, hot at the body and dark at its end, that shortens as the body slows
	  the wind    thin level streaks to either side, as long as the body is fast
	  the sparks  a few, small, thrown back

	Everything comes from pools (Vfx/FxParts, Vfx/BeamFx, World/FxPool): a preset without ribbons gets a line in its place,
	and a frame rate under strain (World/Quality.extra) loses the wind and the sparks first, the ribbon never.
]]

local RunService = game:GetService("RunService")

local BeamFx = require("./BeamFx")
local FxParts = require("./FxParts")
local FxPool = require("../World/FxPool")
local OwnerLook = require("./OwnerLook")
local Quality = require("../World/Quality")

type Run = {
	root: BasePart,
	look: OwnerLook.Look,
	endsAt: number,
	low: number, -- how far below the middle of the body the ribbon lies
	last: Vector3,
	owed: number,
	beat: number,
}

local EmberTrail = {}

local HOT = Color3.fromRGB(255, 196, 92)
local ORANGE = Color3.fromRGB(255, 122, 30)
local DEEP = Color3.fromRGB(196, 44, 24)
local EVERY = 0.035 -- seconds between two pieces of the ribbon
local RIBBON_MS = 240
local BEHIND = 1.1 -- studs: nothing is drawn nearer the body than this
local FAST = 70 -- studs a second at which the wind is longest
local FEET = Vector3.new(0, -2.7, 0)

local runs: { [Model]: Run } = {}
local stepping: RBXScriptConnection? = nil

local function flat(vector: Vector3): Vector3
	return vector * Vector3.new(1, 0, 1)
end

-- The foot that pushes off: strokes on the ground that fan out backward, over in a moment.
local function push(root: BasePart, way: Vector3, look: OwnerLook.Look)
	local at = root.Position + FEET - way * 0.8
	local side = way:Cross(Vector3.yAxis)
	for i = -1, 1 do
		local out = (-way + side * i * 0.7).Unit
		FxParts.bar(
			at + out * 0.5,
			at + out * (if i == 0 then 3 else 2.2),
			if i == 0 then 0.16 else 0.1,
			look.tint(if i == 0 then HOT else ORANGE),
			170,
			OwnerLook.fade(look, 0.15)
		)
	end
	FxPool.burst("Dust", at, 3, nil, -way)
end

local function piece(run: Run)
	local root, look = run.root, run.look
	local here = root.Position + Vector3.new(0, -run.low, 0)
	local gone = here - run.last
	local length = flat(gone).Magnitude
	if length < 0.4 or length > 30 then
		run.last = here -- standing still, or put somewhere else: no line from there to here
		return
	end
	local way = flat(gone).Unit
	local from, to = here - way * BEHIND, run.last - way * BEHIND
	run.last = here
	run.beat += 1
	local pace = math.clamp(length / EVERY / FAST, 0.25, 1)
	if Quality.preset.effectBeams > 0 then
		BeamFx.show({
			from = from,
			to = to,
			color = look.tint(HOT):Lerp(look.tint(ORANGE), 0.5),
			tail = look.tint(DEEP),
			width = 1.05 * pace + 0.25,
			widthEnd = 0.7 * pace + 0.1,
			alpha = OwnerLook.fade(look, 0.45),
			ms = RIBBON_MS,
		})
	else
		FxParts.bar(from, to, 0.2, look.tint(ORANGE), RIBBON_MS, OwnerLook.fade(look, 0.35))
	end
	if Quality.relief >= 2 then
		return
	end
	local side = way:Cross(Vector3.yAxis)
	if run.beat % 2 == 1 then
		local which = if run.beat % 4 == 1 then 1 else -1
		local at = from + side * which * (0.9 + math.random() * 0.4)
		at += Vector3.new(0, math.random() * 1.2 - 0.3, 0)
		FxParts.bar(
			at,
			at - way * (1.4 + 2.8 * pace),
			0.06,
			look.tint(HOT),
			130,
			OwnerLook.fade(look, 0.25)
		)
	end
	if run.beat % 3 == 0 and Quality.relief < 1 then
		local start = from + side * (math.random() - 0.5) * 1.4
		FxParts.show({
			shape = "Block",
			color = look.tint(HOT),
			from = CFrame.new(start) * CFrame.Angles(math.random() * 3, 0, math.random() * 3),
			to = CFrame.new(start - way * 1.6 + Vector3.new(0, 0.9 + math.random(), 0)),
			size = Vector3.one * 0.13,
			grow = Vector3.one * 0.03,
			alpha = OwnerLook.fade(look, 0.05),
			ms = 260,
		})
	end
end

local function step(dt: number)
	local now = os.clock()
	for character, run in runs do
		if
			now >= run.endsAt
			or character.Parent == nil
			or not run.root:IsDescendantOf(workspace)
		then
			runs[character] = nil
			continue
		end
		run.owed += dt
		if run.owed >= EVERY then
			run.owed = 0
			piece(run)
		end
	end
	if next(runs) == nil and stepping then
		stepping:Disconnect()
		stepping = nil
	end
end

-- Draw it behind `character`, who sets off along `way`, for `seconds`. `low`: along the ground, for a slide.
function EmberTrail.run(character: Model, way: Vector3, seconds: number, low: boolean?)
	local root = character:FindFirstChild("HumanoidRootPart")
	local along = flat(way)
	if not (root and root:IsA("BasePart")) or along.Magnitude < 0.1 then
		return
	end
	local look = OwnerLook.of(character)
	local under = if low then 2.1 else 0.6
	push(root, along.Unit, look)
	runs[character] = {
		root = root,
		look = look,
		endsAt = os.clock() + seconds,
		low = under,
		last = root.Position + Vector3.new(0, -under, 0),
		owed = 0,
		beat = 0,
	}
	if stepping == nil then
		stepping = RunService.Heartbeat:Connect(step)
	end
end

-- What was cut short leaves no trail.
function EmberTrail.stop(character: Model)
	runs[character] = nil
end

function EmberTrail.count(): number
	local n = 0
	for _ in runs do
		n += 1
	end
	return n
end

function EmberTrail.clearAll()
	table.clear(runs)
	if stepping then
		stepping:Disconnect()
		stepping = nil
	end
end

return EmberTrail
