--!strict
-- The one line about waiting asset slots, as a string (Config/AssetSlots gathers them; docs/ASSET_SLOTS.md lists them).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AssetSlots = require("./AssetSlots")

return AssetSlots.summary(AssetSlots.collect({
	manifest = require("./AssetManifest"),
	sfx = require("../Audio/SfxConfig"),
	animations = require(ReplicatedStorage.Shared.Config.Animations),
	style = require(ReplicatedStorage.Shared.Config.Style),
}))
