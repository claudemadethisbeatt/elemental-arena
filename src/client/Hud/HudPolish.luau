--!strict
--[[
	Optional, reversible Inferno Brawler visual polish layer that attaches cleanly onto
	PlayerGui.CombatHud (PR #18) without modifying HudController.luau or HudModel.luau.

	Adds:
	- Trailing damage-drain bar inside HealthTrack (#FFB627 ember gold), synced to HudModel.health
	  so unavailable/between-life states hide cleanly instead of flashing 100%
	- Subtle low-HP border pulse + rising-edge LowHealthCue SFX hook
	- Cohesive Inferno Brawler accent rim on the HUD cluster
	- 3 Fire ability slots ([1] EMBER, [2] RUSH, [3] UPPER) with cooldown sweep & readiness glint
	- Status indicator badge strip (ASCII icon + text, readable without color alone)
	- Adaptive Desktop (above cluster) vs Mobile Touch (below cluster) dock placement so 300px/320px
	  top-left portrait layouts never clip off the top edge of the screen

	Presentation-only: zero remotes, zero gameplay state, full cleanup in stop().
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local HudModel = require("./HudModel")
local HudPolishModel = require("./HudPolishModel")
local SfxController = require("../Audio/SfxController")

export type SlotWidgets = {
	key: string,
	frame: Frame,
	wipe: Frame,
	glint: UIStroke,
	label: TextLabel,
	totalSeconds: number,
	readyAt: number,
	wasCooling: boolean,
	glintStart: number?,
}

local COLOR_EMBER = Color3.fromHex("#FF6A1A")
local COLOR_GOLD = Color3.fromHex("#FFB627")
local COLOR_CRIMSON = Color3.fromHex("#D7263D")
local COLOR_PANEL = Color3.fromHex("#171112")
local COLOR_TEXT = Color3.fromHex("#F8FAFC")
local COLOR_MUTED = Color3.fromHex("#CBD5E1")
local COLOR_WIPE = Color3.fromHex("#090607")

local SLOT_DEFS = {
	{ key = "1", name = "EMBER", cooldown = 6.0 },
	{ key = "2", name = "RUSH", cooldown = 7.0 },
	{ key = "3", name = "UPPER", cooldown = 9.0 },
}

local HudPolish = {}

local started = false
local drainState = HudPolishModel.newDrain(0)
local wasAvailable = false
local wasLow = false
local connections: { RBXScriptConnection } = {}
local createdInstances: { Instance } = {}
local slots: { [string]: SlotWidgets } = {}
local statusLabel: TextLabel? = nil
local drainBar: Frame? = nil
local polishDock: Frame? = nil
local accentStroke: UIStroke? = nil
local elapsed = 0

local function clearCreated()
	for _, conn in connections do
		conn:Disconnect()
	end
	table.clear(connections)
	for _, inst in createdInstances do
		if inst.Parent then
			inst:Destroy()
		end
	end
	table.clear(createdInstances)
	table.clear(slots)
	statusLabel = nil
	drainBar = nil
	polishDock = nil
	accentStroke = nil
end

local function track<T>(instance: T & Instance): T
	table.insert(createdInstances, instance)
	return instance
end

local function applyDockPlacement(cluster: Frame)
	local dock = polishDock
	if not dock then
		return
	end
	local placement = HudPolishModel.dockPlacement(cluster.AnchorPoint.Y)
	dock.AnchorPoint = Vector2.new(0.5, placement.anchorY)
	dock.Position = UDim2.new(0.5, 0, placement.scaleY, placement.offsetY)
end

local function buildSlotsAndBadges(cluster: Frame)
	-- Cohesive Inferno Brawler warm rim on the main HUD cluster
	local stroke = track(Instance.new("UIStroke"))
	stroke.Name = "InfernoAccentStroke"
	stroke.Color = COLOR_EMBER
	stroke.Thickness = 1.5
	stroke.Transparency = 0.25
	stroke.Parent = cluster
	accentStroke = stroke

	-- Attach trailing damage-drain bar inside HealthTrack (behind HealthFill)
	local healthTrack = cluster:FindFirstChild("HealthTrack")
	local healthFill = healthTrack and healthTrack:FindFirstChild("HealthFill")
	if healthTrack and healthTrack:IsA("Frame") and healthFill and healthFill:IsA("GuiObject") then
		local bar = track(Instance.new("Frame"))
		bar.Name = "DamageDrainFill"
		bar.Size = UDim2.fromScale(0, 1)
		bar.Visible = false
		bar.BackgroundColor3 = COLOR_GOLD
		bar.BackgroundTransparency = 0.15
		bar.BorderSizePixel = 0
		bar.ZIndex = math.max(0, healthFill.ZIndex - 1)
		bar.Parent = healthTrack
		Instance.new("UICorner", bar).CornerRadius = UDim.new(0, 3)
		drainBar = bar
	end

	-- Compact polish dock (above cluster on Desktop, below cluster on top-left Mobile Touch)
	local dock = track(Instance.new("Frame"))
	dock.Name = "InfernoPolishDock"
	dock.Size = UDim2.fromOffset(HudModel.CLUSTER_WIDTH, 44)
	dock.BackgroundTransparency = 1
	dock.Parent = cluster
	polishDock = dock
	applyDockPlacement(cluster)

	local status = track(Instance.new("TextLabel"))
	status.Name = "StatusBadge"
	status.Position = UDim2.fromOffset(0, 0)
	status.Size = UDim2.fromOffset(120, 40)
	status.BackgroundColor3 = COLOR_PANEL
	status.BackgroundTransparency = 0.12
	status.TextColor3 = COLOR_MUTED
	status.Font = Enum.Font.RobotoMono
	status.TextSize = 11
	status.Text = "[--] NORMAL"
	status.Parent = dock
	Instance.new("UICorner", status).CornerRadius = UDim.new(0, 6)
	local statusStroke = Instance.new("UIStroke")
	statusStroke.Color = COLOR_EMBER
	statusStroke.Thickness = 1
	statusStroke.Transparency = 0.55
	statusStroke.Parent = status
	statusLabel = status

	for i, def in SLOT_DEFS do
		local card = track(Instance.new("Frame"))
		card.Name = "FireSlot_" .. def.key
		card.Position = UDim2.fromOffset(128 + (i - 1) * 78, 0)
		card.Size = UDim2.fromOffset(74, 40)
		card.BackgroundColor3 = COLOR_PANEL
		card.BackgroundTransparency = 0.10
		card.ClipsDescendants = true
		card.Parent = dock
		Instance.new("UICorner", card).CornerRadius = UDim.new(0, 6)

		local glint = Instance.new("UIStroke")
		glint.Color = COLOR_EMBER
		glint.Thickness = 1.2
		glint.Transparency = 0.45
		glint.Parent = card

		local wipe = Instance.new("Frame")
		wipe.Name = "CooldownWipe"
		wipe.AnchorPoint = Vector2.new(0, 1)
		wipe.Position = UDim2.fromScale(0, 1)
		wipe.Size = UDim2.fromScale(1, 0)
		wipe.BackgroundColor3 = COLOR_WIPE
		wipe.BackgroundTransparency = 0.25
		wipe.BorderSizePixel = 0
		wipe.Parent = card

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundTransparency = 1
		lbl.TextColor3 = COLOR_TEXT
		lbl.Font = Enum.Font.RobotoMono
		lbl.TextSize = 11
		lbl.Text = string.format("[%s] %s\nREADY", def.key, def.name)
		lbl.ZIndex = 2
		lbl.Parent = card

		slots[def.name] = {
			key = def.key,
			frame = card,
			wipe = wipe,
			glint = glint,
			label = lbl,
			totalSeconds = def.cooldown,
			readyAt = 0,
			wasCooling = false,
			glintStart = nil,
		}
	end
end

local function updateFrame(dt: number)
	elapsed += dt
	local player = Players.LocalPlayer
	local char = player and player.Character
	local hp = char and char:GetAttribute("CombatHealth")
	local maxHp = char and char:GetAttribute("CombatMaxHealth")
	local healthView = HudModel.health(hp, maxHp)

	if not healthView.available then
		wasAvailable = false
		drainState = HudPolishModel.newDrain(0)
		if drainBar then
			drainBar.Visible = false
			drainBar.Size = UDim2.fromScale(0, 1)
		end
	else
		if not wasAvailable then
			wasAvailable = true
			drainState = HudPolishModel.newDrain(healthView.fraction)
		else
			drainState = HudPolishModel.stepDrain(drainState, healthView.fraction, dt)
		end
		if drainBar then
			drainBar.Visible = true
			drainBar.Size = UDim2.fromScale(drainState.shownFraction, 1)
		end
	end

	local isLow = healthView.available and healthView.low and healthView.fraction > 0
	if isLow and not wasLow then
		SfxController.play("LowHealthCue")
	end
	wasLow = isLow

	if accentStroke then
		if isLow then
			local pulse = HudPolishModel.lowHealthPulse(elapsed, true)
			accentStroke.Color = COLOR_CRIMSON
			accentStroke.Thickness = 1.5 + pulse * 1.5
			accentStroke.Transparency = 0.1 + (1 - pulse) * 0.35
		else
			accentStroke.Color = COLOR_EMBER
			accentStroke.Thickness = 1.5
			accentStroke.Transparency = 0.25
		end
	end

	local now = os.clock()
	for name, slot in slots do
		local remaining = slot.readyAt - now
		if remaining <= 0 and slot.wasCooling then
			slot.wasCooling = false
			slot.glintStart = now
		end
		local glintElapsed = if slot.glintStart then (now - slot.glintStart) else nil
		local view = HudPolishModel.cooldownView(remaining, slot.totalSeconds, glintElapsed)
		slot.wipe.Size = UDim2.fromScale(1, view.fraction)
		slot.label.Text = string.format("[%s] %s\n%s", slot.key, name, view.label)
		if view.glint then
			slot.glint.Color = COLOR_GOLD
			slot.glint.Thickness = 2.4
			slot.glint.Transparency = 0
		elseif view.fraction > 0 then
			slot.glint.Color = COLOR_MUTED
			slot.glint.Thickness = 1.0
			slot.glint.Transparency = 0.65
		else
			slot.glint.Color = COLOR_EMBER
			slot.glint.Thickness = 1.2
			slot.glint.Transparency = 0.40
		end
	end
end

-- Attach the polish overlay onto the existing PR #18 CombatHud ScreenGui.
function HudPolish.start(): boolean
	if started then
		return true
	end
	local player = Players.LocalPlayer
	local playerGui = player and player:FindFirstChildOfClass("PlayerGui")
	local gui = playerGui and playerGui:FindFirstChild("CombatHud")
	local cluster = gui and gui:FindFirstChild("Cluster")
	if not (cluster and cluster:IsA("Frame")) then
		return false
	end

	started = true
	elapsed = 0
	wasAvailable = false
	wasLow = false
	drainState = HudPolishModel.newDrain(0)
	buildSlotsAndBadges(cluster)

	table.insert(
		connections,
		cluster:GetPropertyChangedSignal("AnchorPoint"):Connect(function()
			applyDockPlacement(cluster)
		end)
	)
	table.insert(connections, RunService.RenderStepped:Connect(updateFrame))
	table.insert(
		connections,
		cluster.Destroying:Connect(function()
			HudPolish.stop()
		end)
	)
	updateFrame(0)
	return true
end

-- Trigger a visual cooldown sweep on one of the 3 Fire slots ("EMBER", "RUSH", "UPPER").
function HudPolish.triggerCooldown(slotName: string, durationSeconds: number?)
	local slot = slots[slotName]
	if not slot then
		return
	end
	local duration = durationSeconds or slot.totalSeconds
	if type(duration) ~= "number" or duration ~= duration or duration <= 0 then
		duration = slot.totalSeconds
	end
	slot.totalSeconds = math.max(0.001, duration)
	slot.readyAt = os.clock() + slot.totalSeconds
	slot.wasCooling = true
	slot.glintStart = nil
	SfxController.play("UiClick")
end

-- Display a status badge ("Burning", "Soaked", "Steam", "Stunned", "GuardBroken") or clear (nil).
function HudPolish.setStatus(statusKey: string?)
	local label = statusLabel
	if not label then
		return
	end
	local badge = statusKey and HudPolishModel.statusBadge(statusKey) or nil
	if badge then
		label.Text = string.format("%s %s", badge.icon, badge.label)
		label.TextColor3 = COLOR_GOLD
	else
		label.Text = "[--] NORMAL"
		label.TextColor3 = COLOR_MUTED
	end
end

function HudPolish.stop()
	started = false
	wasAvailable = false
	wasLow = false
	clearCreated()
end

return HudPolish
