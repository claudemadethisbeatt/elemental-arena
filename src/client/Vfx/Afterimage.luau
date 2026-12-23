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

-- The body slips out of its place and back, like a picture losing its signal: three torn ghosts, a few hundredths of a
-- second each, every limb a little to one side. The Volt Herald's, on a heavy blow and a dash.
function Afterimage.glitch(character: Model, color: Color3, core: Color3)
	local camera = workspace.CurrentCamera
	local side = if camera then camera.CFrame.RightVector else Vector3.xAxis
	local now = os.clock()
	for tear = 0, 2 do
		local shift = (if tear % 2 == 0 then 1 else -1) * (0.35 + math.random() * 0.5)
		for _, child in character:GetChildren() do
			if
				child:IsA("BasePart")
				and child.Name ~= "HumanoidRootPart"
				and child.Transparency < 0.95
				and math.random() < 0.6
				and liveParts(now) < MAX_LIVE_PARTS * Quality.extra()
			then
				FxParts.show({
					shape = "Block",
					color = if math.random() < 0.3 then core else color,
					from = child.CFrame + side * (shift * (0.5 + math.random())),
					size = child.Size * Vector3.new(1.05, 0.55 + math.random() * 0.4, 1.05),
					alpha = 0.45,
					ms = 55 + math.random() * 40,
					waitMs = tear * 50,
					ease = "line",
				})
				table.insert(ends, now + 0.2)
			end
		end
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
