--!strict
--[[
	The trail somebody has earned (Shared/Config/Expression TRAILS): what a slide or a dash leaves behind over what the class
	itself leaves (Vfx/SlideFx, Vfx/EmberTrail). A few small things, let go behind the body and below its shoulders, that fall
	or drift and are gone in a second:

	  Petals, Leaves   tumble down to either side          Feathers   rock as they fall
	  Ink              a brush drawn along the ground      Prism      a stroke that goes through the colours
	  Motes            hang in the air and go out          Stardust   sparks that rise, one or two at a time
	  Comet            one white line with a fraying end

	It says nothing about the fight: a move is told by its class's own effect, which is always there and larger. Pooled
	(Vfx/FxParts); it thins with other fighters' effects (Settings/Clarity) and goes first when the frame rate is under
	strain (World/Quality).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local FxParts = require("./FxParts")
local OwnerLook = require("./OwnerLook")
local Quality = require("../World/Quality")

type Piece = {
	at: Vector3, -- low behind the body
	before: Vector3, -- where the last one was
	way: Vector3,
	side: Vector3,
	color: Color3,
	alpha: number,
	beat: number,
}
type Run = {
	root: BasePart,
	draw: (Piece) -> (),
	color: Color3,
	alpha: number,
	endsAt: number,
	last: Vector3,
	owed: number,
	beat: number,
}

local TrailFx = {}

local EVERY = 0.06 -- seconds between two pieces
local BEHIND = 1.3 -- studs: nothing is let go nearer the body than this
local FEET = Vector3.new(0, -2.7, 0)
local UP = Vector3.yAxis

local function spread(reach: number): number
	return (math.random() - 0.5) * reach
end

-- One flat thing that turns as it goes.
local function flake(piece: Piece, size: Vector3, by: Vector3, ms: number, color: Color3?)
	local from = piece.at + piece.side * spread(1.8) + UP * (0.3 + math.random() * 1.3)
	FxParts.show({
		shape = "Block",
		color = color or piece.color,
		from = CFrame.new(from) * CFrame.Angles(math.random() * 3, math.random() * 3, 0),
		to = CFrame.new(from + by) * CFrame.Angles(math.random() * 5, math.random() * 5, 2),
		size = size,
		grow = size * 0.6,
		alpha = piece.alpha,
		ms = ms,
		ease = "line",
	})
end

local function down(piece: Piece, far: number): Vector3
	return piece.side * spread(1.6) - UP * far
end

local DRAWS: { [string]: (Piece) -> () } = {
	Petals = function(piece)
		local pale = piece.color:Lerp(Color3.new(1, 1, 1), math.random() * 0.5)
		flake(piece, Vector3.new(0.26, 0.05, 0.18), down(piece, 0.5), 900, pale)
	end,
	Leaves = function(piece)
		local turned = piece.color:Lerp(Color3.fromRGB(176, 44, 32), math.random() * 0.8)
		flake(piece, Vector3.new(0.3, 0.04, 0.2), down(piece, 0.6), 950, turned)
	end,
	Feathers = function(piece)
		if piece.beat % 2 == 0 then
			flake(piece, Vector3.new(0.12, 0.04, 0.5), down(piece, 0.4), 1200)
		end
	end,
	Ink = function(piece)
		local wide = 0.34 + 0.22 * math.sin(piece.beat * 0.9)
		local ground = UP * 0.12
		FxParts.bar(piece.at + ground, piece.before + ground, wide, piece.color, 650, piece.alpha)
	end,
	Motes = function(piece)
		local from = piece.at + piece.side * spread(2.2) + UP * (0.4 + math.random() * 1.4)
		FxParts.show({
			shape = "Ball",
			color = piece.color,
			from = CFrame.new(from),
			to = CFrame.new(from + Vector3.new(spread(0.6), 0.3, spread(0.6))),
			size = Vector3.one * 0.16,
			grow = Vector3.one * 0.05,
			alpha = piece.alpha,
			ms = 1100,
		})
	end,
	Prism = function(piece)
		local color = Color3.fromHSV(piece.beat * 0.06 % 1, 0.45, 1)
		local high = UP * (0.7 + 0.25 * math.sin(piece.beat * 0.7))
		FxParts.bar(piece.at + high, piece.before + high, 0.14, color, 520, 0.2 + piece.alpha * 0.8)
	end,
	Stardust = function(piece)
		for i = 1, 1 + piece.beat % 2 do
			local from = piece.at + piece.side * spread(1.8) + UP * (0.2 + math.random())
			FxParts.show({
				shape = "Block",
				color = if i == 1 then piece.color else Color3.new(1, 1, 1),
				from = CFrame.new(from) * CFrame.Angles(0.8, 0, 0.8),
				to = CFrame.new(from + UP * (0.6 + math.random() * 0.8))
					* CFrame.Angles(0.8, 2, 0.8),
				size = Vector3.one * 0.17,
				grow = Vector3.one * 0.03,
				alpha = piece.alpha,
				ms = 800,
			})
		end
	end,
	Comet = function(piece)
		local high = UP * 0.9
		local alpha = 0.1 + piece.alpha * 0.9
		FxParts.bar(piece.at + high, piece.before + high, 0.2, piece.color, 480, alpha)
		if piece.beat % 2 == 0 then
			local hand = if piece.beat % 4 == 0 then 1 else -1
			local from = piece.before + high
			FxParts.bar(
				from,
				from - piece.way * 1.3 + piece.side * hand * 0.5,
				0.08,
				piece.color,
				420,
				0.3 + piece.alpha * 0.7
			)
		end
	end,
}
TrailFx.STYLES = DRAWS

local runs: { [Model]: Run } = {}
local stepping: RBXScriptConnection? = nil

local function step(dt: number)
	local now = os.clock()
	for character, run in runs do
		if now >= run.endsAt or not character.Parent or not run.root:IsDescendantOf(workspace) then
			runs[character] = nil
			continue
		end
		run.owed += dt
		if run.owed < EVERY then
			continue
		end
		run.owed = 0
		local here = run.root.Position + FEET
		local gone = (here - run.last) * Vector3.new(1, 0, 1)
		local before = run.last
		run.last = here
		-- standing still, or put somewhere else: nothing from there to here
		if gone.Magnitude > 0.35 and gone.Magnitude < 20 then
			local way = gone.Unit
			run.beat += 1
			run.draw({
				at = here - way * BEHIND,
				before = before - way * BEHIND,
				way = way,
				side = way:Cross(UP),
				color = run.color,
				alpha = run.alpha,
				beat = run.beat,
			})
		end
	end
	if next(runs) == nil and stepping then
		stepping:Disconnect()
		stepping = nil
	end
end

-- `character` sets off: what it has earned follows it for `seconds`.
function TrailFx.run(character: Model, seconds: number)
	local player = Players:GetPlayerFromCharacter(character)
	local id = if player then player:GetAttribute("Trail") else nil
	local item = if type(id) == "string" then Cosmetics.item("trail", id) else nil
	local draw = if item then DRAWS[item.id] else nil
	local root = character:FindFirstChild("HumanoidRootPart")
	if
		not (item and draw and root and root:IsA("BasePart"))
		or Quality.relief >= 1
		or character:GetAttribute("RagdollSeq") ~= nil
	then
		return
	end
	runs[character] = {
		root = root,
		draw = draw,
		color = Color3.fromHex(item.hex or "FFFFFF"),
		alpha = OwnerLook.fade(OwnerLook.of(character), 0.1),
		endsAt = os.clock() + seconds,
		last = root.Position + FEET,
		owed = 0,
		beat = 0,
	}
	if stepping == nil then
		stepping = RunService.Heartbeat:Connect(step)
	end
end

function TrailFx.stop(character: Model)
	runs[character] = nil
end

function TrailFx.count(): number
	local n = 0
	for _ in runs do
		n += 1
	end
	return n
end

function TrailFx.clearAll()
	table.clear(runs)
	if stepping then
		stepping:Disconnect()
		stepping = nil
	end
end

return TrailFx
