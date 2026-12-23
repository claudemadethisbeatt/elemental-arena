--!strict
--[[
	The few moments worth stopping for: ink closing in from the edges of the view for two or three frames on the heaviest
	blows, a tight zoom on a perfect parry, a quieter pulse of the same edges on a perfect dodge, and a round's last hit
	drawn slowly.

	Nothing here ever covers the middle of the screen or touches the colour of the picture: whoever is fighting can see the
	fight through all of it (docs/CONFLUENCE_LIGHTING.md). Every one asks Settings/ConserveMotion and the player's own
	switches first, and none of them changes what happened.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local CameraFx = require("./CameraFx")
local ConserveMotion = require("../Settings/ConserveMotion")
local HudKit = require("../Hud/HudKit")
local SettingsStore = require("../Settings/SettingsStore")
local Tempo = require("../Animation/Tempo")

local Cinema = {}

local FRAMES = 3
local ZOOM = -7
local FINISH_MS, FINISH_TEMPO = 400, 0.28
local LINES = 22
Cinema.EDGE = 0.17 -- the share of the screen an edge takes at most, on each side
local INK = Color3.fromRGB(12, 13, 16)

local lines: ScreenGui? = nil
local rim: ScreenGui? = nil
local strips: { Frame } = {}
local pulse, pulseLeft, pulseSeconds = 0, 0, 1
local framesLeft = 0
local turn = 0
local stepping: RBXScriptConnection? = nil
local pulsing: RBXScriptConnection? = nil

local function linesOf(): ScreenGui?
	if lines and lines.Parent then
		return lines
	end
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return nil
	end
	local screen = HudKit.screen(playerGui, "ElementalSpeedLines", 4, false)
	screen.Enabled = false
	for i = 1, LINES do
		local angle = i / LINES * 360 + (i % 3) * 5
		local line = HudKit.frame(
			screen,
			"Line" .. i,
			UDim2.fromScale(
				0.5 + math.sin(math.rad(angle)) * 0.62,
				0.5 - math.cos(math.rad(angle)) * 0.62
			),
			UDim2.fromOffset(3 + i % 3 * 3, 230 + i % 4 * 60),
			if i % 2 == 0 then Color3.new() else Color3.new(1, 1, 1),
			0.1
		)
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.Rotation = angle
	end
	lines = screen
	return screen
end

local function rimOf(): ScreenGui?
	if rim and rim.Parent then
		return rim
	end
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return nil
	end
	local screen = HudKit.screen(playerGui, "ElementalRim", 3, false)
	screen.Enabled = false
	table.clear(strips)
	local wide = Cinema.EDGE
	for _, row in
		{
			{ UDim2.fromScale(0, 0), UDim2.fromScale(wide, 1), 0 },
			{ UDim2.fromScale(1 - wide, 0), UDim2.fromScale(wide, 1), 180 },
			{ UDim2.fromScale(0, 0), UDim2.fromScale(1, wide), 90 },
			{ UDim2.fromScale(0, 1 - wide), UDim2.fromScale(1, wide), 270 },
		} :: { { any } }
	do
		local strip = HudKit.frame(screen, "Edge" .. #strips + 1, row[1], row[2], INK, 1)
		local fade = Instance.new("UIGradient")
		fade.Rotation = row[3]
		fade.Transparency = NumberSequence.new(0, 1)
		fade.Parent = strip
		table.insert(strips, strip)
	end
	rim = screen
	return screen
end

local function endPulse()
	pulseLeft = 0
	if pulsing then
		pulsing:Disconnect()
		pulsing = nil
	end
	if rim then
		rim.Enabled = false
	end
end

-- The edges of the view darken for `seconds` and let go. `strength` is 0 to 1; a stronger pulse is not cut by a weaker.
function Cinema.edge(strength: number, seconds: number)
	local size = ConserveMotion.flash(math.clamp(strength, 0, 1))
	local screen = if size > 0 then rimOf() else nil
	if not screen or (pulseLeft > 0 and pulse * pulseLeft / pulseSeconds > size) then
		return
	end
	pulse, pulseLeft, pulseSeconds = size, seconds, seconds
	screen.Enabled = true
	if pulsing == nil then
		pulsing = RunService.RenderStepped:Connect(function(dt)
			pulseLeft -= dt
			if pulseLeft <= 0 then
				endPulse()
				return
			end
			local left = pulseLeft / pulseSeconds
			for _, strip in strips do
				strip.BackgroundTransparency = 1 - pulse * left * left
			end
		end)
	end
end

local function endFrames()
	framesLeft = 0
	if stepping then
		stepping:Disconnect()
		stepping = nil
	end
	if lines then
		lines.Enabled = false
	end
end

-- Two or three frames of speed lines at the edges, for the heaviest blows only.
function Cinema.impact()
	if ConserveMotion.isOn() or not SettingsStore.get("impactFrames") or framesLeft > 0 then
		return
	end
	framesLeft = FRAMES
	local screen = linesOf()
	if screen then
		screen.Enabled = true
	end
	Cinema.edge(0.75, 0.26)
	stepping = RunService.RenderStepped:Connect(function()
		framesLeft -= 1
		if framesLeft <= 0 then
			endFrames()
		end
	end)
end

-- A perfect parry, a clash, a finisher: in close, and out again.
function Cinema.zoom(strength: number?)
	local size = ConserveMotion.scale(ZOOM * (strength or 1))
	if size ~= 0 then
		CameraFx.kick(size)
	end
end

-- The last blow of a round: poses slow, the edges close, and it all lets go together. `then_` runs as it does.
function Cinema.finish(then_: (() -> ())?)
	turn += 1
	local mine = turn
	if ConserveMotion.isOn() then
		if then_ then
			then_()
		end
		return
	end
	Tempo.slow(FINISH_TEMPO, FINISH_MS / 1000)
	Cinema.edge(0.85, FINISH_MS / 1000 * 2)
	task.delay(FINISH_MS / 1000, function()
		if turn == mine and then_ then
			then_()
		end
	end)
end

function Cinema.clearAll()
	turn += 1
	endFrames()
	endPulse()
	if lines then
		lines:Destroy()
		lines = nil
	end
	if rim then
		rim:Destroy()
		rim = nil
	end
	table.clear(strips)
end

return Cinema
