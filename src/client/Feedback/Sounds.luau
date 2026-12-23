--!strict
--[[
	The sounds of a fighting style (Config/Style): plays the profile's sound for each CombatHappened event, on the
	fighter it happened to, when Shared/StyleCues says an event calls for one. Presentation only: it never sends
	anything and never changes an outcome.

	A sound is an `EA_Sound` Instance on the fighter's own body point (Feedback/Rig), so it is heard from where it
	happens. Every fighter in view is heard, not only the local player: sound is not replicated by the Animator.
	A one-shot is removed when it ends, with a Debris fallback in case it never does. The charge's loop
	(ChargeLoop) is one Looped sound per fighter, started by ChargeStart and ended by ChargeEnd, by defeat, by
	the character going away and by stop(), so it can never be left playing.

	A sound with no id of its own (all of them until a human uploads and reports one) plays the Audio/SfxConfig cue
	its definition names (SoundDef.cue): that is where the reported sound pools live, so there is one sound
	owner, not two. A cue the local fighter's own HUD already played when the button was pressed (`predicted`) is
	heard here only from the other fighters. A moment with neither an id nor a cue plays nothing: in Studio, one
	line per key per session says so.
]]

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local FeedbackLook = require(ReplicatedStorage.Shared.FeedbackLook)
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local Style = require(ReplicatedStorage.Shared.Config.Style)
local StyleCues = require(ReplicatedStorage.Shared.StyleCues)

local Fighters = require(script.Parent.Fighters)
local Rig = require(script.Parent.Rig)
local SfxController = require(script.Parent.Parent.Audio.SfxController)

local NAME = "EA_Sound"
local LOOP_NAME = "EA_Sound_Loop"
local FALLBACK_SECONDS = 10 -- a one-shot that never reports Ended is removed after this

-- shortcut: one style for every fighter (Style.profile), until fighters say which style they use.
local profile = Style.profile

type Loop = { sound: Sound, watchers: { RBXScriptConnection } }

local Sounds = {}

local loops: { [Model]: Loop } = {}
local oneShots: { [Sound]: true } = {}
local noted: { [string]: true } = {}

local function note(key: string)
	if noted[key] then
		return
	end
	noted[key] = true
	if RunService:IsStudio() then
		print(string.format("[Sound] %s has no id yet, so nothing plays", key))
	end
end

local function isDead(character: Model): boolean
	return character:GetAttribute("CombatState") == "Dead"
end

local function awakenedNow(character: Model): boolean
	return FeedbackLook.statusOn(
		character:GetAttribute(Presentation.awakeningUntilAttribute()),
		Workspace:GetServerTimeNow()
	)
end

-- A sound for `def` on its body point, not yet playing; nil with no id or no such point.
local function make(character: Model, key: string, def: Style.SoundDef): Sound?
	if def.id == nil then
		if def.cue == nil then
			note(key)
		end
		return nil
	end
	local point = Rig.point(character, def.limb)
	if point == nil then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.Name = NAME
	sound.SoundId = def.id
	sound.Volume = def.volume
	sound.Parent = point
	return sound
end

local function playOnce(character: Model, key: string, def: Style.SoundDef)
	if def.id == nil and def.cue ~= nil then
		local point = Rig.point(character, def.limb)
		if point and not (def.predicted and character == Players.LocalPlayer.Character) then
			SfxController.playAtPosition(def.cue, point.WorldPosition)
		end
		return
	end
	local sound = make(character, key, def)
	if sound == nil then
		return
	end
	oneShots[sound] = true
	sound.Destroying:Once(function()
		oneShots[sound] = nil
	end)
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	Debris:AddItem(sound, FALLBACK_SECONDS)
	sound:Play()
end

local function stopLoop(character: Model)
	local loop = loops[character]
	if loop == nil then
		return
	end
	loops[character] = nil
	for _, watcher in loop.watchers do
		watcher:Disconnect()
	end
	loop.sound:Destroy()
end

local function startLoop(character: Model)
	local def: Style.SoundDef? = profile.sounds.ChargeLoop
	if def == nil or loops[character] then
		return -- at most one per fighter
	end
	local sound = make(character, "ChargeLoop", def)
	if sound == nil then
		return
	end
	sound.Name = LOOP_NAME
	sound.Looped = true
	local watchers: { RBXScriptConnection } = {}
	loops[character] = { sound = sound, watchers = watchers }
	table.insert(
		watchers,
		character:GetAttributeChangedSignal("CombatState"):Connect(function()
			if isDead(character) then
				stopLoop(character)
			end
		end)
	)
	table.insert(
		watchers,
		character.Destroying:Once(function()
			stopLoop(character)
		end)
	)
	sound:Play()
end

-- Play the profile's sound `key` from `character` (for a moment no event marks: Imbue's AwakenExpire).
function Sounds.play(character: Model, key: string)
	local def: Style.SoundDef? = profile.sounds[key]
	if def and not isDead(character) then
		playOnce(character, key, def)
	end
end

function Sounds.onEvent(event: Presentation.Event)
	local who = event.who
	local character = if who then Fighters.characterOf(who) else nil
	if character == nil then
		return
	end
	local loop = StyleCues.loop(event)
	if loop == "stop" then
		stopLoop(character) -- also for a fighter that just fell: the loop must end
	end
	if isDead(character) then
		return
	end
	if loop == "start" then
		startLoop(character)
	end
	local key, def = StyleCues.sound(profile, event, awakenedNow(character))
	if key and def then
		playOnce(character, key, def)
	end
end

function Sounds.stop()
	local characters: { Model } = {}
	for character in loops do
		table.insert(characters, character)
	end
	for _, character in characters do
		stopLoop(character)
	end
	local playing: { Sound } = {}
	for sound in oneShots do
		table.insert(playing, sound)
	end
	for _, sound in playing do
		sound:Destroy()
	end
end

return Sounds
