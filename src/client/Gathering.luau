--!strict
--[[
	A fighter's charge as every screen reads it: the energy and the Awakening meter now, how long it has gathered and how
	fast. All of it from what the server published, by the server's own arithmetic (Shared/Energy), so that the bars, the
	pulses of the charge and its hum go by one clock and cannot drift apart.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AwakeningConfig = require(ReplicatedStorage.Shared.Config.Awakening)
local Energy = require(ReplicatedStorage.Shared.Energy)
local EnergyConfig = require(ReplicatedStorage.Shared.Config.Energy)
local Ms = require(ReplicatedStorage.Shared.Ms)
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local Timings = require(ReplicatedStorage.Shared.Config.Timings)

local Gathering = {}

local function reading(character: Model): Energy.Reading
	return {
		value = character:GetAttribute(Presentation.energyAttribute()),
		at = character:GetAttribute(Presentation.energyAtAttribute()),
		gainAt = character:GetAttribute(Presentation.chargeGainAtAttribute()),
		factor = character:GetAttribute(Presentation.chargeFactorAttribute()),
		gathered = character:GetAttribute(Presentation.chargeGatheredAttribute()),
	}
end

-- How many times as fast as elsewhere this charge gathers; nil when the fighter is not charging.
function Gathering.factor(character: Model): number?
	local factor = character:GetAttribute(Presentation.chargeFactorAttribute())
	return if type(factor) == "number" then factor else nil
end

-- nil until the server has said anything.
function Gathering.energy(character: Model): number?
	if type(character:GetAttribute(Presentation.energyAttribute())) ~= "number" then
		return nil
	end
	return Energy.predict(EnergyConfig, reading(character), workspace:GetServerTimeNow())
end

-- With what a charge has added since the server last said (0 to AwakeningConfig.meterMax).
function Gathering.meter(character: Model): number
	return Energy.predictMeter(
		EnergyConfig,
		character:GetAttribute(Presentation.awakeningMeterAttribute()),
		AwakeningConfig.meterMax,
		reading(character),
		workspace:GetServerTimeNow()
	)
end

-- How far along a charge is, for what shows and sounds it: 0 just begun (or none) to 1.
function Gathering.heat(character: Model): number
	local gathered = Energy.gathered(reading(character), workspace:GetServerTimeNow())
	return math.clamp(gathered / Ms.seconds(Timings.chargeRiseMs), 0, 1)
end

return Gathering
