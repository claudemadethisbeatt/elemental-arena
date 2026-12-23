--!strict
--[[
	The world leans in when somebody nearby Awakens: more embers, stronger wind, a slightly tenser grade. It reads
	CombatAwakeningUntil and UltDomainActive and writes neither. The grade is this module's own effect, kept
	slight, because the game's own domains already repaint Lighting while they run.
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FighterSensor = require(ReplicatedStorage.Shared.World.FighterSensor)
local Quality = require("./Quality")
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)

local RANGE = 170

local Resonance = {}

local grade: ColorCorrectionEffect? = nil
local clock = 0
local target = 0

local function strongest(): number
	local camera = workspace.CurrentCamera
	if not camera then
		return 0
	end
	local now = workspace:GetServerTimeNow()
	local best = 0
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character then
			local untilTime = character:GetAttribute("CombatAwakeningUntil")
			local awake = type(untilTime) == "number" and untilTime > now
			if awake or character:GetAttribute("UltDomainActive") == true then
				local _, root = FighterSensor.parts(character)
				if root then
					local distance = (root.Position - camera.CFrame.Position).Magnitude
					best = math.max(best, math.clamp(1.3 - distance / RANGE, 0, 1))
				end
			end
		end
	end
	return best
end

function Resonance.step(dt: number)
	clock += dt
	if clock > 0.25 then
		clock = 0
		target = strongest()
	end
	local before = Quality.resonance
	local level = before + (target - before) * math.min(1, dt * 1.6)
	if level < 0.004 and target == 0 then
		level = 0
	end
	Quality.resonance = level
	if level == 0 then
		if grade then
			grade:Destroy()
			grade = nil
		end
		return
	end
	local effect = grade or Instance.new("ColorCorrectionEffect")
	if not grade then
		effect.Name = WorldConfig.EFFECT_PREFIX .. "Resonance"
		effect.Parent = Lighting
		grade = effect
	end
	-- no tint: the colour of the moment is the class's own sky (Vfx/DomainModel), and two tints on top of each other
	-- are more than either was allowed
	effect.Contrast = 0.03 * level
	effect.Saturation = 0.04 * level
end

return Resonance
