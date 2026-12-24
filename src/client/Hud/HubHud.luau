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
local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local DuelState = require("../Duel/DuelState")
local EmoteFx = require("../Duel/EmoteFx")
local HudKit = require("./HudKit")
local Icons = require("./Icons")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Palette = require("./Palette")
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local Profile = require("../Profile")
local Requests = require("../Requests")
local SfxController = require("../Audio/SfxController")
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)

export type HubHud = {
	step: (dt: number) -> (),
	toggleEmotes: () -> (),
	onEvent: (Presentation.Event) -> (),
}

local HubHud = {}

local EMOTE = Vector2.new(118, 40) -- from one gesture to the next: three across and two down, room for a thumb each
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
	-- gestures: the six chosen in the wardrobe
	local emotes = HudKit.sheet(
		screen,
		"Emotes",
		UDim2.new(0.5, 0, 1, -200),
		UDim2.fromOffset(3 * EMOTE.X + 8, 2 * EMOTE.Y + 8)
	)
	emotes.AnchorPoint = Vector2.new(0.5, 1)
	emotes.Visible = false
	local wanted = false
	local gestures: { { button: TextButton, id: string } } = {}
	for i = 1, Cosmetics.EMOTE_PLACES do
		local own: { button: TextButton, id: string }
		local column, line = (i - 1) % 3, (i - 1) // 3
		own = {
			id = "",
			button = HudKit.button(
				emotes,
				"Emote" .. i,
				"",
				UDim2.fromOffset(8 + column * EMOTE.X, 8 + line * EMOTE.Y),
				UDim2.fromOffset(EMOTE.X - 8, EMOTE.Y - 8),
				function()
					EmoteFx.ask(own.id)
					wanted = false
				end,
				"plain"
			),
		}
		gestures[i] = own
	end
	local function fill(state: Profile.State?)
		for i, own in gestures do
			local kind = "emote" .. i
			local id = if state and state.worn then state.worn[kind] else nil
			local item = Cosmetics.item(kind, id or Cosmetics.default(kind, ""))
			if item then
				own.id = item.id
				own.button.Name = item.name
				own.button.Text = string.upper(item.name)
			end
		end
	end
	fill(Profile.get())
	Profile.onChanged(function(state)
		fill(state)
	end)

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
	local tasks: { { id: string, mark: Icons.Icon, text: TextLabel } } = {}
	for i, challenge in Challenges.LIST do
		local y = 108 + (i - 1) * 22
		tasks[i] = {
			mark = Icons.draw(dojo, "Check", UDim2.fromOffset(14, y + 2), 14, Palette.ASH),
			id = challenge.id,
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
	local function tick(index: number, done: boolean)
		tasks[index].mark.tint(if done then Palette.GOLD else Palette.ASH)
		tasks[index].text.TextColor3 = if done then Palette.TEXT else Palette.MUTED
	end
	-- what this class has reached before, it has reached
	Profile.onChanged(function(state)
		for i, entry in tasks do
			tick(i, table.find(state.practice or {}, entry.id) ~= nil)
		end
	end)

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
				tick(done, true)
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
