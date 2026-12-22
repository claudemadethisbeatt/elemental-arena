--!strict
--[[
	How fast every pose on this screen runs. Slow motion here is a thing of the eye: a round's last blow and a clash are
	drawn slower for a moment, while the server's clock and the bodies' motion go on as they were. One number, read by the
	animators; under reduced motion nobody asks for it (Vfx/Cinema).
]]

local Tempo = {}

local slowUntil, factor = 0, 1

-- Draw poses at `share` of their speed for `seconds`. The slower of two wins.
function Tempo.slow(share: number, seconds: number)
	local now = os.clock()
	factor = if now < slowUntil then math.min(factor, share) else share
	factor = math.clamp(factor, 0.05, 1)
	slowUntil = math.max(slowUntil, now + math.min(seconds, 3))
end

function Tempo.scale(): number
	return if os.clock() < slowUntil then factor else 1
end

return Tempo
