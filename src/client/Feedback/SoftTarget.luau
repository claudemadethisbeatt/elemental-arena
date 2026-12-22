--!strict
--[[
	Who the player means. The nearest fighter ahead of the camera is the soft target; a press of the lock key holds on to one
	until it falls, leaves or is let go. It only ever answers a question: the reticle draws it (Hud/Reticle), and an
	ability is aimed at it instead of straight ahead. The server treats that aim like any other: a direction, normalized,
	and still blocked by walls and distance.
]]

local Players = game:GetService("Players")

local Fighters = require("./Fighters")

local SoftTarget = {}

local RANGE, CONE = 45, math.cos(math.rad(24))
local LOCK_RANGE = 70

local locked: Model? = nil

local function alive(character: Model): boolean
	return character.Parent ~= nil
		and character:GetAttribute("CombatState") ~= "Dead"
		and character:GetAttribute("RagdollSeq") == nil
end

-- The fighter most ahead and nearest, or nil.
function SoftTarget.pick(): Model?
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
		if character ~= mine and alive(character) then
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

function SoftTarget.locked(): Model?
	local target = locked
	local mine = Players.LocalPlayer.Character
	if
		target
		and (
			not mine
			or not alive(target)
			or (target:GetPivot().Position - mine:GetPivot().Position).Magnitude > LOCK_RANGE
		)
	then
		locked = nil
	end
	return locked
end

-- Hold on to whoever is ahead, or let go. Returns whether somebody is held now.
function SoftTarget.toggle(): boolean
	locked = if SoftTarget.locked() then nil else SoftTarget.pick()
	return locked ~= nil
end

function SoftTarget.clear()
	locked = nil
end

-- The direction from the local fighter to the held target, level with the ground; nil when nobody is held.
function SoftTarget.aim(): Vector3?
	local target = SoftTarget.locked()
	local mine = Players.LocalPlayer.Character
	if not (target and mine) then
		return nil
	end
	local flat = (target:GetPivot().Position - mine:GetPivot().Position) * Vector3.new(1, 0, 1)
	return if flat.Magnitude > 0.5 then flat.Unit else nil
end

return SoftTarget
