--!strict
--[[
	What the edges of the view say while looking through the fighter's own eyes: a red pulse when health is low, a pale one
	when stamina is spent, a flash on the side a parry came from, the class's light when an Awakening begins, and a touch of
	the place itself (rain and water cool the rim, fire warms it). Four soft edges and nothing in the middle. With reduced
	motion the pulses stand still.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BiomeController = require("../World/BiomeController")
local CameraFx = require("../Vfx/CameraFx")
local CombatActions = require("../CombatActions")
local ConserveMotion = require("../Settings/ConserveMotion")
local FirstPerson = require("../Feedback/FirstPerson")
local HudKit = require("./HudKit")
local Palette = require("./Palette")
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local WorldShape = require(ReplicatedStorage.Shared.World.WorldShape)

export type Overlay = {
	step: (dt: number) -> (),
	onEvent: (Presentation.Event, characterOf: (number) -> Model?) -> (),
}

local EyeOverlay = {}

type Edge = { frame: Frame, side: Vector2 }

local LOW_HEALTH, LOW_STAMINA = 0.3, 0.15
local COOL = Color3.fromHex("8FC7E8")
local DASH_KICK = 7 -- degrees of view

local function inWater(character: Model?): boolean
	if not character then
		return false
	end
	local at = character:GetPivot().Position
	local level = WorldShape.waterLevel(at.X, at.Z)
	return level ~= nil and at.Y - 2.5 < level
end

function EyeOverlay.build(screen: ScreenGui): Overlay
	local edges: { Edge } = {}
	-- each edge is a soft strip; `turn` points its solid end outward
	for _, row in
		{
			{ "Left", UDim2.fromScale(0, 0), UDim2.fromScale(0.16, 1), 0, Vector2.new(-1, 0) },
			{ "Right", UDim2.fromScale(0.84, 0), UDim2.fromScale(0.16, 1), 180, Vector2.new(1, 0) },
			{ "Top", UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.2), 90, Vector2.new(0, -1) },
			{ "Bottom", UDim2.fromScale(0, 0.8), UDim2.fromScale(1, 0.2), 270, Vector2.new(0, 1) },
		} :: { { any } }
	do
		local frame = HudKit.frame(screen, "Edge" .. row[1], row[2], row[3], Palette.CRIMSON, 1)
		local fade = Instance.new("UIGradient")
		fade.Rotation = row[4]
		fade.Transparency = NumberSequence.new(0, 1)
		fade.Parent = frame
		table.insert(edges, { frame = frame, side = row[5] })
	end
	-- the lens splits for a moment when an Awakening begins: one cold and one warm copy of the rim, slightly apart
	local lens: { Frame } = {}
	for i, color in { Color3.fromRGB(255, 60, 60), Color3.fromRGB(60, 200, 255) } do
		local rim =
			HudKit.frame(screen, "Lens" .. i, UDim2.fromScale(0.5, 0.5), UDim2.fromScale(1, 1))
		rim.AnchorPoint = Vector2.new(0.5, 0.5)
		local line = Instance.new("UIStroke")
		line.Thickness = 14
		line.Color = color
		line.Transparency = 1
		line.Parent = rim
		table.insert(lens, rim)
	end

	local clock = 0
	local flash: { side: Vector2, left: number, color: Color3 }? = nil
	local split = 0

	CombatActions.onUsed(function(action)
		if action == "Dash" and FirstPerson.isActive() then
			CameraFx.kick(ConserveMotion.scale(DASH_KICK))
		end
	end)

	return {
		onEvent = function(event, characterOf)
			local me = Players.LocalPlayer.UserId
			if event.kind == "Hit" and event.who == me and event.guard == "Parry" and event.by then
				local attacker = characterOf(event.by)
				local camera = workspace.CurrentCamera
				if attacker and camera then
					local way = camera.CFrame:VectorToObjectSpace(
						attacker:GetPivot().Position - camera.CFrame.Position
					)
					local side = if math.abs(way.X) > math.abs(way.Z) * 0.6
						then Vector2.new(math.sign(way.X), 0)
						else Vector2.new(0, if way.Z > 0 then 1 else -1)
					flash = { side = side, left = 0.22, color = Palette.TEXT }
				end
			elseif event.kind == "Awakened" and event.who == me then
				split = ConserveMotion.scale(1)
			end
		end,
		step = function(dt)
			local on = FirstPerson.isActive()
			screen.Enabled = on
			if not on then
				return
			end
			clock += dt
			local character = Players.LocalPlayer.Character
			local health, most = 1, 1
			if character then
				local now = character:GetAttribute("CombatHealth")
				local top = character:GetAttribute("CombatMaxHealth")
				if type(now) == "number" and type(top) == "number" then
					health, most = now, math.max(1, top)
				end
			end
			local share = health / most
			local beat = if ConserveMotion.isOn() then 0.5 else 0.5 + 0.5 * math.sin(clock * 6)
			local color, strength = Palette.INK, 0.1
			-- the place on the lens: rain and snow cool the rim, ash and embers warm it
			local mood = BiomeController.current
			local cool, warm = math.max(mood.drizzle, mood.snow), mood.ash
			if inWater(character) then
				cool = 1
			end
			if cool > 0.05 or warm > 0.05 then
				color = if cool >= warm then COOL else Palette.EMBER
				strength = 0.1 + 0.12 * math.max(cool, warm)
			end
			if share < LOW_HEALTH then
				color = Palette.CRIMSON
				strength = 0.25 + 0.35 * (1 - share / LOW_HEALTH) * (0.6 + 0.4 * beat)
			elseif CombatActions.stamina(character) < LOW_STAMINA * 100 then
				color = Palette.STAMINA
				strength = 0.16 + 0.1 * beat
			end
			local burst = flash
			if burst then
				burst.left -= dt
				if burst.left <= 0 then
					flash = nil
				end
			end
			for _, edge in edges do
				local lit = burst ~= nil and burst.side == edge.side
				edge.frame.BackgroundColor3 = if lit and burst then burst.color else color
				edge.frame.BackgroundTransparency = 1
					- (if lit and burst then ConserveMotion.flash(burst.left / 0.22) else strength)
			end
			split = math.max(0, split - dt * 1.6)
			for i, rim in lens do
				local line = rim:FindFirstChildOfClass("UIStroke")
				if line then
					line.Transparency = 1 - split * 0.35
				end
				rim.Position = UDim2.new(0.5, (i * 2 - 3) * split * 10, 0.5, 0)
			end
		end,
	}
end

return EyeOverlay
