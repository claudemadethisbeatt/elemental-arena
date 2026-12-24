--!strict
--[[
	Owns the graphics preset and the frame-rate guard, for this client only, and measures the frame rate everyone else
	reads (the telemetry line). The player's choice comes from the settings; the guard may go below it when frames are
	slow and comes back up to it, never above. Changing preset only swaps the table in Quality: pools, culling, weather
	and light read it on their next pass, so nothing is rebuilt and nothing pops.

	The showcase preset (QualityPresets.SHOWCASE) is a desktop's: anywhere else a saved choice of it is drawn as the default
	one, and stays saved. The guard leaves it alone; `onTrouble` says when it stalls, or froze from the start.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local DeviceClass = require("../DeviceClass")
local Quality = require("./Quality")
local QualityPresets = require(ReplicatedStorage.Shared.World.QualityPresets)

export type Status = {
	chosen: string,
	active: string,
	guard: boolean,
	relief: number,
	fps: number,
}

-- "stall": very few frames for some seconds. "frozen": next to none since the showcase began.
export type Trouble = "stall" | "frozen"

local Graphics = {}

local SHOWCASE = QualityPresets.SHOWCASE

local listeners: { (kind: Trouble, fps: number) -> () } = {}
local stall = QualityPresets.newStall()
local trialFrames, trialSeconds = 0, math.huge -- of the showcase's first moments; math.huge when they are over
local chosen = QualityPresets.DEFAULT
local active = chosen
local guarding = false
local guard = QualityPresets.newGuard(chosen)
local fps = 60
local frames, elapsed = 0, 0
local started = false
local focused = true

-- A new guard starts with everything drawn.
local function renew()
	guard = QualityPresets.newGuard(chosen)
	Quality.relief = 0
end

local function activate(name: string)
	active = name
	Quality.preset = QualityPresets.get(name)
end

-- May this device draw the showcase preset at all?
function Graphics.supportsShowcase(): boolean
	return (DeviceClass.current()) == "Desktop"
end

function Graphics.onTrouble(listener: (kind: Trouble, fps: number) -> ())
	table.insert(listeners, listener)
end

local function tell(kind: Trouble, now: number)
	for _, listener in listeners do
		task.spawn(listener, kind, now)
	end
end

function Graphics.setPreset(name: string)
	local wanted = if name == SHOWCASE and not Graphics.supportsShowcase()
		then QualityPresets.DEFAULT
		else name
	if wanted == chosen or QualityPresets.PRESETS[wanted] == nil then
		return
	end
	chosen = wanted
	stall = QualityPresets.newStall()
	trialFrames, trialSeconds = 0, if wanted == SHOWCASE then 0 else math.huge
	renew()
	activate(wanted)
end

-- One look at the showcase, once a second, while somebody looks at the window: a game in the background is slow by design.
local function watch(drawn: number, seconds: number)
	if trialSeconds < QualityPresets.TRIAL_SECONDS then
		trialFrames += drawn
		trialSeconds += seconds
		if trialSeconds >= QualityPresets.TRIAL_SECONDS then
			if QualityPresets.frozen(trialFrames, trialSeconds) then
				tell("frozen", fps)
			end
			trialSeconds = math.huge
		end
	elseif QualityPresets.stallStep(stall, fps) then
		tell("stall", fps)
	end
end

function Graphics.setGuard(on: boolean)
	if on == guarding then
		return
	end
	guarding = on
	renew()
	if active ~= chosen then
		activate(chosen)
	end
end

function Graphics.status(): Status
	return {
		chosen = chosen,
		active = active,
		guard = guarding,
		relief = Quality.relief,
		fps = fps,
	}
end

function Graphics.start()
	if started then
		return
	end
	started = true
	UserInputService.WindowFocusReleased:Connect(function()
		focused = false
	end)
	UserInputService.WindowFocused:Connect(function()
		focused = true
		frames, elapsed = 0, 0 -- what was not drawn meanwhile is nobody's fault
	end)
	RunService.RenderStepped:Connect(function(dt)
		frames += 1
		elapsed += dt
		if elapsed < 1 then
			return
		end
		fps = math.floor(frames / elapsed + 0.5)
		if chosen == SHOWCASE and focused then
			watch(frames, elapsed)
		end
		frames, elapsed = 0, 0
		if guarding then
			local wanted = QualityPresets.guardStep(guard, fps, chosen)
			Quality.relief = guard.relief
			if wanted ~= active then
				activate(wanted)
			end
		end
	end)
end

return Graphics
