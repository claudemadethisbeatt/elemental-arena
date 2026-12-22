--!strict
--[[
	Everything a landed melee hit looks and feels like, driven by the server's CombatHappened events (so it
	only plays for hits the server actually registered; Feedback/FeedbackController is the one router):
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

local Ms = require(ReplicatedStorage.Shared.Ms)
local Presentation = require(ReplicatedStorage.Shared.Presentation)

local ActionAnimator = require("../Animation/ActionAnimator")
local Afterimage = require("./Afterimage")
local CameraFx = require("./CameraFx")
local Cinema = require("./Cinema")
local Clarity = require("../Settings/Clarity")
local ClassFx = require("./ClassFx")
local FxTint = require("./FxTint")
local GroundFx = require("./GroundFx")
local HudThemeModel = require("../Hud/HudThemeModel")
local InfernoAscension = require("./InfernoAscension")
local InfernoMoves = require("./InfernoMoves")
local InfernoVfx = require("./InfernoVfx")
local ProceduralAnimator = require("../Animation/ProceduralAnimator")
local Styles = require(ReplicatedStorage.Shared.Config.Styles)

local HitFeedback = {}

local STAGE_WEIGHT = { 0.5, 0.6, 0.8, 1.4 }
local HIT_STOP_MS, FINISHER_STOP_MS = 60, 110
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

-- One landed hit, as the server announced it. `ability` is the loadout slot (1-3) of an ability hit, nil for melee.
local function playHit(
	attacker: Model,
	target: Model,
	stage: number,
	damage: number,
	ability: number?,
	killed: boolean -- the server's word (Hit.lethal), never this client's own reading of Health
)
	local targetRoot = rootOf(target)
	if not targetRoot then
		return
	end
	local stageIndex = math.clamp(math.floor(stage), 1, 4)
	local finisher = stageIndex == 4
	local player = Players:GetPlayerFromCharacter(attacker)
	local tint = FxTint.forPlayer(player)
	local weight = STAGE_WEIGHT[stageIndex]

	-- everyone sees the impact
	local hitCFrame = targetRoot.CFrame
	InfernoVfx.playMeleeHit(hitCFrame, stageIndex, target)
	InfernoVfx.playImpactKick(hitCFrame, weight, target)
	InfernoVfx.playHitReact(hitCFrame, finisher or killed, target)
	flash(target, tint.glow)
	ClassFx.hit(attacker, targetRoot.Position)
	if Clarity.damageNumbers then
		damageNumber(targetRoot, damage, stageIndex, killed, tint.glow)
	end
	if finisher or killed then
		GroundFx.crack(targetRoot.Position, if finisher then 1 else 0.8, tint.glow)
	end
	if not ClassFx.has(attacker) then
		local showcase = InfernoMoves.showcase(attacker)
		if ability == 1 or ability == 2 then
			-- contact-only: the radial eruption exists only where the server confirmed the hit
			InfernoMoves.contactEruption(targetRoot.Position, showcase, true, attacker)
		elseif ability == nil and finisher then
			InfernoMoves.meleeFinisher(targetRoot.Position, showcase, attacker) -- MeleeHit4 spiral + spark pillar
			InfernoAscension.flare(attacker, 1.4)
		end
	end

	local localCharacter = Players.LocalPlayer.Character
	-- the heaviest blows of a fight this screen is part of
	if (attacker == localCharacter or target == localCharacter) and killed then
		Cinema.impact()
	elseif attacker == localCharacter and finisher and damage >= 9 then
		Cinema.zoom(0.6)
	end
	if attacker == localCharacter then
		-- attacker: the weight of the connect
		if Clarity.hitstop then
			local seconds = Ms.seconds(if finisher then FINISHER_STOP_MS else HIT_STOP_MS)
			ActionAnimator.triggerHitStop(seconds)
			ProceduralAnimator.hitStop(seconds)
		end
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
		if root and humanoid and humanoid.Health > 0 and not killed then
			-- a guarded hit is Feedback/GuardFx. Any push is the server's (Movement), never written here.
			ProceduralAnimator.play(if finisher then "HitHeavy" else "HitLight")
			CameraFx.shake(0.2 * weight, 0.2)
		end
	end
end

-- which slot of its own kit an ability is
local ABILITY_SLOTS: { [string]: number } = {}
for _, style in Styles.defs do
	for slot, id in style.loadout do
		ABILITY_SLOTS[id] = slot
	end
end
local lastStage: { [Model]: number } = {} -- the light combo stage each fighter last swung, from Swing events

-- Fed by Feedback/FeedbackController with every CombatHappened event (the one router): the server's Swing
-- events say which combo stage a Hit belongs to, and a Hit with an attacker draws this layer. `characterOf`
-- finds a fighter's character from the UserId (or a dummy's id) an event carries.
function HitFeedback.onEvent(event: Presentation.Event, characterOf: (id: number) -> Model?)
	if event.kind == "Swing" then
		local swinger = characterOf(event.who :: number)
		if swinger then
			lastStage[swinger] = event.stage :: number
		end
		return
	end
	if event.kind ~= "Hit" or event.by == nil or event.blocked == true then
		return
	end
	local amount = event.amount :: number
	local target, attacker = characterOf(event.who :: number), characterOf(event.by :: number)
	if not target or not attacker or not (amount > 0) then
		return
	end
	local ability = if type(event.ability) == "string" then ABILITY_SLOTS[event.ability] else nil
	local stage = if ability then 1 else lastStage[attacker] or 1
	playHit(attacker, target, stage, amount, ability, event.lethal == true)
end

function HitFeedback.clearAll()
	for model, h in flashing do
		h:Destroy()
		flashing[model] = nil
	end
	table.clear(lastStage)
end

return HitFeedback
