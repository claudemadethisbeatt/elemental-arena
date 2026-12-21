--!strict
--[[
	The one place a fighter is made untouchable and planted for a while (sky-drop dive and landing, the Awakening
	cutscene). The client never writes WalkSpeed or jump (tests/ClientBoundaries.spec), so the stillness is here.
	It is the character attribute `Invulnerable`, written only here on the server; Combat reads it before any
	damage or stun lands, so a window needs no state of its own in Combat. A later window replaces an earlier
	one; the attribute clears only when the window that set it is still the current one.
]]

local Invulnerable = {}

local windows: { [Model]: number } = {} -- the clock time each character's window ends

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
	windows[character] = endsAt
	character:SetAttribute("Invulnerable", true)
	task.delay(seconds, function()
		if windows[character] == endsAt then
			windows[character] = nil
			character:SetAttribute("Invulnerable", false)
		end
	end)
end

-- Plant the humanoid: no walking or jumping for `seconds`, then give back what it had. Safe twice: a hold that
-- starts while another runs keeps the first one's saved values.
local held: { [Humanoid]: boolean } = {}

function Invulnerable.holdStill(humanoid: Humanoid, seconds: number)
	if held[humanoid] then
		return
	end
	held[humanoid] = true
	local walk, height, power = humanoid.WalkSpeed, humanoid.JumpHeight, humanoid.JumpPower
	humanoid.WalkSpeed, humanoid.JumpHeight, humanoid.JumpPower = 0, 0, 0
	task.delay(seconds, function()
		held[humanoid] = nil
		if humanoid.Parent and humanoid.WalkSpeed == 0 then
			humanoid.WalkSpeed, humanoid.JumpHeight, humanoid.JumpPower = walk, height, power
		end
	end)
end

return Invulnerable
