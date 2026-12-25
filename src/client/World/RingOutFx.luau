--!strict
--[[
	Leaving the world, as the one who leaves it sees it. Falling fast with nothing below starts the wind; when the server
	says the fall is over (RingOutUntil on the character), a bright wipe crosses the screen from its edges and the player
	stands at a shrine behind it. The rescue itself is the server's (Server/World).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ConserveMotion = require("../Settings/ConserveMotion")
local HudKit = require("../Hud/HudKit")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Palette = require("../Hud/Palette")
local SfxController = require("../Audio/SfxController")
local Timings = require(ReplicatedStorage.Shared.Config.Timings)
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)

local RingOutFx = {}

local FAST = 70 -- studs a second downward that count as a fall
local WIND_AGAIN_MS = 2600

local running: RBXScriptConnection? = nil
local bars: { Frame } = {}
local screen: ScreenGui? = nil
local shownFor: unknown = nil
local windAt = -math.huge

-- Four bright edges close to a thin frame and open again.
local function wipe()
	local reach = if ConserveMotion.isOn() then 0.04 else 0.5
	local half = Ms.seconds(Timings.ringOutWarnMs)
	for i, bar in bars do
		local upright = i > 2
		bar.BackgroundTransparency = 1 - ConserveMotion.flash(0.95)
		bar.Size = if upright then UDim2.fromScale(0, 1) else UDim2.fromScale(1, 0)
		HudKit.tween(bar, half, {
			Size = if upright then UDim2.fromScale(reach, 1) else UDim2.fromScale(1, reach),
		})
		task.delay(half + Ms.seconds(Timings.warpHoldMs) * 0.5, function()
			HudKit.tween(bar, half, {
				Size = if upright then UDim2.fromScale(0, 1) else UDim2.fromScale(1, 0),
				BackgroundTransparency = 1,
			})
		end)
	end
end

local function step()
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (character and root and root:IsA("BasePart")) then
		return
	end
	local now = os.clock()
	if
		root.AssemblyLinearVelocity.Y < -FAST
		and root.Position.Y < WorldConfig.VOID_Y * WorldConfig.DEEP
		and now - windAt > Ms.seconds(WIND_AGAIN_MS)
	then
		windAt = now
		SfxController.play("RingOutWind")
	end
	local untilTime = character:GetAttribute("RingOutUntil")
	if untilTime ~= shownFor then
		shownFor = untilTime
		if type(untilTime) == "number" and untilTime > workspace:GetServerTimeNow() then
			wipe()
			SfxController.play("WorldLaunch")
		end
	end
end

function RingOutFx.start()
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if running or not playerGui then
		return
	end
	local made = HudKit.screen(playerGui, "ElementalRingOut", 80, false)
	screen = made
	for i, spot in
		{
			{ Vector2.new(0, 0), UDim2.fromScale(0, 0) },
			{ Vector2.new(0, 1), UDim2.fromScale(0, 1) },
			{ Vector2.new(0, 0), UDim2.fromScale(0, 0) },
			{ Vector2.new(1, 0), UDim2.fromScale(1, 0) },
		} :: { { any } }
	do
		local bar = HudKit.frame(made, "Edge" .. i, spot[2], UDim2.new(), Palette.TEXT, 1)
		bar.AnchorPoint = spot[1]
		table.insert(bars, bar)
	end
	running = RunService.Heartbeat:Connect(step)
end

function RingOutFx.stop()
	if running then
		running:Disconnect()
		running = nil
	end
	if screen then
		screen:Destroy()
		screen = nil
	end
	table.clear(bars)
end

return RingOutFx
