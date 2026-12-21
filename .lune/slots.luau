--!strict
-- Writes docs/ASSET_SLOTS.md from the configs that hold the slots. Usage (from the repo root): lune run slots
local fs = require("@lune/fs")

local AssetSlots = require("../src/client/Config/AssetSlots")

local slots = AssetSlots.collect({
	manifest = require("../src/client/Config/AssetManifest"),
	sfx = require("../src/client/Audio/SfxConfig"),
	animations = require("../src/shared/Config/Animations"),
	style = require("../src/shared/Config/Style"),
})
fs.writeFile("docs/ASSET_SLOTS.md", AssetSlots.document(slots))
print(AssetSlots.summary(slots))
