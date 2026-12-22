--!strict
--[[
	Chooses the weather for everybody (Shared/World/WeatherCycle) and publishes it as the Workspace attribute Weather. A
	storm called by a tornado is held over it and gives the sky back afterwards.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ms = require(ReplicatedStorage.Shared.Ms)
local Timings = require(ReplicatedStorage.Shared.Config.Timings)
local WeatherCycle = require(ReplicatedStorage.Shared.World.WeatherCycle)

local WeatherService = {}

local rng = Random.new()
local kind: string = WeatherCycle.DEFAULT
local held: string? = nil
local started = false

local function publish()
	workspace:SetAttribute("Weather", held or kind)
end

-- A weather on top of the cycle; nil lets the cycle show again.
function WeatherService.hold(over: string?)
	held = over
	publish()
end

function WeatherService.start()
	if started then
		return
	end
	started = true
	publish()
	task.spawn(function()
		while true do
			local ms = rng:NextNumber(Timings.weatherLeastMs, Timings.weatherMostMs)
			task.wait(Ms.seconds(ms))
			kind = WeatherCycle.after(kind, rng:NextNumber())
			publish()
		end
	end)
end

return WeatherService
