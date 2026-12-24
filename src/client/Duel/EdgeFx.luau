--!strict
--[[
	The edge of a ring, and going over it. While two fight here, a thin line of light lies along every side of the floor
	that has nothing beyond it, the gaps where the floor has fallen away included, so the end of the ground is read out of
	the corner of an eye. It is found from the floor's own parts, so it is always where the floor really ends.

	When the server says somebody went over (the attribute RingOut), a column of the other one's colour stands where they
	left the floor, once; the one who fell feels it as well.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CameraFx = require("../Vfx/CameraFx")
local CharacterWatch = require("../Vfx/CharacterWatch")
local DuelShots = require("./DuelShots")
local DuelState = require("./DuelState")
local FxParts = require("../Vfx/FxParts")
local FxTint = require("../Vfx/FxTint")
local SfxController = require("../Audio/SfxController")
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)

type Strip = { frame: CFrame, long: number }

local EdgeFx = {}

EdgeFx.MOST = 96 -- strips: the broken rim of a caldera has the most, some eighty
local FLOOR: { [string]: boolean } = { Deck = true, Floor = true }
local CORE = "FloorCore" -- a round one in the middle: ground, with no straight side
local BEYOND = 0.8 -- studs past a side where there must be floor again for it to be no edge
local SLACK = 0.35 -- pieces that do not quite touch still are one floor
local WIDE, HIGH = 0.22, 0.1
local CLEAR = 0.3
local LIGHT = Color3.fromRGB(255, 236, 200)

local folder: Folder? = nil
local strips: { Part } = {}
local lined: number? = nil -- the duel whose ring is lined now
local watched: number? = nil
local outlines: { [Instance]: { Strip } } = {}

local function covers(part: BasePart, at: Vector3): boolean
	local own = part.CFrame:PointToObjectSpace(at)
	if part.Name == CORE then
		return own.Y * own.Y + own.Z * own.Z <= (part.Size.Y / 2 + SLACK) ^ 2
	end
	return math.abs(own.X) <= part.Size.X / 2 + SLACK and math.abs(own.Z) <= part.Size.Z / 2 + SLACK
end

-- Every side of a floor's pieces that has no floor beyond it.
function EdgeFx.outline(model: Instance): { Strip }
	local floor: { BasePart } = {}
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") and (FLOOR[item.Name] or item.Name == CORE) then
			table.insert(floor, item)
		end
	end
	local out: { Strip } = {}
	for _, part in floor do
		if part.Name == CORE then
			continue
		end
		local x, z = part.Size.X / 2, part.Size.Z / 2
		for _, side in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
			local reach = Vector3.new(side[1] * (x + BEYOND), 0, side[2] * (z + BEYOND))
			local open = true
			for _, other in floor do
				if other ~= part and covers(other, part.CFrame * reach) then
					open = false
					break
				end
			end
			if open and #out < EdgeFx.MOST then
				local at = part.CFrame
					* CFrame.new(side[1] * x, part.Size.Y / 2 + HIGH / 2, side[2] * z)
				table.insert(out, {
					frame = if side[1] ~= 0 then at else at * CFrame.Angles(0, math.pi / 2, 0),
					long = if side[1] ~= 0 then z * 2 else x * 2,
				})
			end
		end
	end
	return out
end

local function modelOf(duel: DuelState.Duel): Instance?
	local centre = Vector3.new(duel.x, duel.y, duel.z)
	for _, model in CollectionService:GetTagged(WorldConfig.TAGS.duelArena) do
		local at = model:GetAttribute("Centre")
		if typeof(at) == "Vector3" and (at - centre).Magnitude < 1 then
			return model
		end
	end
	return nil
end

local function strip(index: number): Part
	local known = strips[index]
	if known then
		return known
	end
	local home = folder
	if home == nil then
		local made = Instance.new("Folder")
		made.Name = "RingEdge"
		made.Parent = workspace
		folder, home = made, made
	end
	local part = Instance.new("Part")
	part.Name = "EdgeStrip"
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow =
		true, false, false, false, false
	part.Material = Enum.Material.Neon
	part.Color = LIGHT
	part.Parent = home
	strips[index] = part
	return part
end

-- Line the ring of the duel this player fights in or watches, and no other.
local function refresh()
	local duel = DuelState.mine() or (if watched then DuelState.byId(watched) else nil)
	local id = if duel then duel.id else nil
	if id == lined then
		return
	end
	lined = id
	local model = if duel then modelOf(duel) else nil
	local lines: { Strip } = {}
	if model then
		lines = outlines[model] or EdgeFx.outline(model)
		outlines[model] = lines
	end
	for i, line in lines do
		local part = strip(i)
		part.Size = Vector3.new(WIDE, HIGH, line.long)
		part.CFrame = line.frame
		part.Transparency = CLEAR
	end
	for i = #lines + 1, #strips do
		strips[i].Transparency = 1
	end
end

-- Strips lit now, and made.
function EdgeFx.counts(): (number, number)
	local lit = 0
	for _, part in strips do
		lit += if part.Transparency < 1 then 1 else 0
	end
	return lit, #strips
end

local function over(player: Player, character: Model)
	local duel = DuelState.of(player.UserId)
	local root = character:FindFirstChild("HumanoidRootPart")
	if not (duel and root and root:IsA("BasePart")) then
		return
	end
	local other =
		Players:GetPlayerByUserId(if duel.a.id == player.UserId then duel.b.id else duel.a.id)
	local tint = FxTint.forPlayer(other)
	local at = Vector3.new(root.Position.X, duel.y, root.Position.Z)
	FxParts.pillar(at, 26, 2.4, tint.glow, 620, 0.25)
	FxParts.ring(at, 5, tint.core, 420, 0.2)
	SfxController.playAtPosition("KoImpact", at, { owner = character, volume = 0.7 })
	if character == Players.LocalPlayer.Character then
		CameraFx.push(Vector3.new(0, -1, 0), 0.6)
		SfxController.play("RingOutWind")
	end
end

function EdgeFx.start()
	DuelState.onChanged(refresh)
	DuelShots.onWatch(function(duel)
		watched = if duel then duel.id else nil
		refresh()
	end)
	CharacterWatch.start(function(player, character)
		character:GetAttributeChangedSignal("RingOut"):Connect(function()
			if character:GetAttribute("RingOut") ~= nil then
				over(player, character)
			end
		end)
	end)
end

return EdgeFx
