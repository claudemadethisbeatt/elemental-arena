--!strict
--[[
	Everything a landed melee hit looks and feels like, driven by the server's HitConfirm broadcast (so it
	only plays for hits the server actually registered):
	  everyone  impact burst on the target, a quick white-hot flash, a floating damage number, and a ground
	            scorch + cracks on the MeleeHit4 finisher (or a kill)
	  attacker  hit-stop and camera punch; on the finisher also a FOV pinch with a directional roll and a
	            speed-trail of ghost afterimages
	  victim    flinch clip and the (clamped) knockback. The victim's client owns its own physics, so it
	            applies the push the server computed.
	Everything is parts / billboards that destroy themselves.
]]

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local ShockWave = require(ReplicatedStorage.Shared.ShockWave)

local Afterimage = require("./Afterimage")
local AnimationController = require("../Animation/AnimationController")
local CameraFx = require("./CameraFx")
local DragonForce = require("./DragonForce")
local FxTint = require("./FxTint")
local GroundFx = require("./GroundFx")
local HudThemeModel = require("../Hud/HudThemeModel")
local InfernoMoves = require("./InfernoMoves")
local InfernoVfx = require("./InfernoVfx")
local ProceduralAnimator = require("../Animation/ProceduralAnimator")

local HitFeedback = {}

local STAGE_WEIGHT = { 0.5, 0.6, 0.8, 1.4 }
local connection: RBXScriptConnection? = nil
local flashing: { [Model]: Highlight } = {}

local function rootOf(model: Model): BasePart?
	local root = model:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function flash(target: Model, color: Color3)
	local existing = flashing[target]
	if existing and existing.Parent then
		existing:Destroy()
	end
	local h = Instance.new("Highlight")
	h.Name = "HitFlash"
	h.FillColor = Color3.new(1, 1, 1):Lerp(color, 0.25)
	h.OutlineColor = color
	h.FillTransparency = 0.25
	h.OutlineTransparency = 0
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Parent = target
	flashing[target] = h
	TweenService:Create(h, TweenInfo.new(0.22, Enum.EasingStyle.Quad), {
		FillTransparency = 1,
		OutlineTransparency = 1,
	}):Play()
	Debris:AddItem(h, 0.3)
	task.delay(0.3, function()
		if flashing[target] == h then
			flashing[target] = nil
		end
	end)
end

local function damageNumber(
	root: BasePart,
	amount: number,
	stage: number,
	killed: boolean,
	color: Color3
)
	local style = HudThemeModel.damageStyle(amount, stage, killed)
	local anchor = Instance.new("Part")
	anchor.Name = "DamageNumber"
	anchor.Anchored, anchor.CanCollide, anchor.CanQuery, anchor.CanTouch = true, false, false, false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	local jitter = Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * 2.5
	anchor.Position = root.Position + Vector3.new(0, 3.2, 0) + jitter
	anchor.Parent = workspace

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(style.size * 3.2, style.size * 1.3)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Parent = anchor
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.Text = tostring(math.floor(amount + 0.5))
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeColor3 = Color3.fromHex(style.strokeHex):Lerp(color, 0.25)
	label.TextStrokeTransparency = 0
	label.Parent = gui
	-- hot top-to-bottom gradient, a heavy dark outline, and a scale-in pop that settles
	local heat = Instance.new("UIGradient")
	heat.Color = ColorSequence.new(Color3.fromHex(style.colorHex), Color3.fromHex(style.edgeHex))
	heat.Rotation = 90
	heat.Parent = label
	local outline = Instance.new("UIStroke")
	outline.Color = Color3.fromHex(style.strokeHex)
	outline.Thickness = 3
	outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	outline.Parent = label
	local popScale = Instance.new("UIScale")
	popScale.Scale = 0.3
	popScale.Parent = label
	local popIn = TweenService:Create(
		popScale,
		TweenInfo.new(0.09, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = 1 + style.pop }
	)
	popIn.Completed:Once(function()
		TweenService:Create(
			popScale,
			TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Scale = 1 }
		):Play()
	end)
	popIn:Play()
	TweenService:Create(
		outline,
		TweenInfo.new(style.seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ Transparency = 1 }
	):Play()

	local rise = TweenInfo.new(style.seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService
		:Create(anchor, rise, { Position = anchor.Position + Vector3.new(0, style.rise, 0) })
		:Play()
	TweenService
		:Create(
			label,
			TweenInfo.new(style.seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{
				TextTransparency = 1,
				TextStrokeTransparency = 1,
			}
		)
		:Play()
	Debris:AddItem(anchor, style.seconds + 0.1)
end

local function onHit(payload: unknown)
	if type(payload) ~= "table" then
		return
	end
	local data = payload :: { [string]: unknown }
	local attacker, target = data.attacker, data.target
	local stage, damage = data.stage, data.damage
	if
		typeof(attacker) ~= "Instance"
		or typeof(target) ~= "Instance"
		or not attacker:IsA("Model")
		or not target:IsA("Model")
		or type(stage) ~= "number"
		or type(damage) ~= "number"
	then
		return
	end
	local targetRoot = rootOf(target)
	if not targetRoot then
		return
	end
	local ability = if type(data.ability) == "number" then math.floor(data.ability) else nil
	local classId = (Players:GetPlayerFromCharacter(attacker) or Players.LocalPlayer):GetAttribute(
		"ClassId"
	)
	-- the Phase 2.6 kit presentation belongs to the Inferno Brawler (the default class)
	local inferno = classId == nil or classId == "InfernoBrawler"
	local stageIndex = math.clamp(math.floor(stage), 1, 4)
	local finisher = stageIndex == 4
	local killed = data.killed == true
	local player = Players:GetPlayerFromCharacter(attacker)
	local tint = FxTint.forPlayer(player)
	local weight = STAGE_WEIGHT[stageIndex]

	-- everyone sees the impact
	local hitCFrame = targetRoot.CFrame
	InfernoVfx.playMeleeHit(hitCFrame, stageIndex, target)
	InfernoVfx.playImpactKick(hitCFrame, weight, target)
	InfernoVfx.playHitReact(hitCFrame, finisher or killed, target)
	flash(target, tint.glow)
	damageNumber(targetRoot, damage, stageIndex, killed, tint.glow)
	if finisher or killed then
		GroundFx.crack(targetRoot.Position, if finisher then 1 else 0.8, tint.glow)
	end
	if inferno then
		local showcase = InfernoMoves.showcase(attacker)
		if ability == 1 or ability == 2 then
			-- contact-only: the radial eruption exists only where the server confirmed the hit
			InfernoMoves.contactEruption(targetRoot.Position, showcase, true)
		elseif ability == nil and finisher then
			InfernoMoves.meleeFinisher(targetRoot.Position, showcase) -- MeleeHit4 spiral + spark pillar
			DragonForce.flare(attacker, 1.4)
		end
	end

	local localCharacter = Players.LocalPlayer.Character
	if attacker == localCharacter then
		-- attacker: the weight of the connect
		AnimationController.triggerHitStop(if finisher then 0.11 else 0.06)
		if finisher then
			CameraFx.impact(1)
			CameraFx.finisher(if stageIndex % 2 == 0 then "L" else "R")
			Afterimage.trail(attacker, tint.glow, 0.28, 0.06)
		else
			CameraFx.impact(0.3 * weight)
		end
	end

	if target == localCharacter then
		-- victim: flinch and the clamped server-computed push
		local root = rootOf(target)
		local humanoid = target:FindFirstChildOfClass("Humanoid")
		if root and humanoid and humanoid.Health > 0 then
			local blocking = ProceduralAnimator.isPlaying("Block")
			local vx = if type(data.vx) == "number" then data.vx else 0
			local vz = if type(data.vz) == "number" then data.vz else 0
			-- a guarded hit barely moves you and does not flinch
			local cx, _, cz = ShockWave.clampVelocity(
				vx * (if blocking then 0.25 else 1),
				0,
				vz * (if blocking then 0.25 else 1)
			)
			root.AssemblyLinearVelocity =
				Vector3.new(cx, root.AssemblyLinearVelocity.Y + (if blocking then 0 else 4), cz)
			if not blocking then
				ProceduralAnimator.play(if finisher then "HitHeavy" else "HitLight")
			elseif DragonForce.isAwakened(target) then
				InfernoMoves.absorbPulse(target) -- "eat the fire": a golden/crimson flame-absorb pulse
			end
			CameraFx.shake(0.2 * weight, 0.2)
		end
	end
end

function HitFeedback.start()
	if connection then
		return
	end
	task.spawn(function()
		local remotes = ReplicatedStorage:WaitForChild("Remotes", 10)
		local event = remotes and remotes:WaitForChild("HitConfirm", 10)
		if event and event:IsA("RemoteEvent") and not connection then
			connection = event.OnClientEvent:Connect(onHit)
		end
	end)
end

function HitFeedback.clearAll()
	if connection then
		connection:Disconnect()
		connection = nil
	end
	for model, h in flashing do
		h:Destroy()
		flashing[model] = nil
	end
end

return HitFeedback
