--!strict
--[[
	The way back from the highest graphics preset, one press away and never pressed for the player. A small white strip at
	the edge of the screen:

	  just chosen   "Keep it?", for the length of the trial (QualityPresets.TRIAL_SECONDS); left alone, the choice stands
	  stalling      when frames have been very slow for some seconds, with the number; it goes away by itself
	  frozen        the one time the game goes back by itself: the client drew next to nothing in the whole trial, so
	                nobody could have pressed anything (World/Graphics decides)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Graphics = require("../World/Graphics")
local HudKit = require("../Hud/HudKit")
local Palette = require("../Hud/Palette")
local QualityPresets = require(ReplicatedStorage.Shared.World.QualityPresets)
local SettingsStore = require("./SettingsStore")
local SfxController = require("../Audio/SfxController")

local PAPER = Palette.PAPER
local KEY = "graphics"
local SIZE = Vector2.new(330, 104)

local ShowcaseStrip = {}

local strip: Frame? = nil
local title: TextLabel
local note: TextLabel
local keep: TextButton
local revert: TextButton
local back = QualityPresets.DEFAULT -- where the way back leads
local turn = 0

local function hide()
	turn += 1
	if strip then
		strip.Visible = false
	end
end

local function show(heading: string, line: string, asks: boolean)
	if not strip then
		return
	end
	turn += 1
	local mine = turn
	title.Text = heading
	note.Text = line
	keep.Text = if asks then "KEEP" else "OK"
	revert.Visible = asks
	revert.Text = "BACK TO " .. string.upper(back)
	strip.Visible = true
	task.delay(QualityPresets.TRIAL_SECONDS, function()
		if turn == mine then
			hide()
		end
	end)
end

function ShowcaseStrip.build(screen: ScreenGui)
	local made = HudKit.sheet(
		screen,
		"ShowcaseStrip",
		UDim2.new(1, -16, 0.6, 0),
		UDim2.fromOffset(SIZE.X, SIZE.Y)
	)
	made.AnchorPoint = Vector2.new(1, 0.5)
	made.Active = true
	made.Visible = false
	strip = made
	title = HudKit.label(
		made,
		"StripTitle",
		"",
		14,
		PAPER.TEXT,
		UDim2.fromOffset(16, 10),
		UDim2.new(1, -32, 0, 20),
		nil,
		HudKit.STRONG
	)
	note = HudKit.label(
		made,
		"StripNote",
		"",
		12,
		PAPER.MUTED,
		UDim2.fromOffset(16, 32),
		UDim2.new(1, -32, 0, 16)
	)
	revert = HudKit.button(
		made,
		"StripRevert",
		"",
		UDim2.new(0, 16, 1, -44),
		UDim2.fromOffset(170, 32),
		function()
			SfxController.play("UiConfirm")
			SettingsStore.set(KEY, back)
			hide()
		end,
		"plain"
	)
	keep = HudKit.button(
		made,
		"StripKeep",
		"KEEP",
		UDim2.new(1, -126, 1, -44),
		UDim2.fromOffset(110, 32),
		function()
			SfxController.play("UiClick")
			hide()
		end,
		"primary"
	)
	Graphics.onTrouble(function(kind, fps)
		if kind == "frozen" then
			SettingsStore.set(KEY, back)
			show("Back to " .. back, "This computer could not draw the highest preset", false)
		else
			show(QualityPresets.SHOWCASE .. " is slow here", fps .. " frames a second", true)
		end
	end)
	SettingsStore.onChanged(function(values)
		-- left in the settings: there is nothing to ask any more
		if values[KEY] ~= QualityPresets.SHOWCASE and revert.Visible then
			hide()
		end
	end)
end

-- The showcase was chosen a moment ago, from the preset `before`.
function ShowcaseStrip.chosen(before: string)
	back = if before == QualityPresets.SHOWCASE then QualityPresets.DEFAULT else before
	show("Keep “" .. QualityPresets.SHOWCASE .. "”?", "Leave it alone and it stays", true)
end

-- The preset the way back leads to.
function ShowcaseStrip.back(): string
	return back
end

return ShowcaseStrip
