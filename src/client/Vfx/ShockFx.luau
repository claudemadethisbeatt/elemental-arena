--!strict
--[[
	What EVERYONE sees when an ult shockwave hits a fighter. When the server publishes ShockKind / ShockSeq /
	ShockSeconds / ShockDirX / ShockDirZ on the victim's character, every client, not just the victim's, can react.
	NOTHING PUBLISHES THEM YET: their publisher (UltService) was quarantined in the Phase 2 consolidation
	(docs/CONSOLIDATION.md), so this module is armed and idle until the shockwave-brace feature brings a server
	owner back. It reacts to:
	  - other players' rigs are posed with the matching clip by RemotePoser (feet planted, lean, arms
	    guarding), because the local ProceduralAnimator only drives the local character;
	  - every character gets heel dust and sparks dragging along the ground, and a Lv250 WalkThrough gets a
	    billowing aura pushed back by the wind.
	The local victim's own pose will come from Animation/, so this skips RemotePoser for them.
	Every emitter is destroyed when its time is up or the character leaves.
]]

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")

local FxTint = require("./FxTint")
local RemotePoser = require("../Animation/RemotePoser")

local ShockFx = {}

local CLIP_BY_KIND: { [string]: string } = {
	Slide = "ShockSlide",
	Brace = "ShockBrace",
	Resist = "ShockResist",
	WalkThrough = "ShockWalkThrough",
}

local connections: { RBXScriptConnection } = {}
local watched: { [Model]: { RBXScriptConnection } } = {}
local lastSeq: { [Model]: number } = {}

local function emitter(
	parent: Instance,
	color: Color3,
	rate: number,
	speed: number,
	size: number,
	life: number,
	direction: Enum.NormalId?
): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(color)
	e.Rate = rate
	e.Lifetime = NumberRange.new(life * 0.6, life)
	e.Speed = NumberRange.new(speed * 0.6, speed)
	e.SpreadAngle = Vector2.new(25, 25)
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size),
		NumberSequenceKeypoint.new(1, 0),
	})
	e.Transparency =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	e.LightEmission = 0.6
	e.EmissionDirection = direction or Enum.NormalId.Top
	e.Parent = parent
	return e
end

local function attachFeetFx(
	character: Model,
	tint: FxTint.Tint,
	dirX: number,
	dirZ: number,
	seconds: number,
	kind: string
)
	local made: { Instance } = {}
	for _, footName in { "LeftFoot", "RightFoot" } do
		local foot = character:FindFirstChild(footName)
		if foot and foot:IsA("BasePart") then
			local a = Instance.new("Attachment")
			a.Name = "ShockHeelFx"
			-- sits at the heel, turned so "Front" points back along the skid (opposite the push)
			local back = Vector3.new(-dirX, 0, -dirZ)
			if back.Magnitude < 0.01 then
				back = Vector3.new(0, 0, 1)
			end
			a.WorldCFrame = CFrame.lookAt(
				foot.Position - Vector3.new(0, foot.Size.Y * 0.4, 0),
				foot.Position + back
			)
			a.Parent = foot
			emitter(a, Color3.fromRGB(150, 130, 110), 26, 9, 1.4, 0.8, Enum.NormalId.Front) -- dust
			emitter(a, tint.glow, 14, 14, 0.35, 0.45, Enum.NormalId.Front) -- sparks
			table.insert(made, a)
		end
	end
	if kind == "WalkThrough" then
		local root = character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			local a = Instance.new("Attachment")
			a.Name = "ShockAuraFx"
			a.Parent = root
			local e = emitter(a, tint.core, 40, 6, 3.2, 1.1, Enum.NormalId.Top)
			e.Acceleration = Vector3.new(-dirX, 0, -dirZ) * 18 + Vector3.new(0, 4, 0) -- the wind drags the aura back
			table.insert(made, a)
		end
	end
	for _, a in made do
		task.delay(seconds, function()
			for _, child in a:GetChildren() do
				if child:IsA("ParticleEmitter") then
					child.Enabled = false
				end
			end
			Debris:AddItem(a, 1.5)
		end)
	end
end

local function react(player: Player?, character: Model)
	local kind = character:GetAttribute("ShockKind")
	local seq = character:GetAttribute("ShockSeq")
	if
		type(kind) ~= "string"
		or kind == ""
		or type(seq) ~= "number"
		or lastSeq[character] == seq
	then
		return
	end
	lastSeq[character] = seq
	local function number(name: string, default: number): number
		local value = character:GetAttribute(name)
		return if type(value) == "number" then value else default
	end
	local seconds = math.clamp(number("ShockSeconds", 2), 0.3, 6)
	local dirX, dirZ = number("ShockDirX", 0), number("ShockDirZ", 0)
	if player ~= Players.LocalPlayer and CLIP_BY_KIND[kind] then
		RemotePoser.play(character, CLIP_BY_KIND[kind], seconds)
	end
	attachFeetFx(character, FxTint.forPlayer(player), dirX, dirZ, seconds, kind)
end

local function unwatch(character: Model)
	local list = watched[character]
	if list then
		for _, c in list do
			c:Disconnect()
		end
	end
	watched[character] = nil
	lastSeq[character] = nil
	RemotePoser.stop(character)
end

local function watch(player: Player?, character: Model)
	unwatch(character)
	watched[character] = {
		character:GetAttributeChangedSignal("ShockSeq"):Connect(function()
			react(player, character)
		end),
		character.AncestryChanged:Connect(function()
			if not character:IsDescendantOf(game) then
				unwatch(character)
			end
		end),
	}
end

function ShockFx.start()
	if #connections > 0 then
		return
	end
	local function hook(player: Player)
		if player.Character then
			watch(player, player.Character)
		end
		table.insert(
			connections,
			player.CharacterAdded:Connect(function(character)
				watch(player, character)
			end)
		)
	end
	for _, player in Players:GetPlayers() do
		hook(player)
	end
	table.insert(connections, Players.PlayerAdded:Connect(hook))
end

function ShockFx.clearAll()
	for _, c in connections do
		c:Disconnect()
	end
	table.clear(connections)
	for character in watched do
		unwatch(character)
	end
	RemotePoser.clearAll()
end

return ShockFx
