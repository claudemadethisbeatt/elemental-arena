--!strict
--[[
	Who I am, on the card I chose (Hud/CardArt): the insignia of my rank (Hud/RankMark), the class being played and its level,
	the title worn, the way to the next level and what the next ones open; and four numbers worth remembering. Below, the
	titles earned by doing something, lit or not, and the last few duels. Everything is the server's profile; nothing here
	can be changed but by playing (titles and cards are put on in the wardrobe). It is a white sheet (Palette.PAPER): dark words, deep accents.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardArt = require("./CardArt")
local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local HudKit = require("./HudKit")
local Icons = require("./Icons")
local LevelToast = require("./LevelToast")
local Palette = require("./Palette")
local Panel = require("./Panel")
local Profile = require("../Profile")
local ProfileSchema = require(ReplicatedStorage.Shared.ProfileSchema)
local RankMark = require("./RankMark")
local Ranks = require(ReplicatedStorage.Shared.Config.Ranks)

local PAPER = Palette.PAPER

local ProfilePanel = {}

-- On a low screen the duels stand beside the rest instead of under it.
local TALL, WIDE = Vector2.new(520, 624), Vector2.new(900, 470)
local PAGE = 472 -- pixels of the first column, inside the sheet's edges
local ROW = 25

-- 41230 -> "41.2 s"; 95000 -> "1:35"
function ProfilePanel.time(ms: number?): string
	if ms == nil or ms <= 0 then
		return "none yet"
	end
	local seconds = ms / 1000
	if seconds < 60 then
		return string.format("%.1f s", seconds)
	end
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

-- What a duel comes down to in one line: "3 parries   KO 12.4 s".
function ProfilePanel.sum(duel: any): string
	local parts = {}
	if duel.left then
		table.insert(parts, if duel.won then "They left" else "You left")
	end
	if duel.ring then
		table.insert(parts, "Ring out")
	end
	if duel.parries > 0 then
		table.insert(parts, duel.parries .. (if duel.parries == 1 then " parry" else " parries"))
	end
	if duel.fastestKoMs > 0 then
		table.insert(parts, "KO " .. ProfilePanel.time(duel.fastestKoMs))
	end
	return if #parts > 0 then table.concat(parts, "   ") else "By the edge"
end

type Recent = {
	frame: Frame,
	crest: Frame,
	class: string?,
	won: TextLabel,
	foe: TextLabel,
	sum: TextLabel,
}

-- The strip of the last duels: a line each, and one line when there are none.
local function recent(parent: Instance): (Frame, (duels: { any }) -> ())
	local strip = HudKit.frame(
		parent,
		"Duels",
		UDim2.new(),
		UDim2.fromOffset(PAGE, 24 + ProfileSchema.MOST_DUELS * ROW)
	)
	HudKit.label(
		strip,
		"DuelsHead",
		"Recent duels",
		14,
		PAPER.MUTED,
		UDim2.new(),
		UDim2.new(1, 0, 0, 18),
		nil,
		HudKit.STRONG
	)
	local none = HudKit.label(
		strip,
		"None",
		"None yet. Two who stand on the pads by the shrine meet in a ring",
		12,
		PAPER.FAINT,
		UDim2.fromOffset(0, 24),
		UDim2.new(1, 0, 0, 18)
	)
	none.TextTruncate = Enum.TextTruncate.AtEnd
	local lines: { Recent } = {}
	for i = 1, ProfileSchema.MOST_DUELS do
		local line = HudKit.cell(
			strip,
			"Duel" .. i,
			UDim2.fromOffset(0, 22 + (i - 1) * ROW),
			UDim2.new(1, 0, 0, ROW - 3)
		)
		line.Visible = false
		local badge = HudKit.frame(
			line,
			"Badge",
			UDim2.fromOffset(58, 2),
			UDim2.fromOffset(18, 18),
			Palette.INK,
			0
		)
		HudKit.corner(badge, 4)
		local function text(
			name: string,
			x: UDim2,
			size: UDim2,
			color: Color3,
			align: Enum.TextXAlignment?
		): TextLabel
			local made = HudKit.label(line, name, "", 12, color, x, size, align, HudKit.STRONG)
			made.TextTruncate = Enum.TextTruncate.AtEnd
			return made
		end
		lines[i] = {
			frame = line,
			crest = badge,
			class = nil,
			won = text("Won", UDim2.fromOffset(8, 0), UDim2.new(0, 46, 1, 0), PAPER.GOLD),
			foe = text("Foe", UDim2.fromOffset(84, 0), UDim2.new(1, -244, 1, 0), PAPER.TEXT),
			sum = text(
				"Sum",
				UDim2.new(1, -158, 0, 0),
				UDim2.new(0, 150, 1, 0),
				PAPER.MUTED,
				Enum.TextXAlignment.Right
			),
		}
	end
	return strip,
		function(duels)
			none.Visible = #duels == 0
			for i, line in lines do
				local duel = duels[i]
				line.frame.Visible = duel ~= nil
				if not duel then
					continue
				end
				if line.class ~= duel.foeClass then
					line.class = duel.foeClass
					line.crest:ClearAllChildren()
					Icons.crest(line.crest, duel.foeClass, UDim2.fromOffset(2, 2), 14)
				end
				line.won.Text = if duel.won then "WON" else "LOST"
				line.won.TextColor3 = if duel.won then PAPER.GOLD else PAPER.CRIMSON
				line.foe.Text = duel.foe
				line.sum.Text = ProfilePanel.sum(duel)
			end
		end
end

-- The class with the most knockouts, then the most XP; nil before anything was played.
function ProfilePanel.favourite(slots: { [string]: any }?): string?
	local best: string?, most = nil, -1
	for id, slot in (slots or {}) :: { [string]: any } do
		local score = (slot.kos or 0) * 1e7 + (slot.xp or 0)
		if Classes[id] and (score > most or (score == most and best ~= nil and id < best)) then
			best, most = id, score
		end
	end
	return if most > 0 then best else nil
end

function ProfilePanel.build(screen: ScreenGui): Panel.Panel
	local panel = Panel.build(screen, "Profile", "PROFILE", TALL)
	local body = HudKit.frame(panel.body, "Page", UDim2.new(), UDim2.fromOffset(PAGE, 386))
	local strip, showDuels = recent(panel.body)
	local fit = panel.fit
	panel.fit = function(viewport)
		local low = viewport.Y < 560 and viewport.X > viewport.Y
		panel.resize(if low then WIDE else TALL)
		strip.Position = if low then UDim2.fromOffset(PAGE + 20, 0) else UDim2.fromOffset(0, 390)
		strip.Size =
			UDim2.fromOffset(if low then WIDE.X - 48 - PAGE - 20 else PAGE, strip.Size.Y.Offset)
		fit(viewport)
	end
	strip.Position = UDim2.fromOffset(0, 390)
	local card = HudKit.frame(
		body,
		"Card",
		UDim2.fromOffset(-10, -8),
		UDim2.new(1, 20, 0, 98),
		PAPER.CELL,
		0
	)
	HudKit.corner(card, 8)
	HudKit.hairline(card, PAPER.EMBER, 0)
	local crest = HudKit.frame(body, "Crest", UDim2.fromOffset(0, 2), UDim2.fromOffset(76, 76))
	crest.ZIndex = 2
	local name = HudKit.label(
		body,
		"Name",
		"",
		26,
		PAPER.TEXT,
		UDim2.fromOffset(88, 0),
		UDim2.new(1, -88, 0, 32),
		nil,
		HudKit.DISPLAY
	)
	local title = HudKit.label(
		body,
		"Title",
		"",
		14,
		PAPER.EMBER,
		UDim2.fromOffset(88, 32),
		UDim2.new(1, -88, 0, 18),
		nil,
		HudKit.STRONG
	)
	local xp = HudKit.bar(
		body,
		"Xp",
		UDim2.fromOffset(88, 52),
		UDim2.new(1, -96, 0, 6),
		PAPER.CRIMSON,
		Palette.EMBER
	)
	xp.trail.Visible = false
	xp.track.BackgroundColor3, xp.track.BackgroundTransparency = PAPER.TRACK, 0
	local xpText = HudKit.label(
		body,
		"XpText",
		"",
		12,
		PAPER.MUTED,
		UDim2.fromOffset(88, 59),
		UDim2.new(1, -96, 0, 16)
	)

	local onward = HudKit.label(
		body,
		"Onward",
		"",
		11,
		PAPER.MUTED,
		UDim2.fromOffset(88, 74),
		UDim2.new(1, -96, 0, 14)
	)
	onward.TextTruncate = Enum.TextTruncate.AtEnd
	for _, item in { name, title, xp.track, xpText, onward } :: { GuiObject } do
		item.ZIndex = 2
	end

	local cells: { [string]: TextLabel } = {}
	for i, entry in
		{
			{ "Kos", "Total KOs" },
			{ "Parries", "Best parry streak" },
			{ "Fastest", "Fastest 1v1 win" },
			{ "Favourite", "Favourite class" },
		}
	do
		local column, line = (i - 1) % 2, (i - 1) // 2
		local cell = HudKit.frame(
			body,
			"Cell" .. entry[1],
			UDim2.new(column * 0.5, column * 4, 0, 100 + line * 61),
			UDim2.new(0.5, -4, 0, 56),
			PAPER.CELL,
			0
		)
		HudKit.corner(cell, 4)
		cells[entry[1]] = HudKit.label(
			cell,
			"Value",
			"",
			22,
			PAPER.TEXT,
			UDim2.fromOffset(12, 6),
			UDim2.new(1, -24, 0, 26),
			nil,
			HudKit.DISPLAY
		)
		HudKit.label(
			cell,
			"What",
			entry[2],
			12,
			PAPER.MUTED,
			UDim2.fromOffset(12, 34),
			UDim2.new(1, -24, 0, 16)
		)
	end

	local deedsHead = HudKit.label(
		body,
		"DeedsHead",
		"Deeds",
		14,
		PAPER.MUTED,
		UDim2.fromOffset(0, 228),
		UDim2.new(1, 0, 0, 18),
		nil,
		HudKit.STRONG
	)
	local deeds: { { id: string, name: TextLabel, hint: TextLabel, mark: Icons.Icon } } = {}
	local count = 0
	for _, item in Cosmetics.list("title") do
		if item.level > 0 or item.place then
			continue
		end
		local column, line = count % 2, count // 2
		count += 1
		local place = HudKit.frame(
			body,
			"Deed" .. item.id,
			UDim2.new(column * 0.5, column * 4, 0, 250 + line * 44),
			UDim2.new(0.5, -4, 0, 40)
		)
		table.insert(deeds, {
			id = item.id,
			mark = Icons.draw(place, "Check", UDim2.fromOffset(0, 9), 16, PAPER.TRACK),
			name = HudKit.label(
				place,
				"Name",
				item.name,
				14,
				PAPER.FAINT,
				UDim2.fromOffset(24, 0),
				UDim2.new(1, -24, 0, 20),
				nil,
				HudKit.STRONG
			),
			hint = HudKit.label(
				place,
				"Hint",
				item.hint or "",
				11,
				PAPER.FAINT,
				UDim2.fromOffset(24, 18),
				UDim2.new(1, -24, 0, 16)
			),
		})
	end

	local shownMark = ""
	Profile.onChanged(function(state)
		local classId = state.classId or "InfernoBrawler"
		local mark = RankMark.key(classId, state.level)
		if mark ~= shownMark then
			shownMark = mark
			crest:ClearAllChildren()
			RankMark.draw(crest, classId, state.level, UDim2.new(), 76, true)
		end
		CardArt.dress(card, if state.worn then state.worn.card else nil, true)
		name.Text = string.upper(Classes[classId].name) .. "   LV " .. state.level
		local worn =
			Cosmetics.item("title", if state.worn then state.worn.title or "None" else "None")
		title.Text = Ranks.forLevel(state.level, classId).title
			.. (if worn and worn.name ~= "" then "   " .. worn.name else "")
		onward.Text = LevelToast.upcoming(classId, state.level)
		xp.set(if state.needed > 0 then state.into / state.needed else 1)
		xpText.Text = if state.needed > 0
			then string.format("%d of %d XP to the next level", state.into, state.needed)
			else "The last level"
		local stats = (state.stats or {}) :: { [string]: number }
		cells.Kos.Text = tostring(stats.kos or 0)
		cells.Parries.Text = tostring(stats.bestParries or 0)
		cells.Fastest.Text = ProfilePanel.time(stats.fastestWinMs)
		showDuels(state.duels or {})
		local best = ProfilePanel.favourite(state.slots)
		cells.Favourite.Text = if best then Classes[best].name else "none yet"
		local found = 0
		for _, id in (state.titles or {}) :: { string } do
			local item = Cosmetics.item("title", id)
			found += if item and item.place then 1 else 0
		end
		deedsHead.Text = if found > 0
			then string.format("Deeds, and %d of the valley's quiet places", found)
			else "Deeds"
		for _, deed in deeds do
			local done = table.find(state.titles or {}, deed.id) ~= nil
			deed.mark.tint(if done then PAPER.EMBER else PAPER.TRACK)
			deed.name.TextColor3 = if done then PAPER.TEXT else PAPER.FAINT
		end
	end)
	return panel
end

return ProfilePanel
