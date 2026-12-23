--!strict
--[[
	The one place a fighter is made untouchable and planted for a while (sky-drop dive and landing, the Awakening
	cutscene). The client never writes WalkSpeed or jump (tests/ClientBoundaries.spec), so the stillness is here.
	It is the character attribute `Invulnerable`, written only here on the server; Combat reads it before any
	damage or stun lands, so a window needs no state of its own in Combat. A later window replaces an earlier
	one; the attribute clears only when the window that set it is still the current one.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HoldRules = require(ReplicatedStorage.Shared.HoldRules)

local Invulnerable = {}

local windows: { [Model]: number } = {} -- the clock time each character's window ends
local followed: { [Model]: boolean } = {} -- bodies whose end is already listened for, once each

function Invulnerable.isOn(character: Model): boolean
	return character:GetAttribute("Invulnerable") == true
end

-- Untouchable for `seconds` (0 or less clears it now).
function Invulnerable.set(character: Model, seconds: number)
	if not (seconds > 0) then
		windows[character] = nil
		character:SetAttribute("Invulnerable", false)
		return
	end
	local endsAt = os.clock() + seconds
	if not followed[character] then
		followed[character] = true
		character.Destroying:Once(function()
			windows[character], followed[character] = nil, nil -- a window must not outlive its body
		end)
	end
	windows[character] = endsAt
	character:SetAttribute("Invulnerable", true)
	task.delay(seconds, function()
		if windows[character] == endsAt then
			windows[character] = nil
			character:SetAttribute("Invulnerable", false)
		end
	end)
end

-- Plant the humanoid: no walking or jumping for `seconds`, then give back what it had (Shared/HoldRules).
local holds: { [Humanoid]: HoldRules.Hold } = {}

local function release(humanoid: Humanoid)
	local hold = holds[humanoid]
	if not hold then
		return
	end
	local left = hold.endsAt - os.clock()
	if left > 0 then
		task.delay(left, release, humanoid) -- a later hold moved the end
		return
	end
	holds[humanoid] = nil
	if humanoid.Parent then
		humanoid.WalkSpeed, humanoid.JumpHeight, humanoid.JumpPower =
			hold.walk, hold.height, hold.power
	end
end

function Invulnerable.holdStill(humanoid: Humanoid, seconds: number)
	local current = holds[humanoid]
	holds[humanoid] = HoldRules.begin(
		current,
		humanoid.WalkSpeed,
		humanoid.JumpHeight,
		humanoid.JumpPower,
		os.clock() + seconds
	)
	humanoid.WalkSpeed, humanoid.JumpHeight, humanoid.JumpPower = 0, 0, 0
	if not current then
		task.delay(seconds, release, humanoid)
	end
end

-- End a hold now, whatever it had left.
function Invulnerable.letGo(humanoid: Humanoid)
	local hold = holds[humanoid]
	if hold then
		hold.endsAt = -math.huge
		release(humanoid)
	end
end

-- The running hold, nil when the humanoid is free. Its `walk` is the speed it gets back.
function Invulnerable.holding(humanoid: Humanoid): HoldRules.Hold?
	return holds[humanoid]
end

return Invulnerable
