--!strict
--[[
	Ground scorch and cracks: a dark burn disc with glowing fissures radiating from an impact. Used for
	heavy hits, MeleeHit4, the ult detonation and the sky-drop slam. Parts only, no textures (no asset
	ids). At most MAX_SETS live; the oldest is removed first, and every set fades and destroys itself.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local MAX_SETS = 8
local LIFETIME = 5

local GroundFx = {}

local folder: Folder? = nil
local sets: { Folder } = {}

local function container(): Folder
	if folder and folder.Parent then
		return folder
	end
	local f = Instance.new("Folder")
	f.Name = "ElementalGroundFx"
	f.Parent = workspace
	folder = f
	return f
end

-- Ground height below a point (ignores players); falls back to a point just below
function GroundFx.groundPoint(position: Vector3): Vector3
	local params = RaycastParams.new()
	local ignore: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	if folder then
		table.insert(ignore, folder)
	end
	params.FilterDescendantsInstances = ignore
	params.FilterType = Enum.RaycastFilterType.Exclude
	local hit = workspace:Raycast(position + Vector3.new(0, 3, 0), Vector3.new(0, -40, 0), params)
	return if hit then hit.Position else position - Vector3.new(0, 3, 0)
end

local function drop(set: Folder)
	local idx = table.find(sets, set)
	if idx then
		table.remove(sets, idx)
	end
	if set.Parent then
		set:Destroy()
	end
end

-- `scale` ~0.6 light hit .. 1.0 finisher .. 2.0 boss slam. `color` is the fissure glow.
function GroundFx.crack(position: Vector3, scale: number, color: Color3?)
	local s = math.clamp(scale, 0.3, 3)
	while #sets >= MAX_SETS do
		drop(sets[1])
	end
	local ground = GroundFx.groundPoint(position)
	local set = Instance.new("Folder")
	set.Name = "CrackSet"
	set.Parent = container()
	table.insert(sets, set)

	local scorch = Instance.new("Part")
	scorch.Name = "Scorch"
	scorch.Anchored, scorch.CanCollide, scorch.CanQuery, scorch.CanTouch, scorch.CastShadow =
		true, false, false, false, false
	scorch.Shape = Enum.PartType.Cylinder
	scorch.Material = Enum.Material.Slate
	scorch.Color = Color3.fromRGB(22, 16, 14)
	scorch.Transparency = 0.25
	scorch.Size = Vector3.new(0.08, 5 * s, 5 * s)
	scorch.CFrame = CFrame.new(ground + Vector3.new(0, 0.06, 0)) * CFrame.Angles(0, 0, math.rad(90))
	scorch.Parent = set

	local glow = color or Color3.fromRGB(255, 120, 30)
	local count = math.floor(5 + 3 * s)
	local seed = math.floor(position.X * 7 + position.Z * 13)
	local fades: { Part } = { scorch }
	for i = 1, count do
		local angle = (i / count) * math.pi * 2 + ((seed + i * 37) % 17) * 0.02
		local length = (2.5 + ((seed + i * 11) % 5)) * s
		local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local mid = ground + dir * (length / 2 + 0.8 * s) + Vector3.new(0, 0.1, 0)
		local crack = Instance.new("Part")
		crack.Name = "Crack"
		crack.Anchored, crack.CanCollide, crack.CanQuery, crack.CanTouch, crack.CastShadow =
			true, false, false, false, false
		crack.Material = Enum.Material.Neon
		crack.Color = glow
		crack.Transparency = 0.15
		crack.Size = Vector3.new(0.22 * s, 0.06, length)
		crack.CFrame = CFrame.lookAt(mid, mid + dir)
		crack.Parent = set
		table.insert(fades, crack)
	end
	-- the glow cools first, the scorch lingers, then everything is destroyed
	for _, part in fades do
		local t = if part.Name == "Scorch" then LIFETIME else LIFETIME * 0.6
		TweenService:Create(
			part,
			TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Transparency = 1 }
		):Play()
	end
	task.delay(LIFETIME + 0.2, function()
		drop(set)
	end)
end

function GroundFx.clearAll()
	for i = #sets, 1, -1 do
		drop(sets[i])
	end
end

return GroundFx
