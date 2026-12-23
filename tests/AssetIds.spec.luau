--!strict
-- Every asset id in the game is one a human reported (AGENTS.md: never invent an id). They live in one file, the
-- sound pools of Audio/SfxConfig, so a new id anywhere else is a mistake or a guess. The list below is the reported
-- set: adding an id means adding it here too, in a change somebody reviews.
local AssetManifest = require("../src/client/Config/AssetManifest")
local TestKit = require("./TestKit")
local fs = require("@lune/fs")
local suite: TestKit.Suite = {}

local HOME = "src/client/Audio/SfxConfig.luau"

-- Reported by a human, grouped as in SfxConfig.
local REPORTED = {
	-- roars and rumbles
	"111534933257180",
	"102609652962425",
	"96905976128912",
	"18114313436",
	"93863723684251",
	"83922053056721",
	"126204215632974",
	-- parry and clang
	"109675024264804",
	"131228981149448",
	"125538743065045",
	"112189190931420",
	"9116709512",
	"9116689192",
	"83416379007273",
	-- landings
	"110601055482559",
	"128384305055176",
	"107057482387536",
	"113139203846202",
	"136905450915713",
	"97614911796968",
	"82382278695411",
	-- breath and wind
	"108835547890095",
	"89311124759426",
	"111725129353875",
	"95339405961319",
	-- brace
	"106584707395314",
	"113014085174135",
	"139677421255702",
	"100811505949790",
	-- steps
	"100053646300082",
	"73223310244868",
	"3084278209",
	-- hums
	"81426273373018",
	"80427698985842",
	"85048400862847",
	"9119845261",
	"9126086336",
	"9113731775",
	"6727494234",
	"136256864824038",
}

-- Never to be used: the Rojo plugin's notification (a wrong asset type in the console), and ids that were guesses.
local BANNED = { "203785492", "278039453", "251346607", "319094400", "707865303" }

local function sources(dir: string, out: { string })
	for _, name in fs.readDir(dir) do
		local path = dir .. "/" .. name
		if fs.isDir(path) then
			sources(path, out)
		elseif string.sub(name, -5) == ".luau" then
			table.insert(out, path)
		end
	end
end

suite["asset ids live in the sound pools and nowhere else, and each one was reported by a human"] = function()
	local files: { string } = {}
	sources("src", files)
	local reported: { [string]: boolean } = {}
	for _, id in REPORTED do
		reported[id] = true
	end
	local seen = 0
	for _, path in files do
		if path == "src/server/AdminConfig.luau" then
			continue
		end
		local source = string.gsub(fs.readFile(path), "%-%-%[%[.-%]%]", "")
		source = string.gsub(source, "%-%-[^\n]*", "")
		for id in string.gmatch(source, "%f[%d](%d+)%f[%D]") do
			-- a bare number this long is an asset id: nothing else in the game counts that high
			if #id >= 9 and id ~= "2147483647" and not string.match(id, "^0") then
				TestKit.equal(path, HOME, "an asset id outside the sound pools: " .. id)
				TestKit.truthy(reported[id], path .. " uses an id nobody reported: " .. id)
				seen += 1
			end
		end
		for id in string.gmatch(source, "rbxassetid://(%d+)") do
			TestKit.equal(path, HOME, path .. " names rbxassetid://" .. id)
		end
		for _, id in BANNED do
			TestKit.falsy(
				string.find(fs.readFile(path), id, 1, true),
				path .. " uses the banned id " .. id
			)
		end
	end
	TestKit.truthy(seen >= 30, "found the pools' ids")
end

suite["every slot in the asset manifest is empty or a well-formed id"] = function()
	for _, group in
		{
			AssetManifest.ANIMATIONS,
			AssetManifest.DASH_DIRECTIONAL,
			AssetManifest.SOUNDS,
			AssetManifest.VFX,
		} :: { { [string]: string } }
	do
		for key, id in group do
			TestKit.truthy(AssetManifest.isValidAssetId(id), key)
		end
	end
end

return suite
