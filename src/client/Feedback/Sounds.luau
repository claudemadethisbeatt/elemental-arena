--!strict
--[[
	The sounds of a fighting style (Config/Style): plays the profile's sound for each CombatHappened event, on the
	fighter it happened to, when Shared/StyleCues says an event calls for one. Presentation only: it never sends
	anything and never changes an outcome.

	A sound is an `EA_Sound` Instance on the fighter's own body point (Feedback/Rig), so it is heard from where it
	happens. Every fighter in view is heard, not only the local player: sound is not replicated by the Animator.
	A one-shot is removed when it ends, with a Debris fallback in case it never does. The charge's loop
	(ChargeLoop) is one Looped sound per fighter, started by ChargeStart and ended by ChargeEnd, by the fighter doing
	anything but charging (a blow that broke it, defeat), by the character going away and by stop(), so it can never be
	left playing.

	A sound with no id of its own (all of them until a human uploads and reports one) plays the Audio/SfxConfig cue
	its definition names (SoundDef.cue): that is where the reported sound pools live, so there is one sound
	owner, not two. A cue the local fighter's own HUD already played when the button was pressed (`predicted`) is
	heard here only from the other fighters. A moment with neither plays nothing here (it is heard from elsewhere, or
	from nowhere yet): Config/AssetSlots lists them all.
]]

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local FeedbackLook = require(ReplicatedStorage.Shared.FeedbackLook)
local Ms = require(ReplicatedStorage.Shared.Ms)
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local Style = require(ReplicatedStorage.Shared.Config.Style)
local StyleCues = require(ReplicatedStorage.Shared.StyleCues)

local ClassVoice = require(script.Parent.Parent.Audio.ClassVoice)
local Fighters = require(script.Parent.Fighters)
local Gathering = require(script.Parent.Parent.Gathering)
local Mixer = require(script.Parent.Parent.Audio.Mixer)
local OwnerLook = require(script.Parent.Parent.Vfx.OwnerLook)
local Rig = require(script.Parent.Rig)
local SfxController = require(script.Parent.Parent.Audio.SfxController)

local NAME = "EA_Sound"
local LOOP_NAME = "EA_Sound_Loop"
local FALLBACK_SECONDS = 10 -- a one-shot that never reports Ended is removed after this

-- shortcut: one style for every fighter (Style.profile), until fighters say which style they use.
local profile = Style.profile

-- A hum, and how loud and high it began.
type Loop = { sound: Sound, volume: number, speed: number, watchers: { RBXScriptConnection } }
local LOOP_OUT_MS = 90 -- a hum that is cut off fades this fast, so that it does not click

local Sounds = {}

local loops: { [Model]: Loop } = {}
local climbing: RBXScriptConnection? = nil
local oneShots: { [Sound]: true } = {}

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
local function make(character: Model, def: Style.SoundDef): Sound?
	-- a held sound with no id of its own loops the cue it names, like the beds do
	local id, pitch, volume = def.id, 1, def.volume
	if id == nil and def.cue ~= nil then
		local reported, pitchScale, volumeScale = SfxController.resolve(def.cue)
		id, pitch, volume =
			if reported ~= "" then reported else nil, pitchScale, volume * volumeScale
	end
	if id == nil then
		return nil
	end
	local point = Rig.point(character, def.limb)
	if point == nil then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.Name = NAME
	sound.SoundId = id
	sound.PlaybackSpeed = pitch
	sound.Volume = volume
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 8
	sound.RollOffMaxDistance = 70
	sound.SoundGroup = Mixer.group(
		if character == Players.LocalPlayer.Character then "CharacterLocal" else "CharacterRemote"
	)
	sound.Parent = point
	return sound
end

local function playOnce(character: Model, def: Style.SoundDef)
	if def.id == nil and def.cue ~= nil then
		local point = Rig.point(character, def.limb)
		if point and not (def.predicted and character == Players.LocalPlayer.Character) then
			-- in the voice of whoever makes it (Audio/ClassVoice)
			SfxController.at(character, def.limb, OwnerLook.of(character).cue(def.cue))
		end
		return
	end
	local sound = make(character, def)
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
	if next(loops) == nil and climbing then
		climbing:Disconnect()
		climbing = nil
	end
	local sound = loop.sound
	TweenService:Create(sound, TweenInfo.new(Ms.seconds(LOOP_OUT_MS)), { Volume = 0 }):Play()
	task.delay(Ms.seconds(LOOP_OUT_MS), function()
		sound:Destroy()
	end)
end

-- Every hum climbs with what its charge has gathered, and arrives with it (Vfx/ChargeFx quickens by the same measure).
local function climb()
	for character, loop in loops do
		local high = 1 - math.cos(Gathering.heat(character) * math.pi / 2)
		loop.sound.Volume = loop.volume * (1 + high)
		loop.sound.PlaybackSpeed = loop.speed * (1 + 0.7 * high)
	end
end

local function startLoop(character: Model)
	local def: Style.SoundDef? = profile.sounds.ChargeLoop
	if def == nil or loops[character] then
		return -- at most one per fighter
	end
	local sound = make(character, def)
	if sound == nil then
		return
	end
	sound.Name = LOOP_NAME
	sound.Looped = true
	sound.Volume *= 0.5
	sound.PlaybackSpeed *= 0.8
	sound:Play()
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
	loops[character] = {
		sound = sound,
		volume = sound.Volume,
		speed = sound.PlaybackSpeed,
		watchers = watchers,
	}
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
	local playing: { Sound } = {}
	for sound in oneShots do
		table.insert(playing, sound)
	end
	for _, sound in playing do
		sound:Destroy()
	end
end

return Sounds
