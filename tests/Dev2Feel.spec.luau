--!strict

local AnimationConfig = require("../src/client/Animation/AnimationConfig")
local AnimationState = require("../src/client/Animation/AnimationState")
local AssetManifest = require("../src/client/Config/AssetManifest")
local FrameTimings = require("../src/client/Config/FrameTimings")
local HudModel = require("../src/client/Hud/HudModel")
local HudPolishModel = require("../src/client/Hud/HudPolishModel")
local SfxConfig = require("../src/client/Audio/SfxConfig")
local SfxEngine = require("../src/client/Audio/SfxEngine")
local TestKit = require("./TestKit")
local VfxBudget = require("../src/client/Vfx/VfxBudget")
local VfxConfig = require("../src/client/Vfx/VfxConfig")

local suite: TestKit.Suite = {}

local function isFinite(n: number): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

suite["FrameTimings and AnimationConfig have 12 consistent finite actions and valid cancel targets"] = function()
	TestKit.equal(FrameTimings.FPS, 60)
	local animCount = 0
	for key, entry in AnimationConfig.ANIMATIONS do
		animCount += 1
		TestKit.equal(entry.animationId, "")
		TestKit.equal(AssetManifest.ANIMATIONS[key], "")
		TestKit.truthy(isFinite(entry.fadeInSeconds) and entry.fadeInSeconds >= 0, key .. " fadeIn")
		TestKit.truthy(
			isFinite(entry.fadeOutSeconds) and entry.fadeOutSeconds >= 0,
			key .. " fadeOut"
		)
		TestKit.truthy(
			isFinite(entry.hitStopSeconds)
				and entry.hitStopSeconds >= 0
				and entry.hitStopSeconds <= AnimationConfig.MAX_HIT_STOP_SECONDS,
			key .. " hitStop bounds"
		)
		if entry.sfxKey ~= nil then
			TestKit.truthy(SfxConfig.SOUNDS[entry.sfxKey] ~= nil, key .. " unknown sfxKey")
		end

		local timing = FrameTimings.ACTIONS[entry.timingKey]
		TestKit.truthy(timing ~= nil, "missing timing for " .. key)
		TestKit.truthy(timing.provisional, key .. " should stay marked provisional")
		TestKit.truthy(
			isFinite(timing.windupSeconds) and timing.windupSeconds >= 0,
			key .. " windup"
		)
		TestKit.truthy(
			isFinite(timing.activeSeconds) and timing.activeSeconds >= 0,
			key .. " active"
		)
		TestKit.truthy(
			isFinite(timing.recoverySeconds) and timing.recoverySeconds >= 0,
			key .. " recovery"
		)
		TestKit.truthy(timing.cancel.startsAtFrame >= 0, key .. " negative cancel frame")

		for _, target in timing.cancel.targets do
			local validTarget = target == "Idle"
				or target == "Dash"
				or target == "Ability"
				or AnimationConfig.ANIMATIONS[target] ~= nil
			TestKit.truthy(validTarget, key .. " invalid cancel target " .. target)
		end
	end
	TestKit.equal(animCount, 12)

	local timingCount = 0
	for key in FrameTimings.ACTIONS do
		timingCount += 1
		TestKit.truthy(AnimationConfig.ANIMATIONS[key] ~= nil, "unmapped timing " .. key)
	end
	TestKit.equal(timingCount, 12)
end

suite["cancel windows gate combo, dash, ability, finite non-cancellable unlock, and looped stun"] = function()
	-- MeleeHit1: windup 0.10 + active 0.083 + rec 0.20 (total ~0.383s); cancel starts at rec frame 6 (~0.283s)
	TestKit.falsy(
		AnimationConfig.canCancel("MeleeHit1", 0.10, "MeleeHit2"),
		"cannot cancel during active"
	)
	TestKit.truthy(
		AnimationConfig.canCancel("MeleeHit1", 0.30, "MeleeHit2"),
		"cancels inside recovery window"
	)
	TestKit.truthy(
		AnimationConfig.canCancel("MeleeHit1", 0.30, "DirectionalDash"),
		"cancels into Dash"
	)
	TestKit.falsy(
		AnimationConfig.canCancel("MeleeHit4", 0.50, "MeleeHit1"),
		"finisher cannot combo cancel before completion"
	)
	TestKit.truthy(
		AnimationConfig.canCancel("MeleeHit4", 0.75, "MeleeHit1"),
		"finisher unlocks once full recovery completes"
	)

	-- DirectionalDash cancels into MeleeHit1 or any Fire ability during last 3 frames of recovery
	TestKit.truthy(
		AnimationConfig.canCancel("DirectionalDash", 0.39, "Fire1EmberBurst"),
		"dash recovery cancels into Fire ability"
	)

	-- BUG-01 regression: non-cancellable finite actions lock early cancels, then unlock at totalSeconds
	for _, key in { "Fire1EmberBurst", "Fire3FlameUpper", "HitReactLight", "HitReactHeavy" } do
		local total = AnimationConfig.totalDurationSeconds(key)
		TestKit.falsy(
			AnimationConfig.canCancel(key, total * 0.5, "MeleeHit1"),
			key .. " must block cancel mid-action"
		)
		TestKit.truthy(
			AnimationConfig.canCancel(key, total + 0.001, "MeleeHit1"),
			key .. " must unlock once total duration elapses"
		)
	end

	-- Looped server-driven stun never self-unlocks by time alone; Block cancels after 3f windup
	TestKit.falsy(
		AnimationConfig.canCancel("HitReactStun", 999, "MeleeHit1"),
		"looped stun stays locked until cleared"
	)
	TestKit.falsy(
		AnimationConfig.canCancel("Block", 0.01, "DirectionalDash"),
		"block windup gates immediate cancel"
	)
	TestKit.truthy(
		AnimationConfig.canCancel("Block", 0.06, "DirectionalDash"),
		"held block cancels into dash"
	)

	-- Malformed elapsed times and unknown targets never crash or bypass gates
	local nan = 0 / 0
	TestKit.falsy(AnimationConfig.canCancel("MeleeHit1", nan, "MeleeHit2"), "NaN elapsed")
	TestKit.falsy(AnimationConfig.canCancel("MeleeHit1", -5, "MeleeHit2"), "negative elapsed")
	TestKit.falsy(AnimationConfig.canCancel(nil, 0, "NotAnAction"), "unknown target rejected")
end

suite["AnimationState guards double-play, missing Animator/ID, hit-stop clamp, settle, and manifest"] = function()
	local st = AnimationState.new()
	local nan = 0 / 0

	-- Missing Animator + missing AnimationId: accepted state hook, shouldLoadTrack = false
	local d1 = AnimationState.play(st, "MeleeHit1", 1.0, false)
	TestKit.truthy(d1.accepted, "MeleeHit1 accepted from idle")
	TestKit.falsy(d1.shouldLoadTrack, "no track without Animator or ID")
	TestKit.equal(d1.sfxKey, "MeleeWhoosh1")

	-- Immediate double-play of non-looped MeleeHit1 before cancel/completion is refused
	local d2 = AnimationState.play(st, "MeleeHit1", 1.05, false)
	TestKit.falsy(d2.accepted, "double-play of MeleeHit1 refused during windup")

	-- Hit-stop clamping: NaN/inf/<=0 rejected; huge value clamped to 0.25s; settles cleanly
	TestKit.equal(AnimationState.triggerHitStop(st, nan, 1.05), 0)
	TestKit.equal(AnimationState.triggerHitStop(st, math.huge, 1.05), 0)
	TestKit.equal(AnimationState.triggerHitStop(st, -0.2, 1.05), 0)
	local clamped = AnimationState.triggerHitStop(st, 5.0, 1.05)
	TestKit.equal(clamped, AnimationConfig.MAX_HIT_STOP_SECONDS)
	TestKit.truthy(AnimationState.isHitStopped(st, 1.15), "active during hit-stop window")
	TestKit.falsy(AnimationState.isHitStopped(st, 1.35), "hit-stop settles at expiry")

	-- Finite action auto-settles activeKey to nil after totalDurationSeconds
	AnimationState.settle(st, 2.0)
	TestKit.equal(st.activeKey, nil)
	TestKit.equal(AnimationState.triggerHitStop(st, 0.05, 2.0), 0)

	-- Looped Block double-play returns noopSameLooped without restarting track
	AnimationState.setAnimatorAvailable(st, true)
	local applied, rejected = AnimationState.applyManifest(st, {
		Block = "rbxassetid://123456789",
		MeleeHit1 = "rbxassetid://0", -- invalid zero ID
		BogusKey = "rbxassetid://999",
	})
	TestKit.equal(applied, 1)
	TestKit.equal(#rejected, 2)

	local b1 = AnimationState.play(st, "Block", 2.1, false)
	TestKit.truthy(b1.accepted and b1.shouldLoadTrack, "wired Block with Animator loads track")
	local b2 = AnimationState.play(st, "Block", 2.2, false)
	TestKit.truthy(b2.accepted and b2.noopSameLooped, "held Block is smooth no-op")
	TestKit.falsy(b2.shouldLoadTrack, "held Block must not reload/restart track")

	-- Teardown resets state and Animator flag cleanly
	AnimationState.reset(st)
	TestKit.equal(st.activeKey, nil)
	TestKit.falsy(st.hasAnimator, "Animator cleared on reset")
end

suite["every default SFX, VFX, and Animation asset slot stays empty (zero fake AssetIds)"] = function()
	local soundCount = 0
	for key, entry in SfxConfig.SOUNDS do
		soundCount += 1
		TestKit.equal(entry.soundId, "")
		TestKit.equal(AssetManifest.SOUNDS[key], "")
	end
	TestKit.equal(soundCount, 15)

	for _, val in VfxConfig.ASSETS do
		TestKit.equal(val, "")
	end

	TestKit.truthy(AssetManifest.isValidAssetId(""), "empty placeholder is valid")
	TestKit.truthy(AssetManifest.isValidAssetId("rbxassetid://4815162342"), "real format is valid")
	for _, fake in
		{
			"rbxassetid://0",
			"rbxassetid://0000",
			"rbxassetid://abc",
			"123456",
			"https://roblox.com/asset?id=1",
			"rbxassetid://123 ",
		}
	do
		TestKit.falsy(AssetManifest.isValidAssetId(fake), "accepted malformed ID " .. fake)
	end
	TestKit.falsy(AssetManifest.isValidAssetId(12345), "accepted numeric ID")
	TestKit.falsy(AssetManifest.isValidAssetId(nil), "accepted nil ID")
end

suite["VfxBudget enforces effect cap (12), light cap (4), part caps (<=8), and owner teardown"] = function()
	local tracker = VfxBudget.new()
	local ownerA = { name = "FighterA" }
	local ownerB = { name = "FighterB" }

	-- Spawn 15 lit effects across two owners: active effects cap at 12 (FIFO eviction), lights cap at 4
	local evictedCount = 0
	for i = 1, 15 do
		local owner = if i % 2 == 1 then ownerA else ownerB
		local res = VfxBudget.acquire(tracker, "FlameUpper", owner, true, 8)
		if res.evictedId ~= nil then
			evictedCount += 1
		end
		local activeCount, lightCount = VfxBudget.counts(tracker)
		TestKit.truthy(activeCount <= VfxConfig.MAX_ACTIVE_EFFECTS, "exceeded MAX_ACTIVE_EFFECTS")
		TestKit.truthy(lightCount <= VfxConfig.MAX_ACTIVE_LIGHTS, "exceeded MAX_ACTIVE_LIGHTS")
	end
	TestKit.equal(evictedCount, 3)

	local preEffects = select(1, VfxBudget.counts(tracker))
	TestKit.equal(preEffects, 12)

	-- Per-effect part budget: EmberBurst caps at 4 parts
	local ember = VfxBudget.acquire(tracker, "EmberBurst", ownerA, false, 4)
	for _ = 1, 4 do
		TestKit.truthy(VfxBudget.tryClaimPart(ember.slot), "within 4-part EmberBurst cap")
	end
	TestKit.falsy(VfxBudget.tryClaimPart(ember.slot), "5th part must be refused on EmberBurst")

	-- Owner teardown removes only ownerA's effects and preserves ownerB's slots
	local removedA = VfxBudget.clearOwner(tracker, ownerA)
	TestKit.truthy(#removedA > 0, "ownerA slots removed")
	local midEffects, midLights = VfxBudget.counts(tracker)
	TestKit.truthy(midEffects > 0 and midEffects < 12, "ownerB slots remain intact")
	TestKit.truthy(midLights >= 0 and midLights <= midEffects, "light accounting stayed consistent")

	-- Global teardown zeroes everything
	VfxBudget.clearAll(tracker)
	local endEffects, endLights = VfxBudget.counts(tracker)
	TestKit.equal(endEffects, 0)
	TestKit.equal(endLights, 0)

	-- Range & radius parameter clamping
	local nan = 0 / 0
	TestKit.equal(VfxBudget.clampRange(nan, 40), 40)
	TestKit.equal(VfxBudget.clampRange(-10, 40), 4)
	TestKit.equal(VfxBudget.clampRange(999, 40), 120)
	TestKit.equal(VfxBudget.clampRadius(nil, 7.5), 7.5)
	TestKit.equal(VfxBudget.clampRadius(100, 7.5), 30)

	-- Combo stage clamping (1..4)
	TestKit.equal(VfxBudget.clampComboStage(nil), 1)
	TestKit.equal(VfxBudget.clampComboStage(nan), 1)
	TestKit.equal(VfxBudget.clampComboStage(math.huge), 1)
	TestKit.equal(VfxBudget.clampComboStage("3"), 1)
	TestKit.equal(VfxBudget.clampComboStage(-2), 1)
	TestKit.equal(VfxBudget.clampComboStage(0), 1)
	TestKit.equal(VfxBudget.clampComboStage(1), 1)
	TestKit.equal(VfxBudget.clampComboStage(2), 2)
	TestKit.equal(VfxBudget.clampComboStage(3), 3)
	TestKit.equal(VfxBudget.clampComboStage(4), 4)
	TestKit.equal(VfxBudget.clampComboStage(99), 4)
end

suite["every VfxConfig silhouette obeys part/light budgets and maps to valid SfxConfig cues"] = function()
	local expectedSilhouettes = {
		"MeleeHit1",
		"MeleeHit2",
		"MeleeHit3",
		"MeleeHit4",
		"BlockClang",
		"DashBurst",
		"SteamBurst",
		"HitReactLight",
		"HitReactHeavy",
		"EmberBurst",
		"BrawlerRush",
		"FlameUpper",
	}
	for _, name in expectedSilhouettes do
		TestKit.truthy(VfxConfig.SILHOUETTES[name] ~= nil, "missing silhouette " .. name)
	end

	local count = 0
	for name, spec in VfxConfig.SILHOUETTES do
		count += 1
		TestKit.truthy(
			isFinite(spec.lifetimeSeconds) and spec.lifetimeSeconds > 0,
			name .. " lifetime"
		)
		TestKit.truthy(
			spec.maxParts >= 1 and spec.maxParts <= VfxConfig.MAX_PARTS_PER_EFFECT,
			name .. " maxParts out of budget"
		)
		TestKit.truthy(isFinite(spec.emitterRate) and spec.emitterRate >= 0, name .. " emitterRate")
		TestKit.truthy(SfxConfig.SOUNDS[spec.sfxCast] ~= nil, name .. " unknown sfxCast")
		if spec.sfxImpact ~= nil then
			TestKit.truthy(SfxConfig.SOUNDS[spec.sfxImpact] ~= nil, name .. " unknown sfxImpact")
		end
		if spec.usesLight then
			TestKit.truthy(
				spec.lightRange > 0 and spec.lightBrightness > 0,
				name .. " light params must be positive"
			)
		end
	end
	TestKit.equal(count, 12)
end

suite["HudPolishModel handles 0 HP, overheal, rapid multi-hit drain, cooldown clamp, and portrait scaling"] = function()
	local nan = 0 / 0

	-- Overheal (>1) clamps to 1; rapid multi-hit holds initial peak before draining; 0 HP drains to 0
	local s = HudPolishModel.newDrain(1.5)
	TestKit.equal(s.shownFraction, 1.0)
	s = HudPolishModel.stepDrain(s, 0.8, 0.05) -- Hit 1
	s = HudPolishModel.stepDrain(s, 0.5, 0.05) -- Hit 2 while still holding!
	TestKit.equal(s.shownFraction, 1.0)
	TestKit.truthy(s.holdRemaining > 0, "multi-hit refreshes hold window")

	-- Advance past hold and through full drain to 0 HP
	s = HudPolishModel.stepDrain(s, 0.0, 0.30)
	s = HudPolishModel.stepDrain(s, -0.25, 2.0)
	TestKit.equal(s.shownFraction, 0.0)

	-- NaN inputs never corrupt shownFraction; respawn snaps back to 1.0 immediately
	s = HudPolishModel.stepDrain(s, nan, nan)
	TestKit.truthy(isFinite(s.shownFraction), "NaN must not poison DrainState")
	s = HudPolishModel.stepDrain(s, 1.0, 0.016)
	TestKit.equal(s.shownFraction, 1.0)

	-- Cooldown clamps and glint expiry
	TestKit.equal(HudPolishModel.cooldownView(12.0, 6.0, nil).fraction, 1.0)
	TestKit.equal(HudPolishModel.cooldownView(-1.0, 0, nil).fraction, 0.0)
	TestKit.equal(HudPolishModel.cooldownLabel(1.5), "1.5s")
	TestKit.equal(HudPolishModel.cooldownLabel(42.2), "43s")
	TestKit.equal(HudPolishModel.cooldownLabel(110), "1:50", "long cooldowns read as M:SS")
	TestKit.equal(HudPolishModel.cooldownLabel(0 / 0), "0.0s")
	TestKit.equal(HudPolishModel.cooldownLabel(-3), "0.0s", "a negative time is zero")
	TestKit.truthy(HudPolishModel.cooldownView(0, 6.0, 0.2).glint, "glint active within 0.35s")
	TestKit.falsy(HudPolishModel.cooldownView(0, 6.0, 0.5).glint, "glint expires after 0.35s")
	TestKit.equal(HudPolishModel.lowHealthPulse(nan, true), 0)
	TestKit.truthy(HudPolishModel.statusBadge("Burning") ~= nil, "Burning badge present")
	TestKit.equal(HudPolishModel.statusBadge("Unknown"), nil)

	-- Responsive viewport scaling & adaptive dock placement for 300px/320px portrait & 720/1080/1440
	local s300 = HudModel.scale(300, 800)
	local s320 = HudModel.scale(320, 800)
	TestKit.truthy(math.abs(s300 - (276 / 360)) < 1e-6, "300px portrait scale")
	TestKit.truthy(math.abs(s320 - (296 / 360)) < 1e-6, "320px portrait scale")
	TestKit.truthy(s300 * HudModel.CLUSTER_WIDTH + 24 <= 300 + 1e-6, "300px fits with margins")
	TestKit.truthy(s320 * HudModel.CLUSTER_WIDTH + 24 <= 320 + 1e-6, "320px fits with margins")
	TestKit.equal(HudModel.scale(1280, 720), 0.85)
	TestKit.equal(HudModel.scale(1920, 1080), 1.0)
	TestKit.equal(HudModel.scale(2560, 1440), 1.25)

	-- BUG-03a regression: touch top-left (AnchorPoint.Y = 0) flips dock below cluster; desktop puts it above
	local touchDock = HudPolishModel.dockPlacement(0)
	local desktopDock = HudPolishModel.dockPlacement(1)
	TestKit.equal(touchDock.anchorY, 0)
	TestKit.equal(touchDock.scaleY, 1)
	TestKit.truthy(touchDock.offsetY > 0, "touch dock sits below cluster to clear top edge")
	TestKit.equal(desktopDock.anchorY, 1)
	TestKit.equal(desktopDock.scaleY, 0)
	TestKit.truthy(desktopDock.offsetY < 0, "desktop dock sits above bottom-center cluster")
end

suite["SfxEngine enforces missing-ID silence, same-frame dedupe, 16-voice eviction, and ducking"] = function()
	local eng = SfxEngine.new()

	-- Default [MISSING] SoundIds are silent no-ops
	local silent = SfxEngine.acquire(eng, "FireCast", 1.0, 0, 0)
	TestKit.falsy(silent.accepted, "missing SoundId must not allocate a voice")
	TestKit.equal(silent.reason, "missing_id")
	TestKit.equal(#eng.voices, 0)

	-- Bind valid test IDs on this isolated engine instance
	local applied, rejected = SfxEngine.applyManifest(eng, {
		UiClick = "rbxassetid://1000001", -- priority 5
		MeleeWhoosh1 = "rbxassetid://1000002", -- priority 10
		FireCast = "rbxassetid://1000003", -- priority 28, duck 0.60 for 0.22s
		FireImpact = "rbxassetid://1000004", -- priority 32, duck 0.50 for 0.25s
		LowHealthCue = "rbxassetid://1000005", -- priority 40
	})
	TestKit.equal(applied, 5)
	TestKit.equal(#rejected, 0)

	-- BUG-05a regression: same-frame Anim + VFX FireCast dedupes within 0.04s window
	local fc1 = SfxEngine.acquire(eng, "FireCast", 2.00, 0, 0)
	local fc2 = SfxEngine.acquire(eng, "FireCast", 2.01, 0, 0)
	local fc3 = SfxEngine.acquire(eng, "FireCast", 2.10, 0, 0)
	TestKit.truthy(fc1.accepted, "first FireCast plays")
	TestKit.falsy(fc2.accepted, "duplicate same-frame FireCast skipped")
	TestKit.equal(fc2.reason, "deduped")
	TestKit.truthy(fc3.accepted, "FireCast allowed again after dedupe window")
	SfxEngine.reset(eng)

	-- Fill all 16 voice slots: 2 UiClick (prio 5) + 14 MeleeWhoosh1 (prio 10)
	local firstUi = SfxEngine.acquire(eng, "UiClick", 3.00, 0, 0)
	local secondUi = SfxEngine.acquire(eng, "UiClick", 3.10, 0, 0)
	TestKit.truthy(firstUi.accepted and secondUi.accepted, "seeded 2 low-priority voices")
	for i = 1, 14 do
		local w = SfxEngine.acquire(eng, "MeleeWhoosh1", 3.20 + i * 0.05, 1, -1)
		TestKit.truthy(w.accepted, "filled voice " .. tostring(i + 2))
	end
	TestKit.equal(#eng.voices, SfxConfig.MAX_ACTIVE_VOICES)

	-- 17th voice (FireImpact, prio 32, duck 0.50) must evict the oldest lowest-priority voice (firstUi)
	local impact = SfxEngine.acquire(eng, "FireImpact", 4.00, 0, 0)
	TestKit.truthy(impact.accepted, "17th voice accepted via eviction")
	TestKit.equal(impact.evictedVoiceId, (firstUi.voice :: SfxEngine.VoiceRecord).id)
	TestKit.equal(#eng.voices, SfxConfig.MAX_ACTIVE_VOICES)

	-- Ducking attenuates lower-priority voices (prio < 32) by 0.50, leaves prio >= 32 un-ducked,
	-- and restores full baseVolume once duckUntil expires
	local whooshVoice: SfxEngine.VoiceRecord? = nil
	for _, v in eng.voices do
		if v.key == "MeleeWhoosh1" then
			whooshVoice = v
			break
		end
	end
	TestKit.truthy(whooshVoice ~= nil, "whoosh voice present")
	local wv = whooshVoice :: SfxEngine.VoiceRecord
	TestKit.truthy(
		math.abs(wv.effectiveVolume - wv.baseVolume * 0.50) < 1e-6,
		"lower-priority voice ducked by 0.50"
	)

	local highCue = SfxEngine.acquire(eng, "LowHealthCue", 4.05, 0, 0)
	TestKit.truthy(highCue.accepted, "high-priority cue accepted")
	local hv = highCue.voice :: SfxEngine.VoiceRecord
	TestKit.equal(hv.effectiveVolume, hv.baseVolume)

	SfxEngine.step(eng, 4.40) -- past 0.25s duckSeconds
	TestKit.equal(wv.effectiveVolume, wv.baseVolume)
end

return suite
