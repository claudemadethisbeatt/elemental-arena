--!strict
--[[
	Ground scorch and cracks: a few dark slabs thrown over one another, with glowing fissures radiating from an impact. Used for
	heavy hits, MeleeHit4, the ult detonation and the sky-drop slam. Parts only, no textures (no asset
	ids). The graphics preset's number of sets (`cracks`) is made once and used in turn, the oldest first (Vfx/Ring); each
	fades by itself.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Quality = require("../World/Quality")
local Ring = require("./Ring")

local LIFETIME = 5
local MOST_CRACKS = 14
local SLABS = 3
local AWAY = CFrame.new(0, -940, 0)

type Set = { scorch: { Part }, cracks: { Part }, turn: number }

local GroundFx = {}

local folder: Folder? = nil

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

local function piece(name: string, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow =
		true, false, false, false, false
	part.Material = material
	part.Transparency = 1
	part.CFrame = AWAY
	part.Parent = container()
	return part
end

local function rest(set: Set)
	for _, slab in set.scorch do
		slab.CFrame, slab.Transparency = AWAY, 1
	end
	for _, crack in set.cracks do
		crack.CFrame, crack.Transparency = AWAY, 1
	end
end

local sets = Ring.new(function()
	return Quality.preset.cracks
end, function(): Set
	local scorch: { Part } = {}
	for i = 1, SLABS do
		scorch[i] = piece("Scorch", Enum.Material.Slate)
		scorch[i].Color = Color3.fromRGB(22, 16, 14)
	end
	return { scorch = scorch, cracks = {}, turn = 0 }
end, function(set: Set)
	set.turn += 1
	for _, slab in set.scorch do
		slab:Destroy()
	end
	for _, crack in set.cracks do
		crack:Destroy()
	end
end)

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

local function fade(part: Part, seconds: number)
	TweenService:Create(
		part,
		TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ Transparency = 1 }
	):Play()
end

-- `scale` ~0.6 light hit .. 1.0 finisher .. 2.0 boss slam. `color` is the fissure glow.
function GroundFx.crack(position: Vector3, scale: number, color: Color3?)
	local s = math.clamp(scale, 0.3, 3)
	local ground = GroundFx.groundPoint(position)
	local set = sets.take()
	set.turn += 1
	local mine = set.turn
	rest(set)

	for i, slab in set.scorch do
		local long = s * (if i == 1 then 4.4 else 2 + math.random() * 1.6)
		local off = if i == 1 then 0 else s * (1.2 + math.random() * 0.8)
		slab.Transparency = 0.25
		slab.Size = Vector3.new(long * (0.6 + math.random() * 0.3), 0.06, long)
		slab.CFrame = CFrame.new(ground + Vector3.new(0, 0.05 + 0.008 * i, 0))
			* CFrame.Angles(0, math.random() * 6.28, 0)
			* CFrame.new(0, 0, -off)
			* CFrame.Angles(0, math.random() * 6.28, 0)
		fade(slab, LIFETIME)
	end

	local glow = color or Color3.fromRGB(255, 120, 30)
	local count = math.min(MOST_CRACKS, math.floor(5 + 3 * s))
	local seed = math.floor(position.X * 7 + position.Z * 13)
	for i = 1, count do
		local angle = (i / count) * math.pi * 2 + ((seed + i * 37) % 17) * 0.02
		local length = (2.5 + ((seed + i * 11) % 5)) * s
		local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local mid = ground + dir * (length / 2 + 0.8 * s) + Vector3.new(0, 0.1, 0)
		if i > #set.cracks then
			set.cracks[i] = piece("Crack", Enum.Material.Neon)
		end
		local crack = set.cracks[i]
		crack.Color = glow
		crack.Transparency = 0.15
		crack.Size = Vector3.new(0.22 * s, 0.06, length)
		crack.CFrame = CFrame.lookAt(mid, mid + dir)
		fade(crack, LIFETIME * 0.6) -- the glow cools first, the scorch lingers
	end
	task.delay(LIFETIME + 0.2, function()
		if set.turn == mine then
			rest(set)
		end
	end)
end

function GroundFx.clearAll()
	sets.clear()
end

return GroundFx
