--!strict
--[[
	Light that lives. The runes and trim of the shrines, pads and seals breathe slowly, each at its own moment, and the
	fighters nearest the camera wear a thin rim of their element from behind, so they stand out from any background. How much
	of it there is comes from the graphics preset; under reduced motion the breathing stops and the light stays.

	Colours of parts the world already has, and up to three lights of this module's own.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ConserveMotion = require("../Settings/ConserveMotion")
local FxPool = require("./FxPool")
local FxTint = require("../Vfx/FxTint")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Quality = require("./Quality")
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)

type Rune = { part: BasePart, color: Color3, turn: number }

local Glow = {}

local STEP_MS = 100
local BREATH = 0.22 -- of the way to white at its brightest
local RIM_FAR = 60

local runes: { Rune } = {}
local rims: { { part: Part, light: PointLight } } = {}
local parent: Instance
local waited, clock, cursor = 0, 0, 0

function Glow.start(world: Instance, effects: Instance)
	parent = effects
	for _, tag in
		{
			WorldConfig.TAGS.beacon,
			WorldConfig.TAGS.queuePad,
			WorldConfig.TAGS.gate,
			WorldConfig.TAGS.switch,
			WorldConfig.TAGS.secret,
		}
	do
		for _, model in CollectionService:GetTagged(tag) do
			if not model:IsDescendantOf(world) then
				continue
			end
			for _, part in model:GetDescendants() do
				if part:IsA("BasePart") and part.Material == Enum.Material.Neon then
					table.insert(runes, { part = part, color = part.Color, turn = #runes * 0.7 })
				end
			end
		end
	end
end

local function breathe(eye: Vector3)
	local reach = Quality.preset.lightDistance
	local still = ConserveMotion.isOn() or Quality.preset.rim == 0
	for _ = 1, math.min(#runes, 60) do
		cursor = cursor % #runes + 1
		local rune = runes[cursor]
		if rune.part.Transparency < 1 and (rune.part.CFrame.Position - eye).Magnitude < reach then
			local share = if still
				then 0
				else (0.5 + 0.5 * math.sin(clock * 1.3 + rune.turn)) * BREATH
			rune.part.Color = rune.color:Lerp(Color3.new(1, 1, 1), share)
		end
	end
end

local function rim(eye: Vector3)
	local near: { { root: BasePart, player: Player, far: number } } = {}
	local most = if Quality.relief > 0 then math.min(1, Quality.preset.rim) else Quality.preset.rim
	if most > 0 then
		for _, player in Players:GetPlayers() do
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				local far = (root.Position - eye).Magnitude
				-- nothing behind one's own eyes (first person)
				if far < RIM_FAR and far > 3 then
					table.insert(near, { root = root, player = player, far = far })
				end
			end
		end
		table.sort(near, function(a, b)
			return a.far < b.far
		end)
	end
	for i = 1, math.max(#rims, most) do
		local item = near[i]
		local made = rims[i]
		if made == nil then
			local part = FxPool.plain("RimLight")
			part.Transparency = 1
			part.Size = Vector3.one
			part.Parent = parent
			local light = Instance.new("PointLight")
			light.Range = 7
			light.Shadows = false
			light.Parent = part
			made = { part = part, light = light }
			rims[i] = made
		end
		local on = item ~= nil and i <= most
		made.light.Enabled = on
		if on then
			local away = item.root.Position - eye
			local flat = Vector3.new(away.X, 0, away.Z)
			local back = if flat.Magnitude > 0.1 then flat.Unit else Vector3.zAxis
			made.part.CFrame = CFrame.new(item.root.Position + back * 3.2 + Vector3.new(0, 2.6, 0))
			made.light.Color = FxTint.forPlayer(item.player).glow:Lerp(Color3.new(1, 1, 1), 0.45)
			made.light.Brightness = 1.1 * math.clamp(1.4 - item.far / RIM_FAR, 0.2, 1)
		end
	end
end

function Glow.step(dt: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	clock += dt
	waited += dt
	local eye = camera.CFrame.Position
	rim(eye)
	if waited >= Ms.seconds(STEP_MS) then
		waited = 0
		breathe(eye)
	end
end

function Glow.lit(): number
	local n = 0
	for _, item in rims do
		n += if item.light.Enabled then 1 else 0
	end
	return n
end

return Glow
