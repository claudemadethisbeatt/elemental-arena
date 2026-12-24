--!strict
--[[
	The lessons, on the screen: a white sheet out of the way of the fight that says what to do now, ticks what was done and goes
	on by itself. Everything is practised live, in the hub and on its training floor, with the moves and the dummy that are
	there anyway; the sheet only listens. It blocks no key and stops nobody.

	Nobody has to. A player who chooses a class for the first time is asked once (`offer`); everybody else starts them, or any
	one of them, from the settings, as often as they like. Every lesson can be passed over and the whole left at any moment.
	It steps aside for a duel and is there again after it.

	Where each signal of Config/Lessons is heard:
	  Walk, Stunned, Meter, Recorded, Journey, AirJump   looked for every frame, on the body and the training floor
	  FightersOpen, TravelOpen and the like              a menu that was shut is open, or the other way round
	  Hit, Fourth, Guarded, Parry, Cast, Dash, Slide...  the server's own events, so that what counts really happened
	  Buffered                                           a press the client kept through the end of a stun (CombatActions)
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AwakeningConfig = require(ReplicatedStorage.Shared.Config.Awakening)
local CombatActions = require("../CombatActions")
local ConserveMotion = require("../Settings/ConserveMotion")
local DuelState = require("../Duel/DuelState")
local HudKit = require("../Hud/HudKit")
local Icons = require("../Hud/Icons")
local LessonRules = require(ReplicatedStorage.Shared.LessonRules)
local Lessons = require(ReplicatedStorage.Shared.Config.Lessons)
local Marker = require("./Marker")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Palette = require("../Hud/Palette")
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local SfxController = require("../Audio/SfxController")
local StylesConfig = require(ReplicatedStorage.Shared.Config.Styles)
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)

export type Options = {
	keyOf: (action: string) -> string,
	touch: boolean,
	-- is that menu open? "Fighters", "Travel", "Wardrobe", "Profile"
	open: { [string]: () -> boolean },
}
export type Tutorial = {
	-- `new`: they have chosen their first class a moment ago, so the lesson about that is done
	start: (from: number?, only: boolean?, new: boolean?) -> (),
	-- ask somebody new, once they stand
	offer: () -> (),
	stop: () -> (),
	isOn: () -> boolean,
	step: (dt: number) -> (),
	onEvent: (event: Presentation.Event) -> (),
	fit: (viewport: Vector2) -> (),
	-- how far down the screen the sheet reaches where the announcements are, 0 when it is not there
	bottom: () -> number,
}

local Tutorial = {}

local PAPER = Palette.PAPER
local WIDE = 348
local TOP, LINE, FOOT = 62, 24, 42 -- the heading, a drill, the buttons
local MOST_DRILLS = 4
local REST_MS = 1100 -- a lesson done is looked at for this long before the next
local END_MS = 6000
local BESIDE = 1280 -- pixels across from which the sheet and an announcement stand side by side
local FOURTH_SECONDS = 1.2 -- between a fourth strike and its hit
-- What the buttons on a touch screen say (Hud/TouchControls); the rest are the round plates and the menu's own.
local TOUCH: { [string]: string } = {
	LightAttack = "STRIKE",
	Block = "GUARD",
	Dash = "DASH",
	Charge = "CHARGE",
	Slide = "the slide plate",
	Ability1 = "the first plate",
	Ability2 = "the second plate",
	Ability3 = "the third plate",
	Awaken = "the Awakening plate",
	Slots = "FIGHTERS, at the left edge",
	Travel = "SHRINES",
	Wardrobe = "the wardrobe, at the left edge",
	Profile = "the profile, at the left edge",
}

-- A drill's text, with the player's own keys in it.
function Tutorial.say(text: string, keyOf: (string) -> string, touch: boolean): string
	return (
		string.gsub(text, "{(%w+)}", function(action)
			local key = if touch then "" else keyOf(action)
			return if key ~= "" then key else TOUCH[action] or action
		end)
	)
end

type Line = { frame: Frame, mark: Icons.Icon, text: TextLabel, count: TextLabel }

function Tutorial.build(screen: ScreenGui, options: Options): Tutorial
	local sheet = HudKit.sheet(screen, "Lessons", UDim2.new(), UDim2.fromOffset(WIDE, TOP + FOOT))
	sheet.Visible = false
	local scale = HudKit.scale(sheet)
	local heading = HudKit.label(
		sheet,
		"Heading",
		"",
		20,
		PAPER.TEXT,
		UDim2.fromOffset(16, 8),
		UDim2.new(1, -90, 0, 26),
		nil,
		HudKit.DISPLAY
	)
	local place = HudKit.label(
		sheet,
		"Place",
		"",
		12,
		PAPER.MUTED,
		UDim2.new(1, -74, 0, 12),
		UDim2.fromOffset(58, 18),
		Enum.TextXAlignment.Right,
		HudKit.STRONG
	)
	local why = HudKit.label(
		sheet,
		"Why",
		"",
		12,
		PAPER.MUTED,
		UDim2.fromOffset(16, 32),
		UDim2.new(1, -32, 0, 28)
	)
	why.TextWrapped = true
	why.TextYAlignment = Enum.TextYAlignment.Top
	local lines: { Line } = {}
	for i = 1, MOST_DRILLS do
		local frame = HudKit.frame(
			sheet,
			"Drill" .. i,
			UDim2.fromOffset(16, TOP + (i - 1) * LINE),
			UDim2.new(1, -32, 0, LINE)
		)
		local text = HudKit.label(
			frame,
			"Text",
			"",
			13,
			PAPER.TEXT,
			UDim2.fromOffset(24, 0),
			UDim2.new(1, -64, 1, 0)
		)
		text.TextWrapped = true
		lines[i] = {
			frame = frame,
			mark = Icons.draw(frame, "Check", UDim2.fromOffset(0, 5), 14, PAPER.TRACK),
			text = text,
			count = HudKit.label(
				frame,
				"Count",
				"",
				12,
				PAPER.FAINT,
				UDim2.new(1, -38, 0, 0),
				UDim2.new(0, 38, 1, 0),
				Enum.TextXAlignment.Right,
				HudKit.STRONG
			),
		}
	end

	local progress: LessonRules.Progress? = nil
	local asking = false -- a question is on the sheet: the offer, or once more
	local fresh = false -- the one who is asked has chosen a class a moment ago
	local again: { from: number?, only: boolean? } = {}
	local wanted = false -- to be asked as soon as they stand
	local marker = Marker.new(screen)
	local turn = 0 -- a new lesson, an end or an offer: what was meant for the last one is not done any more
	local resting = false -- a lesson was done just now
	local viewport = Vector2.new(1280, 720)
	local begin: (from: number?, only: boolean?, new: boolean?) -> ()
	local pass: () -> ()
	local stop: () -> ()
	local feed: (signal: string, amount: number?) -> ()

	local left = HudKit.button(sheet, "Skip", "SKIP THIS ONE", UDim2.new(), UDim2.new(), function()
		SfxController.play("UiClick")
		if asking then
			begin(again.from, again.only, fresh)
		else
			pass()
		end
	end, "plain")
	local right = HudKit.button(sheet, "End", "END LESSONS", UDim2.new(), UDim2.new(), function()
		SfxController.play("UiToggle")
		stop()
	end, "plain")
	left.TextSize, right.TextSize = 12, 12

	-- The sheet stands at the top: beside the rail on a desk, under the compass where fingers need both sides.
	local function arrange(drills: number, tall: number)
		local height = TOP + drills * tall + FOOT
		sheet.Size = UDim2.fromOffset(WIDE, height)
		for i, line in lines do
			line.frame.Position = UDim2.fromOffset(16, TOP + (i - 1) * tall)
			line.frame.Size = UDim2.new(1, -32, 0, tall)
			line.frame.Visible = i <= drills
		end
		local half = (WIDE - 40) / 2
		left.Position, left.Size = UDim2.new(0, 16, 1, -36), UDim2.fromOffset(half, 28)
		right.Position, right.Size = UDim2.new(0, 24 + half, 1, -36), UDim2.fromOffset(half, 28)
		local upright = viewport.X < viewport.Y
		scale.Scale = math.clamp(math.min((viewport.X - 24) / WIDE, viewport.Y / 480), 0.62, 1)
		if options.touch or upright then
			sheet.AnchorPoint = Vector2.new(0.5, 0)
			sheet.Position = UDim2.new(0.5, 0, 0, 56)
		else
			sheet.AnchorPoint = Vector2.zero
			sheet.Position = UDim2.fromOffset(62, 58)
		end
	end

	local function show()
		local now = progress
		local lesson = if now then LessonRules.lesson(now) else nil
		if not (now and lesson) then
			return
		end
		local function words(text: string): string
			return Tutorial.say(text, options.keyOf, options.touch)
		end
		heading.Text = string.upper(lesson.title)
		place.Text = string.format("%d / %d", now.at, #Lessons)
		why.Text = words(lesson.line)
		for i, drill in lesson.drills do
			local line = lines[i]
			local done = LessonRules.isDone(now, i)
			line.text.Text = words(drill.text)
			line.text.TextColor3 = if done then PAPER.FAINT else PAPER.TEXT
			line.mark.tint(if done then PAPER.EMBER else PAPER.TRACK)
			line.count.Text = if drill.count > 1 and not done
				then string.format("%d/%d", math.floor(now.counts[i]), drill.count)
				else ""
		end
		left.Text = "SKIP THIS ONE"
		right.Text = "END LESSONS"
		-- room for a drill that takes two lines
		arrange(#lesson.drills, 30)
	end

	local function arrive()
		if not ConserveMotion.isOn() then
			local rest = sheet.Position
			sheet.Position = rest - UDim2.fromOffset(0, 14)
			HudKit.tween(sheet, 0.25, { Position = rest })
		end
	end

	-- Something to read and nothing to do: the offer, and the end.
	local function say(title: string, text: string, first: string, second: string)
		heading.Text, place.Text, why.Text = title, "", text
		left.Text, right.Text = first, second
		arrange(0, 0)
		sheet.Visible = true
		arrive()
	end

	function stop()
		turn += 1
		progress, asking, wanted, resting, fresh = nil, false, false, false, false
		sheet.Visible = false
		marker.hide()
	end

	local function finish()
		stop()
		say(
			if again.only then "DONE" else "THAT IS ALL OF IT",
			"Two who stand on the pads by the shrine meet in a ring. The lessons stay in the settings.",
			"ONCE MORE",
			"CLOSE"
		)
		asking = true
		local mine = turn
		task.delay(Ms.seconds(END_MS), function()
			if turn == mine then
				stop()
			end
		end)
	end

	function begin(from, only, new)
		stop()
		again = { from = from, only = only }
		progress = LessonRules.new(from, only)
		sheet.Visible = true
		show()
		arrive()
		if new then
			feed("FightersOpen")
			feed("FightersClosed")
		end
	end

	function pass()
		local now = progress
		if not now then
			return
		end
		turn += 1
		resting = false
		if LessonRules.pass(now) == "end" then
			finish()
		else
			show()
			arrive()
		end
	end

	function feed(signal, amount)
		local now = progress
		if not now or resting then
			return
		end
		local news = LessonRules.feed(now, signal, amount)
		show()
		if news == "drill" then
			SfxController.play("UiConfirm")
		elseif news == "lesson" then
			SfxController.play("UiDiscover")
			resting = true
			local mine = turn
			task.delay(Ms.seconds(REST_MS), function()
				if turn == mine then
					pass()
				end
			end)
		end
	end

	------------------------------------------------------------------------------
	-- What the player does
	------------------------------------------------------------------------------

	local before: { [string]: boolean } = {} -- which menus were open
	local walked: Vector3? = nil
	local leaps: unknown = nil
	local warp: unknown = nil
	local fourthAt = -math.huge
	local keptInStun = false

	CombatActions.onQueued(function(_, what)
		local character = Players.LocalPlayer.Character
		if what == "held" then
			keptInStun = character ~= nil and character:GetAttribute("CombatState") == "Stunned"
		elseif keptInStun then
			keptInStun = false
			if what == "fired" then
				feed("Buffered")
			end
		end
	end)

	local function onEvent(event: Presentation.Event)
		if progress == nil then
			return
		end
		local me = Players.LocalPlayer.UserId
		local mine = event.who == me
		if mine and event.kind == "Swing" and event.stage == 4 then
			fourthAt = os.clock()
		elseif mine and event.kind == "Cast" then
			for _, style in StylesConfig.defs do
				local slot = table.find(style.loadout, event.ability :: string)
				if slot then
					feed("Cast" .. slot)
					break
				end
			end
		elseif
			mine
			and (
				event.kind == "Dash"
				or event.kind == "Slide"
				or event.kind == "Shockwave"
				or event.kind == "Awakened"
			)
		then
			feed(event.kind)
		elseif event.kind == "Hit" and event.by == me and not mine and (event.amount or 0) > 0 then
			feed("Hit")
			if os.clock() - fourthAt < FOURTH_SECONDS then
				fourthAt = -math.huge
				feed("Fourth")
			end
		elseif event.kind == "Hit" and mine and event.blocked then
			-- a parry is a guard too
			feed("Guarded")
			if event.guard == "Parry" then
				feed("Parry")
			end
		end
	end

	local function floor(): (Vector3?, Model?)
		for _, model in CollectionService:GetTagged(WorldConfig.TAGS.dojo) do
			local at = model:GetAttribute("Centre")
			if typeof(at) == "Vector3" and model:IsDescendantOf(workspace) then
				return at, model :: Model
			end
		end
		return nil, nil
	end

	local function watch(character: Model, root: BasePart)
		local lesson = LessonRules.lesson(progress :: LessonRules.Progress)
		local id = if lesson then lesson.id else ""
		for name, isOpen in options.open do
			local now = isOpen()
			if now ~= (before[name] == true) then
				before[name] = now
				feed(name .. (if now then "Open" else "Closed"))
			end
		end
		local here = root.Position
		local last = walked
		walked = here
		if last then
			local gone = ((here - last) * Vector3.new(1, 0, 1)).Magnitude
			if gone < 4 then -- more in one frame is a journey, not a walk
				feed("Walk", gone)
			end
		end
		local seq = character:GetAttribute("AirJumpSeq")
		if seq ~= leaps then
			leaps = seq
			if seq ~= nil then
				feed("AirJump")
			end
		end
		local away = character:GetAttribute("WarpUntil")
		if away ~= warp then
			warp = away
			if type(away) == "number" and away > workspace:GetServerTimeNow() then
				feed("Journey")
			end
		end
		if id == "Timing" and character:GetAttribute("CombatState") == "Stunned" then
			feed("Stunned")
		elseif id == "Awaken" and CombatActions.meter(character) >= AwakeningConfig.meterMax then
			feed("Meter")
		elseif id == "Guard" then
			local _, model = floor()
			if
				model
				and model:GetAttribute("Mode") == "Playing"
				and model:GetAttribute("Owner") == Players.LocalPlayer.UserId
			then
				feed("Recorded")
			end
		end
	end

	return {
		start = begin,
		stop = stop,
		offer = function()
			wanted = true
		end,
		isOn = function()
			return progress ~= nil or asking
		end,
		onEvent = onEvent,
		fit = function(size)
			viewport = size
			if progress then
				show()
			elseif asking then
				arrange(0, 0)
			end
		end,
		bottom = function()
			-- on a wide screen the sheet stands beside them
			if not sheet.Visible or sheet.AnchorPoint.X == 0 and viewport.X >= BESIDE then
				return 0
			end
			return sheet.Position.Y.Offset + sheet.Size.Y.Offset * scale.Scale
		end,
		step = function()
			local character = Players.LocalPlayer.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local state = character and character:GetAttribute("SpawnDropState")
			if wanted and root and state ~= "Diving" and not options.open.Fighters() then
				wanted = false
				turn += 1
				asking, fresh, again = true, true, {}
				say(
					"NEW HERE?",
					"Ten short lessons, all done on your feet. Leave them whenever you like.",
					"SHOW ME",
					"NOT NOW"
				)
			end
			if progress == nil and not asking then
				return
			end
			-- a duel has the screen to itself, and so has the fall into the valley
			sheet.Visible = DuelState.mine() == nil and state ~= "Diving"
			if progress == nil or not (character and root and root:IsA("BasePart")) then
				walked = nil
				marker.hide()
				return
			end
			watch(character, root)
			local lesson = if progress then LessonRules.lesson(progress) else nil
			local at = if lesson and lesson.at == "Dojo" then (floor()) else nil
			if at and sheet.Visible then
				local far = (at - root.Position).Magnitude
				marker.point(at + Vector3.new(0, 7, 0), "TRAINING FLOOR", far)
			else
				marker.hide()
			end
		end,
	}
end

return Tutorial
