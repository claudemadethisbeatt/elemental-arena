--!strict
--[[
	Each player's saved profile: XP, the treasures and shrines they found, and their settings (Shared/ProfileSchema
	says what it looks like and how an old one becomes it). The one owner of progression, and the only module that
	talks to a DataStore.

	What keeps a save safe
	  - A profile that could not be READ is never written: the player plays on defaults for this session and the stored
	    copy stays as it was. The same goes for a profile saved by a newer version of the game.
	  - Every write goes through UpdateAsync and MERGES with what is stored (claims are a union, XP is the higher), so a
	    second server or a late save cannot take progress away.
	  - Calls are retried with a growing pause; a closing server saves everyone at once, within Timings.closeSaveMs.

	What the client sees: its level, on the Player (Shared/PlayerLevel), and a ProfileChanged message with the details,
	sent on arrival and after each change. A level changes looks and titles only.

	Every class has a level and XP of its own, and nothing here may move either from one to another: XP goes to the class
	being played, a previewed level belongs to the class it was asked for, and what is earned while the save is still being
	read waits until it is known whose it is.

	`previewLevel` shows another level of one class for a Studio test. It is never saved.
	-- shortcut: no session lock. Two servers holding one player at once merge safely, but the later settings win;
	-- add a lock if trading or currency is ever stored here.
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClassSlot = require(ReplicatedStorage.Shared.ClassSlot)
local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local LevelCurve = require(ReplicatedStorage.Shared.LevelCurve)
local Ms = require(ReplicatedStorage.Shared.Ms)
local Network = require(script.Parent.Network)
local Persistence = require(ReplicatedStorage.Shared.Config.Persistence)
local PlayerLevel = require(ReplicatedStorage.Shared.PlayerLevel)
local ProfileSchema = require(ReplicatedStorage.Shared.ProfileSchema)
local SettingsRules = require(ReplicatedStorage.Shared.SettingsRules)
local Shrines = require(ReplicatedStorage.Shared.Config.Shrines)
local Timings = require(ReplicatedStorage.Shared.Config.Timings)

type Session = {
	profile: ProfileSchema.Profile,
	-- Whether this session may write: the stored copy was read, and it is not from a newer version.
	canSave: boolean,
	loaded: boolean,
	dirty: boolean,
	saving: boolean,
	owed: number, -- XP earned before the save was read
	previews: { [string]: number? }, -- by class: the level a Studio test shows instead of the real one
}

local ProfileService = {}

local sessions: { [Player]: Session } = {}
local store: DataStore? = nil
local started = false
-- Ids a debug command may hand out; the world registers its own (Server/World).
local knownShrines: { string } = {}
local changed: { (player: Player) -> () } = {}

local function keyOf(player: Player): string
	return Persistence.keyPrefix .. tostring(player.UserId)
end

-- Run a DataStore call until it works or the tries are used up.
local function attempt(call: () -> any): (boolean, any)
	local wait_ = Timings.profileRetryMs
	local last: any = nil
	for try = 1, Persistence.tries do
		local ok, result = pcall(call)
		if ok then
			return true, result
		end
		last = result
		if try < Persistence.tries then
			task.wait(Ms.seconds(wait_))
			wait_ *= 2
		end
	end
	return false, last
end

local function sortedKeys(claims: ProfileSchema.Claims): { string }
	local list: { string } = {}
	for id in claims do
		table.insert(list, id)
	end
	table.sort(list)
	return list
end

-- The save of the class being played: XP, looks, stats and layout are its own.
local function slotOf(session: Session): ClassSlot.Slot
	return ProfileSchema.slot(session.profile)
end

-- The level of a class of this player's: the one being played, unless another is named.
local function levelOf(session: Session, classId: string?): number
	local id = classId or ProfileSchema.classOf(session.profile)
	local slot = session.profile.slots[id]
	return session.previews[id] or LevelCurve.levelFor(if slot then slot.xp else 0)
end

-- Every worn thing as an attribute on the Player: how everybody draws them.
-- What is in the row of gestures is its owner's business; the rest shows on the body, or beside it.
local WORN_ATTRIBUTES: { [string]: string } = {
	look = "Look",
	hair = "Hair",
	extra = "Extra",
	idle = "Idle",
	victory = "Victory",
	entrance = "Entrance",
	aura = "Aura",
	fall = "Fall",
	burst = "Burst",
	trail = "Trail",
	title = "Title",
	card = "Card",
}

local function wornBy(session: Session): { [string]: string }
	local slot = slotOf(session)
	return Cosmetics.worn(
		slot.worn,
		ProfileSchema.classOf(session.profile),
		levelOf(session),
		slot.titles
	)
end

local function showWorn(player: Player, session: Session): { [string]: string }
	local worn = wornBy(session)
	for kind, attribute in WORN_ATTRIBUTES do
		if player:GetAttribute(attribute) ~= worn[kind] then
			player:SetAttribute(attribute, worn[kind])
		end
	end
	return worn
end

type Gain = { levels: number, opened: { string }? }

-- Add XP to the class being played, and say what that opened.
local function gain(session: Session, amount: number): Gain
	local slot = slotOf(session)
	local before = LevelCurve.levelFor(slot.xp)
	slot.xp = LevelCurve.clampXp(slot.xp + math.max(0, amount))
	local after = LevelCurve.levelFor(slot.xp)
	if after == before then
		return { levels = 0 }
	end
	return {
		levels = after - before,
		opened = Cosmetics.opened(ProfileSchema.classOf(session.profile), before, after),
	}
end

-- Tell the player, and everyone who shows their level. `event` names what just happened, for a banner.
local function publish(player: Player, event: { [string]: any }?)
	local session = sessions[player]
	if not session or not session.loaded or player.Parent == nil then
		return
	end
	local classId, level = ProfileSchema.classOf(session.profile), levelOf(session)
	-- the class first: a level that comes with another class is no level gained (Vfx/LevelFx)
	player:SetAttribute("ClassId", classId)
	PlayerLevel.set(player, level)
	local slot = slotOf(session)
	local progress = LevelCurve.progress(slot.xp)
	local worn = showWorn(player, session)
	local others: { [string]: { level: number, xp: number, kos: number } } = {}
	for id, other in session.profile.slots do
		others[id] = {
			level = levelOf(session, id),
			xp = other.xp,
			kos = other.stats.kos,
		}
	end
	Network.send("ProfileChanged", player, {
		level = level,
		xp = slot.xp,
		classId = classId,
		chosen = session.profile.active ~= nil,
		slots = others,
		worn = worn,
		titles = sortedKeys(slot.titles),
		practice = sortedKeys(slot.practice),
		stats = slot.stats,
		runs = slot.runs,
		into = progress.into,
		needed = progress.needed,
		treasures = sortedKeys(session.profile.treasures),
		shrines = sortedKeys(session.profile.shrines),
		duels = session.profile.duels,
		settings = session.profile.settings,
		keybinds = session.profile.keybinds,
		layout = slot.layout,
		saved = session.canSave,
		event = event,
	})
	for _, listener in changed do
		listener(player)
	end
end

local function save(player: Player, session: Session): boolean
	local target = store
	if not (target and session.canSave and session.dirty) or session.saving then
		return true
	end
	session.saving = true
	session.dirty = false
	local ok, reason = attempt(function()
		return target:UpdateAsync(keyOf(player), function(stored: any)
			local old = ProfileSchema.migrate(stored)
			if old.future then
				return nil -- a newer game wrote this meanwhile: leave it alone
			end
			return ProfileSchema.serialize(ProfileSchema.merge(old, session.profile))
		end)
	end)
	session.saving = false
	if not ok then
		session.dirty = true
		warn("[Profile] a save failed and will be tried again: " .. tostring(reason))
	end
	return ok
end

local function load(player: Player)
	local session: Session = {
		profile = ProfileSchema.new(),
		canSave = false,
		loaded = false,
		dirty = false,
		saving = false,
		owed = 0,
		previews = {},
	}
	sessions[player] = session
	local target = store
	if target then
		local ok, result = attempt(function()
			return target:GetAsync(keyOf(player))
		end)
		if sessions[player] ~= session then
			return -- left while it loaded
		end
		if ok then
			local stored = ProfileSchema.migrate(result)
			session.profile = stored
			session.canSave = not stored.future
			if stored.future then
				warn("[Profile] a newer version saved this profile: this session will not write it")
			end
		else
			warn(
				"[Profile] a profile could not be read, so it will not be written this session: "
					.. tostring(result)
			)
		end
	end
	session.loaded = true
	publish(player)
	if session.owed > 0 then
		ProfileService.addXp(player, session.owed, "earlier")
	end
end

-- The last save of a session: wait for one already under way, then write whatever it missed.
local function flush(player: Player, session: Session)
	while session.saving do
		task.wait()
	end
	save(player, session)
end

local function forget(player: Player)
	local session = sessions[player]
	if session then
		sessions[player] = nil
		flush(player, session)
	end
end

local function touch(session: Session)
	session.dirty = true
end

--------------------------------------------------------------------------------
-- What the rest of the server calls
--------------------------------------------------------------------------------

-- Add progression XP to the class being played, and to no other. Returns the levels gained. Until the save is read nobody
-- knows which class that is: it is kept and paid then.
function ProfileService.addXp(player: Player, amount: number, reason: string): number
	local session = sessions[player]
	if not session or not (amount > 0) then
		return 0
	end
	if not session.loaded then
		session.owed += amount
		return 0
	end
	local gained = gain(session, amount)
	touch(session)
	publish(player, {
		kind = "xp",
		amount = amount,
		reason = reason,
		levels = gained.levels,
		opened = gained.opened,
	})
	return gained.levels
end

function ProfileService.hasTreasure(player: Player, id: string): boolean
	local session = sessions[player]
	-- until the save is read nobody knows, so nothing may be collected yet
	return session == nil or not session.loaded or session.profile.treasures[id] == true
end

-- Collect a treasure, once for good. Returns whether it was new.
function ProfileService.claimTreasure(
	player: Player,
	id: string,
	title: string,
	xp: number
): boolean
	if ProfileService.hasTreasure(player, id) then
		return false
	end
	local session = sessions[player]
	session.profile.treasures[id] = true
	local gained = gain(session, xp)
	touch(session)
	publish(player, {
		kind = "treasure",
		id = id,
		title = title,
		amount = xp,
		levels = gained.levels,
		opened = gained.opened,
	})
	return true
end

function ProfileService.hasShrine(player: Player, id: string): boolean
	local session = sessions[player]
	return session ~= nil and session.profile.shrines[id] == true
end

-- Discover a shrine, once for good. Returns whether it was new.
function ProfileService.discoverShrine(
	player: Player,
	id: string,
	title: string,
	xp: number
): boolean
	local session = sessions[player]
	if not session or not session.loaded or session.profile.shrines[id] then
		return false
	end
	session.profile.shrines[id] = true
	local gained = gain(session, xp)
	touch(session)
	publish(player, {
		kind = "shrine",
		id = id,
		title = title,
		amount = xp,
		levels = gained.levels,
		opened = gained.opened,
	})
	return true
end

-- Whether the save was read (or could not be, and the player plays on defaults).
function ProfileService.isLoaded(player: Player): boolean
	local session = sessions[player]
	return session ~= nil and session.loaded
end

-- Whether this player has ever chosen a class.
function ProfileService.hasChosen(player: Player): boolean
	local session = sessions[player]
	return session ~= nil and session.profile.active ~= nil
end

function ProfileService.classOf(player: Player): string
	local session = sessions[player]
	return if session then ProfileSchema.classOf(session.profile) else "InfernoBrawler"
end

-- Play another class, on its own save. Server/ClassService decides whether it may happen now.
function ProfileService.setClass(player: Player, classId: string)
	local session = sessions[player]
	if session and session.loaded and ProfileSchema.isClass(classId) then
		session.profile.active = classId
		ProfileSchema.slot(session.profile, classId)
		touch(session)
		publish(player, { kind = "class", id = classId })
	end
end

-- Wear something, if this class may. Returns whether it is worn now.
function ProfileService.wear(player: Player, kind: any, id: string): boolean
	local session = sessions[player]
	if not session or not session.loaded then
		return false
	end
	local slot = slotOf(session)
	local classId = ProfileSchema.classOf(session.profile)
	if not Cosmetics.owns(kind, id, classId, levelOf(session), slot.titles) then
		return false
	end
	for place, chosen in Cosmetics.put(wornBy(session), kind, id) do
		slot.worn[place] = chosen
	end
	touch(session)
	publish(player, { kind = "worn", id = id })
	return true
end

-- May the class being played show this (a gesture it asks for)?
function ProfileService.owns(player: Player, kind: string, id: string): boolean
	local session = sessions[player]
	return session ~= nil
		and session.loaded
		and Cosmetics.owns(
			kind,
			id,
			ProfileSchema.classOf(session.profile),
			levelOf(session),
			slotOf(session).titles
		)
end

-- A practice milestone (Shared/Challenges), once for good for the class that reached it. Returns whether it was new.
function ProfileService.reachPractice(
	player: Player,
	id: string,
	title: string,
	xp: number
): boolean
	local session = sessions[player]
	if not session or not session.loaded or slotOf(session).practice[id] then
		return false
	end
	slotOf(session).practice[id] = true
	local gained = gain(session, xp)
	touch(session)
	publish(player, {
		kind = "practice",
		id = id,
		title = title,
		amount = xp,
		levels = gained.levels,
		opened = gained.opened,
	})
	return true
end

-- A title earned by doing something, once for good. Returns whether it was new.
-- `xp`: what finding it was worth besides.
local function grant(player: Player, kind: "title" | "aura", id: string, xp: number?): boolean
	local session = sessions[player]
	local item = Cosmetics.item(kind, id)
	if not session or not session.loaded or not item or slotOf(session).titles[id] then
		return false
	end
	slotOf(session).titles[id] = true
	local gained = gain(session, xp or 0)
	touch(session)
	publish(player, {
		kind = kind,
		id = id,
		title = item.name,
		amount = xp,
		levels = gained.levels,
		opened = gained.opened,
	})
	return true
end

function ProfileService.grantTitle(player: Player, id: string, xp: number?): boolean
	return grant(player, "title", id, xp)
end

-- The same for a drop colour that no level opens. What was earned is kept in one list, titles and colours alike.
function ProfileService.grantAura(player: Player, id: string): boolean
	return grant(player, "aura", id)
end

-- The titles this class has earned by deeds.
function ProfileService.titlesOf(player: Player): { string }
	local session = sessions[player]
	return if session then sortedKeys(slotOf(session).titles) else {}
end

-- Change the class's stats through `change`, and tell the player.
function ProfileService.updateStats(player: Player, change: (ClassSlot.Stats) -> ())
	local session = sessions[player]
	if session and session.loaded then
		change(slotOf(session).stats)
		touch(session)
		publish(player)
	end
end

-- A finished duel, for the short list on the profile.
function ProfileService.recordDuel(player: Player, duel: ProfileSchema.Duel)
	local session = sessions[player]
	if session and session.loaded then
		-- the newest, whatever another server's clock said: the time is also what tells two duels apart
		local last: ProfileSchema.Duel? = session.profile.duels[1]
		duel.at = math.max(duel.at, if last then last.at + 1 else 0)
		session.profile.duels = ProfileSchema.duels({ duel }, session.profile.duels)
		touch(session)
		publish(player)
	end
end

-- A finished run of a parkour course. Returns whether it is this class's best, and the best before it.
function ProfileService.recordRun(player: Player, course: string, ms: number): (boolean, number?)
	local session = sessions[player]
	if not session or not session.loaded or not (ms > 0) then
		return false, nil
	end
	local slot = slotOf(session)
	local before = slot.runs[course]
	local best = ClassSlot.faster(before, math.floor(ms))
	slot.runs[course] = best
	touch(session)
	publish(player, { kind = "run", id = course, amount = math.floor(ms), best = best ~= before })
	return best ~= before, before
end

function ProfileService.registerShrines(ids: { string })
	knownShrines = ids
end

-- Run whenever a player's profile was published (also right after it loaded).
function ProfileService.onChanged(listener: (player: Player) -> ())
	table.insert(changed, listener)
end

-- Show another level of the class being played in a Studio test, without touching the save. nil goes back to the real one.
function ProfileService.previewLevel(player: Player, level: number?)
	local session = sessions[player]
	if session and session.loaded then
		local classId = ProfileSchema.classOf(session.profile)
		session.previews[classId] = if level then PlayerLevel.clamp(level) else nil
		publish(player)
	end
end

function ProfileService.debugDiscoverAll(player: Player)
	for _, id in knownShrines do
		local shrine = Shrines.BY_ID[id]
		ProfileService.discoverShrine(player, id, if shrine then shrine.title else id, 0)
	end
end

function ProfileService.debugReclaim(player: Player)
	local session = sessions[player]
	if session then
		-- this session only: the merge on save keeps every claim that was ever stored
		table.clear(session.profile.treasures)
		publish(player)
	end
end

--------------------------------------------------------------------------------

local function onSettings(player: Player, payload: any)
	local session = sessions[player]
	if not session or not session.loaded then
		return
	end
	if payload.settings then
		session.profile.settings = SettingsRules.sanitize(payload.settings)
	end
	if payload.keybinds then
		session.profile.keybinds = SettingsRules.sanitizeKeybinds(payload.keybinds)
	end
	if payload.layout then
		slotOf(session).layout = payload.layout
	end
	touch(session)
end

local function openStore()
	if not Persistence.enabled then
		print("[Profile] saving is off (Config/Persistence): progress lasts for this session")
		return
	end
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Persistence.store)
	end)
	if ok then
		store = result
	else
		-- a place that was never published, or Studio without API access
		warn("[Profile] no DataStore here, so nothing is saved: " .. tostring(result))
	end
end

function ProfileService.start()
	assert(not started, "ProfileService.start was already called")
	started = true
	openStore()
	Network.handle("SettingsRequest", onSettings)
	Players.PlayerAdded:Connect(function(player)
		load(player)
	end)
	Players.PlayerRemoving:Connect(forget)
	for _, player in Players:GetPlayers() do
		task.spawn(load, player)
	end
	task.spawn(function()
		while true do
			task.wait(Ms.seconds(Timings.autosaveMs))
			for player, session in table.clone(sessions) do
				task.spawn(save, player, session)
			end
		end
	end)
	game:BindToClose(function()
		local left = 0
		for player, session in table.clone(sessions) do
			left += 1
			task.spawn(function()
				flush(player, session)
				left -= 1
			end)
		end
		local deadline = os.clock() + Ms.seconds(Timings.closeSaveMs)
		while left > 0 and os.clock() < deadline do
			task.wait()
		end
	end)
end

return ProfileService
