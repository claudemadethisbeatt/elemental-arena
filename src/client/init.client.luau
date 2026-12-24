--!strict
--[[
	Client entry point: the only LocalScript. It waits for the server's remotes, then starts each part once, in order:

	  physical input (Input) -> semantic action (Shared/InputMap, with the player's own bindings) -> CombatActions, which
	  sends the request (Requests) and plays the move at once, or a menu (Hud).

	What the server publishes comes back as attributes and CombatHappened events and is drawn by Feedback/, Vfx/, the HUD
	and LocalFighter. The profile (Profile) brings the saved settings; Settings/SettingsStore hands them out.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Arrivals = require(script.World.Arrivals)
local Beds = require(script.Audio.Beds)
local Clarity = require(script.Settings.Clarity)
local ClashFx = require(script.Feedback.ClashFx)
local ClassPicker = require(script.Menu.ClassPicker)
local CombatActions = require(script.CombatActions)
local DeviceClass = require(script.DeviceClass)
local Dressing = require(script.Cosmetics.Dressing)
local DuelFx = require(script.Duel.DuelFx)
local DuelState = require(script.Duel.DuelState)
local EmoteFx = require(script.Duel.EmoteFx)
local FeedbackController = require(script.Feedback.FeedbackController)
local FlourishFx = require(script.Feedback.FlourishFx)
local Footsteps = require(script.Audio.Footsteps)
local Graphics = require(script.World.Graphics)
local Hud = require(script.Hud.Hud)
local IdleFx = require(script.Vfx.IdleFx)
local Input = require(script.Input)
local LandingWatch = require(script.LandingWatch)
local LevelFx = require(script.Vfx.LevelFx)
local LoadingScreen = require(script.Menu.LoadingScreen)
local LocalFighter = require(script.LocalFighter)
local Mixer = require(script.Audio.Mixer)
local NametagController = require(script.Hud.NametagController)
local Profile = require(script.Profile)
local RankCrest = require(script.Vfx.RankCrest)
local Requests = require(script.Requests)
local RimFx = require(script.Duel.RimFx)
local SettingsStore = require(script.Settings.SettingsStore)
local SfxController = require(script.Audio.SfxController)
local SlotModel = require(script.Hud.SlotModel)
local SwapFx = require(script.Vfx.SwapFx)
local TargetOutline = require(script.Feedback.TargetOutline)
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
Mixer.start()
SfxController.warm()
Graphics.start()
FeedbackController.start(remotes:FindFirstChild("CombatHappened") :: RemoteEvent)
LocalFighter.start()
Dressing.start()
LevelFx.start()
RankCrest.start()
SwapFx.start()
IdleFx.start()
LandingWatch.start()
CombatActions.start()
TargetOutline.start()
Footsteps.start()

-- Hear a server-to-client remote (Net/Contract). A payload is always a table; anything else is dropped.
local function listen(name: string, handler: (any) -> ())
	local remote = remotes:FindFirstChild(name) :: RemoteEvent
	remote.OnClientEvent:Connect(function(payload: unknown)
		if type(payload) == "table" then
			handler(payload)
		end
	end)
end

DuelFx.start()
EmoteFx.start()
RimFx.start()
FlourishFx.start()
listen("DuelChanged", DuelState.receive)
listen("ClashHappened", function(clash)
	ClashFx.receive(clash)
	DuelFx.clash(clash.phase)
end)

-- Bindings: the shipped ones with the player's on top, rebuilt whenever they change.
local map = InputMap.new(InputConfig)
local function keyOf(action: string): string
	local binding = map.inputFor(action)
	return SlotModel.keyName(if binding then binding.code else nil)
end

-- Every setting, given to whoever acts on it. Runs at start and after each change.
SettingsStore.onChanged(function(values, changed)
	Mixer.setSliders({
		master = values.master,
		sfx = values.sfx,
		ui = values.ui,
		ambience = values.ambience,
		music = values.music,
	})
	Graphics.setPreset(values.graphics)
	Graphics.setGuard(values.autoGuard)
	Clarity.shake = values.screenShake / 100
	Clarity.hitstop = values.hitstop
	Clarity.damageNumbers = values.damageNumbers
	Clarity.enemyVfx = values.enemyVfx / 100
	Clarity.outline = values.outline
	Clarity.reducedMotion = values.reducedMotion
	Players.LocalPlayer:SetAttribute("ReducedMotion", values.reducedMotion)
	NametagController.setAllHidden(not values.nametags)
	RankCrest.setHidden(not values.nametags)
	if changed == nil or changed == "keybinds" then
		map = InputMap.new(InputMap.rebound(InputConfig, SettingsStore.keybinds()))
		Hud.refreshKeys()
	end
end)
SettingsStore.start()
Profile.start()

if Features.world then
	World.start()
	Beds.start()
	Profile.onChanged(function(state, first)
		World.setProfile(state.treasures, if first then nil else state.event)
	end)
end

-- The one place an intent becomes a move or a menu: keys, mouse and on-screen buttons all end here.
local function onIntent(action: string, phase: "press" | "release")
	if phase == "press" then
		Arrivals.skip() -- whatever it is, it comes before a pretty picture
	end
	if map.isUi(action) then
		if phase == "press" then
			Hud.menu(action)
		end
	elseif phase == "release" then
		CombatActions.release(action)
	elseif not Hud.holdsInput() then
		CombatActions.press(action)
	end
end
local controls = Input.start(function(device, code)
	return map.resolve(device, code)
end, onIntent)

local newcomer = false -- they chose their first class between PLAY and the drop
local function play(touch: boolean, learn: boolean)
	Hud.start({ touch = touch, controls = controls, keyOf = keyOf, listen = listen })
	Hud.teach(learn, newcomer)
end

-- Studio test hook (docs/STUDIO_TEST_PLAN.md S3).
Players.LocalPlayer:SetAttribute("ClientReady", true)
print("[Client] ready")

if RunService:IsStudio() then
	-- one line for every asset slot that still waits, instead of one per key
	print("[Assets] " .. require(script.Config.AssetReport))
end

if Features.startMenu then
	require(script.Menu.StartMenuController).start(play, function()
		local parts = {}
		for _, entry in
			{
				{ "LightAttack", "strike" },
				{ "Block", "guard" },
				{ "Dash", "dash" },
				{ "Slide", "slide" },
				{ "Sprint", "sprint" },
				{ "Charge", "charge" },
				{ "Awaken", "awaken" },
				{ "Travel", "shrines" },
				{ "Settings", "settings" },
				{ "Photo", "photo" },
			}
		do
			table.insert(parts, keyOf(entry[1]) .. " " .. entry[2])
		end
		return table.concat(parts, "   ") .. "   SPACE twice leaps"
	end, function(go)
		-- somebody who has never chosen a class does so now, before the first drop
		local state = Profile.get()
		local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
		if state == nil or state.chosen ~= false or playerGui == nil then
			go()
			return
		end
		ClassPicker.open(playerGui, {
			first = true,
			done = function()
				newcomer = true
				go()
			end,
		})
	end)
	task.spawn(LoadingScreen.run)
else
	play((DeviceClass.current()) ~= "Desktop", false)
end

-- Studio-only chat commands and hotkeys (no-op on live servers; see Dev/StudioDebug.luau)
if Features.levels then
	require(script.Dev.StudioDebug).start()
end
