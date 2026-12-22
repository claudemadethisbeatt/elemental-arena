--!strict
--[[
	Which class a player fights as, and what it wears. The choice is the player's, the answer is here: a class can be
	changed only out of combat, not while Awakened, not in a duel and not again within Timings.classSwitchMs; a thing can
	be worn only if this class has earned it (Shared/Cosmetics). Each class has its own save (Shared/ClassSlot).

	What everybody then sees is attributes on the Player, written only here and by ProfileService: ClassId, Look, Aura,
	Fall, Burst and Title. A class changes the kit Combat runs (Config/Styles); nothing worn changes a fight.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local Combat = require(script.Parent.Combat)
local CombatLock = require(ReplicatedStorage.Shared.CombatLock)
local Ms = require(ReplicatedStorage.Shared.Ms)
local Network = require(script.Parent.Network)
local ProfileSchema = require(ReplicatedStorage.Shared.ProfileSchema)
local ProfileService = require(script.Parent.ProfileService)
local Timings = require(ReplicatedStorage.Shared.Config.Timings)

local ClassService = {}

local switchedAt: { [Player]: number } = {}
local shown: { [Player]: string } = {}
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

function ClassService.request(player: Player, payload: { classId: string })
	local classId = payload.classId
	if not ProfileSchema.isClass(classId) or not ProfileService.isLoaded(player) then
		return
	end
	-- the very first choice is made in the menu, before there is anything to lock
	if ProfileService.hasChosen(player) then
		if ProfileService.classOf(player) == classId or ClassService.reason(player) then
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
	end)
end

return ClassService
