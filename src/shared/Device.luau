--!strict
--[[
	Which kind of device a player is on, from facts the client reads: Desktop, Tablet or Phone. Pure: it never sees
	a UserInputService or a camera, so every case is testable without Roblox (src/client/Device.luau reads the facts).

	Presentation only. The class picks a HUD layout and control scheme on this client; it is never sent to the server
	and never changes a combat result, so there is nothing for a player to forge here.

	The rules, in order:
	1. A valid override (the player's own choice) wins.
	2. A keyboard or a mouse means Desktop, even on a touch screen (a touch laptop, a tablet with a keyboard
	   attached). A device with no touch, keyboard or mouse (a gamepad-only console) is Desktop too.
	3. Touch only: the shorter viewport side decides, so rotating the device does not change the class. A viewport
	   that is not a positive finite size is unknown and counts as a Phone: a phone layout on a tablet is cramped,
	   a tablet layout on a phone runs off the screen.
]]

local DeviceConfig = require("./Config/Device")

export type Class = DeviceConfig.Class

export type Facts = {
	touch: boolean,
	keyboard: boolean,
	mouse: boolean,
	viewportWidth: number,
	viewportHeight: number,
}

local CLASSES: { [string]: boolean } = table.freeze({ Desktop = true, Tablet = true, Phone = true })

local Device = {}

-- Whether `value` names a class. For a stored or typed override, which is not trusted to be one.
function Device.isClass(value: unknown): boolean
	return type(value) == "string" and CLASSES[value] == true
end

-- A usable viewport side: a positive finite number (NaN fails the comparison).
local function usable(side: number): boolean
	return type(side) == "number" and side > 0 and side < math.huge
end

function Device.classify(facts: Facts, override: unknown?): Class
	if Device.isClass(override) then
		return override :: Class
	end
	if facts.keyboard or facts.mouse or not facts.touch then
		return "Desktop"
	end
	if not (usable(facts.viewportWidth) and usable(facts.viewportHeight)) then
		return "Phone"
	end
	local shortSide = math.min(facts.viewportWidth, facts.viewportHeight)
	return if shortSide >= DeviceConfig.tabletMinShortSide then "Tablet" else "Phone"
end

-- The HUD layout preset a class starts with.
function Device.preset(class: Class): string
	return DeviceConfig.presets[class]
end

return table.freeze(Device)
