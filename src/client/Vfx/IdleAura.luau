--!strict
--[[
	Passive idle aura on every fighter, by level tier (SpawnDropRules.auraTier, colours from the class):
	  Lv 1-99    Burst   a few soft wisps curling off the shoulders
	  Lv 100+    Vortex  a few more, and small embers among them
	It stays off the silhouette: no ring, no outline, nothing that turns round the body. What a rank looks like is
	woven into the sash (Shared/Config/RankSash). Rebuilt when the player's level or class changes, and removed with the character; nothing here runs every
	frame.
]]

local CharacterWatch = require("./CharacterWatch")
local FxTint = require("./FxTint")

local IdleAura = {}

type Aura = { folder: Folder, attachment: Attachment, tier: string, glow: Color3 }

local stopWatching: (() -> ())? = nil
local watched: { [Model]: { RBXScriptConnection } } = {}
local auras: { [Model]: Aura } = {}

local function destroyAura(character: Model)
	local aura = auras[character]
	auras[character] = nil
	if aura then
		aura.folder:Destroy()
		aura.attachment:Destroy() -- takes its emitters with it
	end
end

local function wisps(
	parent: Instance,
	color: Color3,
	rate: number,
	speed: number,
	size: number,
	life: number
)
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(color)
	e.Rate = rate
	e.Lifetime = NumberRange.new(life * 0.7, life)
	e.Speed = NumberRange.new(speed * 0.6, speed)
	e.EmissionDirection = Enum.NormalId.Top
	e.SpreadAngle = Vector2.new(30, 30)
	e.LightEmission = 0.9
	e.LightInfluence = 0
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size),
		NumberSequenceKeypoint.new(1, 0),
	})
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Parent = parent
end

local function build(player: Player?, character: Model)
	local root = character:FindFirstChild("HumanoidRootPart")
	local torso = character:FindFirstChild("UpperTorso")
		or character:FindFirstChild("Torso")
		or root
	if not (root and root:IsA("BasePart") and torso and torso:IsA("BasePart")) then
		destroyAura(character)
		return
	end
	local tint = FxTint.forPlayer(player)
	local known = auras[character]
	if known and known.tier == tint.tier and known.glow == tint.glow then
		return -- a level gained, and nothing about it is another
	end
	destroyAura(character)
	local folder = Instance.new("Folder")
	folder.Name = "IdleAura"
	folder.Parent = character
	local a = Instance.new("Attachment")
	a.Name = "IdleAuraAttachment"
	a.Parent = torso
	if tint.tier == "Burst" then
		wisps(a, tint.glow, 4, 2.5, 0.6, 1.4)
	else
		wisps(a, tint.glow, 7, 4, 0.5, 1.5)
		wisps(a, tint.accent, 3, 6, 0.28, 1.2)
	end
	auras[character] = { folder = folder, attachment = a, tier = tint.tier, glow = tint.glow }
end

local function unwatch(character: Model)
	local list = watched[character]
	if list then
		for _, c in list do
			c:Disconnect()
		end
	end
	watched[character] = nil
	destroyAura(character)
end

local function watch(player: Player, character: Model)
	unwatch(character)
	local function rebuild()
		task.defer(function()
			if character.Parent then
				build(player, character)
			end
		end)
	end
	watched[character] = {
		player:GetAttributeChangedSignal("PlayerLevel"):Connect(rebuild),
		player:GetAttributeChangedSignal("Level"):Connect(rebuild),
		player:GetAttributeChangedSignal("ClassId"):Connect(rebuild),
		character.AncestryChanged:Connect(function()
			if not character:IsDescendantOf(game) then
				unwatch(character)
			end
		end),
	}
	task.spawn(function()
		character:WaitForChild("HumanoidRootPart", 5)
		if character.Parent then
			build(player, character)
		end
	end)
end

function IdleAura.start()
	if stopWatching == nil then
		stopWatching = CharacterWatch.start(watch)
	end
end

function IdleAura.clearAll()
	if stopWatching then
		stopWatching()
		stopWatching = nil
	end
	for character in watched do
		unwatch(character)
	end
end

return IdleAura
