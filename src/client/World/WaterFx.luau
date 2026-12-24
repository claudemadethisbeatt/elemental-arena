--!strict
-- Ripples and spray where a fighter moves through shallow water or drops into it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FrostRules = require(ReplicatedStorage.Shared.World.FrostRules)
local FxPool = require("./FxPool")
local Ms = require(ReplicatedStorage.Shared.Ms)
local SfxController = require("../Audio/SfxController")

type Wade = { rippleAt: number, inside: boolean }

local WaterFx = {}

local wading: { [Player]: Wade } = {}
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
params.IgnoreWater = false

local FOAM = Color3.fromRGB(214, 244, 246)

local function ripple(at: Vector3, reach: number, ms: number)
	FxPool.ring({
		frame = CFrame.new(at + Vector3.new(0, 0.06, 0)),
		from = 0.6,
		to = reach,
		ms = ms,
		width = 0.32,
		height = 0.08,
		color = FOAM,
		alpha = 0.35,
	})
end

-- The water surface at a body, or nil. Looks from above the head, so it also finds water one is swimming in.
function WaterFx.surface(body: Vector3): Vector3?
	params.FilterDescendantsInstances = { workspace.Terrain }
	local hit = workspace:Raycast(body + Vector3.new(0, 5, 0), Vector3.new(0, -8.6, 0), params)
	return if hit and hit.Material == Enum.Material.Water then hit.Position else nil
end

function WaterFx.step(player: Player, body: Vector3, velocity: Vector3, now: number)
	local wade = wading[player]
	if wade == nil then
		wade = { rippleAt = 0, inside = false }
		wading[player] = wade
	end
	local character = player.Character
	-- one who walks on their own ice (World/FrostPads) is not in the water
	local dry = character ~= nil and character:GetAttribute(FrostRules.ATTRIBUTE) == true
	local surface = if dry then nil else WaterFx.surface(body)
	if surface and not wade.inside then
		local plunge = math.clamp(-velocity.Y / 60, 0, 1.4)
		if plunge > 0.35 then
			FxPool.burst("Splash", surface, 14 + 22 * plunge, FOAM)
			ripple(surface, 6 + 6 * plunge, 900)
			SfxController.playAtPosition("WorldBigSplash", surface, { volume = 0.5 + plunge * 0.5 })
		end
	end
	wade.inside = surface ~= nil
	local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	if surface and speed > 3 and now >= wade.rippleAt then
		local fast = math.clamp(speed / 40, 0.15, 1)
		wade.rippleAt = now + Ms.seconds(300 - 160 * fast)
		ripple(surface, 2.6 + 4 * fast, 700)
		local back = Vector3.new(-velocity.X, speed * 1.2, -velocity.Z)
		FxPool.burst("Splash", surface, 4 + 16 * fast, FOAM, back)
		-- a stroke of a swimmer. A foot that wades is a footstep, and Audio/Footsteps sounds those
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid:GetState() == Enum.HumanoidStateType.Swimming then
			SfxController.playAtPosition(
				"WorldSplash",
				surface,
				{ owner = character, volume = 0.4 + 0.6 * fast }
			)
		end
	end
end

-- A shockwave over water throws up a crown of spray instead of a crater.
function WaterFx.crown(at: Vector3, radius: number)
	FxPool.burst("Splash", at, 44, FOAM)
	ripple(at, radius * 1.2, 1100)
	ripple(at, radius * 0.7, 800)
	SfxController.playAtPosition("WorldBigSplash", at)
end

function WaterFx.forget(player: Player)
	wading[player] = nil
end

return WaterFx
