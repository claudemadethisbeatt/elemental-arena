--!strict
--[[
	Saves the valley into the place, so that servers start with it instead of building it (about as long as a server start
	takes otherwise). Run it from the Command Bar in EDIT mode, with the project synced:

		require(game.ServerScriptService.Server.World.Bake).bake()
		require(game.ServerScriptService.Server.World.Bake).remove()

	A bake is one undo step. It replaces an earlier bake, and it does not touch anything else in Workspace: what it would
	overlap is listed for you to move yourself.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Builder = require("./Builder/Main")
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)

local Bake = {}

local ORIGIN = Vector3.zero

local function edit(name: string, work: () -> ...any)
	assert(not RunService:IsRunning(), "bake in Edit mode, with the game stopped")
	local history = game:GetService("ChangeHistoryService") :: any
	local recording = history:TryBeginRecording(name, name)
	local ok, failure = xpcall(work, function(reason: any)
		return debug.traceback(tostring(reason))
	end)
	if recording then
		history:FinishRecording(
			recording,
			if ok
				then Enum.FinishRecordingOperation.Commit
				else Enum.FinishRecordingOperation.Cancel
		)
	end
	if not ok then
		error(failure, 0)
	end
end

local function removeOld()
	local old = workspace:FindFirstChild(WorldConfig.WORLD_NAME)
	if old then
		old:Destroy()
	end
end

function Bake.bake()
	edit("Bake the valley", function()
		removeOld()
		local world, stats = Builder.build(workspace.Terrain, ORIGIN)
		world.Parent = workspace
		print(
			string.format(
				"[World] baked: %d parts in %.0f s. Save the place to keep it",
				stats.parts,
				stats.seconds
			)
		)
		local others = {}
		for _, child in workspace:GetChildren() do
			if
				child ~= world
				and (child:IsA("BasePart") or child:IsA("Model"))
				and not child:IsA("Terrain")
			then
				table.insert(others, child.Name)
			end
		end
		if #others > 0 then
			warn(
				"[World] these are still in Workspace and may stand inside the valley; move or delete them: "
					.. table.concat(others, ", ")
			)
		end
	end)
end

function Bake.remove()
	edit("Remove the baked valley", function()
		removeOld()
		Builder.clear(workspace.Terrain, ORIGIN)
	end)
end

return Bake
