--!strict
--[[
	What the canonical character is made of, pure. Every fighter uses one R15 body, whatever avatar the player owns:
	the procedural animator, the hit rules and the arena's clearances are all built for it (Server/RigLock).

	JOINTS are the thirteen the procedural animator binds (client Animation/ProceduralAnimator). A body missing one
	animates wrongly, so the server checks each spawn.
]]

local RigRules = {}

RigRules.JOINTS = table.freeze({
	"Root",
	"Waist",
	"Neck",
	"LeftShoulder",
	"RightShoulder",
	"LeftElbow",
	"RightElbow",
	"LeftHip",
	"RightHip",
	"LeftKnee",
	"RightKnee",
	"LeftAnkle",
	"RightAnkle",
})

-- What an avatar brings along and the canonical body never wears.
RigRules.PERSONAL_CLASSES = table.freeze({
	"Accessory",
	"Accoutrement",
	"CharacterMesh",
	"Shirt",
	"Pants",
	"ShirtGraphic",
	"BodyColors",
	"WrapLayer",
})

-- The name of the attribute the canonical body carries, so a spawn can be told from an avatar.
RigRules.MARK = "CanonicalRig"

-- A designer may place a finished body here (ServerStorage); it is used instead of the generated one when it has
-- every joint.
RigRules.TEMPLATE_NAME = "CanonicalRig"

-- Neutral skin and cloth tones, so the element's colours do the talking.
RigRules.BODY_COLORS = table.freeze({
	head = "#C9A58B",
	torso = "#3A3438",
	arms = "#C9A58B",
	legs = "#2A2629",
})

-- The joints of the body that `present` lacks, in JOINTS order.
function RigRules.missing(present: { [string]: boolean }): { string }
	local out: { string } = {}
	for _, name in RigRules.JOINTS do
		if not present[name] then
			table.insert(out, name)
		end
	end
	return out
end

function RigRules.isPersonal(className: string): boolean
	return table.find(RigRules.PERSONAL_CLASSES, className) ~= nil
end

return table.freeze(RigRules)
