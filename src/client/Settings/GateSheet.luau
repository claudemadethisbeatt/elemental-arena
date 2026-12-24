--!strict
--[[
	The three sheets in front of the highest graphics preset (Shared/QualityGate has the steps and the words). It lies over
	the settings sheet and is shut with it. Cancel, on every sheet, leaves the preset as it was. The last answer hands the
	passed gate to SettingsStore.pass, the only way the preset is ever chosen.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudKit = require("../Hud/HudKit")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Palette = require("../Hud/Palette")
local QualityGate = require(ReplicatedStorage.Shared.QualityGate)
local SettingsStore = require("./SettingsStore")
local SfxController = require("../Audio/SfxController")
local ShowcaseStrip = require("./ShowcaseStrip")
local Timings = require(ReplicatedStorage.Shared.Config.Timings)

export type Sheet = { open: () -> (), close: () -> () }

local PAPER = Palette.PAPER
local KEY = "graphics"
local SIZE = Vector2.new(430, 236)

local GateSheet = {}

function GateSheet.build(over: Instance): Sheet
	local gate = QualityGate.new()
	local shownAt = -math.huge

	local veil = HudKit.frame(over, "Gate", UDim2.new(), UDim2.fromScale(1, 1), Palette.INK, 0.45)
	veil.Active = true -- what is under it cannot be pressed
	veil.ZIndex = 20
	veil.Visible = false
	local sheet =
		HudKit.sheet(veil, "GateSheet", UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(SIZE.X, SIZE.Y))
	sheet.AnchorPoint = Vector2.new(0.5, 0.5)
	local title = HudKit.label(
		sheet,
		"GateTitle",
		"",
		26,
		PAPER.TEXT,
		UDim2.fromOffset(24, 16),
		UDim2.new(1, -120, 0, 32),
		nil,
		HudKit.DISPLAY
	)
	local count = HudKit.label(
		sheet,
		"GateCount",
		"",
		12,
		PAPER.FAINT,
		UDim2.new(1, -96, 0, 16),
		UDim2.fromOffset(72, 32),
		Enum.TextXAlignment.Right
	)
	local body = HudKit.label(
		sheet,
		"GateBody",
		"",
		14,
		PAPER.MUTED,
		UDim2.fromOffset(24, 58),
		UDim2.new(1, -48, 0, 108)
	)
	body.TextWrapped = true
	body.TextYAlignment = Enum.TextYAlignment.Top

	local confirm: TextButton
	local function show()
		local step = QualityGate.sheet(gate)
		veil.Visible = step ~= nil
		if step then
			title.Text = step.title
			body.Text = step.body
			confirm.Text = step.confirm
			count.Text = string.format("%d of %d", gate.step, #QualityGate.STEPS)
			shownAt = os.clock()
		end
	end
	local function cancel()
		QualityGate.cancel(gate)
		show()
	end

	HudKit.button(
		sheet,
		"GateCancel",
		QualityGate.CANCEL,
		UDim2.new(0, 24, 1, -52),
		UDim2.fromOffset(120, 36),
		function()
			SfxController.play("UiClick")
			cancel()
		end,
		"plain"
	)
	confirm = HudKit.button(
		sheet,
		"GateConfirm",
		"",
		UDim2.new(1, -184, 1, -52),
		UDim2.fromOffset(160, 36),
		function()
			-- a double click answers one sheet, not two
			if os.clock() - shownAt < Ms.seconds(Timings.presetDebounceMs) then
				return
			end
			local before = SettingsStore.get(KEY)
			if not QualityGate.confirm(gate, gate.step) then
				SfxController.play("UiClick")
				show()
				return
			end
			SfxController.play("UiConfirm")
			if SettingsStore.pass(KEY, gate) then
				ShowcaseStrip.chosen(before)
			end
			show()
		end,
		"primary"
	)
	show()

	return {
		open = function()
			QualityGate.begin(gate)
			show()
		end,
		close = cancel,
	}
end

return GateSheet
