--!strict
--[[
	Which class a player fights as, and what it wears. The choice is the player's, the answer is here: a class can be
	changed only out of combat, not while Awakened, not in a duel and not again within Timings.classSwitchMs; a thing can
	be worn only if this class has earned it (Shared/Cosmetics). Each class has its own save (Shared/ClassSlot).

	A change in the open is a scene everybody sees (Vfx/SwapFx): SwapPhase "Exit" on the body, the class itself in the
	middle, SwapPhase "Enter", over. For its length the fighter is held, untouchable and able to do nothing: it can neither
	hurt nor be hurt, and since no change is allowed for seconds after the last blow it is no way out of a fight either.

	What everybody then sees is attributes on the Player, written only here and by ProfileService: ClassId, Look, Aura,
	Fall, Burst and Title. A class changes the kit Combat runs (Config/Styles); nothing worn changes a fight.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local Combat = require(script.Parent.Combat)
local CombatLock = require(ReplicatedStorage.Shared.CombatLock)
local Invulnerable = require(script.Parent.Invulnerable)
local Movement = require(script.Parent.Movement)
local Ms = require(ReplicatedStorage.Shared.Ms)
local Network = require(script.Parent.Network)
local ProfileSchema = require(ReplicatedStorage.Shared.ProfileSchema)
local ProfileService = require(script.Parent.ProfileService)
local Timings = require(ReplicatedStorage.Shared.Config.Timings)

local ClassService = {}

local switchedAt: { [Player]: number } = {}
local shown: { [Player]: string } = {}
local changing: { [Player]: boolean } = {}
local blockers: { (Player) -> string? } = {}
local started = false

-- Somebody else's reason why this player may not change class now (a duel); nil for none.
function ClassService.blockWhen(reason: (Player) -> string?)
	table.insert(blockers, reason)
end

local function apply(player: Player, classId: string)
	if shown[player] == classId then
		return
	end
	shown[player] = classId
	player:SetAttribute("ClassId", classId)
	local character = player.Character
	if character then
		character:SetAttribute("ClassId", classId)
	end
	local style = Classes[classId].style
	if style then
		Combat.useStyle(style, player)
	end
end

-- Why this player may not change class now, in words for them, or nil when they may.
function ClassService.reason(player: Player): string?
	if changing[player] then
		return "Already changing"
	end
	for _, blocked in blockers do
		local why = blocked(player)
		if why then
			return why
		end
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (character and humanoid) then
		return "You are down"
	end
	local why = CombatLock.reason(
		CombatLock.read(character, humanoid.Health > 0, workspace:GetServerTimeNow())
	)
	if why then
		return why
	end
	if os.clock() - (switchedAt[player] or -math.huge) < Ms.seconds(Timings.classSwitchMs) then
		return "Not again so soon"
	end
	return nil
end

-- Is there a body in the open for a scene to be about? Not behind the menu, not in the air, not in anybody's hold.
local function standing(player: Player): (Model?, Humanoid?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local drop = character and character:GetAttribute("SpawnDropState")
	if
		character
		and humanoid
		and humanoid.Health > 0
		and (drop == nil or drop == "Landed")
		and not Invulnerable.isOn(character)
	then
		return character, humanoid
	end
	return nil, nil
end

local function scene(player: Player, character: Model, humanoid: Humanoid, classId: string)
	local exit, enter = Ms.seconds(Timings.swapExitMs), Ms.seconds(Timings.swapEnterMs)
	changing[player] = true
	Combat.breakOff(player.UserId)
	Movement.stop(character, true)
	Invulnerable.set(character, exit + enter)
	Invulnerable.holdStill(humanoid, exit + enter)
	character:SetAttribute("SwapFrom", ProfileService.classOf(player))
	character:SetAttribute("SwapTo", classId)
	character:SetAttribute("SwapPhase", "Exit")
	task.delay(exit, function()
		if player.Parent then
			ProfileService.setClass(player, classId) -- whatever became of the body, the choice stands
		end
		if player.Character == character and humanoid.Health > 0 then
			character:SetAttribute("SwapPhase", "Enter")
			task.wait(enter)
		end
		character:SetAttribute("SwapPhase", nil)
		changing[player] = nil
	end)
end

function ClassService.request(player: Player, payload: { classId: string })
	local classId = payload.classId
	if not ProfileSchema.isClass(classId) or not ProfileService.isLoaded(player) then
		return
	end
	-- the very first choice is made in the menu, before there is anything to lock
	if ProfileService.hasChosen(player) then
		if ProfileService.classOf(player) == classId then
			return
		end
		local why = ClassService.reason(player)
		if why then
			Network.send("ClassRefusalHappened", player, { reason = why })
			return
		end
		switchedAt[player] = os.clock()
		local character, humanoid = standing(player)
		if character and humanoid then
			scene(player, character, humanoid, classId)
			return
		end
	end
	switchedAt[player] = os.clock()
	ProfileService.setClass(player, classId)
end

function ClassService.start()
	assert(not started, "ClassService.start was already called")
	started = true
	ProfileService.onChanged(function(player)
		apply(player, ProfileService.classOf(player))
	end)
	Network.handle("ClassRequest", ClassService.request)
	Network.handle("WearRequest", function(player, payload)
		ProfileService.wear(player, payload.kind, payload.id)
	end)
	Players.PlayerRemoving:Connect(function(player)
		switchedAt[player] = nil
		shown[player] = nil
		changing[player] = nil
	end)
end

return ClassService
