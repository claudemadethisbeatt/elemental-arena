--!strict
--[[
	Reversible Dev-only Play Solo soak & 3/4-angle showcase harness for Developer 2's client lane.

	1) Automated Verification Soak (Play Solo CLIENT Command Bar):
	     require(game.Players.LocalPlayer.PlayerScripts.Client.Dev.Dev2Playtest).runSoak()

	2) 3/4-Angle Combat & Inferno VFX Clip Showcase for Yosuel (Play Solo CLIENT Command Bar):
	     require(game.Players.LocalPlayer.PlayerScripts.Client.Dev.Dev2Playtest).runVfxShowcase()
	   Clean raw capture (no overhead beat banner):
	     require(game.Players.LocalPlayer.PlayerScripts.Client.Dev.Dev2Playtest).runVfxShowcase({ showBeatBanner = false })
	   Early manual abort & instant restoration anytime:
	     require(game.Players.LocalPlayer.PlayerScripts.Client.Dev.Dev2Playtest).stopShowcase()

	Presentation-only: never mutates server-authoritative CombatHealth on LocalPlayer.Character,
	uses zero Debris calls, and guarantees bit-exact camera, Lighting, VFX, SFX, and rig cleanup.
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")
local StarterGui = game:GetService("StarterGui")

local AnimationConfig = require("../Animation/AnimationConfig")
local AnimationController = require("../Animation/AnimationController")
local HudController = require("../Hud/HudController")
local HudModel = require("../Hud/HudModel")
local HudPolish = require("../Hud/HudPolish")
local HudPolishModel = require("../Hud/HudPolishModel")
local InfernoVfx = require("../Vfx/InfernoVfx")
local SfxController = require("../Audio/SfxController")
local VfxConfig = require("../Vfx/VfxConfig")

export type SoakReport = {
	passed: number,
	failed: number,
	failures: { string },
	leakedVfxFolder: boolean,
	leakedSfxFolder: boolean,
	leakedTerrainAttachments: number,
	lightingChildDelta: number,
}

export type ShowcaseOptions = {
	lockThreeQuarterCamera: boolean?, -- default true (elevated 3/4 fighting-game camera)
	showBeatBanner: boolean?, -- default true (set false for clean HUD-free clip capture)
	applyConfluenceLighting: boolean?, -- default true (restored on exit)
}

export type ShowcaseReport = {
	completed: boolean,
	aborted: boolean,
	leakedInstances: boolean,
}

type LightingBackup = {
	clockTime: number,
	brightness: number,
	exposure: number,
	ambient: Color3,
	outdoorAmbient: Color3,
	atmo: Atmosphere?,
	atmoDensity: number,
	atmoHaze: number,
	createdAtmo: Atmosphere?,
	bloom: BloomEffect?,
	bloomEnabled: boolean,
	bloomIntensity: number,
	bloomThreshold: number,
	createdBloom: BloomEffect?,
	cc: ColorCorrectionEffect?,
	ccEnabled: boolean,
	ccContrast: number,
	ccSaturation: number,
	createdCC: ColorCorrectionEffect?,
}

type CameraBackup = {
	camera: Camera,
	cameraType: Enum.CameraType,
	cframe: CFrame,
	fov: number,
}

local Dev2Playtest = {}

local activeShowcaseToken = 0
local activeShowcaseCleanup: (() -> ())? = nil

local function countTerrainSfxAttachments(): number
	local terrain = workspace.Terrain
	if not terrain then
		return 0
	end
	local count = 0
	for _, child in terrain:GetChildren() do
		if child:IsA("Attachment") and string.sub(child.Name, 1, 9) == "SfxPoint_" then
			count += 1
		end
	end
	return count
end

local function applyLightingWithBackup(): LightingBackup
	local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
	local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")

	local backup: LightingBackup = {
		clockTime = Lighting.ClockTime,
		brightness = Lighting.Brightness,
		exposure = Lighting.ExposureCompensation,
		ambient = Lighting.Ambient,
		outdoorAmbient = Lighting.OutdoorAmbient,
		atmo = atmo,
		atmoDensity = if atmo then atmo.Density else 0,
		atmoHaze = if atmo then atmo.Haze else 0,
		createdAtmo = nil,
		bloom = bloom,
		bloomEnabled = if bloom then bloom.Enabled else false,
		bloomIntensity = if bloom then bloom.Intensity else 0,
		bloomThreshold = if bloom then bloom.Threshold else 0,
		createdBloom = nil,
		cc = cc,
		ccEnabled = if cc then cc.Enabled else false,
		ccContrast = if cc then cc.Contrast else 0,
		ccSaturation = if cc then cc.Saturation else 0,
		createdCC = nil,
	}

	Lighting.ClockTime = 15.0
	Lighting.Brightness = 2.25
	Lighting.ExposureCompensation = 0.05
	Lighting.Ambient = Color3.fromHex("#586375")
	Lighting.OutdoorAmbient = Color3.fromHex("#7A8699")

	local useAtmo = atmo
	if not useAtmo then
		local created = Instance.new("Atmosphere")
		created.Name = "ConfluenceAtmosphere"
		created.Parent = Lighting
		backup.createdAtmo = created
		useAtmo = created
	end
	useAtmo.Density = 0.18
	useAtmo.Haze = 0.75

	local useBloom = bloom
	if not useBloom then
		local created = Instance.new("BloomEffect")
		created.Name = "ConfluenceBloom"
		created.Parent = Lighting
		backup.createdBloom = created
		useBloom = created
	end
	useBloom.Enabled = true
	useBloom.Intensity = 0.30
	useBloom.Threshold = 1.35

	local useCC = cc
	if not useCC then
		local created = Instance.new("ColorCorrectionEffect")
		created.Name = "ConfluenceColorCorrection"
		created.Parent = Lighting
		backup.createdCC = created
		useCC = created
	end
	useCC.Enabled = true
	useCC.Contrast = 0.06
	useCC.Saturation = 0.06

	return backup
end

local function rollbackLighting(backup: LightingBackup)
	Lighting.ClockTime = backup.clockTime
	Lighting.Brightness = backup.brightness
	Lighting.ExposureCompensation = backup.exposure
	Lighting.Ambient = backup.ambient
	Lighting.OutdoorAmbient = backup.outdoorAmbient

	if backup.createdAtmo and backup.createdAtmo.Parent then
		backup.createdAtmo:Destroy()
	elseif backup.atmo and backup.atmo.Parent then
		backup.atmo.Density = backup.atmoDensity
		backup.atmo.Haze = backup.atmoHaze
	end

	if backup.createdBloom and backup.createdBloom.Parent then
		backup.createdBloom:Destroy()
	elseif backup.bloom and backup.bloom.Parent then
		backup.bloom.Enabled = backup.bloomEnabled
		backup.bloom.Intensity = backup.bloomIntensity
		backup.bloom.Threshold = backup.bloomThreshold
	end

	if backup.createdCC and backup.createdCC.Parent then
		backup.createdCC:Destroy()
	elseif backup.cc and backup.cc.Parent then
		backup.cc.Enabled = backup.ccEnabled
		backup.cc.Contrast = backup.ccContrast
		backup.cc.Saturation = backup.ccSaturation
	end
end

local function buildDummyRig(anchorCF: CFrame): Model
	local model = Instance.new("Model")
	model.Name = "Dev2SoakDummy"
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.Transparency = 0.5
	root.Size = Vector3.new(2, 2, 1)
	root.CFrame = anchorCF
	root.Parent = model
	local humanoid = Instance.new("Humanoid")
	humanoid.Parent = model
	local animator = Instance.new("Animator")
	animator.Parent = humanoid
	model.PrimaryPart = root
	model.Parent = workspace
	return model
end

local function buildMannequin(
	parent: Instance,
	name: string,
	rootCF: CFrame,
	torsoHex: string
): Model
	local m = Instance.new("Model")
	m.Name = name
	local function part(n: string, sz: Vector3, offset: CFrame, hex: string)
		local p = Instance.new("Part")
		p.Name = n
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Material = Enum.Material.SmoothPlastic
		p.Color = Color3.fromHex(hex)
		p.Size = sz
		p.CFrame = rootCF * offset
		p.Parent = m
		return p
	end
	local torso = part("Torso", Vector3.new(2.0, 2.0, 1.0), CFrame.new(0, 3.0, 0), torsoHex)
	part("Head", Vector3.new(1.15, 1.15, 1.15), CFrame.new(0, 4.65, 0), "#E2E8F0")
	part("LeftArm", Vector3.new(0.85, 1.9, 0.85), CFrame.new(-1.48, 3.0, 0), "#CBD5E1")
	part("RightArm", Vector3.new(0.85, 1.9, 0.85), CFrame.new(1.48, 3.0, 0), "#CBD5E1")
	part("LeftLeg", Vector3.new(0.9, 2.0, 0.9), CFrame.new(-0.52, 1.0, 0), "#1E293B")
	part("RightLeg", Vector3.new(0.9, 2.0, 0.9), CFrame.new(0.52, 1.0, 0), "#1E293B")
	m.PrimaryPart = torso
	m.Parent = parent
	return m
end

-- Abort an active 3/4-angle showcase immediately and restore camera, Lighting, and stage.
function Dev2Playtest.stopShowcase()
	activeShowcaseToken += 1
	local cleanup = activeShowcaseCleanup
	activeShowcaseCleanup = nil
	if cleanup then
		cleanup()
	end
end

-- Runs a ~9.2s choreographed 3/4-angle combat + Inferno VFX showcase reel for clip recording,
-- with guaranteed cleanup on finish, manual stopShowcase(), or error.
function Dev2Playtest.runVfxShowcase(options: ShowcaseOptions?): ShowcaseReport
	Dev2Playtest.stopShowcase()
	activeShowcaseToken += 1
	local myToken = activeShowcaseToken

	local opts: ShowcaseOptions = options or {}
	local lockCam = opts.lockThreeQuarterCamera ~= false
	local showBanner = opts.showBeatBanner ~= false
	local useLighting = opts.applyConfluenceLighting ~= false

	local baseLightingCount = #Lighting:GetChildren()
	local baseTerrainAttach = countTerrainSfxAttachments()

	local player = Players.LocalPlayer
	local charRoot = player
		and player.Character
		and player.Character:FindFirstChild("HumanoidRootPart")
	local stageOrigin = if charRoot and charRoot:IsA("BasePart")
		then CFrame.new(charRoot.Position + Vector3.new(0, -3.0, -24))
		else CFrame.new(0, 0, -24)

	local oldStage = workspace:FindFirstChild("Dev2_ShowcaseStage")
	if oldStage then
		oldStage:Destroy()
	end

	local stageFolder = Instance.new("Folder")
	stageFolder.Name = "Dev2_ShowcaseStage"
	stageFolder.Parent = workspace

	local mat = Instance.new("Part")
	mat.Name = "ArenaContrastMat"
	mat.Anchored = true
	mat.CanCollide = false
	mat.CanQuery = false
	mat.CanTouch = false
	mat.Material = Enum.Material.Slate
	mat.Color = Color3.fromHex("#2D3340")
	mat.Size = Vector3.new(28, 0.2, 16)
	mat.CFrame = stageOrigin * CFrame.new(0, -0.1, 0)
	mat.Parent = stageFolder

	local attackerCF = CFrame.lookAt(
		(stageOrigin * CFrame.new(-3.8, 0, 0)).Position,
		(stageOrigin * CFrame.new(3.8, 0, 0)).Position
	)
	local defenderCF = CFrame.lookAt(
		(stageOrigin * CFrame.new(3.8, 0, 0)).Position,
		(stageOrigin * CFrame.new(-3.8, 0, 0)).Position
	)
	local attacker = buildMannequin(stageFolder, "Attacker_Inferno", attackerCF, "#D7263D")
	local defender = buildMannequin(stageFolder, "Defender_Target", defenderCF, "#334155")

	local bannerLabel: TextLabel? = nil
	if showBanner then
		local bb = Instance.new("BillboardGui")
		bb.Name = "ShowcaseBeatBanner"
		bb.Size = UDim2.fromOffset(420, 44)
		bb.StudsOffset = Vector3.new(0, 7.2, 0)
		bb.AlwaysOnTop = true
		bb.Parent = mat

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundColor3 = Color3.fromHex("#0F141D")
		lbl.BackgroundTransparency = 0.15
		lbl.TextColor3 = Color3.fromHex("#F8FAFC")
		lbl.Font = Enum.Font.RobotoMono
		lbl.TextSize = 14
		lbl.Text = "DEV 2 COMBAT VFX SHOWCASE"
		lbl.Parent = bb
		Instance.new("UICorner", lbl).CornerRadius = UDim.new(0, 6)
		bannerLabel = lbl
	end

	local lightingBackup: LightingBackup? = if useLighting then applyLightingWithBackup() else nil
	local camBackup: CameraBackup? = nil
	local currentCam = workspace.CurrentCamera
	if lockCam and currentCam then
		camBackup = {
			camera = currentCam,
			cameraType = currentCam.CameraType,
			cframe = currentCam.CFrame,
			fov = currentCam.FieldOfView,
		}
		currentCam.CameraType = Enum.CameraType.Scriptable
		currentCam.FieldOfView = 54
		local camPos = (stageOrigin * CFrame.new(8.5, 11.0, 17.5)).Position
		local lookTarget = (stageOrigin * CFrame.new(0.4, 2.4, 0)).Position
		currentCam.CFrame = CFrame.lookAt(camPos, lookTarget)
	end

	local cleanedUp = false
	local function cleanup()
		if cleanedUp then
			return
		end
		cleanedUp = true
		InfernoVfx.clearAll()
		SfxController.stop()
		if stageFolder.Parent then
			stageFolder:Destroy()
		end
		if camBackup and camBackup.camera.Parent then
			camBackup.camera.FieldOfView = camBackup.fov
			camBackup.camera.CameraType = camBackup.cameraType
			camBackup.camera.CFrame = camBackup.cframe
		end
		if lightingBackup then
			rollbackLighting(lightingBackup)
		end
	end
	activeShowcaseCleanup = cleanup

	local function stepWait(seconds: number): boolean
		local deadline = os.clock() + seconds
		while os.clock() < deadline do
			if activeShowcaseToken ~= myToken then
				return false
			end
			task.wait(0.03)
		end
		return activeShowcaseToken == myToken
	end

	local function setBeat(text: string)
		if bannerLabel then
			bannerLabel.Text = text
		end
	end

	local hitPointCF = defenderCF * CFrame.new(0, 3.2, -1.1)
	local attackerChestCF = attackerCF * CFrame.new(0, 3.1, -1.2)

	local showcaseErr: unknown = nil
	local ok = xpcall(function()
		-- Beat 1: 4-hit melee combo escalation + light/heavy hit reacts
		setBeat("1/4  MELEE COMBO 1-4 ESCALATION + HIT REACTS")
		for stage = 1, 4 do
			if activeShowcaseToken ~= myToken then
				return
			end
			InfernoVfx.playMeleeHit(hitPointCF, stage, attacker)
			InfernoVfx.playHitReact(defenderCF * CFrame.new(0, 3.2, 0), stage == 4, defender)
			if not stepWait(if stage < 4 then 0.36 else 0.65) then
				return
			end
		end

		-- Beat 2: Block guard ward + directional dash slipstream
		setBeat("2/4  BLOCK CLANG WARD + DIRECTIONAL DASH SLIPSTREAM")
		InfernoVfx.playBlockClang(hitPointCF, defender)
		if not stepWait(0.50) then
			return
		end
		InfernoVfx.playDashBurst(
			attackerCF * CFrame.new(0, 3.0, 0),
			attackerCF.LookVector,
			attacker
		)
		if not stepWait(0.55) then
			return
		end

		-- Beat 3: Inferno Brawler Fire 1-3 silhouettes
		setBeat("3/4  INFERNO BRAWLER: EMBER BURST -> RUSH -> FLAME UPPER")
		InfernoVfx.playEmberBurst(attackerChestCF, 8.5, attacker)
		if not stepWait(0.70) then
			return
		end
		InfernoVfx.playBrawlerRush(attackerCF * CFrame.new(2.2, 3.0, 0), 6.5, attacker)
		if not stepWait(0.65) then
			return
		end
		InfernoVfx.playFlameUpper(defenderCF, attacker)
		if not stepWait(1.05) then
			return
		end

		-- Beat 4: Steam reaction expanding ring + readable rising mist
		setBeat("4/4  ELEMENTAL REACTION: STEAM PERIMETER + RISING MIST")
		InfernoVfx.playSteamBurst(defenderCF, 7.5, attacker)
		stepWait(1.15)
	end, function(e: unknown)
		showcaseErr = e
	end)

	activeShowcaseCleanup = nil
	cleanup()
	task.wait(0.05)

	if not ok then
		warn("[DEV2-SHOWCASE ERROR] " .. tostring(showcaseErr))
	end

	local aborted = activeShowcaseToken ~= myToken
	local leaked = workspace:FindFirstChild("InfernoVfxRuntime") ~= nil
		or workspace:FindFirstChild("Dev2_ShowcaseStage") ~= nil
		or SoundService:FindFirstChild("CombatSfxVoices") ~= nil
		or math.max(0, countTerrainSfxAttachments() - baseTerrainAttach) > 0
		or (#Lighting:GetChildren() - baseLightingCount) ~= 0

	print(
		string.format(
			"[DEV2-SHOWCASE] completed=%s aborted=%s leakedInstances=%s",
			tostring(ok and not aborted),
			tostring(aborted),
			tostring(leaked)
		)
	)

	return {
		completed = ok and not aborted,
		aborted = aborted,
		leakedInstances = leaked,
	}
end

function Dev2Playtest.runSoak(): SoakReport
	local passed = 0
	local failed = 0
	local failures: { string } = {}

	local function check(label: string, condition: boolean)
		if condition then
			passed += 1
			print(string.format("[DEV2-SOAK PASS] %s", label))
		else
			failed += 1
			table.insert(failures, label)
			warn(string.format("[DEV2-SOAK FAIL] %s", label))
		end
	end

	print("[DEV2-SOAK] Starting Dev 2 client verification soak...")

	local baseLightingChildren = #Lighting:GetChildren()
	local baseTerrainAttach = countTerrainSfxAttachments()
	local player = Players.LocalPlayer
	check("LocalPlayer exists (running on Client)", player ~= nil)
	if not player then
		return {
			passed = passed,
			failed = failed,
			failures = failures,
			leakedVfxFolder = false,
			leakedSfxFolder = false,
			leakedTerrainAttachments = 0,
			lightingChildDelta = 0,
		}
	end

	local playerGui = player:WaitForChild("PlayerGui", 5)
	check("PlayerGui ready", playerGui ~= nil and playerGui:IsA("PlayerGui"))

	local preExistingHud = playerGui and playerGui:FindFirstChild("CombatHud") ~= nil
	local okPreCore, preCoreHealth =
		pcall(StarterGui.GetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.Health)
	if not preExistingHud then
		HudController.start()
		task.wait(0.15)
	end

	local hudGui = playerGui and playerGui:FindFirstChild("CombatHud")
	local cluster = hudGui and hudGui:FindFirstChild("Cluster")
	check("CombatHud.Cluster mounted", cluster ~= nil and cluster:IsA("Frame"))

	local polishMounted = HudPolish.start()
	check("HudPolish overlay attached", polishMounted)

	local dock = cluster and cluster:FindFirstChild("InfernoPolishDock")
	local healthTrack = cluster and cluster:FindFirstChild("HealthTrack")
	local drainFill = healthTrack and healthTrack:FindFirstChild("DamageDrainFill")
	check("HudPolish dock & DamageDrainFill present", dock ~= nil and drainFill ~= nil)

	-- 1) Confluence Lighting Apply -> Verify
	local lightingBackup = applyLightingWithBackup()
	check(
		"Confluence Lighting preset applied (ClockTime=15, Brightness=2.25)",
		math.abs(Lighting.ClockTime - 15.0) < 1e-3 and math.abs(Lighting.Brightness - 2.25) < 1e-3
	)

	-- 2) Rig & AnimationController 12-action cycle
	local camera = workspace.CurrentCamera
	local stageCF = if player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		then (player.Character:FindFirstChild("HumanoidRootPart") :: BasePart).CFrame
		elseif camera then camera.CFrame * CFrame.new(0, -2, -16)
		else CFrame.new(0, 4, 0)

	local dummy = buildDummyRig(stageCF * CFrame.new(0, 0, -10))
	AnimationController.bindCharacter(dummy)
	check("MeleeHit1 accepted from Idle", AnimationController.play("MeleeHit1"))
	check(
		"Early cancel MeleeHit1 -> MeleeHit2 gated during windup",
		not AnimationController.play("MeleeHit2")
	)
	task.wait(0.31) -- inside MeleeHit1 recovery cancel window
	check("Recovery cancel MeleeHit1 -> MeleeHit2 accepted", AnimationController.play("MeleeHit2"))
	check(
		"Hit-stop clamped to MAX_HIT_STOP_SECONDS (0.25s)",
		AnimationController.triggerHitStop(5.0) == AnimationConfig.MAX_HIT_STOP_SECONDS
	)
	for _, key in
		{
			"MeleeHit3",
			"MeleeHit4",
			"Block",
			"DirectionalDash",
			"Fire1EmberBurst",
			"Fire2BrawlerRush",
			"Fire3FlameUpper",
			"HitReactLight",
			"HitReactHeavy",
			"HitReactStun",
		}
	do
		check("Force-cycle hook " .. key, AnimationController.play(key, true))
	end
	AnimationController.stopAction()
	check("stopAction cleared active action", AnimationController.getActiveAction() == nil)

	-- 3) All 8 Combat & Inferno VFX silhouettes + budget cap + lifecycle/owner teardown
	local vfxCenter = stageCF * CFrame.new(0, 0, -14)
	for stage = 1, 4 do
		InfernoVfx.playMeleeHit(vfxCenter * CFrame.new(-9 + stage * 2, 1.5, 0), stage, dummy)
	end
	InfernoVfx.playBlockClang(vfxCenter * CFrame.new(2, 1.5, 0), dummy)
	InfernoVfx.playDashBurst(vfxCenter * CFrame.new(5, 1.5, 0), Vector3.new(0, 0, -1), dummy)
	InfernoVfx.playHitReact(vfxCenter * CFrame.new(8, 1.5, 0), false, dummy)
	InfernoVfx.playHitReact(vfxCenter * CFrame.new(10, 1.5, 0), true, dummy)
	InfernoVfx.playSteamBurst(vfxCenter * CFrame.new(0, -2.5, -4), 7.0, dummy)
	InfernoVfx.playEmberBurst(vfxCenter * CFrame.new(-7, 1.5, -4), 22, dummy)
	InfernoVfx.playBrawlerRush(vfxCenter * CFrame.new(0, 0, -4), 7.5, dummy)
	InfernoVfx.playFlameUpper(vfxCenter * CFrame.new(7, -2.5, -4), dummy)

	local midEffects, midLights = InfernoVfx.getActiveCounts()
	check(
		"All 12 combat & Fire VFX invocations fit within caps (12 effects, <= 4 lights)",
		midEffects == 12 and midLights <= VfxConfig.MAX_ACTIVE_LIGHTS
	)
	task.wait(0.35)

	local ownerA = Instance.new("Folder")
	local ownerB = Instance.new("Folder")
	for i = 1, 16 do
		local owner = if i % 2 == 1 then ownerA else ownerB
		InfernoVfx.playBrawlerRush(vfxCenter, 6, owner)
	end
	local cappedEffects, cappedLights = InfernoVfx.getActiveCounts()
	check(
		"VFX caps enforced under 16-burst stress (effects <= 12, lights <= 4)",
		cappedEffects <= VfxConfig.MAX_ACTIVE_EFFECTS
			and cappedLights <= VfxConfig.MAX_ACTIVE_LIGHTS
	)
	InfernoVfx.clearOwner(ownerA)
	local afterOwnerEffects = select(1, InfernoVfx.getActiveCounts())
	check(
		"clearOwner removed only ownerA effects",
		afterOwnerEffects < cappedEffects and afterOwnerEffects > 0
	)

	-- Verify bindCharacterLifecycle auto-clears owned VFX when rig leaves DataModel
	local tempChar = buildDummyRig(vfxCenter)
	InfernoVfx.bindCharacterLifecycle(tempChar)
	InfernoVfx.playSteamBurst(vfxCenter, 6, tempChar)
	local beforeLifecycle = select(1, InfernoVfx.getActiveCounts())
	tempChar:Destroy()
	task.wait(0.05)
	local afterLifecycle = select(1, InfernoVfx.getActiveCounts())
	check("bindCharacterLifecycle auto-cleared destroyed rig VFX", afterLifecycle < beforeLifecycle)

	InfernoVfx.clearAll()
	ownerA:Destroy()
	ownerB:Destroy()
	local zeroEffects, zeroLights = InfernoVfx.getActiveCounts()
	check("clearAll zeroed VFX & lights", zeroEffects == 0 and zeroLights == 0)

	-- 4) HudPolish cooldown -> glint, status badge, drain & portrait scale verification
	HudPolish.setStatus("Burning")
	local statusLbl = dock and dock:FindFirstChild("StatusBadge")
	check(
		"StatusBadge renders Burning with ASCII cue",
		statusLbl ~= nil and statusLbl:IsA("TextLabel") and statusLbl.Text == "/!\\ BURNING"
	)
	HudPolish.triggerCooldown("EMBER", 0.25)
	task.wait(0.05)
	local slot1 = dock and dock:FindFirstChild("FireSlot_1")
	local wipe1 = slot1 and slot1:FindFirstChild("CooldownWipe")
	check(
		"EMBER cooldown wipe active",
		wipe1 ~= nil and wipe1:IsA("Frame") and wipe1.Size.Y.Scale > 0
	)
	task.wait(0.28)
	local lbl1 = slot1 and slot1:FindFirstChildOfClass("TextLabel")
	check(
		"EMBER cooldown settled back to [1] EMBER READY",
		lbl1 ~= nil and string.find(lbl1.Text, "READY", 1, true) ~= nil
	)
	HudPolish.setStatus(nil)

	check(
		"Portrait 300px/320px & 720/1080/1440 scale invariants hold",
		HudModel.scale(300, 800) * 360 + 24 <= 300 + 1e-5
			and HudModel.scale(320, 800) * 360 + 24 <= 320 + 1e-5
			and HudModel.scale(1280, 720) == 0.85
			and HudModel.scale(1920, 1080) == 1.0
			and HudModel.scale(2560, 1440) == 1.25
			and HudPolishModel.dockPlacement(0).scaleY == 1
	)

	-- 5) Teardown & Zero-Leak Delta Audit
	HudPolish.stop()
	AnimationController.stop()
	InfernoVfx.clearAll()
	SfxController.stop()
	rollbackLighting(lightingBackup)
	dummy:Destroy()
	if not preExistingHud then
		HudController.stop()
	end
	task.wait(0.10)

	local leakedVfx = workspace:FindFirstChild("InfernoVfxRuntime") ~= nil
	local leakedSfx = SoundService:FindFirstChild("CombatSfxVoices") ~= nil
	local attachDelta = math.max(0, countTerrainSfxAttachments() - baseTerrainAttach)
	local lightingDelta = #Lighting:GetChildren() - baseLightingChildren
	local leakedPolish = cluster ~= nil
		and cluster.Parent ~= nil
		and (
			cluster:FindFirstChild("InfernoPolishDock") ~= nil
			or cluster:FindFirstChild("InfernoAccentStroke") ~= nil
		)

	check("Zero leaked InfernoVfxRuntime folder", not leakedVfx)
	check(
		"Zero leaked CombatSfxVoices folder or Terrain attachments",
		not leakedSfx and attachDelta == 0
	)
	check(
		"Confluence Lighting rolled back cleanly (0 extra children)",
		lightingDelta == 0 and math.abs(Lighting.ClockTime - lightingBackup.clockTime) < 1e-3
	)
	check("Zero leaked HudPolish instances", not leakedPolish)
	if not preExistingHud and okPreCore then
		local okPost, postCore =
			pcall(StarterGui.GetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.Health)
		check("Stock CoreGui.Health restored after soak", okPost and postCore == preCoreHealth)
	end

	print(
		string.format(
			"[DEV2-SOAK SUMMARY] %d passed, %d failed (vfxLeak=%s, sfxLeak=%s, attachDelta=%d, lightingDelta=%d)",
			passed,
			failed,
			tostring(leakedVfx),
			tostring(leakedSfx),
			attachDelta,
			lightingDelta
		)
	)

	return {
		passed = passed,
		failed = failed,
		failures = failures,
		leakedVfxFolder = leakedVfx,
		leakedSfxFolder = leakedSfx,
		leakedTerrainAttachments = attachDelta,
		lightingChildDelta = lightingDelta,
	}
end

return Dev2Playtest
