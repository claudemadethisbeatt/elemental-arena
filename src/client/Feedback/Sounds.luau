--!strict
--[[
	The sounds of a fighting style (Config/Style): plays the profile's sound for each CombatHappened event, on the
	fighter it happened to, when Shared/StyleCues says an event calls for one. Presentation only: it never sends
	anything and never changes an outcome.

	Every sound here is made by Audio/SfxController, under its limits: one moment of a fighter is one voice, and the hum of a
	charge (ChargeLoop) is one held sound. A definition names the cue it plays (SoundDef.cue), where the reported sound
	pools live; a recording of its own (SoundDef.id) takes the cue's place and keeps its rules. Every fighter in view is
	heard, not only the local player: sound is not replicated by the Animator. The hum is started by ChargeStart and ended
	by ChargeEnd, by the fighter doing anything but charging (a blow that broke it, defeat), by the character going away and
	by stop(), so it can never be left playing.

	A cue the local fighter's own HUD already played when the button was pressed (`predicted`) is heard here only from the
	other fighters. A moment without a cue plays nothing here (it is heard from elsewhere, or from nowhere yet):
	Config/AssetSlots lists them all.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local FeedbackLook = require(ReplicatedStorage.Shared.FeedbackLook)
local Ms = require(ReplicatedStorage.Shared.Ms)
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local Style = require(ReplicatedStorage.Shared.Config.Style)
local StyleCues = require(ReplicatedStorage.Shared.StyleCues)

local ClassVoice = require(script.Parent.Parent.Audio.ClassVoice)
local Fighters = require(script.Parent.Fighters)
local Gathering = require(script.Parent.Parent.Gathering)
local OwnerLook = require(script.Parent.Parent.Vfx.OwnerLook)
local SfxController = require(script.Parent.Parent.Audio.SfxController)

local LOOP_OUT_MS = 90 -- a hum that is cut off fades this fast, so that it does not click
local HUM_VOLUME, HUM_PITCH = 0.5, 0.8 -- how it begins, against its cue; it climbs from there

-- shortcut: one style for every fighter (Style.profile), until fighters say which style they use.
local profile = Style.profile

type Loop = { hum: SfxController.Loop, watchers: { RBXScriptConnection } }

local Sounds = {}

local loops: { [Model]: Loop } = {}
local climbing: RBXScriptConnection? = nil

local function isDead(character: Model): boolean
	return character:GetAttribute("CombatState") == "Dead"
end

local function awakenedNow(character: Model): boolean
	return FeedbackLook.statusOn(
		character:GetAttribute(Presentation.awakeningUntilAttribute()),
		Workspace:GetServerTimeNow()
	)
end

local function playOnce(character: Model, def: Style.SoundDef)
	if def.cue ~= nil and not (def.predicted and character == Players.LocalPlayer.Character) then
		-- in the voice of whoever makes it (Audio/ClassVoice)
		local cue = OwnerLook.of(character).cue(def.cue)
		SfxController.at(character, def.limb, cue, { id = def.id })
	end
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
	if next(loops) == nil and climbing then
		climbing:Disconnect()
		climbing = nil
	end
	loop.hum.stop(Ms.seconds(LOOP_OUT_MS))
end

-- Every hum climbs with what its charge has gathered, and arrives with it (Vfx/ChargeFx quickens by the same measure).
local function climb()
	for character, loop in loops do
		local high = 1 - math.cos(Gathering.heat(character) * math.pi / 2)
		loop.hum.tune(1 + high, 1 + 0.7 * high)
	end
end

local function startLoop(character: Model)
	local def: Style.SoundDef? = profile.sounds.ChargeLoop
	if def == nil or def.cue == nil or loops[character] then
		return -- at most one per fighter
	end
	local hum = SfxController.loop(
		character,
		def.limb,
		def.cue,
		{ volume = HUM_VOLUME, pitch = HUM_PITCH, id = def.id }
	)
	if hum == nil then
		return
	end
	-- the state may arrive after the event, so what ends the hum is leaving it, not being without it
	local charging = character:GetAttribute("CombatState") == "Charging"
	local watchers: { RBXScriptConnection } = {
		character:GetAttributeChangedSignal("CombatState"):Connect(function()
			local now = character:GetAttribute("CombatState") == "Charging"
			if isDead(character) or (charging and not now) then
				stopLoop(character)
			end
			charging = now
		end),
		character.AncestryChanged:Connect(function()
			if not character:IsDescendantOf(game) then
				stopLoop(character)
			end
		end),
	}
	loops[character] = { hum = hum, watchers = watchers }
	if climbing == nil then
		climbing = RunService.Heartbeat:Connect(climb)
	end
end

-- Play the profile's sound `key` from `character` (for a moment no event marks: Imbue's AwakenExpire).
function Sounds.play(character: Model, key: string)
	local def: Style.SoundDef? = profile.sounds[key]
	if def and not isDead(character) then
		playOnce(character, def)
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
	if event.kind == "Interrupted" then
		-- the breath of a cast that never came
		local look = OwnerLook.of(character)
		for _, cue in ClassVoice.CASTS do
			SfxController.stopChannel(look.cue(cue), character)
		end
	end
	if isDead(character) then
		return
	end
	if loop == "start" then
		startLoop(character)
	end
	local key, def = StyleCues.sound(profile, event, awakenedNow(character))
	if key and def then
		playOnce(character, def)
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
end

return Sounds
