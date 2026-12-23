--!strict
-- Sets every XP chest of Config/Treasures where it lies: on the ground, or on the masonry its entry names.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Interactives = require("../Interactives")
local Kit = require("../Kit")
local Treasures = require(ReplicatedStorage.Shared.Config.Treasures)

local Treasury = {}

function Treasury.build(root: Instance)
	local folder = Kit.folder(root, "Treasures")
	for _, treasure in Treasures.LIST do
		local y = treasure.y or Kit.ground(treasure.x, treasure.z)
		Interactives.treasure(
			folder,
			treasure.id,
			CFrame.new(treasure.x, y, treasure.z)
				* CFrame.Angles(0, math.rad(treasure.turn or 0), 0)
		)
	end
end

return Treasury
