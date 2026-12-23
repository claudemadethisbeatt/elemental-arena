--!strict
--[[
	Motion comfort, in one place. Everything that moves the view or flashes the screen asks here first: head bob, camera
	pushes and zooms, impact frames, slow motion, wipes, afterimages. With the player's "Reduced motion" on, movement of
	the view is off and what would flash fades instead. It reads Settings/Clarity; it stores nothing.
]]

local Clarity = require("./Clarity")

local ConserveMotion = {}

function ConserveMotion.isOn(): boolean
	return Clarity.reducedMotion
end

-- A size, angle or speed of view movement: nothing under reduced motion.
function ConserveMotion.scale(amount: number): number
	return if Clarity.reducedMotion then 0 else amount
end

-- The same, also following the player's screen shake slider.
function ConserveMotion.shake(amount: number): number
	return if Clarity.reducedMotion then 0 else amount * Clarity.shake
end

-- How strong a full-screen flash may be, 0 to 1.
function ConserveMotion.flash(strength: number): number
	return if Clarity.reducedMotion then math.min(strength, 0.15) else strength
end

return ConserveMotion
