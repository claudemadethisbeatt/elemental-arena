--!strict
--[[
	The local player's saved profile as the server last told it: level, XP, treasures, shrines, settings. One listener on
	ProfileChanged; every module that shows part of it asks here. It holds no authority: nothing here is sent back.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ProfileSchema = require(ReplicatedStorage.Shared.ProfileSchema)

export type Event = {
	kind: "xp" | "treasure" | "shrine" | "class" | "worn" | "title" | "aura" | "run" | "practice",
	id: string?,
	title: string?,
	amount: number?, -- XP; the time in ms of a run
	best: boolean?, -- a run that beat this class's best
	levels: number?,
	opened: { string }?, -- what the levels gained opened, by name
}

export type State = {
	classId: string?,
	chosen: boolean?, -- false until a class was chosen for the first time
	slots: { [string]: { level: number, xp: number, kos: number? } }?,
	worn: { [string]: string }?,
	titles: { string }?,
	practice: { string }?, -- the practice milestones this class has reached (Shared/Challenges)
	stats: { [string]: number }?,
	runs: { [string]: number }?,
	level: number,
	xp: number,
	into: number,
	needed: number,
	treasures: { string },
	shrines: { string },
	duels: { ProfileSchema.Duel }?, -- the last few, the newest first
	settings: { [string]: any },
	keybinds: { [string]: string },
	layout: { [string]: any },
	saved: boolean, -- whether this session's progress will be kept
	event: Event?,
}

local Profile = {}

local state: State? = nil
local listeners: { (state: State, first: boolean) -> () } = {}

-- The last state heard, or nil before the first.
function Profile.get(): State?
	return state
end

function Profile.hasShrine(id: string): boolean
	return state ~= nil and table.find(state.shrines, id) ~= nil
end

function Profile.hasTreasure(id: string): boolean
	return state ~= nil and table.find(state.treasures, id) ~= nil
end

-- Called with every state heard from now on, and at once with the current one if there is one. `first` marks the state
-- that answered the join: whatever it lists is old news.
function Profile.onChanged(listener: (state: State, first: boolean) -> ())
	table.insert(listeners, listener)
	if state then
		task.spawn(listener, state, true)
	end
end

function Profile.start()
	local remotes = ReplicatedStorage:WaitForChild("Remotes", 30)
	local remote = remotes and remotes:WaitForChild("ProfileChanged", 10)
	if not (remote and remote:IsA("RemoteEvent")) then
		warn(
			"[Profile] the server sends no profile: settings and discoveries stay at their defaults"
		)
		return
	end
	remote.OnClientEvent:Connect(function(payload: any)
		if type(payload) ~= "table" then
			return
		end
		local first = state == nil
		state = payload :: State
		for _, listener in listeners do
			task.spawn(listener, state :: State, first)
		end
	end)
end

return Profile
