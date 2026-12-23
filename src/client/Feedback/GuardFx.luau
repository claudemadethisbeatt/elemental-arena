--!strict
--[[
	What a guard looks, sounds and feels like, from the server's Hit events (Feedback/FeedbackController is the router):
	  raised   a brief ripple in front of the forearms
	  blocked  sparks thrown back along the blow, a flash of the guard where it was struck, a brace and a nudge
	  parried  a white ring, hitstop, the attacker reeling; the sharpest moment in the game, and the shortest
	  broken   the guard bursts outward and the defender staggers
	Direction matters: everything leaves from the side the blow came from. Parts are pooled and anchored.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CameraFx = require("../Vfx/CameraFx")
local Cinema = require("../Vfx/Cinema")
local Clarity = require("../Settings/Clarity")
local FxTint = require("../Vfx/FxTint")
local InfernoAscension = require("../Vfx/InfernoAscension")
local InfernoMoves = require("../Vfx/InfernoMoves")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local ProceduralAnimator = require("../Animation/ProceduralAnimator")
local RemotePoser = require("../Animation/RemotePoser")
local SfxController = require("../Audio/SfxController")

type Look = {
	ripple: number, -- how wide the barrier's ripple opens
	lifeMs: number,
	sparks: number,
	hitstopMs: number,
	shake: number,
}

local RAISE: Look = { ripple = 3.4, lifeMs = 220, sparks = 0, hitstopMs = 0, shake = 0 }
local HELD: Look = { ripple = 4.2, lifeMs = 200, sparks = 14, hitstopMs = 45, shake = 0.22 }
local PARRY: Look = { ripple = 8.5, lifeMs = 340, sparks = 34, hitstopMs = 120, shake = 0.5 }
local BREAK: Look = { ripple = 7, lifeMs = 420, sparks = 40, hitstopMs = 90, shake = 0.7 }

local MAX_RIPPLES = 10
local STAGGER_MS = 700 -- how long another fighter's reeling is held
local HOLD_MS = 6000 -- longer than any guard can stay up (Config/Block)
local PLATES = 6 -- a ripple is a ring of thin plates, standing square to the blow

type Ripple = {
	plates: { BasePart },
	sparks: ParticleEmitter,
	host: Part,
	at: CFrame,
	look: Look,
	color: Color3,
	age: number,
	alive: boolean,
}

local GuardFx = {}

local folder: Folder? = nil
local ripples: { Ripple } = {}
local stepping: RBXScriptConnection? = nil

local function plain(name: string, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Transparency = 1
	part.Parent = parent
	return part
end

local function newRipple(): Ripple
	local parent = folder or Instance.new("Folder")
	if folder == nil then
		parent.Name = "GuardFx"
		parent.Parent = workspace
		folder = parent
	end
	local host = plain("GuardHost", parent)
	host.Size = Vector3.new(0.4, 0.4, 0.4)
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Size = NumberSequence.new(0.34, 0)
	sparks.Transparency = NumberSequence.new(0, 1)
	sparks.Lifetime = NumberRange.new(0.18, 0.42)
	sparks.Speed = NumberRange.new(16, 38)
	sparks.SpreadAngle = Vector2.new(38, 38)
	sparks.Drag = 3
	sparks.Acceleration = Vector3.new(0, -46, 0)
	sparks.LightEmission = 1
	sparks.LightInfluence = 0
	sparks.EmissionDirection = Enum.NormalId.Front
	sparks.Rate = 0
	sparks.Parent = host
	local plates: { BasePart } = {}
	for _ = 1, PLATES do
		table.insert(plates, plain("GuardPlate", parent))
	end
	return {
		plates = plates,
		sparks = sparks,
		host = host,
		at = CFrame.new(),
		look = HELD,
		color = Color3.new(1, 1, 1),
		age = 0,
		alive = false,
	}
end

local function step(dt: number)
	local any = false
	for _, ripple in ripples do
		if ripple.alive then
			ripple.age += dt
			local t = ripple.age / Ms.seconds(ripple.look.lifeMs)
			if t >= 1 then
				ripple.alive = false
				for _, plate in ripple.plates do
					plate.Transparency = 1
				end
			else
				any = true
				local open = 1 - (1 - t) ^ 3
				local radius = ripple.look.ripple * (0.22 + 0.78 * open) / 2
				local wide = 2 * radius * math.tan(math.pi / PLATES)
				for i, plate in ripple.plates do
					plate.Size = Vector3.new(wide, 0.16 * (1 - t) + 0.03, 0.05)
					plate.CFrame = ripple.at
						* CFrame.Angles(0, 0, i / PLATES * math.pi * 2)
						* CFrame.new(0, radius, 0)
					plate.Transparency = 0.15 + 0.85 * t
				end
			end
		end
	end
	if not any and stepping then
		stepping:Disconnect()
		stepping = nil
	end
end

local function show(at: CFrame, look: Look, color: Color3, opacity: number)
	local chosen: Ripple? = nil
	for _, ripple in ripples do
		if not ripple.alive then
			chosen = ripple
			break
		end
	end
	if chosen == nil then
		if #ripples >= MAX_RIPPLES then
			return
		end
		chosen = newRipple()
		table.insert(ripples, chosen :: Ripple)
	end
	local ripple = chosen :: Ripple
	ripple.at, ripple.look, ripple.color = at, look, color
	ripple.age, ripple.alive = 0, true
	for _, plate in ripple.plates do
		plate.Color = color
	end
	ripple.host.CFrame = at
	ripple.sparks.Color = ColorSequence.new(Color3.new(1, 1, 1), color)
	if look.sparks > 0 then
		ripple.sparks:Emit(math.max(1, math.floor(look.sparks * opacity)))
	end
	if not stepping then
		stepping = RunService.Heartbeat:Connect(step)
	end
end

local function rootOf(character: Model?): BasePart?
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- A frame between the defender and where the blow came from, facing out along it.
local function facing(defender: BasePart, attacker: BasePart?): CFrame
	local from = defender.Position + Vector3.new(0, 0.5, 0)
	local toward = if attacker
		then (attacker.Position - defender.Position) * Vector3.new(1, 0, 1)
		else defender.CFrame.LookVector
	if toward.Magnitude < 0.1 then
		toward = defender.CFrame.LookVector
	end
	local at = from + toward.Unit * 2
	return CFrame.lookAt(at, at + toward.Unit)
end

local function hitstop(ms: number)
	if Clarity.hitstop and ms > 0 then
		ProceduralAnimator.hitStop(Ms.seconds(ms))
	end
end

-- The local fighter's forearms come up.
function GuardFx.raise(character: Model)
	local root = rootOf(character)
	if root then
		show(facing(root, nil), RAISE, FxTint.forCharacter(character).glow, 1)
		SfxController.at(character, nil, "GuardRaise")
	end
end

-- Everyone else's guard is seen going up and coming down: their body holds the guard for as long as the server says
-- Blocking. The connection is on the body and goes with it.
function GuardFx.watch(character: Model)
	local posed = false
	local function follow()
		-- a player's guard is Animation/RemoteAnimator's; a dummy has nobody else
		if Players:GetPlayerFromCharacter(character) then
			return
		end
		local up = character:GetAttribute("CombatState") == "Blocking"
		if up and not posed then
			posed = true
			RemotePoser.play(character, "Block", Ms.seconds(HOLD_MS))
		elseif not up and posed then
			posed = false
			RemotePoser.stop(character)
		end
	end
	character:GetAttributeChangedSignal("CombatState"):Connect(follow)
	follow()
end

function GuardFx.onEvent(event: Presentation.Event, characterOf: (id: number) -> Model?)
	if event.kind ~= "Hit" or event.blocked ~= true then
		return
	end
	local defender = characterOf(event.who :: number)
	local attacker = if event.by then characterOf(event.by) else nil
	local root = rootOf(defender)
	if not (defender and root) then
		return
	end
	local me = Players.LocalPlayer.Character
	local mine = defender == me
	local theirs = attacker ~= nil and attacker == me
	local opacity = if mine or theirs then 1 else Clarity.enemyVfx
	local tint = FxTint.forCharacter(defender)
	local at = facing(root, rootOf(attacker))
	local look, color, cue = HELD, tint.glow, "BlockClang"
	if event.guard == "Parry" then
		look, color, cue = PARRY, Color3.new(1, 1, 1):Lerp(tint.core, 0.35), "BlockParry"
		if mine or theirs then
			Cinema.zoom()
			Cinema.edge(0.6, 0.22) -- the edges only, for as long as the hold below
		end
	elseif event.guard == "Break" then
		look, color, cue = BREAK, tint.accent, "GuardBreak"
	end
	show(at, look, color, opacity)
	SfxController.at(defender, nil, cue)

	if mine then
		CameraFx.push(at.LookVector * -1, look.shake)
		hitstop(look.hitstopMs)
		if event.guard == "Break" then
			ProceduralAnimator.playShock("Slide")
		elseif event.guard == nil and InfernoAscension.isAwakened(defender) then
			InfernoMoves.absorbPulse(defender) -- "eat the fire"
		end
	elseif theirs then
		CameraFx.push(at.LookVector, look.shake * 0.7)
		hitstop(look.hitstopMs)
		if event.guard == "Parry" then
			ProceduralAnimator.playShock("Slide")
		end
	end
	-- everybody else's bodies answer too
	if not mine and event.guard == "Break" then
		RemotePoser.play(defender, "ShockSlide", Ms.seconds(STAGGER_MS))
	end
	if event.guard == "Parry" and attacker and not theirs then
		RemotePoser.play(attacker, "ShockSlide", Ms.seconds(STAGGER_MS))
	end
end

function GuardFx.clearAll()
	if stepping then
		stepping:Disconnect()
		stepping = nil
	end
	table.clear(ripples)
	if folder then
		folder:Destroy()
		folder = nil
	end
end

return GuardFx
