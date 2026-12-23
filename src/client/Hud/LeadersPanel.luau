--!strict
--[[
	Everybody in this server, best first: class crest, name, title, level, this session's knockouts and duel wins. Read from
	the attributes the server publishes on each Player; built again only while it is open.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local HudKit = require("./HudKit")
local Icons = require("./Icons")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Palette = require("./Palette")
local Panel = require("./Panel")
local PlayerLevel = require(ReplicatedStorage.Shared.PlayerLevel)

export type Leaders = { panel: Panel.Panel, step: (dt: number) -> () }

local PAPER = Palette.PAPER

local LeadersPanel = {}

local SIZE = Vector2.new(560, 440)
local EVERY_MS = 1000

local function number(player: Player, name: string): number
	local value = player:GetAttribute(name)
	return if type(value) == "number" then value else 0
end

-- Wins, then knockouts, then level, then name: always the same order for the same numbers.
function LeadersPanel.order(list: { Player }): { Player }
	table.sort(list, function(a, b)
		for _, name in { "Wins", "Kos" } do
			local x, y = number(a, name), number(b, name)
			if x ~= y then
				return x > y
			end
		end
		local x, y = PlayerLevel.get(a), PlayerLevel.get(b)
		if x ~= y then
			return x > y
		end
		return a.Name < b.Name
	end)
	return list
end

function LeadersPanel.build(screen: ScreenGui): Leaders
	local panel = Panel.build(screen, "Leaders", "THIS SERVER", SIZE)
	local list = Instance.new("ScrollingFrame")
	list.Name = "List"
	list.Position = UDim2.fromOffset(0, 24)
	list.Size = UDim2.new(1, 0, 1, -24)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 3
	list.ScrollBarImageColor3 = PAPER.EMBER
	list.CanvasSize = UDim2.new()
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.Parent = panel.body
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	for i, name in { "Level", "KOs", "Wins" } do
		HudKit.label(
			panel.body,
			"Head" .. name,
			name,
			12,
			PAPER.FAINT,
			UDim2.new(1, -260 + (i - 1) * 84, 0, 0),
			UDim2.fromOffset(76, 18),
			Enum.TextXAlignment.Right
		)
	end
	local waited = math.huge
	local function rebuild()
		for _, child in list:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		for i, player in LeadersPanel.order(Players:GetPlayers()) do
			local mine = player == Players.LocalPlayer
			local row = HudKit.cell(list, "Row" .. i, UDim2.new(), UDim2.new(1, -10, 0, 40), mine)
			row.LayoutOrder = i
			-- the crests are drawn in light: each keeps a dark field of its own
			local badge = HudKit.frame(
				row,
				"Badge",
				UDim2.fromOffset(6, 5),
				UDim2.fromOffset(30, 30),
				Palette.INK,
				0
			)
			HudKit.corner(badge, 4)
			local classId = player:GetAttribute("ClassId")
			Icons.crest(
				badge,
				if type(classId) == "string" then classId else "InfernoBrawler",
				UDim2.fromOffset(3, 3),
				24
			)
			HudKit.label(
				row,
				"Name",
				player.DisplayName,
				15,
				PAPER.TEXT,
				UDim2.fromOffset(44, 3),
				UDim2.new(1, -310, 0, 20),
				nil,
				HudKit.STRONG
			)
			local title = player:GetAttribute("Title")
			local worn = if type(title) == "string" then Cosmetics.item("title", title) else nil
			HudKit.label(
				row,
				"Title",
				if worn then worn.name else "",
				11,
				PAPER.EMBER,
				UDim2.fromOffset(44, 21),
				UDim2.new(1, -310, 0, 15)
			)
			for j, value in
				{ PlayerLevel.get(player), number(player, "Kos"), number(player, "Wins") }
			do
				HudKit.label(
					row,
					"Value" .. j,
					tostring(value),
					17,
					PAPER.TEXT,
					UDim2.new(1, -250 + (j - 1) * 84, 0, 8),
					UDim2.fromOffset(76, 24),
					Enum.TextXAlignment.Right,
					HudKit.DISPLAY
				)
			end
		end
	end
	return {
		panel = panel,
		step = function(dt)
			waited += dt
			if panel.isOpen() and waited > Ms.seconds(EVERY_MS) then
				waited = 0
				rebuild()
			elseif not panel.isOpen() then
				waited = math.huge
			end
		end,
	}
end

return LeadersPanel
