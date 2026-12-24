--!strict
--[[
	The one HUD. It builds the widgets into frames the layout model places, runs them from a single frame loop, and owns
	the menus beside them (settings, shrines, photo mode, the layout editor). It draws what the server publishes and
	what CombatActions says; it decides nothing.

	Built once, when the player presses PLAY, and kept for the whole session: nothing in it belongs to a body, since every
	widget reads the character afresh each frame, so a respawn or a reset adds and leaves nothing.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local AbilityBar = require("./Widgets/AbilityBar")
local AwakeningConfig = require(ReplicatedStorage.Shared.Config.Awakening)
local AwakeningMeter = require("./Widgets/AwakeningMeter")
local Banner = require("./Widgets/Banner")
local ClashFx = require("../Feedback/ClashFx")
local ClassPicker = require("../Menu/ClassPicker")
local CombatActions = require("../CombatActions")
local CombatLock = require(ReplicatedStorage.Shared.CombatLock)
local Compass = require("./Widgets/Compass")
local CrowdFx = require("../World/CrowdFx")
local DamageArc = require("./Widgets/DamageArc")
local DeviceClass = require("../DeviceClass")
local DuelHud = require("./DuelHud")
local DuelShots = require("../Duel/DuelShots")
local DuelState = require("../Duel/DuelState")
local EyeOverlay = require("./EyeOverlay")
local Features = require(ReplicatedStorage.Shared.Config.Features)
local Fighters = require("../Feedback/Fighters")
local FirstPerson = require("../Feedback/FirstPerson")
local HitTick = require("./HitTick")
local HubHud = require("./HubHud")
local HubLife = require("../World/HubLife")
local HudKit = require("./HudKit")
local HudLayoutModel = require("./HudLayoutModel")
local Input = require("../Input")
local KoFx = require("../Feedback/KoFx")
local KoScreen = require("./KoScreen")
local LayoutEditor = require("./LayoutEditor")
local LeadersPanel = require("./LeadersPanel")
local LevelToast = require("./LevelToast")
local Ms = require(ReplicatedStorage.Shared.Ms)
local NametagController = require("./NametagController")
local Palette = require("./Palette")
local Panel = require("./Panel")
local PeaceModel = require("./PeaceModel")
local PhotoMode = require("./PhotoMode")
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local Profile = require("../Profile")
local ProfilePanel = require("./ProfilePanel")
local Rail = require("./Rail")
local Requests = require("../Requests")
local Reticle = require("./Reticle")
local SettingsPanel = require("../Settings/SettingsPanel")
local SettingsStore = require("../Settings/SettingsStore")
local SfxController = require("../Audio/SfxController")
local SoftTarget = require("../Feedback/SoftTarget")
local Telemetry = require("./Widgets/Telemetry")
local Timings = require(ReplicatedStorage.Shared.Config.Timings)
local TouchControls = require("./TouchControls")
local TravelPanel = require("./TravelPanel")
local Tutorial = require("../Tutorial/Tutorial")
local UltModeRules = require(ReplicatedStorage.Shared.UltModeRules)
local Vitals = require("./Widgets/Vitals")
local WardrobePanel = require("./WardrobePanel")
local World = require("../World")

export type Options = {
	touch: boolean, -- the player chose touch controls (or has nothing else)
	controls: Input.Controls,
	keyOf: (action: string) -> string,
	-- hear a server-to-client remote of Net/Contract
	listen: (remote: string, handler: (any) -> ()) -> (),
}

local Hud = {}

local started = false
local frames: { [string]: GuiObject } = {}
local scales: { [string]: UIScale } = {}
local layout: HudLayoutModel.LayoutState = HudLayoutModel.new("Desktop")
local startingPreset: HudLayoutModel.PresetName = "Desktop"
local settingsPanel: Panel.Panel? = nil
local travel: TravelPanel.Travel? = nil
local banner: Banner.Banner? = nil
local specialKey = "Awakening" -- what the player calls the key of the special
local abilityBar: AbilityBar.AbilityBar? = nil
local meter: AwakeningMeter.Meter? = nil
local keyOf: ((action: string) -> string)? = nil
local menuScreen: ScreenGui? = nil
local levelToast: LevelToast.Show? = nil
local opens: { [string]: () -> () } = {} -- what each menu action opens, beside the older ones below
local touchControls = false
local lessons: Tutorial.Tutorial? = nil
local quiet = 0 -- how far the combat plates have stepped back (Hud/PeaceModel)

local function viewport(): Vector2
	local camera = workspace.CurrentCamera
	local size = if camera then camera.ViewportSize else Vector2.new(1280, 720)
	local top = GuiService:GetGuiInset()
	return Vector2.new(math.max(1, size.X), math.max(1, size.Y - top.Y))
end

local function hudScale(): number
	return SettingsStore.get("hudScale") / 100
end

local function apply()
	local size = viewport()
	for id, frame in frames do
		local w = HudLayoutModel.clampToScreen(layout.widgets[id], size.X, size.Y, hudScale())
		frame.AnchorPoint = Vector2.new(w.anchorX, w.anchorY)
		frame.Position = UDim2.fromScale(w.posX, w.posY)
		frame.Size = UDim2.fromOffset(w.width, w.height)
		scales[id].Scale = HudLayoutModel.pixelScale(w, size.X, size.Y, hudScale());
		(frame :: CanvasGroup).GroupTransparency = 1 - w.opacity * PeaceModel.opacity(id, quiet)
		-- in the editor a hidden widget is still there to be shown again
		frame.Visible = w.visible or LayoutEditor.isOpen()
	end
end

-- The frame of a widget, and the content frame inside it, below the room it keeps for what stands on top.
local function holder(screen: ScreenGui, id: string): Frame
	local group = Instance.new("CanvasGroup")
	group.Name = id
	group.BackgroundTransparency = 1
	group.Parent = screen
	frames[id] = group
	scales[id] = HudKit.scale(group)
	local lift = HudLayoutModel.lift(id)
	return HudKit.frame(group, "Content", UDim2.fromOffset(0, lift), UDim2.new(1, 0, 1, -lift))
end

local function announce(state: Profile.State, first: boolean)
	local event = state.event
	local show = banner
	if first or not event or not show then
		return
	end
	if event.kind == "shrine" then
		show.show({
			title = event.title or "",
			line = string.format("Shrine found   +%d XP", event.amount or 0),
			color = Palette.GOLD,
			cue = "UiDiscover",
		})
	elseif event.kind == "practice" then
		show.show({
			title = event.title or "",
			line = string.format("Learned   +%d XP", event.amount or 0),
			color = Palette.GOLD,
			cue = "UiDiscover",
		})
	elseif event.kind == "treasure" then
		show.show({
			title = event.title or "",
			line = string.format("+%d XP", event.amount or 0),
			color = Palette.EMBER,
		})
	end
	if (event.levels or 0) > 0 then
		if levelToast then
			levelToast(
				state.level,
				event.levels or 0,
				event.opened or {},
				state.classId or "InfernoBrawler"
			)
		end
	end
	if event.kind == "run" then
		show.show({
			title = ProfilePanel.time(event.amount),
			line = if event.best then "Your best yet" else "Course finished",
			color = if event.best then Palette.GOLD else Palette.EMBER,
			cue = "UiConfirm",
		})
	end
	if event.kind == "title" or event.kind == "aura" then
		local xp = event.amount or 0
		show.show({
			title = event.title or "",
			line = (if event.kind == "title"
				then "A new title, for the wardrobe"
				else "A new drop colour, for the wardrobe") .. (if xp > 0
				then string.format("   +%d XP", xp)
				else ""),
			color = Palette.GOLD,
			cue = "UiDiscover",
		})
	end
end

local function openPhoto()
	local screen = menuScreen
	if not screen then
		return
	end
	if PhotoMode.isOpen() then
		PhotoMode.close()
		return
	end
	Panel.closeAll()
	local reason = PhotoMode.blocked()
	if reason ~= nil or PhotoMode.open(screen) == false then
		SfxController.play("UiDenied")
		if banner and reason then
			banner.show({ title = reason, color = Palette.CRIMSON, holdMs = 900 })
		end
	end
end

-- A menu key was pressed (Config/Input's `ui` actions).
function Hud.menu(action: string)
	if not started or LayoutEditor.isOpen() then
		return
	end
	if action == "Photo" then
		openPhoto()
	elseif PhotoMode.isOpen() then
		return
	elseif action == "Settings" and settingsPanel then
		settingsPanel.toggle()
	elseif action == "Travel" and travel then
		travel.panel.toggle()
	elseif opens[action] then
		opens[action]()
	end
end

-- Why nothing about the fighter may be changed right now, in words, or nil.
local function busy(): string?
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (character and humanoid) then
		return "You are down"
	end
	return CombatLock.reason(
		CombatLock.read(character, humanoid.Health > 0, workspace:GetServerTimeNow())
	)
end

-- Is there nothing here that the combat plates are needed for?
local function calm(): boolean
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (character and root and root:IsA("BasePart")) or LayoutEditor.isOpen() then
		return false
	end
	local now = workspace:GetServerTimeNow()
	local facts = CombatLock.read(character, true, now)
	local actedAt, holding = CombatActions.activity()
	local velocity = root.AssemblyLinearVelocity
	local health, most =
		character:GetAttribute("CombatHealth"), character:GetAttribute("CombatMaxHealth")
	return PeaceModel.calm({
		on = SettingsStore.get("quietHud") == true,
		peaceful = CombatLock.isPeaceful(character, now),
		idle = facts.combatState == nil or facts.combatState == "Idle",
		engaged = facts.duel == true
			or facts.domain == true
			or facts.dropState == "Diving"
			or (facts.awakeningUntil or 0) > now,
		holding = holding,
		speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude,
		sinceActed = os.clock() - actedAt,
		hurt = type(health) == "number" and type(most) == "number" and health < most,
	})
end

-- How long until the class may be changed: what is left, and of how much. In a duel there is no number.
local swappedAt = -math.huge
local function swapWait(): (number, number)
	local character = Players.LocalPlayer.Character
	if not character then
		return 0, 1
	end
	local now = workspace:GetServerTimeNow()
	local facts = CombatLock.read(character, true, now)
	if facts.duel then
		return math.huge, 1
	end
	local left, whole = CombatLock.leftMs(facts) / 1000, Ms.seconds(Timings.outOfCombatMs)
	local power = (facts.awakeningUntil or 0) - now
	if power > left then
		left, whole = power, AwakeningConfig.durationSeconds
	end
	local again = Ms.seconds(Timings.classSwitchMs) - (os.clock() - swappedAt)
	if again > left then
		left, whole = again, Ms.seconds(Timings.classSwitchMs)
	end
	return left, whole
end

-- Does something else have the player's hands: the layout editor or photo mode? Then no key fights.
function Hud.holdsInput(): boolean
	return LayoutEditor.isOpen() or PhotoMode.isOpen() or ClassPicker.isOpen()
end

-- The lessons from the start menu: `asked` for by its button, or by nobody, and then only somebody who chose their first
-- class a moment ago (`new`) is asked, once they have landed.
function Hud.teach(asked: boolean, new: boolean)
	if lessons and asked then
		lessons.start(1, false, new)
	elseif lessons and new then
		lessons.offer()
	end
end

-- Read bindings again, after one changed.
function Hud.refreshKeys()
	local names = keyOf
	if names and abilityBar and meter then
		abilityBar.setKeys(names)
		local named = names("Awaken")
		specialKey = if named ~= "" then named else "Awakening"
		meter.setKey(if touchControls then "" else names("Awaken"))
	end
end

local function resetLayout()
	layout = HudLayoutModel.new(startingPreset)
	SettingsStore.setLayout({})
	apply()
end

function Hud.start(options: Options): boolean
	if started then
		return true
	end
	local player = Players.LocalPlayer
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return false
	end
	started = true
	keyOf = options.keyOf
	touchControls = options.touch
	local class = DeviceClass.current()
	startingPreset = if options.touch
		then HudLayoutModel.presetFor(if class == "Desktop" then "Phone" else class)
		else "Desktop"
	local size = viewport()
	layout = (HudLayoutModel.deserialize(SettingsStore.layout(), size.X, size.Y, startingPreset))

	local screen = HudKit.screen(playerGui, "ElementalHud", 5, true)
	local menus = HudKit.screen(playerGui, "ElementalMenus", 20, true)
	menuScreen = menus

	local steps: { (dt: number) -> () } = {}
	table.insert(steps, Vitals.build(holder(screen, "HealthHeader")).step)
	local bar = AbilityBar.build(
		holder(screen, "AbilityStack"),
		if options.touch then options.controls else nil
	)
	abilityBar = bar
	table.insert(steps, bar.step)
	local built = AwakeningMeter.build(holder(screen, "AwakeningMeter"))
	meter = built
	table.insert(steps, built.step)
	if options.touch then
		for _, id in TouchControls.IDS do
			TouchControls.build(holder(screen, id), id, options.controls)
		end
	end

	local ko = KoScreen.build(menus)
	table.insert(steps, ko.step)
	options.listen("KoHappened", ko.show)
	local compassFrame =
		HudKit.frame(screen, "Compass", UDim2.new(0.5, 0, 0, 6), UDim2.new(0.34, 0, 0, 46))
	compassFrame.AnchorPoint = Vector2.new(0.5, 0)
	local telemetryFrame =
		HudKit.frame(screen, "Telemetry", UDim2.new(1, -14, 0, 6), UDim2.fromOffset(240, 16))
	telemetryFrame.AnchorPoint = Vector2.new(1, 0)
	table.insert(steps, Telemetry.build(telemetryFrame).step)
	local bannerFrame =
		HudKit.frame(screen, "BannerPlace", UDim2.new(0.5, 0, 0, 74), UDim2.fromOffset(460, 66))
	bannerFrame.AnchorPoint = Vector2.new(0.5, 0)
	local notices = Banner.build(bannerFrame)
	banner = notices
	options.listen("ClassRefusalHappened", function(answer)
		SfxController.play("UiDenied")
		notices.show({
			title = "Not now",
			line = tostring(answer.reason),
			color = Palette.CRIMSON,
			holdMs = 1400,
		})
	end)
	-- a new way of moving is announced with how to use it (Config/UltModes)
	local ridden: unknown = nil
	table.insert(steps, function()
		local character = Players.LocalPlayer.Character
		local id = if character then character:GetAttribute(UltModeRules.MODE) else nil
		if id ~= ridden then
			ridden = id
			if id then
				local mode = UltModeRules.modeOf(Players.LocalPlayer:GetAttribute("ClassId"))
				notices.show({
					title = mode.name,
					line = string.format(mode.hint, specialKey),
					color = Palette.GOLD,
					holdMs = 3200,
				})
			end
		end
	end)
	CombatActions.onDenied(function(action)
		if action == "Charge" then
			notices.show({ title = "Fully charged", color = Palette.GOLD, holdMs = 700 })
		end
	end)

	local curtainScreen = HudKit.screen(playerGui, "ElementalCurtain", 90, false)
	local curtain = HudKit.frame(
		curtainScreen,
		"Curtain",
		UDim2.new(),
		UDim2.fromScale(1, 1),
		Color3.new(0, 0, 0),
		1
	)

	if Features.world then
		table.insert(steps, Compass.build(compassFrame).step)
		local shrines = TravelPanel.build(menus, curtain)
		travel = shrines
		table.insert(steps, shrines.step)
		World.BiomeController.onEnter(function(name, title)
			-- a duel names its own ring
			if name ~= "Vista" and name ~= "Valley" and not DuelState.mine() then
				notices.show({ title = string.upper(title), color = Palette.EMBER })
			end
		end)
	end
	local settings, turnTo = SettingsPanel.build(menus, {
		keyOf = options.keyOf,
		touch = options.touch,
		resetLayout = resetLayout,
		learn = function(from, only)
			if lessons then
				lessons.start(from, only)
			end
		end,
		editLayout = function()
			CombatActions.releaseAll()
			LayoutEditor.open({
				screen = menus,
				frames = frames,
				state = function()
					return layout
				end,
				setState = function(state)
					layout = state
				end,
				viewport = viewport,
				hudScale = hudScale,
				apply = apply,
				done = function()
					SettingsStore.setLayout(HudLayoutModel.serialize(layout) :: any)
					apply()
				end,
			})
			apply()
		end,
	})
	settingsPanel = settings

	levelToast = LevelToast.build(screen)
	local wardrobe = WardrobePanel.build(menus)
	table.insert(steps, wardrobe.step)
	local profile = ProfilePanel.build(menus)
	opens.Wardrobe = wardrobe.panel.toggle
	opens.Profile = profile.toggle
	opens.Slots = function()
		if ClassPicker.isOpen() then
			ClassPicker.close()
			return
		end
		Panel.closeAll()
		CombatActions.releaseAll()
		ClassPicker.open(playerGui, { first = false, blocked = busy, done = function() end })
	end
	local function item(icon: string, name: string, action: string): Rail.Entry
		return {
			icon = icon,
			name = name,
			press = function()
				Hud.menu(action)
			end,
			key = function()
				return if options.touch then "" else options.keyOf(action)
			end,
		}
	end
	local rail = Rail.build(screen, {
		item("Profile", "Profile", "Profile"),
		item("Wardrobe", "Wardrobe", "Wardrobe"),
		item("Slots", "Fighters", "Slots"),
		item("Home", "Return to hub", "Home"),
		item("View", "First person", "View"),
		item("Leaders", "Leaderboard", "Leaders"),
		item("Spectate", "Watch a duel", "Spectate"),
		item("Audio", "Audio", "Audio"),
		item("Settings", "Settings", "Settings"),
	})
	rail.fit()
	-- the wait before another class, round the button that changes it
	table.insert(steps, function()
		local left, whole = swapWait()
		rail.cool(
			"Fighters",
			math.clamp(left / whole, 0, 1),
			if left < math.huge then math.max(0, left) else 0
		)
	end)
	local playing: string? = nil
	Profile.onChanged(function(state)
		if playing ~= nil and state.classId ~= playing then
			swappedAt = os.clock()
		end
		playing = state.classId
	end)
	opens.Home = function()
		if not travel then
			return
		end
		local reason = travel.home()
		if reason then
			notices.show({
				title = "Not now",
				line = reason,
				color = Palette.CRIMSON,
				holdMs = 1400,
			})
		end
	end
	table.insert(steps, function(dt)
		local before = quiet
		quiet = PeaceModel.step(quiet, calm(), dt)
		if quiet ~= before then
			for id in PeaceModel.LEFT do
				local frame, w = frames[id], layout.widgets[id]
				if frame and w then
					(frame :: CanvasGroup).GroupTransparency = 1
						- w.opacity * PeaceModel.opacity(id, quiet)
				end
			end
		end
	end)
	local leaders = LeadersPanel.build(menus)
	table.insert(steps, leaders.step)
	opens.Leaders = leaders.panel.toggle
	opens.View = FirstPerson.toggle
	opens.Lock = function()
		SfxController.play(if SoftTarget.toggle() then "UiConfirm" else "UiToggle")
	end
	FirstPerson.onChanged(function(on)
		rail.mark("First person", on)
	end)
	FirstPerson.start()
	KoFx.onCollapse(function(_, own)
		if own then
			FirstPerson.suspend("Fall", true) -- a fall is seen from outside, until the next life
		end
	end)
	table.insert(steps, Reticle.build(screen))
	ClashFx.build(screen)
	table.insert(steps, DuelHud.build(screen).step)
	local hub = HubHud.build(screen)
	table.insert(steps, hub.step)
	opens.Emotes = hub.toggleEmotes
	opens.Spectate = function()
		Panel.closeAll()
		local character = Players.LocalPlayer.Character
		if character and character:GetAttribute("OnRim") ~= nil then
			Requests.fire("HubRequest", { action = "Home" })
		elseif DuelShots.isWatching() then
			DuelShots.leave()
		elseif #DuelHud.state().duels > 0 and busy() == nil and DuelState.mine() == nil then
			-- to a gallery over the ring, in the flesh; in the middle of something, only through the camera
			Requests.fire("HubRequest", { action = "Rim" })
			task.delay(Ms.seconds(Timings.rimAnswerMs), function()
				local body = Players.LocalPlayer.Character
				if body and body:GetAttribute("OnRim") ~= nil then
					notices.show({
						title = "The gallery",
						line = "Cheer with a gesture; press again to go home",
						color = Palette.GOLD,
						holdMs = 1800,
					})
				elseif not DuelShots.isWatching() then
					DuelShots.next() -- no gallery to be had: through the camera, then
				end
			end)
		elseif #DuelHud.state().duels > 0 then
			DuelShots.next()
		else
			notices.show({ title = "Nobody is fighting", color = Palette.EMBER, holdMs = 900 })
		end
	end
	local shrines = travel
	local taught = Tutorial.build(screen, {
		keyOf = options.keyOf,
		touch = options.touch,
		open = {
			Fighters = ClassPicker.isOpen,
			Travel = function()
				return shrines ~= nil and shrines.panel.isOpen()
			end,
			Wardrobe = wardrobe.panel.isOpen,
			Profile = profile.isOpen,
		},
	})
	lessons = taught
	table.insert(steps, function(dt)
		taught.step(dt)
		-- the announcements begin below the sheet where both want the same place
		bannerFrame.Position = UDim2.new(0.5, 0, 0, math.max(74, taught.bottom() + 10))
	end)
	local eyes = HudKit.screen(playerGui, "ElementalEyes", 3, false)
	local overlay = EyeOverlay.build(eyes)
	table.insert(steps, overlay.step)
	-- round the true middle of the screen, where the camera looks, not the middle under the top bar
	local aim = HudKit.screen(playerGui, "ElementalAim", 4, false)
	local arcs, tick = DamageArc.build(aim), HitTick.build(aim)
	table.insert(steps, arcs.step)
	table.insert(steps, tick.step)
	options.listen("CombatHappened", function(event)
		if Presentation.check(event) then
			arcs.onEvent(event, Fighters.characterOf)
			tick.onEvent(event)
		end
		overlay.onEvent(event, Fighters.characterOf)
		CrowdFx.onEvent(event, Fighters.characterOf)
		HubLife.onEvent(event, Fighters.characterOf)
		hub.onEvent(event)
		taught.onEvent(event)
	end)
	opens.Audio = function()
		turnTo("Audio")
		settings.open()
	end

	if options.touch then
		-- no keys to open the menus with
		for i, entry in { { "Settings", "MENU" }, { "Travel", "SHRINES" } } do
			if entry[1] == "Travel" and not Features.world then
				continue
			end
			local open = HudKit.button(
				screen,
				entry[1] .. "Open",
				entry[2],
				UDim2.new(1, -14 - i * 82, 0, 26),
				UDim2.fromOffset(76, 30),
				function()
					Hud.menu(entry[1])
				end
			)
			open.TextSize = 11
		end
	end

	PhotoMode.start(function(open)
		screen.Enabled = not open
		aim.Enabled = not open
		if open then
			CombatActions.releaseAll()
		end
	end)
	RunService.RenderStepped:Connect(function(dt)
		for _, step in steps do
			step(dt)
		end
	end)
	local camera = workspace.CurrentCamera
	local function fit()
		apply()
		local now = viewport()
		settings.fit(now)
		if travel then
			travel.panel.fit(now)
		end
		wardrobe.panel.fit(now)
		profile.fit(now)
		leaders.panel.fit(now)
		taught.fit(now)
		rail.fit()
	end
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	end
	UserInputService.WindowFocusReleased:Connect(CombatActions.releaseAll)
	SettingsStore.onChanged(function(values, changed)
		if changed == "layout" then
			local now = viewport()
			layout = (
				HudLayoutModel.deserialize(SettingsStore.layout(), now.X, now.Y, startingPreset)
			)
		end
		telemetryFrame.Visible = values.telemetry
		compassFrame.Visible = values.compass
		apply()
	end)
	Profile.onChanged(announce)
	NametagController.start()
	Hud.refreshKeys()
	fit()
	return true
end

return Hud
