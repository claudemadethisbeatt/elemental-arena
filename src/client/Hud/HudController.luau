--!strict
--[[
	Hides Roblox's own health bar while the combat HUD is up, and puts it back afterwards (D-019: the stock bar
	follows Humanoid.Health, not the server's CombatHealth). That is all it does: the health and state the player
	sees are drawn by Hud/HudLayoutController (its HealthHeader widget).

	CoreGuiType.Health registration can trail client startup or momentarily fail during recovery, so one
	cancellable worker retries with capped exponential backoff until the state is applied, and the setting the
	player had is remembered and restored whatever order start, stop and failures come in.

	Wiring. init.client.luau calls HudController.start() first, then HudLayoutController.start.
]]

local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")

-- CoreGuiType.Health registration can trail client startup or momentarily fail during recovery.
-- A single cancellable worker retries with capped exponential backoff until the state is applied.
local COREGUI_BACKOFF_INITIAL = 0.25
local COREGUI_BACKOFF_MAX = 4.0

local HudController = {}

type CoreGuiWorkerKind = "suppress" | "restore"

local started = false
local sessionId = 0
local savedCoreHealth: boolean? = nil
local coreGuiWorker: thread? = nil
local coreGuiWorkerKind: CoreGuiWorkerKind? = nil
local coreGuiWorkerSession = 0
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

-- Hide the stock health bar and restore it when the local player leaves or stop() is called. Call once, from
-- the client entry point.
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
end

-- Cancel pending suppress retries and restore the stock Health CoreGui. Repeated stop() calls are idempotent
-- and preserve any active restore worker.
function HudController.stop()
	local wasStarted = started
	started = false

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

	for _, connection in permanentScope do
		connection:Disconnect()
	end
	table.clear(permanentScope)
end

return HudController
