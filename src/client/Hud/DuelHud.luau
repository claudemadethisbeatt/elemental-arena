--!strict
--[[
	A duel on the screen: who against whom before the bell, the scoreboard at the top while they fight, the ribbon of the
	winner, and the offer to go again. The same board is shown to whoever watches. Below it, for somebody standing on a
	pad, one line that says they are waiting. Everything comes from Duel/DuelState.

	What says how it ended (the call of a round, the winner's ribbon, the offer) stands on white sheets (Palette.PAPER):
	it comes when the arena behind it is at its brightest.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardArt = require("./CardArt")
local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local ConserveMotion = require("../Settings/ConserveMotion")
local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local DuelRules = require(ReplicatedStorage.Shared.DuelRules)
local DuelShots = require("../Duel/DuelShots")
local DuelState = require("../Duel/DuelState")
local HudKit = require("./HudKit")
local Icons = require("./Icons")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Palette = require("./Palette")
local RankMark = require("./RankMark")
local Ranks = require(ReplicatedStorage.Shared.Config.Ranks)
local Requests = require("../Requests")
local SfxController = require("../Audio/SfxController")
local Timings = require(ReplicatedStorage.Shared.Config.Timings)

export type DuelHud = { step: (dt: number) -> () }

local DuelHud = {}

DuelHud.state = DuelState.get

type Side = {
	crest: Frame,
	name: TextLabel,
	health: HudKit.Bar,
	pips: { Frame },
	classId: string?,
	flame: TextLabel,
}

-- "Champion   Volt Herald   Lv 41"
local function under(card: DuelState.Card): string
	local parts = {}
	local title = if card.title then Cosmetics.item("title", card.title) else nil
	if title and title.name ~= "" then
		table.insert(parts, title.name)
	end
	table.insert(parts, (Classes[card.classId or ""] or Classes.InfernoBrawler).name)
	table.insert(parts, "Lv " .. (card.level or 1))
	return table.concat(parts, "   ")
end

-- The card and the class of whoever fights, as everybody sees them.
local function cardOf(card: DuelState.Card): string?
	local player = Players:GetPlayerByUserId(card.id)
	local id = if player then player:GetAttribute("Card") else nil
	return if type(id) == "string" then id else nil
end

local PAPER = Palette.PAPER
local CALL_MS = 800
local BOARD_SIZE = Vector2.new(620, 58)
local CALL_SIZE = Vector2.new(460, 88)
local RIBBON_SIZE = Vector2.new(440, 188)
local RIBBON_REST = UDim2.new(0.5, 0, 0, 306) -- clear of the scoreboard
local OFFER_SIZE = Vector2.new(440, 188)
local URGENT_SECONDS = 3 -- the last of the time to decide

local HOW: { [string]: string } =
	{ ko = "by knockout", ring = "by the edge", left = "the other left", trade = "both fell" }

function DuelHud.build(screen: ScreenGui): DuelHud
	local board = HudKit.frame(
		screen,
		"DuelBoard",
		UDim2.new(0.5, 0, 0, 52),
		UDim2.fromOffset(BOARD_SIZE.X, BOARD_SIZE.Y)
	)
	board.AnchorPoint = Vector2.new(0.5, 0)
	board.Visible = false
	local sides: { Side } = {}
	for i = 1, 2 do
		local left = i == 1
		local align = if left then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left
		local x = if left then 0 else 350
		local half =
			HudKit.frame(board, "Side" .. i, UDim2.fromOffset(x, 0), UDim2.fromOffset(270, 58))
		local crest = HudKit.frame(
			half,
			"Crest",
			UDim2.fromOffset(if left then 0 else 238, 4),
			UDim2.fromOffset(32, 32)
		)
		local name = HudKit.label(
			half,
			"Name",
			"",
			17,
			Palette.TEXT,
			UDim2.fromOffset(if left then 40 else 0, 2),
			UDim2.fromOffset(230, 22),
			align,
			HudKit.STRONG
		)
		local health = HudKit.bar(
			half,
			"Health",
			UDim2.fromOffset(if left then 40 else 0, 28),
			UDim2.fromOffset(230, 10),
			Palette.FLAME,
			Palette.EMBER
		)
		if left then
			-- drains toward the middle on both sides
			health.fill.AnchorPoint, health.fill.Position = Vector2.new(1, 0), UDim2.fromScale(1, 0)
			health.trail.AnchorPoint, health.trail.Position =
				Vector2.new(1, 0), UDim2.fromScale(1, 0)
		end
		local pips: { Frame } = {}
		for n = 1, DuelRules.NEEDED do
			local at = if left then 270 - n * 18 else (n - 1) * 18 + 4
			local pip = HudKit.frame(
				half,
				"Pip" .. n,
				UDim2.fromOffset(at, 44),
				UDim2.fromOffset(10, 10),
				Palette.ASH,
				0.2
			)
			pip.Rotation = 45
			table.insert(pips, pip)
		end
		local flame = HudKit.label(
			half,
			"Streak",
			"",
			12,
			Palette.GOLD,
			UDim2.fromOffset(if left then 40 else 60, 40),
			UDim2.fromOffset(150, 16),
			if left then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right,
			HudKit.STRONG
		)
		sides[i] = {
			crest = crest,
			name = name,
			health = health,
			pips = pips,
			classId = nil,
			flame = flame,
		}
	end
	local clock = HudKit.label(
		board,
		"Clock",
		"",
		30,
		Palette.TEXT,
		UDim2.new(0.5, -36, 0, 0),
		UDim2.fromOffset(72, 36),
		Enum.TextXAlignment.Center,
		HudKit.DISPLAY
	)
	local round = HudKit.label(
		board,
		"Round",
		"",
		12,
		Palette.MUTED,
		UDim2.new(0.5, -40, 0, 38),
		UDim2.fromOffset(80, 16),
		Enum.TextXAlignment.Center
	)

	-- before the bell: two names sliding in from the sides
	local versus = HudKit.frame(screen, "Versus", UDim2.fromScale(0, 0.34), UDim2.new(1, 0, 0, 150))
	versus.Visible = false
	local halves: { { frame: Frame, name: TextLabel, line: TextLabel, crest: Frame } } = {}
	for i = 1, 2 do
		local left = i == 1
		local frame = HudKit.frame(
			versus,
			"Half" .. i,
			UDim2.fromScale(if left then 0 else 0.5, 0),
			UDim2.fromScale(0.5, 1),
			Palette.INK,
			0.25
		)
		local align = if left then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left
		local anchor = if left then UDim2.new(1, -460, 0, 34) else UDim2.fromOffset(60, 34)
		halves[i] = {
			frame = frame,
			name = HudKit.label(
				frame,
				"Name",
				"",
				40,
				Palette.TEXT,
				anchor,
				UDim2.fromOffset(400, 48),
				align,
				HudKit.DISPLAY
			),
			line = HudKit.label(
				frame,
				"Line",
				"",
				14,
				Palette.MUTED,
				anchor + UDim2.fromOffset(0, 52),
				UDim2.fromOffset(400, 20),
				align
			),
			crest = HudKit.frame(
				frame,
				"Crest",
				if left then UDim2.new(1, -580, 0, 34) else UDim2.fromOffset(500, 34),
				UDim2.fromOffset(80, 80)
			),
		}
	end
	local rivalry = HudKit.label(
		versus,
		"Rivalry",
		"",
		15,
		Palette.GOLD,
		UDim2.new(0, 0, 1, 6),
		UDim2.new(1, 0, 0, 20),
		Enum.TextXAlignment.Center,
		HudKit.STRONG
	)
	-- round and bell
	local band = Instance.new("CanvasGroup")
	band.Name = "CallSheet"
	band.AnchorPoint = Vector2.new(0.5, 0)
	band.Position = UDim2.fromScale(0.5, 0.3)
	band.Size = UDim2.fromOffset(CALL_SIZE.X, CALL_SIZE.Y)
	band.GroupTransparency = 1
	band.Visible = false
	band.Parent = screen
	HudKit.paper(band)
	local fits = {
		HudKit.fitted(board, BOARD_SIZE, Vector2.new(24, 24)),
		HudKit.fitted(band, CALL_SIZE, Vector2.new(24, 24)),
	}
	local call = HudKit.label(
		band,
		"Call",
		"",
		64,
		PAPER.TEXT,
		UDim2.new(),
		UDim2.fromScale(1, 1),
		Enum.TextXAlignment.Center,
		HudKit.DISPLAY
	)

	-- the winner's ribbon, dropped from the top edge
	local ribbon = HudKit.sheet(
		screen,
		"Ribbon",
		UDim2.fromScale(0.5, 0),
		UDim2.fromOffset(RIBBON_SIZE.X, RIBBON_SIZE.Y)
	)
	table.insert(fits, HudKit.fitted(ribbon, RIBBON_SIZE, Vector2.new(24, 130)))
	ribbon.AnchorPoint = Vector2.new(0.5, 1)
	ribbon.Visible = false
	local ribbonEdge =
		HudKit.frame(ribbon, "Edge", UDim2.new(0, 0, 1, -4), UDim2.new(1, 0, 0, 4), Palette.GOLD, 0)
	local ribbonCrest =
		HudKit.frame(ribbon, "Crest", UDim2.new(0.5, -33, 0, 2), UDim2.fromOffset(66, 66))
	local ribbonResult = HudKit.label(
		ribbon,
		"Result",
		"",
		15,
		PAPER.EMBER,
		UDim2.fromOffset(0, 66),
		UDim2.new(1, 0, 0, 18),
		Enum.TextXAlignment.Center,
		HudKit.STRONG
	)
	local ribbonName = HudKit.label(
		ribbon,
		"Name",
		"",
		32,
		PAPER.TEXT,
		UDim2.fromOffset(0, 84),
		UDim2.new(1, 0, 0, 38),
		Enum.TextXAlignment.Center,
		HudKit.DISPLAY
	)
	local ribbonLine = HudKit.label(
		ribbon,
		"Line",
		"",
		13,
		PAPER.MUTED,
		UDim2.fromOffset(0, 126),
		UDim2.new(1, 0, 0, 18),
		Enum.TextXAlignment.Center
	)

	local ribbonRank = HudKit.label(
		ribbon,
		"Rank",
		"",
		14,
		PAPER.TEXT,
		UDim2.fromOffset(0, 146),
		UDim2.new(1, 0, 0, 20),
		Enum.TextXAlignment.Center,
		HudKit.STRONG
	)

	-- again?
	local offer = HudKit.sheet(
		screen,
		"Offer",
		UDim2.new(0.5, 0, 1, -150),
		UDim2.fromOffset(OFFER_SIZE.X, OFFER_SIZE.Y)
	)
	table.insert(fits, HudKit.fitted(offer, OFFER_SIZE, Vector2.new(24, 170)))
	offer.AnchorPoint = Vector2.new(0.5, 1)
	offer.Visible = false
	HudKit.label(
		offer,
		"Heading",
		"RUN IT BACK?",
		26,
		PAPER.TEXT,
		UDim2.fromOffset(0, 10),
		UDim2.new(1, 0, 0, 32),
		Enum.TextXAlignment.Center,
		HudKit.DISPLAY
	)
	local offerScore = HudKit.label(
		offer,
		"Score",
		"",
		13,
		PAPER.MUTED,
		UDim2.fromOffset(0, 42),
		UDim2.new(1, 0, 0, 18),
		Enum.TextXAlignment.Center
	)
	local offerWord = HudKit.label(
		offer,
		"Word",
		"",
		14,
		PAPER.TEXT,
		UDim2.fromOffset(0, 61),
		UDim2.new(1, 0, 0, 18),
		Enum.TextXAlignment.Center,
		HudKit.STRONG
	)
	-- the time left to decide, running out toward the left
	local track = HudKit.frame(
		offer,
		"Time",
		UDim2.fromOffset(20, 84),
		UDim2.new(1, -40, 0, 4),
		PAPER.TRACK,
		0
	)
	local timeLeft = HudKit.frame(track, "Left", UDim2.new(), UDim2.fromScale(1, 1), PAPER.EMBER, 0)
	local checks: { Icons.Icon } = {}
	for i = 1, 2 do
		checks[i] = Icons.draw(
			offer,
			"Check",
			UDim2.new(0.5, if i == 1 then -204 else 182, 0, 16),
			22,
			PAPER.TRACK
		)
	end
	local again = HudKit.button(
		offer,
		"Again",
		"REMATCH",
		UDim2.fromOffset(20, 98),
		UDim2.fromOffset(400, 38),
		function()
			if Requests.fire("DuelRequest", { action = "Rematch" }) then
				SfxController.play("UiConfirm")
			end
		end,
		"primary"
	)
	local chose = false -- this player ended it: no need to be told that it is over
	HudKit.button(
		offer,
		"Next",
		"NEXT OPPONENT",
		UDim2.fromOffset(20, 142),
		UDim2.fromOffset(196, 34),
		function()
			chose = Requests.fire("DuelRequest", { action = "Requeue" })
			SfxController.play("UiConfirm")
		end,
		"plain"
	)
	HudKit.button(
		offer,
		"Home",
		"RETURN TO HUB",
		UDim2.fromOffset(224, 142),
		UDim2.fromOffset(196, 34),
		function()
			chose = Requests.fire("DuelRequest", { action = "Leave" })
			SfxController.play("UiClick")
		end,
		"plain"
	)
	for _, fit in fits do
		fit()
	end

	local waiting = HudKit.label(
		screen,
		"Waiting",
		"",
		15,
		Palette.GOLD,
		UDim2.new(0, 0, 1, -178),
		UDim2.new(1, 0, 0, 20),
		Enum.TextXAlignment.Center,
		HudKit.STRONG
	)
	local stopWaiting = HudKit.button(
		screen,
		"StopWaiting",
		"STOP WAITING",
		UDim2.new(0.5, -70, 1, -154),
		UDim2.fromOffset(140, 28),
		function()
			Requests.fire("DuelRequest", { action = "Unqueue" })
		end,
		"plain"
	)
	stopWaiting.Visible = false
	local leaveWatch = HudKit.button(
		screen,
		"LeaveWatch",
		"STOP WATCHING",
		UDim2.new(0.5, -170, 1, -60),
		UDim2.fromOffset(160, 32),
		DuelShots.leave
	)
	local nextWatch = HudKit.button(
		screen,
		"NextWatch",
		"NEXT DUEL",
		UDim2.new(0.5, 10, 1, -60),
		UDim2.fromOffset(160, 32),
		DuelShots.next
	)
	leaveWatch.Visible, nextWatch.Visible = false, false

	local shown: DuelState.Duel? = nil
	local watchedId: number? = nil

	local function dressCrest(frame: Frame, classId: string?, pixels: number)
		frame:ClearAllChildren()
		Icons.crest(frame, classId or "InfernoBrawler", UDim2.new(), pixels)
	end
	local function dressRank(frame: Frame, card: DuelState.Card, pixels: number, paper: boolean)
		frame:ClearAllChildren()
		RankMark.draw(
			frame,
			card.classId or "InfernoBrawler",
			card.level or 1,
			UDim2.new(),
			pixels,
			paper
		)
	end
	local calls = 0
	local function shout(text: string, color: Color3)
		calls += 1
		local mine = calls
		call.Text = text
		call.TextColor3 = color
		band.Visible = true
		band.GroupTransparency = 0
		call.TextSize = if ConserveMotion.isOn() then 64 else 84
		HudKit.tween(call, Ms.seconds(Timings.panelOpenMs), { TextSize = 64 })
		task.delay(Ms.seconds(CALL_MS), function()
			if calls == mine then
				HudKit.tween(band, Ms.seconds(Timings.discoveryFadeMs), { GroupTransparency = 1 })
			end
		end)
		task.delay(Ms.seconds(CALL_MS + Timings.discoveryFadeMs), function()
			if calls == mine then
				band.Visible = false
			end
		end)
	end

	local function fights(duel: DuelState.Duel): boolean
		local me = Players.LocalPlayer.UserId
		return duel.a.id == me or duel.b.id == me
	end
	local function refresh()
		local duel = DuelState.mine() or (if watchedId then DuelState.byId(watchedId) else nil)
		local before = shown
		if
			duel == nil
			and before
			and before.phase == "Decision"
			and fights(before)
			and not chose
		then
			shout("NO REMATCH", PAPER.MUTED)
		end
		shown = duel
		board.Visible = duel ~= nil
		if not duel then
			versus.Visible, ribbon.Visible, offer.Visible = false, false, false
			return
		end
		for i, card in { duel.a, duel.b } do
			local side = sides[i]
			side.name.Text = card.name
			if side.classId ~= (card.classId or "") then
				side.classId = card.classId or ""
				dressCrest(side.crest, card.classId, 32)
			end
			side.flame.Text = if card.streak >= 2 then card.streak .. " in a row" else ""
			for n, pip in side.pips do
				local won = n <= (if i == 1 then duel.winsA else duel.winsB)
				pip.BackgroundColor3 = if won then Palette.GOLD else Palette.ASH
				pip.BackgroundTransparency = if won then 0 else 0.4
			end
		end
		round.Text = "Round " .. duel.round
		local mine = DuelState.mine() ~= nil
		offer.Visible = duel.phase == "Decision" and mine
		if offer.Visible then
			offerScore.Text =
				string.format("%s %d - %d %s", duel.a.name, duel.rivalA, duel.rivalB, duel.b.name)
			checks[1].tint(if duel.readyA then PAPER.EMBER else PAPER.TRACK)
			checks[2].tint(if duel.readyB then PAPER.EMBER else PAPER.TRACK)
			local first = duel.a.id == Players.LocalPlayer.UserId
			local ready = if first then duel.readyA else duel.readyB
			local asked = if first then duel.readyB else duel.readyA
			local foe = if first then duel.b.name else duel.a.name
			again.Text = if ready then "WAITING" else "REMATCH"
			offerWord.Text = if ready
				then "Waiting for " .. foe
				elseif asked then foe .. " wants a rematch"
				else ""
		else
			chose = false
		end
	end

	DuelState.onChanged(refresh)
	DuelShots.onWatch(function(duel)
		watchedId = if duel then duel.id else nil
		leaveWatch.Visible, nextWatch.Visible = duel ~= nil, duel ~= nil
		refresh()
	end)
	DuelState.onPhase(function(duel)
		if DuelState.of(Players.LocalPlayer.UserId) ~= duel and duel.id ~= watchedId then
			return
		end
		refresh()
		versus.Visible = duel.phase == "Intro" and duel.round == 1
		if duel.phase == "Intro" then
			ribbon.Visible = false
			if duel.round == 1 then
				for i, card in { duel.a, duel.b } do
					local half = halves[i]
					half.name.Text = string.upper(card.name)
					half.line.Text = under(card)
					dressRank(half.crest, card, 80, false)
					local rest = UDim2.fromScale(if i == 1 then 0 else 0.5, 0)
					half.frame.Position = if ConserveMotion.isOn()
						then rest
						else UDim2.fromScale(if i == 1 then -0.5 else 1, 0)
					HudKit.tween(half.frame, 0.32, { Position = rest })
				end
				rivalry.Text = if duel.rivalA + duel.rivalB > 0
					then string.format(
						"%s   %d - %d between them",
						duel.arena,
						duel.rivalA,
						duel.rivalB
					)
					else duel.arena
			else
				shout("ROUND " .. duel.round, PAPER.TEXT)
			end
			SfxController.play("DuelIntro")
		elseif duel.phase == "Fight" then
			shout("FIGHT", PAPER.EMBER)
			SfxController.play("DuelBell")
		elseif duel.phase == "RoundEnd" then
			shout(
				if duel.winner == nil
					then "BOTH DOWN"
					elseif duel.how == "ring" then "RING OUT"
					else "KNOCKOUT",
				PAPER.CRIMSON
			)
		elseif duel.phase == "Victory" and duel.winner then
			local card = if duel.winner == duel.a.id then duel.a else duel.b
			local accent = Palette.accent(card.classId)
			local me = Players.LocalPlayer.UserId
			local fought = me == duel.a.id or me == duel.b.id
			ribbonResult.Text = if not fought
				then "WINNER"
				elseif duel.winner == me then "VICTORY"
				else "DEFEAT"
			ribbonResult.TextColor3 = if fought and duel.winner ~= me
				then PAPER.CRIMSON
				else PAPER.EMBER
			ribbonName.Text = string.upper(card.name)
			ribbonLine.Text = under(card) .. "   " .. (HOW[duel.how or ""] or "")
			ribbonEdge.BackgroundColor3 = accent.glow
			dressRank(ribbonCrest, card, 66, true)
			local rank = Ranks.forLevel(card.level or 1, card.classId)
			ribbonRank.Text = rank.title .. "   " .. rank.tag
			CardArt.dress(ribbon, cardOf(card), true)
			ribbon.Visible = true
			ribbon.Position = if ConserveMotion.isOn() then RIBBON_REST else UDim2.fromScale(0.5, 0)
			HudKit.tween(ribbon, 0.4, { Position = RIBBON_REST }, Enum.EasingStyle.Back)
		elseif duel.phase == "Decision" then
			ribbon.Visible = false
		end
	end)

	return {
		step = function()
			local player = Players.LocalPlayer
			waiting.Text = if player:GetAttribute("Queued") == true
				then "Waiting for an opponent"
				else ""
			stopWaiting.Visible = player:GetAttribute("QuickQueue") == true
			for _, fit in fits do
				fit()
			end
			local duel = shown
			if not duel then
				return
			end
			for i, card in { duel.a, duel.b } do
				local other = Players:GetPlayerByUserId(card.id)
				local character = other and other.Character
				local health = character and character:GetAttribute("CombatHealth")
				local most = character and character:GetAttribute("CombatMaxHealth")
				sides[i].health.set(
					if type(health) == "number"
							and type(most) == "number"
							and most > 0
						then health / most
						else 0
				)
				sides[i].health.setTrail(0)
			end
			local now = workspace:GetServerTimeNow()
			if duel.phase == "Fight" and duel.suddenAt then
				local left = duel.suddenAt - now
				clock.Text = if left > 0 then tostring(math.ceil(left)) else "SUDDEN"
				clock.TextSize = if left > 0 then 30 else 18
				clock.TextColor3 = if left > 10 then Palette.TEXT else Palette.CRIMSON
			elseif duel.phase == "Decision" and duel.endsAt then
				clock.Text = tostring(math.max(0, math.ceil(duel.endsAt - now)))
				clock.TextSize, clock.TextColor3 = 30, Palette.MUTED
				local left = math.max(0, duel.endsAt - now)
				timeLeft.Size =
					UDim2.fromScale(math.clamp(left / Ms.seconds(Timings.duelDecisionMs), 0, 1), 1)
				timeLeft.BackgroundColor3 = if left > URGENT_SECONDS
					then PAPER.EMBER
					else PAPER.CRIMSON
			else
				clock.Text = ""
			end
		end,
	}
end

return DuelHud
