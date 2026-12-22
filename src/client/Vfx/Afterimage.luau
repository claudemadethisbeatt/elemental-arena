--!strict
--[[
	Speed-trail ghosts: translucent neon copies of a character's body parts left behind while it moves
	fast (dashes, MeleeHit4 finishers, the sky-drop dive). The copies are the shared ring of parts
	(Vfx/FxParts): none is made or destroyed for a trail. A budget of live ghost parts keeps a crowd of
	dashes from taking every part of the ring, and a trail stops when its time is up or the character goes away.
]]

local FxParts = require("./FxParts")
local Quality = require("../World/Quality")

local MAX_LIVE_PARTS = 80
local GHOST_TRANSPARENCY = 0.55

local Afterimage = {}

local ends: { number } = {} -- when each live ghost part is gone, oldest first
local trails: { [Model]: number } = {} -- character -> trail token

local function liveParts(now: number): number
	for i = #ends, 1, -1 do
		if ends[i] <= now then
			table.remove(ends, i)
		end
	end
	return #ends
end

-- One ghost of the whole body, fading over `lifetime` seconds
function Afterimage.snap(character: Model, color: Color3, lifetime: number?)
	local life = lifetime or 0.35
	local parts: { BasePart } = {}
	for _, child in character:GetChildren() do
		if
			child:IsA("BasePart")
			and child.Name ~= "HumanoidRootPart"
			and child.Transparency < 0.95
		then
			table.insert(parts, child)
		end
	end
	local now = os.clock()
	if liveParts(now) + #parts > MAX_LIVE_PARTS * Quality.extra() then
		return
	end
	for _, source in parts do
		FxParts.show({
			shape = "Block",
			color = color,
			from = source.CFrame,
			size = source.Size,
			grow = source.Size * 0.85,
			alpha = GHOST_TRANSPARENCY,
			ms = life * 1000,
		})
		table.insert(ends, now + life)
	end
end

-- Repeated ghosts every `interval` seconds for `seconds` (a new trail replaces the old one)
function Afterimage.trail(character: Model, color: Color3, seconds: number, interval: number?)
	local token = (trails[character] or 0) + 1
	trails[character] = token
	local step = interval or 0.07
	task.spawn(function()
		local endsAt = os.clock() + seconds
		while trails[character] == token and os.clock() < endsAt and character.Parent do
			Afterimage.snap(character, color, 0.3)
			task.wait(step)
		end
		if trails[character] == token then
			trails[character] = nil
		end
	end)
end

function Afterimage.stop(character: Model)
	trails[character] = nil
end

function Afterimage.clearAll()
	table.clear(trails)
	table.clear(ends)
end

return Afterimage
