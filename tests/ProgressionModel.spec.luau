--!strict

local InputBufferModel = require("../src/client/Hud/InputBufferModel")
local ProgressionModel = require("../src/client/Config/ProgressionModel")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

suite["base cooldowns are frozen, positive, and tightened for snappy combat"] = function()
	local cds = ProgressionModel.BASE_COOLDOWNS
	TestKit.truthy(cds.LightAttack > 0 and cds.LightAttack <= 0.35, "LightAttack tightened")
	TestKit.truthy(cds.Dash > 0 and cds.Dash <= 2.0, "Dash tightened")
	TestKit.truthy(cds.Ability1 > 0 and cds.Ability1 < 6.0, "Ability1 tightened from 6.0s")
	TestKit.truthy(cds.Ability2 > 0 and cds.Ability2 < 7.0, "Ability2 tightened from 7.0s")
	TestKit.truthy(cds.Ability3 > 0 and cds.Ability3 < 9.0, "Ability3 tightened from 9.0s")
	TestKit.truthy(cds.Awakening > 0 and cds.Awakening < 45.0, "Awakening tightened from 45.0s")

	local okMutate = pcall(function()
		(cds :: any).Ability1 = 1
	end)
	TestKit.falsy(okMutate, "BASE_COOLDOWNS must be frozen")
end

suite["CDR scales with level, caps at 45%, and never yields non-positive cooldowns"] = function()
	local nan = 0 / 0
	local lv1 = ProgressionModel.new(1, 0)
	local lv11 = ProgressionModel.new(11, 0)
	local lv31 = ProgressionModel.new(31, 0)
	local lv250 = ProgressionModel.new(250, 0)

	TestKit.equal(ProgressionModel.MAX_LEVEL, 250)
	TestKit.equal(ProgressionModel.cdrMultiplier(lv1), 1.0)
	TestKit.truthy(
		math.abs(ProgressionModel.cdrMultiplier(lv11) - 0.85) < 1e-6,
		"LV11 should have 15% CDR"
	)
	TestKit.truthy(
		math.abs(ProgressionModel.cdrMultiplier(lv31) - 0.55) < 1e-6,
		"LV31 hits 45% CDR cap"
	)
	TestKit.truthy(
		math.abs(ProgressionModel.cdrMultiplier(lv250) - 0.55) < 1e-6,
		"LV250 stays capped at 45% CDR"
	)

	local ab1Lv1 = ProgressionModel.effectiveCooldown(ProgressionModel.BASE_COOLDOWNS.Ability1, lv1)
	local ab1Lv250 =
		ProgressionModel.effectiveCooldown(ProgressionModel.BASE_COOLDOWNS.Ability1, lv250)
	TestKit.equal(ab1Lv1, 3.5)
	TestKit.truthy(math.abs(ab1Lv250 - (3.5 * 0.55)) < 1e-6, "LV250 Ability1 scaled by 0.55")

	-- Malformed/zero/negative base cooldowns floor safely to MIN_EFFECTIVE_COOLDOWN
	for _, bad in { 0, -5, nan, math.huge, -math.huge } do
		TestKit.equal(
			ProgressionModel.effectiveCooldown(bad, lv250),
			ProgressionModel.MIN_EFFECTIVE_COOLDOWN
		)
	end
end

suite["addXp handles multi-level-up, MAX_LEVEL cap, and malformed amounts"] = function()
	local nan = 0 / 0
	local st = ProgressionModel.new(1, 0)
	TestKit.equal(ProgressionModel.addXp(st, 0), 0)
	TestKit.equal(ProgressionModel.addXp(st, -50), 0)
	TestKit.equal(ProgressionModel.addXp(st, nan), 0)
	TestKit.equal(ProgressionModel.addXp(st, math.huge), 0)
	TestKit.equal(st.level, 1)

	-- Level 1 needs 100 XP, level 2 needs 237 XP
	local gained = ProgressionModel.addXp(st, 350)
	TestKit.equal(gained, 2)
	TestKit.equal(st.level, 3)
	TestKit.equal(st.xp, 13)

	-- Massive XP clamps cleanly at MAX_LEVEL (250) with 0 overflow XP
	ProgressionModel.addXp(st, 1000000000)
	TestKit.equal(st.level, 250)
	TestKit.equal(st.xp, 0)
	TestKit.equal(ProgressionModel.addXp(st, 500), 0)
end

suite["banners and Lv 50+ evolved skill variants enforce unlock thresholds"] = function()
	local low = ProgressionModel.new(10, 0)
	TestKit.equal(#ProgressionModel.getUnlockedBanners(low.level), 1)
	TestKit.equal(ProgressionModel.getHighestUnlockedBanner(10).id, "ember_initiate")
	TestKit.falsy(
		ProgressionModel.equipBanner(low, "inferno_vanguard"),
		"LV10 cannot equip LV50 banner"
	)
	TestKit.falsy(
		ProgressionModel.equipSkillVariant(low, "Ability1", "solar_lance"),
		"LV10 cannot equip LV50 evolved skill"
	)
	TestKit.equal(ProgressionModel.getEquippedSkillVariant(low, "Ability1").id, "ignition_fist")

	local high = ProgressionModel.new(50, 0)
	TestKit.equal(ProgressionModel.getHighestUnlockedBanner(50).id, "inferno_vanguard")
	TestKit.truthy(ProgressionModel.equipBanner(high, "inferno_vanguard"), "LV50 equips banner")
	TestKit.equal(high.equippedBannerId, "inferno_vanguard")
	TestKit.truthy(
		ProgressionModel.equipSkillVariant(high, "Ability1", "solar_lance"),
		"LV50 equips evolved Ability1"
	)
	TestKit.falsy(
		ProgressionModel.equipSkillVariant(high, "Ability2", "solar_lance"),
		"slot mismatch rejected"
	)
	local eq = ProgressionModel.getEquippedSkillVariant(high, "Ability1")
	TestKit.equal(eq.id, "solar_lance")
	TestKit.truthy(eq.evolved, "Solar Lance is evolved tier")
	TestKit.equal(ProgressionModel.getHighestUnlockedBanner(250).id, "solar_sovereign")
end

suite["InputBufferModel queues, peeks, consumes, and expires inside 0.12s window"] = function()
	local buf = InputBufferModel.new(0.12)
	TestKit.equal(InputBufferModel.peek(buf, 1.0), nil)
	InputBufferModel.queue(buf, "Ability1", 1.0)
	TestKit.equal(InputBufferModel.peek(buf, 1.08), "Ability1")
	TestKit.equal(InputBufferModel.consume(buf, 1.11), "Ability1")
	TestKit.equal(InputBufferModel.peek(buf, 1.11), nil)

	InputBufferModel.queue(buf, "Dash", 2.0)
	TestKit.equal(InputBufferModel.peek(buf, 2.20), nil, "expired after 0.12s window")
	InputBufferModel.queue(buf, "Ability2", 3.0)
	InputBufferModel.clear(buf)
	TestKit.equal(InputBufferModel.peek(buf, 3.01), nil, "cleared cleanly")
end

suite["isAwakeningReady enforces the lock gate and formatHudBadge stays compact"] = function()
	local nan = 0 / 0
	local lockedCases: { { label: string, value: unknown } } = {
		{ label = "nil", value = nil },
		{ label = "NaN", value = nan },
		{ label = "+inf", value = math.huge },
		{ label = "-10", value = -10 },
		{ label = "0", value = 0 },
		{ label = "50", value = 50 },
		{ label = "74.99", value = 74.99 },
	}
	for _, case in lockedCases do
		TestKit.falsy(
			ProgressionModel.isAwakeningReady(case.value),
			"Awakening must stay locked for " .. case.label
		)
	end
	TestKit.truthy(ProgressionModel.isAwakeningReady(75), "75 unlocks Awakening")
	TestKit.truthy(ProgressionModel.isAwakeningReady(100), "100 unlocks Awakening")

	TestKit.equal(ProgressionModel.formatHudBadge(ProgressionModel.new(1, 0)), "LV1 • CDR 0%")
	TestKit.equal(ProgressionModel.formatHudBadge(ProgressionModel.new(31, 0)), "LV31 • CDR 45%")
end

return suite
