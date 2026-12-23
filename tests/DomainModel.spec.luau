--!strict
local DomainModel = require("../src/client/Vfx/DomainModel")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local function baselineLook(): DomainModel.Look
	return {
		atmosphereDensity = 0.3,
		atmosphereOffset = 0.1,
		atmosphereColor = { 0.8, 0.85, 0.9 },
		atmosphereDecay = { 0.5, 0.55, 0.6 },
		atmosphereGlare = 0,
		atmosphereHaze = 0,
		tint = { 1, 1, 1 },
		contrast = 0,
		saturation = 0,
		brightness = 0,
		exposure = 0,
		ambient = { 0.5, 0.5, 0.5 },
		outdoorAmbient = { 0.6, 0.6, 0.6 },
		diffuseScale = 1,
		shadowSoftness = 0.2,
	}
end

suite["envelope eases in and out and is exactly zero at both ends"] = function()
	TestKit.equal(DomainModel.envelope(0, 10, 1, 2), 0)
	TestKit.equal(DomainModel.envelope(10, 10, 1, 2), 0)
	TestKit.equal(DomainModel.envelope(-1, 10, 1, 2), 0)
	TestKit.equal(DomainModel.envelope(0 / 0, 10, 1, 2), 0)
	TestKit.equal(DomainModel.envelope(5, 10, 1, 2), 1)
	local last = 0
	for i = 1, 20 do
		local w = DomainModel.envelope(i * 0.05, 10, 1, 2)
		TestKit.truthy(w >= last, "monotonic fade in")
		last = w
	end
end

suite["proximity: full inside, fades to zero at the radius, safe on bad input"] = function()
	TestKit.equal(DomainModel.proximity(0, 300), 1)
	TestKit.equal(DomainModel.proximity(210, 300), 1)
	TestKit.truthy(DomainModel.proximity(255, 300) > 0.4 and DomainModel.proximity(255, 300) < 0.6)
	TestKit.equal(DomainModel.proximity(300, 300), 0)
	TestKit.equal(DomainModel.proximity(900, 300), 0)
	TestKit.equal(DomainModel.proximity(0 / 0, 300), 0)
	TestKit.equal(DomainModel.proximity(10, 0), 0)
end

suite["weight zero restores the baseline exactly"] = function()
	local base = baselineLook()
	for _, tier in { "Local", "Sky", "Domain" } do
		local look = DomainModel.target(base, DomainModel.profile(tier), 0)
		for key, value in base :: any do
			if type(value) == "number" then
				TestKit.equal((look :: any)[key], value, tier .. " " .. key)
			else
				for i = 1, 3 do
					TestKit.equal((look :: any)[key][i], value[i], tier .. " " .. key)
				end
			end
		end
	end
end

suite["sky tier leaves the map's lighting alone; domain transforms it"] = function()
	local base = baselineLook()
	local sky = DomainModel.target(base, DomainModel.profile("Sky"), 1)
	TestKit.equal(sky.ambient[1], base.ambient[1], "ambient untouched")
	TestKit.equal(sky.outdoorAmbient[1], base.outdoorAmbient[1])
	TestKit.equal(sky.diffuseScale, base.diffuseScale)
	TestKit.equal(sky.shadowSoftness, base.shadowSoftness)
	TestKit.falsy(DomainModel.profile("Sky").affectsMap)
	TestKit.truthy(sky.atmosphereColor[1] > sky.atmosphereColor[3] * 2, "amber sky")

	local domain = DomainModel.target(base, DomainModel.profile("Domain"), 1)
	TestKit.truthy(DomainModel.profile("Domain").affectsMap)
	TestKit.truthy(
		domain.atmosphereColor[1] > 0.6 and domain.atmosphereColor[2] < 0.1,
		"blood-red sky"
	)
	TestKit.truthy(domain.ambient[1] < base.ambient[1] and domain.diffuseScale < 0.5, "darker map")
	TestKit.truthy(domain.shadowSoftness > base.shadowSoftness, "heavier shadows")
	TestKit.truthy(domain.contrast >= 0.4, "contrast spike")
	TestKit.equal(DomainModel.profile("Domain").particles, 1)
	TestKit.equal(DomainModel.profile("Sky").particles, 0)
	TestKit.truthy(DomainModel.profile("Local").look.atmosphereDensity < 0.1, "local tint is tiny")
end

suite["blend stays between baseline and target and tolerates bad weights"] = function()
	local base = baselineLook()
	local dom = DomainModel.profile("Domain").look
	local half = DomainModel.blend(base, dom, 0.5)
	TestKit.equal(half.contrast, dom.contrast * 0.5)
	TestKit.equal(DomainModel.blend(base, dom, 7).contrast, dom.contrast, "clamped to 1")
	TestKit.equal(DomainModel.blend(base, dom, 0 / 0).contrast, base.contrast, "NaN is zero")
end

suite["dominant picks the strongest active effect, higher tier on a tie"] = function()
	TestKit.equal(DomainModel.dominant({}), nil)
	TestKit.equal(DomainModel.dominant({ { tier = "Sky", weight = 0 } }), nil)
	TestKit.equal(
		DomainModel.dominant({ { tier = "Sky", weight = 0.4 }, { tier = "Local", weight = 0.7 } }),
		2
	)
	TestKit.equal(
		DomainModel.dominant({ { tier = "Sky", weight = 0.5 }, { tier = "Domain", weight = 0.5 } }),
		2
	)
end

suite["red-sky Domain values are unmistakable and the sky tier stays amber"] = function()
	local d = DomainModel.profile("Domain").look
	TestKit.truthy(d.atmosphereDensity >= 0.7, "dense crimson haze")
	TestKit.equal(d.atmosphereOffset, 1, "sky objects hidden so the whole dome is red")
	TestKit.truthy(
		d.atmosphereColor[1] >= 0.7
			and d.atmosphereColor[2] <= 0.06
			and d.atmosphereColor[3] <= 0.06
	)
	TestKit.truthy(d.atmosphereGlare >= 6 and d.atmosphereHaze >= 7)
	TestKit.truthy(d.contrast >= 0.6 and d.saturation >= 0.3, "contrast and saturation spike")
	TestKit.truthy(d.tint[1] == 1 and d.tint[2] <= 0.3 and d.tint[3] <= 0.3, "strong red grade")
	TestKit.truthy(d.ambient[1] <= 0.3 and d.diffuseScale <= 0.4, "darker ground and shadows")

	local s = DomainModel.profile("Sky").look
	TestKit.truthy(s.atmosphereOffset >= 0.8, "amber replaces the skybox")
	TestKit.truthy(
		s.atmosphereColor[1] == 1 and s.atmosphereColor[2] < 0.6 and s.atmosphereColor[3] < 0.2
	)
	TestKit.falsy(DomainModel.profile("Sky").affectsMap)
	TestKit.equal(DomainModel.profile("Sky").particles, 0)

	local l = DomainModel.profile("Local").look
	TestKit.truthy(l.atmosphereDensity <= 0.05 and l.contrast <= 0.05, "level 1-99 is a micro tint")
	TestKit.falsy(DomainModel.profile("Local").affectsMap)
end

suite["domain weight rises smoothly to 1 inside the radius and restores exactly to 0"] = function()
	local base = baselineLook()
	local profile = DomainModel.profile("Domain")
	local duration = 16
	local peak = 0
	for i = 0, 320 do
		local t = i * 0.05
		local w = DomainModel.envelope(t, duration, profile.fadeIn, profile.fadeOut)
			* DomainModel.proximity(100, 300)
		peak = math.max(peak, w)
		local look = DomainModel.target(base, profile, w)
		if t == 0 or t >= duration then
			TestKit.equal(
				look.atmosphereDensity,
				base.atmosphereDensity,
				"exact baseline at the ends"
			)
			TestKit.equal(look.ambient[1], base.ambient[1])
		end
	end
	TestKit.equal(peak, 1)
	TestKit.equal(DomainModel.proximity(400, 300), 0, "outside the radius: nothing")
end

return suite
