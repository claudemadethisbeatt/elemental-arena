--!strict
--[[
	The game's buses, each a SoundGroup with its slider's volume:

	  Master
	    SFX                 CharacterLocal, CharacterRemote, CharacterDistant, CombatImpacts, Footsteps, World
	    UI
	    WorldAmbient        the wind, the rain, the cavern
	    Music

	Two things move them (Audio/MixerModel). A duck: the beds step back and lose their top end while a heavy exchange or an
	Awakening is going on. And a focus: while this fighter is awakened or badly hurt, the world and whoever is far off go
	further back and duller, so that one's own steps, blows and warnings stand clear. Both come back slowly.

	Every sound this client makes goes through one of them (Audio/SfxController asks `group`).

	Studio's mixer window shows the same tree.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local MixerModel = require("./MixerModel")
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local Timings = require(ReplicatedStorage.Shared.Config.Timings)

local BUSES = { "SFX", "UI", "WorldAmbient", "Music" }
local INSIDE_SFX = {
	"CharacterLocal",
	"CharacterRemote",
	"CharacterDistant",
	"CombatImpacts",
	"Footsteps",
	"World",
}
local BEDS = { "WorldAmbient", "Music" }
-- what a focus takes back: a share of its volume, and how much of its top end
local FOCUSED: { [string]: { quiet: number, dull: number } } = {
	WorldAmbient = { quiet = 0.45, dull = 12 },
	Music = { quiet = 0.2, dull = 5 },
	World = { quiet = 0.35, dull = 9 },
	CharacterDistant = { quiet = 0.5, dull = 12 },
	CharacterRemote = { quiet = 0.12, dull = 2 },
}

local Mixer = {}

local groups: { [string]: SoundGroup } = {}
local filters: { [string]: EqualizerSoundEffect } = {}
local levels: { [string]: number } = { Master = 1, SFX = 1, UI = 1, WorldAmbient = 1, Music = 1 }
local heat, duck, focus = 0, 0, 0
local bracedUntil = 0
local BRACE = 0.6 -- of a full duck
local stepping: RBXScriptConnection? = nil

local function build()
	local master = Instance.new("SoundGroup")
	master.Name = "Master"
	master.Volume = levels.Master
	master.Parent = SoundService
	groups.Master = master
	for _, name in BUSES do
		local group = Instance.new("SoundGroup")
		group.Name = name
		group.Volume = levels[name]
		group.Parent = master
		groups[name] = group
	end
	for _, name in INSIDE_SFX do
		local group = Instance.new("SoundGroup")
		group.Name = name
		group.Volume = 1
		group.Parent = groups.SFX
		groups[name] = group
	end
	for name in FOCUSED do
		-- an equaliser with its top turned down is the engine's plain low-pass
		local filter = Instance.new("EqualizerSoundEffect")
		filter.Name = "Muffle"
		filter.HighGain = 0
		filter.MidGain = 0
		filter.LowGain = 0
		filter.Parent = groups[name]
		filters[name] = filter
	end
end

-- The group a sound of this bus belongs in.
function Mixer.group(bus: string): SoundGroup
	if not next(groups) then
		build()
	end
	return groups[bus] or groups.SFX
end

-- The sliders of the settings panel, 0 to 100.
function Mixer.setSliders(sliders: MixerModel.Sliders)
	if not next(groups) then
		build()
	end
	levels = MixerModel.buses(sliders)
	groups.Master.Volume = levels.Master
	for _, name in BUSES do
		groups[name].Volume = levels[name]
	end
end

local function awakenedNow(): boolean
	local character = Players.LocalPlayer.Character
	if not character then
		return false
	end
	local untilTime = character:GetAttribute(Presentation.awakeningUntilAttribute())
	return character:GetAttribute("UltDomainActive") == true
		or (type(untilTime) == "number" and untilTime > workspace:GetServerTimeNow())
end

-- Is this fighter close to falling?
local function hurtNow(): boolean
	local character = Players.LocalPlayer.Character
	local health = character and character:GetAttribute("CombatHealth")
	local most = character and character:GetAttribute("CombatMaxHealth")
	return type(health) == "number" and type(most) == "number" and MixerModel.isLow(health, most)
end

local function step(dt: number)
	heat = MixerModel.cool(heat, dt, Timings.comboWindowMs)
	local before, focused = duck, focus
	local awakened = awakenedNow()
	focus = MixerModel.duck(
		focus,
		if awakened or hurtNow() then 1 else 0,
		dt,
		Timings.focusInMs,
		Timings.focusOutMs
	)
	local wanted = MixerModel.wanted(heat, awakened)
	if os.clock() < bracedUntil then
		wanted = math.max(wanted, BRACE)
	end
	duck = MixerModel.duck(duck, wanted, dt, Timings.duckAttackMs, Timings.duckReleaseMs)
	if duck == before and focus == focused then
		return
	end
	-- the top end goes with the octaves the cutoff would have closed
	local closed = math.log(MixerModel.MUFFLE_HZ.open / MixerModel.cutoff(duck), 2)
	for name, back in FOCUSED do
		local bed = table.find(BEDS, name) ~= nil
		local shut = if bed then closed else 0
		groups[name].Volume = (levels[name] or 1)
			* (if bed then MixerModel.bedVolume(duck) else 1)
			* (1 - back.quiet * focus)
		filters[name].HighGain = -6 * shut - back.dull * focus
		filters[name].MidGain = -2 * shut - back.dull / 4 * focus
	end
end

-- The router's Hit events: an exchange the local fighter is part of heats the mix.
function Mixer.onEvent(event: Presentation.Event)
	local me = Players.LocalPlayer.UserId
	if event.kind == "Hit" and (event.who == me or event.by == me) then
		heat = MixerModel.heat(heat, (event.amount or 0) >= 9 or event.guard ~= nil)
	end
end

-- How hot the exchange around the local fighter is, 0 to 1.
function Mixer.heat(): number
	return heat
end

-- How far the world has stepped back for this fighter, 0 to 1.
function Mixer.focus(): number
	return focus
end

-- Something loud is about to happen: the beds begin to step back now (Audio/PathAudio).
function Mixer.brace(ms: number)
	bracedUntil = math.max(bracedUntil, os.clock() + ms / 1000)
end

function Mixer.start()
	if stepping then
		return
	end
	if not next(groups) then
		build()
	end
	stepping = RunService.Heartbeat:Connect(step)
end

return Mixer
