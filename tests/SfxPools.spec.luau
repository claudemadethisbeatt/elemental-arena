--!strict
local AssetManifest = require("../src/client/Config/AssetManifest")
local SfxConfig = require("../src/client/Audio/SfxConfig")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

suite["every pool belongs to a real cue, and every id in it is a valid, non-zero asset id"] = function()
	local count = 0
	for cue, pool in SfxConfig.POOLS do
		count += 1
		TestKit.truthy(SfxConfig.SOUNDS[cue] ~= nil, cue .. " is not a cue")
		TestKit.truthy(
			AssetManifest.isValidAssetId(pool.primary) and pool.primary ~= "",
			cue .. " primary"
		)
		for _, id in pool.alternates do
			TestKit.truthy(
				AssetManifest.isValidAssetId(id) and id ~= "",
				cue .. " alternate " .. id
			)
		end
		TestKit.truthy(pool.primaryChance >= 0 and pool.primaryChance <= 1, cue .. " chance")
		TestKit.truthy(table.isfrozen(pool) and table.isfrozen(pool.alternates), cue .. " frozen")
	end
	TestKit.truthy(count >= 10, "all the reported groups are wired")
end

suite["the reported primaries are the ones the human named, and a pool has no duplicate ids"] = function()
	TestKit.equal(SfxConfig.POOLS.SkyDropImpact.primary, "rbxassetid://110601055482559")
	TestKit.equal(SfxConfig.POOLS.AwakeningActivate.primary, "rbxassetid://111534933257180")
	TestKit.equal(SfxConfig.POOLS.BlockParry.primary, "rbxassetid://109675024264804")
	TestKit.equal(#SfxConfig.POOLS.SkyDropImpact.alternates, 6)
	TestKit.equal(#SfxConfig.POOLS.BlockParry.alternates, 5)
	for cue, pool in SfxConfig.POOLS do
		local seen: { [string]: boolean } = { [pool.primary] = true }
		for _, id in pool.alternates do
			TestKit.falsy(seen[id], cue .. " lists " .. id .. " twice")
			seen[id] = true
		end
	end
end

suite["the cues themselves stay empty: the pools bind the ids at run time, and a cue's own id wins"] = function()
	for cue in SfxConfig.POOLS do
		TestKit.equal(SfxConfig.SOUNDS[cue].soundId, "", cue .. " keeps the empty default")
		TestKit.equal(AssetManifest.SOUNDS[cue] or "", "", cue .. " manifest stays empty")
	end
	TestKit.equal(SfxConfig.PARRY_MEME_ENABLED, false, "the meme clang is off by default")
end

suite["pickFromPool plays the primary on a low roll and spreads over the alternates otherwise"] = function()
	local pool = SfxConfig.POOLS.SkyDropImpact
	TestKit.equal(SfxConfig.pickFromPool(pool, 0, 0.9), pool.primary)
	TestKit.equal(SfxConfig.pickFromPool(pool, pool.primaryChance - 0.01, 0.9), pool.primary)
	TestKit.equal(SfxConfig.pickFromPool(pool, pool.primaryChance, 0), pool.alternates[1])
	TestKit.equal(SfxConfig.pickFromPool(pool, 0.99, 0.999999), pool.alternates[#pool.alternates])
	TestKit.equal(SfxConfig.pickFromPool(pool, 0 / 0, 0.5), pool.primary, "NaN roll is the primary")
	local lone = { primary = "rbxassetid://5", alternates = {}, primaryChance = 0.5 }
	TestKit.equal(SfxConfig.pickFromPool(lone, 0.99, 0.5), lone.primary, "no alternates")
end

return suite
