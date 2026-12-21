--!strict
-- The active graphics budget, one table every client module reads. QualityPresetController is its only writer.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local QualityPresets = require(ReplicatedStorage.Shared.World.QualityPresets)

local Quality = {}

Quality.preset = QualityPresets.get(QualityPresets.DEFAULT)
Quality.resonance = 0 -- 0..1, how strongly an Awakening nearby stirs the air (Resonance writes it)

-- How many particles to emit for a wanted number; never less than one, so an effect is thinner, not missing.
function Quality.count(wanted: number): number
	return math.max(1, math.floor(wanted * Quality.preset.emitterRate + 0.5))
end

return Quality
