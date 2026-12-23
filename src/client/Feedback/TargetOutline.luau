--!strict
--[[
	An outline round the fighter in front of the camera, in the colours the player picked ("Target outline"): off by
	default, and in pairs that stay apart for red-green and blue-yellow colour blindness. It never shows through walls.
	One Highlight, moved from target to target.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Clarity = require("../Settings/Clarity")
local Fighters = require("./Fighters")
local Ms = require(ReplicatedStorage.Shared.Ms)

type Look = { line: Color3, low: Color3, fill: number }

-- `low` is the line of a target under a third of its health.
local LOOKS: { [string]: Look } = {
	Ember = { line = Color3.fromHex("FFB05C"), low = Color3.fromHex("FF3B30"), fill = 1 },
	["Red-green safe"] = {
		line = Color3.fromHex("56B4E9"),
		low = Color3.fromHex("F0E442"),
		fill = 1,
	},
	["Blue-yellow safe"] = {
		line = Color3.fromHex("FF6B9A"),
		low = Color3.fromHex("FFFFFF"),
		fill = 1,
	},
	["High contrast"] = {
		line = Color3.fromHex("FFFFFF"),
		low = Color3.fromHex("FFE600"),
		fill = 0.82,
	},
}
local RANGE, CONE = 45, math.cos(math.rad(24))
local EVERY_MS = 100

local TargetOutline = {}

local highlight: Highlight? = nil
local stepping: RBXScriptConnection? = nil
local waited = 0

local function pick(): Model?
	local camera = workspace.CurrentCamera
	local mine = Players.LocalPlayer.Character
	if not camera or not mine then
		return nil
	end
	local eye, look = camera.CFrame.Position, camera.CFrame.LookVector
	local own = mine:GetPivot().Position
	local best: Model? = nil
	local bestScore = -math.huge
	for _, character in Fighters.all() do
		if character ~= mine and character:GetAttribute("CombatState") ~= "Dead" then
			local at = character:GetPivot().Position
			local distance = (at - own).Magnitude
			local facing = (at - eye).Unit:Dot(look)
			if distance < RANGE and facing > CONE then
				local score = facing * 2 - distance / RANGE
				if score > bestScore then
					best, bestScore = character, score
				end
			end
		end
	end
	return best
end

local function step(dt: number)
	waited += dt
	if waited < Ms.seconds(EVERY_MS) then
		return
	end
	waited = 0
	local look = LOOKS[Clarity.outline]
	local target = if look then pick() else nil
	if not (look and target) then
		if highlight then
			highlight.Enabled = false
			highlight.Adornee = nil
		end
		return
	end
	local line = highlight or Instance.new("Highlight")
	if highlight == nil then
		line.Name = "TargetOutline"
		line.DepthMode = Enum.HighlightDepthMode.Occluded
		line.Parent = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
		highlight = line
	end
	local health, most = target:GetAttribute("CombatHealth"), target:GetAttribute("CombatMaxHealth")
	local low = type(health) == "number" and type(most) == "number" and health < most / 3
	line.OutlineColor = if low then look.low else look.line
	line.FillColor = line.OutlineColor
	line.FillTransparency = look.fill
	line.Adornee = target
	line.Enabled = true
end

function TargetOutline.start()
	if not stepping then
		stepping = RunService.Heartbeat:Connect(step)
	end
end

function TargetOutline.stop()
	if stepping then
		stepping:Disconnect()
		stepping = nil
	end
	if highlight then
		highlight:Destroy()
		highlight = nil
	end
end

return TargetOutline
