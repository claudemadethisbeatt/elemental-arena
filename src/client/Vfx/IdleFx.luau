--!strict
--[[
	The small signs around a fighter who has settled (Animation/ClassIdle): embers off flexing fists, a spark walking
	across knuckles, a breath that freezes, a slow warm light. Only near the camera, only for a fighter left in peace, and
	gone the moment they move: nothing here outlives a second or two, and all of it is Vfx/FxParts, which makes no
	instance. The Dawn Templar's light is one of a pool of LIGHTS.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local FxParts = require("./FxParts")
local FxTint = require("./FxTint")
local IdleProps = require("./IdleProps")
local OwnerLook = require("./OwnerLook")
local ProceduralAnimator = require("../Animation/ProceduralAnimator")
local RemoteAnimator = require("../Animation/RemoteAnimator")
local Rig = require("../Feedback/Rig")
local SfxController = require("../Audio/SfxController")

type Ink = { core: Color3, glow: Color3, accent: Color3 }
type Settled = {
	nextAt: number,
	voiceAt: number,
	beat: number,
	-- the thing beside them that answers (Vfx/IdleProps), looked for now and then
	prop: IdleProps.Prop?,
	lookAt: number,
	answerAt: number,
	answers: number,
}
-- One sign; returns the seconds until the next.
type Sign = (character: Model, root: BasePart, ink: Ink, beat: number) -> number

local NEAR = 50 -- studs from the camera
local CALM = 0.6 -- settled this far before anything shows
local LIGHTS = 3
local VOICE_EVERY = 5 -- seconds between the quiet sounds of one fighter, and half as much again by chance

local IdleFx = {}

local settled: { [Model]: Settled } = {}
local lights: { [Model]: PointLight } = {}
local lit = 0
local stepping: RBXScriptConnection? = nil
local looked = 0
local LOOK_EVERY = 3 -- seconds between two looks for something to settle beside

local function point(character: Model, root: BasePart, limb: string): Vector3
	local at = Rig.point(character, limb)
	return if at then at.WorldPosition else root.Position
end

local function drift(
	from: Vector3,
	by: Vector3,
	size: number,
	color: Color3,
	ms: number,
	alpha: number
)
	FxParts.show({
		shape = "Block",
		color = color,
		from = CFrame.new(from) * CFrame.Angles(math.random() * 3, math.random() * 3, 0),
		to = CFrame.new(from + by) * CFrame.Angles(math.random() * 6, math.random() * 6, 0),
		size = Vector3.one * size,
		grow = Vector3.one * size * 0.2,
		alpha = alpha,
		ms = ms,
	})
end

local SIGNS: { [string]: Sign } = {
	InfernoBrawler = function(character, root, ink, beat)
		local at = point(character, root, if beat % 2 == 0 then "LeftHand" else "RightHand")
		for _ = 1, 2 do
			local by = Vector3.new(math.random() - 0.5, 1.4 + math.random(), math.random() - 0.5)
			drift(at, by, 0.13, if math.random() < 0.4 then ink.core else ink.glow, 700, 0.15)
		end
		return 0.35 + math.random() * 0.35
	end,
	VoltHerald = function(character, root, ink)
		-- across the knuckles of the busy hand, then nothing for as long as it likes
		local at = point(character, root, "RightHand")
		local side = root.CFrame.RightVector
		local from = at - side * 0.35
		for i = 1, 3 do
			local to = at
				+ side * (i / 3 * 0.7 - 0.35)
				+ Vector3.new(0, (math.random() - 0.3) * 0.35, (math.random() - 0.5) * 0.3)
			FxParts.bar(from, to, 0.07, if i == 2 then ink.core else ink.glow, 90, 0, i * 35)
			from = to
		end
		return if math.random() < 0.45 then 0.16 else 0.9 + math.random() * 1.3
	end,
	RimeWarden = function(_, root, ink)
		-- a breath, let out level and slow
		local mouth = root.Position + root.CFrame.UpVector * 1.55 + root.CFrame.LookVector * 0.7
		for i = 1, 4 do
			FxParts.show({
				shape = "Ball",
				color = ink.core,
				from = CFrame.new(mouth),
				to = CFrame.new(
					mouth + root.CFrame.LookVector * (0.7 + i * 0.28) + Vector3.new(0, 0.12 * i, 0)
				),
				size = Vector3.one * 0.14,
				grow = Vector3.one * (0.4 + i * 0.09),
				alpha = 0.72,
				ms = 1300,
				waitMs = i * 90,
				material = Enum.Material.SmoothPlastic,
			})
		end
		return 6.6 -- once a breath, and only every other one shows
	end,
	DawnTemplar = function(_, root, ink, beat)
		local feet = root.Position - Vector3.new(0, 2.85, 0)
		-- one side of the figure at a time, round and round
		local out = CFrame.Angles(0, beat * math.pi / 3, 0).LookVector
		local across = out:Cross(Vector3.yAxis) * 2.2
		FxParts.bar(feet + out * 1.3 - across, feet + out * 1.3 + across, 0.1, ink.glow, 1500, 0.7)
		if beat % 2 == 0 then
			local angle = beat * 2.4
			local at = feet + Vector3.new(math.cos(angle) * 1.6, 0.2, math.sin(angle) * 1.6)
			drift(at, Vector3.new(0, 2.6, 0), 0.12, ink.core, 1800, 0.25)
		end
		return 2.3 -- half a breath of his (ClassIdle.LIVES)
	end,
}

local function dim(character: Model)
	local light = lights[character]
	if light then
		lights[character] = nil
		lit -= 1
		light:Destroy()
	end
end

local function leave(character: Model)
	settled[character] = nil
	dim(character)
end

local function warm(character: Model, root: BasePart, ink: Ink, calm: number)
	local light: PointLight? = lights[character]
	if light == nil then
		if lit >= LIGHTS then
			return
		end
		local made = Instance.new("PointLight")
		made.Name = "CalmLight"
		made.Color = ink.glow
		made.Range = 9
		made.Shadows = false
		made.Parent = root
		lights[character] = made
		lit += 1
		light = made
	end
	(light :: PointLight).Brightness = calm * (0.55 + 0.25 * math.sin(os.clock() * 1.35))
end

local function step(dt: number)
	looked += dt
	if looked < 0.05 then
		return -- twenty looks a second are plenty for this
	end
	looked = 0
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local now = os.clock()
	local eye = camera.CFrame.Position
	local answering = 0
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not (character and root and root:IsA("BasePart")) then
			continue
		end
		local own = player == Players.LocalPlayer
		local calm = if own then ProceduralAnimator.getCalm() else RemoteAnimator.calmOf(character)
		if calm < CALM or (not own and (root.Position - eye).Magnitude > NEAR) then
			if settled[character] then
				leave(character)
			end
			continue
		end
		local class = OwnerLook.classOf(character) or "InfernoBrawler"
		local sign = SIGNS[class]
		if sign == nil then
			continue
		end
		local mine = settled[character]
		if mine == nil then
			mine = {
				nextAt = now,
				voiceAt = now + 1 + math.random() * 2,
				beat = 0,
				prop = nil,
				lookAt = now + 0.4,
				answerAt = 0,
				answers = 0,
			}
			settled[character] = mine
		end
		local tint = FxTint.forPlayer(player)
		local ink: Ink = { core = tint.core, glow = tint.glow, accent = tint.accent }
		if now >= mine.nextAt then
			mine.beat += 1
			mine.nextAt = now + sign(character, root, ink, mine.beat)
		end
		if now >= mine.lookAt then
			mine.lookAt = now + LOOK_EVERY
			mine.prop = if IdleProps.wanted() and answering < IdleProps.MOST
				then IdleProps.near(root.Position)
				else nil
		end
		local prop = mine.prop
		if prop then
			answering += 1
			if now >= mine.answerAt then
				mine.answers += 1
				mine.answerAt = now
					+ IdleProps.answer(class, prop, root.Position, ink, mine.answers)
			end
		end
		if class == "DawnTemplar" then
			warm(character, root, ink, calm)
		end
		if now >= mine.voiceAt then
			mine.voiceAt = now + VOICE_EVERY * (1 + math.random() * 0.5)
			SfxController.at(character, "Chest", OwnerLook.of(character).cue("IdleVoice"))
		end
	end
	for character in settled do
		if not character.Parent then
			leave(character)
		end
	end
end

function IdleFx.start()
	if stepping == nil then
		stepping = RunService.Heartbeat:Connect(step)
	end
end

function IdleFx.count(): (number, number)
	local count = 0
	for _ in settled do
		count += 1
	end
	return count, lit
end

-- How many are settled beside something that answers them.
function IdleFx.answering(): number
	local count = 0
	for _, mine in settled do
		count += if mine.prop then 1 else 0
	end
	return count
end

function IdleFx.clearAll()
	if stepping then
		stepping:Disconnect()
		stepping = nil
	end
	for character in settled do
		leave(character)
	end
end

return IdleFx
