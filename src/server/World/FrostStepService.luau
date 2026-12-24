--!strict
--[[
	The Rime Warden's walk over Mirrormere (Shared/World/FrostRules). One unseen sheet lies on the lake in a collision group
	that nothing touches but the bodies this service puts in the other: the server alone says whom the ice holds, and a
	client that says otherwise sinks like everybody else. Nothing is made or moved while they walk, no speed is written, and
	what one sees of the frost is each client's own (client World/FrostPads).

	A ray or a box asked in the usual group does not find the sheet. Who asks on behalf of a body asks in that body's
	(FighterSensor).
]]

local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatLock = require(ReplicatedStorage.Shared.CombatLock)
local FrostRules = require(ReplicatedStorage.Shared.World.FrostRules)

local FrostStepService = {}

FrostStepService.SHEET, FrostStepService.WALKER = "FrostSheet", "FrostWalker"
local USUAL = "Default"
local THICK = 0.6

local origin = Vector3.zero
local walking: { [Model]: boolean } = {}

-- `from` is the group a part has to be in to be moved: one that Ragdoll or anybody else has taken stays theirs.
local function regroup(character: Model, from: string, to: string)
	for _, part in character:GetChildren() do
		if part:IsA("BasePart") and part.CollisionGroup == from then
			part.CollisionGroup = to
		end
	end
end

function FrostStepService.release(character: Model)
	if walking[character] then
		walking[character] = nil
		if character.Parent == nil then
			return -- the body is gone, and its groups with it
		end
		regroup(character, FrostStepService.WALKER, USUAL)
		character:SetAttribute(FrostRules.ATTRIBUTE, nil)
	end
end

-- One look at a living fighter.
function FrostStepService.step(player: Player, character: Model, humanoid: Humanoid, root: BasePart)
	local own = root.Position - origin
	local class = player:GetAttribute("ClassId")
	local on = walking[character] == true
	local holds = FrostRules.holds({
		classId = if type(class) == "string" then class else nil,
		x = own.X,
		z = own.Z,
		feet = own.Y - humanoid.HipHeight - root.Size.Y / 2,
		on = on,
	}, CombatLock.read(character, humanoid.Health > 0, workspace:GetServerTimeNow()))
	if holds and not on then
		walking[character] = true
		regroup(character, USUAL, FrostStepService.WALKER)
		character:SetAttribute(FrostRules.ATTRIBUTE, true)
	elseif on and not holds then
		FrostStepService.release(character)
	end
end

function FrostStepService.count(): number
	local n = 0
	for _ in walking do
		n += 1
	end
	return n
end

-- `others`: the collision groups there are beside the usual one, which must not meet the sheet either.
function FrostStepService.start(world: Instance, others: { string })
	local at = world:GetAttribute("Origin")
	origin = if typeof(at) == "Vector3" then at else Vector3.zero
	local sheet, walker = FrostStepService.SHEET, FrostStepService.WALKER
	PhysicsService:RegisterCollisionGroup(sheet)
	PhysicsService:RegisterCollisionGroup(walker)
	PhysicsService:CollisionGroupSetCollidable(sheet, USUAL, false)
	for _, name in others do
		PhysicsService:CollisionGroupSetCollidable(sheet, name, false)
	end
	local part = Instance.new("Part")
	part.Name = sheet
	part.Shape = Enum.PartType.Cylinder
	part.Anchored, part.CanTouch, part.CastShadow, part.Transparency = true, false, false, 1
	part.CollisionGroup = sheet
	part.Size = Vector3.new(THICK, FrostRules.RADIUS * 2, FrostRules.RADIUS * 2)
	part.CFrame = CFrame.new(
		origin + Vector3.new(FrostRules.X, FrostRules.TOP - THICK / 2, FrostRules.Z)
	) * CFrame.Angles(0, 0, math.pi / 2)
	part.Material = Enum.Material.Glass -- what a step on it sounds like; ice itself would let them slide
	part.Parent = world
end

return FrostStepService
