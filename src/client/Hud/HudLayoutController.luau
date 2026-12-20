--!strict
--[[
	Phase 01 Responsive Combat HUD + Phase 02 Layout Editor UI (strictly client presentation).
	Does NOT modify PR #18 HudController.luau / HudModel.luau, src/shared/, src/server/, or Yosuel's
	G ult logic. Reads replicated character attributes safely with "--", 0, and LOCKED fallbacks.

	Widgets match Yosuel's Inferno Brawler reference HUD:
	  - HealthHeader   : top-right Inferno Brawler HP/state header
	  - AbilityStack   : vertical [1] Ignition Fist, [2] Crimson Rush, [3] Infernal Roar, [G] Inferno Awakening
	  - AwakeningMeter : bottom-center Awakening bar with numeric readout & threshold tick
	  - Action Buttons : LightAttack, Block, Dash, Jump (legitimate actions only; zero macros/auto-combos)

	Layout Editor drawer (toggle button "LAYOUT"):
	  - Select & drag any widget with safe screen-boundary clamping (HudLayoutModel.clampToScreen)
	  - Scale (- / +), Opacity (- / +), 7-preset switcher, Reset Selected, Reset All
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local HudLayoutModel = require("./HudLayoutModel")
local HudModel = require("./HudModel")
local HudPolishModel = require("./HudPolishModel")

type AbilitySlotRef = {
	key: string,
	name: string,
	wipe: Frame,
	timer: TextLabel,
	stroke: UIStroke,
	readyAt: number,
	duration: number,
}

type WidgetRef = {
	id: HudLayoutModel.WidgetId,
	frame: Frame,
	scale: UIScale,
	canvasGroup: CanvasGroup?,
	dragOverlay: TextButton?,
	outline: UIStroke?,
}

local COLOR_BG = Color3.fromHex("#130E10")
local COLOR_BG_ALT = Color3.fromHex("#1F1618")
local COLOR_EMBER = Color3.fromHex("#FF6A1A")
local COLOR_GOLD = Color3.fromHex("#FFB627")
local COLOR_CRIMSON = Color3.fromHex("#D7263D")
local COLOR_TEXT = Color3.fromHex("#F8FAFC")
local COLOR_MUTED = Color3.fromHex("#CBD5E1")
local COLOR_TRACK = Color3.fromHex("#251D20")
local COLOR_BORDER = Color3.fromHex("#64748B")
local COLOR_WIPE = Color3.fromHex("#090607")

local ABILITY_DEFS = {
	{ key = "1", name = "Ignition Fist", attr = "Ability1ReadyAt", defaultCd = 6.0 },
	{ key = "2", name = "Crimson Rush", attr = "Ability2ReadyAt", defaultCd = 7.0 },
	{ key = "3", name = "Infernal Roar", attr = "Ability3ReadyAt", defaultCd = 9.0 },
	{ key = "G", name = "Inferno Awakening", attr = "UltimateReadyAt", defaultCd = 45.0 },
}

local HudLayoutController = {}

local started = false
local editMode = false
local selectedId: HudLayoutModel.WidgetId = "HealthHeader"
local layoutState: HudLayoutModel.LayoutState = HudLayoutModel.new("Standard")
local drainState = HudPolishModel.newDrain(0)
local wasHpAvailable = false

local screenGui: ScreenGui? = nil
local editorDrawer: Frame? = nil
local editorTitle: TextLabel? = nil
local scaleReadout: TextLabel? = nil
local opacityReadout: TextLabel? = nil
local presetButtons: { [string]: TextButton } = {}
local widgetRefs: { [string]: WidgetRef } = {}
local abilitySlots: { [string]: AbilitySlotRef } = {}

local hpLabel: TextLabel? = nil
local stateLabel: TextLabel? = nil
local hpFill: Frame? = nil
local hpDrain: Frame? = nil
local awakeningFill: Frame? = nil
local awakeningText: TextLabel? = nil

local connections: { RBXScriptConnection } = {}
local dragActiveId: HudLayoutModel.WidgetId? = nil
local dragStartMouse = Vector2.zero
local dragStartPos = Vector2.zero

local function getViewport(): (number, number)
	local cam = workspace.CurrentCamera
	if cam then
		return math.max(1, cam.ViewportSize.X), math.max(1, cam.ViewportSize.Y)
	end
	return 1920, 1080
end

local function makeStroke(
	parent: Instance,
	color: Color3,
	thickness: number,
	transp: number
): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.Transparency = transp
	s.Parent = parent
	return s
end

local function applyWidgetTransform(id: string)
	local ref = widgetRefs[id]
	local w = layoutState.widgets[id]
	if not ref or not w then
		return
	end
	local vw, vh = getViewport()
	local clamped = HudLayoutModel.clampToScreen(w, vw, vh)
	layoutState.widgets[id] = clamped

	ref.frame.AnchorPoint = Vector2.new(clamped.anchorX, clamped.anchorY)
	ref.frame.Position = UDim2.fromScale(clamped.posX, clamped.posY)
	ref.frame.Size = UDim2.fromOffset(clamped.width, clamped.height)
	ref.frame.Visible = if editMode then true else clamped.visible
	ref.scale.Scale = clamped.scale

	if ref.canvasGroup then
		ref.canvasGroup.GroupTransparency = math.clamp(1 - clamped.opacity, 0, 0.75)
	end
	if ref.dragOverlay then
		ref.dragOverlay.Visible = editMode
	end
	if ref.outline then
		ref.outline.Enabled = editMode
		if selectedId == id then
			ref.outline.Color = COLOR_GOLD
			ref.outline.Thickness = 2.4
		else
			ref.outline.Color = COLOR_EMBER
			ref.outline.Thickness = 1.2
		end
	end
end

local function refreshEditorReadouts()
	if editorTitle then
		editorTitle.Text = string.format("LAYOUT: %s (%s)", layoutState.preset, selectedId)
	end
	local w = layoutState.widgets[selectedId]
	if w then
		if scaleReadout then
			scaleReadout.Text = string.format("SCALE  %.2fx", w.scale)
		end
		if opacityReadout then
			opacityReadout.Text = string.format("OPACITY  %d%%", math.floor(w.opacity * 100 + 0.5))
		end
	end
	for presetName, btn in presetButtons do
		local active = (presetName == layoutState.preset)
		btn.BackgroundColor3 = if active then COLOR_EMBER else COLOR_BG_ALT
		btn.TextColor3 = if active then COLOR_BG else COLOR_TEXT
	end
end

local function refreshAllWidgets()
	for _, id in HudLayoutModel.WIDGET_IDS do
		applyWidgetTransform(id)
	end
	refreshEditorReadouts()
end

local function registerWidget(parent: Instance, id: HudLayoutModel.WidgetId): (Frame, CanvasGroup)
	local w = layoutState.widgets[id]
	local root = Instance.new("Frame")
	root.Name = "Widget_" .. id
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromOffset(w.width, w.height)
	root.Parent = parent

	local scale = Instance.new("UIScale")
	scale.Scale = w.scale
	scale.Parent = root

	local cg = Instance.new("CanvasGroup")
	cg.Name = "Content"
	cg.Size = UDim2.fromScale(1, 1)
	cg.BackgroundTransparency = 1
	cg.Parent = root

	local outline = makeStroke(root, COLOR_EMBER, 1.5, 0.1)
	outline.Enabled = false

	local dragBtn = Instance.new("TextButton")
	dragBtn.Name = "DragHandle"
	dragBtn.Size = UDim2.fromScale(1, 1)
	dragBtn.BackgroundColor3 = COLOR_GOLD
	dragBtn.BackgroundTransparency = 0.88
	dragBtn.Text = id
	dragBtn.Font = Enum.Font.RobotoMono
	dragBtn.TextSize = 11
	dragBtn.TextColor3 = COLOR_TEXT
	dragBtn.AutoButtonColor = false
	dragBtn.Visible = false
	dragBtn.ZIndex = 20
	dragBtn.Parent = root

	dragBtn.InputBegan:Connect(function(input)
		if
			not editMode
			or (
				input.UserInputType ~= Enum.UserInputType.MouseButton1
				and input.UserInputType ~= Enum.UserInputType.Touch
			)
		then
			return
		end
		selectedId = id
		dragActiveId = id
		dragStartMouse = Vector2.new(input.Position.X, input.Position.Y)
		local current = layoutState.widgets[id]
		dragStartPos = Vector2.new(current.posX, current.posY)
		refreshAllWidgets()
	end)

	widgetRefs[id] = {
		id = id,
		frame = root,
		scale = scale,
		canvasGroup = cg,
		dragOverlay = dragBtn,
		outline = outline,
	}
	return root, cg
end

local function buildHealthHeader(parent: Instance)
	local _, cg = registerWidget(parent, "HealthHeader")
	local card = Instance.new("Frame")
	card.Size = UDim2.fromScale(1, 1)
	card.BackgroundColor3 = COLOR_BG
	card.BackgroundTransparency = 0.08
	card.Parent = cg
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 8)
	makeStroke(card, COLOR_EMBER, 1.4, 0.25)

	local tag = Instance.new("TextLabel")
	tag.Position = UDim2.fromOffset(10, 6)
	tag.Size = UDim2.fromOffset(148, 16)
	tag.BackgroundTransparency = 1
	tag.TextXAlignment = Enum.TextXAlignment.Left
	tag.Font = Enum.Font.RobotoMono
	tag.TextSize = 11
	tag.TextColor3 = COLOR_GOLD
	tag.Text = "INFERNO BRAWLER"
	tag.Parent = card

	local st = Instance.new("TextLabel")
	st.Position = UDim2.fromOffset(158, 6)
	st.Size = UDim2.fromOffset(112, 16)
	st.BackgroundTransparency = 1
	st.TextXAlignment = Enum.TextXAlignment.Right
	st.Font = Enum.Font.RobotoMono
	st.TextSize = 11
	st.TextColor3 = COLOR_MUTED
	st.Text = "[?] --"
	st.Parent = card
	stateLabel = st

	local hpText = Instance.new("TextLabel")
	hpText.Position = UDim2.fromOffset(10, 24)
	hpText.Size = UDim2.fromOffset(260, 16)
	hpText.BackgroundTransparency = 1
	hpText.TextXAlignment = Enum.TextXAlignment.Right
	hpText.Font = Enum.Font.RobotoMono
	hpText.TextSize = 12
	hpText.TextColor3 = COLOR_TEXT
	hpText.Text = "HP  -- / --"
	hpText.Parent = card
	hpLabel = hpText

	local track = Instance.new("Frame")
	track.Position = UDim2.fromOffset(10, 44)
	track.Size = UDim2.fromOffset(260, 14)
	track.BackgroundColor3 = COLOR_TRACK
	track.Parent = card
	Instance.new("UICorner", track).CornerRadius = UDim.new(0, 4)
	makeStroke(track, COLOR_BORDER, 1, 0.35)

	local drain = Instance.new("Frame")
	drain.Size = UDim2.fromScale(0, 1)
	drain.BackgroundColor3 = COLOR_GOLD
	drain.BackgroundTransparency = 0.2
	drain.BorderSizePixel = 0
	drain.ZIndex = 1
	drain.Parent = track
	Instance.new("UICorner", drain).CornerRadius = UDim.new(0, 4)
	hpDrain = drain

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = COLOR_CRIMSON
	fill.BorderSizePixel = 0
	fill.ZIndex = 2
	fill.Parent = track
	Instance.new("UICorner", fill).CornerRadius = UDim.new(0, 4)
	hpFill = fill
end

local function buildAbilityStack(parent: Instance)
	local _, cg = registerWidget(parent, "AbilityStack")
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Vertical
	list.Padding = UDim.new(0, 6)
	list.Parent = cg

	for _, def in ABILITY_DEFS do
		local slot = Instance.new("Frame")
		slot.Name = "Slot_" .. def.key
		slot.Size = UDim2.fromOffset(156, 48)
		slot.BackgroundColor3 = COLOR_BG
		slot.BackgroundTransparency = 0.08
		slot.ClipsDescendants = true
		slot.Parent = cg
		Instance.new("UICorner", slot).CornerRadius = UDim.new(0, 7)

		local stroke = makeStroke(
			slot,
			if def.key == "G" then COLOR_GOLD else COLOR_EMBER,
			if def.key == "G" then 1.6 else 1.2,
			0.3
		)

		local wipe = Instance.new("Frame")
		wipe.AnchorPoint = Vector2.new(0, 1)
		wipe.Position = UDim2.fromScale(0, 1)
		wipe.Size = UDim2.fromScale(1, 0)
		wipe.BackgroundColor3 = COLOR_WIPE
		wipe.BackgroundTransparency = 0.24
		wipe.BorderSizePixel = 0
		wipe.ZIndex = 1
		wipe.Parent = slot

		local keyBadge = Instance.new("TextLabel")
		keyBadge.Position = UDim2.fromOffset(8, 10)
		keyBadge.Size = UDim2.fromOffset(28, 28)
		keyBadge.BackgroundColor3 = if def.key == "G" then COLOR_CRIMSON else COLOR_BG_ALT
		keyBadge.TextColor3 = COLOR_TEXT
		keyBadge.Font = Enum.Font.RobotoMono
		keyBadge.TextSize = 13
		keyBadge.Text = def.key
		keyBadge.ZIndex = 2
		keyBadge.Parent = slot
		Instance.new("UICorner", keyBadge).CornerRadius = UDim.new(0, 5)

		local nameLbl = Instance.new("TextLabel")
		nameLbl.Position = UDim2.fromOffset(42, 7)
		nameLbl.Size = UDim2.fromOffset(108, 16)
		nameLbl.BackgroundTransparency = 1
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.TextColor3 = COLOR_TEXT
		nameLbl.Font = Enum.Font.RobotoMono
		nameLbl.TextSize = 11
		nameLbl.Text = def.name
		nameLbl.ZIndex = 2
		nameLbl.Parent = slot

		local timerLbl = Instance.new("TextLabel")
		timerLbl.Position = UDim2.fromOffset(42, 24)
		timerLbl.Size = UDim2.fromOffset(108, 16)
		timerLbl.BackgroundTransparency = 1
		timerLbl.TextXAlignment = Enum.TextXAlignment.Left
		timerLbl.TextColor3 = COLOR_MUTED
		timerLbl.Font = Enum.Font.RobotoMono
		timerLbl.TextSize = 11
		timerLbl.Text = if def.key == "G" then "LOCKED" else "--"
		timerLbl.ZIndex = 2
		timerLbl.Parent = slot

		abilitySlots[def.key] = {
			key = def.key,
			name = def.name,
			wipe = wipe,
			timer = timerLbl,
			stroke = stroke,
			readyAt = 0,
			duration = def.defaultCd,
		}
	end
end

local function buildAwakeningMeter(parent: Instance)
	local _, cg = registerWidget(parent, "AwakeningMeter")
	local card = Instance.new("Frame")
	card.Size = UDim2.fromScale(1, 1)
	card.BackgroundColor3 = COLOR_BG
	card.BackgroundTransparency = 0.08
	card.Parent = cg
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 8)
	makeStroke(card, COLOR_GOLD, 1.4, 0.3)

	local txt = Instance.new("TextLabel")
	txt.Position = UDim2.fromOffset(10, 4)
	txt.Size = UDim2.fromOffset(320, 14)
	txt.BackgroundTransparency = 1
	txt.Font = Enum.Font.RobotoMono
	txt.TextSize = 11
	txt.TextColor3 = COLOR_TEXT
	txt.Text = "AWAKENING  -- / 100  (LOCKED)"
	txt.Parent = card
	awakeningText = txt

	local track = Instance.new("Frame")
	track.Position = UDim2.fromOffset(10, 21)
	track.Size = UDim2.fromOffset(320, 11)
	track.BackgroundColor3 = COLOR_TRACK
	track.Parent = card
	Instance.new("UICorner", track).CornerRadius = UDim.new(0, 4)

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = COLOR_EMBER
	fill.BorderSizePixel = 0
	fill.Parent = track
	Instance.new("UICorner", fill).CornerRadius = UDim.new(0, 4)
	awakeningFill = fill

	-- Threshold activation tick (75% visual guide mark; safe read-only cue)
	local tick = Instance.new("Frame")
	tick.Name = "ThresholdTick"
	tick.Position = UDim2.new(0.75, -1, -0.2, 0)
	tick.Size = UDim2.new(0, 2, 1.4, 0)
	tick.BackgroundColor3 = COLOR_GOLD
	tick.BorderSizePixel = 0
	tick.ZIndex = 3
	tick.Parent = track
end

local function buildActionButton(parent: Instance, id: HudLayoutModel.WidgetId, label: string)
	local _, cg = registerWidget(parent, id)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.fromScale(1, 1)
	btn.BackgroundColor3 = COLOR_BG
	btn.BackgroundTransparency = 0.14
	btn.TextColor3 = COLOR_TEXT
	btn.Font = Enum.Font.RobotoMono
	btn.TextSize = 12
	btn.Text = label
	btn.Parent = cg
	Instance.new("UICorner", btn).CornerRadius = UDim.new(1, 0)
	makeStroke(btn, COLOR_EMBER, 1.4, 0.35)
end

local function buildEditorUI(parent: ScreenGui)
	-- Toggle button anchored safely at top-left so it never overlaps top-right HealthHeader
	local toggle = Instance.new("TextButton")
	toggle.Name = "LayoutEditorToggle"
	toggle.Position = UDim2.fromOffset(12, 12)
	toggle.Size = UDim2.fromOffset(88, 28)
	toggle.BackgroundColor3 = COLOR_BG
	toggle.BackgroundTransparency = 0.08
	toggle.TextColor3 = COLOR_GOLD
	toggle.Font = Enum.Font.RobotoMono
	toggle.TextSize = 11
	toggle.Text = "LAYOUT"
	toggle.ZIndex = 30
	toggle.Parent = parent
	Instance.new("UICorner", toggle).CornerRadius = UDim.new(0, 6)
	makeStroke(toggle, COLOR_GOLD, 1.2, 0.35)

	local drawer = Instance.new("Frame")
	drawer.Name = "LayoutEditorDrawer"
	drawer.AnchorPoint = Vector2.new(0.5, 0)
	drawer.Position = UDim2.new(0.5, 0, 0, 12)
	drawer.Size = UDim2.fromOffset(440, 152)
	drawer.BackgroundColor3 = COLOR_BG
	drawer.BackgroundTransparency = 0.05
	drawer.Visible = false
	drawer.ZIndex = 30
	drawer.Parent = parent
	Instance.new("UICorner", drawer).CornerRadius = UDim.new(0, 8)
	makeStroke(drawer, COLOR_GOLD, 1.4, 0.25)
	editorDrawer = drawer

	local title = Instance.new("TextLabel")
	title.Position = UDim2.fromOffset(12, 8)
	title.Size = UDim2.fromOffset(360, 18)
	title.BackgroundTransparency = 1
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Font = Enum.Font.RobotoMono
	title.TextSize = 12
	title.TextColor3 = COLOR_GOLD
	title.Text = "LAYOUT: Standard (HealthHeader)"
	title.Parent = drawer
	editorTitle = title

	local closeBtn = Instance.new("TextButton")
	closeBtn.Position = UDim2.fromOffset(380, 6)
	closeBtn.Size = UDim2.fromOffset(50, 22)
	closeBtn.BackgroundColor3 = COLOR_CRIMSON
	closeBtn.TextColor3 = COLOR_TEXT
	closeBtn.Font = Enum.Font.RobotoMono
	closeBtn.TextSize = 11
	closeBtn.Text = "DONE"
	closeBtn.Parent = drawer
	Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 5)

	-- 7 preset buttons in a clean wrapping grid
	local presetFrame = Instance.new("Frame")
	presetFrame.Position = UDim2.fromOffset(12, 32)
	presetFrame.Size = UDim2.fromOffset(416, 52)
	presetFrame.BackgroundTransparency = 1
	presetFrame.Parent = drawer

	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(100, 22)
	grid.CellPadding = UDim2.fromOffset(5, 5)
	grid.Parent = presetFrame

	for _, presetName in HudLayoutModel.PRESET_ORDER do
		local pBtn = Instance.new("TextButton")
		pBtn.Name = "Preset_" .. presetName
		pBtn.BackgroundColor3 = COLOR_BG_ALT
		pBtn.TextColor3 = COLOR_TEXT
		pBtn.Font = Enum.Font.RobotoMono
		pBtn.TextSize = 10
		pBtn.Text = presetName
		pBtn.Parent = presetFrame
		Instance.new("UICorner", pBtn).CornerRadius = UDim.new(0, 4)
		pBtn.MouseButton1Click:Connect(function()
			layoutState =
				HudLayoutModel.applyPreset(layoutState, presetName :: HudLayoutModel.PresetName)
			refreshAllWidgets()
		end)
		presetButtons[presetName] = pBtn
	end

	-- Scale controls
	local sLbl = Instance.new("TextLabel")
	sLbl.Position = UDim2.fromOffset(12, 92)
	sLbl.Size = UDim2.fromOffset(106, 20)
	sLbl.BackgroundTransparency = 1
	sLbl.Font = Enum.Font.RobotoMono
	sLbl.TextSize = 11
	sLbl.TextColor3 = COLOR_TEXT
	sLbl.TextXAlignment = Enum.TextXAlignment.Left
	sLbl.Text = "SCALE  1.00x"
	sLbl.Parent = drawer
	scaleReadout = sLbl

	local function makeMiniBtn(x: number, y: number, w: number, text: string, onClick: () -> ())
		local b = Instance.new("TextButton")
		b.Position = UDim2.fromOffset(x, y)
		b.Size = UDim2.fromOffset(w, 22)
		b.BackgroundColor3 = COLOR_BG_ALT
		b.TextColor3 = COLOR_TEXT
		b.Font = Enum.Font.RobotoMono
		b.TextSize = 11
		b.Text = text
		b.Parent = drawer
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, 4)
		b.MouseButton1Click:Connect(onClick)
		return b
	end

	makeMiniBtn(122, 91, 30, "-", function()
		local vw, vh = getViewport()
		local w = layoutState.widgets[selectedId]
		if w then
			HudLayoutModel.updateWidget(layoutState, selectedId, { scale = w.scale - 0.05 }, vw, vh)
			refreshAllWidgets()
		end
	end)
	makeMiniBtn(156, 91, 30, "+", function()
		local vw, vh = getViewport()
		local w = layoutState.widgets[selectedId]
		if w then
			HudLayoutModel.updateWidget(layoutState, selectedId, { scale = w.scale + 0.05 }, vw, vh)
			refreshAllWidgets()
		end
	end)

	-- Opacity controls
	local oLbl = Instance.new("TextLabel")
	oLbl.Position = UDim2.fromOffset(204, 92)
	oLbl.Size = UDim2.fromOffset(118, 20)
	oLbl.BackgroundTransparency = 1
	oLbl.Font = Enum.Font.RobotoMono
	oLbl.TextSize = 11
	oLbl.TextColor3 = COLOR_TEXT
	oLbl.TextXAlignment = Enum.TextXAlignment.Left
	oLbl.Text = "OPACITY  95%"
	oLbl.Parent = drawer
	opacityReadout = oLbl

	makeMiniBtn(326, 91, 30, "-", function()
		local vw, vh = getViewport()
		local w = layoutState.widgets[selectedId]
		if w then
			HudLayoutModel.updateWidget(
				layoutState,
				selectedId,
				{ opacity = w.opacity - 0.05 },
				vw,
				vh
			)
			refreshAllWidgets()
		end
	end)
	makeMiniBtn(360, 91, 30, "+", function()
		local vw, vh = getViewport()
		local w = layoutState.widgets[selectedId]
		if w then
			HudLayoutModel.updateWidget(
				layoutState,
				selectedId,
				{ opacity = w.opacity + 0.05 },
				vw,
				vh
			)
			refreshAllWidgets()
		end
	end)

	-- Reset Selected & Reset All
	makeMiniBtn(12, 121, 198, "Reset Selected", function()
		HudLayoutModel.resetWidgetToPreset(layoutState, selectedId, "Standard")
		refreshAllWidgets()
	end)
	makeMiniBtn(222, 121, 206, "Reset All (Standard)", function()
		layoutState = HudLayoutModel.resetAll(layoutState, "Standard")
		refreshAllWidgets()
	end)

	toggle.MouseButton1Click:Connect(function()
		HudLayoutController.setEditMode(not editMode)
	end)
	closeBtn.MouseButton1Click:Connect(function()
		HudLayoutController.setEditMode(false)
	end)
end

local function updateFrame(dt: number)
	local player = Players.LocalPlayer
	local char = player and player.Character
	local hp = char and char:GetAttribute("CombatHealth")
	local maxHp = char and char:GetAttribute("CombatMaxHealth")
	local st = char and char:GetAttribute("CombatState")

	local hv = HudModel.health(hp, maxHp)
	local sv = HudModel.state(st)

	if stateLabel then
		stateLabel.Text = string.format("%s %s", sv.icon, sv.label)
	end
	if hpLabel then
		hpLabel.Text = string.format("HP  %s", hv.text)
	end
	if not hv.available then
		wasHpAvailable = false
		drainState = HudPolishModel.newDrain(0)
		if hpFill then
			hpFill.Size = UDim2.fromScale(0, 1)
		end
		if hpDrain then
			hpDrain.Size = UDim2.fromScale(0, 1)
		end
	else
		if not wasHpAvailable then
			wasHpAvailable = true
			drainState = HudPolishModel.newDrain(hv.fraction)
		else
			drainState = HudPolishModel.stepDrain(drainState, hv.fraction, dt)
		end
		if hpFill then
			hpFill.Size = UDim2.fromScale(hv.fraction, 1)
			hpFill.BackgroundColor3 = if hv.low then COLOR_CRIMSON else COLOR_EMBER
		end
		if hpDrain then
			hpDrain.Size = UDim2.fromScale(drainState.shownFraction, 1)
		end
	end

	-- Awakening bar: safe fallback ("-- / 100  (LOCKED)") until server attribute is replicated
	local awakening = char and char:GetAttribute("AwakeningMeter")
	if type(awakening) == "number" and awakening == awakening then
		local pct = math.clamp(awakening, 0, 100)
		if awakeningFill then
			awakeningFill.Size = UDim2.fromScale(pct / 100, 1)
			awakeningFill.BackgroundColor3 = if pct >= 75 then COLOR_GOLD else COLOR_EMBER
		end
		if awakeningText then
			awakeningText.Text = string.format("AWAKENING  %d / 100", math.floor(pct + 0.5))
		end
	else
		if awakeningFill then
			awakeningFill.Size = UDim2.fromScale(0, 1)
		end
		if awakeningText then
			awakeningText.Text = "AWAKENING  -- / 100  (LOCKED)"
		end
	end

	local now = os.clock()
	for key, slot in abilitySlots do
		local rem = slot.readyAt - now
		local view = HudPolishModel.cooldownView(rem, slot.duration, nil)
		slot.wipe.Size = UDim2.fromScale(1, view.fraction)
		if slot.key == "G" and rem <= 0 then
			local readyAwakening = type(awakening) == "number" and awakening >= 75
			slot.timer.Text = if readyAwakening then "READY" else "LOCKED"
			slot.stroke.Color = if readyAwakening then COLOR_GOLD else COLOR_BORDER
		else
			slot.timer.Text = if rem > 0 then view.label else "--"
			slot.stroke.Color = if key == "G" then COLOR_GOLD else COLOR_EMBER
		end
	end
end

function HudLayoutController.setEditMode(enabled: boolean)
	editMode = enabled
	dragActiveId = nil
	if editorDrawer then
		editorDrawer.Visible = enabled
	end
	refreshAllWidgets()
end

function HudLayoutController.applyPreset(presetName: HudLayoutModel.PresetName)
	layoutState = HudLayoutModel.applyPreset(layoutState, presetName)
	refreshAllWidgets()
end

function HudLayoutController.getSerializedLayout(): HudLayoutModel.SerializedLayout
	return HudLayoutModel.serialize(layoutState)
end

function HudLayoutController.start(): boolean
	if started then
		return true
	end
	local player = Players.LocalPlayer
	local playerGui = player and player:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return false
	end

	started = true
	wasHpAvailable = false
	drainState = HudPolishModel.newDrain(0)

	local gui = Instance.new("ScreenGui")
	gui.Name = "InfernoResponsiveHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui
	screenGui = gui

	buildHealthHeader(gui)
	buildAbilityStack(gui)
	buildAwakeningMeter(gui)
	buildActionButton(gui, "LightAttack", "M1")
	buildActionButton(gui, "Block", "BLK")
	buildActionButton(gui, "Dash", "DASH")
	buildActionButton(gui, "Jump", "JMP")
	buildEditorUI(gui)
	refreshAllWidgets()

	table.insert(
		connections,
		UserInputService.InputChanged:Connect(function(input)
			if
				not dragActiveId
				or (
					input.UserInputType ~= Enum.UserInputType.MouseMovement
					and input.UserInputType ~= Enum.UserInputType.Touch
				)
			then
				return
			end
			local vw, vh = getViewport()
			local delta = Vector2.new(input.Position.X, input.Position.Y) - dragStartMouse
			HudLayoutModel.updateWidget(layoutState, dragActiveId, {
				posX = dragStartPos.X + delta.X / vw,
				posY = dragStartPos.Y + delta.Y / vh,
			}, vw, vh)
			applyWidgetTransform(dragActiveId)
			refreshEditorReadouts()
		end)
	)
	table.insert(
		connections,
		UserInputService.InputEnded:Connect(function(input)
			if
				input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
			then
				dragActiveId = nil
			end
		end)
	)
	table.insert(connections, RunService.RenderStepped:Connect(updateFrame))
	updateFrame(0)
	return true
end

function HudLayoutController.stop()
	started = false
	editMode = false
	dragActiveId = nil
	for _, conn in connections do
		conn:Disconnect()
	end
	table.clear(connections)
	table.clear(widgetRefs)
	table.clear(abilitySlots)
	table.clear(presetButtons)
	hpLabel = nil
	stateLabel = nil
	hpFill = nil
	hpDrain = nil
	awakeningFill = nil
	awakeningText = nil
	editorDrawer = nil
	editorTitle = nil
	scaleReadout = nil
	opacityReadout = nil
	if screenGui then
		screenGui:Destroy()
		screenGui = nil
	end
end

return HudLayoutController
