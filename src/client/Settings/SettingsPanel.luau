--!strict
--[[
	The settings sheet, drawn from Config/Settings: a page per group, one for the key bindings, one for the HUD's
	arrangement and one for the lessons (Config/Lessons), all of them or any one, as often as wanted. Every change takes effect at once and saves itself (Settings/SettingsStore). "Reset to defaults" asks
	for a second press, because it takes the bindings and the layout with it. The arrows of a choice pass over an option that
	is behind a gate: the highest graphics preset has a row of its own and three sheets to answer (Settings/GateSheet).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local ClassVoice = require("../Audio/ClassVoice")
local CombatLock = require(ReplicatedStorage.Shared.CombatLock)
local GateSheet = require("./GateSheet")
local Graphics = require("../World/Graphics")
local HudKit = require("../Hud/HudKit")
local Input = require("../Input")
local InputConfig = require(ReplicatedStorage.Shared.Config.Input)
local Lessons = require(ReplicatedStorage.Shared.Config.Lessons)
local Ms = require(ReplicatedStorage.Shared.Ms)
local Palette = require("../Hud/Palette")
local Panel = require("../Hud/Panel")
local Profile = require("../Profile")
local QualityGate = require(ReplicatedStorage.Shared.QualityGate)
local QualityPresets = require(ReplicatedStorage.Shared.World.QualityPresets)
local Settings = require(ReplicatedStorage.Shared.Config.Settings)
local SettingsStore = require("./SettingsStore")
local SfxController = require("../Audio/SfxController")
local ShowcaseStrip = require("./ShowcaseStrip")
local SlotModel = require("../Hud/SlotModel")
local Timings = require(ReplicatedStorage.Shared.Config.Timings)
local VoicePool = require("../Audio/VoicePool")

export type Options = {
	-- what an action is bound to now, as its key plate shows it
	keyOf: (action: string) -> string,
	editLayout: () -> (),
	resetLayout: () -> (),
	touch: boolean,
	-- begin the lessons (client Tutorial/Tutorial): all of them from this one on, or it alone
	learn: (from: number, only: boolean) -> (),
}

local PAPER = Palette.PAPER

local SettingsPanel = {}

local SIZE = Vector2.new(680, 470)
local ROW = 42
-- What the sound page can be tried with: the cue, in the voice of the class being played (Audio/ClassVoice).
local TRIES = { { "HIT", "HitConfirm" }, { "DASH", "DashBurst" }, { "ULT", "AwakeningActivate" } }
local CONFIRM_MS = 3000

local function page(body: Frame, name: string): ScrollingFrame
	local made = Instance.new("ScrollingFrame")
	made.Name = name
	made.Position = UDim2.fromOffset(150, 0)
	made.Size = UDim2.new(1, -150, 1, -40)
	made.BackgroundTransparency = 1
	made.BorderSizePixel = 0
	made.ScrollBarThickness = 3
	made.ScrollBarImageColor3 = PAPER.EMBER
	made.CanvasSize = UDim2.new()
	made.AutomaticCanvasSize = Enum.AutomaticSize.Y
	made.Visible = false
	made.Parent = body
	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, 4)
	list.Parent = made
	return made
end

local function row(parent: Instance, order: number, title: string, hint: string?): Frame
	local made = HudKit.cell(parent, title, UDim2.new(), UDim2.new(1, -10, 0, ROW))
	made.LayoutOrder = order
	HudKit.label(
		made,
		"Title",
		title,
		14,
		PAPER.TEXT,
		UDim2.fromOffset(12, if hint then 4 else 0),
		UDim2.new(0.5, 0, if hint then 0 else 1, if hint then 20 else 0)
	)
	if hint then
		HudKit.label(
			made,
			"Hint",
			hint,
			11,
			PAPER.FAINT,
			UDim2.fromOffset(12, 22),
			UDim2.new(0.6, 0, 0, 14)
		)
	end
	return made
end

-- Each control returns how to show a value it is given.
local function slider(parent: Frame, field: Settings.Field): (any) -> ()
	local min, max, step = field.min :: number, field.max :: number, field.step :: number
	local track = Instance.new("TextButton")
	track.Name = "Track"
	track.AutoButtonColor = false
	track.Text = ""
	track.AnchorPoint = Vector2.new(1, 0.5)
	track.Position = UDim2.new(1, -62, 0.5, 0)
	track.Size = UDim2.fromOffset(190, 26) -- tall enough for a thumb; the line inside is thin
	track.BackgroundTransparency = 1
	track.Parent = parent
	local line =
		HudKit.frame(track, "Line", UDim2.fromScale(0, 0.5), UDim2.new(1, 0, 0, 4), PAPER.TRACK, 0)
	line.AnchorPoint = Vector2.new(0, 0.5)
	HudKit.corner(line, 2)
	local fill =
		HudKit.frame(line, "Fill", UDim2.new(), UDim2.fromScale(0, 1), Color3.new(1, 1, 1), 0)
	HudKit.corner(fill, 2)
	HudKit.gradient(fill, PAPER.CRIMSON, Palette.EMBER, 0)
	local knob =
		HudKit.frame(line, "Knob", UDim2.fromScale(0, 0.5), UDim2.fromOffset(10, 10), PAPER.TEXT, 0)
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.Rotation = 45
	local value = HudKit.label(
		parent,
		"Value",
		"",
		14,
		PAPER.EMBER,
		UDim2.new(1, -54, 0, 0),
		UDim2.new(0, 44, 1, 0),
		Enum.TextXAlignment.Right,
		HudKit.STRONG
	)
	local dragging = false
	local function take(x: number)
		local share =
			math.clamp((x - line.AbsolutePosition.X) / math.max(1, line.AbsoluteSize.X), 0, 1)
		SettingsStore.set(field.key, min + math.round(share * (max - min) / step) * step)
	end
	track.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragging = true
			take(input.Position.X)
		end
	end)
	local moved = UserInputService.InputChanged:Connect(function(input)
		if
			dragging
			and (
				input.UserInputType == Enum.UserInputType.MouseMovement
				or input.UserInputType == Enum.UserInputType.Touch
			)
		then
			take(input.Position.X)
		end
	end)
	local ended = UserInputService.InputEnded:Connect(function(input)
		if
			dragging
			and (
				input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
			)
		then
			dragging = false
			SfxController.play("UiClick")
		end
	end)
	track.Destroying:Once(function()
		moved:Disconnect()
		ended:Disconnect()
	end)
	return function(now)
		local share = (now - min) / (max - min)
		fill.Size = UDim2.fromScale(share, 1)
		knob.Position = UDim2.fromScale(share, 0.5)
		value.Text = string.format("%d%s", now, field.unit or "")
	end
end

local function toggle(parent: Frame, field: Settings.Field): (any) -> ()
	local button
	button = HudKit.button(
		parent,
		"Toggle",
		"",
		UDim2.new(1, -78, 0.5, -13),
		UDim2.fromOffset(68, 26),
		function()
			SfxController.play("UiClick")
			SettingsStore.set(field.key, not SettingsStore.get(field.key))
		end,
		"plain"
	)
	return function(now)
		button.Text = if now then "ON" else "OFF"
		button.TextColor3 = if now then PAPER.EMBER else PAPER.FAINT
	end
end

local function choice(parent: Frame, field: Settings.Field): (any) -> ()
	local options: { string } = {}
	for _, option in field.options :: { string } do
		if option ~= field.gated then
			table.insert(options, option)
		end
	end
	local text = HudKit.label(
		parent,
		"Choice",
		"",
		14,
		PAPER.EMBER,
		UDim2.new(1, -204, 0, 0),
		UDim2.new(0, 160, 1, 0),
		Enum.TextXAlignment.Center,
		HudKit.STRONG
	)
	local lastAt = -math.huge
	-- a graphics preset swaps budgets all over the world: not many times a second
	local gap = if field.key == "graphics"
		then Timings.presetDebounceMs
		else Timings.buttonDebounceMs
	local function move(by: number)
		if os.clock() - lastAt < Ms.seconds(gap) then
			return
		end
		lastAt = os.clock()
		-- from the gated option, which comes after all of these, one step back is the last of them
		local at = table.find(options, SettingsStore.get(field.key))
			or (if by < 0 then #options + 1 else #options)
		SfxController.play("UiClick")
		SettingsStore.set(field.key, options[(at - 1 + by) % #options + 1])
	end
	HudKit.button(
		parent,
		"Less",
		"<",
		UDim2.new(1, -236, 0.5, -13),
		UDim2.fromOffset(28, 26),
		function()
			move(-1)
		end,
		"plain"
	)
	HudKit.button(
		parent,
		"More",
		">",
		UDim2.new(1, -40, 0.5, -13),
		UDim2.fromOffset(28, 26),
		function()
			move(1)
		end,
		"plain"
	)
	return function(now)
		text.Text = now
	end
end

-- Under the presets: the one that is not reached by its arrows. Returns how to show the preset in use.
local function showcase(parent: Instance, order: number, gate: GateSheet.Sheet): (any) -> ()
	local able = Graphics.supportsShowcase()
	local line = row(
		parent,
		order,
		QualityPresets.SHOWCASE,
		if able
			then "Extreme showcase for dedicated desktop GPUs"
			else "A desktop showcase: this device plays better without it"
	)
	local button = HudKit.button(
		line,
		"Showcase",
		"",
		UDim2.new(1, -158, 0.5, -13),
		UDim2.fromOffset(148, 26),
		function()
			SfxController.play("UiClick")
			if SettingsStore.get("graphics") == QualityPresets.SHOWCASE then
				SettingsStore.set("graphics", ShowcaseStrip.back())
			else
				gate.open()
			end
		end,
		"plain"
	)
	button.Visible = able
	return function(now)
		button.Text = if now == QualityPresets.SHOWCASE then "Leave 100%" else QualityGate.TRIGGER
	end
end

-- Under the sliders: three sounds of this player's own class to set them by, and whether every sound is loaded yet.
local function tryOut(parent: Instance)
	local line = row(parent, 900, "Try it", "")
	local state = line:FindFirstChild("Hint") :: TextLabel
	for i, try in TRIES do
		HudKit.button(
			line,
			"Test" .. try[1],
			try[1],
			UDim2.new(1, -8 - (#TRIES - i + 1) * 76, 0.5, -15),
			UDim2.fromOffset(70, 30),
			function()
				local character = Players.LocalPlayer.Character
				if
					character and not CombatLock.isPeaceful(character, workspace:GetServerTimeNow())
				then
					SfxController.play("UiDenied") -- in a fight one listens to the fight
					return
				end
				local classId = Players.LocalPlayer:GetAttribute("ClassId")
				local own = if type(classId) == "string" then classId else nil
				-- one at a time: a second press starts it again
				SfxController.play(ClassVoice.of(own, try[2]), nil, { channel = "try" })
			end,
			"plain"
		).TextSize =
			12
	end
	VoicePool.onChanged(function(now)
		state.Text = if now.done
			then "Audio ready"
			elseif now.all > 0 then string.format(
				"Loading sounds, %d of %d",
				now.ready,
				now.all
			)
			else "Sounds load as they are heard"
		state.TextColor3 = if now.done then PAPER.FAINT else PAPER.EMBER
	end)
end

-- The panel, and how to turn it to one of its pages ("Audio" has a button of its own on the rail).
function SettingsPanel.build(
	screen: ScreenGui,
	options: Options
): (Panel.Panel, (page: string) -> ())
	local gate: GateSheet.Sheet
	local panel = Panel.build(screen, "Settings", "SETTINGS", SIZE, function(open)
		if not open then
			Input.capture(nil)
			gate.close()
		end
	end)
	local body = panel.body
	gate = GateSheet.build(body.Parent :: Instance)
	ShowcaseStrip.build(screen)
	local pages: { [string]: ScrollingFrame } = {}
	local tabs: { [string]: TextButton } = {}
	local names = table.clone(Settings.groups) :: { string }
	if not options.touch then
		table.insert(names, "Controls")
	end
	table.insert(names, "Layout")
	table.insert(names, "Learn")

	local function show(name: string)
		Input.capture(nil)
		for other, sheet in pages do
			sheet.Visible = other == name
			tabs[other].TextColor3 = if other == name then PAPER.EMBER else PAPER.MUTED
		end
	end
	for i, name in names do
		pages[name] = page(body, name)
		tabs[name] = HudKit.button(
			body,
			name .. "Tab",
			string.upper(name),
			UDim2.fromOffset(0, (i - 1) * 38),
			UDim2.fromOffset(134, 32),
			function()
				SfxController.play("UiClick")
				show(name)
			end,
			"plain"
		)
	end

	local shows: { [string]: (any) -> () } = {}
	for i, field in Settings.fields do
		local line = row(pages[field.group], i * 10, field.label, field.hint)
		shows[field.key] = if field.kind == "number"
			then slider(line, field)
			elseif field.kind == "toggle" then toggle(line, field)
			else choice(line, field)
		if field.gated then
			local put, also = shows[field.key], showcase(pages[field.group], i * 10 + 1, gate)
			shows[field.key] = function(now)
				put(now)
				also(now)
			end
		end
	end

	tryOut(pages.Audio)

	-- bindings
	local keyButtons: { [string]: TextButton } = {}
	local waitingFor: string? = nil
	local function showKeys()
		for action, button in keyButtons do
			button.Text = if waitingFor == action then "PRESS A KEY" else options.keyOf(action)
			button.TextColor3 = if waitingFor == action then PAPER.EMBER else PAPER.TEXT
		end
	end
	if pages.Controls then
		for i, entry in InputConfig.labels do
			local line = row(pages.Controls, i, entry.label, nil)
			keyButtons[entry.action] = HudKit.button(
				line,
				"Key",
				"",
				UDim2.new(1, -148, 0.5, -13),
				UDim2.fromOffset(138, 26),
				function()
					SfxController.play("UiClick")
					if waitingFor == entry.action then
						waitingFor = nil
						Input.capture(nil)
						showKeys()
						return
					end
					waitingFor = entry.action
					showKeys()
					Input.capture(function(device, code)
						if code == "Backspace" then
							SettingsStore.bind(entry.action, nil)
						elseif not SettingsStore.bind(entry.action, device .. ":" .. code) then
							SfxController.play("UiDenied")
							return false -- that one belongs to moving or to Roblox: keep listening
						end
						waitingFor = nil
						SfxController.play("UiConfirm")
						showKeys()
						return true
					end)
				end,
				"plain"
			)
		end
		local hint =
			row(pages.Controls, 99, "Backspace while waiting gives an action its own key back", nil)
		hint.BackgroundTransparency = 1
	end

	-- layout
	local edit = row(pages.Layout, 1, "Move the HUD", "Drag widgets, scale and fade them")
	HudKit.button(
		edit,
		"Edit",
		"EDIT",
		UDim2.new(1, -98, 0.5, -13),
		UDim2.fromOffset(88, 26),
		function()
			panel.close()
			options.editLayout()
		end,
		"plain"
	)
	local back = row(pages.Layout, 2, "Put the HUD back", "The arrangement this device starts with")
	HudKit.button(
		back,
		"Back",
		"RESET",
		UDim2.new(1, -98, 0.5, -13),
		UDim2.fromOffset(88, 26),
		function()
			SfxController.play("UiConfirm")
			options.resetLayout()
		end,
		"plain"
	)

	-- lessons
	local function teach(line: Frame, name: string, text: string, from: number, only: boolean)
		HudKit.button(
			line,
			name,
			text,
			UDim2.new(1, -98, 0.5, -13),
			UDim2.fromOffset(88, 26),
			function()
				SfxController.play("UiConfirm")
				panel.close()
				options.learn(from, only)
			end,
			if only then "plain" else "primary"
		)
	end
	local whole =
		row(pages.Learn, 0, "All ten, one after another", "Pass one over or leave at any time")
	teach(whole, "LearnAll", "START", 1, false)
	for i, lesson in Lessons do
		local line = row(pages.Learn, i, i .. "   " .. lesson.title, nil)
		teach(line, "Learn" .. lesson.id, "PRACTISE", i, true)
	end

	-- the foot: whether it is saved, and the way back to how it shipped
	local note = HudKit.label(
		body,
		"Saved",
		"",
		12,
		PAPER.FAINT,
		UDim2.new(0, 0, 1, -28),
		UDim2.new(1, -190, 0, 28)
	)
	local reset
	local armedUntil = 0
	reset = HudKit.button(
		body,
		"Reset",
		"RESET TO DEFAULTS",
		UDim2.new(1, -176, 1, -30),
		UDim2.fromOffset(176, 30),
		function()
			local now = os.clock()
			if now > armedUntil then
				armedUntil = now + Ms.seconds(CONFIRM_MS)
				reset.Text = "PRESS AGAIN"
				reset.TextColor3 = PAPER.CRIMSON
				task.delay(Ms.seconds(CONFIRM_MS), function()
					if os.clock() >= armedUntil and reset.Parent then
						reset.Text = "RESET TO DEFAULTS"
						reset.TextColor3 = PAPER.TEXT
					end
				end)
				return
			end
			armedUntil = 0
			reset.Text = "RESET TO DEFAULTS"
			reset.TextColor3 = PAPER.TEXT
			SettingsStore.reset()
			options.resetLayout()
			SfxController.play("UiConfirm")
		end,
		"plain"
	)
	Profile.onChanged(function(state)
		note.Text = if state.saved
			then "Changes save themselves"
			else "This server cannot save: changes last until you leave"
	end)

	SettingsStore.onChanged(function(values)
		for key, put in shows do
			put(values[key])
		end
		showKeys()
	end)
	show(names[1])
	return panel, show
end

SettingsPanel.keyName = SlotModel.keyName

return SettingsPanel
