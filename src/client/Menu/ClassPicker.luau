--!strict
--[[
	Choose who to be. The four classes side by side, each a dark figure in its own stance that lights up under the pointer,
	with its crest, its colour and one line about how it fights. New players see it after PLAY and before their first drop;
	later it opens from the HUD as the save slots, where each card also says how far that class has come.

	It only asks (ClassRequest); the server answers with the next profile (Server/ClassService).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local HudKit = require("../Hud/HudKit")
local Icons = require("../Hud/Icons")
local Mannequin = require("../Cosmetics/Mannequin")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Palette = require("../Hud/Palette")
local Profile = require("../Profile")
local Requests = require("../Requests")
local SfxController = require("../Audio/SfxController")
local Timings = require(ReplicatedStorage.Shared.Config.Timings)

export type Options = {
	first: boolean, -- the first choice: no way out but choosing
	-- why a change is not possible now, in words (switching only)
	blocked: (() -> string?)?,
	done: (classId: string?) -> (),
}

local ClassPicker = {}

local ORDER = { "InfernoBrawler", "VoltHerald", "RimeWarden", "DawnTemplar" }
local CARD = Vector2.new(272, 500)
local GAP = 16
ClassPicker.ORDER = table.freeze(ORDER)

local open: (() -> ())? = nil

function ClassPicker.isOpen(): boolean
	return open ~= nil
end

function ClassPicker.close()
	if open then
		open()
	end
end

function ClassPicker.open(playerGui: Instance, options: Options)
	ClassPicker.close()
	local screen = HudKit.screen(playerGui, "ElementalClassPicker", 60, false)
	local sheet = Instance.new("CanvasGroup")
	sheet.Name = "Sheet"
	sheet.Size = UDim2.fromScale(1, 1)
	sheet.BackgroundColor3 = Palette.INK
	sheet.BackgroundTransparency = 0.06
	sheet.BorderSizePixel = 0
	sheet.GroupTransparency = 1
	sheet.Active = true
	sheet.Parent = screen
	local stage = HudKit.frame(
		sheet,
		"Stage",
		UDim2.fromScale(0.5, 0.5),
		UDim2.fromOffset(CARD.X * 4 + GAP * 3, 640)
	)
	stage.AnchorPoint = Vector2.new(0.5, 0.5)
	local scale = HudKit.scale(stage)
	HudKit.label(
		stage,
		"Heading",
		if options.first then "CHOOSE YOUR ELEMENT" else "YOUR FIGHTERS",
		38,
		Palette.TEXT,
		UDim2.fromOffset(0, 0),
		UDim2.new(1, 0, 0, 44),
		Enum.TextXAlignment.Center,
		HudKit.DISPLAY
	)
	local line = HudKit.label(
		stage,
		"Line",
		if options.first
			then "Each has its own level, looks and layout. You can change later, whenever you are out of a fight."
			else "Every class keeps its own level, looks and layout.",
		14,
		Palette.MUTED,
		UDim2.fromOffset(0, 46),
		UDim2.new(1, 0, 0, 20),
		Enum.TextXAlignment.Center
	)

	local figures: { Mannequin.Mannequin } = {}
	local connections: { RBXScriptConnection } = {}
	local chosen = false
	local state = Profile.get()

	local function close(classId: string?)
		if open == nil then
			return
		end
		open = nil
		for _, connection in connections do
			connection:Disconnect()
		end
		for _, figure in figures do
			figure.destroy()
		end
		HudKit.tween(sheet, Ms.seconds(Timings.panelCloseMs), { GroupTransparency = 1 })
		task.delay(Ms.seconds(Timings.panelCloseMs), function()
			screen:Destroy()
		end)
		options.done(classId)
	end
	open = function()
		close(nil)
	end

	local function pick(classId: string)
		if chosen then
			return
		end
		local why = if options.blocked then options.blocked() else nil
		if why then
			line.Text = why
			line.TextColor3 = Palette.EMBER
			SfxController.play("UiDenied")
			return
		end
		chosen = true
		Requests.fire("ClassRequest", { classId = classId })
		SfxController.play("UiConfirm")
		close(classId)
	end

	for i, classId in ORDER do
		local class = Classes[classId]
		local accent = Palette.accent(classId)
		local card = HudKit.plate(
			stage,
			"Card_" .. classId,
			UDim2.fromOffset((i - 1) * (CARD.X + GAP), 84),
			UDim2.fromOffset(CARD.X, CARD.Y)
		)
		card.ClipsDescendants = true
		-- the class's light, low behind the figure
		local light = HudKit.frame(
			card,
			"Light",
			UDim2.fromScale(0, 0.28),
			UDim2.fromScale(1, 0.42),
			accent.glow,
			0
		)
		local fade = HudKit.gradient(light, accent.glow, accent.deep, 90)
		fade.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.75, 0.72),
			NumberSequenceKeypoint.new(1, 1),
		})
		local slot = if state and state.slots then state.slots[classId] else nil
		local window =
			HudKit.frame(card, "Window", UDim2.fromOffset(0, 40), UDim2.new(1, 0, 0, 300))
		local figure = Mannequin.build(window, classId, Cosmetics.default("look", classId))
		-- each in the sash of its own level
		figure.wear(Cosmetics.default("look", classId), { level = if slot then slot.level else 1 })
		figure.silhouette(true)
		table.insert(figures, figure)
		Icons.crest(card, classId, UDim2.fromOffset(16, 16), 34)
		if state and state.chosen then
			HudKit.label(
				card,
				"Level",
				"LV " .. (if slot then slot.level else 1), -- one never played is at its beginning
				16,
				Palette.GOLD,
				UDim2.new(1, -116, 0, 20),
				UDim2.fromOffset(100, 22),
				Enum.TextXAlignment.Right,
				HudKit.DISPLAY
			)
		end
		HudKit.label(
			card,
			"Name",
			string.upper(class.name),
			26,
			Palette.TEXT,
			UDim2.fromOffset(16, 340),
			UDim2.new(1, -32, 0, 32),
			nil,
			HudKit.DISPLAY
		)
		local rule = HudKit.frame(
			card,
			"Rule",
			UDim2.fromOffset(16, 374),
			UDim2.fromOffset(40, 2),
			accent.glow,
			0
		)
		local blurb = HudKit.label(
			card,
			"Blurb",
			class.blurb,
			14,
			Palette.MUTED,
			UDim2.fromOffset(16, 384),
			UDim2.new(1, -32, 0, 40)
		)
		blurb.TextWrapped = true
		blurb.TextYAlignment = Enum.TextYAlignment.Top
		HudKit.label(
			card,
			"Kit",
			table.concat(class.abilities, "   "),
			11,
			Palette.FAINT,
			UDim2.fromOffset(16, 428),
			UDim2.new(1, -32, 0, 16)
		)
		local current = state ~= nil and state.chosen == true and state.classId == classId
		local button = HudKit.button(
			card,
			"Pick",
			if current then "PLAYING" else "PLAY AS " .. string.upper(class.element),
			UDim2.new(0, 16, 1, -48),
			UDim2.new(1, -32, 0, 34),
			function()
				if current then
					close(nil)
				else
					pick(classId)
				end
			end
		)
		button.TextColor3 = accent.core
		local function lit(on: boolean)
			figure.silhouette(not on)
			HudKit.tween(rule, Ms.seconds(Timings.panelOpenMs), {
				Size = UDim2.fromOffset(if on then CARD.X - 32 else 40, 2),
			})
		end
		if current then
			lit(true)
		end
		table.insert(
			connections,
			card.MouseEnter:Connect(function()
				lit(true)
				SfxController.play("UiHover")
			end)
		)
		table.insert(
			connections,
			card.MouseLeave:Connect(function()
				lit(current)
			end)
		)
	end
	if not options.first then
		local back = HudKit.button(
			stage,
			"Back",
			"CLOSE",
			UDim2.new(1, -80, 0, 6),
			UDim2.fromOffset(80, 30),
			function()
				close(nil)
			end
		)
		back.TextSize = 12
	end

	local function fit()
		local camera = workspace.CurrentCamera
		local size = if camera then camera.ViewportSize else Vector2.new(1280, 720)
		scale.Scale = math.clamp(
			math.min((size.X - 24) / (CARD.X * 4 + GAP * 3), (size.Y - 24) / 640),
			0.4,
			1.3
		)
	end
	fit()
	local camera = workspace.CurrentCamera
	if camera then
		table.insert(connections, camera:GetPropertyChangedSignal("ViewportSize"):Connect(fit))
	end
	table.insert(
		connections,
		RunService.RenderStepped:Connect(function(dt)
			for _, figure in figures do
				figure.step(dt)
			end
		end)
	)
	HudKit.tween(sheet, Ms.seconds(Timings.panelOpenMs), { GroupTransparency = 0 })
end

return ClassPicker
