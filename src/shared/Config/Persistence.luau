--!strict
--[[
	Where profiles are stored. `enabled` false keeps everything in memory for the session (a private test place).
	In Studio, saving needs "Enable Studio Access to API Services" in the experience's security settings; without it
	the service says so once and plays on without saving.
]]

return table.freeze({
	enabled = true,
	store = "PlayerProfiles",
	keyPrefix = "player_",
	tries = 4,
})
