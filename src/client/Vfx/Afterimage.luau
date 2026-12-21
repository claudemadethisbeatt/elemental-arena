--!strict
--[[
	Speed-trail ghosts: translucent neon copies of a character's body parts left behind while it moves
	fast (dashes, MeleeHit4 finishers, the sky-drop dive). Pure parts, no assets. A budget of live ghost
	parts keeps it cheap; every ghost fades and is destroyed by its own timer, and a trail stops when its
	time is up or the character goes away.
]]

local TweenService = game:GetService("TweenService")

local MAX_LIVE_PARTS = 80
local GHOST_TRANSPARENCY = 0.55

local Afterimage = {}

local folder: Folder? = nil
local live = 0
local trails: { [Model]: number } = {} -- character -> trail token

local function container(): Folder
	if folder and folder.Parent then
		return folder
	end
	local f = Instance.new("Folder")
	f.Name = "ElementalAfterimages"
	f.Parent = workspace
	folder = f
	return f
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
	if live + #parts > MAX_LIVE_PARTS then
		return
	end
	for _, source in parts do
		local ghost = Instance.new("Part")
		ghost.Name = "Ghost"
		ghost.Anchored, ghost.CanCollide, ghost.CanQuery, ghost.CanTouch, ghost.CastShadow =
			true, false, false, false, false
		ghost.Material = Enum.Material.Neon
		ghost.Color = color
		ghost.Transparency = GHOST_TRANSPARENCY
		ghost.Size = source.Size
		ghost.CFrame = source.CFrame
		ghost.Parent = container()
		live += 1
		TweenService
			:Create(ghost, TweenInfo.new(life, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Transparency = 1,
				Size = source.Size * 0.85,
			})
			:Play()
		task.delay(life + 0.05, function()
			live = math.max(0, live - 1)
			ghost:Destroy()
		end)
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
	if folder then
		folder:Destroy()
		folder = nil
	end
	live = 0
end

return Afterimage
