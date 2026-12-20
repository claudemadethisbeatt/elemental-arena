--!strict
--[[
	Studio-only drawing of a hit volume, for testers. Nothing in combat reads it and it creates nothing
	unless a tester sets the Workspace attribute ShowHitboxes to true in a Studio session, so it cannot
	change an outcome. On a live server it never runs.

	Each call draws three thin lines (the left edge, the centre and the right edge of the wedge) that
	remove themselves after a fraction of a second: at most three short-lived parts per hit moment.
]]

local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")

local LIFETIME_SECONDS = 0.3

local HitDebug = {}

local STUDIO = RunService:IsStudio()

local function line(origin: Vector3, direction: Vector3, length: number)
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = Color3.fromRGB(255, 60, 60)
	part.Transparency = 0.3
	part.Size = Vector3.new(0.2, 0.2, length)
	local middle = origin + direction * (length / 2)
	part.CFrame = CFrame.lookAt(middle, middle + direction)
	part.Parent = workspace
	Debris:AddItem(part, LIFETIME_SECONDS)
end

function HitDebug.draw(origin: Vector3, facing: Vector3, range: number, halfAngleDegrees: number)
	if not STUDIO or workspace:GetAttribute("ShowHitboxes") ~= true then
		return
	end
	local flat = Vector3.new(facing.X, 0, facing.Z)
	if flat.Magnitude < 1e-6 then
		return
	end
	flat = flat.Unit
	local spread = math.rad(halfAngleDegrees)
	for _, angle in { -spread, 0, spread } do
		line(origin, CFrame.Angles(0, angle, 0):VectorToWorldSpace(flat), range)
	end
end

return HitDebug
