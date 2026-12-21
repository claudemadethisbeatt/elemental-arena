--!strict
--[[
	Top middle: a compass line, no map. Marks slide along it as the camera turns (Hud/CompassModel says where): the
	arena, shrines already found, a hint of one near by, and the glint of an unopened chest close at hand, which pings.
	The name under the line belongs to whatever is nearest the middle.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CompassModel = require("../CompassModel")
local HudKit = require("../HudKit")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Palette = require("../Palette")
local Profile = require("../../Profile")
local Shrines = require(ReplicatedStorage.Shared.Config.Shrines)
local Timings = require(ReplicatedStorage.Shared.Config.Timings)
local Treasures = require(ReplicatedStorage.Shared.Config.Treasures)
local WorldShape = require(ReplicatedStorage.Shared.World.WorldShape)

export type Compass = { step: (dt: number) -> () }

local Compass = {}

local MARKS = 18
local COLORS: { [string]: Color3 } = {
	Shrine = Palette.GOLD,
	Unknown = Palette.FAINT,
	Treasure = Palette.EMBER,
	Arena = Palette.FLAME,
	Cardinal = Palette.MUTED,
}

local function places(): { CompassModel.Place }
	local list: { CompassModel.Place } = {
		{
			id = "Arena",
			kind = "Arena",
			x = WorldShape.ENTRY.x,
			z = WorldShape.ENTRY.from,
			title = "Ashen Colosseum",
		},
	}
	for _, shrine in Shrines.LIST do
		if Profile.hasShrine(shrine.id) then
			table.insert(list, {
				id = shrine.id,
				kind = "Shrine",
				x = shrine.x,
				z = shrine.z,
				title = shrine.title,
			})
		elseif not shrine.hidden then
			table.insert(list, {
				id = shrine.id,
				kind = "Unknown",
				x = shrine.x,
				z = shrine.z,
				title = "Something calls",
			})
		end
	end
	for _, treasure in Treasures.LIST do
		if not Profile.hasTreasure(treasure.id) then
			table.insert(list, {
				id = treasure.id,
				kind = "Treasure",
				x = treasure.x,
				z = treasure.z,
				title = "A glint nearby",
			})
		end
	end
	return list
end

local function near(place: CompassModel.Place, distance: number): boolean
	if place.kind == "Treasure" then
		return distance < Treasures.HINT_RADIUS
	elseif place.kind == "Unknown" then
		return distance < CompassModel.HINT_RADIUS
	end
	return true
end

function Compass.build(frame: Frame): Compass
	local line = HudKit.frame(
		frame,
		"Line",
		UDim2.fromOffset(0, 16),
		UDim2.new(1, 0, 0, 1),
		Palette.TEXT,
		0.35
	)
	local fade = Instance.new("UIGradient")
	fade.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.25, 0.2),
		NumberSequenceKeypoint.new(0.75, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	fade.Parent = line
	local needle = HudKit.frame(
		frame,
		"Needle",
		UDim2.new(0.5, 0, 0, 17),
		UDim2.fromOffset(2, 7),
		Palette.EMBER,
		0
	)
	needle.AnchorPoint = Vector2.new(0.5, 0)
	local caption = HudKit.label(
		frame,
		"Caption",
		"",
		13,
		Palette.TEXT,
		UDim2.fromOffset(0, 27),
		UDim2.new(1, 0, 0, 16),
		Enum.TextXAlignment.Center
	)
	local letters: { TextLabel } = {}
	local gems: { Frame } = {}
	for i = 1, MARKS do
		local gem =
			HudKit.frame(frame, "Mark" .. i, UDim2.new(), UDim2.fromOffset(8, 8), Palette.GOLD, 1)
		gem.AnchorPoint = Vector2.new(0.5, 0.5)
		gem.Rotation = 45
		gems[i] = gem
	end
	for i = 1, 4 do
		local letter = HudKit.label(
			frame,
			"Point" .. i,
			"",
			14,
			Palette.MUTED,
			UDim2.new(),
			UDim2.fromOffset(20, 16),
			Enum.TextXAlignment.Center,
			HudKit.DISPLAY
		)
		letter.AnchorPoint = Vector2.new(0.5, 0.5)
		letters[i] = letter
	end

	local list = places()
	Profile.onChanged(function()
		list = places()
	end)

	local function step(_dt: number)
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local at, look = camera.CFrame.Position, camera.CFrame.LookVector
		local marks = CompassModel.marks(list, at.X, at.Z, look.X, look.Z, near)
		local ping = (os.clock() % Ms.seconds(Timings.compassPingMs))
			/ Ms.seconds(Timings.compassPingMs)
		local usedGems, usedLetters = 0, 0
		local best: CompassModel.Mark? = nil
		for _, mark in marks do
			if mark.kind == "Cardinal" then
				usedLetters += 1
				local letter = letters[usedLetters]
				if letter then
					letter.Text = mark.title
					letter.Position = UDim2.new(0.5 + mark.offset / 2, 0, 0, 6)
					letter.TextTransparency = 1 - mark.alpha
				end
			elseif usedGems < MARKS then
				usedGems += 1
				local gem = gems[usedGems]
				local close = 1 - math.clamp(mark.distance / 500, 0, 0.55)
				local swell = if mark.kind == "Treasure" then 1 + 0.6 * (1 - ping) ^ 3 else 1
				local size = (if mark.kind == "Arena" then 10 else 8) * close * swell
				gem.Size = UDim2.fromOffset(size, size)
				gem.Position = UDim2.new(0.5 + mark.offset / 2, 0, 0, 16)
				gem.BackgroundColor3 = COLORS[mark.kind] or Palette.TEXT
				gem.BackgroundTransparency = 1
					- mark.alpha * (if mark.kind == "Unknown" then 0.7 else 1)
				if
					math.abs(mark.offset) < 0.09 and (best == nil or mark.distance < best.distance)
				then
					best = mark
				end
			end
		end
		for i = usedGems + 1, MARKS do
			gems[i].BackgroundTransparency = 1
		end
		for i = usedLetters + 1, 4 do
			letters[i].TextTransparency = 1
		end
		caption.Text = if best
			then string.format("%s  %d", best.title, math.floor(best.distance / 5 + 0.5) * 5)
			else ""
	end

	return { step = step }
end

return Compass
