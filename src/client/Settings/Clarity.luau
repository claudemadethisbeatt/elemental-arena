--!strict
--[[
	What the player chose to see less or more of, as one table the effect modules read each time (like World/Quality).
	Settings/SettingsStore is its only writer. Presentation only: nothing here reaches the server.
]]

return {
	shake = 1, -- 0..1, on every camera nudge, punch and shake
	hitstop = true,
	damageNumbers = true,
	enemyVfx = 1, -- 0.2..1, opacity of other fighters' effects
	outline = "Off", -- a key of Feedback/TargetOutline's presets
	reducedMotion = false,
}
