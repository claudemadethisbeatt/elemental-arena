--!strict
--[[
	Device classes and the one number that tells a tablet from a phone, as data. Provisional: the threshold is an
	agent default taken from common tablet sizes, and the Studio device emulator and real devices set the right one.
	Shared/Device holds the rule; the HUD layout presets named here are Hud/HudLayoutModel's.
]]

export type Class = "Desktop" | "Tablet" | "Phone"

export type DeviceConfig = {
	-- A touch-only device whose shorter viewport side, in pixels, is at least this is a tablet.
	tabletMinShortSide: number,
	-- The layout preset a class starts with (Hud/HudLayoutModel.PresetName). Desktop hides the touch buttons; the touch classes show them.
	presets: { [Class]: string },
}

local DeviceConfig: DeviceConfig = {
	tabletMinShortSide = 600,
	presets = table.freeze({
		Desktop = "Desktop",
		Tablet = "Tablet",
		Phone = "ThreeFingerClaw",
	}),
}

return table.freeze(DeviceConfig)
