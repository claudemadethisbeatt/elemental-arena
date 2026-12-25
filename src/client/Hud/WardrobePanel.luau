--!strict
--[[
	The wardrobe: a figure that wears, or does, whatever is under the pointer (or held by a finger), that a press leaves on,
	and that can be turned by hand; and everything there is, owned or not, with what opens it. A small drawing of the body
	says what would change. Four categories, each with its shelves:

	  Style     outfits, hair, extras
	  Moves     the six gestures of the row (one is chosen, then what goes there), the way to stand, to win, to enter
	  Effects   drop colours, falls, knockout bursts, trails
	  Name      titles and cards, shown on a card as others will read it

	Looks can be browsed for every class; only the class being played can put one on. Wearing is a request: WORN appears when
	the server's next profile says so. At the foot stands what the next levels open.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local CardArt = require("./CardArt")
local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local Config = require(ReplicatedStorage.Shared.Config.Cosmetics)
local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local HudKit = require("./HudKit")
local IconData = require("./IconData")
local Icons = require("./Icons")
local Mannequin = require("../Cosmetics/Mannequin")
local Ms = require(ReplicatedStorage.Shared.Ms)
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
	clip: string?,
}

local PAPER = Palette.PAPER

local WardrobePanel = {}

type Shelf = { kind: Cosmetics.Kind, name: string }
local CATEGORIES: { { name: string, shelves: { Shelf } } } = {
	{
		name = "Style",
		shelves = {
			{ kind = "look", name = "Looks" },
			{ kind = "hair", name = "Hair" },
			{ kind = "extra", name = "Extras" },
		},
	},
	{
		name = "Moves",
		shelves = {
			{ kind = "emote", name = "Emotes" },
			{ kind = "idle", name = "Idle" },
			{ kind = "victory", name = "Victory" },
			{ kind = "entrance", name = "Entrance" },
		},
	},
	{
		name = "Effects",
		shelves = {
			{ kind = "aura", name = "Drop" },
			{ kind = "fall", name = "Fall" },
			{ kind = "burst", name = "Knockout" },
			{ kind = "trail", name = "Trail" },
		},
	},
	{
		name = "Name",
		shelves = {
			{ kind = "title", name = "Titles" },
			{ kind = "card", name = "Cards" },
		},
	},
}
WardrobePanel.CATEGORIES = CATEGORIES
local FILTERS = { "All", "Owned", "Locked" }
local TIER_COLOR: { [string]: Color3 } = {
	Starter = PAPER.TRACK,
	Fighter = PAPER.MUTED,
	Veteran = Palette.EMBER,
	Champion = Palette.GOLD,
	Mythic = PAPER.CRIMSON,
	Sovereign = PAPER.TEXT,
	Ascendant = Color3.fromHex("2F6E8F"),
	Eternal = Color3.fromHex("6A3FA0"),
	Deed = PAPER.GOLD,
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
		hex: string?,
		clip: string?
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
			clip = clip,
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
			if item.classId ~= nil and item.classId ~= classId then
				continue -- another class's own gesture: this one can never have it
			end
			add(
				item.id,
				if item.name == "" then "No title" else item.name,
				item.level,
				if item.level <= 0 then "Deed" else Config.tierOf(item.level),
				item.hint,
				item.hex,
				item.clip
			)
		end
	end
	return out
end

-- What another look would change on the body, in words: "Changes head, chest   New finish".
local PLACES: { { string } } = {
	{ "head", "Head" },
	{ "shoulders", "LeftUpperArm", "RightUpperArm" },
	{ "chest", "UpperTorso" },
	{ "forearms", "LeftLowerArm", "RightLowerArm" },
	{ "fists", "LeftHand", "RightHand" },
	{ "hips", "LowerTorso" },
	{ "thighs", "LeftUpperLeg", "RightUpperLeg" },
	{ "shins", "LeftLowerLeg", "RightLowerLeg" },
	{ "boots", "LeftFoot", "RightFoot" },
}
function WardrobePanel.difference(changes: Cosmetics.Changes): string
	local names: { string } = {}
	for _, place in PLACES do
		for i = 2, #place do
			if changes.limbs[place[i]] == "shape" then
				table.insert(names, place[1])
				break
			end
		end
	end
	local parts: { string } = {}
	if #names > 4 then
		table.insert(parts, string.format("Changes %d of %d places", #names, #PLACES))
	elseif #names > 0 then
		table.insert(parts, "Changes " .. table.concat(names, ", "))
	end
	if changes.finish then
		table.insert(parts, "New finish")
	end
	return if #parts > 0 then table.concat(parts, "   ") else "What you wear now"
end

-- The body as a small drawing, a bar for each limb: deep where a piece would change, pale gold where only its finish
-- would, grey where nothing would.
local FIGURE: { [string]: { number } } = {
	Head = { 17, 0, 10, 10 },
	UpperTorso = { 14, 12, 16, 14 },
	LowerTorso = { 14, 27, 16, 6 },
	LeftUpperArm = { 7, 12, 6, 11 },
	RightUpperArm = { 31, 12, 6, 11 },
	LeftLowerArm = { 5, 24, 6, 10 },
	RightLowerArm = { 33, 24, 6, 10 },
	LeftHand = { 5, 35, 6, 5 },
	RightHand = { 33, 35, 6, 5 },
	LeftUpperLeg = { 14, 34, 7, 13 },
	RightUpperLeg = { 23, 34, 7, 13 },
	LeftLowerLeg = { 14, 48, 7, 13 },
	RightLowerLeg = { 23, 48, 7, 13 },
	LeftFoot = { 12, 62, 9, 5 },
	RightFoot = { 23, 62, 9, 5 },
}
local function drawing(parent: Instance): (changes: Cosmetics.Changes?) -> ()
	local frame =
		HudKit.frame(parent, "Changes", UDim2.fromOffset(10, 10), UDim2.fromOffset(44, 68))
	frame.ZIndex = 3
	local bars: { [string]: Frame } = {}
	for limb, at in FIGURE do
		local bar = HudKit.frame(
			frame,
			limb,
			UDim2.fromOffset(at[1], at[2]),
			UDim2.fromOffset(at[3], at[4]),
			PAPER.TRACK,
			0
		)
		HudKit.corner(bar, 2)
		bars[limb] = bar
	end
	return function(changes)
		frame.Visible = changes ~= nil
		for limb, bar in bars do
			local how = if changes then changes.limbs[limb] else nil
			bar.BackgroundColor3 = if how == "shape"
				then PAPER.EMBER
				elseif how == "finish" then PAPER.BUTTON
				else PAPER.TRACK
		end
	end
end

-- What putting `id` in one of these places would touch: the head for hair, and the limbs an extra hangs on.
function WardrobePanel.touched(kind: Cosmetics.Kind, id: string): Cosmetics.Changes
	local out: Cosmetics.Changes = { limbs = {}, shapes = 0, finish = false }
	if kind == "hair" then
		out.limbs.Head, out.shapes = "shape", 1
	else
		for _, extra in Config.EXTRAS do
			if extra.id ~= id then
				continue
			end
			for _, block in extra.blocks do
				if out.limbs[block.limb] == nil then
					out.limbs[block.limb] = "shape"
					out.shapes += 1
				end
			end
		end
	end
	return out
end

type Line = {
	button: TextButton,
	badge: Frame,
	name: TextLabel,
	tier: TextLabel,
	wear: TextButton,
	worn: TextLabel,
	lock: Frame,
	row: Row?,
}

-- Three shapes of the same sheet. Fingers need more room than a pointer, and an upright screen puts the figure on top.
export type Shape = "Desk" | "Low" | "Upright"
function WardrobePanel.shapeFor(viewport: Vector2): Shape
	if viewport.X < viewport.Y * 0.8 and viewport.X < 700 then
		return "Upright"
	elseif viewport.Y < 480 then
		return "Low"
	end
	return "Desk"
end

local SHAPES: { [string]: { size: Vector2, window: Vector2, control: number, line: number } } = {
	Desk = { size = Vector2.new(880, 560), window = Vector2.new(280, 416), control = 28, line = 40 },
	Low = { size = Vector2.new(780, 400), window = Vector2.new(214, 254), control = 34, line = 52 },
	Upright = {
		size = Vector2.new(440, 800),
		window = Vector2.new(392, 250),
		control = 36,
		line = 54,
	},
}
local SPACE = 6
local WORDS = 58 -- the three lines under the figure
local FOOT = 17 -- the line under the list
local CARD = 46 -- the card over the figure's feet
local TURN_PER_PIXEL = 0.012
local ASKED_MS = 1500 -- how long an answer to WEAR may take

function WardrobePanel.build(screen: ScreenGui): Wardrobe
	local figure: Mannequin.Mannequin? = nil
	local shelf: Cosmetics.Kind = "look"
	local category = CATEGORIES[1]
	local place = 1 -- which of the six gestures is being chosen
	local filter, search = "All", ""
	local browsing: string? = nil -- a class, when it is not the one being played
	local played: string? = nil
	local chosen: Row? = nil -- pressed: it stays on the figure
	local under: Row? = nil -- under the pointer, or held by a finger: it is on the figure for as long
	local asked: { kind: Cosmetics.Kind, id: string, at: number }? = nil
	local shape: Shape = "Desk"
	local listed = "" -- which list is on the screen: a new one starts at its top
	local rebuild: () -> ()
	local show: () -> ()
	local dragging: InputObject? = nil
	local dragged = 0

	local panel = Panel.build(screen, "Wardrobe", "WARDROBE", SHAPES.Desk.size, function(open)
		if open then
			browsing, chosen, under, asked = nil, nil, nil, nil
			listed = ""
			rebuild()
		else
			dragging = nil
			if figure then
				figure.destroy()
				figure = nil
			end
		end
	end)
	local body = panel.body
	local window = HudKit.cell(body, "Window", UDim2.new(), UDim2.new())
	window.Active = true -- a drag here turns the figure, not the view behind the sheet
	local draw = drawing(window)
	-- the name as others read it, for titles and cards
	local card = HudKit.sheet(window, "Card", UDim2.new(), UDim2.new())
	card.ZIndex = 3
	card.Visible = false
	local cardName = HudKit.label(
		card,
		"CardName",
		Players.LocalPlayer.DisplayName,
		15,
		PAPER.TEXT,
		UDim2.fromOffset(12, 5),
		UDim2.new(1, -24, 0, 19),
		nil,
		HudKit.STRONG
	)
	cardName.TextTruncate = Enum.TextTruncate.AtEnd
	local cardTitle = HudKit.label(
		card,
		"CardTitle",
		"",
		11,
		PAPER.MUTED,
		UDim2.fromOffset(12, 24),
		UDim2.new(1, -24, 0, 15)
	)
	local reset = HudKit.button(
		window,
		"ResetSpin",
		"RESET SPIN",
		UDim2.new(),
		UDim2.new(),
		function()
			if figure then
				figure.home()
				SfxController.play("UiClick")
			end
		end,
		"plain"
	)
	reset.TextSize = 11
	reset.ZIndex = 3
	reset.AnchorPoint = Vector2.new(1, 1)
	reset.Position = UDim2.new(1, -8, 1, -8)
	local words = HudKit.frame(body, "Words", UDim2.new(), UDim2.new())
	local function word(
		name: string,
		y: number,
		size: number,
		color: Color3,
		font: Enum.Font?
	): TextLabel
		local made = HudKit.label(
			words,
			name,
			"",
			size,
			color,
			UDim2.fromOffset(0, y),
			UDim2.new(1, 0, 0, size + 4),
			Enum.TextXAlignment.Center,
			font
		)
		made.TextTruncate = Enum.TextTruncate.AtEnd
		return made
	end
	local caption = word("Caption", 2, 15, PAPER.TEXT, HudKit.STRONG)
	local need = word("Under", 22, 12, PAPER.MUTED)
	local differs = word("Differs", 40, 12, PAPER.EMBER)

	local right = HudKit.frame(body, "Right", UDim2.new(), UDim2.new())
	local arrange: () -> ()
	local function open(kind: Cosmetics.Kind)
		shelf = kind
		chosen, under = nil, nil
		SfxController.play("UiClick")
		arrange()
		rebuild()
	end
	local tabs: { TextButton } = {}
	local shelfButtons: { [string]: TextButton } = {}
	for i, group in CATEGORIES do
		tabs[i] = HudKit.button(
			right,
			"Category" .. group.name,
			string.upper(group.name),
			UDim2.new(),
			UDim2.new(),
			function()
				category = group
				open(group.shelves[1].kind)
			end,
			"plain"
		)
		tabs[i].TextSize = 13
		for _, entry in group.shelves do
			local button = HudKit.button(
				right,
				"Shelf" .. entry.name,
				string.upper(entry.name),
				UDim2.new(),
				UDim2.new(),
				function()
					category = group
					open(entry.kind)
				end,
				"plain"
			)
			button.TextSize = 11
			shelfButtons[entry.kind] = button
		end
	end
	local places: { TextButton } = {}
	for i = 1, Cosmetics.EMOTE_PLACES do
		places[i] = HudKit.button(right, "Place" .. i, "", UDim2.new(), UDim2.new(), function()
			place = i
			chosen, under = nil, nil
			SfxController.play("UiClick")
			rebuild()
		end, "plain")
		places[i].TextSize = 11
		places[i].TextTruncate = Enum.TextTruncate.AtEnd
	end
	local crests: { [string]: { button: TextButton, icon: Icons.Icon } } = {}
	for _, classId in IconData.CRESTS do
		local button = HudKit.button(
			right,
			"Class" .. classId,
			"",
			UDim2.new(),
			UDim2.fromOffset(34, 34),
			function()
				browsing = classId
				chosen, under = nil, nil
				SfxController.play("UiClick")
				rebuild()
			end
		)
		crests[classId] =
			{ button = button, icon = Icons.crest(button, classId, UDim2.fromOffset(6, 6), 22) }
	end
	local box = Instance.new("TextBox")
	box.Name = "Search"
	box.BackgroundColor3 = PAPER.CELL
	box.BackgroundTransparency = 0
	box.BorderSizePixel = 0
	box.Font = HudKit.BODY
	box.TextSize = 13
	box.TextColor3 = PAPER.TEXT
	box.PlaceholderText = "Search"
	box.PlaceholderColor3 = PAPER.FAINT
	box.Text = ""
	box.ClearTextOnFocus = false
	box.ClipsDescendants = true
	box.Parent = right
	HudKit.corner(box, 4)
	HudKit.hairline(box, PAPER.EMBER, 0)
	box:GetPropertyChangedSignal("Text"):Connect(function()
		if box.Text ~= search then
			search = string.sub(box.Text, 1, 40)
			rebuild()
		end
	end)
	local filterButtons: { [string]: TextButton } = {}
	for _, name in FILTERS do
		filterButtons[name] = HudKit.button(
			right,
			"Filter" .. name,
			name,
			UDim2.new(),
			UDim2.new(),
			function()
				filter = name
				SfxController.play("UiClick")
				rebuild()
			end,
			"plain"
		)
		filterButtons[name].TextSize = 11
	end
	local list = Instance.new("ScrollingFrame")
	list.Name = "List"
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 4
	list.ScrollBarImageColor3 = PAPER.EMBER
	list.ScrollingDirection = Enum.ScrollingDirection.Y
	list.CanvasSize = UDim2.new()
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.Parent = right
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	local nothing = HudKit.label(
		right,
		"Nothing",
		"Nothing here by that name",
		13,
		PAPER.MUTED,
		UDim2.new(),
		UDim2.new(1, 0, 0, 20),
		Enum.TextXAlignment.Center
	)

	local foot =
		HudKit.label(right, "Next", "", 12, PAPER.MUTED, UDim2.new(), UDim2.new(1, 0, 0, FOOT))
	foot.TextTruncate = Enum.TextTruncate.AtEnd

	-- Where something of this kind is worn: a gesture in the place that was picked.
	local function placeOf(kind: Cosmetics.Kind): Cosmetics.Kind
		return if kind == "emote" then "emote" .. place else kind
	end
	local function ask(row: Row)
		if asked then
			return
		end
		local kind = placeOf(row.kind)
		if Requests.fire("WearRequest", { kind = kind, id = row.id }) then
			asked = { kind = kind, id = row.id, at = os.clock() }
			chosen = row
			SfxController.play("UiClick")
			rebuild()
		else
			SfxController.play("UiDenied")
		end
	end

	-- The rows are made once and written over: a list that is built anew under the pointer loses its place and its press.
	local lines: { Line } = {}
	local function lineAt(index: number): Line
		local known = lines[index]
		if known then
			return known
		end
		local button = Instance.new("TextButton")
		button.Text = ""
		button.AutoButtonColor = false
		button.BorderSizePixel = 0
		button.LayoutOrder = index
		button.Parent = list
		HudKit.corner(button, 4)
		local badge = HudKit.frame(
			button,
			"Badge",
			UDim2.new(0, 0, 0.5, -12),
			UDim2.fromOffset(3, 24),
			PAPER.FAINT,
			0
		)
		local name = HudKit.label(
			button,
			"Name",
			"",
			14,
			PAPER.TEXT,
			UDim2.new(0, 12, 0.5, -18),
			UDim2.new(1, -108, 0, 20),
			nil,
			HudKit.STRONG
		)
		name.TextTruncate = Enum.TextTruncate.AtEnd
		local tier = HudKit.label(
			button,
			"Tier",
			"",
			11,
			PAPER.FAINT,
			UDim2.new(0, 12, 0.5, 1),
			UDim2.new(1, -108, 0, 15)
		)
		tier.TextTruncate = Enum.TextTruncate.AtEnd
		local line: Line
		local wear = HudKit.button(button, "Wear", "WEAR", UDim2.new(), UDim2.new(), function()
			if line.row then
				ask(line.row)
			end
		end, "primary")
		wear.AnchorPoint = Vector2.new(1, 0.5)
		wear.Position = UDim2.new(1, -8, 0.5, 0)
		wear.TextSize = 12
		local worn = HudKit.label(
			button,
			"Worn",
			"WORN",
			12,
			PAPER.CRIMSON,
			UDim2.new(1, -92, 0.5, -9),
			UDim2.fromOffset(84, 18),
			Enum.TextXAlignment.Center,
			HudKit.STRONG
		)
		local lock =
			HudKit.frame(button, "Lock", UDim2.new(1, -58, 0.5, -9), UDim2.fromOffset(18, 18))
		Icons.draw(lock, "Lock", UDim2.new(), 18, PAPER.FAINT)
		line = {
			button = button,
			badge = badge,
			name = name,
			tier = tier,
			wear = wear,
			worn = worn,
			lock = lock,
			row = nil,
		}
		local function on()
			under = line.row
			show()
		end
		local function off()
			if under == line.row then
				under = nil
				show()
			end
		end
		button.MouseEnter:Connect(on)
		button.MouseLeave:Connect(off)
		-- a finger does not hover: it holds, and a tap keeps the thing on
		button.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.Touch then
				on()
			end
		end)
		button.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.Touch then
				off()
			end
		end)
		button.Activated:Connect(function()
			chosen = line.row
			SfxController.play("UiClick")
			rebuild()
		end)
		lines[index] = line
		return line
	end

	-- What the class being looked at has on: its own look when it is played, its first when it is not.
	local function standing(): (string, string, { [string]: string })
		local state = Profile.get()
		local playing = if state then state.classId or "InfernoBrawler" else "InfernoBrawler"
		local worn: { [string]: string } = (if state then state.worn or {} else {}) :: any
		local classId = if shelf == "look" then browsing or playing else playing
		local look = if classId == playing then worn.look else nil
		return classId, look or Cosmetics.default("look", classId), worn
	end

	-- Puts on the figure what is under the pointer, else what was pressed, else what is worn.
	function show()
		local classId, look, worn = standing()
		local row = under or chosen
		local on = worn[placeOf(shelf)]
		local wearing = look
		local clip: string?, light: Color3?, idle: string? = nil, nil, worn.idle
		local state = Profile.get()
		local slot = if state and state.slots then state.slots[classId] else nil
		local outfit: { hair: string?, extra: string?, level: number? } =
			{ hair = worn.hair, extra = worn.extra, level = if slot then slot.level else 1 }
		if row then
			caption.Text = row.name
			need.Text = if row.owned then row.tier else row.tier .. "   " .. row.need
			if row.kind == "look" then
				wearing = row.id
			end
		else
			local known = Config.BY_ID[look]
			local item = if shelf ~= "look" and on then Cosmetics.item(shelf, on) else nil
			caption.Text = if item
				then (if item.name == "" then "No title" else item.name)
				elseif known then known.name
				else ""
			need.Text = if browsing and browsing ~= played
				then "Play as " .. Classes[classId].name .. " to wear these"
				else "Worn now"
		end
		if shelf == "look" then
			local changes = Cosmetics.changes(look, wearing)
			draw(changes)
			differs.Text = if row then WardrobePanel.difference(changes) else ""
		else
			local id = if row then row.id else on
			differs.Text = if row and row.id == on then "What you wear now" else ""
			local item = if id then Cosmetics.item(shelf, id) else nil
			local worked = shelf == "hair" or shelf == "extra"
			local tried = if worked and row and row.id ~= on then row.id else nil
			draw(if tried then WardrobePanel.touched(shelf, tried) else nil)
			if worked then
				(outfit :: any)[shelf] = id
			elseif shelf == "idle" then
				idle = id
			elseif shelf == "aura" or shelf == "trail" then
				light = if item and item.hex then Color3.fromHex(item.hex) else nil
			elseif item then
				clip = item.clip
			end
		end
		card.Visible = category.name == "Name"
		if card.Visible then
			local named = if shelf == "title" and row then row.id else worn.title or "None"
			local title = Cosmetics.item("title", named)
			cardTitle.Text = if title and title.name ~= "" then title.name else "No title worn"
			CardArt.dress(card, if shelf == "card" and row then row.id else worn.card)
		end
		if asked then
			need.Text = "Putting it on"
		end
		if figure then
			figure.stance(classId)
			figure.idle(idle)
			figure.pose(clip)
			figure.glow(light)
			figure.wear(wearing, outfit)
		end
	end

	function rebuild()
		if not panel.isOpen() then
			return
		end
		local state = Profile.get()
		local playing = if state then state.classId or "InfernoBrawler" else "InfernoBrawler"
		if played ~= playing then
			-- another class now: what was being looked at was the old one's
			if played ~= nil then
				browsing, chosen, under = nil, nil, nil
			end
			played = playing
		end
		local classId, look, worn = standing()
		if asked and worn[asked.kind] == asked.id then
			asked = nil
			SfxController.play("UiConfirm")
			if figure then
				figure.flourish()
			end
		end
		if not figure then
			figure = Mannequin.build(window, classId, look)
		end
		for i, group in CATEGORIES do
			tabs[i].TextColor3 = if group == category then PAPER.EMBER else PAPER.MUTED
		end
		for kind, button in shelfButtons do
			button.TextColor3 = if kind == shelf then PAPER.EMBER else PAPER.MUTED
		end
		for i, button in places do
			local item = Cosmetics.item("emote", worn["emote" .. i] or "")
			button.Text = if item then item.name else tostring(i)
			button.TextColor3 = if i == place then PAPER.EMBER else PAPER.MUTED
		end
		for name, button in filterButtons do
			button.TextColor3 = if name == filter then PAPER.EMBER else PAPER.MUTED
		end
		for id, crest in crests do
			crest.button.Visible = shelf == "look"
			crest.button.BackgroundTransparency = if id == classId then 0 else 0.35
		end
		local rows = WardrobePanel.rows(shelf, classId, state, search, filter)
		local fit = SHAPES[shape]
		for i, row in rows do
			local line = lineAt(i)
			line.row = row
			-- the same thing, said anew: what the pointer rests on may be owned by now
			if under and under.id == row.id and under.kind == row.kind then
				under = row
			end
			if chosen and chosen.id == row.id and chosen.kind == row.kind then
				chosen = row
			end
			local mine = classId == playing
			local kind = placeOf(row.kind)
			local on = mine and worn[kind] == row.id
			local waiting = asked ~= nil and asked.id == row.id and asked.kind == kind
			line.button.Name = row.id
			line.button.Visible = true
			line.button.Size = UDim2.new(1, -10, 0, fit.line)
			line.button.BackgroundColor3 = if on or (chosen and chosen.id == row.id)
				then PAPER.CELL_LIT
				else PAPER.CELL
			line.badge.BackgroundColor3 = if row.hex
				then Color3.fromHex(row.hex)
				else TIER_COLOR[row.tier] or PAPER.FAINT
			line.name.Text = row.name
			line.name.TextColor3 = if row.owned then PAPER.TEXT else PAPER.FAINT
			local elsewhere = false
			for i_ = 1, if mine and shelf == "emote" and not on then Cosmetics.EMOTE_PLACES else 0 do
				elsewhere = elsewhere or worn["emote" .. i_] == row.id
			end
			line.tier.Text = if not row.owned
				then row.tier .. "   " .. row.need
				elseif elsewhere then row.tier .. "   In the row: these two change places"
				else row.tier
			line.wear.Visible = row.owned and mine and not on
			line.wear.Text = if waiting then "..." else "WEAR"
			line.wear.Size = UDim2.fromOffset(84, fit.line - 12)
			line.worn.Visible = on
			line.lock.Visible = not row.owned
		end
		for i = #rows + 1, #lines do
			lines[i].button.Visible = false
			lines[i].button.Name = "Spare"
			lines[i].row = nil
		end
		nothing.Visible = #rows == 0
		local level = if state and state.classId == classId then state.level else nil
		local at, opens = nil :: number?, {}
		if level then
			at, opens = Cosmetics.nextUnlock(classId, level)
		end
		foot.Text = if at
			then string.format("Level %d opens  %s", at, table.concat(opens, "   "))
			elseif level then "Every level's things are yours"
			else ""
		local now = table.concat({ shelf, classId, filter, search }, "|")
		if now ~= listed then
			listed = now
			list.CanvasPosition = Vector2.zero
		end
		show()
	end

	-- Puts everything where this shape of sheet has it.
	function arrange()
		local fit = SHAPES[shape]
		local across = fit.size.X - 48
		local down = fit.size.Y - 84
		local control = fit.control
		window.Size = UDim2.fromOffset(fit.window.X, fit.window.Y)
		words.Position = UDim2.fromOffset(0, fit.window.Y + 4)
		words.Size = UDim2.fromOffset(fit.window.X, WORDS)
		reset.Size = UDim2.fromOffset(88, control)
		card.Position = UDim2.new(0, 10, 1, -control - CARD - 16)
		card.Size = UDim2.new(1, -20, 0, CARD)
		local x = if shape == "Upright" then 0 else fit.window.X + 20
		local y = if shape == "Upright" then fit.window.Y + WORDS + 10 else 0
		local wide = across - x
		right.Position = UDim2.fromOffset(x, y)
		right.Size = UDim2.fromOffset(wide, down - y)
		local function row(buttons: { TextButton }, from: number, tall: number, span: number?)
			local step = ((span or wide) + SPACE) / #buttons
			for i, button in buttons do
				button.Position = UDim2.fromOffset((i - 1) * step, from)
				button.Size = UDim2.fromOffset(step - SPACE, tall)
			end
		end
		row(tabs, 0, control)
		for _, group in CATEGORIES do
			local own: { TextButton } = {}
			for _, entry in group.shelves do
				local button = shelfButtons[entry.kind]
				button.Visible = group == category
				table.insert(own, button)
			end
			row(own, control + SPACE, control)
		end
		local second = control * 2 + SPACE + 8
		for i, classId in IconData.CRESTS do
			crests[classId].button.Position = UDim2.fromOffset((i - 1) * 40, second)
		end
		for i, name in FILTERS do
			filterButtons[name].Position =
				UDim2.fromOffset(wide - (#FILTERS - i + 1) * 62 + SPACE, second)
			filterButtons[name].Size = UDim2.fromOffset(56, 34)
		end
		local top = second + 42
		local left = wide - #FILTERS * 62 -- of the line the filters are on
		if shape == "Upright" and shelf == "look" then
			box.Position = UDim2.fromOffset(0, top)
			box.Size = UDim2.fromOffset(wide, control)
			top += control + 8
		else
			-- beside the crests, where there are any
			local from = if shelf == "look" then 168 else 0
			box.Position = UDim2.fromOffset(from, second)
			box.Size = UDim2.fromOffset(left - from, 34)
		end
		for _, button in places do
			button.Visible = shelf == "emote"
		end
		-- a low screen has no line to spare: there the places stand where the search is
		box.Visible = not (shape == "Low" and shelf == "emote")
		if not box.Visible then
			row(places, second, control, left - SPACE)
			search, box.Text = "", "" -- nothing is searched for where nobody can see what
		else
			row(places, top, control)
			top += if shelf == "emote" then control + 8 else 0
		end
		list.Position = UDim2.fromOffset(0, top)
		list.Size = UDim2.fromOffset(wide, down - y - top - FOOT - 4)
		foot.Position = UDim2.fromOffset(0, down - y - FOOT)
		nothing.Position = UDim2.fromOffset(0, top + 24)
	end
	arrange()

	-- a drag that starts on the figure turns it, wherever the pointer goes from there
	window.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragging = input
			dragged = input.Position.X
			if figure then
				figure.hold(true)
			end
		end
	end)
	UserInputService.InputChanged:Connect(function(input: InputObject)
		local from = dragging
		if
			from
			and figure
			and (
				input == from
				or (
					from.UserInputType == Enum.UserInputType.MouseButton1
					and input.UserInputType == Enum.UserInputType.MouseMovement
				)
			)
		then
			figure.turn((input.Position.X - dragged) * TURN_PER_PIXEL)
			dragged = input.Position.X
		end
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		local from = dragging
		if from and (input == from or input.UserInputType == from.UserInputType) then
			dragging = nil
			if figure then
				figure.hold(false)
			end
		end
	end)

	local fitSheet = panel.fit
	panel.fit = function(viewport)
		local wanted: Shape = WardrobePanel.shapeFor(viewport)
		if wanted ~= shape then
			shape = wanted
			panel.resize(SHAPES[shape].size)
			arrange()
			rebuild()
		end
		fitSheet(viewport)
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
			-- the server says nothing when it says no
			if asked and os.clock() - asked.at > Ms.seconds(ASKED_MS) then
				asked = nil
				rebuild()
				need.Text = "The server did not allow it"
				SfxController.play("UiDenied")
			end
		end,
	}
end

return WardrobePanel
