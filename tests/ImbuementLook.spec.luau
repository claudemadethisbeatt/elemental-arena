--!strict
local Elements = require("../src/shared/Config/Elements")
local ImbuementConfig = require("../src/shared/Config/Imbuement")
local ImbuementLook = require("../src/shared/Config/ImbuementLook")
local TestKit = require("./TestKit")
local suite: TestKit.Suite = {}
local LEVELS: { ImbuementConfig.Level } = { "Smolder", "Ember", "Flare", "Blaze" }
local STRONGER: { [string]: string } =
	{ Smolder = "Ember", Ember = "Flare", Flare = "Blaze", Blaze = "Blaze" }
local function finite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end
-- Particles alive at once on one limb: the rate times how long each lives, over its layers (the longest
-- life, so this errs high), plus the one-off burst a cue may add on top.
local function live(level: string): number
	local total = 0
	for _, look in ImbuementLook.levels[level].layers do
		total += look.rate * look.life
	end
	return total
end
local function withBurst(level: string): number
	local total = live(level)
	for _, look in ImbuementLook.levels[level].layers do
		total += look.burst
	end
	return total
end
local function allCues(): { [string]: ImbuementConfig.Cue }
	local cues: { [string]: ImbuementConfig.Cue } = {
		resting = ImbuementConfig.resting,
		charging = ImbuementConfig.charging,
		chargeFull = ImbuementConfig.chargeFull,
		sustained = ImbuementConfig.sustained,
		fizzle = ImbuementConfig.fizzle,
		expire = ImbuementConfig.expire,
	}
	for i, cue in ImbuementConfig.swings do
		cues["swing" .. i] = cue
	end
	for id, cue in ImbuementConfig.casts do
		cues["cast " .. id] = cue
	end
	for id, cue in ImbuementConfig.releases do
		cues["release " .. id] = cue
	end
	return cues
end
suite["the renderer's three layers are all there, once each"] = function()
	TestKit.equal(#ImbuementLook.layers, 3, "three layers")
	for _, name in { "core", "body", "embers" } do
		TestKit.equal(table.find(ImbuementLook.layers, name) ~= nil, true, name .. " is listed")
		TestKit.truthy(ImbuementLook.shapes[name] ~= nil, name .. " has a shape")
		for _, level in LEVELS do
			TestKit.truthy(
				ImbuementLook.levels[level].layers[name] ~= nil,
				level .. " has " .. name
			)
		end
	end
end
suite["every strength has every layer and a light, with numbers that can be drawn"] = function()
	for _, level in LEVELS do
		local look = ImbuementLook.levels[level]
		TestKit.truthy(look ~= nil, level .. " exists")
		for _, name in ImbuementLook.layers do
			local layer = look.layers[name]
			TestKit.truthy(layer ~= nil, level .. " has " .. name)
			for key, value in layer do
				TestKit.truthy(finite(value) and value >= 0, level .. " " .. name .. " " .. key)
			end
			TestKit.truthy(layer.life > 0, level .. " " .. name .. " lives")
			TestKit.truthy(layer.rate == 0 or layer.size > 0, level .. " " .. name .. " is visible")
			TestKit.equal(
				layer.burst,
				math.floor(layer.burst),
				level .. " " .. name .. " burst is whole"
			)
		end
		TestKit.truthy(
			finite(look.light.brightness) and look.light.brightness >= 0,
			level .. " light"
		)
		TestKit.truthy(finite(look.light.range) and look.light.range >= 0, level .. " range")
	end
	local count = 0
	for _ in ImbuementLook.levels do
		count += 1
	end
	TestKit.equal(count, #LEVELS, "no strength the cues cannot name")
end
suite["a stronger cue is never weaker, and Blaze is stronger than Smolder"] = function()
	for i = 2, #LEVELS do
		local weak, strong = ImbuementLook.levels[LEVELS[i - 1]], ImbuementLook.levels[LEVELS[i]]
		TestKit.truthy(strong.light.brightness >= weak.light.brightness, LEVELS[i] .. " light")
		TestKit.truthy(strong.light.range >= weak.light.range, LEVELS[i] .. " range")
		TestKit.truthy(live(LEVELS[i]) >= live(LEVELS[i - 1]), LEVELS[i] .. " particles")
		for _, name in ImbuementLook.layers do
			TestKit.truthy(
				strong.layers[name].rate >= weak.layers[name].rate,
				LEVELS[i] .. " " .. name .. " rate"
			)
			TestKit.truthy(
				strong.layers[name].size >= weak.layers[name].size,
				LEVELS[i] .. " " .. name .. " size"
			)
		end
	end
	TestKit.truthy(live("Blaze") > live("Smolder"), "Blaze has more flame")
	TestKit.truthy(
		ImbuementLook.levels.Blaze.light.brightness > ImbuementLook.levels.Smolder.light.brightness,
		"and more light"
	)
end
suite["rest is quiet: no burst and no light"] = function()
	local smolder = ImbuementLook.levels.Smolder
	TestKit.equal(smolder.light.brightness, 0, "no light on resting hands")
	for _, name in ImbuementLook.layers do
		TestKit.equal(smolder.layers[name].burst, 0, name .. " does not burst at rest")
	end
end
suite["no cue puts more particles on a fighter than the budget, even one level stronger"] = function()
	for name, cue in allCues() do
		for _, level in { cue.level, STRONGER[cue.level] } do
			TestKit.truthy(
				#cue.limbs * withBurst(level) <= ImbuementLook.liveBudget,
				name .. " at " .. level .. " is over the particle budget"
			)
		end
		local lit = 0
		for _, limb in cue.limbs do
			if ImbuementLook.lightLimbs[limb] then
				lit += 1
			end
		end
		TestKit.truthy(lit <= 3, name .. " lights more than three lights")
	end
end
suite["lit limbs are rig points, textures are engine sprites, tints and curves are well formed"] = function()
	local known = {
		RightHand = true,
		LeftHand = true,
		RightForearm = true,
		LeftForearm = true,
		Chest = true,
		Root = true,
	}
	TestKit.truthy(
		ImbuementLook.lightLimbs.RightHand and ImbuementLook.lightLimbs.LeftHand,
		"hands"
	)
	for limb in ImbuementLook.lightLimbs do
		TestKit.truthy(known[limb] == true, limb .. " is a rig point")
	end
	local prefix = "rbxasset://textures/particles/"
	local function sprite(texture: string, where: string)
		TestKit.equal(string.sub(texture, 1, #prefix), prefix, where .. " is an engine sprite")
	end
	for _, name in ImbuementLook.layers do
		local shape = ImbuementLook.shapes[name]
		sprite(shape.texture, name)
		TestKit.truthy(shape.spin >= 0 and shape.drag >= 0, name .. " spin and drag")
		for _, curve in { shape.size, shape.transparency } do
			TestKit.equal(curve[1][1], 0, name .. " curve starts at 0")
			TestKit.equal(curve[#curve][1], 1, name .. " curve ends at 1")
			for i, point in curve do
				TestKit.truthy(finite(point[1]) and finite(point[2]), name .. " curve is finite")
				TestKit.truthy(point[2] >= 0, name .. " curve is not negative")
				TestKit.truthy(i == 1 or point[1] > curve[i - 1][1], name .. " curve times rise")
			end
			TestKit.truthy(curve[1][2] >= 0, name .. " curve")
		end
		TestKit.equal(shape.colors[1].t, 0, name .. " colors start at 0")
		TestKit.equal(shape.colors[#shape.colors].t, 1, name .. " colors end at 1")
		for i, stop in shape.colors do
			TestKit.truthy(i == 1 or stop.t > shape.colors[i - 1].t, name .. " color times rise")
			TestKit.truthy(stop.shade >= -1 and stop.shade <= 1, name .. " shade")
			TestKit.truthy(stop.tint == "hot" or stop.tint == "mid" or stop.tint == "deep", "tint")
		end
	end
	for element, texture in ImbuementLook.bodyTextures do
		TestKit.truthy((Elements :: any)[element] ~= nil, element .. " is an element")
		sprite(texture, element)
	end
	local function hex(value: string): boolean
		return string.match(value, "^#%x%x%x%x%x%x$") ~= nil
	end
	local function checked(set: ImbuementLook.TintSet, where: string)
		for _, tint in { "hot", "mid", "deep" } do
			TestKit.truthy(hex(set[tint]), where .. " " .. tint)
		end
	end
	checked(ImbuementLook.neutral, "neutral")
	for element, set in ImbuementLook.tints do
		TestKit.truthy((Elements :: any)[element] ~= nil, element .. " is an element")
		checked(set, element)
	end
	for element in Elements :: any do
		TestKit.truthy(ImbuementLook.tints[element] ~= nil, element .. " has a flame colour")
	end
end
return suite
