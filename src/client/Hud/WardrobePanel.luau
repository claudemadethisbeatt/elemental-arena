--!strict
--[[
	The wardrobe: a figure on the left that wears whatever is under the pointer, and on the right everything there is, owned
	or not, with what opens it. Five shelves: looks, drop colours, falls, knockout bursts, titles. Looks can be browsed for
	every class; only the class being played can put one on. Wearing is a request; the server checks it again.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local Config = require(ReplicatedStorage.Shared.Config.Cosmetics)
local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local HudKit = require("./HudKit")
local IconData = require("./IconData")
local Icons = require("./Icons")
local Mannequin = require("../Cosmetics/Mannequin")
local Palette = require("./Palette")
local Panel = require("./Panel")
local Profile = require("../Profile")
local Requests = require("../Requests")
local SfxController = require("../Audio/SfxController")

export type Wardrobe = { panel: Panel.Panel, step: (dt: number) -> () }

type Row = {
	kind: Cosmetics.Kind,
	id: string,
	name: string,
	tier: string,
	need: string,
	owned: boolean,
	hex: string?,
}

local WardrobePanel = {}

local SIZE = Vector2.new(880, 540)
local SHELVES: { { kind: Cosmetics.Kind, name: string } } = {
	{ kind = "look", name = "Looks" },
	{ kind = "aura", name = "Drop" },
	{ kind = "fall", name = "Fall" },
	{ kind = "burst", name = "Knockout" },
	{ kind = "title", name = "Titles" },
}
local FILTERS = { "All", "Owned", "Locked" }
local TIER_COLOR: { [string]: Color3 } = {
	Starter = Palette.FAINT,
	Fighter = Palette.MUTED,
	Veteran = Palette.EMBER,
	Champion = Palette.GOLD,
	Mythic = Palette.CRIMSON,
	Sovereign = Palette.TEXT,
	Deed = Palette.GOLD,
}

-- Everything on a shelf for a class, as this profile sees it. Pure: tests and the panel use it alike.
function WardrobePanel.rows(
	kind: Cosmetics.Kind,
	classId: string,
	state: any,
	search: string,
	filter: string
): { Row }
	local own = state and state.classId == classId
	local slot = if state and state.slots then state.slots[classId] else nil
	local level = if own then state.level elseif slot then slot.level else 1
	local titles: { [string]: boolean } = {}
	for _, id in if own then state.titles or {} else {} do
		titles[id] = true
	end
	local out: { Row } = {}
	local wanted = string.lower(search)
	local function add(
		id: string,
		name: string,
		need: number,
		tier: string,
		hint: string?,
		hex: string?
	)
		local owned = Cosmetics.owns(kind, id, classId, level, titles)
		if
			(filter == "Owned" and not owned)
			or (filter == "Locked" and owned)
			or (
				wanted ~= "" and not string.find(string.lower(name .. " " .. tier), wanted, 1, true)
			)
		then
			return
		end
		table.insert(out, {
			kind = kind,
			id = id,
			name = name,
			tier = tier,
			need = hint or (if need > 1 then "Level " .. need else "From the start"),
			owned = owned,
			hex = hex,
		})
	end
	if kind == "look" then
		for _, look in Config.LOOKS do
			if look.classId == classId then
				add(look.id, look.name, look.level, look.tier)
			end
		end
	else
		for _, item in Cosmetics.list(kind) do
			add(
				item.id,
				if item.name == "" then "No title" else item.name,
				item.level,
				if item.level <= 0 then "Deed" else Config.tierOf(item.level),
				item.hint,
				item.hex
			)
		end
	end
	return out
end

function WardrobePanel.build(screen: ScreenGui): Wardrobe
	local figure: Mannequin.Mannequin? = nil
	local shelf: Cosmetics.Kind = "look"
	local filter, search = "All", ""
	local browsing: string? = nil -- a class, when it is not the one being played
	local rebuild: () -> ()

	local panel = Panel.build(screen, "Wardrobe", "WARDROBE", SIZE, function(open)
		if open then
			browsing = nil
			rebuild()
		elseif figure then
			figure.destroy()
			figure = nil
		end
	end)
	local body = panel.body
	local window = HudKit.frame(
		body,
		"Window",
		UDim2.fromOffset(0, 0),
		UDim2.new(0, 280, 1, -40),
		Palette.INK,
		0.4
	)
	HudKit.corner(window, 4)
	local caption = HudKit.label(
		body,
		"Caption",
		"",
		15,
		Palette.TEXT,
		UDim2.new(0, 0, 1, -34),
		UDim2.fromOffset(280, 18),
		Enum.TextXAlignment.Center,
		HudKit.STRONG
	)
	local under = HudKit.label(
		body,
		"Under",
		"",
		12,
		Palette.MUTED,
		UDim2.new(0, 0, 1, -16),
		UDim2.fromOffset(280, 16),
		Enum.TextXAlignment.Center
	)

	local right = HudKit.frame(body, "Right", UDim2.fromOffset(300, 0), UDim2.new(1, -300, 1, 0))
	local shelfButtons: { [string]: TextButton } = {}
	for i, entry in SHELVES do
		shelfButtons[entry.kind] = HudKit.button(
			right,
			"Shelf" .. entry.name,
			string.upper(entry.name),
			UDim2.fromOffset((i - 1) * 106, 0),
			UDim2.fromOffset(100, 28),
			function()
				shelf = entry.kind
				SfxController.play("UiClick")
				rebuild()
			end
		)
		shelfButtons[entry.kind].TextSize = 11
	end
	local crests: { [string]: { button: TextButton, icon: Icons.Icon } } = {}
	for i, classId in IconData.CRESTS do
		local button = HudKit.button(
			right,
			"Class" .. classId,
			"",
			UDim2.fromOffset((i - 1) * 40, 36),
			UDim2.fromOffset(34, 34),
			function()
				browsing = classId
				SfxController.play("UiClick")
				rebuild()
			end
		)
		crests[classId] =
			{ button = button, icon = Icons.crest(button, classId, UDim2.fromOffset(6, 6), 22) }
	end
	local box = Instance.new("TextBox")
	box.Name = "Search"
	box.Position = UDim2.fromOffset(168, 38)
	box.Size = UDim2.fromOffset(178, 30)
	box.BackgroundColor3 = Palette.INK
	box.BackgroundTransparency = 0.3
	box.BorderSizePixel = 0
	box.Font = HudKit.BODY
	box.TextSize = 13
	box.TextColor3 = Palette.TEXT
	box.PlaceholderText = "Search by name or tier"
	box.PlaceholderColor3 = Palette.FAINT
	box.Text = ""
	box.ClearTextOnFocus = false
	box.Parent = right
	HudKit.corner(box, 4)
	HudKit.hairline(box, Palette.EMBER, 0)
	box:GetPropertyChangedSignal("Text"):Connect(function()
		if box.Text ~= search then
			search = string.sub(box.Text, 1, 40)
			rebuild()
		end
	end)
	local filterButtons: { [string]: TextButton } = {}
	for i, name in FILTERS do
		filterButtons[name] = HudKit.button(
			right,
			"Filter" .. name,
			name,
			UDim2.fromOffset(354 + (i - 1) * 60, 38),
			UDim2.fromOffset(56, 30),
			function()
				filter = name
				SfxController.play("UiClick")
				rebuild()
			end
		)
		filterButtons[name].TextSize = 11
	end
	local list = Instance.new("ScrollingFrame")
	list.Name = "List"
	list.Position = UDim2.fromOffset(0, 78)
	list.Size = UDim2.new(1, 0, 1, -78)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 3
	list.ScrollBarImageColor3 = Palette.EMBER
	list.CanvasSize = UDim2.new()
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.Parent = right
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list

	local function preview(row: Row, classId: string)
		caption.Text = row.name
		under.Text = if row.owned then row.tier else row.need
		if figure and row.kind == "look" then
			figure.stance(classId)
			figure.wear(row.id)
		end
	end

	function rebuild()
		if not panel.isOpen() then
			return
		end
		local state = Profile.get()
		local playing = if state then state.classId or "InfernoBrawler" else "InfernoBrawler"
		local classId = browsing or playing
		local worn: { [string]: string } = (if state then state.worn or {} else {}) :: any
		if not figure then
			figure = Mannequin.build(window, classId, worn.look)
		end
		for kind, button in shelfButtons do
			button.TextColor3 = if kind == shelf then Palette.GOLD else Palette.MUTED
		end
		for name, button in filterButtons do
			button.TextColor3 = if name == filter then Palette.GOLD else Palette.MUTED
		end
		for id, crest in crests do
			crest.button.Visible = shelf == "look"
			crest.button.BackgroundTransparency = if id == classId then 0.1 else 0.7
		end
		if shelf ~= "look" then
			classId = playing
		end
		for _, child in list:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		for i, row in WardrobePanel.rows(shelf, classId, state, search, filter) do
			local mine = classId == playing
			local on = mine and worn[row.kind] == row.id
			local line = HudKit.frame(
				list,
				row.id,
				UDim2.new(),
				UDim2.new(1, -10, 0, 40),
				if on then Palette.ASH else Palette.INK,
				0.5
			)
			line.LayoutOrder = i
			HudKit.corner(line, 4)
			local badge = HudKit.frame(
				line,
				"Badge",
				UDim2.fromOffset(0, 8),
				UDim2.fromOffset(2, 24),
				if row.hex then Color3.fromHex(row.hex) else TIER_COLOR[row.tier] or Palette.FAINT,
				0
			)
			badge.ZIndex = 2
			HudKit.label(
				line,
				"Name",
				row.name,
				14,
				if row.owned then Palette.TEXT else Palette.FAINT,
				UDim2.fromOffset(12, 3),
				UDim2.new(1, -200, 0, 20),
				nil,
				HudKit.STRONG
			)
			HudKit.label(
				line,
				"Tier",
				if row.owned then row.tier else row.tier .. "   " .. row.need,
				11,
				Palette.FAINT,
				UDim2.fromOffset(12, 21),
				UDim2.new(1, -120, 0, 15)
			)
			if row.owned and mine then
				local button = HudKit.button(
					line,
					"Wear",
					if on then "WORN" else "WEAR",
					UDim2.new(1, -86, 0.5, -13),
					UDim2.fromOffset(76, 26),
					function()
						if
							not on
							and Requests.fire("WearRequest", { kind = row.kind, id = row.id })
						then
							SfxController.play("UiConfirm")
						end
					end
				)
				button.TextSize = 12
				button.TextColor3 = if on then Palette.GOLD else Palette.TEXT
			else
				Icons.draw(line, "Lock", UDim2.new(1, -30, 0.5, -9), 18, Palette.FAINT)
			end
			line.MouseEnter:Connect(function()
				preview(row, classId)
			end)
			if on then
				preview(row, classId)
			end
		end
		if shelf == "look" and browsing and browsing ~= playing then
			under.Text = "Play as " .. Classes[classId].name .. " to wear these"
			if figure then
				figure.stance(classId)
				figure.wear(Cosmetics.default("look", classId))
			end
		end
	end
	Profile.onChanged(function()
		rebuild()
	end)
	return {
		panel = panel,
		step = function(dt)
			if figure then
				figure.step(dt)
			end
		end,
	}
end

return WardrobePanel
