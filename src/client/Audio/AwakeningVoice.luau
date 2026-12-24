--!strict
--[[
	What an Awakening sounds like from the key press to its end, for everybody. The player's own begins on the press: the
	server's word is a round trip away and the ear notices. Another fighter's begins with their show
	(Vfx/UltPresentation).

	Both of its moments, the onset and the release (Audio/AwakeningScore), hold one and the same slot of their fighter's
	(Audio/SfxController), so the release takes over from the onset and there is never more than one score to a fighter.
	It is ended early, not left to run out, when the server does not answer, when the cast is broken, and when the
	fighter falls, stops being Awakened or leaves.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClassVoice = require("./ClassVoice")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local SfxController = require("./SfxController")

local AwakeningVoice = {}

local ONCE_MS = 4000 -- one Awakening sounds once within this long
local ANSWER_MS = 1500 -- how long the server may take to say yes: its cast (Config/Awakening) and the way there and back
local END_MS = 150 -- how long an Awakening that is cut short takes to go quiet

local CHANNEL = "awakening"

type Turn = {
	token: number, -- one more each time it begins or ends: an answer that is waited for belongs to one of them
	begunAt: number,
	confirmed: boolean,
	watching: { RBXScriptConnection },
}
local turns: { [Model]: Turn } = {}

-- Ends it now, wherever it is.
function AwakeningVoice.stop(character: Model)
	local turn = turns[character]
	if turn then
		turn.token += 1
		turn.begunAt = -math.huge
		turn.confirmed = false
	end
	SfxController.stopChannel(CHANNEL, character, Ms.seconds(END_MS))
end

-- Whether this fighter's is to be heard now.
function AwakeningVoice.sounding(character: Model): boolean
	return SfxController.holds(CHANNEL, character)
end

local function turnOf(character: Model): Turn
	local known = turns[character]
	if known then
		return known
	end
	local turn: Turn = { token = 0, begunAt = -math.huge, confirmed = false, watching = {} }
	turns[character] = turn
	local untilName = Presentation.awakeningUntilAttribute()
	turn.watching = {
		character:GetAttributeChangedSignal("CombatState"):Connect(function()
			local state = character:GetAttribute("CombatState")
			if state == "Dead" or (state == "Stunned" and not turn.confirmed) then
				AwakeningVoice.stop(character)
			end
		end),
		character:GetAttributeChangedSignal(untilName):Connect(function()
			local untilTime = character:GetAttribute(untilName)
			if type(untilTime) ~= "number" or untilTime <= workspace:GetServerTimeNow() then
				AwakeningVoice.stop(character)
			end
		end),
		character.AncestryChanged:Connect(function()
			if character:IsDescendantOf(game) then
				return
			end
			turns[character] = nil
			for _, connection in turn.watching do
				connection:Disconnect()
			end
		end),
	}
	return turn
end

local function cueOf(character: Model): string
	local player = Players:GetPlayerFromCharacter(character)
	local classId = if player
		then player:GetAttribute("ClassId")
		else character:GetAttribute("ClassId")
	return ClassVoice.of(if type(classId) == "string" then classId else nil, "AwakeningActivate")
end

local function begin(character: Model, turn: Turn): boolean
	local now = os.clock()
	if now - turn.begunAt < Ms.seconds(ONCE_MS) then
		return false
	end
	if not SfxController.at(character, "Chest", cueOf(character), { channel = CHANNEL }) then
		return false -- it was not heard, so it has not begun
	end
	turn.token += 1
	turn.begunAt = now
	return true
end

-- The key was pressed and nothing here speaks against it.
function AwakeningVoice.press(character: Model)
	if not character:IsDescendantOf(game) then
		return
	end
	local turn = turnOf(character)
	turn.confirmed = false
	if begin(character, turn) then
		local mine = turn.token
		task.delay(Ms.seconds(ANSWER_MS), function()
			if turn.token == mine and not turn.confirmed then
				AwakeningVoice.stop(character)
			end
		end)
	end
end

-- The Awakening is on.
function AwakeningVoice.on(character: Model)
	if not character:IsDescendantOf(game) then
		return
	end
	local turn = turnOf(character)
	turn.confirmed = true
	begin(character, turn)
end

-- The power lets go at `ground`: `cue` takes over from the onset. Not for a caster who has left while it gathered.
function AwakeningVoice.release(caster: Model?, cue: string, ground: Vector3)
	if caster and not caster:IsDescendantOf(game) then
		return
	end
	SfxController.playAtPosition(
		cue,
		ground,
		{ owner = caster, channel = if caster then CHANNEL else nil }
	)
end

return AwakeningVoice
