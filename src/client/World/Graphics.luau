--!strict
--[[
	Owns the graphics preset and the frame-rate guard, for this client only, and measures the frame rate everyone else
	reads (the telemetry line). The player's choice comes from the settings; the guard may go below it when frames are
	slow and comes back up to it, never above. Changing preset only swaps the table in Quality: pools, culling, weather
	and light read it on their next pass, so nothing is rebuilt and nothing pops.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Quality = require("./Quality")
local QualityPresets = require(ReplicatedStorage.Shared.World.QualityPresets)

export type Status = { chosen: string, active: string, guard: boolean, fps: number }

local Graphics = {}

local chosen = QualityPresets.DEFAULT
local active = chosen
local guarding = false
local guard = QualityPresets.newGuard(chosen)
local fps = 60
local frames, elapsed = 0, 0
local started = false

local function activate(name: string)
	active = name
	Quality.preset = QualityPresets.get(name)
end

function Graphics.setPreset(name: string)
	if name == chosen or QualityPresets.PRESETS[name] == nil then
		return
	end
	chosen = name
	guard = QualityPresets.newGuard(name)
	activate(name)
end

function Graphics.setGuard(on: boolean)
	if on == guarding then
		return
	end
	guarding = on
	guard = QualityPresets.newGuard(chosen)
	if active ~= chosen then
		activate(chosen)
	end
end

function Graphics.status(): Status
	return { chosen = chosen, active = active, guard = guarding, fps = fps }
end

function Graphics.start()
	if started then
		return
	end
	started = true
	RunService.RenderStepped:Connect(function(dt)
		frames += 1
		elapsed += dt
		if elapsed < 1 then
			return
		end
		fps = math.floor(frames / elapsed + 0.5)
		frames, elapsed = 0, 0
		if guarding then
			local wanted = QualityPresets.guardStep(guard, fps, chosen)
			if wanted ~= active then
				activate(wanted)
			end
		end
	end)
end

return Graphics
