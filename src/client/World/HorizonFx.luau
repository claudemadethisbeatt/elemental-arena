--!strict
--[[
	Somebody Awakens on the other side of the valley, and one sees it: a thin column of their class's light over the hills
	and a ring running out from its foot. It stands for as long as their Awakening does and goes with it, with them, or as
	one comes near enough to see the thing itself (Vfx/UltPresentation).

	A few columns, made once and used again. Nothing here is solid or found by a ray, and nothing touches the light or the
	colour of anybody's screen.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FxPool = require("./FxPool")
local OwnerLook = require("../Vfx/OwnerLook")
local Palette = require("../Hud/Palette")
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local Quality = require("./Quality")

type Beam = {
	core: Part,
	halo: Part,
	player: Player?,
	shown: number, -- 0..1
	at: Vector3,
	ringAt: number,
	glow: Color3,
}

local HorizonFx = {}

HorizonFx.MOST = 4
HorizonFx.FAR = 150 -- studs from the camera: nearer than this one sees the Awakening itself
local HYSTERESIS = 20
local LOOK_EVERY = 0.2
local HEIGHT = 420
local RISE, FALL = 0.5, 0.9 -- seconds
local RING_EVERY = 5

local parent: Instance? = nil
local beams: { Beam } = {}
local looked = 0

function HorizonFx.start(effects: Instance)
	parent = effects
end

local function shaft(name: string): Part
	local part = FxPool.plain(name)
	part.Shape = Enum.PartType.Cylinder
	part.Material = Enum.Material.Neon
	part.Transparency = 1
	part.Parent = parent
	return part
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function awakened(player: Player): boolean
	local character = player.Character
	local untilTime = character and character:GetAttribute(Presentation.awakeningUntilAttribute())
	return player.Parent ~= nil
		and type(untilTime) == "number"
		and untilTime > workspace:GetServerTimeNow()
		and (character :: Model):GetAttribute("CombatState") ~= "Dead"
end

local function beamOf(player: Player): Beam?
	for _, beam in beams do
		if beam.player == player then
			return beam
		end
	end
	return nil
end

local function take(): Beam?
	for _, beam in beams do
		if beam.player == nil and beam.shown <= 0 then
			return beam
		end
	end
	if #beams >= HorizonFx.MOST then
		return nil
	end
	local made: Beam = {
		core = shaft("HorizonCore"),
		halo = shaft("HorizonHalo"),
		player = nil,
		shown = 0,
		at = Vector3.zero,
		ringAt = 0,
		glow = Color3.new(1, 1, 1),
	}
	table.insert(beams, made)
	return made
end

local function look(eye: Vector3, now: number)
	for _, beam in beams do
		local player = beam.player
		if player then
			local root = rootOf(player)
			if
				not awakened(player)
				or not root
				or (root.Position - eye).Magnitude < HorizonFx.FAR - HYSTERESIS
			then
				beam.player = nil -- it fades from here on
			else
				beam.at = root.Position - Vector3.new(0, 3, 0)
			end
		end
	end
	for _, player in Players:GetPlayers() do
		if player == Players.LocalPlayer or not awakened(player) or beamOf(player) then
			continue
		end
		local root = rootOf(player)
		if not root or (root.Position - eye).Magnitude < HorizonFx.FAR then
			continue
		end
		local beam = take()
		if not beam then
			return
		end
		local accent = Palette.accent(OwnerLook.classOf(player.Character :: Model))
		beam.player = player
		beam.at = root.Position - Vector3.new(0, 3, 0)
		beam.ringAt = now
		beam.glow = accent.glow
		beam.core.Color = accent.core
		beam.halo.Color = accent.glow
	end
end

function HorizonFx.step(dt: number)
	local camera = workspace.CurrentCamera
	if not camera or not parent then
		return
	end
	local now = os.clock()
	local eye = camera.CFrame.Position
	looked += dt
	if looked >= LOOK_EVERY then
		looked = 0
		look(eye, now)
	end
	for _, beam in beams do
		local on = beam.player ~= nil
		if not on and beam.shown <= 0 then
			continue
		end
		beam.shown = if on
			then math.min(1, beam.shown + dt / RISE)
			else math.max(0, beam.shown - dt / FALL)
		-- as wide on the screen from everywhere, within reason
		local far = (beam.at - eye).Magnitude
		local wide = math.clamp(far * 0.008, 1.2, 6) * (0.4 + 0.6 * beam.shown)
		local tall = HEIGHT * (if on then 1 - (1 - beam.shown) ^ 3 else 1)
		local breath = 0.05 * math.sin(now * 2.1)
		local frame = CFrame.new(beam.at + Vector3.new(0, tall / 2, 0))
			* CFrame.Angles(0, 0, math.pi / 2)
		beam.core.Size = Vector3.new(tall, wide * 0.35, wide * 0.35)
		beam.halo.Size = Vector3.new(tall, wide, wide)
		beam.core.CFrame, beam.halo.CFrame = frame, frame
		beam.core.Transparency = 1 - (0.55 + breath) * beam.shown
		beam.halo.Transparency = 1 - (0.16 + breath * 0.5) * beam.shown
		if on and now >= beam.ringAt and Quality.preset.trails then
			beam.ringAt = now + RING_EVERY
			FxPool.ring({
				frame = CFrame.new(beam.at + Vector3.new(0, 5, 0)),
				from = 8,
				to = 130,
				ms = 2600,
				width = math.clamp(far * 0.006, 1.2, 4),
				height = 1.4,
				color = beam.glow,
				alpha = 0.55,
				neon = true,
			})
		end
	end
end

-- How many columns stand now, and how many parts there are for them.
function HorizonFx.count(): (number, number)
	local n = 0
	for _, beam in beams do
		n += if beam.shown > 0 then 1 else 0
	end
	return n, #beams * 2
end

function HorizonFx.clearAll()
	for _, beam in beams do
		beam.core:Destroy()
		beam.halo:Destroy()
	end
	table.clear(beams)
	parent = nil
end

return HorizonFx
