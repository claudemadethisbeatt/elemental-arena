--!strict
--[[
	The body of a Studio training dummy (docs/STUDIO_TEST_PLAN.md S18): a default R15 character with no Player.
	Server/Combat owns the fighter, its life and every rule applied to it; this module only builds and places the
	Model. Built from an empty HumanoidDescription: no asset id, no Toolbox model.

	The server owns its physics on purpose. It has no client to simulate it, and an unanchored assembly near a
	player is otherwise handed to that player's client automatically; a push (Server/Movement) must be honoured
	by the server's own simulation.
]]

local Players = game:GetService("Players")

local FOLDER_NAME = "TrainingDummies" -- the one place clients look for dummy characters

local TrainingDummy = {}

-- A new, unparented dummy body. Yields while the engine builds the rig.
function TrainingDummy.build(): (Model, Humanoid)
	local model = Players:CreateHumanoidModelFromDescription(
		Instance.new("HumanoidDescription"),
		Enum.HumanoidRigType.R15
	)
	model.Name = "TrainingDummy"
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	assert(humanoid, "a humanoid model has a Humanoid")
	assert(model:FindFirstChild("HumanoidRootPart"), "a humanoid model has a HumanoidRootPart")
	return model, humanoid
end

-- Put a built body at `at` (its root's CFrame) in the dummies' folder, simulated by the server.
function TrainingDummy.place(model: Model, at: CFrame)
	model:PivotTo(at)
	local folder = workspace:FindFirstChild(FOLDER_NAME)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = FOLDER_NAME
		folder.Parent = workspace
	end
	model.Parent = folder
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	root:SetNetworkOwner(nil)
end

-- Remove the folder once no dummy is left, so nothing of them stays in the place.
function TrainingDummy.removeFolder()
	local folder = workspace:FindFirstChild(FOLDER_NAME)
	if folder then
		folder:Destroy()
	end
end

return TrainingDummy
