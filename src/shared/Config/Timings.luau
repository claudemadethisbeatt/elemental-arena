--!strict
--[[
	Every timing of the exploration, progression, settings and quality-of-life systems, in MILLISECONDS, in one place.
	Use them through Shared/Ms (`task.wait(Ms.seconds(Timings.warpFadeMs))`). Combat's own numbers stay with the rule
	they belong to: Config/Movement, Config/Stamina and Config/Block for the new ones (also in ms), and the older
	combat configs in seconds until they are next tuned.

	All Provisional: nobody has played them.
]]

return table.freeze({
	-- Rig lock (Server/RigLock)
	rigBuildRetryMs = 800,
	rigCheckMs = 1500, -- after a spawn, look at the joints this much later

	-- Profiles (Server/ProfileService)
	profileRetryMs = 1200, -- first retry; doubles each time
	autosaveMs = 120000,
	closeSaveMs = 25000, -- the most a closing server spends saving
	settingsSaveDebounceMs = 900, -- the client waits for a quiet moment before it sends its settings

	-- Combat lock: no fast travel and no photo mode until this long after the last blow given or taken
	outOfCombatMs = 6000,

	classSwitchMs = 3000,
	swapExitMs = 650, -- one class leaving, and another arriving (Server/ClassService, Vfx/SwapFx)
	swapEnterMs = 950,
	levelToastMs = 2600,
	loadingMostMs = 25000,
	loadingFadeMs = 420,

	-- duels
	duelIntroMs = 3600,
	duelRoundIntroMs = 1800,
	duelRoundEndMs = 2400,
	duelVictoryMs = 3400,
	duelDecisionMs = 10000, -- how long the rematch is on offer
	duelSuddenMs = 60000, -- a round older than this closes in
	duelShrinkMs = 25000,
	duelTradeMs = 180, -- two who fall this close together both fell
	clashWindowMs = 240, -- how close together two rushes must begin to lock
	clashMs = 1500,
	rimLookMs = 500, -- how often the server looks whether its spectators are where they should be
	rimAnswerMs = 700, -- how long the screen waits for the server to take a spectator there
	rimStayMs = 5000, -- how long they stay in the gallery after the last duel there
	clashHeavyWindowMs = 420, -- the heaviest take longer to wind up, and longer to meet
	clashHeavyMs = 3000, -- two ults or two of the heaviest abilities
	clashLeastMs = 1200, -- not over sooner, however one-sided
	clashTellMs = 90, -- how often everybody is told how it stands
	emoteEveryMs = 900,
	chimeEveryMs = 4000, -- a gong cannot be hammered

	-- a knockout
	koWindowMs = 5000, -- the last exchange: what the card sums up, and how long a blow keeps the credit
	respawnMs = 4500,
	respawnEarliestMs = 1400, -- the death screen's button works from here
	respawnWatchMs = 2500, -- a player who has no body for another reason gets one after this
	bodyArrivesMs = 8000, -- the most a new body may take from CharacterAdded to standing on its spawn
	koWinnerCardMs = 3200,
	ringOutWarnMs = 420, -- the wind and the wipe before a lost body is brought back

	-- Exploration
	worldStepMs = 50, -- the server's one pass over fighters and props
	treasurePopMs = 650,
	discoveryBannerMs = 3400,
	discoveryFadeMs = 450,
	discoveryDebounceMs = 1200,
	warpFadeMs = 260,
	warpHoldMs = 320,
	warpCooldownMs = 4000,
	launchCooldownMs = 1200, -- between two throws of the wind pads, per fighter
	recoveryGraceMs = 1500, -- after a rescue from the void, movement is not judged

	-- Weather (Server/World/WeatherService) and the operator's tornado
	weatherLeastMs = 200000,
	weatherMostMs = 400000,
	weatherBlendMs = 14000,
	tornadoMs = 90000,
	tornadoThrowMs = 2200, -- after a throw, before it takes the same body again
	tornadoSweepMs = 500,

	-- Biomes (client)
	biomeSampleMs = 200,
	homeLookMs = 200, -- how often the server looks at the ground under a fighter who charges (Server/HomeGround)
	biomeBlendMs = 1800, -- how long the light takes to follow a walk from one biome into the next
	photoBlendMs = 350,

	-- Reactive props
	propRegenMs = 25000,
	minorRegenMs = 60000, -- crates, cairns and the small lanterns
	propHealMs = 40000,
	sealShatterMs = 4000, -- after a seal opens, when its flown-apart pieces are put away
	debrisMs = 3500,
	scarMs = 15000,
	scarFadeMs = 4000,

	-- Interface
	panelOpenMs = 160,
	panelCloseMs = 110,
	buttonDebounceMs = 180,
	presetDebounceMs = 400,
	compassPingMs = 1400,
	telemetryMs = 500,

	-- Audio
	duckAttackMs = 90,
	duckReleaseMs = 900,
	chargeRiseMs = 5000, -- how much charge, at the plain rate, its pulses and its hum climb over
	focusInMs = 450, -- the world stepping back round a fighter who is awakened or badly hurt
	focusOutMs = 1600,
	comboWindowMs = 2500, -- landed or taken blows this close together count as one heavy exchange
	ambienceFadeMs = 1600,
})
