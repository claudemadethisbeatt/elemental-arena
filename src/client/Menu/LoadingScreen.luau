--!strict
--[[
	What is on the screen while the valley is being made: the game's mark and one honest line about what is still missing.
	It goes when the world stands, all of it has been downloaded and the save has been read, or after Timings.loadingMostMs whatever happens, so a slow
	service can never keep a player out.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudKit = require("../Hud/HudKit")
local Icons = require("../Hud/Icons")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Palette = require("../Hud/Palette")
local Profile = require("../Profile")
local Timings = require(ReplicatedStorage.Shared.Config.Timings)

local LoadingScreen = {}

-- Yields until it is gone. Without a PlayerGui it returns at once.
function LoadingScreen.run()
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return
	end
	local screen = HudKit.screen(playerGui, "ElementalLoading", 100, false)
	local group = Instance.new("CanvasGroup")
	group.Name = "Sheet"
	group.Size = UDim2.fromScale(1, 1)
	group.BackgroundColor3 = Palette.INK
	group.BorderSizePixel = 0
	group.Parent = screen
	Icons.lockup(group, UDim2.fromScale(0.5, 0.46), 420)
	local bar = HudKit.bar(
		group,
		"Progress",
		UDim2.new(0.5, -110, 0.5, 118),
		UDim2.fromOffset(220, 3),
		Palette.FLAME,
		Palette.GOLD
	)
	bar.trail.Visible = false
	bar.set(0)
	local note = HudKit.label(
		group,
		"Note",
		"",
		13,
		Palette.MUTED,
		UDim2.new(0.5, -160, 0.5, 130),
		UDim2.fromOffset(320, 20),
		Enum.TextXAlignment.Center
	)
	local startedAt = os.clock()
	local shown = 0
	while true do
		local raised = workspace:GetAttribute("WorldReady") ~= nil
		local world = raised and game:IsLoaded()
		local saved = Profile.get() ~= nil
		note.Text = if not raised
			then "Raising the valley"
			elseif not world then "Bringing you the valley"
			elseif not saved then "Reading your save"
			else ""
		local goal = (if world then 0.7 else 0.35) + (if saved then 0.3 else 0)
		shown += (goal - shown) * 0.2
		bar.set(shown)
		if (world and saved) or os.clock() - startedAt > Ms.seconds(Timings.loadingMostMs) then
			break
		end
		task.wait(0.05)
	end
	bar.set(1)
	HudKit.tween(group, Ms.seconds(Timings.loadingFadeMs), { GroupTransparency = 1 })
	task.wait(Ms.seconds(Timings.loadingFadeMs))
	screen:Destroy()
end

return LoadingScreen
