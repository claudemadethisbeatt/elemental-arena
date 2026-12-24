--!strict
--[[
	Gestures: the signature emotes, the way into the ring and the pose after a win. The server raises EmoteSeq on the body
	(Server/HubService) or names a duel's phase; every client then plays the clip on that fighter, with what goes with it
	(Duel/EmoteActs).

	Nobody is ever caught in one. The first thing its fighter does ends it in that same frame, on every screen: a step, a
	jump, a strike, a guard, a blow taken; and the bell of a duel ends them all. The clip blends out from exactly where it
	was, and its sounds and drawings still to come do not come. Nothing about it is told to the server or waited for.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CharacterWatch = require("../Vfx/CharacterWatch")
local ClassFx = require("../Vfx/ClassFx")
local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local EmoteActs = require("./EmoteActs")
local FxTint = require("../Vfx/FxTint")
local InfernoMoves = require("../Vfx/InfernoMoves")
local OwnerLook = require("../Vfx/OwnerLook")
local ProceduralAnimator = require("../Animation/ProceduralAnimator")
local RemoteAnimator = require("../Animation/RemoteAnimator")
local RemotePoser = require("../Animation/RemotePoser")
local Requests = require("../Requests")
local SfxController = require("../Audio/SfxController")

type Show = {
	clip: string,
	posed: any, -- of somebody else's body: the clip as it was put on
	act: EmoteActs.Act?,
	root: BasePart,
	humanoid: Humanoid?,
	own: boolean,
	held: boolean, -- the server holds the body still meanwhile: what its player presses is no step
	beganAt: number,
	endsAt: number,
	sounds: number, -- how many have been played
	drawings: number,
}

local EmoteFx = {}

local CHANNEL = "Emote" -- of each body: a gesture's sounds end with it
local STEP = 0.05 -- of the stick: less is a finger resting on it
local MOVING = 2.5 -- studs a second
local NEAR = 110 -- studs from the camera: beyond, a gesture is only its clip

local shows: { [Model]: Show } = {}
local stepping: RBXScriptConnection? = nil
local listeners: { (character: Model, id: string) -> () } = {}

function EmoteFx.onEmote(listener: (character: Model, id: string) -> ())
	table.insert(listeners, listener)
end

function EmoteFx.ask(id: string)
	Requests.fire("HubRequest", { action = "Emote", id = id })
end

-- Is the body still in this gesture, or has a blow, a strike, a guard already taken it over? That must not be cut short.
local function holds(character: Model, show: Show): boolean
	if show.own then
		return ProceduralAnimator.requested() == show.clip
	end
	return RemotePoser.current(character) == show.posed
end

-- Has its fighter begun to do something else?
local function left(character: Model, show: Show): boolean
	local state = character:GetAttribute("CombatState")
	if (state ~= nil and state ~= "Idle") or character:GetAttribute("RagdollSeq") ~= nil then
		return true
	end
	local velocity = show.root.AssemblyLinearVelocity
	if (velocity * Vector3.new(1, 0, 1)).Magnitude > MOVING or math.abs(velocity.Y) > 8 then
		return true
	end
	-- one's own is known before the body has moved at all
	local humanoid = show.humanoid
	return show.own
		and not show.held
		and humanoid ~= nil
		and humanoid.MoveDirection.Magnitude > STEP
end

local function finish(character: Model, cut: boolean)
	local show = shows[character]
	if not show then
		return
	end
	shows[character] = nil
	if cut then
		SfxController.stopChannel(CHANNEL, character)
		if show.own and holds(character, show) then
			ProceduralAnimator.stopClip(show.clip)
		elseif holds(character, show) then
			RemotePoser.stop(character)
		end
	end
	if next(shows) == nil and stepping then
		stepping:Disconnect()
		stepping = nil
	end
end

local function beat(character: Model, show: Show, since: number)
	local act = show.act
	if not act then
		return
	end
	while show.sounds < #act.sounds and since >= act.sounds[show.sounds + 1].at do
		show.sounds += 1
		local sound = act.sounds[show.sounds]
		SfxController.at(
			character,
			sound.limb,
			OwnerLook.of(character).cue(sound.cue),
			{ volume = sound.volume, pitch = sound.pitch, channel = CHANNEL }
		)
	end
	while show.drawings < #act.drawings and since >= act.drawings[show.drawings + 1].at do
		show.drawings += 1
		act.drawings[show.drawings].draw({
			character = character,
			root = show.root,
			tint = FxTint.forCharacter(character),
		})
	end
end

local function step()
	local now = os.clock()
	for character, show in shows do
		local gone = not character.Parent or not show.root:IsDescendantOf(workspace)
		if gone or now >= show.endsAt then
			finish(character, false)
		elseif not holds(character, show) or left(character, show) then
			finish(character, true)
		else
			beat(character, show, now - show.beganAt)
		end
	end
end

-- Play `clip` on this fighter now, with its sounds and drawings, until it ends or its fighter does something else. `held`: at
-- a turn of a duel, when the server lets nobody walk. Returns whether it began.
function EmoteFx.perform(character: Model, clip: string, held: boolean?): boolean
	local root = character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) or character:GetAttribute("RagdollSeq") ~= nil then
		return false
	end
	finish(character, true)
	local own = character == Players.LocalPlayer.Character
	local seconds: number?
	if own then
		if not ProceduralAnimator.play(clip) then
			return false
		end
		seconds = ProceduralAnimator.getClipDuration(clip)
	else
		seconds = RemoteAnimator.play(character, clip)
	end
	if seconds == nil then
		return false
	end
	local camera = workspace.CurrentCamera
	local close = own or camera ~= nil and (camera.CFrame.Position - root.Position).Magnitude < NEAR
	local now = os.clock()
	shows[character] = {
		clip = clip,
		posed = if own then nil else RemotePoser.current(character),
		act = if close then EmoteActs[clip] else nil,
		root = root,
		humanoid = character:FindFirstChildOfClass("Humanoid"),
		own = own,
		held = held == true,
		beganAt = now,
		endsAt = now + seconds,
		sounds = 0,
		drawings = 0,
	}
	if stepping == nil then
		stepping = RunService.Heartbeat:Connect(step)
	end
	return true
end

-- What this fighter has chosen of `kind`: the way they enter or win. The clip, or nil when there is nothing to play.
function EmoteFx.chosen(character: Model, kind: "victory" | "entrance"): string?
	local player = Players:GetPlayerFromCharacter(character)
	local id = if player
		then player:GetAttribute(if kind == "victory" then "Victory" else "Entrance")
		else nil
	local item = if type(id) == "string" then Cosmetics.item(kind, id) else nil
	return if item then item.clip elseif kind == "victory" then "Victory" else nil
end

local function play(character: Model)
	local id = character:GetAttribute("Emote")
	local item = if type(id) == "string" then Cosmetics.item("emote", id) else nil
	if not (item and item.clip) or not EmoteFx.perform(character, item.clip) then
		return
	end
	if id == "ignite" or id == "roar" then
		if not ClassFx.has(character) then
			InfernoMoves.emote(character, id :: string)
		else
			ClassFx.swing(character, if id == "roar" then 4 else 1)
		end
	end
	for _, listener in listeners do
		listener(character, id :: string)
	end
end

-- Is this fighter in the middle of a gesture?
function EmoteFx.isOn(character: Model): boolean
	return shows[character] ~= nil
end

-- End any gesture now, everywhere on this screen.
function EmoteFx.cancelAll()
	for character in table.clone(shows) do
		finish(character, true)
	end
end

function EmoteFx.start()
	CharacterWatch.start(function(_, character)
		character:GetAttributeChangedSignal("EmoteSeq"):Connect(function()
			play(character)
		end)
	end)
end

return EmoteFx
