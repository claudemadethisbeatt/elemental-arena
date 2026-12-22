--!strict
--[[
	The few moments worth stopping for: two or three frames of stark black and white on the heaviest blows, a tight zoom on a
	perfect parry, and a round's last hit drawn slowly under a drained sky before the colour comes back. Each is one effect
	in Lighting that is made once and rests at zero.

	Every one asks Settings/ConserveMotion and the player's own switches first. None of them changes what happened.
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local CameraFx = require("./CameraFx")
local ConserveMotion = require("../Settings/ConserveMotion")
local HudKit = require("../Hud/HudKit")
local SettingsStore = require("../Settings/SettingsStore")
local Tempo = require("../Animation/Tempo")

local Cinema = {}

local FRAMES = 3
local ZOOM_MS, ZOOM = 120, -7
local FINISH_MS, FINISH_BACK_MS, FINISH_TEMPO = 400, 520, 0.28
local LINES = 22

local tone: ColorCorrectionEffect? = nil
local lines: ScreenGui? = nil
local framesLeft = 0
local turn = 0
local stepping: RBXScriptConnection? = nil

local function toneOf(): ColorCorrectionEffect
	local made = tone
	if made == nil or made.Parent == nil then
		local fresh = Instance.new("ColorCorrectionEffect")
		fresh.Name = "CinemaTone"
		fresh.Parent = Lighting
		tone = fresh
		made = fresh
	end
	return made :: ColorCorrectionEffect
end

local function set(saturation: number, contrast: number, brightness: number, tint: Color3)
	local effect = toneOf()
	effect.Saturation, effect.Contrast, effect.Brightness, effect.TintColor =
		saturation, contrast, brightness, tint
end

local WHITE = Color3.new(1, 1, 1)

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
			if i % 2 == 0 then Color3.new() else WHITE,
			0.1
		)
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.Rotation = angle
	end
	lines = screen
	return screen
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
	set(0, 0, 0, WHITE)
end

-- Two or three stark frames, for the heaviest blows only.
function Cinema.impact()
	if ConserveMotion.isOn() or not SettingsStore.get("impactFrames") or framesLeft > 0 then
		return
	end
	framesLeft = FRAMES
	local screen = linesOf()
	if screen then
		screen.Enabled = true
	end
	set(-1, 1.6, 0.25, WHITE)
	stepping = RunService.RenderStepped:Connect(function()
		framesLeft -= 1
		if framesLeft <= 0 then
			endFrames()
		elseif framesLeft == 1 then
			set(-1, 1.2, -0.35, WHITE) -- the last one turns dark
		end
	end)
end

-- A perfect parry, a clash, a finisher: in close, and out again.
function Cinema.zoom(strength: number?)
	local size = ConserveMotion.scale(ZOOM * (strength or 1))
	if size == 0 then
		return
	end
	CameraFx.kick(size)
	turn += 1
	local mine = turn
	set(0.1, 0.22, 0.03, WHITE)
	task.delay(ZOOM_MS / 1000, function()
		if turn == mine and framesLeft <= 0 then
			set(0, 0, 0, WHITE)
		end
	end)
end

-- The last blow of a round: poses slow, the sky drains, then the colour rushes back. `then_` runs as it does.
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
	set(-0.9, 0.9, -0.05, Color3.fromRGB(255, 236, 222))
	task.delay(FINISH_MS / 1000, function()
		if turn ~= mine then
			return
		end
		HudKit.tween(toneOf(), FINISH_BACK_MS / 1000, {
			Saturation = 0,
			Contrast = 0,
			Brightness = 0,
			TintColor = WHITE,
		})
		if then_ then
			then_()
		end
	end)
end

function Cinema.clearAll()
	turn += 1
	endFrames()
	if tone then
		tone:Destroy()
		tone = nil
	end
	if lines then
		lines:Destroy()
		lines = nil
	end
end

return Cinema
