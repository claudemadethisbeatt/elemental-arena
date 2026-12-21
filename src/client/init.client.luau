--!strict
-- Client entry point: the only LocalScript. Waits for the server's remotes, then wires input to requests:
-- physical input (Input) -> semantic action (Shared/InputMap) -> numbered request (Requests).
-- Combat feedback (Feedback/) draws what the server publishes; the health and state HUD is Hud/ (Developer 2).
-- The camera and the ability slots are added in Phase 1 (docs/DEVELOPMENT_ROADMAP.md).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DeviceClass = require(script.DeviceClass)
local FeedbackController = require(script.Feedback.FeedbackController)
local HudController = require(script.Hud.HudController)
local Input = require(script.Input)
local Profile = require(script.Profile)
local Requests = require(script.Requests)
local World = require(script.World)

local shared = ReplicatedStorage:WaitForChild("Shared")
local Contract = require(shared:WaitForChild("Net"):WaitForChild("Contract"))
local Features = require(shared:WaitForChild("Config"):WaitForChild("Features"))
local InputConfig = require(shared:WaitForChild("Config"):WaitForChild("Input"))
local InputMap = require(shared:WaitForChild("InputMap"))

-- One line saying which device class this client is, to check against the Studio device emulator (STUDIO_TEST_PLAN).
task.spawn(function()
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end
	local class, facts = DeviceClass.current()
	print(
		string.format(
			"[device] %s (touch %s, keyboard %s, mouse %s, viewport %dx%d)",
			class,
			tostring(facts.touch),
			tostring(facts.keyboard),
			tostring(facts.mouse),
			facts.viewportWidth,
			facts.viewportHeight
		)
	)
end)

local remotes = ReplicatedStorage:WaitForChild("Remotes", 30)
if not remotes then
	warn("[Client] ReplicatedStorage.Remotes did not appear within 30 s; did the server start?")
	return
end

-- Replication of the folder's children is not atomic, so wait for each remote, not just the folder.
for name in Contract.remotes do
	local remote = remotes:WaitForChild(name, 10)
	if not (remote and remote:IsA("RemoteEvent")) then
		warn("[Client] missing remote: " .. name)
		return
	end
end

Requests.start(remotes:FindFirstChild("ActionRequest") :: RemoteEvent)
FeedbackController.start(remotes:FindFirstChild("CombatHappened") :: RemoteEvent)
Profile.start()
if Features.world then
	World.start()
	Profile.onChanged(function(state)
		World.setProfile(state.treasures, state.event)
	end)
end
-- One HUD at a time. With the start menu, PLAY builds Hud/HudLayoutController (Developer 2's layout); without it
-- the base HUD runs from the start.
if not Features.startMenu then
	HudController.start()
end
local map = InputMap.new(InputConfig)

-- The direction the player is moving in (camera-relative input already applied), for a dash. nil when
-- they are standing still: the server then dashes the way the character faces.
local function moveAim(): Vector3?
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.MoveDirection.Magnitude > 0.1 then
		return humanoid.MoveDirection.Unit
	end
	return nil
end

-- Where the camera looks, level with the ground, for an ability. nil when it looks straight up or down.
local function lookAim(): Vector3?
	local camera = workspace.CurrentCamera
	if camera then
		local look = camera.CFrame.LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		if flat.Magnitude > 0.1 then
			return flat.Unit
		end
	end
	return nil
end

-- A release the server never took (dropped by the rate limit under a burst of presses) would keep a charge planted
-- until the bar fills, or a block raised. While the character still shows the held state after a release, send the
-- release again a few times, unless the same action was pressed again meanwhile. A late extra release is refused by
-- the server and changes nothing.
local RELEASE_RETRY_SECONDS = 0.4
local RELEASE_RETRIES = 3
local HELD: { [string]: { start: string, state: string } } = {
	ChargeEnd = { start = "ChargeStart", state = "Charging" },
	BlockEnd = { start = "BlockStart", state = "Blocking" },
}
local heldInput: { [string]: number } = { ChargeEnd = 0, BlockEnd = 0 } -- bumped by every press and release

local function retryRelease(release: string)
	heldInput[release] += 1
	local mine = heldInput[release]
	local state = HELD[release].state
	task.spawn(function()
		for _ = 1, RELEASE_RETRIES do
			task.wait(RELEASE_RETRY_SECONDS)
			if heldInput[release] ~= mine then
				return
			end
			-- The state can lag the release by more than one wait: keep looking through the window, send on a match.
			local character = Players.LocalPlayer.Character
			if character and character:GetAttribute("CombatState") == state then
				Requests.send(release)
			end
		end
	end)
end

-- The requests the start menu's HUD (Hud/HudLayoutController, on the same keys) sends itself, with its own
-- prediction. Sending them here too would ask the server twice for one press. Block and Charge are not the
-- HUD's, so they still come from here.
local HUD_SENDS: { [string]: boolean } =
	{ LightAttack = true, Dash = true, Ability = true, Awaken = true }

-- The one place an intent becomes a request: physical input and on-screen controls both end here.
local function onIntent(action: string, phase: "press" | "release")
	local request = map.requestFor(action, phase)
	if request and not (Features.startMenu and HUD_SENDS[request]) then
		local aim = if request == "Dash"
			then moveAim()
			elseif request == "Ability" then lookAim()
			else nil
		Requests.send(request, aim, if request == "Ability" then map.slotFor(action) else nil)
		if HELD[request] then
			retryRelease(request)
		else
			for release, held in HELD do
				if held.start == request then
					heldInput[release] += 1
				end
			end
		end
	end
end

-- shortcut: the HUD takes these controls later in this branch (one input owner for keys and touch).
local _controls = Input.start(map.resolve, onIntent)

-- Studio test hook (docs/STUDIO_TEST_PLAN.md S3).
Players.LocalPlayer:SetAttribute("ClientReady", true)
print("[Client] ready")

if Features.startMenu then
	require(script.Menu.StartMenuController).start()
end

-- Studio-only chat commands and hotkeys (no-op on live servers; see Dev/StudioDebug.luau)
if Features.levels then
	require(script.Dev.StudioDebug).start()
end
