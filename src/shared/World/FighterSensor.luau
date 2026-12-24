--!strict
--[[
	Looks at a character and fills in an ImpactRules snapshot. Read only: it reads the root's motion, one short
	downward ray, and the combat attributes the game publishes (CombatState, SpawnDropState, UltCastSeq,
	CombatAwakeningUntil). In a place without the combat scripts those are simply absent.
]]

local ImpactRules = require("./ImpactRules")

local FighterSensor = {}

local params: RaycastParams? = nil

-- Made on first use: a shared module may not touch the engine while it is being required.
local function rays(): RaycastParams
	local made = params or RaycastParams.new()
	if params == nil then
		made.FilterType = Enum.RaycastFilterType.Exclude
		made.IgnoreWater = true
		made.RespectCanCollide = true
		params = made
	end
	return made
end

function FighterSensor.parts(character: Model): (Humanoid?, BasePart?)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	return humanoid, if root and root:IsA("BasePart") then root else nil
end

local function text(value: unknown): string?
	return if type(value) == "string" then value else nil
end

local function number(value: unknown): number?
	return if type(value) == "number" then value else nil
end

function FighterSensor.sense(character: Model): ImpactRules.Snapshot?
	local humanoid, root = FighterSensor.parts(character)
	if not (humanoid and root) or humanoid.Health <= 0 then
		return nil
	end
	local look = rays()
	look.FilterDescendantsInstances = { character }
	look.CollisionGroup = root.CollisionGroup -- what holds this body, and not everybody, is ground too
	local reach = humanoid.HipHeight + root.Size.Y / 2 + 1.4
	local ground = workspace:Raycast(root.Position, Vector3.new(0, -reach, 0), look)
	local at, velocity, facing = root.Position, root.AssemblyLinearVelocity, root.CFrame.LookVector
	return {
		x = at.X,
		y = at.Y,
		z = at.Z,
		vx = velocity.X,
		vy = velocity.Y,
		vz = velocity.Z,
		facingX = facing.X,
		facingZ = facing.Z,
		grounded = ground ~= nil,
		combatState = text(character:GetAttribute("CombatState")),
		dropState = text(character:GetAttribute("SpawnDropState")),
		ultSeq = number(character:GetAttribute("UltCastSeq")),
		awakenedUntil = number(character:GetAttribute("CombatAwakeningUntil")),
		serverNow = workspace:GetServerTimeNow(),
	}
end

return FighterSensor
