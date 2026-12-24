--!strict
--[[
	What a slide leaves on the ground and sounds like, on every fighter, for exactly as long as the server says "Sliding".
	The one who pressed sees it a moment before that word. Low and behind the body, like the slide itself:

	  Inferno  the orange trail along the floor (Vfx/EmberTrail) and embers it dragged loose
	  Volt     the front foot skids: short hooked sparks off to either side, and nothing between them
	  Rime     a clean strip of ice that stays a moment, and mist rolling off its end
	  Dawn     two level bands of light, side by side, that never cross

	Whatever trail its fighter has earned comes on top (Vfx/TrailFx). All of it is pooled (Vfx/FxParts, Vfx/BeamFx,
	World/FxPool). Drawing only.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BeamFx = require("./BeamFx")
local EmberTrail = require("./EmberTrail")
local FxParts = require("./FxParts")
local FxPool = require("../World/FxPool")
local FxTint = require("./FxTint")
local OwnerLook = require("./OwnerLook")
local SfxController = require("../Audio/SfxController")
local SlideConfig = require(ReplicatedStorage.Shared.Config.Slide)
local TrailFx = require("./TrailFx")

type Ink = { core: Color3, glow: Color3, accent: Color3, alpha: number }
-- One piece of the trail, from `from` (just behind the body) to `to`, on the ground.
type Draw = (from: Vector3, to: Vector3, way: Vector3, side: Vector3, ink: Ink, beat: number) -> ()
type Slide = {
	root: BasePart,
	draw: Draw,
	ink: Ink,
	beganAt: number,
	last: Vector3,
	owed: number,
	beat: number,
}

local SlideFx = {}

local CHANNEL = "Slide" -- of each body
local EVERY = 0.05
local GRACE = 0.35 -- the server's word may take this long to arrive
local FEET = Vector3.new(0, -2.75, 0)
local BEHIND = 0.9

-- How each class's floor answers: the same scrape, higher or lower.
local PITCH: { [string]: number } =
	{ InfernoBrawler = 0.92, VoltHerald = 1.24, RimeWarden = 1.06, DawnTemplar = 0.98 }

local DRAWS: { [string]: Draw } = {
	InfernoBrawler = function(from, to, _, side, ink, beat)
		local at = from:Lerp(to, math.random()) + side * (math.random() - 0.5) * 1.6
		FxParts.show({
			shape = "Block",
			color = if beat % 2 == 0 then ink.core else ink.glow,
			from = CFrame.new(at) * CFrame.Angles(math.random() * 3, 0, 0),
			to = CFrame.new(at + Vector3.new(0, 0.5 + math.random() * 0.8, 0)),
			size = Vector3.one * 0.2,
			grow = Vector3.one * 0.04,
			alpha = 0.1 + ink.alpha,
			ms = 420,
		})
	end,
	VoltHerald = function(from, _, way, side, ink, beat)
		local hand = if beat % 2 == 0 then 1 else -1
		local first = from + side * hand * 0.4
		local bend = first + (side * hand * 0.9 - way * 0.5) + Vector3.new(0, 0.35, 0)
		FxParts.bar(first, bend, 0.09, ink.glow, 110, ink.alpha)
		FxParts.bar(
			bend,
			bend + (side * hand * 0.3 - way * 1.1),
			0.06,
			ink.core,
			110,
			ink.alpha,
			25
		)
	end,
	RimeWarden = function(from, to, way, _, ink, beat)
		local long = (from - to).Magnitude
		FxParts.show({
			shape = "Block",
			color = ink.core,
			from = CFrame.lookAt((from + to) / 2, (from + to) / 2 + way),
			size = Vector3.new(1.3, 0.05, long + 0.15),
			grow = Vector3.new(0.9, 0.05, long + 0.15),
			alpha = 0.4 + ink.alpha * 0.6,
			ms = 700,
			material = Enum.Material.Glass,
		})
		if beat % 4 == 0 then
			FxPool.burst("Mist", to, 1)
		end
	end,
	DawnTemplar = function(from, to, _, side, ink)
		for hand = -1, 1, 2 do
			local off = side * hand * 0.75 + Vector3.new(0, 0.35, 0)
			FxParts.bar(from + off, to + off, 0.1, ink.glow, 300, 0.2 + ink.alpha)
			BeamFx.show({
				from = from + off,
				to = to + off,
				color = ink.core,
				tail = ink.glow,
				width = 0.5,
				widthEnd = 0.25,
				alpha = 0.55 + ink.alpha * 0.45,
				ms = 320,
			})
		end
	end,
}

local slides: { [Model]: Slide } = {}
local stepping: RBXScriptConnection? = nil

local function finish(character: Model)
	if slides[character] then
		slides[character] = nil
		EmberTrail.stop(character)
		TrailFx.stop(character)
		SfxController.stopChannel(CHANNEL, character)
	end
end

local function step(dt: number)
	local now = os.clock()
	for character, slide in slides do
		local since = now - slide.beganAt
		local state = if character.Parent then character:GetAttribute("CombatState") else nil
		if
			state == nil
			or not slide.root:IsDescendantOf(workspace)
			or since > SlideConfig.durationSeconds + GRACE
			or (state ~= "Sliding" and not (state == "Idle" and since < GRACE))
		then
			finish(character)
			continue
		end
		slide.owed += dt
		if slide.owed < EVERY then
			continue
		end
		slide.owed = 0
		local here = slide.root.Position + FEET
		local gone = (here - slide.last) * Vector3.new(1, 0, 1)
		local before = slide.last
		slide.last = here
		if gone.Magnitude > 0.3 and gone.Magnitude < 20 then
			local way = gone.Unit
			slide.beat += 1
			slide.draw(
				here - way * BEHIND,
				before - way * BEHIND,
				way,
				way:Cross(Vector3.yAxis),
				slide.ink,
				slide.beat
			)
		end
	end
	if next(slides) == nil and stepping then
		stepping:Disconnect()
		stepping = nil
	end
end

-- `character` goes down into a slide along `way`.
function SlideFx.begin(character: Model, way: Vector3)
	local root = character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) or way.Magnitude < 0.1 then
		return
	end
	local class = OwnerLook.classOf(character) or "InfernoBrawler"
	local tint = FxTint.forPlayer(Players:GetPlayerFromCharacter(character))
	local look = OwnerLook.of(character)
	slides[character] = {
		root = root,
		draw = DRAWS[class] or DRAWS.InfernoBrawler,
		ink = {
			core = tint.core,
			glow = tint.glow,
			accent = tint.accent,
			alpha = math.clamp(1 - look.opacity, 0, 0.8),
		},
		beganAt = os.clock(),
		last = root.Position + FEET,
		owed = 0,
		beat = 0,
	}
	if DRAWS[class] == nil or class == "InfernoBrawler" then
		EmberTrail.run(character, way, SlideConfig.durationSeconds, true)
	else
		FxPool.burst("Dust", root.Position + FEET - way.Unit * 0.8, 3, nil, -way.Unit)
	end
	TrailFx.run(character, SlideConfig.durationSeconds + GRACE)
	SfxController.at(character, nil, "SlideScrape", { channel = CHANNEL, pitch = PITCH[class] })
	if stepping == nil then
		stepping = RunService.Heartbeat:Connect(step)
	end
end

function SlideFx.isOn(character: Model): boolean
	return slides[character] ~= nil
end

function SlideFx.clearAll()
	for character in slides do
		finish(character)
	end
	if stepping then
		stepping:Disconnect()
		stepping = nil
	end
	EmberTrail.clearAll()
end

return SlideFx
