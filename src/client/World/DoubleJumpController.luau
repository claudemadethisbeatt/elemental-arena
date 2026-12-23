--!strict
--[[
	The double jump, client half: hears the jump key in the air, asks the server for a leap and shows it at once. The
	server decides and pushes (Server/AirJumpService); this never moves a body. Everybody else's leap is drawn from the
	attribute AirJumpSeq on their character.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local AirJumpRules = require(ReplicatedStorage.Shared.World.AirJumpRules)
local CharacterWatch = require("../Vfx/CharacterWatch")
local FxPool = require("./FxPool")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Quality = require("./Quality")
local Requests = require("../Requests")
local SfxController = require("../Audio/SfxController")
local UltModeRules = require(ReplicatedStorage.Shared.UltModeRules)

local GROUND_STATES: { [Enum.HumanoidStateType]: boolean } = {
	[Enum.HumanoidStateType.Landed] = true,
	[Enum.HumanoidStateType.Running] = true,
	[Enum.HumanoidStateType.RunningNoPhysics] = true,
	[Enum.HumanoidStateType.Swimming] = true,
	[Enum.HumanoidStateType.Climbing] = true,
	[Enum.HumanoidStateType.Seated] = true,
}
local AIR_STATES: { [Enum.HumanoidStateType]: boolean } = {
	[Enum.HumanoidStateType.Jumping] = true,
	[Enum.HumanoidStateType.Freefall] = true,
}
local TRAIL_MS = 250

local DoubleJumpController = {}

local grounded = true
local leftGroundAt = 0
local spent = false
local requestedAt = -math.huge
local trails: { [BasePart]: { list: { Trail }, untilTime: number } } = {}
local shocked: ((at: Vector3) -> ())? = nil

local function trail(root: BasePart, side: number): Trail
	local top, low = Instance.new("Attachment"), Instance.new("Attachment")
	top.Name, low.Name = "AirJumpTrailTop", "AirJumpTrailLow"
	top.Position = Vector3.new(side * 0.8, -1.2, 0)
	low.Position = Vector3.new(side * 0.5, -2.7, 0)
	top.Parent, low.Parent = root, root
	local made = Instance.new("Trail")
	made.Name = "AirJumpTrail"
	made.Attachment0, made.Attachment1 = top, low
	made.Lifetime = 0.22
	made.LightEmission = 0.6
	made.FaceCamera = true
	made.Color = ColorSequence.new(Color3.fromRGB(236, 244, 255), Color3.fromRGB(150, 190, 255))
	made.Transparency = NumberSequence.new(0.45, 1)
	made.WidthScale = NumberSequence.new(1, 0.1)
	made.Enabled = false
	made.Parent = root
	return made
end

-- The burst under the feet of whoever leapt or was thrown by a wind pad.
function DoubleJumpController.show(root: BasePart, velocity: Vector3, cue: string?)
	local feet = root.Position - Vector3.new(0, 2.7, 0)
	local flat = Vector3.new(velocity.X, 0, velocity.Z)
	-- the ring lies square to the leap, so a sharp redirect tilts it
	local axis = (Vector3.new(0, 34, 0) + flat).Unit
	local right = axis:Cross(if math.abs(axis.Z) > 0.9 then Vector3.xAxis else Vector3.zAxis).Unit
	local frame = CFrame.fromMatrix(feet, right, axis)
	FxPool.ring({
		frame = frame,
		from = 0.8,
		to = 5.6,
		ms = 320,
		width = 0.8,
		height = 0.22,
		color = Color3.fromRGB(240, 247, 255),
		alpha = 0.2,
	})
	if Quality.preset.trails then
		FxPool.ring({
			frame = frame * CFrame.new(0, -0.9, 0),
			from = 0.5,
			to = 3.4,
			ms = 420,
			width = 0.4,
			height = 0.16,
			color = Color3.fromRGB(176, 208, 255),
			alpha = 0.4,
		})
		local known = trails[root]
		if known == nil then
			known = { list = { trail(root, -1), trail(root, 1) }, untilTime = 0 }
			trails[root] = known
			local body = root.Parent or root
			body.Destroying:Once(function()
				trails[root] = nil
			end)
		end
		known.untilTime = os.clock() + Ms.seconds(TRAIL_MS)
		for _, streak in known.list do
			streak.Enabled = true
		end
	end
	FxPool.burst("Wind", feet, 16, nil, -axis)
	FxPool.burst("Shimmer", feet, 9)
	SfxController.playAtPosition(cue or "WorldAirJump", feet)
	if shocked then
		shocked(feet)
	end
end

local function onJumpRequest()
	local now = os.clock()
	-- every request is noted, allowed or not: a held key must never turn into a press later
	local fresh = now - requestedAt > Ms.seconds(AirJumpRules.REPEAT_GAP_MS)
	requestedAt = now
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if
		not (fresh and character and humanoid and root and root:IsA("BasePart"))
		or grounded
		or spent
		or now - leftGroundAt < Ms.seconds(AirJumpRules.MIN_AIRBORNE_MS)
	then
		return
	end
	local combat = character:GetAttribute("CombatState")
	if
		humanoid.Health <= 0
		or humanoid.JumpHeight <= 0
		or character:GetAttribute("SpawnDropState") == "Diving"
		or character:GetAttribute(UltModeRules.MODE) == "Flight" -- up is held, not leapt
		or (type(combat) == "string" and AirJumpRules.BLOCKED[combat])
	then
		return
	end
	spent = true
	local move = humanoid.MoveDirection
	Requests.send("AirJump", if move.Magnitude > 0.1 then move.Unit else nil)
	DoubleJumpController.show(root, root.AssemblyLinearVelocity)
end

function DoubleJumpController.step()
	local now = os.clock()
	for root, known in trails do
		if not root:IsDescendantOf(workspace) then
			trails[root] = nil
		elseif known.untilTime > 0 and now > known.untilTime then
			known.untilTime = 0
			for _, streak in known.list do
				streak.Enabled = false
			end
		end
	end
	if spent then
		-- a wind current (the server's constraint on this root) gives the leap back
		local character = Players.LocalPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:FindFirstChild("ValleyUpdraft") then
			spent = false
		end
	end
end

-- `onLeap` is called with the place of every leap drawn, whoever made it.
function DoubleJumpController.start(onLeap: (at: Vector3) -> ())
	shocked = onLeap
	UserInputService.JumpRequest:Connect(onJumpRequest)
	-- the connections are on the body, so they go when it does
	CharacterWatch.start(function(player, character)
		if player ~= Players.LocalPlayer then
			character:GetAttributeChangedSignal("AirJumpSeq"):Connect(function()
				local root = character:FindFirstChild("HumanoidRootPart")
				if root and root:IsA("BasePart") then
					DoubleJumpController.show(root, root.AssemblyLinearVelocity)
				end
			end)
			return
		end
		grounded, spent = true, false
		task.spawn(function()
			local humanoid = character:WaitForChild("Humanoid", 10)
			if humanoid and humanoid:IsA("Humanoid") then
				humanoid.StateChanged:Connect(function(_, new)
					if GROUND_STATES[new] then
						grounded, spent = true, false
					elseif AIR_STATES[new] and grounded then
						grounded = false
						leftGroundAt = os.clock()
					end
				end)
			end
		end)
	end)
end

return DoubleJumpController
