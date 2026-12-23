--!strict
--[[
	Who I am: the crest and level of the class being played, the title worn, and four numbers worth remembering. Below, the
	titles earned by doing something, lit or not. Everything is the server's profile; nothing here can be changed but by
	playing (titles are put on in the wardrobe). It is a white sheet (Palette.PAPER): dark words, deep accents.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local HudKit = require("./HudKit")
local Icons = require("./Icons")
local Palette = require("./Palette")
local Panel = require("./Panel")
local Profile = require("../Profile")

local PAPER = Palette.PAPER

local ProfilePanel = {}

local SIZE = Vector2.new(520, 470)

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
	local panel = Panel.build(screen, "Profile", "PROFILE", SIZE, nil, true)
	local body = panel.body
	-- the crests are drawn in light, so theirs is the one dark field on the sheet
	local badge = HudKit.frame(
		body,
		"Badge",
		UDim2.fromOffset(0, 0),
		UDim2.fromOffset(72, 72),
		Palette.INK,
		0
	)
	HudKit.corner(badge, 8)
	local crest = HudKit.frame(badge, "Crest", UDim2.fromOffset(4, 4), UDim2.fromOffset(64, 64))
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
		UDim2.fromOffset(88, 56),
		UDim2.new(1, -88, 0, 4),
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
		UDim2.fromOffset(88, 62),
		UDim2.new(1, -88, 0, 16)
	)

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
			UDim2.new(column * 0.5, column * 4, 0, 96 + line * 62),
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

	HudKit.label(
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
		if item.level > 0 then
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

	local shownClass: string? = nil
	Profile.onChanged(function(state)
		local classId = state.classId or "InfernoBrawler"
		if classId ~= shownClass then
			shownClass = classId
			crest:ClearAllChildren()
			Icons.crest(crest, classId, UDim2.new(), 64)
		end
		name.Text = string.upper(Classes[classId].name) .. "   LV " .. state.level
		local worn =
			Cosmetics.item("title", if state.worn then state.worn.title or "None" else "None")
		title.Text = if worn and worn.name ~= "" then worn.name else "No title worn"
		xp.set(if state.needed > 0 then state.into / state.needed else 1)
		xpText.Text = if state.needed > 0
			then string.format("%d of %d XP to the next level", state.into, state.needed)
			else "The last level"
		local stats = (state.stats or {}) :: { [string]: number }
		cells.Kos.Text = tostring(stats.kos or 0)
		cells.Parries.Text = tostring(stats.bestParries or 0)
		cells.Fastest.Text = ProfilePanel.time(stats.fastestWinMs)
		local best = ProfilePanel.favourite(state.slots)
		cells.Favourite.Text = if best then Classes[best].name else "none yet"
		for _, deed in deeds do
			local done = table.find(state.titles or {}, deed.id) ~= nil
			deed.mark.tint(if done then PAPER.EMBER else PAPER.TRACK)
			deed.name.TextColor3 = if done then PAPER.TEXT else PAPER.FAINT
		end
	end)
	return panel
end

return ProfilePanel
