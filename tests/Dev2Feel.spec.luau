--!strict

local AnimationConfig = require("../src/client/Animation/AnimationConfig")
local FrameTimings = require("../src/client/Config/FrameTimings")
local HudPolishModel = require("../src/client/Hud/HudPolishModel")
local SfxConfig = require("../src/client/Audio/SfxConfig")
local TestKit = require("./TestKit")
local VfxConfig = require("../src/client/Vfx/VfxConfig")

local suite: TestKit.Suite = {}

suite["every animation entry maps to FrameTimings and uses empty [MISSING] AnimationId"] = function()
	local count = 0
	for key, entry in AnimationConfig.ANIMATIONS do
		count += 1
		TestKit.equal(entry.animationId, "")
		TestKit.truthy(FrameTimings.ACTIONS[entry.timingKey] ~= nil, "missing timing for " .. key)
	end
	TestKit.equal(count, 12)
end

suite["cancel windows gate MeleeHit1 to MeleeHit2 and Dash accurately"] = function()
	-- MeleeHit1: windup 0.10 + active 0.083 + rec 0.20; cancel starts at frame 6 of recovery (~0.283s)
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
		"finisher cannot combo cancel"
	)
end

suite["every SFX and VFX asset slot stays empty (no fake AssetIds)"] = function()
	local soundCount = 0
	for _, entry in SfxConfig.SOUNDS do
		soundCount += 1
		TestKit.equal(entry.soundId, "")
	end
	TestKit.equal(soundCount, 12)
	TestKit.truthy(VfxConfig.MAX_ACTIVE_EFFECTS <= 16, "effect budget must stay bounded")
	TestKit.truthy(VfxConfig.MAX_ACTIVE_LIGHTS <= 6, "light budget must stay bounded")
	TestKit.equal(VfxConfig.ASSETS.sparkTextureId, "")
	TestKit.equal(VfxConfig.ASSETS.flameRibbonTextureId, "")
	TestKit.equal(VfxConfig.ASSETS.smokeTextureId, "")
	TestKit.equal(VfxConfig.ASSETS.arcMeshId, "")
	TestKit.equal(VfxConfig.ASSETS.ringMeshId, "")
end

suite["HudPolishModel trailing damage-drain holds then decays, and snaps up on heal"] = function()
	local s = HudPolishModel.newDrain(1.0)
	s = HudPolishModel.stepDrain(s, 0.5, 0.1)
	TestKit.equal(s.shownFraction, 1.0)
	TestKit.truthy(s.holdRemaining > 0, "should hold trailing bar right after damage")
	s = HudPolishModel.stepDrain(s, 0.5, 0.3)
	TestKit.equal(s.holdRemaining, 0)
	s = HudPolishModel.stepDrain(s, 0.5, 0.4)
	TestKit.truthy(s.shownFraction < 1.0 and s.shownFraction >= 0.5, "should drain toward 0.5")
	s = HudPolishModel.stepDrain(s, 1.0, 0.016)
	TestKit.equal(s.shownFraction, 1.0)
end

suite["HudPolishModel cooldown sweep, glint, low-HP pulse, and status badges"] = function()
	local cooling = HudPolishModel.cooldownView(3.0, 6.0, nil)
	TestKit.equal(cooling.fraction, 0.5)
	TestKit.equal(cooling.label, "3.0s")
	TestKit.falsy(cooling.glint, "cannot glint while cooling")

	local readyGlint = HudPolishModel.cooldownView(0, 6.0, 0.1)
	TestKit.equal(readyGlint.fraction, 0)
	TestKit.equal(readyGlint.label, "READY")
	TestKit.truthy(readyGlint.glint, "should glint right after ready")

	local readySettled = HudPolishModel.cooldownView(0, 6.0, 1.0)
	TestKit.falsy(readySettled.glint, "glint should expire")

	TestKit.equal(HudPolishModel.lowHealthPulse(0.25, false), 0)
	TestKit.truthy(HudPolishModel.lowHealthPulse(0.25, true) >= 0, "pulse must be non-negative")
	TestKit.truthy(HudPolishModel.statusBadge("Burning") ~= nil, "Burning badge missing")
	TestKit.equal(HudPolishModel.statusBadge("Unknown"), nil)
end

return suite
