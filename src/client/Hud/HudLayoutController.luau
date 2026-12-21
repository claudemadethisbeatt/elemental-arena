--!strict
--[[
	Phase 01 Responsive Combat HUD + Phase 02 Layout Editor UI (strictly client presentation).
	Does NOT modify PR #18 HudController.luau / HudModel.luau, src/shared/, src/server/, or Yosuel's
	G ult logic. Reads replicated character attributes safely with "--", 0, and LOCKED fallbacks.

	Visual Direction: TF2-inspired high-contrast structural clarity (chunky numeric readouts,
	anchored keycap badges, strong figure-ground separation) crafted with ORIGINAL Elemental Arena
	identity (cohesive rounded/chamfered geometry, disciplined warm ember palette, live local-player
	ViewportFrame portrait with respawn rebuild & zero-leak teardown).

	Widgets:
	  - HealthHeader   : live ViewportFrame player portrait + chunky HP/MaxHP + drain bar + state pill
	  - AbilityStack   : vertical [1] Ignition Fist, [2] Crimson Rush, [3] Infernal Roar, [G] Awakening
	  - AwakeningMeter : bottom-center Awakening bar with numeric readout & 75% threshold gate tick
	  - Action Buttons : M1, BLK, DASH, JMP (legitimate existing actions only; zero macros/auto-combos)

	Layout Editor drawer (toggle button "LAYOUT"):
	  - Select & drag any widget with safe screen-boundary clamping (HudLayoutModel.clampToScreen)
	  - Scale (- / +), Opacity (- / +), 7-preset switcher, Reset Selected, Reset All
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Afterimage = require("../Vfx/Afterimage")
local AnimationController = require("../Animation/AnimationController")
local AwakeningCutscene = require("../Vfx/AwakeningCutscene")
local CameraFx = require("../Vfx/CameraFx")
local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local DragonForce = require("../Vfx/DragonForce")
local DropBlastRules = require(ReplicatedStorage.Shared.DropBlastRules)
local FxTint = require("../Vfx/FxTint")
local HudLayoutModel = require("./HudLayoutModel")
local HudModel = require("./HudModel")
local HudPolishModel = require("./HudPolishModel")
local HudTheme = require("./HudTheme")
local HudThemeModel = require("./HudThemeModel")
local InfernoMoves = require("../Vfx/InfernoMoves")
local InfernoVfx = require("../Vfx/InfernoVfx")
local InputBufferModel = require("./InputBufferModel")
local NametagController = require("./NametagController")
local PlayerLevel = require(ReplicatedStorage.Shared.PlayerLevel)
local ProceduralAnimator = require("../Animation/ProceduralAnimator")
local ProgressionModel = require("../Config/ProgressionModel")
local SfxController = require("../Audio/SfxController")
local UltPresentation = require("../Vfx/UltPresentation")
local UltRules = require(ReplicatedStorage.Shared.UltRules)

type AbilitySlotRef = {
	key: string,
	action: string,
	name: string,
	awakenedName: string,
	nameLabel: TextLabel,
	wipe: Frame,
	wipeEdge: Frame,
	timer: TextLabel,
	stroke: UIStroke,
	keyPlate: TextLabel,
	keyScale: UIScale,
	flare: Frame,
	readyAt: number,
	duration: number,
}

type ComboPip = { frame: Frame, scale: UIScale, stroke: UIStroke }

type ActionButtonRef = {
	id: HudLayoutModel.WidgetId,
	button: TextButton,
	keyTag: TextLabel,
}

type WidgetRef = {
	id: HudLayoutModel.WidgetId,
	frame: Frame,
	scale: UIScale,
	canvasGroup: CanvasGroup?,
	dragOverlay: TextButton?,
	outline: UIStroke?,
}

local COLOR_BG = Color3.fromHex("#130E10")
local COLOR_BG_ELEV = Color3.fromHex("#1F171A")
local COLOR_EMBER = Color3.fromHex("#FF6A1A")
local COLOR_GOLD = Color3.fromHex("#FFB627")
local COLOR_CRIMSON = Color3.fromHex("#D7263D")
local COLOR_TEXT = Color3.fromHex("#F8FAFC")
local COLOR_MUTED = Color3.fromHex("#B8C2D1")
local COLOR_TRACK = Color3.fromHex("#261D20")
local COLOR_BORDER = Color3.fromHex("#525E70")
local COLOR_WIPE = Color3.fromHex("#090607")
local COLOR_SPENT = Color3.fromHex("#9A4A3A")
local COLOR_INK = Color3.fromHex("#120C0E")

local CORNER_CARD = UDim.new(0, 12)
local CORNER_SLOT = UDim.new(0, 10)
local CORNER_CONTROL = UDim.new(0, 8)
local CORNER_BADGE = UDim.new(0, 6)
local CORNER_PILL = UDim.new(1, 0)

local FONT_NUM = Enum.Font.GothamBlack
local FONT_TITLE = Enum.Font.GothamBold
local FONT_BODY = Enum.Font.GothamMedium
local FONT_MONO = Enum.Font.RobotoMono

local ABILITY_DEFS = {
	{
		key = "1",
		action = "Ability1",
		name = "Ignition Fist",
		awakenedName = "Solar Fist",
		attr = "Ability1ReadyAt",
		defaultCd = ProgressionModel.BASE_COOLDOWNS.Ability1,
	},
	{
		key = "2",
		action = "Ability2",
		name = "Crimson Rush",
		awakenedName = "Blaze Surge",
		attr = "Ability2ReadyAt",
		defaultCd = ProgressionModel.BASE_COOLDOWNS.Ability2,
	},
	{
		key = "3",
		action = "Ability3",
		name = "Infernal Roar",
		awakenedName = "Dragon Roar",
		attr = "Ability3ReadyAt",
		defaultCd = ProgressionModel.BASE_COOLDOWNS.Ability3,
	},
	{
		key = "G",
		action = "Awakening",
		name = "Inferno Awakening",
		awakenedName = "Awakened",
		attr = "UltimateReadyAt",
		defaultCd = ProgressionModel.BASE_COOLDOWNS.Awakening,
	},
}

local HudLayoutController = {}

local started = false
local touchControlsOverride: boolean? = nil
local editMode = false
local selectedId: HudLayoutModel.WidgetId = "HealthHeader"
local selectedKeybindIndex = 1
local awaitingRebindAction: string? = nil
local layoutState: HudLayoutModel.LayoutState = HudLayoutModel.new("Desktop")
local drainState = HudPolishModel.newDrain(0)
local wasHpAvailable = false
local awakeningDisplayPct = 0
local awakeningInitialized = false
local awakeningActiveOverride = false
local awakeningEndsAt: number? = nil
local lastAwakeningActive = false
local meleeComboStep = 1
-- Which arm throws each combo stage (jab, cross, hook, finisher); drives the camera twist direction
local MELEE_ARMS = table.freeze({ "R", "L", "R", "R" })
-- Heavier swings when hurt: the camera and impact layer scale with the animator's health tier
local TIER_PUNCH_WEIGHT = table.freeze({ High = 1.0, Mid = 1.15, Low = 1.3 })
local IMPACT_STAGE_WEIGHT = table.freeze({ 0.55, 0.7, 0.9, 1.4 })
local lastMeleeAt = 0
local lastAppliedStyle = ""
local lastAppliedClass = ""
local lastServerTierName = ""
local ultRequestSeq = 0
local actionRequestSeq = 0
local lightAttackReadyAt = 0
local dashReadyAt = 0
local dashActiveUntil = 0
local dashCleanupThread: thread? = nil
local dashAttachment: Attachment? = nil
local dashVelocity: LinearVelocity? = nil
local heldBlockInput = false
local awakeningConsumed = false
local lastMeterValue: number? = nil
local localAwakeningMeter = 0
local lastChargeWispAt = 0
local levelUpPulseUntil = 0
local gWasReady = false
local slotWasOnCd: { [string]: boolean } = {}
local slotPulseUntil: { [string]: number } = {}
local inputBuffer = InputBufferModel.new(0.12)
local profileOpen = false
local progressionState = ProgressionModel.new(1, 0)
local abilitySlots: { [string]: AbilitySlotRef } = {}

local healthTierPill: HudTheme.TierPill? = nil
local profileTierPill: HudTheme.TierPill? = nil
local profileDrawer: Frame? = nil
local profileBannerCard: Frame? = nil
local profileBannerTitle: TextLabel? = nil
local profileBannerRank: TextLabel? = nil
local profileLevelLabel: TextLabel? = nil
local profileClassLabel: TextLabel? = nil
local ultWeightTag: TextLabel? = nil
-- Studio debug only: lets the debug /ult command bypass the charge and cooldown gates
local debugBypassUltGate = false
local profileXpFill: Frame? = nil
local profileXpLabel: TextLabel? = nil
local profileStatsLabel: TextLabel? = nil
local profileSkillButtons: { [string]: TextButton } = {}
local statusPillFrame: Frame? = nil
local statusPillLabel: TextLabel? = nil
local statusPillStroke: UIStroke? = nil
local loggedMissingDummy = false

local MELEE_COMBO_RESET_SECONDS = 0.95
local AWAKENING_PREVIEW_DURATION = UltRules.AWAKENED_SECONDS
local DASH_SPEED = 58
local DASH_DURATION = 0.22
local DASH_MAX_FORCE = 45000

local function cleanupDashForce()
	if dashCleanupThread then
		if
			coroutine.running() ~= dashCleanupThread
			and coroutine.status(dashCleanupThread) == "suspended"
		then
			pcall(task.cancel, dashCleanupThread)
		end
		dashCleanupThread = nil
	end
	if dashVelocity then
		dashVelocity:Destroy()
		dashVelocity = nil
	end
	if dashAttachment then
		dashAttachment:Destroy()
		dashAttachment = nil
	end
end

local function isCharacterActionBlocked(char: Model, humanoid: Humanoid): boolean
	if humanoid.Health <= 0 then
		return true
	end
	local state = char:GetAttribute("CombatState")
	return state == "Stunned" or state == "Dead"
end

local function getCurrentProgression(): ProgressionModel.ProgressionState
	local player = Players.LocalPlayer
	local xp = player and player:GetAttribute("PlayerXp")
	if PlayerLevel.isPublished(player) then
		progressionState.level = ProgressionModel.clampLevel(PlayerLevel.get(player))
	end
	if type(xp) == "number" and xp == xp and xp >= 0 then
		progressionState.xp = math.floor(xp)
	end
	return progressionState
end

-- The local fighter's class decides whether their ult is Light or Heavy (default: Inferno Brawler).
local function localUltWeight(): UltRules.Weight
	local classId = Players.LocalPlayer:GetAttribute("ClassId")
	local class = if type(classId) == "string" then Classes[classId] else nil
	return (class or Classes.InfernoBrawler).ult.weight
end

local function effectiveCd(baseSeconds: number): number
	return ProgressionModel.effectiveCooldown(baseSeconds, getCurrentProgression())
end

local function getEffectiveAwakeningMeter(char: Model?): (number, boolean)
	local serverMeter = char and char:GetAttribute("AwakeningMeter")
	if type(serverMeter) == "number" and serverMeter == serverMeter then
		return serverMeter, true
	end
	return localAwakeningMeter, false
end

local function isAwakeningUnlocked(char: Model?): boolean
	if awakeningConsumed or lastAwakeningActive then
		return false
	end
	local meter = getEffectiveAwakeningMeter(char)
	return ProgressionModel.isAwakeningReady(meter)
end

local function grantOrganicCombatProgress(action: string, char: Model?)
	local player = Players.LocalPlayer
	local hasServerLvl = PlayerLevel.isPublished(player)
	if not hasServerLvl then
		local xpGain = ProgressionModel.XP_AWARDS[action]
		if xpGain then
			local gained = ProgressionModel.addXp(progressionState, xpGain)
			if gained > 0 then
				levelUpPulseUntil = os.clock() + 0.85
				SfxController.play("UiToggle")
			end
		end
	end
	local _, hasServerMeter = getEffectiveAwakeningMeter(char)
	if not hasServerMeter and not lastAwakeningActive then
		local meterGain = ProgressionModel.AWAKENING_GAIN[action]
		if meterGain then
			-- Ult charge gets harder to earn as the player levels (Heavy at level 1 is unchanged)
			local scale = UltRules.gainScale(localUltWeight(), getCurrentProgression().level)
			localAwakeningMeter = math.clamp(localAwakeningMeter + meterGain * scale, 0, 100)
			if
				awakeningConsumed
				and localAwakeningMeter < ProgressionModel.AWAKENING_READY_THRESHOLD
			then
				awakeningConsumed = false
			end
		end
	end
end

local function syncAbilitySlotNames()
	for _, slot in abilitySlots do
		if slot.action == "Ability1" or slot.action == "Ability2" or slot.action == "Ability3" then
			local variant = ProgressionModel.getEquippedSkillVariant(progressionState, slot.action)
			slot.name = variant.name
			slot.awakenedName = variant.awakenedName
			slot.nameLabel.Text = if lastAwakeningActive then variant.awakenedName else variant.name
		end
	end
end

local function localClass(): Classes.ClassDef
	local classId = Players.LocalPlayer:GetAttribute("ClassId")
	return (if type(classId) == "string" then Classes[classId] else nil) or Classes.InfernoBrawler
end

-- Class-driven card text: ult name, HEAVY/LIGHT tag and (for non-Inferno classes) ability names.
local function refreshClassUi()
	local class = localClass()
	local weight = class.ult.weight
	if ultWeightTag then
		ultWeightTag.Text = string.upper(weight) .. " ULT"
		ultWeightTag.TextColor3 = if weight == "Heavy" then COLOR_CRIMSON else COLOR_GOLD
	end
	if class.id == "InfernoBrawler" then
		syncAbilitySlotNames()
	end
	for _, slot in abilitySlots do
		if slot.action == "Awakening" then
			slot.name = class.ult.name
			slot.nameLabel.Text = if lastAwakeningActive then slot.awakenedName else slot.name
		elseif class.id ~= "InfernoBrawler" then
			local index = tonumber(string.sub(slot.action, -1))
			local ability = if index then class.abilities[index] else nil
			if ability then
				slot.name, slot.awakenedName = ability, ability
				slot.nameLabel.Text = ability
			end
		end
	end
end

local function refreshProfileUI()
	if not profileDrawer then
		return
	end
	local prog = getCurrentProgression()
	local banner = ProgressionModel.getBannerById(prog.equippedBannerId)
	local accent = Color3.fromHex(banner.accentHex)
	local bg = Color3.fromHex(banner.bgHex)
	local tierBadge = HudThemeModel.tierBadge(workspace:GetAttribute("ServerTierName"))
	if healthTierPill then
		HudTheme.setTierPill(healthTierPill, tierBadge)
	end
	if profileTierPill then
		HudTheme.setTierPill(profileTierPill, tierBadge)
	end

	if profileBannerCard then
		profileBannerCard.BackgroundColor3 = bg
		local st = profileBannerCard:FindFirstChildOfClass("UIStroke")
		if st then
			st.Color = accent
		end
	end
	if profileBannerTitle then
		profileBannerTitle.Text = string.upper(banner.title)
		profileBannerTitle.TextColor3 = accent
	end
	if profileBannerRank then
		profileBannerRank.Text = banner.rankTag
		profileBannerRank.BackgroundColor3 = accent
	end
	if profileClassLabel then
		local classId = Players.LocalPlayer:GetAttribute("ClassId")
		local class = (if type(classId) == "string" then Classes[classId] else nil)
			or Classes.InfernoBrawler
		profileClassLabel.Text = string.upper(class.name)
			.. "  |  "
			.. string.upper(class.difficulty)
	end
	if profileLevelLabel then
		profileLevelLabel.Text = string.format("LV %d / %d", prog.level, ProgressionModel.MAX_LEVEL)
	end
	local req = ProgressionModel.xpForNextLevel(prog.level)
	if profileXpFill then
		local frac = if req > 0 then math.clamp(prog.xp / req, 0, 1) else 1
		profileXpFill.Size = UDim2.fromScale(frac, 1)
		profileXpFill.BackgroundColor3 = accent
	end
	if profileXpLabel then
		profileXpLabel.Text = if req > 0
			then string.format("%d / %d XP", prog.xp, req)
			else "MAX LEVEL"
	end
	if profileStatsLabel then
		local cdrPct = math.floor(ProgressionModel.cdrReductionForLevel(prog.level) * 100 + 0.5)
		local char = Players.LocalPlayer and Players.LocalPlayer.Character
		local awkState = if lastAwakeningActive
			then "ACTIVE"
			elseif isAwakeningUnlocked(char) then "READY"
			else "LOCKED"
		profileStatsLabel.Text = string.format("CDR %d%%  •  AWAKENING: %s", cdrPct, awkState)
	end
	for slotAction, btn in profileSkillButtons do
		local equipped = ProgressionModel.getEquippedSkillVariant(prog, slotAction)
		local variants = ProgressionModel.getSkillVariantsForSlot(slotAction)
		local evolvedVar = variants[2]
		if evolvedVar and prog.level < evolvedVar.minLevel then
			btn.Text = string.format("%s  (LV %d EVOLVE)", equipped.name, evolvedVar.minLevel)
			btn.BackgroundColor3 = COLOR_BG_ELEV
			btn.TextColor3 = COLOR_MUTED
		else
			btn.Text = string.format(
				"%s  [%s]",
				equipped.name,
				if equipped.evolved then "EVOLVED" else "BASE"
			)
			btn.BackgroundColor3 = if equipped.evolved then COLOR_CRIMSON else COLOR_BG_ELEV
			btn.TextColor3 = COLOR_TEXT
		end
	end
end

local function applyDashImpulse(root: BasePart, humanoid: Humanoid)
	cleanupDashForce()
	local moveDir = humanoid.MoveDirection
	local flatDir = if moveDir.Magnitude > 0.05
		then Vector3.new(moveDir.X, 0, moveDir.Z)
		else Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	if flatDir.Magnitude < 1e-4 then
		flatDir = Vector3.new(0, 0, -1)
	end
	flatDir = flatDir.Unit

	local att = Instance.new("Attachment")
	att.Name = "DashVelocityAttachment"
	att.Parent = root

	local lv = Instance.new("LinearVelocity")
	lv.Name = "DashLinearVelocity"
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	lv.MaxAxesForce = Vector3.new(DASH_MAX_FORCE, 0, DASH_MAX_FORCE)
	lv.VectorVelocity = flatDir * DASH_SPEED
	lv.Parent = root

	dashAttachment = att
	dashVelocity = lv
	dashActiveUntil = os.clock() + DASH_DURATION

	dashCleanupThread = task.delay(DASH_DURATION, function()
		dashCleanupThread = nil
		cleanupDashForce()
	end)
end

local KEYCODE_LABEL_ALIASES: { [string]: string } = {
	ZERO = "0",
	ONE = "1",
	TWO = "2",
	THREE = "3",
	FOUR = "4",
	FIVE = "5",
	SIX = "6",
	SEVEN = "7",
	EIGHT = "8",
	NINE = "9",
}

local function inputToKeybindLabel(input: InputObject): string?
	if input.UserInputType == Enum.UserInputType.Keyboard then
		local raw = string.upper(input.KeyCode.Name)
		return KEYCODE_LABEL_ALIASES[raw] or raw
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
		return "M1"
	elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
		return "M2"
	end
	return nil
end

local function getCharacterParts(): (Model?, Humanoid?, BasePart?)
	local player = Players.LocalPlayer
	local char = player and player.Character
	if not char then
		return nil, nil, nil
	end
	local humanoid = char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart")
	local rootPart = if root and root:IsA("BasePart") then root else nil
	return char, humanoid, rootPart
end

local function findActionForInput(label: string): string?
	for _, action in HudLayoutModel.KEYBIND_ACTIONS do
		local bound = layoutState.keybinds[action]
		if bound ~= nil and string.upper(bound) == label then
			return action
		end
	end
	return nil
end

-- Tell the server the ult was pressed. Intent only: the server re-derives class, level, charge and
-- cooldown, and only then publishes the cast to everyone (UltService). Our own beam already played.
local function requestServerUlt()
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local event = remotes and remotes:FindFirstChild("RequestUltCast")
	if event and event:IsA("RemoteEvent") then
		ultRequestSeq += 1
		event:FireServer({ seq = ultRequestSeq })
	end
end

-- Tell the server a light attack was swung. Intent only: the server picks the combo stage, runs the hit
-- test and the damage, and answers with HitConfirm (HitFeedback plays the impact, hit-stop and camera).
local function requestServerLightAttack()
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local event = remotes and remotes:FindFirstChild("ActionRequest")
	if event and event:IsA("RemoteEvent") then
		actionRequestSeq += 1
		event:FireServer({ action = "LightAttack", seq = actionRequestSeq })
	end
end

-- Tell the server an ability was cast (slot 1-3). Intent only: the server runs the cooldown floor, the cone
-- hit test, damage and the Roar's shock push, and answers with HitConfirm (contact eruption).
local function requestServerAbility(slot: number)
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local event = remotes and remotes:FindFirstChild("ActionRequest")
	if event and event:IsA("RemoteEvent") then
		actionRequestSeq += 1
		event:FireServer({ action = "Ability", seq = actionRequestSeq, slot = slot })
	end
end

local function triggerCombatAction(action: string, fromBuffer: boolean?): boolean
	if editMode or not started then
		return false
	end

	local char, humanoid, root = getCharacterParts()
	if not (char and humanoid) or isCharacterActionBlocked(char, humanoid) then
		return false
	end

	local now = os.clock()

	if action == "LightAttack" then
		-- the click or tap in the drop window is the drop-in blast, not a punch
		if
			DropBlastRules.inWindow(
				char:GetAttribute("SpawnDropState"),
				char:GetAttribute("SpawnDropLandedAt"),
				workspace:GetServerTimeNow()
			)
		then
			return false
		end
		if now < lightAttackReadyAt then
			return false
		end
		if (now - lastMeleeAt) > MELEE_COMBO_RESET_SECONDS then
			meleeComboStep = 1
		end
		local stage = meleeComboStep
		local animKey = "MeleeHit" .. tostring(stage)
		if not AnimationController.play(animKey) then
			return false
		end
		ProceduralAnimator.play(animKey)
		local punchWeight = TIER_PUNCH_WEIGHT[ProceduralAnimator.getTier()] or 1
		CameraFx.strikePunch(stage, MELEE_ARMS[stage], punchWeight)
		lastMeleeAt = now
		lightAttackReadyAt = now + effectiveCd(ProgressionModel.BASE_COOLDOWNS.LightAttack)
		meleeComboStep = (stage % 4) + 1
		if root then
			InfernoVfx.playMeleeHit(root.CFrame * CFrame.new(0, 0, -3.5), stage, char)
			-- heavy "bass" layer on top of the existing hit VFX, plus a camera hit on the finisher
			InfernoVfx.playImpactKick(
				root.CFrame * CFrame.new(0, 0, -3.5),
				IMPACT_STAGE_WEIGHT[stage] * punchWeight,
				char
			)
			if stage == 4 then
				Afterimage.snap(char, FxTint.forPlayer(Players.LocalPlayer).glow, 0.3)
			end
		end
		InfernoMoves.swing(char, stage)
		requestServerLightAttack()
		grantOrganicCombatProgress("LightAttack", char)
		return true
	elseif action == "Block" then
		if heldBlockInput then
			return false
		end
		if not AnimationController.play("Block") then
			return false
		end
		ProceduralAnimator.play("Block")
		heldBlockInput = true
		if root then
			InfernoVfx.playBlockClang(root.CFrame * CFrame.new(0, 0.3, -2.5), char)
		end
		return true
	elseif action == "Dash" then
		if now < dashReadyAt or now < dashActiveUntil then
			if not fromBuffer then
				InputBufferModel.queue(inputBuffer, "Dash", now)
			end
			return false
		end
		if not AnimationController.play("DirectionalDash") then
			if not fromBuffer then
				InputBufferModel.queue(inputBuffer, "Dash", now)
			end
			return false
		end
		-- Presentation only: pick the dash clip from the held move direction in character space
		local moveLocal = if root
			then root.CFrame:VectorToObjectSpace(humanoid.MoveDirection)
			else Vector3.zero
		ProceduralAnimator.play(ProceduralAnimator.dashClipFor(moveLocal.X, moveLocal.Z))
		dashReadyAt = now + effectiveCd(ProgressionModel.BASE_COOLDOWNS.Dash)
		if root then
			applyDashImpulse(root, humanoid)
			local dashDir = if humanoid.MoveDirection.Magnitude > 0.05
				then humanoid.MoveDirection
				else root.CFrame.LookVector
			InfernoVfx.playDashBurst(root.CFrame, dashDir, char)
			Afterimage.trail(char, FxTint.forPlayer(Players.LocalPlayer).glow, 0.35, 0.06)
			InfernoMoves.dash(char)
		end
		grantOrganicCombatProgress("Dash", char)
		return true
	elseif action == "Jump" then
		local humState = humanoid:GetState()
		if
			humState ~= Enum.HumanoidStateType.Freefall
			and humState ~= Enum.HumanoidStateType.Jumping
			and humState ~= Enum.HumanoidStateType.Dead
		then
			humanoid.Jump = true
			pcall(function()
				humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
			end)
			ProceduralAnimator.play("Jump")
			InfernoMoves.jump(char)
			SfxController.play("JumpBurst", root)
			return true
		end
		return false
	elseif action == "Ability1" then
		local slot = abilitySlots["1"]
		if not slot or slot.readyAt > now then
			if not fromBuffer then
				InputBufferModel.queue(inputBuffer, "Ability1", now)
			end
			return false
		end
		if not AnimationController.play("Fire1EmberBurst") then
			if not fromBuffer then
				InputBufferModel.queue(inputBuffer, "Ability1", now)
			end
			return false
		end
		ProceduralAnimator.play("Fire1EmberBurst")
		local cd = effectiveCd(ProgressionModel.BASE_COOLDOWNS.Ability1)
		slot.duration = cd
		slot.readyAt = now + cd
		-- close-range fist: arm flames, hips into the punch, eruption on confirmed contact (no projectile)
		InfernoMoves.play(char, 1)
		requestServerAbility(1)
		grantOrganicCombatProgress("Ability1", char)
		return true
	elseif action == "Ability2" then
		local slot = abilitySlots["2"]
		if not slot or slot.readyAt > now then
			if not fromBuffer then
				InputBufferModel.queue(inputBuffer, "Ability2", now)
			end
			return false
		end
		if not AnimationController.play("Fire2BrawlerRush") then
			if not fromBuffer then
				InputBufferModel.queue(inputBuffer, "Ability2", now)
			end
			return false
		end
		ProceduralAnimator.play("Fire2BrawlerRush")
		local cd = effectiveCd(ProgressionModel.BASE_COOLDOWNS.Ability2)
		slot.duration = cd
		slot.readyAt = now + cd
		InfernoMoves.play(char, 2)
		requestServerAbility(2)
		grantOrganicCombatProgress("Ability2", char)
		return true
	elseif action == "Ability3" then
		local slot = abilitySlots["3"]
		if not slot or slot.readyAt > now then
			if not fromBuffer then
				InputBufferModel.queue(inputBuffer, "Ability3", now)
			end
			return false
		end
		if not AnimationController.play("Fire3FlameUpper") then
			if not fromBuffer then
				InputBufferModel.queue(inputBuffer, "Ability3", now)
			end
			return false
		end
		ProceduralAnimator.play("Fire3FlameUpper")
		local cd = effectiveCd(ProgressionModel.BASE_COOLDOWNS.Ability3)
		slot.duration = cd
		slot.readyAt = now + cd
		InfernoMoves.play(char, 3)
		requestServerAbility(3)
		grantOrganicCombatProgress("Ability3", char)
		return true
	elseif action == "Awakening" then
		local slot = abilitySlots["G"]
		-- Strict lock gate: no VFX, no SFX, no cooldown consumed while locked.
		if
			not debugBypassUltGate
			and (not slot or slot.readyAt > now or not isAwakeningUnlocked(char))
		then
			return false
		end
		if not slot then
			return false
		end
		local ultWeight: UltRules.Weight = localUltWeight()
		-- Ult cooldown ignores CDR so the HUD and the server's UltState agree to the second
		local cd = UltRules.cooldownSeconds(ultWeight, getCurrentProgression().level)
		slot.duration = cd
		slot.readyAt = now + cd
		awakeningConsumed = true
		localAwakeningMeter = 0
		-- ~2 s cutscene: the slam pose, the swoop, Dragon Force lighting up as the beam releases
		if not AwakeningCutscene.play(char) then
			ProceduralAnimator.play("AwakeningSlam")
			DragonForce.activate(char, UltRules.AWAKENED_SECONDS)
		end
		HudLayoutController.setAwakeningActive(true, AWAKENING_PREVIEW_DURATION)
		SfxController.play("AwakeningActivate", root)
		if root then
			InfernoVfx.playAwakeningBurst(root.CFrame * CFrame.new(0, -2.5, 0), char)
		end
		-- Sky beam, level-scaling environment and menu/world shake (weight comes from the class).
		UltPresentation.castLocal(
			char,
			ultWeight,
			Players.LocalPlayer:GetAttribute("ClassId") :: string?,
			Players.LocalPlayer:GetAttribute("UltPalette") :: string?,
			getCurrentProgression().level
		)
		if not debugBypassUltGate then
			requestServerUlt() -- Studio debug casts go through StudioDebugRequest instead
		end
		return true
	end

	return false
end

local function endCombatAction(action: string)
	if action == "Block" and heldBlockInput then
		heldBlockInput = false
		ProceduralAnimator.stopClip("Block")
		if AnimationController.getActiveAction() == "Block" then
			AnimationController.stopAction()
		end
	end
end

local screenGui: ScreenGui? = nil
local editorDrawer: Frame? = nil
local editorTitle: TextLabel? = nil
local scaleReadout: TextLabel? = nil
local opacityReadout: TextLabel? = nil
local visibilityBtn: TextButton? = nil
local rebindLabel: TextLabel? = nil
local rebindBtn: TextButton? = nil
local presetButtons: { [string]: TextButton } = {}
local widgetRefs: { [string]: WidgetRef } = {}
local actionButtons: { [string]: ActionButtonRef } = {}

local hpBigLabel: TextLabel? = nil
local hpMaxLabel: TextLabel? = nil
local stateBadgeLabel: TextLabel? = nil
local stateBadgeStroke: UIStroke? = nil
local hpFill: Frame? = nil
local hpDrain: Frame? = nil
local progressionLabel: TextLabel? = nil
local awakeningFill: Frame? = nil
local awakeningValueLabel: TextLabel? = nil
local awakeningStatusLabel: TextLabel? = nil
local awakeningTitleLabel: TextLabel? = nil
local awakeningTimerFill: Frame? = nil
local awakeningPanelStroke: UIStroke? = nil
local healthPanelStroke: UIStroke? = nil
local profileDrawerScale: UIScale? = nil
local comboPips: { ComboPip } = {}
local comboPopUntil: { number } = {}
local lastComboLit = 0
local slotCastUntil: { [string]: number } = {}
local crest: HudTheme.Emblem? = nil
local awakeningBanner: Frame? = nil

-- Live ViewportFrame portrait state
local portraitWorld: WorldModel? = nil
local portraitCamera: Camera? = nil
local portraitModel: Model? = nil
local portraitPlaceholder: TextLabel? = nil
local portraitBuildToken = 0

local connections: { RBXScriptConnection } = {}
local dragActiveId: HudLayoutModel.WidgetId? = nil
local dragStartMouse = Vector2.zero
local dragStartPos = Vector2.zero

local function getViewport(): (number, number)
	local cam = workspace.CurrentCamera
	if cam then
		return math.max(1, cam.ViewportSize.X), math.max(1, cam.ViewportSize.Y)
	end
	return 1920, 1080
end

local function addCorner(parent: Instance, radius: UDim): UICorner
	local c = Instance.new("UICorner")
	c.CornerRadius = radius
	c.Parent = parent
	return c
end

local function addGradient(parent: Instance, c0: Color3, c1: Color3, rotation: number?): UIGradient
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(c0, c1)
	g.Rotation = rotation or 0
	g.Parent = parent
	return g
end

local function makeStroke(
	parent: Instance,
	color: Color3,
	thickness: number,
	transp: number
): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.Transparency = transp
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

-- Portrait lifecycle: safe clone + cleanup + bust framing on local player's actual character rig.
local function clearPortrait()
	portraitBuildToken += 1
	if portraitModel then
		portraitModel:Destroy()
		portraitModel = nil
	end
	if portraitWorld then
		for _, child in portraitWorld:GetChildren() do
			child:Destroy()
		end
	end
	if portraitPlaceholder then
		portraitPlaceholder.Visible = true
	end
end

local function framePortraitCamera(rig: Model)
	local cam = portraitCamera
	if not cam then
		return
	end
	local head = rig:FindFirstChild("Head")
	local root = rig:FindFirstChild("HumanoidRootPart") or rig.PrimaryPart
	local anchor: BasePart? = if head and head:IsA("BasePart")
		then head
		elseif root and root:IsA("BasePart") then root
		else nil
	if not anchor then
		return
	end

	local target = anchor.Position + Vector3.new(0, -0.18, 0)
	local lookDir = anchor.CFrame.LookVector
	local rightDir = anchor.CFrame.RightVector
	-- 3/4 bust angle facing the character slightly from the front-right
	local camPos = target + lookDir * 2.9 + rightDir * 0.85 + Vector3.new(0, 0.25, 0)
	cam.FieldOfView = 38
	cam.CFrame = CFrame.lookAt(camPos, target)
end

local function rebuildPortrait(character: Model?)
	clearPortrait()
	local myToken = portraitBuildToken
	local world = portraitWorld
	if not (character and world and world.Parent) then
		return
	end

	-- Allow brief replication of Head/appearance accessories without blocking startup
	task.spawn(function()
		if not character:FindFirstChild("Head") then
			character:WaitForChild("Head", 3)
		end
		if myToken ~= portraitBuildToken or not world.Parent or not character.Parent then
			return
		end

		local wasArchivable = character.Archivable
		character.Archivable = true
		local okClone, cloned = pcall(function()
			return character:Clone()
		end)
		character.Archivable = wasArchivable
		if not okClone or not cloned or not cloned:IsA("Model") then
			return
		end

		-- Strip scripts, sounds, emitters, overlays, and collisions so the portrait is purely visual
		for _, desc in cloned:GetDescendants() do
			if
				desc:IsA("LuaSourceContainer")
				or desc:IsA("Sound")
				or desc:IsA("ParticleEmitter")
				or desc:IsA("Trail")
				or desc:IsA("Beam")
				or desc:IsA("BillboardGui")
				or desc:IsA("ForceField")
				or desc:IsA("Light")
			then
				desc:Destroy()
			elseif desc:IsA("BasePart") then
				desc.Anchored = true
				desc.CanCollide = false
				desc.CanQuery = false
				desc.CanTouch = false
				desc.CastShadow = false
			end
		end

		local hum = cloned:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		end

		if myToken ~= portraitBuildToken or not world.Parent then
			cloned:Destroy()
			return
		end

		cloned.Name = "LocalPortraitRig"
		cloned.Parent = world
		portraitModel = cloned
		framePortraitCamera(cloned)
		if portraitPlaceholder then
			portraitPlaceholder.Visible = false
		end
	end)
end

local function applyWidgetTransform(id: string)
	local ref = widgetRefs[id]
	local w = layoutState.widgets[id]
	if not ref or not w then
		return
	end
	local vw, vh = getViewport()
	local clamped = HudLayoutModel.clampToScreen(w, vw, vh)
	layoutState.widgets[id] = clamped

	ref.frame.AnchorPoint = Vector2.new(clamped.anchorX, clamped.anchorY)
	ref.frame.Position = UDim2.fromScale(clamped.posX, clamped.posY)
	ref.frame.Size = UDim2.fromOffset(clamped.width, clamped.height)
	local isActionButton = id == "LightAttack" or id == "Block" or id == "Dash" or id == "Jump"
	local showTouchButtons = if touchControlsOverride ~= nil
		then touchControlsOverride
		else UserInputService.TouchEnabled
	local hideActionButton = isActionButton and not showTouchButtons
	ref.frame.Visible = if editMode then true elseif hideActionButton then false else clamped.visible
	ref.scale.Scale = clamped.scale

	if ref.canvasGroup then
		ref.canvasGroup.GroupTransparency = math.clamp(1 - clamped.opacity, 0, 0.75)
	end
	if ref.dragOverlay then
		ref.dragOverlay.Visible = editMode
	end
	if ref.outline then
		ref.outline.Enabled = editMode
		if selectedId == id then
			ref.outline.Color = COLOR_GOLD
			ref.outline.Thickness = 2.4
		else
			ref.outline.Color = COLOR_EMBER
			ref.outline.Thickness = 1.2
		end
	end
end

local function refreshKeybindLabels()
	for _, slot in abilitySlots do
		slot.keyPlate.Text = layoutState.keybinds[slot.action] or slot.key
	end
	for _, ref in actionButtons do
		ref.keyTag.Text = layoutState.keybinds[ref.id] or ""
	end
end

local function refreshEditorReadouts()
	if editorTitle then
		editorTitle.Text = string.format("LAYOUT  •  %s  (%s)", layoutState.preset, selectedId)
	end
	local w = layoutState.widgets[selectedId]
	if w then
		if scaleReadout then
			scaleReadout.Text = string.format("SCALE  %.2fx", w.scale)
		end
		if opacityReadout then
			opacityReadout.Text = string.format("OPACITY  %d%%", math.floor(w.opacity * 100 + 0.5))
		end
		if visibilityBtn then
			if w.essential then
				visibilityBtn.Text = "LOCKED ON"
				visibilityBtn.BackgroundColor3 = COLOR_BG_ELEV
				visibilityBtn.TextColor3 = COLOR_MUTED
			elseif w.visible then
				visibilityBtn.Text = "HIDE"
				visibilityBtn.BackgroundColor3 = COLOR_BG_ELEV
				visibilityBtn.TextColor3 = COLOR_TEXT
			else
				visibilityBtn.Text = "SHOW"
				visibilityBtn.BackgroundColor3 = COLOR_EMBER
				visibilityBtn.TextColor3 = COLOR_INK
			end
		end
	end
	local kbAction = HudLayoutModel.KEYBIND_ACTIONS[selectedKeybindIndex]
	if rebindLabel and kbAction then
		rebindLabel.Text =
			string.format("KEY: %s [%s]", kbAction, layoutState.keybinds[kbAction] or "--")
	end
	if rebindBtn then
		if awaitingRebindAction ~= nil then
			rebindBtn.Text = "PRESS KEY..."
			rebindBtn.BackgroundColor3 = COLOR_GOLD
			rebindBtn.TextColor3 = COLOR_INK
		else
			rebindBtn.Text = "REBIND"
			rebindBtn.BackgroundColor3 = COLOR_BG_ELEV
			rebindBtn.TextColor3 = COLOR_TEXT
		end
	end
	for presetName, btn in presetButtons do
		local active = (presetName == layoutState.preset)
		btn.BackgroundColor3 = if active then COLOR_EMBER else COLOR_BG_ELEV
		btn.TextColor3 = if active then COLOR_INK else COLOR_TEXT
	end
	refreshKeybindLabels()
end

local function refreshAllWidgets()
	for _, id in HudLayoutModel.WIDGET_IDS do
		applyWidgetTransform(id)
	end
	local showTouchButtons = if touchControlsOverride ~= nil
		then touchControlsOverride
		else UserInputService.TouchEnabled
	for id, btnRef in actionButtons do
		local clamped = layoutState and layoutState.widgets and layoutState.widgets[id]
		local baseVisible = if clamped then clamped.visible else true
		btnRef.button.Visible = if editMode
			then true
			elseif not showTouchButtons then false
			else baseVisible
	end
end

local function registerWidget(parent: Instance, id: HudLayoutModel.WidgetId): (Frame, CanvasGroup)
	local w = layoutState.widgets[id]
	local root = Instance.new("Frame")
	root.Name = "Widget_" .. id
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromOffset(w.width, w.height)
	root.Parent = parent

	local scale = Instance.new("UIScale")
	scale.Scale = w.scale
	scale.Parent = root

	local cg = Instance.new("CanvasGroup")
	cg.Name = "Content"
	cg.Size = UDim2.fromScale(1, 1)
	cg.BackgroundTransparency = 1
	cg.Parent = root

	local outline = makeStroke(root, COLOR_EMBER, 1.5, 0.12)
	outline.Enabled = false
	addCorner(root, CORNER_CARD)

	local dragBtn = Instance.new("TextButton")
	dragBtn.Name = "DragHandle"
	dragBtn.Size = UDim2.fromScale(1, 1)
	dragBtn.BackgroundColor3 = COLOR_GOLD
	dragBtn.BackgroundTransparency = 0.86
	dragBtn.Text = id
	dragBtn.Font = FONT_TITLE
	dragBtn.TextSize = 11
	dragBtn.TextColor3 = COLOR_TEXT
	dragBtn.AutoButtonColor = false
	dragBtn.Visible = false
	dragBtn.ZIndex = 20
	dragBtn.Parent = root
	addCorner(dragBtn, CORNER_CARD)

	dragBtn.InputBegan:Connect(function(input)
		if
			not editMode
			or (
				input.UserInputType ~= Enum.UserInputType.MouseButton1
				and input.UserInputType ~= Enum.UserInputType.Touch
			)
		then
			return
		end
		selectedId = id
		dragActiveId = id
		dragStartMouse = Vector2.new(input.Position.X, input.Position.Y)
		local current = layoutState.widgets[id]
		dragStartPos = Vector2.new(current.posX, current.posY)
		refreshAllWidgets()
	end)

	widgetRefs[id] = {
		id = id,
		frame = root,
		scale = scale,
		canvasGroup = cg,
		dragOverlay = dragBtn,
		outline = outline,
	}
	return root, cg
end

-- Bold combined card: level crest, title + server badge + combo shards on the left, chunky HP bar on the right.
local function buildHealthHeader(parent: Instance)
	local _, cg = registerWidget(parent, "HealthHeader")

	-- Inset 3 px so the 2.5 px outer stroke is not clipped by the CanvasGroup
	local card, panelStroke = HudTheme.panel(cg, { name = "HealthCard" })
	card.Position = UDim2.fromOffset(3, 3)
	card.Size = UDim2.new(1, -6, 1, -6)
	healthPanelStroke = panelStroke

	crest = HudTheme.emblem(card, UDim2.fromOffset(6, 2), 38)

	local styleTag = Instance.new("TextLabel")
	styleTag.Position = UDim2.fromOffset(50, 2)
	styleTag.Size = UDim2.fromOffset(140, 14)
	styleTag.BackgroundTransparency = 1
	styleTag.TextXAlignment = Enum.TextXAlignment.Left
	styleTag.Font = FONT_NUM
	styleTag.TextSize = 12
	styleTag.TextColor3 = COLOR_TEXT
	styleTag.TextStrokeTransparency = 0.2
	styleTag.TextStrokeColor3 = Color3.fromHex("#1A0608")
	styleTag.Text = "INFERNO BRAWLER"
	styleTag.Parent = card

	healthTierPill = HudTheme.tierPill(card, UDim2.fromOffset(50, 17), 52)

	local progLbl = Instance.new("TextLabel")
	progLbl.Name = "ProgressionBadge"
	progLbl.Position = UDim2.fromOffset(108, 17)
	progLbl.Size = UDim2.fromOffset(88, 14)
	progLbl.BackgroundTransparency = 1
	progLbl.TextXAlignment = Enum.TextXAlignment.Left
	progLbl.Font = FONT_MONO
	progLbl.TextSize = 9
	progLbl.TextColor3 = COLOR_GOLD
	progLbl.TextStrokeTransparency = 0.3
	progLbl.Text = ProgressionModel.formatHudBadge(getCurrentProgression())
	progLbl.Parent = card
	progressionLabel = progLbl

	-- Combo shards: diamonds that ignite per swing already thrown; the fourth (finisher) is larger and molten
	for i = 1, 4 do
		local shard = Instance.new("Frame")
		shard.Name = "ComboShard" .. i
		shard.AnchorPoint = Vector2.new(0.5, 0.5)
		shard.Position = UDim2.fromOffset(58 + (i - 1) * 22, 36)
		shard.Size = UDim2.fromOffset(8, 8)
		shard.Rotation = 45
		shard.BackgroundColor3 = if i == 4 then COLOR_GOLD else COLOR_EMBER
		shard.BackgroundTransparency = 1
		shard.BorderSizePixel = 0
		shard.Parent = card
		local shardScale = Instance.new("UIScale")
		shardScale.Scale = if i == 4 then 1.2 else 1
		shardScale.Parent = shard
		local shardStroke = makeStroke(shard, Color3.fromHex("#1A0608"), 1.5, 1)
		table.insert(comboPips, { frame = shard, scale = shardScale, stroke = shardStroke })
	end

	-- Slanted divider
	local divider = Instance.new("Frame")
	divider.AnchorPoint = Vector2.new(0.5, 0.5)
	divider.Position = UDim2.new(0, 200, 0.5, 0)
	divider.Size = UDim2.fromOffset(3, 34)
	divider.Rotation = 12
	divider.BackgroundColor3 = COLOR_GOLD
	divider.BackgroundTransparency = 0.35
	divider.BorderSizePixel = 0
	divider.Parent = card

	local hpBig = Instance.new("TextLabel")
	hpBig.Name = "HpNumeric"
	hpBig.Position = UDim2.fromOffset(208, 2)
	hpBig.Size = UDim2.fromOffset(60, 18)
	hpBig.BackgroundTransparency = 1
	hpBig.TextXAlignment = Enum.TextXAlignment.Left
	hpBig.Font = FONT_NUM
	hpBig.TextSize = 15
	hpBig.TextColor3 = COLOR_TEXT
	hpBig.TextStrokeTransparency = 0
	hpBig.TextStrokeColor3 = Color3.fromHex("#1A0608")
	hpBig.Text = "HP --"
	hpBig.Parent = card
	hpBigLabel = hpBig

	local hpMax = Instance.new("TextLabel")
	hpMax.Name = "HpMax"
	hpMax.Position = UDim2.fromOffset(264, 4)
	hpMax.Size = UDim2.fromOffset(86, 14)
	hpMax.BackgroundTransparency = 1
	hpMax.TextXAlignment = Enum.TextXAlignment.Right
	hpMax.Font = FONT_NUM
	hpMax.TextSize = 11
	hpMax.TextColor3 = COLOR_MUTED
	hpMax.TextStrokeTransparency = 0.1
	hpMax.TextStrokeColor3 = Color3.fromHex("#1A0608")
	hpMax.Text = "/ --"
	hpMax.Parent = card
	hpMaxLabel = hpMax

	-- Chunky bar: dark outlined track, bright->gold->crimson drain ghost, glossy fill with hazard stripes
	local track = Instance.new("Frame")
	track.Name = "HpTrack"
	track.Position = UDim2.fromOffset(208, 22)
	track.Size = UDim2.fromOffset(142, 16)
	track.BackgroundColor3 = Color3.fromHex("#0A0405")
	track.BorderSizePixel = 0
	track.ClipsDescendants = true
	track.Parent = card
	addCorner(track, UDim.new(0, 4))
	makeStroke(track, Color3.fromHex("#050203"), 2, 0)

	local drain = Instance.new("Frame")
	drain.Size = UDim2.fromScale(0, 1)
	drain.BackgroundColor3 = Color3.new(1, 1, 1)
	drain.BorderSizePixel = 0
	drain.ZIndex = 1
	drain.Parent = track
	local drainColors = Instance.new("UIGradient")
	drainColors.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(0.5, COLOR_GOLD),
		ColorSequenceKeypoint.new(1, COLOR_CRIMSON),
	})
	drainColors.Parent = drain
	hpDrain = drain

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = COLOR_EMBER
	fill.BorderSizePixel = 0
	fill.ClipsDescendants = true
	fill.ZIndex = 2
	fill.Parent = track
	addGradient(fill, Color3.new(1, 1, 1), Color3.fromHex("#9A9A9A"), 90)
	for s = 0, 13 do
		local stripe = Instance.new("Frame")
		stripe.Name = "Hazard"
		stripe.Position = UDim2.fromOffset(s * 11 - 6, -8)
		stripe.Size = UDim2.fromOffset(4, 34)
		stripe.Rotation = 35
		stripe.BackgroundColor3 = Color3.new(1, 1, 1)
		stripe.BackgroundTransparency = 0.86
		stripe.BorderSizePixel = 0
		stripe.ZIndex = 3
		stripe.Parent = fill
	end
	local gloss = Instance.new("Frame")
	gloss.Name = "Gloss"
	gloss.Size = UDim2.fromScale(1, 0.4)
	gloss.BackgroundColor3 = Color3.new(1, 1, 1)
	gloss.BackgroundTransparency = 0.72
	gloss.BorderSizePixel = 0
	gloss.ZIndex = 4
	gloss.Parent = fill
	hpFill = fill

	-- Keep portrait/state refs cleared cleanly (removed from mockup layout)
	portraitWorld = nil
	portraitCamera = nil
	portraitPlaceholder = nil
	stateBadgeLabel = nil
	stateBadgeStroke = nil
end

-- Heavy battle cards: crimson/ember plates with a tint strip, a chunky askew keycap, a full-card cooldown wipe
-- and a big countdown. Each card sits in a 186x34 cell with the card inset 3 px so its thick stroke is not clipped.
local function buildAbilityStack(parent: Instance)
	local _, cg = registerWidget(parent, "AbilityStack")
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Vertical
	list.Padding = UDim.new(0, 3)
	list.Parent = cg

	for _, def in ABILITY_DEFS do
		local isUlt = def.key == "G"
		local accent = if isUlt then COLOR_GOLD else COLOR_EMBER

		local cell = Instance.new("Frame")
		cell.Name = "Cell_" .. def.key
		cell.Size = UDim2.fromOffset(186, 34)
		cell.BackgroundTransparency = 1
		cell.Parent = cg

		local slot = Instance.new("Frame")
		slot.Name = "Slot_" .. def.key
		slot.Position = UDim2.fromOffset(3, 3)
		slot.Size = UDim2.new(1, -6, 1, -6)
		slot.BackgroundColor3 = Color3.new(1, 1, 1)
		slot.BackgroundTransparency = 0.04
		slot.ClipsDescendants = true
		slot.Parent = cell
		addCorner(slot, UDim.new(0, 6))
		local heat = Instance.new("UIGradient")
		heat.Rotation = 0
		heat.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromHex(if isUlt then "#B01C22" else "#7A1A12")),
			ColorSequenceKeypoint.new(0.6, Color3.fromHex(if isUlt then "#4A1410" else "#2A0E10")),
			ColorSequenceKeypoint.new(1, Color3.fromHex("#12080A")),
		})
		heat.Parent = slot

		-- Tint strip down the left edge (fire for attacks, gold-to-red crown strip for the ult)
		local accentBar = Instance.new("Frame")
		accentBar.Name = "AccentBar"
		accentBar.Size = UDim2.new(0, 6, 1, 0)
		accentBar.BackgroundColor3 = Color3.new(1, 1, 1)
		accentBar.BorderSizePixel = 0
		accentBar.ZIndex = 2
		accentBar.Parent = slot
		addGradient(
			accentBar,
			if isUlt then COLOR_GOLD else COLOR_EMBER,
			if isUlt then COLOR_CRIMSON else Color3.fromHex("#B0141C"),
			90
		)
		local topShine = Instance.new("Frame")
		topShine.Name = "TopShine"
		topShine.Size = UDim2.new(1, 0, 0, 2)
		topShine.BackgroundColor3 = Color3.new(1, 1, 1)
		topShine.BackgroundTransparency = 0.75
		topShine.BorderSizePixel = 0
		topShine.ZIndex = 2
		topShine.Parent = slot
		local slab = Instance.new("Frame")
		slab.Name = "Slab"
		slab.AnchorPoint = Vector2.new(0.5, 0.5)
		slab.Position = UDim2.new(0, 142, 0.5, 0)
		slab.Size = UDim2.fromOffset(8, 60)
		slab.Rotation = 20
		slab.BackgroundColor3 = accent
		slab.BackgroundTransparency = 0.82
		slab.BorderSizePixel = 0
		slab.ZIndex = 1
		slab.Parent = slot
		if isUlt then
			-- crown: a gold bar and three notches across the top
			local crown = Instance.new("Frame")
			crown.Name = "CrownBar"
			crown.Size = UDim2.new(1, 0, 0, 3)
			crown.BackgroundColor3 = COLOR_GOLD
			crown.BorderSizePixel = 0
			crown.ZIndex = 3
			crown.Parent = slot
			for n = 0, 2 do
				local notch = Instance.new("Frame")
				notch.Name = "CrownNotch"
				notch.AnchorPoint = Vector2.new(0.5, 0.5)
				notch.Position = UDim2.fromOffset(44 + n * 22, 1)
				notch.Size = UDim2.fromOffset(8, 8)
				notch.Rotation = 45
				notch.BackgroundColor3 = COLOR_GOLD
				notch.BorderSizePixel = 0
				notch.ZIndex = 3
				notch.Parent = slot
			end
		end

		local stroke = makeStroke(slot, if isUlt then COLOR_GOLD else COLOR_EMBER, 2, 0.1)

		local wipe = Instance.new("Frame")
		wipe.AnchorPoint = Vector2.new(0, 1)
		wipe.Position = UDim2.fromScale(0, 1)
		wipe.Size = UDim2.fromScale(1, 0)
		wipe.BackgroundColor3 = COLOR_WIPE
		wipe.BackgroundTransparency = 0.1
		wipe.BorderSizePixel = 0
		wipe.ZIndex = 3
		wipe.Parent = slot

		local wipeEdge = Instance.new("Frame")
		wipeEdge.Name = "WipeEdge"
		wipeEdge.Position = UDim2.fromScale(0, 0)
		wipeEdge.Size = UDim2.new(1, 0, 0, 2)
		wipeEdge.BackgroundColor3 = accent
		wipeEdge.BackgroundTransparency = 0.05
		wipeEdge.BorderSizePixel = 0
		wipeEdge.Visible = false
		wipeEdge.ZIndex = 4
		wipeEdge.Parent = wipe

		-- Golden flare burst: flashes on cast and when the cooldown ends
		local flare = Instance.new("Frame")
		flare.Name = "Flare"
		flare.Size = UDim2.fromScale(1, 1)
		flare.BackgroundColor3 = COLOR_GOLD
		flare.BackgroundTransparency = 1
		flare.BorderSizePixel = 0
		flare.ZIndex = 5
		flare.Parent = slot
		addGradient(flare, Color3.new(1, 1, 1), Color3.fromHex("#FF8A1F"), 0)

		local keyPlate = HudTheme.keycap(slot, layoutState.keybinds[def.action] or def.key, 22)
		keyPlate.AnchorPoint = Vector2.new(0, 0.5)
		keyPlate.Position = UDim2.new(0, 11, 0.5, 0)
		keyPlate.Rotation = -6
		keyPlate.BackgroundColor3 = if isUlt then COLOR_CRIMSON else COLOR_EMBER
		keyPlate.TextColor3 = if isUlt then COLOR_TEXT else COLOR_INK
		keyPlate.ZIndex = 6
		local keyScale = Instance.new("UIScale")
		keyScale.Parent = keyPlate

		local nameLbl = Instance.new("TextLabel")
		nameLbl.AnchorPoint = Vector2.new(0, 0.5)
		nameLbl.Position = UDim2.new(0, 40, 0.5, if isUlt then -4 else 0)
		nameLbl.Size = UDim2.fromOffset(98, 14)
		nameLbl.BackgroundTransparency = 1
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.TextScaled = true
		nameLbl.TextColor3 = COLOR_TEXT
		nameLbl.TextStrokeTransparency = 0.25
		nameLbl.TextStrokeColor3 = Color3.fromHex("#1A0608")
		nameLbl.Font = FONT_NUM
		nameLbl.Text = def.name
		nameLbl.ZIndex = 6
		nameLbl.Parent = slot
		local nameFit = Instance.new("UITextSizeConstraint")
		nameFit.MaxTextSize = 11
		nameFit.MinTextSize = 6
		nameFit.Parent = nameLbl

		local cdRing = Instance.new("Frame")
		cdRing.Name = "CdRing"
		cdRing.AnchorPoint = Vector2.new(1, 0.5)
		cdRing.Position = UDim2.new(1, -8, 0.5, 0)
		cdRing.Size = UDim2.fromOffset(24, 24)
		cdRing.BackgroundColor3 = Color3.fromHex("#0A0405")
		cdRing.BackgroundTransparency = 0.3
		cdRing.ZIndex = 5
		cdRing.Parent = slot
		addCorner(cdRing, CORNER_PILL)
		makeStroke(cdRing, accent, 1.5, 0.2)

		-- Ult weight tag so a long Heavy cooldown never looks like a bug
		if isUlt then
			local tag = Instance.new("TextLabel")
			tag.Name = "WeightTag"
			tag.AnchorPoint = Vector2.new(0, 1)
			tag.Position = UDim2.new(0, 40, 1, -2)
			tag.Size = UDim2.fromOffset(60, 9)
			tag.BackgroundTransparency = 1
			tag.TextXAlignment = Enum.TextXAlignment.Left
			tag.Font = FONT_MONO
			tag.TextSize = 7
			local weightText = string.upper(localUltWeight())
			tag.Text = weightText .. " ULT"
			tag.TextColor3 = if weightText == "HEAVY" then COLOR_GOLD else COLOR_TEXT
			tag.ZIndex = 6
			tag.Parent = slot
			ultWeightTag = tag
		end

		-- Oversized countdown: scales itself down to fit when the text is long
		local timerLbl = Instance.new("TextLabel")
		timerLbl.AnchorPoint = Vector2.new(0.5, 0.5)
		timerLbl.Position = UDim2.fromScale(0.5, 0.5)
		timerLbl.Size = UDim2.fromOffset(40, 26)
		timerLbl.BackgroundTransparency = 1
		timerLbl.TextXAlignment = Enum.TextXAlignment.Center
		timerLbl.TextColor3 = COLOR_MUTED
		timerLbl.Font = FONT_MONO
		timerLbl.TextScaled = true
		timerLbl.TextStrokeTransparency = 0.2
		timerLbl.TextStrokeColor3 = Color3.fromHex("#1A0608")
		timerLbl.Text = if isUlt then "LCK" else ""
		timerLbl.ZIndex = 7
		timerLbl.Parent = cdRing
		local timerFit = Instance.new("UITextSizeConstraint")
		timerFit.MaxTextSize = 16
		timerFit.MinTextSize = 6
		timerFit.Parent = timerLbl

		local tapBtn = Instance.new("TextButton")
		tapBtn.Name = "TapButton"
		tapBtn.Size = UDim2.fromScale(1, 1)
		tapBtn.BackgroundTransparency = 1
		tapBtn.Text = ""
		tapBtn.AutoButtonColor = false
		tapBtn.Active = true
		tapBtn.Selectable = false
		tapBtn.ZIndex = 8
		tapBtn.Parent = slot

		local slotPressActive = false
		tapBtn.InputBegan:Connect(function(input)
			if editMode then
				return
			end
			if
				input.UserInputType == Enum.UserInputType.Touch
				or input.UserInputType == Enum.UserInputType.MouseButton1
			then
				if slotPressActive then
					return
				end
				slotPressActive = true
				local accepted = triggerCombatAction(def.action)
				stroke.Transparency = if accepted then 0.0 else 0.25
			end
		end)
		tapBtn.InputEnded:Connect(function(input)
			if
				input.UserInputType == Enum.UserInputType.Touch
				or input.UserInputType == Enum.UserInputType.MouseButton1
			then
				slotPressActive = false
				stroke.Transparency = 0.1
			end
		end)
		tapBtn.MouseLeave:Connect(function()
			if slotPressActive then
				slotPressActive = false
				stroke.Transparency = 0.1
			end
		end)

		abilitySlots[def.key] = {
			key = def.key,
			action = def.action,
			name = def.name,
			awakenedName = def.awakenedName,
			nameLabel = nameLbl,
			wipe = wipe,
			wipeEdge = wipeEdge,
			timer = timerLbl,
			stroke = stroke,
			keyPlate = keyPlate,
			keyScale = keyScale,
			flare = flare,
			readyAt = 0,
			duration = def.defaultCd,
		}
	end
end

-- Wide bottom Awakening gauge: roaring fire fill, a banner tint that lights while Awakened, a Dragon Force timer.
local function buildAwakeningMeter(parent: Instance)
	local _, cg = registerWidget(parent, "AwakeningMeter")
	local card, panelStroke = HudTheme.panel(cg, { name = "AwakeningCard" })
	card.Position = UDim2.fromOffset(3, 2)
	card.Size = UDim2.new(1, -6, 1, -4)
	awakeningPanelStroke = panelStroke

	-- Banner tint: invisible until Awakened, then pulses gold (crimson in the last seconds)
	local banner = Instance.new("Frame")
	banner.Name = "AwakenedBanner"
	banner.Size = UDim2.fromScale(1, 1)
	banner.BackgroundColor3 = COLOR_GOLD
	banner.BackgroundTransparency = 1
	banner.BorderSizePixel = 0
	banner.Parent = card
	awakeningBanner = banner

	local mark = HudTheme.emblem(card, UDim2.fromOffset(3, 0), 26)
	mark.glyph.Text = "A"
	mark.glyph.TextSize = 10

	local title = Instance.new("TextLabel")
	title.Position = UDim2.fromOffset(32, 0)
	title.Size = UDim2.fromOffset(150, 13)
	title.BackgroundTransparency = 1
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Font = FONT_NUM
	title.TextSize = 9
	title.TextColor3 = COLOR_GOLD
	title.TextStrokeTransparency = 0.1
	title.TextStrokeColor3 = Color3.fromHex("#1A0608")
	title.Text = "Awakening"
	title.Parent = card
	awakeningTitleLabel = title

	local valLbl = Instance.new("TextLabel")
	valLbl.Position = UDim2.fromOffset(184, 0)
	valLbl.Size = UDim2.fromOffset(62, 13)
	valLbl.BackgroundTransparency = 1
	valLbl.TextXAlignment = Enum.TextXAlignment.Center
	valLbl.Font = FONT_MONO
	valLbl.TextSize = 9
	valLbl.TextColor3 = COLOR_TEXT
	valLbl.TextStrokeTransparency = 0.2
	valLbl.TextStrokeColor3 = Color3.fromHex("#1A0608")
	valLbl.Text = "-- / 100"
	valLbl.Parent = card
	awakeningValueLabel = valLbl

	local stLbl = Instance.new("TextLabel")
	stLbl.Position = UDim2.fromOffset(248, 0)
	stLbl.Size = UDim2.fromOffset(100, 13)
	stLbl.BackgroundTransparency = 1
	stLbl.TextXAlignment = Enum.TextXAlignment.Right
	stLbl.Font = FONT_MONO
	stLbl.TextSize = 9
	stLbl.TextColor3 = COLOR_MUTED
	stLbl.TextStrokeTransparency = 0.2
	stLbl.TextStrokeColor3 = Color3.fromHex("#1A0608")
	stLbl.Text = "LOCKED"
	stLbl.Parent = card
	awakeningStatusLabel = stLbl

	local track = Instance.new("Frame")
	track.Position = UDim2.fromOffset(32, 13)
	track.Size = UDim2.fromOffset(316, 9)
	track.BackgroundColor3 = Color3.fromHex("#0A0405")
	track.BorderSizePixel = 0
	track.ClipsDescendants = true
	track.Parent = card
	addCorner(track, UDim.new(0, 3))
	makeStroke(track, Color3.fromHex("#050203"), 1.5, 0)

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = Color3.new(1, 1, 1)
	fill.BorderSizePixel = 0
	fill.ZIndex = 1
	fill.Parent = track
	local fire = Instance.new("UIGradient")
	fire.Color = HudTheme.FIRE
	fire.Parent = fill
	local fillGloss = Instance.new("Frame")
	fillGloss.Name = "Gloss"
	fillGloss.Size = UDim2.fromScale(1, 0.4)
	fillGloss.BackgroundColor3 = Color3.new(1, 1, 1)
	fillGloss.BackgroundTransparency = 0.7
	fillGloss.BorderSizePixel = 0
	fillGloss.ZIndex = 2
	fillGloss.Parent = fill
	awakeningFill = fill

	-- Dragon Force timer: a thin sliver that drains over the 25 s Awakening (empty otherwise)
	local timerTrack = Instance.new("Frame")
	timerTrack.Name = "AwakenedTimer"
	timerTrack.Position = UDim2.fromOffset(32, 24)
	timerTrack.Size = UDim2.fromOffset(316, 2)
	timerTrack.BackgroundColor3 = Color3.fromHex("#0A0405")
	timerTrack.BorderSizePixel = 0
	timerTrack.Parent = card
	local timerFill = Instance.new("Frame")
	timerFill.Size = UDim2.fromScale(0, 1)
	timerFill.BackgroundColor3 = COLOR_GOLD
	timerFill.BorderSizePixel = 0
	timerFill.Parent = timerTrack
	awakeningTimerFill = timerFill

	-- Crisp 75% threshold gate marker
	local tick = Instance.new("Frame")
	tick.Name = "ThresholdTick"
	tick.Position = UDim2.new(0.75, -1, -0.3, 0)
	tick.Size = UDim2.new(0, 3, 1.6, 0)
	tick.BackgroundColor3 = Color3.new(1, 1, 1)
	tick.BorderSizePixel = 0
	tick.ZIndex = 3
	tick.Parent = track
end

-- Cohesive chamfered/pill action controls with live customizable keycap tag (zero macros).
local function buildActionButton(parent: Instance, id: HudLayoutModel.WidgetId, label: string)
	local _, cg = registerWidget(parent, id)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.fromScale(1, 1)
	btn.BackgroundColor3 = COLOR_BG
	btn.BackgroundTransparency = 0.14
	btn.Active = true
	btn.Selectable = false
	btn.TextColor3 = if id == "LightAttack" then COLOR_GOLD else COLOR_TEXT
	btn.Font = FONT_NUM
	btn.TextSize = if id == "LightAttack" then 13 else 11
	btn.Text = label
	btn.Parent = cg
	addCorner(btn, CORNER_PILL)
	makeStroke(
		btn,
		if id == "LightAttack" then COLOR_EMBER else COLOR_BORDER,
		if id == "LightAttack" then 2.0 else 1.4,
		0.30
	)

	local keyTag = Instance.new("TextLabel")
	keyTag.Name = "KeyTag"
	keyTag.AnchorPoint = Vector2.new(0.5, 1)
	keyTag.Position = UDim2.new(0.5, 0, 1, -4)
	keyTag.Size = UDim2.fromOffset(38, 12)
	keyTag.BackgroundTransparency = 1
	keyTag.Font = FONT_MONO
	keyTag.TextSize = 8
	keyTag.TextColor3 = COLOR_MUTED
	keyTag.Text = layoutState.keybinds[id] or ""
	keyTag.Parent = btn

	local pressActive = false
	btn.InputBegan:Connect(function(input)
		if editMode then
			return
		end
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			if pressActive then
				return
			end
			pressActive = true
			triggerCombatAction(id)
		end
	end)
	btn.InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			pressActive = false
			if id == "Block" then
				endCombatAction("Block")
			end
		end
	end)
	btn.MouseLeave:Connect(function()
		if pressActive then
			pressActive = false
			if id == "Block" then
				endCombatAction("Block")
			end
		end
	end)

	actionButtons[id] = {
		id = id,
		button = btn,
		keyTag = keyTag,
	}
end

local function buildEditorUI(parent: ScreenGui)
	-- Ultra-compact translucent top-left utility strip (whisper-quiet over scene)
	local toggle = Instance.new("TextButton")
	toggle.Name = "LayoutEditorToggle"
	toggle.Position = UDim2.fromOffset(10, 10)
	toggle.Size = UDim2.fromOffset(52, 20)
	toggle.BackgroundColor3 = Color3.fromHex("#120E10")
	toggle.BackgroundTransparency = 0.52
	toggle.TextColor3 = COLOR_GOLD
	toggle.Font = FONT_BODY
	toggle.TextSize = 8
	toggle.Text = "LAYOUT"
	toggle.ZIndex = 30
	toggle.Parent = parent
	HudTheme.chip(toggle, COLOR_GOLD)

	local profileToggle = Instance.new("TextButton")
	profileToggle.Name = "ProfileMenuToggle"
	profileToggle.Position = UDim2.fromOffset(66, 10)
	profileToggle.Size = UDim2.fromOffset(52, 20)
	profileToggle.BackgroundColor3 = Color3.fromHex("#120E10")
	profileToggle.BackgroundTransparency = 0.52
	profileToggle.TextColor3 = COLOR_TEXT
	profileToggle.Font = FONT_BODY
	profileToggle.TextSize = 8
	profileToggle.Text = "PROFILE"
	profileToggle.ZIndex = 30
	profileToggle.Parent = parent
	HudTheme.chip(profileToggle, nil)

	local tagsBtn = Instance.new("TextButton")
	tagsBtn.Name = "TagsToggle"
	tagsBtn.Position = UDim2.fromOffset(122, 10)
	tagsBtn.Size = UDim2.fromOffset(58, 20)
	tagsBtn.BackgroundColor3 = Color3.fromHex("#120E10")
	tagsBtn.BackgroundTransparency = 0.52
	tagsBtn.TextColor3 = COLOR_TEXT
	tagsBtn.Font = FONT_BODY
	tagsBtn.TextSize = 8
	tagsBtn.Text = "TAGS: ON"
	tagsBtn.ZIndex = 30
	tagsBtn.Parent = parent
	HudTheme.chip(tagsBtn, nil)

	tagsBtn.MouseButton1Click:Connect(function()
		SfxController.play("UiToggle")
		local hideNow = not NametagController.isAllHidden()
		NametagController.setAllHidden(hideNow)
		tagsBtn.Text = if hideNow then "TAGS: OFF" else "TAGS: ON"
		tagsBtn.TextColor3 = if hideNow then COLOR_MUTED else COLOR_TEXT
	end)

	-- Compact DUMMY button wired to Yosuel's remote if present (safe no-op fallback otherwise)
	local dummyBtn = Instance.new("TextButton")
	dummyBtn.Name = "DummySpawnButton"
	dummyBtn.Position = UDim2.fromOffset(184, 10)
	dummyBtn.Size = UDim2.fromOffset(50, 20)
	dummyBtn.BackgroundColor3 = Color3.fromHex("#120E10")
	dummyBtn.BackgroundTransparency = 0.52
	dummyBtn.TextColor3 = COLOR_TEXT
	dummyBtn.Font = FONT_BODY
	dummyBtn.TextSize = 8
	dummyBtn.Text = "DUMMY"
	dummyBtn.ZIndex = 30
	dummyBtn.Parent = parent
	HudTheme.chip(dummyBtn, nil)

	dummyBtn.MouseButton1Click:Connect(function()
		SfxController.play("UiClick")
		local remotes = ReplicatedStorage:FindFirstChild("Remotes")
		local candidate: Instance? = (remotes and remotes:FindFirstChild("SpawnDummy"))
			or (remotes and remotes:FindFirstChild("DummySpawn"))
			or (remotes and remotes:FindFirstChild("RequestDummy"))
			or ReplicatedStorage:FindFirstChild("SpawnDummy")
		if candidate and candidate:IsA("RemoteEvent") then
			pcall(function()
				candidate:FireServer()
			end)
			dummyBtn.Text = "SPAWNED"
		elseif candidate and candidate:IsA("RemoteFunction") then
			pcall(function()
				candidate:InvokeServer()
			end)
			dummyBtn.Text = "SPAWNED"
		else
			if not loggedMissingDummy then
				loggedMissingDummy = true
				warn("[HUD] Dummy spawner remote not found in this place; safe no-op.")
			end
			dummyBtn.Text = "NO SRV"
		end
		task.delay(1.1, function()
			if dummyBtn.Parent then
				dummyBtn.Text = "DUMMY"
			end
		end)
	end)

	-- Bottom-right slim dark Status capsule with thin bottom progress bar (hidden when inactive)
	local statusPill = Instance.new("Frame")
	statusPill.Name = "StatusEffectPill"
	statusPill.AnchorPoint = Vector2.new(1, 1)
	statusPill.Position = UDim2.new(1, -18, 1, -18)
	statusPill.Size = UDim2.fromOffset(122, 26)
	statusPill.BackgroundColor3 = Color3.fromHex("#120E10")
	statusPill.BackgroundTransparency = 0.22
	statusPill.ClipsDescendants = true
	statusPill.Visible = false
	statusPill.ZIndex = 20
	statusPill.Parent = parent
	addCorner(statusPill, UDim.new(0, 7))
	statusPillStroke = makeStroke(statusPill, COLOR_BORDER, 1, 0.70)
	statusPillFrame = statusPill

	local spLbl = Instance.new("TextLabel")
	spLbl.Size = UDim2.new(1, 0, 1, -3)
	spLbl.BackgroundTransparency = 1
	spLbl.Font = FONT_TITLE
	spLbl.TextSize = 9
	spLbl.TextColor3 = COLOR_GOLD
	spLbl.Text = "Burning  0.0s"
	spLbl.Parent = statusPill
	statusPillLabel = spLbl

	local spTrack = Instance.new("Frame")
	spTrack.Name = "StatusProgressBar"
	spTrack.AnchorPoint = Vector2.new(0, 1)
	spTrack.Position = UDim2.fromScale(0, 1)
	spTrack.Size = UDim2.new(1, 0, 0, 2)
	spTrack.BackgroundColor3 = COLOR_EMBER
	spTrack.BorderSizePixel = 0
	spTrack.Parent = statusPill

	-- Profile / Stats & Evolved Skills Drawer
	local pDrawer = Instance.new("Frame")
	pDrawer.Name = "ProfileDrawer"
	pDrawer.Position = UDim2.fromOffset(12, 48)
	pDrawer.Size = UDim2.fromOffset(296, 268)
	pDrawer.BackgroundTransparency = 1
	pDrawer.Visible = false
	pDrawer.ZIndex = 30
	pDrawer.Parent = parent
	HudTheme.panel(pDrawer, { name = "DrawerPanel", transparency = 0.04, radius = 8 })
	profileDrawer = pDrawer
	local drawerScale = Instance.new("UIScale")
	drawerScale.Parent = pDrawer
	profileDrawerScale = drawerScale

	local pBanner = Instance.new("Frame")
	pBanner.Position = UDim2.fromOffset(12, 12)
	pBanner.Size = UDim2.fromOffset(272, 46)
	pBanner.BackgroundColor3 = Color3.fromHex("#2A1510")
	pBanner.Parent = pDrawer
	addCorner(pBanner, CORNER_SLOT)
	makeStroke(pBanner, COLOR_EMBER, 1.4, 0.2)
	profileBannerCard = pBanner

	local pbTitle = Instance.new("TextLabel")
	pbTitle.Position = UDim2.fromOffset(10, 6)
	pbTitle.Size = UDim2.fromOffset(210, 16)
	pbTitle.BackgroundTransparency = 1
	pbTitle.TextXAlignment = Enum.TextXAlignment.Left
	pbTitle.Font = FONT_NUM
	pbTitle.TextSize = 12
	pbTitle.TextColor3 = COLOR_EMBER
	pbTitle.Text = "EMBER INITIATE"
	pbTitle.Parent = pBanner
	profileBannerTitle = pbTitle

	local pbLvl = Instance.new("TextLabel")
	pbLvl.Position = UDim2.fromOffset(10, 21)
	pbLvl.Size = UDim2.fromOffset(190, 11)
	pbLvl.BackgroundTransparency = 1
	pbLvl.TextXAlignment = Enum.TextXAlignment.Left
	pbLvl.Font = FONT_MONO
	pbLvl.TextSize = 10
	pbLvl.TextColor3 = COLOR_TEXT
	pbLvl.Text = "LV 1 / 250"
	pbLvl.Parent = pBanner
	profileLevelLabel = pbLvl
	profileTierPill = HudTheme.tierPill(pBanner, UDim2.fromOffset(84, 22), 58)

	local pbClass = Instance.new("TextLabel")
	pbClass.Position = UDim2.fromOffset(10, 34)
	pbClass.Size = UDim2.fromOffset(252, 12)
	pbClass.BackgroundTransparency = 1
	pbClass.TextXAlignment = Enum.TextXAlignment.Left
	pbClass.Font = FONT_MONO
	pbClass.TextSize = 8
	pbClass.TextColor3 = COLOR_GOLD
	pbClass.Text = ""
	pbClass.Parent = pBanner
	profileClassLabel = pbClass

	local pbRank = Instance.new("TextLabel")
	pbRank.AnchorPoint = Vector2.new(1, 0.5)
	pbRank.Position = UDim2.new(1, -10, 0.5, 0)
	pbRank.Size = UDim2.fromOffset(36, 22)
	pbRank.Font = FONT_NUM
	pbRank.TextSize = 10
	pbRank.TextColor3 = COLOR_INK
	pbRank.BackgroundColor3 = COLOR_EMBER
	pbRank.Text = "I"
	pbRank.Parent = pBanner
	addCorner(pbRank, CORNER_BADGE)
	profileBannerRank = pbRank

	local xpTrack = Instance.new("Frame")
	xpTrack.Position = UDim2.fromOffset(12, 68)
	xpTrack.Size = UDim2.fromOffset(272, 10)
	xpTrack.BackgroundColor3 = COLOR_TRACK
	xpTrack.Parent = pDrawer
	addCorner(xpTrack, CORNER_PILL)

	local xpFill = Instance.new("Frame")
	xpFill.Size = UDim2.fromScale(0, 1)
	xpFill.BackgroundColor3 = COLOR_EMBER
	xpFill.BorderSizePixel = 0
	xpFill.Parent = xpTrack
	addCorner(xpFill, CORNER_PILL)
	profileXpFill = xpFill

	local xpLbl = Instance.new("TextLabel")
	xpLbl.Position = UDim2.fromOffset(12, 82)
	xpLbl.Size = UDim2.fromOffset(128, 14)
	xpLbl.BackgroundTransparency = 1
	xpLbl.TextXAlignment = Enum.TextXAlignment.Left
	xpLbl.Font = FONT_MONO
	xpLbl.TextSize = 9
	xpLbl.TextColor3 = COLOR_MUTED
	xpLbl.Text = "0 / 100 XP"
	xpLbl.Parent = pDrawer
	profileXpLabel = xpLbl

	local stLbl = Instance.new("TextLabel")
	stLbl.Position = UDim2.fromOffset(140, 82)
	stLbl.Size = UDim2.fromOffset(144, 14)
	stLbl.BackgroundTransparency = 1
	stLbl.TextXAlignment = Enum.TextXAlignment.Right
	stLbl.Font = FONT_MONO
	stLbl.TextSize = 9
	stLbl.TextColor3 = COLOR_GOLD
	stLbl.Text = "CDR 0%  •  LOCKED"
	stLbl.Parent = pDrawer
	profileStatsLabel = stLbl

	local cycleBannerBtn = Instance.new("TextButton")
	cycleBannerBtn.Position = UDim2.fromOffset(12, 106)
	cycleBannerBtn.Size = UDim2.fromOffset(272, 26)
	cycleBannerBtn.BackgroundColor3 = COLOR_BG_ELEV
	cycleBannerBtn.Font = FONT_TITLE
	cycleBannerBtn.TextSize = 10
	cycleBannerBtn.TextColor3 = COLOR_TEXT
	cycleBannerBtn.Text = "CYCLE UNLOCKED BANNER"
	cycleBannerBtn.Parent = pDrawer
	addCorner(cycleBannerBtn, CORNER_CONTROL)
	makeStroke(cycleBannerBtn, COLOR_BORDER, 1, 0.5)
	cycleBannerBtn.MouseButton1Click:Connect(function()
		SfxController.play("UiClick")
		local unlocked = ProgressionModel.getUnlockedBanners(getCurrentProgression().level)
		if #unlocked > 1 then
			local idx = 1
			for i, b in unlocked do
				if b.id == progressionState.equippedBannerId then
					idx = i
					break
				end
			end
			local nextBanner = unlocked[(idx % #unlocked) + 1]
			ProgressionModel.equipBanner(progressionState, nextBanner.id)
			local lp = Players.LocalPlayer
			if lp then
				lp:SetAttribute("EquippedBanner", nextBanner.id)
			end
		end
		refreshProfileUI()
	end)

	local skillsHeader = Instance.new("TextLabel")
	skillsHeader.Position = UDim2.fromOffset(12, 142)
	skillsHeader.Size = UDim2.fromOffset(272, 14)
	skillsHeader.BackgroundTransparency = 1
	skillsHeader.TextXAlignment = Enum.TextXAlignment.Left
	skillsHeader.Font = FONT_TITLE
	skillsHeader.TextSize = 9
	skillsHeader.TextColor3 = COLOR_GOLD
	skillsHeader.Text = "SKILL VARIANTS (LV 50+ EVOLVED)"
	skillsHeader.Parent = pDrawer

	for i, slotAction in { "Ability1", "Ability2", "Ability3" } do
		local sBtn = Instance.new("TextButton")
		sBtn.Position = UDim2.fromOffset(12, 160 + (i - 1) * 32)
		sBtn.Size = UDim2.fromOffset(272, 26)
		sBtn.BackgroundColor3 = COLOR_BG_ELEV
		sBtn.Font = FONT_TITLE
		sBtn.TextSize = 10
		sBtn.TextColor3 = COLOR_TEXT
		sBtn.Text = slotAction
		sBtn.Parent = pDrawer
		addCorner(sBtn, CORNER_CONTROL)
		makeStroke(sBtn, COLOR_BORDER, 1, 0.5)
		sBtn.MouseButton1Click:Connect(function()
			SfxController.play("UiClick")
			local prog = getCurrentProgression()
			local variants = ProgressionModel.getSkillVariantsForSlot(slotAction)
			local current = ProgressionModel.getEquippedSkillVariant(prog, slotAction)
			for _, v in variants do
				if v.id ~= current.id and prog.level >= v.minLevel then
					ProgressionModel.equipSkillVariant(progressionState, slotAction, v.id)
					syncAbilitySlotNames()
					break
				end
			end
			refreshProfileUI()
		end)
		profileSkillButtons[slotAction] = sBtn
	end

	profileToggle.MouseButton1Click:Connect(function()
		SfxController.play("UiToggle")
		profileOpen = not profileOpen
		pDrawer.Visible = profileOpen
		if profileOpen then
			refreshProfileUI()
		end
	end)

	local drawer = Instance.new("Frame")
	drawer.Name = "LayoutEditorDrawer"
	drawer.AnchorPoint = Vector2.new(0.5, 0)
	drawer.Position = UDim2.new(0.5, 0, 0, 12)
	drawer.Size = UDim2.fromOffset(440, 186)
	drawer.BackgroundColor3 = COLOR_BG
	drawer.BackgroundTransparency = 0.06
	drawer.Visible = false
	drawer.ZIndex = 30
	drawer.Parent = parent
	addCorner(drawer, CORNER_CARD)
	makeStroke(drawer, COLOR_BORDER, 1.3, 0.30)
	editorDrawer = drawer

	local title = Instance.new("TextLabel")
	title.Position = UDim2.fromOffset(14, 9)
	title.Size = UDim2.fromOffset(354, 18)
	title.BackgroundTransparency = 1
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Font = FONT_TITLE
	title.TextSize = 11
	title.TextColor3 = COLOR_GOLD
	title.Text = "LAYOUT  •  Standard  (HealthHeader)"
	title.Parent = drawer
	editorTitle = title

	local closeBtn = Instance.new("TextButton")
	closeBtn.Position = UDim2.fromOffset(378, 7)
	closeBtn.Size = UDim2.fromOffset(50, 22)
	closeBtn.BackgroundColor3 = COLOR_CRIMSON
	closeBtn.TextColor3 = COLOR_TEXT
	closeBtn.Font = FONT_TITLE
	closeBtn.TextSize = 10
	closeBtn.Text = "DONE"
	closeBtn.Parent = drawer
	addCorner(closeBtn, CORNER_CONTROL)

	local presetFrame = Instance.new("Frame")
	presetFrame.Position = UDim2.fromOffset(12, 34)
	presetFrame.Size = UDim2.fromOffset(416, 50)
	presetFrame.BackgroundTransparency = 1
	presetFrame.Parent = drawer

	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(100, 22)
	grid.CellPadding = UDim2.fromOffset(5, 5)
	grid.Parent = presetFrame

	for _, presetName in HudLayoutModel.PRESET_ORDER do
		local pBtn = Instance.new("TextButton")
		pBtn.Name = "Preset_" .. presetName
		pBtn.BackgroundColor3 = COLOR_BG_ELEV
		pBtn.TextColor3 = COLOR_TEXT
		pBtn.Font = FONT_BODY
		pBtn.TextSize = 10
		pBtn.Text = presetName
		pBtn.Parent = presetFrame
		addCorner(pBtn, CORNER_CONTROL)
		makeStroke(pBtn, COLOR_BORDER, 1, 0.6)
		pBtn.MouseButton1Click:Connect(function()
			SfxController.play("UiClick")
			layoutState =
				HudLayoutModel.applyPreset(layoutState, presetName :: HudLayoutModel.PresetName)
			refreshAllWidgets()
		end)
		presetButtons[presetName] = pBtn
	end

	local sLbl = Instance.new("TextLabel")
	sLbl.Position = UDim2.fromOffset(14, 92)
	sLbl.Size = UDim2.fromOffset(104, 20)
	sLbl.BackgroundTransparency = 1
	sLbl.Font = FONT_MONO
	sLbl.TextSize = 11
	sLbl.TextColor3 = COLOR_TEXT
	sLbl.TextXAlignment = Enum.TextXAlignment.Left
	sLbl.Text = "SCALE  1.00x"
	sLbl.Parent = drawer
	scaleReadout = sLbl

	local function makeMiniBtn(x: number, y: number, w: number, text: string, onClick: () -> ())
		local b = Instance.new("TextButton")
		b.Position = UDim2.fromOffset(x, y)
		b.Size = UDim2.fromOffset(w, 22)
		b.BackgroundColor3 = COLOR_BG_ELEV
		b.TextColor3 = COLOR_TEXT
		b.Font = FONT_TITLE
		b.TextSize = 10
		b.Text = text
		b.Parent = drawer
		addCorner(b, CORNER_CONTROL)
		makeStroke(b, COLOR_BORDER, 1, 0.55)
		b.MouseButton1Click:Connect(function()
			SfxController.play("UiClick")
			onClick()
		end)
		return b
	end

	makeMiniBtn(122, 91, 30, "-", function()
		local vw, vh = getViewport()
		local w = layoutState.widgets[selectedId]
		if w then
			HudLayoutModel.updateWidget(layoutState, selectedId, { scale = w.scale - 0.05 }, vw, vh)
			refreshAllWidgets()
		end
	end)
	makeMiniBtn(156, 91, 30, "+", function()
		local vw, vh = getViewport()
		local w = layoutState.widgets[selectedId]
		if w then
			HudLayoutModel.updateWidget(layoutState, selectedId, { scale = w.scale + 0.05 }, vw, vh)
			refreshAllWidgets()
		end
	end)

	local oLbl = Instance.new("TextLabel")
	oLbl.Position = UDim2.fromOffset(204, 92)
	oLbl.Size = UDim2.fromOffset(118, 20)
	oLbl.BackgroundTransparency = 1
	oLbl.Font = FONT_MONO
	oLbl.TextSize = 11
	oLbl.TextColor3 = COLOR_TEXT
	oLbl.TextXAlignment = Enum.TextXAlignment.Left
	oLbl.Text = "OPACITY  95%"
	oLbl.Parent = drawer
	opacityReadout = oLbl

	makeMiniBtn(326, 91, 30, "-", function()
		local vw, vh = getViewport()
		local w = layoutState.widgets[selectedId]
		if w then
			HudLayoutModel.updateWidget(
				layoutState,
				selectedId,
				{ opacity = w.opacity - 0.05 },
				vw,
				vh
			)
			refreshAllWidgets()
		end
	end)
	makeMiniBtn(360, 91, 30, "+", function()
		local vw, vh = getViewport()
		local w = layoutState.widgets[selectedId]
		if w then
			HudLayoutModel.updateWidget(
				layoutState,
				selectedId,
				{ opacity = w.opacity + 0.05 },
				vw,
				vh
			)
			refreshAllWidgets()
		end
	end)

	makeMiniBtn(12, 121, 128, "Reset Selected", function()
		HudLayoutModel.resetWidgetToPreset(layoutState, selectedId, "Standard")
		refreshAllWidgets()
	end)
	visibilityBtn = makeMiniBtn(146, 121, 108, "LOCKED ON", function()
		local w = layoutState.widgets[selectedId]
		if w and not w.essential then
			local vw, vh = getViewport()
			HudLayoutModel.updateWidget(
				layoutState,
				selectedId,
				{ visible = not w.visible },
				vw,
				vh
			)
			refreshAllWidgets()
		end
	end)
	makeMiniBtn(260, 121, 168, "Reset All (Desktop)", function()
		layoutState = HudLayoutModel.resetAll(layoutState, "Desktop")
		refreshAllWidgets()
	end)

	-- Keybind rebind row (strictly 1-to-1 legitimate action labels; zero macros)
	local kbLbl = Instance.new("TextLabel")
	kbLbl.Position = UDim2.fromOffset(14, 153)
	kbLbl.Size = UDim2.fromOffset(162, 22)
	kbLbl.BackgroundTransparency = 1
	kbLbl.Font = FONT_MONO
	kbLbl.TextSize = 10
	kbLbl.TextColor3 = COLOR_GOLD
	kbLbl.TextXAlignment = Enum.TextXAlignment.Left
	kbLbl.Text = "KEY: LightAttack [M1]"
	kbLbl.Parent = drawer
	rebindLabel = kbLbl

	makeMiniBtn(180, 153, 56, "NEXT", function()
		awaitingRebindAction = nil
		selectedKeybindIndex = (selectedKeybindIndex % #HudLayoutModel.KEYBIND_ACTIONS) + 1
		refreshEditorReadouts()
	end)
	rebindBtn = makeMiniBtn(242, 153, 94, "REBIND", function()
		local action = HudLayoutModel.KEYBIND_ACTIONS[selectedKeybindIndex]
		awaitingRebindAction = if awaitingRebindAction == action then nil else action
		refreshEditorReadouts()
	end)
	makeMiniBtn(342, 153, 86, "RESET KEYS", function()
		awaitingRebindAction = nil
		HudLayoutModel.resetKeybinds(layoutState)
		refreshEditorReadouts()
	end)

	toggle.MouseButton1Click:Connect(function()
		SfxController.play("UiToggle")
		HudLayoutController.setEditMode(not editMode)
	end)
	closeBtn.MouseButton1Click:Connect(function()
		SfxController.play("UiToggle")
		HudLayoutController.setEditMode(false)
	end)
end

local function updateFrame(dt: number)
	local player = Players.LocalPlayer
	local char = player and player.Character
	local hp = char and char:GetAttribute("CombatHealth")
	local maxHp = char and char:GetAttribute("CombatMaxHealth")
	local st = char and char:GetAttribute("CombatState")

	local hv = HudModel.health(hp, maxHp)
	local sv = HudModel.state(st)
	if hv.available then
		ProceduralAnimator.setHealthFraction(hv.fraction)
	end
	-- Optional per-character 0..1 accessory clearance (big hats/wings) so the guard hands clear them
	local tierAttr = workspace:GetAttribute("ServerTierName")
	local tierName = if type(tierAttr) == "string" then tierAttr else ""
	if tierName ~= lastServerTierName then
		lastServerTierName = tierName
		refreshProfileUI()
	end
	local clearanceAttr = char and char:GetAttribute("AnimClearance")
	if type(clearanceAttr) == "number" and clearanceAttr ~= ProceduralAnimator.getClearance() then
		ProceduralAnimator.setClearance(clearanceAttr)
	end
	local styleAttr = player and player:GetAttribute("ComboStyle")
	if type(styleAttr) == "string" and styleAttr ~= lastAppliedStyle then
		lastAppliedStyle = styleAttr
		ProceduralAnimator.setStyle(styleAttr)
	end
	local classAttr = player and player:GetAttribute("ClassId")
	if type(classAttr) == "string" and classAttr ~= lastAppliedClass then
		lastAppliedClass = classAttr
		ProceduralAnimator.setClass(classAttr)
		refreshClassUi()
	end

	if stateBadgeLabel then
		stateBadgeLabel.Text = string.format("%s %s", sv.icon, sv.label)
		stateBadgeLabel.TextColor3 = if sv.known and st ~= "Idle" then COLOR_GOLD else COLOR_MUTED
	end
	if stateBadgeStroke then
		stateBadgeStroke.Color = if sv.known and st ~= "Idle" then COLOR_EMBER else COLOR_BORDER
	end

	if not hv.available then
		wasHpAvailable = false
		drainState = HudPolishModel.newDrain(0)
		if hpBigLabel then
			hpBigLabel.Text = "--"
			hpBigLabel.TextColor3 = COLOR_TEXT
		end
		if hpMaxLabel then
			hpMaxLabel.Text = "/ --"
		end
		if hpFill then
			hpFill.Size = UDim2.fromScale(0, 1)
		end
		if hpDrain then
			hpDrain.Size = UDim2.fromScale(0, 1)
		end
	else
		local curNum, maxNum = string.match(hv.text, "^(%d+)%s*/%s*(%d+)$")
		if hpBigLabel then
			hpBigLabel.Text = curNum or "--"
			hpBigLabel.TextColor3 = if hv.low then COLOR_CRIMSON else COLOR_TEXT
		end
		if hpMaxLabel then
			hpMaxLabel.Text = if maxNum then ("/ " .. maxNum) else "/ --"
		end
		if not wasHpAvailable then
			wasHpAvailable = true
			drainState = HudPolishModel.newDrain(hv.fraction)
		else
			drainState = HudPolishModel.stepDrain(drainState, hv.fraction, dt)
		end
		if hpFill then
			hpFill.Size = UDim2.fromScale(hv.fraction, 1)
			hpFill.BackgroundColor3 = if hv.low then COLOR_CRIMSON else COLOR_EMBER
		end
		if hpDrain then
			hpDrain.Size = UDim2.fromScale(drainState.shownFraction, 1)
		end
	end

	local now = os.clock()
	if awakeningActiveOverride and awakeningEndsAt and now >= awakeningEndsAt then
		awakeningActiveOverride = false
		awakeningEndsAt = nil
		local _, _, root = getCharacterParts()
		SfxController.play("AwakeningExpire", root)
	end

	local attrActive = char and char:GetAttribute("AwakeningActive") == true
	local attrEndsAt = char and char:GetAttribute("AwakeningEndsAt")
	local isAwakened = awakeningActiveOverride or attrActive
	local activeRemaining: number? = nil
	if awakeningActiveOverride and awakeningEndsAt then
		activeRemaining = math.max(0, awakeningEndsAt - now)
	elseif attrActive and type(attrEndsAt) == "number" and attrEndsAt == attrEndsAt then
		activeRemaining = math.max(0, attrEndsAt - now)
	end

	-- Drain queued combat input buffer (~0.12s window) on first legal frame
	local buffered = InputBufferModel.peek(inputBuffer, now)
	if buffered ~= nil and not editMode then
		if triggerCombatAction(buffered, true) then
			InputBufferModel.consume(inputBuffer, now)
		end
	end

	-- Bottom-right Status Effect pill (Burning / active status readout; hidden when inactive)
	if statusPillFrame and statusPillLabel then
		local burnRem = char and char:GetAttribute("BurningRemaining")
		local burnEnds = char and char:GetAttribute("BurnEndsAt")
		local statusName = char and char:GetAttribute("StatusEffect")
		local statusEnds = char and char:GetAttribute("StatusEndsAt")
		local shownText: string? = nil
		if type(burnRem) == "number" and burnRem > 0 then
			shownText = string.format("BURNING  %.1fs", burnRem)
		elseif type(burnEnds) == "number" and burnEnds > now then
			shownText = string.format("BURNING  %.1fs", burnEnds - now)
		elseif type(statusName) == "string" and statusName ~= "" then
			if type(statusEnds) == "number" and statusEnds > now then
				shownText = string.format("%s  %.1fs", string.upper(statusName), statusEnds - now)
			else
				shownText = string.upper(statusName)
			end
		end
		statusPillFrame.Visible = shownText ~= nil
		if shownText ~= nil then
			statusPillLabel.Text = shownText
		end
		if statusPillStroke then
			statusPillStroke.Color = COLOR_EMBER
		end
		-- Lift above touch action buttons when mobile controls are shown
		local showTouch = if touchControlsOverride ~= nil
			then touchControlsOverride
			else UserInputService.TouchEnabled
		statusPillFrame.Position = if showTouch
			then UDim2.new(1, -18, 1, -162)
			else UDim2.new(1, -18, 1, -18)
	end

	-- Awakening bar: smooth lerp between authoritative updates (incl. 10-step updates) + organic charge
	local effectiveMeter, hasServerMeter = getEffectiveAwakeningMeter(char)
	local hasMeter = hasServerMeter or localAwakeningMeter > 0
	if hasServerMeter then
		if lastMeterValue ~= nil and effectiveMeter < lastMeterValue and not isAwakened then
			awakeningConsumed = false
		end
		lastMeterValue = effectiveMeter
	else
		lastMeterValue = nil
	end
	if progressionLabel then
		local pulsing = now < levelUpPulseUntil
		progressionLabel.Text = ProgressionModel.formatHudBadge(getCurrentProgression())
		progressionLabel.TextColor3 = if pulsing then COLOR_TEXT else COLOR_GOLD
		progressionLabel.TextSize = if pulsing then 10 else 9
	end
	if crest then
		local level = getCurrentProgression().level
		local look = HudThemeModel.emblem(level)
		local pulse = 0.5 + 0.5 * math.sin(now * (1.5 + 2.5 * look.intensity))
		local glow = Color3.fromHex(look.glowHex)
		crest.core.BackgroundColor3 = Color3.fromHex(look.coreHex)
		crest.rim.Color = glow
		crest.halo.Color = glow
		crest.halo.Transparency = 0.7 - 0.6 * look.intensity * (0.4 + 0.6 * pulse)
		crest.halo.Thickness = 1.5 + 2.5 * look.intensity * pulse
		crest.glyph.Text = tostring(level)
	end
	if profileOpen then
		refreshProfileUI()
	end
	-- Ambient subtle charge wisp while AwakeningMeter builds
	if effectiveMeter >= 10 and not isAwakened and (now - lastChargeWispAt) >= 0.65 then
		local _, _, root = getCharacterParts()
		if root then
			lastChargeWispAt = now
			InfernoVfx.playChargeWisp(root.CFrame, char)
		end
	end
	local readyAwakening = false
	if hasMeter then
		local targetPct = if awakeningConsumed then 0 else math.clamp(effectiveMeter, 0, 100)
		if not awakeningInitialized then
			awakeningInitialized = true
			awakeningDisplayPct = targetPct
		else
			local alpha = math.clamp(1 - math.exp(-10 * math.max(0, dt)), 0, 1)
			awakeningDisplayPct += (targetPct - awakeningDisplayPct) * alpha
			if math.abs(targetPct - awakeningDisplayPct) < 0.05 then
				awakeningDisplayPct = targetPct
			end
		end
		readyAwakening = not awakeningConsumed
			and not isAwakened
			and ProgressionModel.isAwakeningReady(effectiveMeter)
		if awakeningFill then
			awakeningFill.Size = UDim2.fromScale(awakeningDisplayPct / 100, 1)
		end
		if awakeningValueLabel then
			awakeningValueLabel.Text =
				string.format("%d / 100", math.floor(awakeningDisplayPct + 0.5))
		end
		if awakeningStatusLabel then
			if isAwakened then
				awakeningStatusLabel.Text = if activeRemaining ~= nil
					then string.format("%.1fs", activeRemaining)
					else "ACTIVE"
				awakeningStatusLabel.TextColor3 = COLOR_GOLD
			elseif readyAwakening then
				awakeningStatusLabel.Text = "READY [G]"
				awakeningStatusLabel.TextColor3 = COLOR_GOLD
			else
				awakeningStatusLabel.Text = "CHARGING"
				awakeningStatusLabel.TextColor3 = COLOR_MUTED
			end
		end
	else
		awakeningInitialized = false
		awakeningDisplayPct = 0
		if awakeningFill then
			awakeningFill.Size = UDim2.fromScale(if isAwakened then 1 else 0, 1)
		end
		if awakeningValueLabel then
			awakeningValueLabel.Text = if isAwakened then "ACTIVE" else "-- / 100"
		end
		if awakeningStatusLabel then
			if isAwakened then
				awakeningStatusLabel.Text = if activeRemaining ~= nil
					then string.format("%.1fs", activeRemaining)
					else "ACTIVE"
				awakeningStatusLabel.TextColor3 = COLOR_GOLD
			else
				awakeningStatusLabel.Text = "LOCKED"
				awakeningStatusLabel.TextColor3 = COLOR_MUTED
			end
		end
	end

	local awakeningChanged = (isAwakened ~= lastAwakeningActive)
	lastAwakeningActive = isAwakened
	if readyAwakening and not gWasReady then
		slotPulseUntil["G"] = now + 0.45
	end
	gWasReady = readyAwakening

	local awakened = HudThemeModel.awakenedView(activeRemaining, AWAKENING_PREVIEW_DURATION, now)
	for _, edgeStroke in { healthPanelStroke, awakeningPanelStroke } do
		if edgeStroke then
			local on = isAwakened or (readyAwakening and edgeStroke == awakeningPanelStroke)
			edgeStroke.Color = if not on
				then HudTheme.EDGE
				elseif isAwakened and awakened.urgent and awakened.glow > 0.5 then COLOR_CRIMSON
				else COLOR_GOLD
			edgeStroke.Thickness = if on then 2.5 + 1.3 * awakened.glow else 2.5
			edgeStroke.Transparency = if on then 0.25 * (1 - awakened.glow) else 0
		end
	end
	if awakeningTitleLabel then
		awakeningTitleLabel.Text = if isAwakened then "AWAKENED // DRAGON FORCE" else "Awakening"
		awakeningTitleLabel.TextColor3 = if isAwakened and awakened.urgent
			then COLOR_TEXT
			else COLOR_GOLD
	end
	if awakeningBanner then
		awakeningBanner.BackgroundColor3 = if awakened.urgent then COLOR_CRIMSON else COLOR_GOLD
		awakeningBanner.BackgroundTransparency = if not isAwakened
			then 1
			elseif awakened.urgent then 0.55 - 0.3 * awakened.glow
			else 0.78 - 0.25 * awakened.glow
	end
	if awakeningTimerFill then
		awakeningTimerFill.Size = UDim2.fromScale(if isAwakened then awakened.fraction else 0, 1)
		awakeningTimerFill.BackgroundColor3 = if awakened.urgent then COLOR_CRIMSON else COLOR_GOLD
	end
	local combo =
		HudThemeModel.comboView(meleeComboStep, now - lastMeleeAt, MELEE_COMBO_RESET_SECONDS)
	for i = lastComboLit + 1, combo.lit do
		comboPopUntil[i] = now + 0.22
	end
	lastComboLit = combo.lit
	for i, pip in comboPips do
		local lit = combo.alpha > 0 and i <= combo.lit
		local popRemaining = (comboPopUntil[i] or 0) - now
		local base = if i == 4 then 1.2 else 1
		pip.scale.Scale = if lit
			then base * HudThemeModel.pop(popRemaining, 0.22, 0.8)
			else base * 0.85
		local fade = if combo.alpha <= 0 then 1 elseif lit then (1 - combo.alpha) * 0.8 else 0.82
		pip.frame.BackgroundTransparency = fade
		pip.stroke.Transparency = if combo.alpha <= 0 then 1 elseif lit then fade else 0.6
		local hot = if i == 4 then COLOR_GOLD else COLOR_EMBER
		pip.frame.BackgroundColor3 =
			hot:Lerp(Color3.new(1, 1, 1), math.clamp(popRemaining / 0.22, 0, 1))
	end
	if profileDrawerScale then
		local vw, vh = getViewport()
		profileDrawerScale.Scale = math.clamp(math.min(vw / 1100, vh / 620), 0.6, 1.2)
	end

	for key, slot in abilitySlots do
		if awakeningChanged then
			slot.nameLabel.Text = if isAwakened then slot.awakenedName else slot.name
		end
		slot.nameLabel.TextColor3 = if isAwakened then COLOR_GOLD else COLOR_TEXT

		local rem = slot.readyAt - now
		local view = HudPolishModel.cooldownView(rem, slot.duration, nil)
		local onCd = rem > 0
		local wasOnCd = slotWasOnCd[key]
		if wasOnCd and not onCd then
			slotPulseUntil[key] = now + 0.38
		elseif onCd and wasOnCd == false then
			slotCastUntil[key] = now + 0.28
		end
		slotWasOnCd[key] = onCd
		local pulsing = (slotPulseUntil[key] or 0) > now
		slot.wipe.Size = UDim2.fromScale(1, view.fraction)
		slot.wipeEdge.Visible = onCd
		slot.wipeEdge.BackgroundColor3 = if isAwakened or key == "G"
			then COLOR_GOLD
			else COLOR_EMBER

		if onCd then
			slot.timer.Font = FONT_NUM
			slot.timer.TextSize = 13
			slot.timer.Text = view.label
			slot.timer.TextColor3 = COLOR_TEXT
			slot.stroke.Color = if isAwakened then COLOR_GOLD else COLOR_SPENT
			slot.stroke.Thickness = if key == "G" then 1.5 else 1.2
			if slot.duration > 0.5 and rem > slot.duration - 0.25 then
				slot.stroke.Color = COLOR_GOLD
				slot.stroke.Thickness = 2.6
			end
			slot.keyPlate.BackgroundColor3 = if key == "G" then COLOR_CRIMSON else COLOR_BG_ELEV
			slot.keyPlate.TextColor3 = COLOR_MUTED
		else
			slot.timer.Font = FONT_MONO
			slot.timer.TextSize = 10
			if key == "G" then
				if isAwakened then
					slot.timer.Text = if activeRemaining ~= nil
						then string.format("%.1fs", activeRemaining)
						else "ACTIVE"
					slot.timer.TextColor3 = COLOR_GOLD
					slot.stroke.Color = COLOR_GOLD
					slot.stroke.Thickness = 2.0
					slot.keyPlate.BackgroundColor3 = COLOR_GOLD
					slot.keyPlate.TextColor3 = COLOR_INK
				else
					slot.timer.Text = if readyAwakening then "READY" else "LOCKED"
					slot.timer.TextColor3 = if readyAwakening then COLOR_GOLD else COLOR_MUTED
					slot.stroke.Color = if readyAwakening or pulsing
						then COLOR_GOLD
						else COLOR_SPENT
					slot.stroke.Thickness = if pulsing
						then 2.6
						elseif readyAwakening then 1.8
						else 1.5
					slot.keyPlate.BackgroundColor3 = if readyAwakening
						then COLOR_GOLD
						else COLOR_CRIMSON
					slot.keyPlate.TextColor3 = if readyAwakening then COLOR_INK else COLOR_TEXT
				end
			else
				slot.timer.Text = if isAwakened then "ON" else "--"
				slot.timer.TextColor3 = if isAwakened then COLOR_GOLD else COLOR_MUTED
				slot.stroke.Color = if isAwakened or pulsing then COLOR_GOLD else COLOR_EMBER
				slot.stroke.Thickness = if pulsing then 2.4 elseif isAwakened then 1.6 else 1.1
				slot.keyPlate.BackgroundColor3 = if isAwakened then COLOR_GOLD else COLOR_EMBER
				slot.keyPlate.TextColor3 = COLOR_INK
			end
		end

		-- Heavy card border, key bounce and golden flare on cast and when the cooldown comes off
		slot.stroke.Thickness += 1.2
		local castRemaining = (slotCastUntil[key] or 0) - now
		local readyRemaining = (slotPulseUntil[key] or 0) - now
		slot.keyScale.Scale = math.max(
			HudThemeModel.pop(castRemaining, 0.28, 0.45),
			HudThemeModel.pop(readyRemaining, 0.38, 0.3)
		)
		local burst = math.clamp(math.max(castRemaining / 0.28, readyRemaining / 0.38), 0, 1)
		slot.flare.BackgroundTransparency = 1 - 0.55 * burst
	end
end

function HudLayoutController.setTouchControlsEnabled(enabled: boolean?)
	touchControlsOverride = enabled
	if enabled == true and layoutState and layoutState.widgets then
		for _, id in { "LightAttack", "Block", "Dash", "Jump" } do
			local w = layoutState.widgets[id]
			if w then
				w.visible = true
			end
		end
	end
	if started then
		refreshAllWidgets()
	end
end

function HudLayoutController.setEditMode(enabled: boolean)
	editMode = enabled
	dragActiveId = nil
	if enabled then
		endCombatAction("Block")
	end
	if editorDrawer then
		editorDrawer.Visible = enabled
	end
	refreshAllWidgets()
end

function HudLayoutController.triggerAction(action: string): boolean
	return triggerCombatAction(action)
end

function HudLayoutController.applyPreset(presetName: HudLayoutModel.PresetName)
	layoutState = HudLayoutModel.applyPreset(layoutState, presetName)
	refreshAllWidgets()
end

function HudLayoutController.setAwakeningActive(active: boolean, durationSeconds: number?)
	awakeningActiveOverride = active
	ProceduralAnimator.setEmpowered(active)
	if active and type(durationSeconds) == "number" and durationSeconds > 0 then
		awakeningEndsAt = os.clock() + durationSeconds
	else
		awakeningEndsAt = nil
	end
	if started then
		updateFrame(0)
	end
end

--------------------------------------------------------------------------------
-- Studio debug API (src/client/Dev/StudioDebug.luau). Every entry point refuses outside Studio.
--------------------------------------------------------------------------------
local function studioOnly(): boolean
	return RunService:IsStudio() and started
end

-- Zero every ability/ult cooldown and fill the ult charge. Returns whether anything was reset.
function HudLayoutController.debugResetCooldowns(): boolean
	if not studioOnly() then
		return false
	end
	lightAttackReadyAt = 0
	dashReadyAt = 0
	dashActiveUntil = 0
	for _, slot in abilitySlots do
		slot.readyAt = 0
	end
	localAwakeningMeter = 100
	awakeningConsumed = false
	updateFrame(0)
	return true
end

-- Fire the ult now, ignoring charge and cooldown, at the current level and class.
function HudLayoutController.debugForceUlt(): boolean
	if not studioOnly() then
		return false
	end
	debugBypassUltGate = true
	local ok, fired = pcall(triggerCombatAction, "Awakening")
	debugBypassUltGate = false
	return ok and fired == true
end

-- Re-read level/class/clearance into every HUD card immediately.
function HudLayoutController.debugRefresh()
	if not studioOnly() then
		return
	end
	refreshClassUi()
	refreshProfileUI()
	updateFrame(0)
end

function HudLayoutController.isAwakeningActive(): boolean
	return lastAwakeningActive
end

function HudLayoutController.getSerializedLayout(): HudLayoutModel.SerializedLayout
	return HudLayoutModel.serialize(layoutState)
end

function HudLayoutController.start(): boolean
	if started then
		return true
	end
	local player = Players.LocalPlayer
	local playerGui = player and player:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return false
	end

	started = true
	wasHpAvailable = false
	drainState = HudPolishModel.newDrain(0)
	awakeningDisplayPct = 0
	awakeningInitialized = false
	awakeningActiveOverride = false
	awakeningEndsAt = nil
	lastAwakeningActive = false
	awakeningConsumed = false
	lastMeterValue = nil
	localAwakeningMeter = 0
	lastChargeWispAt = 0
	levelUpPulseUntil = 0
	gWasReady = false
	table.clear(slotWasOnCd)
	table.clear(slotPulseUntil)
	table.clear(slotCastUntil)
	table.clear(comboPopUntil)
	lastComboLit = 0
	InputBufferModel.clear(inputBuffer)
	profileOpen = false
	meleeComboStep = 1
	lastMeleeAt = 0
	lightAttackReadyAt = 0
	dashReadyAt = 0
	dashActiveUntil = 0
	heldBlockInput = false
	cleanupDashForce()

	local gui = Instance.new("ScreenGui")
	gui.Name = "InfernoResponsiveHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui
	screenGui = gui

	buildHealthHeader(gui)
	buildAbilityStack(gui)
	buildAwakeningMeter(gui)
	buildActionButton(gui, "LightAttack", "M1")
	buildActionButton(gui, "Block", "BLK")
	buildActionButton(gui, "Dash", "DASH")
	buildActionButton(gui, "Jump", "JMP")
	buildEditorUI(gui)
	refreshAllWidgets()
	syncAbilitySlotNames()
	refreshProfileUI()
	NametagController.start()

	-- Build live portrait + bind Animation/VFX lifecycle for current character and respawns
	local currentChar = player.Character
	if currentChar then
		rebuildPortrait(currentChar)
		AnimationController.bindCharacter(currentChar)
		ProceduralAnimator.bindCharacter(currentChar)
		InfernoVfx.bindCharacterLifecycle(currentChar)
	end
	table.insert(
		connections,
		player.CharacterAdded:Connect(function(newChar)
			heldBlockInput = false
			meleeComboStep = 1
			rebuildPortrait(newChar)
			if newChar then
				AnimationController.bindCharacter(newChar)
				ProceduralAnimator.bindCharacter(newChar)
				InfernoVfx.bindCharacterLifecycle(newChar)
			end
		end)
	)
	table.insert(
		connections,
		player.CharacterRemoving:Connect(function()
			heldBlockInput = false
			awakeningConsumed = false
			cleanupDashForce()
			clearPortrait()
			AnimationController.unbind()
			ProceduralAnimator.unbind()
		end)
	)

	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input, processed)
			if awaitingRebindAction then
				if processed then
					return
				end
				if
					input.UserInputType == Enum.UserInputType.Keyboard
					and input.KeyCode == Enum.KeyCode.Escape
				then
					awaitingRebindAction = nil
					refreshEditorReadouts()
					return
				end
				local label = inputToKeybindLabel(input)
				if label then
					HudLayoutModel.setKeybind(layoutState, awaitingRebindAction, label)
					awaitingRebindAction = nil
					refreshEditorReadouts()
				end
				return
			end

			if processed or editMode then
				return
			end
			local label = inputToKeybindLabel(input)
			if not label then
				return
			end
			local action = findActionForInput(label)
			if action then
				triggerCombatAction(action)
			end
		end)
	)
	table.insert(
		connections,
		UserInputService.InputEnded:Connect(function(input)
			local label = inputToKeybindLabel(input)
			if not label then
				return
			end
			local action = findActionForInput(label)
			if action == "Block" then
				endCombatAction("Block")
			end
		end)
	)
	table.insert(
		connections,
		UserInputService.InputChanged:Connect(function(input)
			if
				not dragActiveId
				or (
					input.UserInputType ~= Enum.UserInputType.MouseMovement
					and input.UserInputType ~= Enum.UserInputType.Touch
				)
			then
				return
			end
			local vw, vh = getViewport()
			local delta = Vector2.new(input.Position.X, input.Position.Y) - dragStartMouse
			HudLayoutModel.updateWidget(layoutState, dragActiveId, {
				posX = dragStartPos.X + delta.X / vw,
				posY = dragStartPos.Y + delta.Y / vh,
			}, vw, vh)
			applyWidgetTransform(dragActiveId)
			refreshEditorReadouts()
		end)
	)
	table.insert(
		connections,
		UserInputService.InputEnded:Connect(function(input)
			if
				input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
			then
				dragActiveId = nil
			end
		end)
	)
	table.insert(connections, RunService.RenderStepped:Connect(updateFrame))
	updateFrame(0)
	return true
end

function HudLayoutController.stop()
	started = false
	editMode = false
	dragActiveId = nil
	heldBlockInput = false
	meleeComboStep = 1
	lastMeleeAt = 0
	clearPortrait()
	AnimationController.stop()
	ProceduralAnimator.stop()
	NametagController.stop()
	InfernoVfx.clearAll()
	SfxController.stop()
	for _, conn in connections do
		conn:Disconnect()
	end
	table.clear(connections)
	table.clear(widgetRefs)
	table.clear(abilitySlots)
	table.clear(actionButtons)
	table.clear(presetButtons)
	awaitingRebindAction = nil
	awakeningDisplayPct = 0
	awakeningInitialized = false
	awakeningActiveOverride = false
	awakeningEndsAt = nil
	lastAwakeningActive = false
	awakeningConsumed = false
	lastMeterValue = nil
	localAwakeningMeter = 0
	lastChargeWispAt = 0
	levelUpPulseUntil = 0
	gWasReady = false
	table.clear(slotWasOnCd)
	table.clear(slotPulseUntil)
	InputBufferModel.clear(inputBuffer)
	profileOpen = false
	meleeComboStep = 1
	lastMeleeAt = 0
	lightAttackReadyAt = 0
	dashReadyAt = 0
	dashActiveUntil = 0
	heldBlockInput = false
	cleanupDashForce()
	hpBigLabel = nil
	hpMaxLabel = nil
	stateBadgeLabel = nil
	stateBadgeStroke = nil
	hpFill = nil
	hpDrain = nil
	progressionLabel = nil
	profileDrawer = nil
	profileBannerCard = nil
	profileBannerTitle = nil
	profileBannerRank = nil
	profileLevelLabel = nil
	profileClassLabel = nil
	ultWeightTag = nil
	profileXpFill = nil
	profileXpLabel = nil
	profileStatsLabel = nil
	table.clear(profileSkillButtons)
	statusPillFrame = nil
	statusPillLabel = nil
	statusPillStroke = nil
	awakeningFill = nil
	awakeningValueLabel = nil
	awakeningStatusLabel = nil
	awakeningTitleLabel = nil
	awakeningTimerFill = nil
	awakeningPanelStroke = nil
	healthPanelStroke = nil
	healthTierPill = nil
	profileTierPill = nil
	profileDrawerScale = nil
	table.clear(comboPips)
	table.clear(comboPopUntil)
	table.clear(slotCastUntil)
	lastComboLit = 0
	crest = nil
	awakeningBanner = nil
	portraitWorld = nil
	portraitCamera = nil
	portraitPlaceholder = nil
	editorDrawer = nil
	editorTitle = nil
	scaleReadout = nil
	opacityReadout = nil
	visibilityBtn = nil
	rebindLabel = nil
	rebindBtn = nil
	if screenGui then
		screenGui:Destroy()
		screenGui = nil
	end
end

return HudLayoutController
