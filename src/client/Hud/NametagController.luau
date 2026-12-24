--!strict
--[[
	Overhead BillboardGui nametag: the name on the card its player chose (Hud/CardArt), a white sheet like everything that has
	to be read, with the level and rank under it.
	- Shows player name, level, rank title and rank tag. The insignia itself floats beside the fighter (Vfx/RankCrest).
	- AUTOMATICALLY HIDES on LocalPlayer's own character so it never clutters your view.
	- Visible on all other players; supports a global Hide/Show toggle (setAllHidden).
	- Cleans up cleanly on PlayerRemoving, CharacterRemoving, and stop().
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardArt = require("./CardArt")
local Palette = require("./Palette")
local PlayerLevel = require(ReplicatedStorage.Shared.PlayerLevel)
local Ranks = require(ReplicatedStorage.Shared.Config.Ranks)

local NametagController = {}

local PAPER = Palette.PAPER
local PLACED_SECONDS = 5
local started = false
local allHidden = false
local tagsByPlayer: { [Player]: BillboardGui } = {}
local dummyTags: { [Model]: BillboardGui } = {}
local playerConns: { [Player]: { RBXScriptConnection } } = {}
local globalConns: { RBXScriptConnection } = {}

local function destroyTag(player: Player)
	local existing = tagsByPlayer[player]
	if existing then
		existing:Destroy()
		tagsByPlayer[player] = nil
	end
end

local function updateTag(player: Player, gui: BillboardGui)
	local lvl = PlayerLevel.get(player)
	local cleanLevel = math.clamp(lvl, 1, PlayerLevel.MAX)
	local class = player:GetAttribute("ClassId")
	local rank = Ranks.forLevel(cleanLevel, class)
	local worn = player:GetAttribute("Card")

	local accent = Color3.fromHex(rank.accentHex)
	local deep = Color3.fromHex(rank.bgHex) -- the rank's own dark: what is written in it reads on paper

	local card = gui:FindFirstChild("Card") :: Frame?
	if card then
		CardArt.dress(card, if type(worn) == "string" then worn else nil)
		local stroke = card:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = deep
		end
		local stripe = card:FindFirstChild("AccentStripe") :: Frame?
		if stripe then
			stripe.BackgroundColor3 = Palette.accent(class).glow
		end
		local nameLbl = card:FindFirstChild("PlayerName") :: TextLabel?
		if nameLbl then
			nameLbl.Text = player.DisplayName
		end
		local metaLbl = card:FindFirstChild("BannerMeta") :: TextLabel?
		if metaLbl then
			metaLbl.Text = string.format("LV %d  •  %s", cleanLevel, string.upper(rank.title))
			metaLbl.TextColor3 = deep
		end
		local rankLbl = card:FindFirstChild("RankBadge") :: TextLabel?
		if rankLbl then
			rankLbl.Text = rank.tag
			rankLbl.TextColor3 = accent
			rankLbl.BackgroundColor3 = deep
		end
	end

	-- Self-hide strictly on LocalPlayer so your own screen stays completely clear.
	gui.Enabled = (player ~= Players.LocalPlayer) and not allHidden
end

local function attachToCharacter(player: Player, character: Model)
	destroyTag(player)
	if player == Players.LocalPlayer then
		return
	end

	local head = character:FindFirstChild("Head") or character:WaitForChild("Head", 3)
	-- CharacterAdded can come before the body stands in the world: it is waited for, not given up
	local since = os.clock()
	while character.Parent == nil and player.Character == character do
		if os.clock() - since > PLACED_SECONDS then
			return
		end
		task.wait()
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local adornee: Instance? = if head and head:IsA("BasePart")
		then head
		elseif root and root:IsA("BasePart") then root
		else nil
	if not adornee or not character.Parent or player.Character ~= character then
		return
	end

	local gui = Instance.new("BillboardGui")
	gui.Name = "ElementalNametag"
	gui.Adornee = adornee
	gui.Size = UDim2.fromOffset(176, 42)
	gui.StudsOffset = Vector3.new(0, 2.8, 0)
	gui.MaxDistance = 120
	gui.AlwaysOnTop = false
	gui.ResetOnSpawn = false
	gui.Enabled = not allHidden

	local card = Instance.new("Frame")
	card.Name = "Card"
	card.Size = UDim2.fromScale(1, 1)
	card.BackgroundColor3 = PAPER.SHEET
	card.BackgroundTransparency = PAPER.CLEAR
	card.BorderSizePixel = 0
	card.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = card

	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 1
	stroke.Transparency = 0.25
	stroke.Color = PAPER.EMBER
	stroke.Parent = card

	local stripe = Instance.new("Frame")
	stripe.Name = "AccentStripe"
	stripe.Size = UDim2.new(0, 4, 1, -8)
	stripe.Position = UDim2.fromOffset(4, 4)
	stripe.BorderSizePixel = 0
	stripe.BackgroundColor3 = PAPER.EMBER
	stripe.Parent = card

	local sCorner = Instance.new("UICorner")
	sCorner.CornerRadius = UDim.new(1, 0)
	sCorner.Parent = stripe

	local nameLbl = Instance.new("TextLabel")
	nameLbl.Name = "PlayerName"
	nameLbl.Position = UDim2.fromOffset(14, 4)
	nameLbl.Size = UDim2.fromOffset(122, 18)
	nameLbl.BackgroundTransparency = 1
	nameLbl.TextXAlignment = Enum.TextXAlignment.Left
	nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
	nameLbl.Font = Enum.Font.GothamBold
	nameLbl.TextSize = 12
	nameLbl.TextColor3 = PAPER.TEXT
	nameLbl.Text = player.DisplayName
	nameLbl.Parent = card

	local metaLbl = Instance.new("TextLabel")
	metaLbl.Name = "BannerMeta"
	metaLbl.Position = UDim2.fromOffset(14, 22)
	metaLbl.Size = UDim2.fromOffset(154, 14)
	metaLbl.BackgroundTransparency = 1
	metaLbl.TextXAlignment = Enum.TextXAlignment.Left
	metaLbl.TextTruncate = Enum.TextTruncate.AtEnd
	metaLbl.Font = Enum.Font.RobotoMono
	metaLbl.TextSize = 9
	metaLbl.TextColor3 = PAPER.MUTED
	metaLbl.Text = ""
	metaLbl.Parent = card

	local rankLbl = Instance.new("TextLabel")
	rankLbl.Name = "RankBadge"
	rankLbl.AnchorPoint = Vector2.new(1, 0)
	rankLbl.Position = UDim2.new(1, -6, 0, 5)
	rankLbl.Size = UDim2.fromOffset(28, 15)
	rankLbl.Font = Enum.Font.GothamBlack
	rankLbl.TextSize = 8
	rankLbl.TextColor3 = PAPER.SHEET
	rankLbl.BackgroundColor3 = PAPER.TEXT
	rankLbl.Text = "I"
	rankLbl.Parent = card

	local rCorner = Instance.new("UICorner")
	rCorner.CornerRadius = UDim.new(0, 4)
	rCorner.Parent = rankLbl

	gui.Parent = adornee
	tagsByPlayer[player] = gui
	updateTag(player, gui)
end

local function unbindPlayer(player: Player)
	destroyTag(player)
	local list = playerConns[player]
	if list then
		for _, c in list do
			c:Disconnect()
		end
		table.clear(list)
		playerConns[player] = nil
	end
end

local function bindPlayer(player: Player)
	unbindPlayer(player)
	if player == Players.LocalPlayer then
		return
	end
	local list: { RBXScriptConnection } = {}
	playerConns[player] = list

	local function refresh()
		local existing = tagsByPlayer[player]
		if existing then
			updateTag(player, existing)
		end
	end

	table.insert(list, player:GetAttributeChangedSignal("PlayerLevel"):Connect(refresh))
	table.insert(list, player:GetAttributeChangedSignal("Level"):Connect(refresh))
	table.insert(list, player:GetAttributeChangedSignal("ClassId"):Connect(refresh))
	table.insert(list, player:GetAttributeChangedSignal("Card"):Connect(refresh))
	table.insert(
		list,
		player.CharacterAdded:Connect(function(char)
			task.spawn(attachToCharacter, player, char)
		end)
	)
	table.insert(
		list,
		player.CharacterRemoving:Connect(function()
			destroyTag(player)
		end)
	)

	if player.Character then
		task.spawn(attachToCharacter, player, player.Character)
	end
end

local function tryAttachDummyTag(inst: Instance)
	if not inst:IsA("Model") or inst:GetAttribute("IsDummy") ~= true then
		return
	end
	if dummyTags[inst] then
		return
	end
	local head = inst:FindFirstChild("Head")
	local root = inst:FindFirstChild("HumanoidRootPart")
	local adornee: Instance? = if head and head:IsA("BasePart")
		then head
		elseif root and root:IsA("BasePart") then root
		else nil
	if not adornee then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "ElementalDummyNametag"
	gui.Adornee = adornee
	gui.Size = UDim2.fromOffset(128, 28)
	gui.StudsOffset = Vector3.new(0, 2.5, 0)
	gui.MaxDistance = 100
	gui.AlwaysOnTop = false
	gui.ResetOnSpawn = false
	gui.Enabled = not allHidden

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = Color3.fromHex("#1A1112")
	lbl.BackgroundTransparency = 0.2
	lbl.TextColor3 = Color3.fromHex("#FFB627")
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 11
	lbl.Text = inst.Name
	lbl.Parent = gui

	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 6)
	c.Parent = lbl

	gui.Parent = adornee
	dummyTags[inst] = gui
end

function NametagController.setAllHidden(hidden: boolean)
	allHidden = hidden
	for player, gui in tagsByPlayer do
		gui.Enabled = (player ~= Players.LocalPlayer) and not allHidden
	end
	for model, gui in dummyTags do
		if model.Parent then
			gui.Enabled = not allHidden
		end
	end
end

function NametagController.isAllHidden(): boolean
	return allHidden
end

function NametagController.start()
	if started then
		return
	end
	started = true

	for _, player in Players:GetPlayers() do
		bindPlayer(player)
	end
	for _, desc in workspace:GetChildren() do
		tryAttachDummyTag(desc)
	end
	table.insert(
		globalConns,
		workspace.ChildAdded:Connect(function(child)
			tryAttachDummyTag(child)
		end)
	)
	table.insert(
		globalConns,
		workspace.ChildRemoved:Connect(function(child)
			if child:IsA("Model") then
				local existing = dummyTags[child]
				if existing then
					existing:Destroy()
					dummyTags[child] = nil
				end
			end
		end)
	)
	table.insert(
		globalConns,
		Players.PlayerAdded:Connect(function(player)
			bindPlayer(player)
		end)
	)
	table.insert(
		globalConns,
		Players.PlayerRemoving:Connect(function(player)
			unbindPlayer(player)
		end)
	)
end

function NametagController.stop()
	started = false
	for _, c in globalConns do
		c:Disconnect()
	end
	table.clear(globalConns)
	local toClear: { Player } = {}
	for player in playerConns do
		table.insert(toClear, player)
	end
	for _, player in toClear do
		unbindPlayer(player)
	end
	for player in tagsByPlayer do
		destroyTag(player)
	end
	for model, gui in dummyTags do
		gui:Destroy()
		dummyTags[model] = nil
	end
end

return NametagController
