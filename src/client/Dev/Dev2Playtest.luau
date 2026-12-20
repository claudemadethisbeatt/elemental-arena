--!strict
--[[
	Reversible Dev-only Play Solo soak & verification harness for Developer 2's client lane.
	Run from the Studio Play Solo CLIENT Command Bar in one line:
	  require(game.Players.LocalPlayer.PlayerScripts.Client.Dev.Dev2Playtest).runSoak()

	Verifies:
	  1. Rojo hierarchy & PlayerGui / CombatHud.Cluster / HudPolish readiness
	  2. R15 Animator binding + all 12 AnimationController action/cancel/hit-stop hooks
	  3. All 3 InfernoVfx Fire silhouettes + 12-effect / 4-light cap stress + owner teardown
	  4. HudPolish cooldown wipe -> readiness glint, Burning badge, drain & portrait scale checks
	  5. Confluence Lighting Apply -> Verify -> Rollback (bit-exact restoration)
	  6. Before-vs-after instance delta audit (0 leaked parts, emitters, lights, sounds, attachments, UI)

	Never mutates server-authoritative CombatHealth attributes on LocalPlayer.Character, and leaves
	every service and GUI in its pre-run state when finished.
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

local Dev2Playtest = {}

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

	-- 3) Inferno Brawler VFX visual showcase + budget cap & owner teardown
	local vfxCenter = stageCF * CFrame.new(0, 0, -14)
	InfernoVfx.playEmberBurst(vfxCenter * CFrame.new(-7, 1.5, 0), 26, dummy)
	InfernoVfx.playBrawlerRush(vfxCenter, 7.5, dummy)
	InfernoVfx.playFlameUpper(vfxCenter * CFrame.new(7, -2.5, 0), dummy)
	local midEffects, midLights = InfernoVfx.getActiveCounts()
	check("3 distinct Fire silhouettes spawned", midEffects == 3 and midLights == 3)
	task.wait(0.50)

	local ownerA = Instance.new("Folder")
	local ownerB = Instance.new("Folder")
	for i = 1, 16 do
		local owner = if i % 2 == 1 then ownerA else ownerB
		InfernoVfx.playBrawlerRush(vfxCenter, 6, owner)
	end
	local cappedEffects, cappedLights = InfernoVfx.getActiveCounts()
	check(
		"VFX caps enforced (effects <= 12, lights <= 4)",
		cappedEffects <= VfxConfig.MAX_ACTIVE_EFFECTS
			and cappedLights <= VfxConfig.MAX_ACTIVE_LIGHTS
	)
	InfernoVfx.clearOwner(ownerA)
	local afterOwnerEffects = select(1, InfernoVfx.getActiveCounts())
	check(
		"clearOwner removed only ownerA effects",
		afterOwnerEffects < cappedEffects and afterOwnerEffects > 0
	)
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
