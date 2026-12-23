--!strict
--[[
	The weather a fighter brings along: a few dozen studs of it round somebody who is Awakened, and a breath of it round this
	player's own fight when it gets fierce. It comes up over a second or two and is gone a few seconds after its cause.

	  Inferno  embers rising, the air shaking low over the ground
	  Volt     dry streaks of static on the wind, and thunder a long way off
	  Rime     soft snow that falls straight down
	  Dawn     motes that hang in the light, and three thin beams of it

	It is all in the world, round the fighter and never on the lens: no colour is graded, no sky is changed, nothing is
	drawn over the screen. MOST places at a time, the nearest first; one emitter each, made once and used again.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FxParts = require("../Vfx/FxParts")
local FxPool = require("./FxPool")
local FxTint = require("../Vfx/FxTint")
local Mixer = require("../Audio/Mixer")
local OwnerLook = require("../Vfx/OwnerLook")
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local Quality = require("./Quality")
local SfxController = require("../Audio/SfxController")

type Recipe = {
	texture: string,
	size: { number }, -- at birth and at the end
	alpha: number,
	life: { number },
	speed: { number },
	rate: number, -- at full strength on the High preset
	up: boolean, -- comes from the ground, not from above
	push: Vector3,
	spread: number,
	glow: number,
	stretch: number,
}
type Cell = {
	plate: Part,
	emitter: ParticleEmitter,
	owner: Model?,
	class: string,
	strength: number,
	wanted: number,
	nextAt: number,
}

local MOST = 3
local NEAR = 190
local WIDE, HIGH = 64, 26 -- studs: the patch of weather, and how far up it begins
local RISE, FADE = 1.4, 3.6 -- seconds from nothing to all of it, and back
local FIERCE, OWN_SHARE = 0.8, 0.35 -- Audio/Mixer's heat from which a fight has weather, and how much of it

local RECIPES: { [string]: Recipe } = {
	InfernoBrawler = {
		texture = "sparkles_main.dds",
		size = { 0.36, 0 },
		alpha = 0.15,
		life = { 2.4, 4.2 },
		speed = { 3, 8 },
		rate = 46,
		up = true,
		push = Vector3.new(0.8, 1.6, 0.4),
		spread = 24,
		glow = 1,
		stretch = 0,
	},
	VoltHerald = {
		texture = "sparkles_main.dds",
		size = { 0.16, 0.05 },
		alpha = 0.3,
		life = { 0.35, 0.7 },
		speed = { 26, 44 },
		rate = 60,
		up = false,
		push = Vector3.new(60, 0, 24),
		spread = 60,
		glow = 1,
		stretch = 3,
	},
	RimeWarden = {
		texture = "sparkles_main.dds",
		size = { 0.26, 0.2 },
		alpha = 0.2,
		life = { 4, 6 },
		speed = { 4, 6 },
		rate = 80,
		up = false,
		push = Vector3.zero,
		spread = 6,
		glow = 0,
		stretch = 0,
	},
	DawnTemplar = {
		texture = "sparkles_main.dds",
		size = { 0.2, 0.1 },
		alpha = 0.35,
		life = { 5, 8 },
		speed = { 0.4, 1.2 },
		rate = 26,
		up = true,
		push = Vector3.new(0, 0.25, 0),
		spread = 80,
		glow = 1,
		stretch = 0,
	},
}

-- What each does now and then, beside what falls or rises; returns the seconds until the next.
local MOMENTS: { [string]: (at: Vector3, color: Color3, strength: number) -> number } = {
	InfernoBrawler = function(at, _, strength)
		FxPool.burst("Shimmer", at - Vector3.new(0, 2, 0), 5 * strength)
		return 0.7
	end,
	VoltHerald = function(at, _, strength)
		-- thunder from over the hills: from a place, far up and to one side, and nearly all of it bass
		local angle = math.random() * math.pi * 2
		SfxController.playAtPosition(
			"DistantThunder",
			at + Vector3.new(math.cos(angle) * 90, 70, math.sin(angle) * 90),
			{ volume = strength }
		)
		return 5 + math.random() * 5
	end,
	DawnTemplar = function(at, color, strength)
		for i = 1, 3 do
			local foot = at + Vector3.new(math.cos(i * 2.1) * 13, -3, math.sin(i * 2.1) * 13)
			local lean = Vector3.new(-14, 46, 9)
			FxParts.show({
				shape = "Block",
				color = color,
				from = CFrame.lookAt(foot + lean / 2, foot + lean),
				size = Vector3.new(1.6, 1.6, lean.Magnitude),
				grow = Vector3.new(2.4, 2.4, lean.Magnitude),
				alpha = 1 - 0.1 * strength,
				ms = 2600,
				waitMs = i * 300,
				ease = "line",
			})
		end
		return 2.4
	end,
}

local MicroWeather = {}

local folder: Instance? = nil
local cells: { Cell } = {}

local function newCell(): Cell
	local plate = FxPool.plain("Weather")
	plate.Transparency = 1
	plate.Size = Vector3.new(WIDE, 1, WIDE)
	plate.Parent = folder
	local emitter = Instance.new("ParticleEmitter")
	emitter.Rate = 0
	emitter.Parent = plate
	return {
		plate = plate,
		emitter = emitter,
		owner = nil,
		class = "",
		strength = 0,
		wanted = 0,
		nextAt = 0,
	}
end

local function dress(cell: Cell, class: string, color: Color3)
	local recipe = RECIPES[class]
	local emitter = cell.emitter
	cell.class = class
	emitter.Texture = "rbxasset://textures/particles/" .. recipe.texture
	emitter.Color = ColorSequence.new(if class == "RimeWarden" then Color3.new(1, 1, 1) else color)
	emitter.Size = NumberSequence.new(recipe.size[1], recipe.size[2])
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.15, recipe.alpha),
		NumberSequenceKeypoint.new(0.8, recipe.alpha),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(recipe.life[1], recipe.life[2])
	emitter.Speed = NumberRange.new(recipe.speed[1], recipe.speed[2])
	emitter.EmissionDirection = if recipe.up then Enum.NormalId.Top else Enum.NormalId.Bottom
	emitter.Acceleration = recipe.push
	emitter.SpreadAngle = Vector2.new(recipe.spread, recipe.spread)
	emitter.LightEmission = recipe.glow
	emitter.LightInfluence = 1 - recipe.glow
	emitter.Squash = NumberSequence.new(recipe.stretch)
	emitter.Orientation = if recipe.stretch > 0
		then Enum.ParticleOrientation.VelocityParallel
		else Enum.ParticleOrientation.FacingCamera
end

function MicroWeather.start(parent: Instance)
	folder = parent
end

-- How strong the weather a fighter brings is now, 0 to 1.
local function strengthOf(player: Player, character: Model, serverNow: number): number
	local untilTime = character:GetAttribute(Presentation.awakeningUntilAttribute())
	if type(untilTime) == "number" and untilTime > serverNow then
		return 1
	end
	return if player == Players.LocalPlayer and Mixer.heat() >= FIERCE then OWN_SHARE else 0
end

local waited = 0

function MicroWeather.step(dt: number)
	waited += dt
	if waited < 0.1 then
		return
	end
	local passed = waited
	waited = 0
	local camera = workspace.CurrentCamera
	if not (camera and folder) then
		return
	end
	local eye = camera.CFrame.Position
	local now, serverNow = os.clock(), workspace:GetServerTimeNow()
	local causes: { { player: Player, character: Model, root: BasePart, share: number, far: number } } =
		{}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if character and root and root:IsA("BasePart") then
			local share = strengthOf(player, character, serverNow)
			local far = (root.Position - eye).Magnitude
			if share > 0 and far < NEAR then
				table.insert(causes, {
					player = player,
					character = character,
					root = root,
					share = share,
					far = far,
				})
			end
		end
	end
	table.sort(causes, function(a, b)
		return a.far < b.far
	end)
	for _, cell in cells do
		cell.wanted = 0
	end
	for i = 1, math.min(MOST, #causes) do
		local cause = causes[i]
		local class = OwnerLook.classOf(cause.character) or "InfernoBrawler"
		if RECIPES[class] == nil then
			continue
		end
		local mine: Cell? = nil
		for _, cell in cells do
			if cell.owner == cause.character then
				mine = cell
			end
		end
		if mine == nil then
			for _, cell in cells do
				if cell.strength <= 0 and cell.owner == nil then
					mine = cell
				end
			end
		end
		if mine == nil and #cells < MOST then
			local fresh = newCell()
			table.insert(cells, fresh)
			mine = fresh
		end
		if mine then
			local tint = FxTint.forPlayer(cause.player)
			if mine.class ~= class or mine.owner ~= cause.character then
				dress(mine, class, tint.glow)
			end
			mine.owner = cause.character
			mine.wanted = cause.share
			mine.plate.CFrame = CFrame.new(
				cause.root.Position + Vector3.new(0, if RECIPES[class].up then -3 else HIGH, 0)
			)
			local moment = MOMENTS[class]
			if moment and mine.strength > 0.3 and now >= mine.nextAt then
				mine.nextAt = now + moment(cause.root.Position, tint.core, mine.strength)
			end
		end
	end
	for _, cell in cells do
		local step = passed / (if cell.wanted > cell.strength then RISE else FADE)
		cell.strength += math.clamp(cell.wanted - cell.strength, -step, step)
		if cell.strength <= 0 then
			cell.owner = nil
		end
		local recipe = RECIPES[cell.class]
		cell.emitter.Rate = if recipe
			then Quality.count(recipe.rate * cell.strength) * math.sign(cell.strength)
			else 0
		cell.emitter.Enabled = cell.strength > 0
	end
end

-- How many places have weather now, and the strongest of it.
function MicroWeather.count(): (number, number)
	local count, most = 0, 0
	for _, cell in cells do
		if cell.strength > 0 then
			count += 1
			most = math.max(most, cell.strength)
		end
	end
	return count, most
end

return MicroWeather
