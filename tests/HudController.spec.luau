--!strict
--[[
	Focused lifecycle & state-transition regression tests for src/client/Hud/HudController.luau
	(HUD-01 and HUD-02).

	Scope note: These tests load the real HudController.luau source under a minimal mock of Roblox
	globals (StarterGui, Players, task, Instance, etc.) to verify session management, snapshot
	preservation, cancellation guards, and single-worker capped backoff. They do NOT verify real
	Roblox CoreGui / CoreScripts rendering; final CoreGui visual verification remains Studio-only.
]]

local fs = require("@lune/fs")
local luau = require("@lune/luau")

local HudModel = require("../src/client/Hud/HudModel")
local TestKit = require("./TestKit")

type TaskEntry = {
	thread: thread,
	cancelled: boolean,
	wakeAt: number,
}

type Harness = {
	controller: { start: () -> (), stop: () -> () },
	coreHealthEnabled: boolean,
	failGet: number,
	failSet: number,
	setCalls: { boolean },
	getCalls: number,
	activeWorkers: () -> number,
	maxConcurrentWorkers: number,
	lastWaitDelay: number,
	setLocalPlayerPresent: (present: boolean) -> (),
	stepTime: (seconds: number) -> (),
}

local function makeSignal()
	local sig = {}
	function sig:Connect(_fn: (...any) -> ())
		return {
			Disconnect = function() end,
		}
	end
	return sig
end

local function makeInstance(className: string)
	local inst: any = {
		ClassName = className,
		Name = className,
		Size = nil,
		Position = nil,
		AnchorPoint = nil,
		BackgroundColor3 = nil,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ZIndex = 1,
		Parent = nil,
		CornerRadius = nil,
		Color = nil,
		Thickness = 1,
		Text = "",
		TextColor3 = nil,
		TextSize = 12,
		TextXAlignment = nil,
		Font = nil,
		ResetOnSpawn = false,
		IgnoreGuiInset = false,
		ZIndexBehavior = nil,
	}
	function inst:IsA(target: string)
		return target == className
	end
	function inst:FindFirstChildOfClass(_name: string)
		return nil
	end
	function inst:WaitForChild(_name: string, _timeout: number?)
		return nil
	end
	function inst:GetAttribute(_name: string)
		return nil
	end
	function inst:GetAttributeChangedSignal(_name: string)
		return makeSignal()
	end
	function inst:GetPropertyChangedSignal(_name: string)
		return makeSignal()
	end
	function inst:IsDescendantOf(_ancestor: any)
		return true
	end
	function inst:Destroy()
		inst.Parent = nil
	end
	return inst
end

local function createHarness(initialCoreHealth: boolean): Harness
	local now = 0
	local tasks: { TaskEntry } = {}
	local mockPlayerGui = makeInstance("PlayerGui")
	local mockPlayer: any = {
		Character = nil,
		CharacterAdded = makeSignal(),
		CharacterRemoving = makeSignal(),
	}
	function mockPlayer:FindFirstChildOfClass(className: string)
		if className == "PlayerGui" then
			return mockPlayerGui
		end
		return nil
	end
	function mockPlayer:WaitForChild(name: string, _timeout: number?)
		if name == "PlayerGui" then
			return mockPlayerGui
		end
		return nil
	end

	local harness: Harness
	local localPlayerPresent = true

	local function pruneTasks()
		local kept: { TaskEntry } = {}
		for _, entry in tasks do
			if not entry.cancelled and coroutine.status(entry.thread) == "suspended" then
				table.insert(kept, entry)
			end
		end
		tasks = kept
	end

	local function trackPeak()
		pruneTasks()
		if #tasks > harness.maxConcurrentWorkers then
			harness.maxConcurrentWorkers = #tasks
		end
	end

	local mockTask = {
		spawn = function(fn: (...any) -> (), ...: any)
			local co = coroutine.create(fn)
			local entry: TaskEntry = {
				thread = co,
				cancelled = false,
				wakeAt = now,
			}
			table.insert(tasks, entry)
			local ok, err = coroutine.resume(co, ...)
			if not ok then
				error(err, 0)
			end
			trackPeak()
			return co
		end,
		wait = function(delaySeconds: number?)
			local dt = delaySeconds or 0
			harness.lastWaitDelay = dt
			local running = coroutine.running()
			for _, entry in tasks do
				if entry.thread == running then
					entry.wakeAt = now + dt
					break
				end
			end
			coroutine.yield()
		end,
		cancel = function(handle: thread)
			for _, entry in tasks do
				if entry.thread == handle then
					entry.cancelled = true
					break
				end
			end
		end,
	}

	local mockStarterGui = {}
	function mockStarterGui:GetCoreGuiEnabled(_coreType: any)
		harness.getCalls += 1
		if harness.failGet > 0 then
			harness.failGet -= 1
			error("CoreGui Health not registered yet")
		end
		return harness.coreHealthEnabled
	end
	function mockStarterGui:SetCoreGuiEnabled(_coreType: any, enabled: boolean)
		table.insert(harness.setCalls, enabled)
		if harness.failSet > 0 then
			harness.failSet -= 1
			error("SetCoreGuiEnabled unavailable")
		end
		harness.coreHealthEnabled = enabled
	end

	local mockPlayers = {
		PlayerRemoving = makeSignal(),
	}
	setmetatable(mockPlayers, {
		__index = function(_t, key)
			if key == "LocalPlayer" then
				return if localPlayerPresent then mockPlayer else nil
			end
			return nil
		end,
	})

	local mockUis = {
		LastInputTypeChanged = makeSignal(),
		GetLastInputType = function()
			return "MouseMovement"
		end,
	}

	local mockCamera = {
		ViewportSize = { X = 1920, Y = 1080 },
		GetPropertyChangedSignal = function()
			return makeSignal()
		end,
	}

	local mockWorkspace = {
		CurrentCamera = mockCamera,
		GetPropertyChangedSignal = function()
			return makeSignal()
		end,
	}

	local mockGame = {
		GetService = function(_self: any, name: string)
			if name == "Players" then
				return mockPlayers
			elseif name == "StarterGui" then
				return mockStarterGui
			elseif name == "UserInputService" then
				return mockUis
			end
			error("Unexpected service: " .. name)
		end,
	}

	local mockEnum = {
		CoreGuiType = { Health = "Health" },
		Font = { RobotoMono = "RobotoMono" },
		TextXAlignment = { Left = "Left" },
		ZIndexBehavior = { Sibling = "Sibling" },
		UserInputType = { Touch = "Touch" },
	}

	local env = {
		assert = assert,
		coroutine = coroutine,
		error = error,
		getmetatable = getmetatable,
		ipairs = ipairs,
		math = math,
		next = next,
		pairs = pairs,
		pcall = pcall,
		select = select,
		setmetatable = setmetatable,
		string = string,
		table = table,
		tonumber = tonumber,
		tostring = tostring,
		type = type,
		game = mockGame,
		workspace = mockWorkspace,
		task = mockTask,
		Enum = mockEnum,
		Instance = {
			new = function(className: string, parent: any?)
				local obj = makeInstance(className)
				obj.Parent = parent
				return obj
			end,
		},
		Color3 = {
			fromHex = function(hex: string)
				return hex
			end,
		},
		UDim = {
			new = function(s: number, o: number)
				return { Scale = s, Offset = o }
			end,
		},
		UDim2 = {
			new = function(xs: number, xo: number, ys: number, yo: number)
				return { xs, xo, ys, yo }
			end,
			fromOffset = function(x: number, y: number)
				return { 0, x, 0, y }
			end,
			fromScale = function(x: number, y: number)
				return { x, 0, y, 0 }
			end,
		},
		Vector2 = {
			new = function(x: number, y: number)
				return { X = x, Y = y }
			end,
		},
		require = function(path: string)
			if path == "./HudModel" then
				return HudModel
			end
			error("Unexpected require: " .. path)
		end,
	}

	local source = fs.readFile("src/client/Hud/HudController.luau")
	local bytecode = luau.compile(source)
	local chunk = luau.load(bytecode, {
		debugName = "HudController.luau",
		environment = env,
	})

	harness = {
		controller = chunk(),
		coreHealthEnabled = initialCoreHealth,
		failGet = 0,
		failSet = 0,
		setCalls = {},
		getCalls = 0,
		maxConcurrentWorkers = 0,
		lastWaitDelay = 0,
		activeWorkers = function()
			pruneTasks()
			return #tasks
		end,
		setLocalPlayerPresent = function(present: boolean)
			localPlayerPresent = present
		end,
		stepTime = function(seconds: number)
			local target = now + seconds
			while true do
				pruneTasks()
				local nextEntry: TaskEntry? = nil
				for _, entry in tasks do
					if entry.wakeAt <= target then
						if nextEntry == nil or entry.wakeAt < nextEntry.wakeAt then
							nextEntry = entry
						end
					end
				end
				if not nextEntry then
					break
				end
				now = nextEntry.wakeAt
				local ok, err = coroutine.resume(nextEntry.thread)
				if not ok then
					error(err, 0)
				end
				trackPeak()
			end
			now = target
		end,
	}

	return harness
end

local suite: TestKit.Suite = {}

suite["preserves originally-enabled and originally-disabled CoreGui health across start and stop"] = function()
	local enabledH = createHarness(true)
	enabledH.controller.start()
	TestKit.equal(enabledH.coreHealthEnabled, false, "start disables stock bar")
	enabledH.controller.stop()
	TestKit.equal(enabledH.coreHealthEnabled, true, "stop restores originally-enabled bar")
	enabledH.controller.stop()
	TestKit.equal(enabledH.coreHealthEnabled, true, "repeated stop is idempotent")
	TestKit.equal(enabledH.activeWorkers(), 0, "no lingering workers after clean restore")

	local disabledH = createHarness(false)
	disabledH.controller.start()
	TestKit.equal(disabledH.coreHealthEnabled, false, "start keeps stock bar disabled")
	disabledH.controller.stop()
	TestKit.equal(disabledH.coreHealthEnabled, false, "stop restores originally-disabled bar")
	TestKit.equal(disabledH.activeWorkers(), 0, "no lingering workers when already restored")
end

suite["HUD-01: failed restart with missing LocalPlayer preserves pending restore worker"] = function()
	local h = createHarness(true)
	h.controller.start()
	TestKit.equal(h.coreHealthEnabled, false)

	-- Stop while SetCoreGuiEnabled fails, leaving a pending restore worker.
	h.failSet = 2
	h.controller.stop()
	TestKit.equal(h.coreHealthEnabled, false, "restore failed initially")
	TestKit.equal(h.activeWorkers(), 1, "one restore worker active")

	-- Failed restart (missing LocalPlayer) must NOT cancel the pending restore worker.
	h.setLocalPlayerPresent(false)
	h.controller.start()
	TestKit.equal(h.activeWorkers(), 1, "failed start preserves pending restore worker")

	-- Advance until CoreGui recovers; original enabled=true preference must be restored.
	h.stepTime(10)
	TestKit.equal(h.coreHealthEnabled, true, "restore completes after failed start")
	TestKit.equal(h.activeWorkers(), 0, "worker exits cleanly after restoring")
end

suite["HUD-02: recovery past the old 20-retry window restores with a single capped-backoff worker"] = function()
	local h = createHarness(true)
	h.controller.start()
	TestKit.equal(h.coreHealthEnabled, false)

	-- Fail 25 consecutive restore calls (past the old 20-retry cap); succeed on attempt 26.
	h.failSet = 25
	h.controller.stop()
	TestKit.equal(h.activeWorkers(), 1, "exactly one restore worker spawned")

	-- Repeated stop() calls must remain idempotent and never spawn competing workers.
	h.controller.stop()
	h.controller.stop()
	TestKit.equal(h.maxConcurrentWorkers, 1, "never more than one worker concurrently")

	-- Step through backoff intervals until attempt 26 succeeds.
	h.stepTime(120)
	TestKit.equal(h.coreHealthEnabled, true, "stock bar restored after 25 failures")
	TestKit.truthy(h.lastWaitDelay <= 4.0 + 1e-6, "exponential backoff stays capped at 4.0s")
	TestKit.equal(h.activeWorkers(), 0, "restore worker exits once applied")
	TestKit.equal(h.maxConcurrentWorkers, 1, "at most one worker existed across entire recovery")
end

suite["HUD-02: successful restart cancels old restore worker and preserves original snapshot"] = function()
	local h = createHarness(true)
	h.controller.start()
	TestKit.equal(h.coreHealthEnabled, false)

	-- Leave a restore worker pending after stop().
	h.failSet = 1
	h.controller.stop()
	TestKit.equal(h.activeWorkers(), 1, "pending restore worker")

	local getCallsBeforeRestart = h.getCalls
	-- Successful restart must cancel the old restore worker and NOT recapture false as original.
	h.controller.start()
	TestKit.equal(h.coreHealthEnabled, false, "new session keeps bar disabled")
	TestKit.equal(h.getCalls, getCallsBeforeRestart, "did not overwrite original snapshot")

	-- Stepping timers must never let the cancelled restore worker re-enable the bar mid-session.
	h.stepTime(20)
	TestKit.equal(h.coreHealthEnabled, false, "old restore worker cannot override active session")

	-- Stopping the new session restores the ORIGINAL enabled=true preference.
	h.controller.stop()
	TestKit.equal(h.coreHealthEnabled, true, "original enabled=true restored after restart")
	TestKit.equal(h.activeWorkers(), 0, "no lingering workers")
end

return suite
