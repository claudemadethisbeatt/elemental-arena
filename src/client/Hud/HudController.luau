--!strict
--[[
	The combat HUD (T1.8, first part): shows CombatHealth out of CombatMaxHealth and CombatState for
	the local character. It reads three attributes the server publishes on the character (T1.1, on
	main) and nothing else: no abilities, cooldowns, elements or Steam, no remotes, no state of its
	own. Everything shown comes from Hud/HudModel.

	Lifecycle. One scope of connections belongs to the current character. It is emptied when the
	character is removed, replaced, or leaves the DataModel, so nothing outlives a life. The values
	are read at once when a character is bound (the server may have published already), and again on
	each attribute change. A missing attribute shows "-- / --" or "--", never a guess.

	Wiring. Nothing calls HudController.start() yet: init.client.luau is Developer 1's file while
	PR #7 is open. After it merges, Developer 1 adds one line there (require(script.Hud.HudController).start()).
	Status: PROVISIONAL presentation. Replicated attribute contracts live in
	docs/INTEGRATION_CONTRACTS.md (on main); layout numbers are proposals in docs/HUD_SPEC.md
	(pending in PR #15).
]]

local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local HudModel = require("./HudModel")

local WATCHED = { "CombatHealth", "CombatMaxHealth", "CombatState" }

-- Reference layout at 1080p; UIScale keeps rendered text readable while clamping narrow widths.
local CLUSTER_WIDTH = HudModel.CLUSTER_WIDTH
local CLUSTER_HEIGHT = HudModel.CLUSTER_HEIGHT
local TEXT_SIZE = 13

-- CoreGuiType.Health registration can trail client startup or momentarily fail during recovery.
-- A single cancellable worker retries with capped exponential backoff until the state is applied.
local COREGUI_BACKOFF_INITIAL = 0.25
local COREGUI_BACKOFF_MAX = 4.0
local PLAYERGUI_WAIT_TIMEOUT = 15

local COLOR_TEXT = Color3.fromHex("#F8FAFC")
local COLOR_PANEL = Color3.fromHex("#0F141D")
local COLOR_TRACK = Color3.fromHex("#1E293B")
local COLOR_FILL = Color3.fromHex("#10B981")
local COLOR_LOW = Color3.fromHex("#D7263D")
local COLOR_EDGE = Color3.fromHex("#94A3B8")
local COLOR_ACCENT = Color3.fromHex("#38BDF8")

local HudController = {}

type Ui = {
	gui: ScreenGui,
	cluster: Frame,
	scale: UIScale,
	stateLabel: TextLabel,
	stateStroke: UIStroke,
	healthLabel: TextLabel,
	fill: Frame,
	trackStroke: UIStroke,
}

type CoreGuiWorkerKind = "suppress" | "restore"

local ui: Ui? = nil
local started = false
local sessionId = 0
local savedCoreHealth: boolean? = nil
local coreGuiWorker: thread? = nil
local coreGuiWorkerKind: CoreGuiWorkerKind? = nil
local coreGuiWorkerSession = 0
local initThread: thread? = nil
local characterScope: { RBXScriptConnection } = {}
local cameraConnection: RBXScriptConnection? = nil
local permanentScope: { RBXScriptConnection } = {}

local function cancelThread(handle: thread?)
	if handle and coroutine.running() ~= handle and coroutine.status(handle) == "suspended" then
		pcall(task.cancel, handle)
	end
end

local function cancelCoreGuiWorker()
	local handle = coreGuiWorker
	coreGuiWorker = nil
	coreGuiWorkerKind = nil
	coreGuiWorkerSession = 0
	cancelThread(handle)
end

local function runCoreGuiWorker(kind: CoreGuiWorkerKind, ownerSession: number, step: () -> boolean)
	cancelCoreGuiWorker()
	if step() then
		return
	end

	coreGuiWorkerKind = kind
	coreGuiWorkerSession = ownerSession
	local delaySeconds = COREGUI_BACKOFF_INITIAL

	local handle: thread? = nil
	handle = task.spawn(function()
		while true do
			task.wait(delaySeconds)
			-- Cancellation guard covering all lifecycle transitions:
			-- * suppress runs only for the current active session
			-- * restore runs only for the current stopped session
			if coreGuiWorkerSession ~= ownerSession or coreGuiWorkerKind ~= kind then
				return
			end
			if kind == "suppress" and (not started or sessionId ~= ownerSession) then
				if coreGuiWorker == handle then
					coreGuiWorker = nil
					coreGuiWorkerKind = nil
					coreGuiWorkerSession = 0
				end
				return
			end
			if kind == "restore" and (started or sessionId ~= ownerSession) then
				if coreGuiWorker == handle then
					coreGuiWorker = nil
					coreGuiWorkerKind = nil
					coreGuiWorkerSession = 0
				end
				return
			end
			if step() then
				if coreGuiWorker == handle then
					coreGuiWorker = nil
					coreGuiWorkerKind = nil
					coreGuiWorkerSession = 0
				end
				return
			end
			delaySeconds = math.min(delaySeconds * 2, COREGUI_BACKOFF_MAX)
		end
	end)
	coreGuiWorker = handle
end

-- Remember the prior CoreGuiType.Health setting and hide the stock Humanoid.Health bar (D-019).
-- Requires a successful GetCoreGuiEnabled read before calling SetCoreGuiEnabled(Health, false).
-- Preserves any unrestored snapshot from a prior stop() so the user's original preference is
-- never overwritten with the temporarily disabled value.
local function suppressCoreHealth(activeSession: number)
	local function tryDisable(): boolean
		if savedCoreHealth == nil then
			local okGet, current =
				pcall(StarterGui.GetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.Health)
			if not okGet or type(current) ~= "boolean" then
				return false
			end
			savedCoreHealth = current
		end
		return pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.Health, false)
	end

	runCoreGuiWorker("suppress", activeSession, tryDisable)
end

-- Restore the remembered CoreGuiType.Health setting, keeping savedCoreHealth intact until
-- SetCoreGuiEnabled succeeds. Uses a single capped-backoff worker so CoreGui recovery past
-- short windows always restores the original preference without spawning competing workers.
local function restoreCoreHealth(stopSession: number)
	local function tryRestore(): boolean
		local prior = savedCoreHealth
		if prior == nil then
			return true
		end
		local okSet =
			pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.Health, prior)
		if okSet then
			savedCoreHealth = nil
		end
		return okSet
	end

	if savedCoreHealth == nil then
		cancelCoreGuiWorker()
		return
	end

	runCoreGuiWorker("restore", stopSession, tryRestore)
end

local function newLabel(parent: Instance, name: string, size: UDim2, position: UDim2): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.Size = size
	label.Position = position
	label.BackgroundTransparency = 1
	label.TextColor3 = COLOR_TEXT
	label.Font = Enum.Font.RobotoMono
	label.TextSize = TEXT_SIZE
	label.Text = ""
	label.Parent = parent
	return label
end

local function build(playerGui: PlayerGui): Ui
	local gui = Instance.new("ScreenGui")
	gui.Name = "CombatHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false -- the inset is applied once, here, and never added by hand
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local cluster = Instance.new("Frame")
	cluster.Name = "Cluster"
	cluster.Size = UDim2.fromOffset(CLUSTER_WIDTH, CLUSTER_HEIGHT)
	cluster.BackgroundColor3 = COLOR_PANEL
	cluster.BackgroundTransparency = 0.08
	cluster.Parent = gui
	Instance.new("UICorner", cluster).CornerRadius = UDim.new(0, 8)

	local scale = Instance.new("UIScale")
	scale.Parent = cluster

	-- State: a shape cue plus a word, in a bordered pill (never color alone).
	local statePill = Instance.new("Frame")
	statePill.Name = "StatePill"
	statePill.Position = UDim2.fromOffset(8, 8)
	statePill.Size = UDim2.fromOffset(CLUSTER_WIDTH - 16, 26)
	statePill.BackgroundTransparency = 1
	statePill.Parent = cluster
	local stateStroke = Instance.new("UIStroke")
	stateStroke.Color = COLOR_EDGE
	stateStroke.Thickness = 1.5
	stateStroke.Parent = statePill
	Instance.new("UICorner", statePill).CornerRadius = UDim.new(0, 13)
	local stateLabel = newLabel(statePill, "StateLabel", UDim2.fromScale(1, 1), UDim2.new())

	-- Health: the number is always shown; ticks at 25, 50 and 75 percent.
	local healthLabel = newLabel(
		cluster,
		"HealthLabel",
		UDim2.fromOffset(CLUSTER_WIDTH - 16, 16),
		UDim2.fromOffset(8, 38)
	)
	healthLabel.TextXAlignment = Enum.TextXAlignment.Left

	local track = Instance.new("Frame")
	track.Name = "HealthTrack"
	track.Position = UDim2.fromOffset(8, 56)
	track.Size = UDim2.fromOffset(CLUSTER_WIDTH - 16, 12)
	track.BackgroundColor3 = COLOR_TRACK
	track.Parent = cluster
	Instance.new("UICorner", track).CornerRadius = UDim.new(0, 3)
	local trackStroke = Instance.new("UIStroke")
	trackStroke.Color = COLOR_EDGE
	trackStroke.Thickness = 1.2
	trackStroke.Parent = track

	local fill = Instance.new("Frame")
	fill.Name = "HealthFill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = COLOR_FILL
	fill.BorderSizePixel = 0
	fill.Parent = track
	Instance.new("UICorner", fill).CornerRadius = UDim.new(0, 3)

	for _, fraction in { 0.25, 0.5, 0.75 } do
		local tick = Instance.new("Frame")
		tick.Name = "Tick"
		tick.Position = UDim2.new(fraction, -1, 0, 0)
		tick.Size = UDim2.new(0, 2, 1, 0)
		tick.BackgroundColor3 = COLOR_PANEL
		tick.BorderSizePixel = 0
		tick.ZIndex = 2
		tick.Parent = track
	end

	gui.Parent = playerGui
	return {
		gui = gui,
		cluster = cluster,
		scale = scale,
		stateLabel = stateLabel,
		stateStroke = stateStroke,
		healthLabel = healthLabel,
		fill = fill,
		trackStroke = trackStroke,
	}
end

-- Desktop (and gamepad): bottom centre. Touch: top left, so thumbs never cover it. Chosen from the
-- last input type, not from TouchEnabled, so a touch laptop played with a mouse keeps the desktop layout.
local function applyLayout(view: Ui)
	local touch = UserInputService:GetLastInputType() == Enum.UserInputType.Touch
	if touch then
		view.cluster.AnchorPoint = Vector2.new(0, 0)
		view.cluster.Position = UDim2.fromOffset(12, 12)
	else
		view.cluster.AnchorPoint = Vector2.new(0.5, 1)
		view.cluster.Position = UDim2.new(0.5, 0, 1, -24)
	end
end

local function applyScale(view: Ui)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	view.scale.Scale = HudModel.scale(camera.ViewportSize.X, camera.ViewportSize.Y)
end

local function render(view: Ui, health: unknown, maxHealth: unknown, stateName: unknown)
	local healthView = HudModel.health(health, maxHealth)
	local prefix = if healthView.low and healthView.available then "[!] LOW  " else ""
	view.healthLabel.Text = string.format("%sHP  %s", prefix, healthView.text)
	view.fill.Size = UDim2.fromScale(healthView.fraction, 1)
	view.fill.BackgroundColor3 = if healthView.low then COLOR_LOW else COLOR_FILL
	-- Low health: a thicker, brighter frame as well as the text prefix.
	view.trackStroke.Thickness = if healthView.low and healthView.available then 3 else 1.2
	view.trackStroke.Color = if healthView.low and healthView.available
		then COLOR_TEXT
		else COLOR_EDGE

	local stateView = HudModel.state(stateName)
	view.stateLabel.Text = string.format("%s %s", stateView.icon, stateView.label)
	view.stateStroke.Color = if stateView.known and stateName ~= "Idle"
		then COLOR_ACCENT
		else COLOR_EDGE
end

local function clearCharacterScope()
	for _, connection in characterScope do
		connection:Disconnect()
	end
	table.clear(characterScope)
end

local function bindCharacter(view: Ui, character: Model)
	clearCharacterScope()
	local function refresh()
		render(
			view,
			character:GetAttribute("CombatHealth"),
			character:GetAttribute("CombatMaxHealth"),
			character:GetAttribute("CombatState")
		)
	end
	for _, name in WATCHED do
		table.insert(characterScope, character:GetAttributeChangedSignal(name):Connect(refresh))
	end
	table.insert(
		characterScope,
		character.AncestryChanged:Connect(function()
			if not character:IsDescendantOf(game) then
				clearCharacterScope()
				render(view, nil, nil, nil)
			end
		end)
	)
	refresh() -- the server may have published before we bound
end

local function mountHud(player: Player, playerGui: PlayerGui, activeSession: number)
	if not started or sessionId ~= activeSession then
		return
	end

	local ok, err = pcall(function()
		local view = build(playerGui)
		ui = view

		applyLayout(view)
		applyScale(view)
		render(view, nil, nil, nil)

		table.insert(
			permanentScope,
			UserInputService.LastInputTypeChanged:Connect(function()
				applyLayout(view)
			end)
		)
		local function watchCamera()
			-- One camera connection at a time: replaced when the camera instance changes.
			if cameraConnection then
				cameraConnection:Disconnect()
				cameraConnection = nil
			end
			local camera = workspace.CurrentCamera
			if camera then
				cameraConnection = camera
					:GetPropertyChangedSignal("ViewportSize")
					:Connect(function()
						applyScale(view)
					end)
				applyScale(view)
			end
		end
		watchCamera()
		table.insert(
			permanentScope,
			workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watchCamera)
		)

		table.insert(
			permanentScope,
			player.CharacterAdded:Connect(function(character)
				bindCharacter(view, character)
			end)
		)
		table.insert(
			permanentScope,
			player.CharacterRemoving:Connect(function()
				clearCharacterScope()
				render(view, nil, nil, nil)
			end)
		)
		if player.Character then
			bindCharacter(view, player.Character)
		end
	end)

	if not ok then
		HudController.stop()
		error(err, 0)
	end
end

-- Build the HUD and follow the local player's characters. Call once, from the client entry point.
function HudController.start()
	assert(not started, "HudController.start was already called")

	-- Validate startup prerequisites BEFORE invalidating the previous session, bumping sessionId,
	-- or cancelling any pending CoreGui restoration worker (HUD-01).
	local player = Players.LocalPlayer
	if not player then
		return
	end

	started = true
	sessionId += 1
	local activeSession = sessionId

	table.insert(
		permanentScope,
		Players.PlayerRemoving:Connect(function(leavingPlayer)
			if leavingPlayer == player then
				HudController.stop()
			end
		end)
	)

	-- The stock bar follows Humanoid.Health, not CombatHealth (docs/DECISIONS.md D-019).
	suppressCoreHealth(activeSession)

	local existingGui = player:FindFirstChildOfClass("PlayerGui")
	if existingGui then
		mountHud(player, existingGui, activeSession)
	else
		initThread = task.spawn(function()
			local waited = player:WaitForChild("PlayerGui", PLAYERGUI_WAIT_TIMEOUT)
			initThread = nil
			if not started or sessionId ~= activeSession then
				return
			end
			if waited and waited:IsA("PlayerGui") then
				mountHud(player, waited, activeSession)
			else
				HudController.stop()
			end
		end)
	end
end

-- Remove the HUD, cancel pending suppress retries, restore stock Health CoreGui, and disconnect
-- every scope. Repeated stop() calls are idempotent and preserve any active restore worker.
function HudController.stop()
	local wasStarted = started
	started = false
	cancelThread(initThread)
	initThread = nil

	if wasStarted then
		sessionId += 1
		restoreCoreHealth(sessionId)
	elseif savedCoreHealth ~= nil then
		if coreGuiWorkerKind ~= "restore" or coreGuiWorker == nil then
			restoreCoreHealth(sessionId)
		end
	elseif coreGuiWorkerKind == "suppress" then
		cancelCoreGuiWorker()
	end

	clearCharacterScope()
	for _, connection in permanentScope do
		connection:Disconnect()
	end
	table.clear(permanentScope)
	if cameraConnection then
		cameraConnection:Disconnect()
		cameraConnection = nil
	end
	if ui then
		ui.gui:Destroy()
		ui = nil
	end
end

return HudController
