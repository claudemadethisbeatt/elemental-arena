--!strict
--[[
	The skies ults open: each class has its own, and none of them may hide the fight. The bounds are the lighting guide's
	(Biomes.LIMITS), checked for every class, at every level, over every biome under every weather, and in the middle of a
	lightning flash. The last tests look at it the way a player does: are two fighters still two colours, and is a fighter
	still brighter or darker than the ground he stands on?
]]
local Biomes = require("../src/shared/World/Biomes")
local Classes = require("../src/shared/Config/Classes")
local DomainModel = require("../src/client/Vfx/DomainModel")
local TestKit = require("./TestKit")
local UltRules = require("../src/shared/UltRules")
local WeatherCycle = require("../src/shared/World/WeatherCycle")

local suite: TestKit.Suite = {}

local LEVELS = { 1, 99, 100, 249, 250, 500 }
local FOUR = { "InfernoBrawler", "VoltHerald", "RimeWarden", "DawnTemplar" }

local function unit(rgb: { number }): { number }
	return { rgb[1] / 255, rgb[2] / 255, rgb[3] / 255 }
end

-- What Lighting holds under a mood, as DomainEnvironment reads it when an ult begins.
local function under(mood: Biomes.Mood): DomainModel.Look
	return {
		atmosphereDensity = mood.density,
		atmosphereOffset = mood.offset,
		atmosphereColor = unit(mood.air),
		atmosphereDecay = unit(mood.decay),
		atmosphereGlare = mood.glare,
		atmosphereHaze = mood.haze,
		tint = { 1, 1, 1 },
		contrast = 0,
		saturation = 0,
		brightness = 0,
		exposure = mood.exposure,
		ambient = unit(mood.ambient),
		outdoorAmbient = unit(mood.outdoor),
		diffuseScale = mood.diffuse,
		shadowSoftness = 0.2,
	}
end

local function everyLight(visit: (name: string, look: DomainModel.Look) -> ())
	for name, entry in Biomes.LIST do
		visit(name, under(entry.mood))
		for _, kind in { "Golden", "Ember", "Drizzle", "Fog", "Squall", "Storm" } do
			visit(name .. " in " .. kind, under(WeatherCycle.apply(entry.mood, kind)))
		end
	end
end

local function everySky(visit: (name: string, profile: DomainModel.Profile, strength: number) -> ())
	for id, class in Classes do
		for _, level in LEVELS do
			local plan = UltRules.plan(class.ult.weight, level)
			visit(id .. " at " .. level, DomainModel.profile(plan.tier, id), plan.strength)
		end
	end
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

suite["weight zero, and a weight that is no number, restore the baseline exactly"] = function()
	local base = under(Biomes.BASE)
	for id in Classes do
		for _, tier in { "Local", "Sky", "Domain" } do
			for _, weight in { 0, -1, 0 / 0 } do
				local look = DomainModel.target(base, DomainModel.profile(tier, id), weight)
				for key, value in base :: any do
					if type(value) == "number" then
						TestKit.equal((look :: any)[key], value, id .. " " .. tier .. " " .. key)
					else
						for i = 1, 3 do
							TestKit.equal((look :: any)[key][i], value[i], tier .. " " .. key)
						end
					end
				end
			end
		end
	end
end

suite["every class at every level stays inside the lighting guide, over every biome and weather, flashes too"] = function()
	local limits = DomainModel.LIMITS
	TestKit.truthy(limits.densityMost <= Biomes.LIMITS.densityMost, "the guide's own density")
	TestKit.truthy(limits.exposureMost <= Biomes.LIMITS.exposureMost, "and exposure")
	TestKit.truthy(limits.tintLeast >= 0.9, "a tenth of a colour at most")
	everyLight(function(place, base)
		everySky(function(name, profile, strength)
			local where = name .. ", " .. place
			for _, look in
				{
					DomainModel.target(base, profile, strength),
					DomainModel.flash(DomainModel.target(base, profile, strength), base, 1),
				}
			do
				TestKit.truthy(look.atmosphereDensity <= limits.densityMost + 1e-9, where)
				TestKit.truthy(look.atmosphereHaze <= limits.hazeMost + 1e-9, where .. " haze")
				TestKit.truthy(look.atmosphereGlare <= limits.glareMost + 1e-9, where .. " glare")
				TestKit.truthy(look.atmosphereOffset <= limits.offsetMost + 1e-9, where)
				TestKit.truthy(look.exposure <= limits.exposureMost + 1e-9, where .. " exposure")
				TestKit.truthy(look.exposure >= base.exposure - 1e-9, where .. " is dimmed")
				TestKit.truthy(look.contrast <= limits.contrastMost + 1e-9, where .. " contrast")
				TestKit.truthy(math.abs(look.brightness) <= limits.brightnessMost, where)
				for i = 1, 3 do
					TestKit.truthy(look.tint[i] >= limits.tintLeast, where .. " tint " .. i)
				end
				-- the ground keeps the light it had: shadows change colour, not depth
				for _, key in { "ambient", "outdoorAmbient" } do
					local now, was = (look :: any)[key], (base :: any)[key]
					TestKit.truthy(
						math.abs(DomainModel.light(now) - DomainModel.light(was)) < 1e-6,
						where .. " " .. key .. " is darker or brighter"
					)
					for i = 1, 3 do
						TestKit.truthy(
							now[i] >= DomainModel.light(was) * (1 - limits.hueMost - 0.12),
							where .. " " .. key .. " loses a colour"
						)
					end
				end
				TestKit.equal(look.diffuseScale, base.diffuseScale, where)
			end
		end)
	end)
end

suite["below level 250 the light on the ground is not touched at all; the sky grows with the level"] = function()
	local base = under(Biomes.BASE)
	for id in Classes do
		for _, tier in { "Local", "Sky" } do
			local profile = DomainModel.profile(tier, id)
			TestKit.falsy(profile.affectsMap)
			TestKit.equal(profile.particles, 0)
			local look = DomainModel.target(base, profile, 1)
			for _, key in { "ambient", "outdoorAmbient" } do
				for i = 1, 3 do
					TestKit.equal((look :: any)[key][i], (base :: any)[key][i], id .. " " .. key)
				end
			end
		end
		local function turned(tier: string): number
			local look = DomainModel.target(base, DomainModel.profile(tier, id), 1)
			local sum = 0
			for i = 1, 3 do
				sum += math.abs(look.atmosphereColor[i] - base.atmosphereColor[i])
				sum += math.abs(look.atmosphereDecay[i] - base.atmosphereDecay[i])
			end
			return sum
		end
		TestKit.truthy(turned("Local") < turned("Sky") * 0.4, id .. ": a breath of it")
		TestKit.truthy(turned("Sky") < turned("Domain"), id .. ": more of it")
		TestKit.truthy(turned("Domain") > 0.3, id .. ": and unmistakable")
		TestKit.equal(DomainModel.profile("Domain", id).particles, 1)
	end
end

local function apart(a: { number }, b: { number }): number
	return math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2)
end

suite["no two classes open the same sky, and none of them is a red one"] = function()
	local ids = {}
	for id in Classes do
		TestKit.truthy(DomainModel.SKIES[id], id .. " has no sky of its own")
		table.insert(ids, id)
	end
	table.sort(ids)
	for i = 1, #ids do
		local one = DomainModel.SKIES[ids[i]]
		-- red alone, with nothing beside it, is what blinded people
		TestKit.truthy(one.air[2] >= one.air[1] * 0.55, ids[i] .. " paints the air red")
		for j = i + 1, #ids do
			local other = DomainModel.SKIES[ids[j]]
			TestKit.truthy(
				apart(one.air, other.air) + apart(one.decay, other.decay) > 0.35,
				ids[i] .. " and " .. ids[j] .. " open the same sky"
			)
		end
	end
	TestKit.truthy(DomainModel.SKIES.VoltHerald.storm, "lightning belongs to the Herald")
	for _, id in { "InfernoBrawler", "RimeWarden", "DawnTemplar" } do
		TestKit.falsy(DomainModel.SKIES[id].storm, id .. " has no lightning")
	end
	TestKit.equal(DomainModel.profile("Domain", "Nobody").class, "InfernoBrawler", "a stranger")
	TestKit.equal(DomainModel.profile("Domain").class, "InfernoBrawler")
end

-- A colour in the world as the screen shows it: lit by the shadows' light, then graded.
local function shown(paint: { number }, look: DomainModel.Look): { number }
	local out = {}
	local grey = 0
	for i = 1, 3 do
		out[i] = paint[i] * look.outdoorAmbient[i] * (1 + look.exposure) * look.tint[i]
	end
	grey = DomainModel.light(out)
	for i = 1, 3 do
		local vivid = grey + (out[i] - grey) * (1 + look.saturation)
		out[i] = 0.5 + (vivid - 0.5) * (1 + look.contrast) + look.brightness
	end
	return out
end

local function hex(text: string): { number }
	local function pair(at: number): number
		return (tonumber(string.sub(text, at, at + 1), 16) :: number) / 255
	end
	return { pair(1), pair(3), pair(5) }
end

suite["a player can still see: fighters keep their colours apart and stand out from the ground in every Domain"] = function()
	-- the shrine's stone, basalt, grass, snow and sand; the classes' own colours and the bare body
	local grounds = { "8C8578", "3A3F4A", "5E7A4A", "E4ECF4", "C8A878" }
	local fighters = { "D9A07A", "2B2F3A" }
	for _, id in FOUR do
		table.insert(fighters, Classes[id].palette.glow)
	end
	everyLight(function(place, base)
		for _, id in FOUR do
			local look = DomainModel.target(base, DomainModel.profile("Domain", id), 1)
			for i, body in fighters do
				for _, ground in grounds do
					local was = apart(shown(hex(body), base), shown(hex(ground), base))
					local now = apart(shown(hex(body), look), shown(hex(ground), look))
					TestKit.truthy(
						now > was * 0.8,
						string.format(
							"%s's sky hides %s on %s, %s: %.2f of the contrast",
							id,
							body,
							ground,
							place,
							now / was
						)
					)
				end
				for j = i + 1, #fighters do
					local was = apart(shown(hex(body), base), shown(hex(fighters[j]), base))
					local now = apart(shown(hex(body), look), shown(hex(fighters[j]), look))
					TestKit.truthy(now > was * 0.8, id .. " makes two fighters one, " .. place)
				end
			end
		end
	end)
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

suite["domain weight rises smoothly to 1 inside the radius and restores exactly to 0"] = function()
	local base = under(Biomes.BASE)
	local profile = DomainModel.profile("Domain", "RimeWarden")
	local duration = 16
	local peak = 0
	for i = 0, 320 do
		local t = i * 0.05
		local w = DomainModel.envelope(t, duration, profile.fadeIn, profile.fadeOut)
			* DomainModel.proximity(100, 300)
		peak = math.max(peak, w)
		local look = DomainModel.target(base, profile, w)
		if t == 0 or t >= duration then
			TestKit.equal(look.atmosphereDensity, base.atmosphereDensity, "exact at the ends")
			TestKit.equal(look.ambient[1], base.ambient[1])
		end
	end
	TestKit.equal(peak, 1)
	TestKit.equal(DomainModel.proximity(400, 300), 0, "outside the radius: nothing")
end

return suite
