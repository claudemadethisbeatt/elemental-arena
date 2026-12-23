--!strict
--[[
	The shrines: which are found, and travel between them. A found one takes the player there when the server agrees; why
	it cannot be done now is written at the foot (Shared/CombatLock, the same rule the server applies). Secrets are only
	counted. The screen goes dark while the server says a journey is under way (WarpUntil).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Biomes = require(ReplicatedStorage.Shared.World.Biomes)
local CombatLock = require(ReplicatedStorage.Shared.CombatLock)
local HudKit = require("./HudKit")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Palette = require("./Palette")
local Panel = require("./Panel")
local Profile = require("../Profile")
local Requests = require("../Requests")
local SfxController = require("../Audio/SfxController")
local Shrines = require(ReplicatedStorage.Shared.Config.Shrines)
local Timings = require(ReplicatedStorage.Shared.Config.Timings)
local Treasures = require(ReplicatedStorage.Shared.Config.Treasures)

export type Travel = {
	panel: Panel.Panel,
	step: (dt: number) -> (),
	home: () -> string?, -- to the hub; why not, in words, when it cannot be now
}

local TravelPanel = {}

local PAPER = Palette.PAPER
local SIZE = Vector2.new(620, 460)
local CHECK_EVERY_MS = 250

function TravelPanel.build(screen: ScreenGui, curtain: Frame): Travel
	local panel = Panel.build(screen, "Travel", "SHRINES", SIZE)
	local list = Instance.new("ScrollingFrame")
	list.Name = "List"
	list.Size = UDim2.new(1, 0, 1, -40)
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
	local foot = HudKit.label(
		panel.body,
		"Foot",
		"",
		13,
		PAPER.MUTED,
		UDim2.new(0, 0, 1, -27),
		UDim2.new(1, -160, 0, 24)
	)
	foot.TextTruncate = Enum.TextTruncate.AtEnd

	local buttons: { [string]: TextButton } = {}
	local rows: { [string]: { title: TextLabel, place: TextLabel, frame: Frame } } = {}
	local askedAt = -math.huge
	local blocked: string? = nil

	local function why(): string?
		local character = Players.LocalPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not (character and humanoid) then
			return "You are down"
		end
		return CombatLock.reason(
			CombatLock.read(character, humanoid.Health > 0, workspace:GetServerTimeNow())
		)
	end

	-- Sent, or why not. The server applies the same rules again.
	local function ask(id: string): string?
		local now = os.clock()
		local reason = why()
		local left = Ms.seconds(Timings.warpCooldownMs) - (now - askedAt)
		if reason == nil and left > 0 then
			reason = string.format("Ready in %d s", math.ceil(left))
		end
		if reason then
			SfxController.play("UiDenied")
			return reason
		end
		if Requests.fire("FastTravelRequest", { shrine = id }) then
			askedAt = now
			SfxController.play("UiConfirm")
			panel.close()
			return nil
		end
		return "No answer from the server"
	end
	HudKit.button(
		panel.body,
		"Home",
		"RETURN TO HUB",
		UDim2.new(1, -150, 1, -30),
		UDim2.fromOffset(150, 30),
		function()
			ask(Shrines.HOME)
		end,
		"primary"
	).TextSize =
		12

	for i, shrine in Shrines.LIST do
		local frame = HudKit.cell(list, shrine.id, UDim2.new(), UDim2.new(1, -10, 0, 40))
		frame.LayoutOrder = i
		local title = HudKit.label(
			frame,
			"Title",
			"",
			15,
			PAPER.TEXT,
			UDim2.fromOffset(12, 3),
			UDim2.new(0.7, 0, 0, 20),
			nil,
			HudKit.STRONG
		)
		local place = HudKit.label(
			frame,
			"Place",
			"",
			11,
			PAPER.FAINT,
			UDim2.fromOffset(12, 21),
			UDim2.new(0.7, 0, 0, 15)
		)
		rows[shrine.id] = { title = title, place = place, frame = frame }
		buttons[shrine.id] = HudKit.button(
			frame,
			"Go",
			"TRAVEL",
			UDim2.new(1, -92, 0.5, -13),
			UDim2.fromOffset(82, 26),
			function()
				ask(shrine.id)
			end,
			"primary"
		)
	end

	local function refresh()
		local found, secrets = 0, 0
		for _, shrine in Shrines.LIST do
			local known = Profile.hasShrine(shrine.id) or shrine.id == Shrines.HOME
			local line = rows[shrine.id]
			if known then
				found += 1
			elseif shrine.hidden then
				secrets += 1
			end
			line.frame.Visible = known or not shrine.hidden
			line.title.Text = if known then shrine.title else "Undiscovered"
			line.title.TextColor3 = if known then PAPER.TEXT else PAPER.FAINT
			line.place.Text = Biomes.get(shrine.biome).title
			buttons[shrine.id].Visible = known
		end
		local profile = Profile.get()
		local chests = if profile then #profile.treasures else 0
		foot.Text = if blocked
			then blocked .. ": no travel now"
			else string.format(
				"%d of %d shrines, %d of them secrets still hidden.  %d of %d chests",
				found,
				#Shrines.LIST,
				secrets,
				chests,
				#Treasures.LIST
			)
		foot.TextColor3 = if blocked then PAPER.CRIMSON else PAPER.MUTED
	end
	Profile.onChanged(refresh)

	local waited = 0
	local dark = 0
	return {
		panel = panel,
		home = function()
			return ask(Shrines.HOME)
		end,
		step = function(dt)
			waited += dt
			if panel.isOpen() and waited > Ms.seconds(CHECK_EVERY_MS) then
				waited = 0
				local reason = why()
				if reason ~= blocked then
					blocked = reason
					for _, button in buttons do
						button.TextColor3 = if reason then PAPER.FAINT else PAPER.TEXT
					end
					refresh()
				end
			end
			local character = Players.LocalPlayer.Character
			local untilTime = character and character:GetAttribute("WarpUntil")
			local away = type(untilTime) == "number" and untilTime > workspace:GetServerTimeNow()
			local goal = if away then 1 else 0
			if dark ~= goal then
				local by = dt / Ms.seconds(Timings.warpFadeMs)
				dark = if goal > dark then math.min(1, dark + by) else math.max(0, dark - by)
				curtain.BackgroundTransparency = 1 - dark
			end
		end,
	}
end

return TravelPanel
