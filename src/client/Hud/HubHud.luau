--!strict
--[[
	What the shrine asks and offers, when the player stands where it matters: the gesture row (hold the key, or before a
	bell), the yes to a friendly bout, the recorder of the training floor, and the short list of things to practise. Each
	shows only where it can be used.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Challenges = require(ReplicatedStorage.Shared.Challenges)
local DuelState = require("../Duel/DuelState")
local EmoteFx = require("../Duel/EmoteFx")
local HudKit = require("./HudKit")
local Icons = require("./Icons")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Palette = require("./Palette")
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local Requests = require("../Requests")
local SfxController = require("../Audio/SfxController")
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)

export type HubHud = {
	step: (dt: number) -> (),
	toggleEmotes: () -> (),
	onEvent: (Presentation.Event) -> (),
}

local HubHud = {}

local EMOTE = 63 -- pixels from one gesture to the next: six of them fit across a phone
local LOOK_EVERY_MS = 200
local DOJO_REACH = 15

local function position(): Vector3?
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position else nil
end

local function near(tag: string, reach: number): Instance?
	local at = position()
	if not at then
		return nil
	end
	for _, model in CollectionService:GetTagged(tag) do
		local centre = model:GetAttribute("Centre")
		if typeof(centre) == "Vector3" and (centre - at).Magnitude < reach then
			return model
		end
	end
	return nil
end

function HubHud.build(screen: ScreenGui): HubHud
	-- gestures
	local emotes = HudKit.frame(
		screen,
		"Emotes",
		UDim2.new(0.5, 0, 1, -210),
		UDim2.fromOffset(#EmoteFx.LIST * EMOTE - 8, 34)
	)
	emotes.AnchorPoint = Vector2.new(0.5, 1)
	emotes.Visible = false
	local wanted = false
	for i, entry in EmoteFx.LIST do
		HudKit.button(
			emotes,
			entry.name,
			string.upper(entry.name),
			UDim2.fromOffset((i - 1) * EMOTE, 0),
			UDim2.fromOffset(EMOTE - 8, 34),
			function()
				EmoteFx.ask(entry.id)
				wanted = false
			end
		)
	end

	-- a friendly bout
	local spar = HudKit.plate(screen, "Spar", UDim2.new(0.5, 0, 1, -150), UDim2.fromOffset(300, 84))
	spar.AnchorPoint = Vector2.new(0.5, 1)
	spar.Visible = false
	local sparText = HudKit.label(
		spar,
		"Text",
		"",
		16,
		Palette.TEXT,
		UDim2.fromOffset(0, 10),
		UDim2.new(1, 0, 0, 22),
		Enum.TextXAlignment.Center,
		HudKit.STRONG
	)
	local sparButton = HudKit.button(
		spar,
		"Accept",
		"SPAR",
		UDim2.new(0.5, -70, 0, 40),
		UDim2.fromOffset(140, 32),
		function()
			Requests.fire("HubRequest", { action = "Spar" })
			SfxController.play("UiConfirm")
		end
	)

	-- the training floor
	local dojo =
		HudKit.plate(screen, "Dojo", UDim2.new(1, -16, 0.5, 40), UDim2.fromOffset(256, 226))
	dojo.AnchorPoint = Vector2.new(1, 0.5)
	dojo.Visible = false
	HudKit.label(
		dojo,
		"Heading",
		"TRAINING FLOOR",
		20,
		Palette.TEXT,
		UDim2.fromOffset(14, 8),
		UDim2.new(1, -28, 0, 26),
		nil,
		HudKit.DISPLAY
	)
	local dojoText = HudKit.label(
		dojo,
		"Text",
		"",
		12,
		Palette.MUTED,
		UDim2.fromOffset(14, 34),
		UDim2.new(1, -28, 0, 32)
	)
	dojoText.TextWrapped = true
	local function ask(action: string)
		return function()
			Requests.fire("HubRequest", { action = action })
			SfxController.play("UiClick")
		end
	end
	for i, entry in { { "RECORD", "DojoRecord" }, { "PLAY", "DojoPlay" }, { "STOP", "DojoStop" } } do
		HudKit.button(
			dojo,
			entry[2],
			entry[1],
			UDim2.fromOffset(14 + (i - 1) * 77, 70),
			UDim2.fromOffset(72, 28),
			ask(entry[2])
		).TextSize =
			11
	end
	local tasks: { { mark: Icons.Icon, text: TextLabel } } = {}
	for i, challenge in Challenges.LIST do
		local y = 108 + (i - 1) * 22
		tasks[i] = {
			mark = Icons.draw(dojo, "Check", UDim2.fromOffset(14, y + 2), 14, Palette.ASH),
			text = HudKit.label(
				dojo,
				"Task" .. i,
				challenge.name,
				12,
				Palette.MUTED,
				UDim2.fromOffset(36, y),
				UDim2.new(1, -48, 0, 18)
			),
		}
	end
	local progress = Challenges.new()

	local waited = 0
	local function look()
		local duel = DuelState.mine()
		emotes.Visible = wanted or (duel ~= nil and duel.phase == "Intro" and duel.round == 1)

		local ring = if duel then nil else near(WorldConfig.TAGS.sparRing, 16)
		local me = Players.LocalPlayer.UserId
		spar.Visible = false
		if ring then
			local phase = ring:GetAttribute("Phase")
			local mine = ring:GetAttribute("A") == me or ring:GetAttribute("B") == me
			if
				mine
				and (phase == "Asked" or phase == "Count" or phase == "Fight" or phase == "Done")
			then
				spar.Visible = true
				sparButton.Visible = phase == "Asked"
				sparText.Text = if phase == "Asked"
					then (if ring:GetAttribute("Yes") == 1
						then "One of you is ready"
						else "A friendly bout?")
					elseif phase == "Count" then "Ready"
					elseif phase == "Fight" then "Fight. Stay inside the chalk"
					elseif ring:GetAttribute("Winner") == me then "You won"
					elseif ring:GetAttribute("Winner") then "You lost"
					else "Nobody won"
			end
		end

		local floor = if duel then nil else near(WorldConfig.TAGS.dojo, DOJO_REACH)
		dojo.Visible = floor ~= nil
		if floor then
			local mode, strikes = floor:GetAttribute("Mode"), floor:GetAttribute("Strikes")
			local owner = floor:GetAttribute("Owner")
			dojoText.Text = if owner and owner ~= me
				then "Somebody else is training here"
				elseif mode == "Recording" then "Swing now: three seconds are recorded"
				elseif mode == "Playing" then "The dummy repeats your "
					.. tostring(strikes)
					.. " strikes. Parry them"
				else "Record three seconds of strikes and the dummy gives them back"
		end
	end

	return {
		toggleEmotes = function()
			wanted = not wanted
			look()
		end,
		onEvent = function(event)
			local done = Challenges.feed(progress, event, Players.LocalPlayer.UserId, os.clock())
			if done then
				tasks[done].mark.tint(Palette.GOLD)
				tasks[done].text.TextColor3 = Palette.TEXT
				if dojo.Visible then
					SfxController.play("UiDiscover")
				end
			end
		end,
		step = function(dt)
			waited += dt
			if waited >= Ms.seconds(LOOK_EVERY_MS) then
				waited = 0
				look()
			end
		end,
	}
end

return HubHud
