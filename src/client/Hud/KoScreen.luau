--!strict
--[[
	What a knockout looks like to the two who were in it. The one who fell: the screen loses its colour, and a card at the
	foot says who, with what, and how the last exchange went, above the wait for the next life. The one who won: the same
	card, small and brief. The numbers are the server's (KoHappened); the card for the fallen appears with the collapse
	itself, so it never waits on them. It is a white sheet (Palette.PAPER), scaled down where the screen is narrow.
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local ConserveMotion = require("../Settings/ConserveMotion")
local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local HudKit = require("./HudKit")
local KoFx = require("../Feedback/KoFx")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Palette = require("./Palette")
local Requests = require("../Requests")
local SfxController = require("../Audio/SfxController")
local Timings = require(ReplicatedStorage.Shared.Config.Timings)

type Side = { parries: number, biggest: number, biggestMove: string? }
export type Report = {
	role: "victim" | "killer",
	foe: { name: string, id: number, classId: string?, level: number?, title: string? }?,
	move: string,
	mine: Side,
	theirs: Side,
	earliestAt: number?,
	respawnAt: number?,
}
export type Screen = { step: (dt: number) -> (), show: (Report) -> (), hide: () -> () }

local KoScreen = {}

local PAPER = Palette.PAPER
local SIZE = Vector2.new(560, 196)
local ROOM = Vector2.new(24, 130) -- its margins, and what it stands on
local GREY_MS = 420

local function biggest(side: Side): string
	return if side.biggest > 0
		then string.format("%d  %s", math.floor(side.biggest + 0.5), side.biggestMove or "")
		else "none"
end

local function describe(foe: any): string
	if not foe then
		return "Nobody's doing but the ground's"
	end
	local class = if foe.classId then Classes[foe.classId] else nil
	local parts = { (class or Classes.InfernoBrawler).name, "Lv " .. tostring(foe.level or 1) }
	local title = if type(foe.title) == "string" then Cosmetics.item("title", foe.title) else nil
	if title and title.name ~= "" then
		table.insert(parts, title.name)
	end
	return table.concat(parts, "   ")
end

function KoScreen.build(screen: ScreenGui): Screen
	local group = Instance.new("CanvasGroup")
	group.Name = "KoCard"
	group.AnchorPoint = Vector2.new(0.5, 1)
	group.Position = UDim2.new(0.5, 0, 1, -110)
	group.Size = UDim2.fromOffset(SIZE.X, SIZE.Y)
	group.GroupTransparency = 1
	group.Visible = false
	group.Parent = screen
	HudKit.paper(group)
	local fit = HudKit.fitted(group, SIZE, ROOM)
	fit()
	local function text(
		name: string,
		size: number,
		color: Color3,
		x: number,
		y: number,
		w: number,
		font: Enum.Font?,
		align: Enum.TextXAlignment?
	)
		return HudKit.label(
			group,
			name,
			"",
			size,
			color,
			UDim2.fromOffset(x, y),
			UDim2.fromOffset(w, size + 6),
			align,
			font
		)
	end
	local heading = text("Heading", 30, PAPER.TEXT, 22, 12, 330, HudKit.DISPLAY)
	local foe = text("Foe", 13, PAPER.MUTED, 22, 48, 330)
	local move =
		text("Move", 18, PAPER.EMBER, 300, 18, 238, HudKit.STRONG, Enum.TextXAlignment.Right)
	local moveHint = text("MoveHint", 11, PAPER.FAINT, 300, 42, 238, nil, Enum.TextXAlignment.Right)
	moveHint.Text = "Killing move"
	HudKit.frame(
		group,
		"Rule",
		UDim2.fromOffset(22, 74),
		UDim2.new(1, -44, 0, 1),
		PAPER.CRIMSON,
		0.4
	)
	text("You", 11, PAPER.FAINT, 200, 80, 160).Text = "You"
	local themHead = text("Them", 11, PAPER.FAINT, 370, 80, 168)
	local cells: { [string]: TextLabel } = {}
	for i, row in { { "Parries", "Parries landed" }, { "Biggest", "Biggest hit" } } do
		local y = 98 + (i - 1) * 22
		text(row[1] .. "Name", 13, PAPER.MUTED, 22, y, 170).Text = row[2]
		cells["mine" .. row[1]] = text("Mine" .. row[1], 14, PAPER.TEXT, 200, y, 165, HudKit.STRONG)
		cells["theirs" .. row[1]] =
			text("Theirs" .. row[1], 14, PAPER.TEXT, 370, y, 168, HudKit.STRONG)
	end
	local wait_ = text("Wait", 13, PAPER.MUTED, 22, 162, 300)
	local rise = HudKit.button(
		group,
		"Rise",
		"RISE",
		UDim2.new(1, -132, 1, -44),
		UDim2.fromOffset(110, 32),
		function()
			if Requests.fire("RespawnRequest") then
				SfxController.play("UiConfirm")
			end
		end,
		"primary"
	)

	local grey: ColorCorrectionEffect? = nil
	local role: string? = nil
	local earliestAt: number?, respawnAt: number?, hideAt: number? = nil, nil, nil

	local function colour(on: boolean)
		if on and not grey then
			local made = Instance.new("ColorCorrectionEffect")
			made.Name = "KoGrey"
			made.Parent = Lighting
			grey = made
			HudKit.tween(made, Ms.seconds(GREY_MS), {
				Saturation = -0.75,
				Contrast = 0.12,
				Brightness = -0.06,
			})
		elseif not on and grey then
			grey:Destroy()
			grey = nil
		end
	end
	local function hide()
		role, hideAt, earliestAt, respawnAt = nil, nil, nil, nil
		group.Visible = false
		group.GroupTransparency = 1
		colour(false)
	end
	local function open(as: string)
		role = as
		group.Visible = true
		group.Position = UDim2.new(0.5, 0, 1, if ConserveMotion.isOn() then -110 else -86)
		HudKit.tween(group, Ms.seconds(Timings.panelOpenMs), {
			GroupTransparency = 0,
			Position = UDim2.new(0.5, 0, 1, -110),
		})
		rise.Visible = false
		wait_.Text = ""
	end
	local function clear()
		foe.Text, move.Text, themHead.Text = "", "", ""
		moveHint.Visible = false
		for _, cell in cells do
			cell.Text = ""
		end
	end

	KoFx.onCollapse(function(_, own)
		if own then
			colour(true)
			if role ~= "victim" then -- the numbers may come before the fall is seen here, or after
				clear()
				heading.Text = "KNOCKED OUT"
				heading.TextColor3 = PAPER.CRIMSON
				open("victim")
			end
		end
	end)
	Players.LocalPlayer.CharacterAdded:Connect(hide)

	return {
		hide = hide,
		show = function(report)
			if report.role == "killer" and role == "victim" then
				return -- both fell at once: our own card stays
			end
			if role ~= report.role then
				open(report.role)
			end
			local won = report.role == "killer"
			heading.Text = if won then "KNOCKOUT" else "KNOCKED OUT"
			heading.TextColor3 = if won then PAPER.EMBER else PAPER.CRIMSON
			foe.Text = if report.foe
				then report.foe.name .. "   " .. describe(report.foe)
				else describe(nil)
			themHead.Text = if report.foe then report.foe.name else ""
			move.Text = report.move
			moveHint.Visible = true
			cells.mineParries.Text = tostring(report.mine.parries)
			cells.theirsParries.Text = if report.foe then tostring(report.theirs.parries) else ""
			cells.mineBiggest.Text = biggest(report.mine)
			cells.theirsBiggest.Text = if report.foe then biggest(report.theirs) else ""
			earliestAt, respawnAt = report.earliestAt, report.respawnAt
			hideAt = if won then os.clock() + Ms.seconds(Timings.koWinnerCardMs) else nil
		end,
		step = function()
			if role == nil then
				return
			end
			fit()
			if hideAt and os.clock() >= hideAt then
				hide()
				return
			end
			if respawnAt then
				local now = workspace:GetServerTimeNow()
				wait_.Text = string.format("Back in %.1f s", math.max(0, respawnAt - now))
				rise.Visible = earliestAt ~= nil and now >= earliestAt
			end
		end,
	}
end

return KoScreen
