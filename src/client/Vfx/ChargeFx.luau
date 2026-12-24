--!strict
--[[
	Charging, as everybody sees it: while a fighter gathers energy (R held, CombatState "Charging"), power is drawn in from
	the ground around it, and each class draws it in its own way.

	  Inferno  embers wind up out of cracked ground into the fists, and the ground glows hotter
	  Volt     arcs snap from the ground to the raised hands, never quite on the beat
	  Rime     a frost ring closes in, perfectly even, and slivers fly level to the palms
	  Dawn     rings of light settle inward and slow motes rise, one breath at a time

	The longer it is held, the nearer the pulses come and the higher the hum (the loop is Feedback/Sounds'). One loop runs
	every charge; the shapes are Vfx/FxParts', so a charge makes no instance. The local fighter's begins on the press
	(CombatActions), the others' with the server's word; every one ends when the state does.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local FloorFx = require("./FloorFx")
local FxParts = require("./FxParts")
local FxTint = require("./FxTint")
local GroundFx = require("./GroundFx")
local OwnerLook = require("./OwnerLook")
local Rig = require("../Feedback/Rig")

type Ink = { core: Color3, glow: Color3, accent: Color3, alpha: number }
type Charge = {
	root: BasePart,
	ground: Vector3,
	since: number,
	nextAt: number,
	beat: number,
	seenAt: number, -- when the state last read Charging, or the press
}
-- One pulse of a class: `heat` is how long it has been held, 0 to 1. Returns the milliseconds to the next.
type Pulse = (character: Model, charge: Charge, ink: Ink, heat: number) -> number

local FULL_HEAT = 5 -- seconds of holding until the pulses are at their quickest
local GRACE = 0.45 -- the server's word may take this long to arrive
local MOST = 6 -- charges drawn at once, the nearest events first come

local ChargeFx = {}

local charges: { [Model]: Charge } = {}
local stepping: RBXScriptConnection? = nil

local function hand(character: Model, charge: Charge, side: string): Vector3
	local point = Rig.point(character, side .. "Hand")
	return if point then point.WorldPosition else charge.root.Position + Vector3.yAxis * 0.5
end

local function around(charge: Charge, angle: number, radius: number): Vector3
	return charge.ground + Vector3.new(math.cos(angle) * radius, 0.15, math.sin(angle) * radius)
end

-- A ring on the ground that closes on the fighter.
local function draw(charge: Charge, radius: number, color: Color3, ms: number, alpha: number)
	FxParts.show({
		shape = "Cylinder",
		color = color,
		from = CFrame.new(charge.ground + Vector3.yAxis * 0.12) * CFrame.Angles(0, 0, math.pi / 2),
		size = Vector3.new(0.05, radius * 2, radius * 2),
		grow = Vector3.new(0.12, 2.4, 2.4),
		alpha = alpha,
		ms = ms,
		ease = "in",
		material = Enum.Material.ForceField,
	})
end

local function mote(
	from: Vector3,
	to: Vector3,
	size: number,
	color: Color3,
	ms: number,
	wait: number,
	ease: FxParts.Ease,
	alpha: number,
	shape: "Block" | "Ball" | "Wedge"
)
	local turn = CFrame.Angles(math.random() * 6, math.random() * 6, 0)
	FxParts.show({
		shape = shape,
		color = color,
		from = CFrame.new(from) * turn,
		to = CFrame.new(to) * turn * CFrame.Angles(1.6, 1.6, 0),
		size = Vector3.one * size,
		grow = Vector3.one * size * 0.25,
		alpha = alpha,
		ms = ms,
		waitMs = wait,
		ease = ease,
	})
end

local PULSES: { [string]: Pulse } = {
	InfernoBrawler = function(character, charge, ink, heat)
		draw(charge, 5.5 + heat * 1.5, ink.glow, 420, 0.55 + ink.alpha * 0.4)
		local count = 3 + math.floor(heat * 4)
		for i = 1, count do
			local angle = charge.beat * 1.1 + i / count * math.pi * 2
			local to = hand(character, charge, if i % 2 == 0 then "Left" else "Right")
			local from = around(charge, angle, 3.6 + i % 3)
			-- up first, then in: heat rises before the fists take it
			local turn = around(charge, angle + 0.8, 1.9) + Vector3.yAxis * 2
			mote(from, turn, 0.34, ink.glow, 260, i * 24, "line", ink.alpha, "Block")
			mote(turn, to, 0.28, ink.core, 200, i * 24 + 250, "in", ink.alpha, "Block")
		end
		return 380 - heat * 170
	end,
	VoltHerald = function(character, charge, ink, heat)
		draw(charge, 5 + math.random() * 2, ink.accent, 180, 0.6 + ink.alpha * 0.3)
		for _ = 1, 1 + math.floor(heat * 2.5) do
			local from = around(charge, math.random() * math.pi * 2, 2.5 + math.random() * 3)
			local to = hand(character, charge, if math.random() < 0.5 then "Left" else "Right")
			local bend = from:Lerp(to, 0.5)
				+ Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5)
					* 1.8
			FxParts.bar(from, bend, 0.16, ink.glow, 110, ink.alpha)
			FxParts.bar(bend, to, 0.12, ink.core, 110, ink.alpha)
		end
		-- off the beat on purpose: two close together, then a held breath
		return if charge.beat % 3 == 0 then 420 - heat * 160 else 90 + math.random() * 120
	end,
	RimeWarden = function(character, charge, ink, heat)
		draw(charge, 6, ink.glow, 700, 0.6 + ink.alpha * 0.3)
		local left, right = hand(character, charge, "Left"), hand(character, charge, "Right")
		for i = 1, 6 do
			local angle = i / 6 * math.pi * 2 + charge.beat * math.pi / 6
			local to = if i <= 3 then left else right
			local at = around(charge, angle, 5)
			local from = Vector3.new(at.X, to.Y, at.Z)
			FxParts.show({
				shape = "Block",
				color = ink.core,
				from = CFrame.lookAt(from, to),
				to = CFrame.lookAt(to + (from - to) * 0.05, to),
				size = Vector3.new(0.12, 0.12, 0.9 + heat * 0.5),
				grow = Vector3.new(0.06, 0.06, 0.3),
				alpha = 0.2 + ink.alpha * 0.6,
				ms = 520,
				ease = "in",
				material = Enum.Material.Glass,
			})
		end
		return 620 - heat * 200
	end,
	DawnTemplar = function(_, charge, ink, heat)
		for i = 1, 2 do
			draw(charge, 4 + i * 1.6, ink.glow, 900, 0.65 + ink.alpha * 0.3)
		end
		local chest = charge.root.Position + Vector3.yAxis * 0.6
		local count = 3 + math.floor(heat * 3)
		for i = 1, count do
			local angle = i / count * math.pi * 2 + charge.beat * 0.4
			local from = around(charge, angle, 2.6)
			mote(
				from,
				from:Lerp(chest, 0.55) + Vector3.yAxis * 1.6,
				0.24,
				ink.core,
				1000,
				i * 70,
				"out",
				0.1 + ink.alpha,
				"Ball"
			)
		end
		return 900 - heat * 260
	end,
}

local function finish(character: Model)
	charges[character] = nil
	if next(charges) == nil and stepping then
		stepping:Disconnect()
		stepping = nil
	end
end

local function inkOf(character: Model): Ink
	local tint = FxTint.forCharacter(character)
	return {
		core = tint.core,
		glow = tint.glow,
		accent = tint.accent,
		alpha = math.clamp(1 - OwnerLook.of(character).opacity, 0, 0.8),
	}
end

local function step()
	local now = os.clock()
	for character, charge in charges do
		if character:GetAttribute("CombatState") == "Charging" then
			charge.seenAt = now
		end
		if not character.Parent or now - charge.seenAt > GRACE then
			finish(character)
		elseif now >= charge.nextAt then
			charge.beat += 1
			local pulse = PULSES[OwnerLook.classOf(character) or ""] or PULSES.InfernoBrawler
			charge.nextAt = now
				+ pulse(character, charge, inkOf(character), ChargeFx.heat(character)) / 1000
		end
	end
end

-- How long `character` has been charging, 0 (just begun, or not at all) to 1.
function ChargeFx.heat(character: Model): number
	local charge = charges[character]
	return if charge then math.clamp((os.clock() - charge.since) / FULL_HEAT, 0, 1) else 0
end

function ChargeFx.begin(character: Model)
	local root = character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) or charges[character] then
		return
	end
	local count = 0
	for _ in charges do
		count += 1
	end
	if count >= MOST and character ~= Players.LocalPlayer.Character then
		return
	end
	local now = os.clock()
	charges[character] = {
		root = root,
		ground = GroundFx.groundPoint(root.Position),
		since = now,
		nextAt = now,
		beat = 0,
		seenAt = now,
	}
	if not stepping then
		stepping = RunService.Heartbeat:Connect(step)
	end
end

-- The charge is over; `full` when it ended because there was nothing left to fill, which everyone sees.
function ChargeFx.finish(character: Model, full: boolean)
	local charge = charges[character]
	finish(character)
	if not full or not charge then
		return
	end
	local ink = inkOf(character)
	local figure = FloorFx.of(OwnerLook.classOf(character))
	figure(charge.ground + Vector3.yAxis * 0.2, 7, ink.glow, 420, 0.45 + ink.alpha * 0.4)
	figure(charge.ground + Vector3.yAxis * 0.3, 4, ink.core, 320, 0.4 + ink.alpha * 0.4, 60)
	for i = 1, 8 do
		local from = around(charge, i / 8 * math.pi * 2, 1.4)
		mote(from, from + Vector3.yAxis * 5, 0.3, ink.core, 480, i * 12, "out", ink.alpha, "Ball")
	end
end

function ChargeFx.count(): number
	local count = 0
	for _ in charges do
		count += 1
	end
	return count
end

function ChargeFx.clearAll()
	for character in charges do
		finish(character)
	end
end

return ChargeFx
