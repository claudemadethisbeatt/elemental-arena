--!strict
--[[
	Named attachment points on a fighter's body for presentation (imbuement now, Developer 2's effects later):
	EA_RightHand, EA_LeftHand, EA_RightForearm, EA_LeftForearm, EA_Chest, EA_Root, EA_LeftFoot, EA_RightFoot. An Attachment has no mass, no
	collision and no force, so it can never change how a character moves; it follows its part through every
	animation. Offsets are fractions of the part's own size, so a small or a large avatar gets the same place
	(the palm end of the hand, the middle of the forearm, the front of the chest).

	R15 parts first, R6 parts as the fallback (a whole arm stands in for hand and forearm). A point is made on first
	use and lives with its part: a new character is a new rig. clear() removes the ones made here.
]]

local PREFIX = "EA_"

-- Where each point goes: the parts to try, in order, and where on the part (scaled by its size).
type Spot = { parts: { string }, offset: Vector3 }

local SPOTS: { [string]: Spot } = {
	RightHand = { parts = { "RightHand", "Right Arm" }, offset = Vector3.new(0, -0.35, 0) },
	LeftHand = { parts = { "LeftHand", "Left Arm" }, offset = Vector3.new(0, -0.35, 0) },
	RightForearm = { parts = { "RightLowerArm", "Right Arm" }, offset = Vector3.zero },
	LeftForearm = { parts = { "LeftLowerArm", "Left Arm" }, offset = Vector3.zero },
	Chest = { parts = { "UpperTorso", "Torso" }, offset = Vector3.new(0, 0.1, -0.5) },
	Root = { parts = { "HumanoidRootPart" }, offset = Vector3.new(0, -0.3, 0) },
	LeftFoot = { parts = { "LeftFoot", "Left Leg" }, offset = Vector3.new(0, -0.5, 0) },
	RightFoot = { parts = { "RightFoot", "Right Leg" }, offset = Vector3.new(0, -0.5, 0) },
}

local Rig = {}

-- The attachment for `limb` on `character`, made if missing; nil if the character has none of its parts.
function Rig.point(character: Model, limb: string): Attachment?
	local spot = SPOTS[limb]
	if spot == nil then
		return nil
	end
	for _, name in spot.parts do
		local part = character:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			local existing = part:FindFirstChild(PREFIX .. limb)
			if existing and existing:IsA("Attachment") then
				return existing
			end
			local made = Instance.new("Attachment")
			made.Name = PREFIX .. limb
			made.Position = spot.offset * part.Size
			made.Parent = part
			return made
		end
	end
	return nil
end

-- Remove every point made here from `character` (and what was parented to them).
function Rig.clear(character: Model)
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("Attachment") and string.sub(descendant.Name, 1, #PREFIX) == PREFIX then
			descendant:Destroy()
		end
	end
end

return table.freeze(Rig)
