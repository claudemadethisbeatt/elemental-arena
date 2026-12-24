--!strict
--[[
	Jagged lightning: golden for the Lightning-Fire contrast of the Level 250 / awakened Inferno Brawler, in whatever
	two colours the caller gives for anybody else's.
	A bolt is a handful of thin neon segments between jittered points, flickered out in well under half a
	second. Parts only (no assets), and on a preset with ribbons (Vfx/BeamFx) a soft corona round each segment. A live-part
	budget drops new bolts when the screen is already busy, and every bolt destroys itself on a timer.
]]

local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

local BeamFx = require("./BeamFx")
local Quality = require("../World/Quality")

local MAX_LIVE_PARTS = 140 -- on a preset without the fullest effects

local LightningFx = {}

LightningFx.GOLD = Color3.fromRGB(255, 214, 72)
LightningFx.WHITE_GOLD = Color3.fromRGB(255, 244, 190)

local folder: Folder? = nil
local live = 0

local function container(): Folder
	if folder and folder.Parent then
		return folder
	end
	local f = Instance.new("Folder")
	f.Name = "ElementalLightning"
	f.Parent = workspace
	folder = f
	return f
end

local function randomPerpendicular(direction: Vector3): Vector3
	local helper = if math.abs(direction.Y) > 0.9 then Vector3.xAxis else Vector3.yAxis
	local u = direction:Cross(helper).Unit
	local v = direction:Cross(u).Unit
	local angle = math.random() * math.pi * 2
	return u * math.cos(angle) + v * math.sin(angle)
end

-- One bolt from a to b. jitter is the sideways wobble in studs, segments how many pieces. `hot` is the core's colour
-- and `glow` the light round it; the Brawler's golds when they are left out.
function LightningFx.bolt(
	a: Vector3,
	b: Vector3,
	thickness: number?,
	segments: number?,
	jitter: number?,
	life: number?,
	hot: Color3?,
	glow: Color3?
)
	local delta = b - a
	local length = delta.Magnitude
	if length < 0.5 or length ~= length then
		return
	end
	local n = math.clamp(segments or 6, 2, 12)
	local full = Quality.preset.layers >= 3
	if live + n * 2 > MAX_LIVE_PARTS * (if full then 2 else 1) then
		return
	end
	local dir = delta / length
	local wobble = jitter or length * 0.12
	local thick = thickness or 0.28
	local lifetime = life or 0.18
	local points: { Vector3 } = { a }
	for i = 1, n - 1 do
		local base = a + dir * (length * i / n)
		table.insert(points, base + randomPerpendicular(dir) * (math.random() - 0.5) * 2 * wobble)
	end
	table.insert(points, b)
	for i = 1, #points - 1 do
		local p0, p1 = points[i], points[i + 1]
		local len = (p1 - p0).Magnitude
		if len > 0.05 then
			if full then
				BeamFx.show({
					from = p0,
					to = p1,
					color = glow or LightningFx.GOLD,
					width = thick * 5,
					alpha = 0.7,
					ms = lifetime * 1000,
				})
			end
			-- hot white core wrapped in a thicker golden glow
			for layer = 1, 2 do
				local seg = Instance.new("Part")
				seg.Name = "Bolt"
				seg.Anchored, seg.CanCollide, seg.CanQuery, seg.CanTouch, seg.CastShadow =
					true, false, false, false, false
				seg.Material = Enum.Material.Neon
				seg.Color = if layer == 1
					then hot or LightningFx.WHITE_GOLD
					else glow or LightningFx.GOLD
				seg.Transparency = if layer == 1 then 0 else 0.45
				local w = if layer == 1 then thick * 0.45 else thick
				seg.Size = Vector3.new(w, w, len + 0.05)
				seg.CFrame = CFrame.lookAt((p0 + p1) / 2, p1)
				seg.Parent = container()
				live += 1
				TweenService:Create(
					seg,
					TweenInfo.new(lifetime, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
					{
						Transparency = 1,
					}
				):Play()
				Debris:AddItem(seg, lifetime + 0.05)
				task.delay(lifetime + 0.06, function()
					live = math.max(0, live - 1)
				end)
			end
		end
	end
end

-- `count` bolts leaving `center` in random directions, each `reach` studs long
function LightningFx.burst(center: Vector3, reach: number, count: number, thickness: number?)
	for _ = 1, math.clamp(count, 1, 12) do
		local dir = Vector3.new(math.random() - 0.5, math.random() * 0.8 - 0.1, math.random() - 0.5)
		if dir.Magnitude > 0.05 then
			local r = reach * (0.6 + math.random() * 0.4)
			LightningFx.bolt(center, center + dir.Unit * r, thickness, 5, r * 0.14, 0.2)
		end
	end
end

-- Bolts crackling in a column, e.g. along an Awakening beam
function LightningFx.column(base: Vector3, height: number, radius: number, count: number)
	for _ = 1, math.clamp(count, 1, 6) do
		local angle = math.random() * math.pi * 2
		local r = radius * (0.5 + math.random() * 0.8)
		local y0 = math.random() * height * 0.5
		local y1 = y0 + 12 + math.random() * 40
		local x, z = math.cos(angle) * r, math.sin(angle) * r
		LightningFx.bolt(
			base + Vector3.new(x, y0, z),
			base + Vector3.new(x * 1.4, math.min(y1, height), z * 1.4),
			0.7,
			8,
			2.6,
			0.22
		)
	end
end

-- Short arcs across a character's body
function LightningFx.aroundCharacter(character: Model, count: number)
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		LightningFx.burst(root.Position, 5.5, count, 0.16)
	end
end

function LightningFx.clearAll()
	if folder then
		folder:Destroy()
		folder = nil
	end
	live = 0
end

return LightningFx
