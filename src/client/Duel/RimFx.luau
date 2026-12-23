--!strict
--[[
	What a spectator sees that a duelist does not: over each fighter's head a small bar of health and five pips of the
	Awakening, no words and no numbers. Shown to whoever stands on a gallery (OnRim) or watches through the duel camera,
	hidden from everybody else, and gone with the duel.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AwakeningConfig = require(ReplicatedStorage.Shared.Config.Awakening)
local DuelShots = require("./DuelShots")
local DuelState = require("./DuelState")
local HudKit = require("../Hud/HudKit")
local Palette = require("../Hud/Palette")
local Presentation = require(ReplicatedStorage.Shared.Presentation)

type Plate = { gui: BillboardGui, fill: Frame, pips: { Frame }, head: BasePart }

local PIPS = 5
local SIZE = Vector2.new(74, 15)
local FAR = 160
local LOOK_EVERY = 0.1

local RimFx = {}

local plates: { [number]: Plate } = {}
local stepping: RBXScriptConnection? = nil
local waited = 0

function RimFx.isWatching(): boolean
	local character = Players.LocalPlayer.Character
	return DuelState.mine() == nil
		and (
			DuelShots.isWatching()
			or (character ~= nil and character:GetAttribute("OnRim") ~= nil)
		)
end

local function build(head: BasePart): Plate
	local gui = Instance.new("BillboardGui")
	gui.Name = "RimPlate"
	gui.Adornee = head
	gui.Size = UDim2.fromOffset(SIZE.X, SIZE.Y)
	gui.StudsOffset = Vector3.new(0, 2.6, 0)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = FAR
	gui.ResetOnSpawn = false
	gui.Parent = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local track = HudKit.frame(gui, "Track", UDim2.new(), UDim2.new(1, 0, 0, 6), Palette.INK, 0.35)
	HudKit.corner(track, 3)
	local fill = HudKit.frame(track, "Fill", UDim2.new(), UDim2.fromScale(1, 1), Palette.TEXT, 0.05)
	HudKit.corner(fill, 3)
	local pips: { Frame } = {}
	for i = 1, PIPS do
		local pip = HudKit.frame(
			gui,
			"Pip" .. i,
			UDim2.new(0.5, (i - (PIPS + 1) / 2) * 9 - 2.5, 0, 10),
			UDim2.fromOffset(5, 5),
			Palette.GOLD,
			0.7
		)
		HudKit.corner(pip, 3)
		table.insert(pips, pip)
	end
	return { gui = gui, fill = fill, pips = pips, head = head }
end

local function drop(id: number)
	local plate = plates[id]
	if plate then
		plates[id] = nil
		plate.gui:Destroy()
	end
end

local function show(id: number)
	local player = Players:GetPlayerByUserId(id)
	local character = player and player.Character
	local head = character and character:FindFirstChild("Head")
	if not (character and head and head:IsA("BasePart")) then
		drop(id)
		return
	end
	local plate: Plate? = plates[id]
	if plate and plate.head ~= head then
		drop(id)
		plate = nil
	end
	local one = plate or build(head)
	plates[id] = one
	local health, most =
		character:GetAttribute("CombatHealth"), character:GetAttribute("CombatMaxHealth")
	local share = if type(health) == "number"
			and type(most) == "number"
			and most > 0
		then math.clamp(health / most, 0, 1)
		else 1
	one.fill.Size = UDim2.fromScale(share, 1)
	one.fill.BackgroundColor3 = if share < 0.3 then Palette.CRIMSON else Palette.TEXT
	local meter = character:GetAttribute(Presentation.awakeningMeterAttribute())
	local untilTime = character:GetAttribute(Presentation.awakeningUntilAttribute())
	local lit = if type(untilTime) == "number" and untilTime > workspace:GetServerTimeNow()
		then PIPS
		elseif type(meter) == "number" then math.floor(
			meter / AwakeningConfig.meterMax * PIPS + 1e-6
		)
		else 0
	for i, pip in one.pips do
		pip.BackgroundTransparency = if i <= lit then 0 else 0.7
	end
end

local function step(dt: number)
	waited += dt
	if waited < LOOK_EVERY then
		return
	end
	waited = 0
	local seen: { [number]: boolean } = {}
	if RimFx.isWatching() then
		for _, duel in DuelState.get().duels do
			for _, card in { duel.a, duel.b } do
				seen[card.id] = true
				show(card.id)
			end
		end
	end
	for id in plates do
		if not seen[id] then
			drop(id)
		end
	end
end

function RimFx.start()
	if stepping == nil then
		stepping = RunService.Heartbeat:Connect(step)
	end
end

function RimFx.count(): number
	local count = 0
	for _ in plates do
		count += 1
	end
	return count
end

return RimFx
