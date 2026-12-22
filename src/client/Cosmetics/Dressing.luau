--!strict
--[[
	Dresses every fighter on this screen in what the server says it wears (the Player's Look attribute), takes it off when
	the body goes, and leaves far bodies bare. One loop: twice a second it looks at who is near, and each frame it turns
	the halos of those who are.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ConserveMotion = require("../Settings/ConserveMotion")
local Dresser = require("./Dresser")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Quality = require("../World/Quality")

type Worn = { look: string, dress: Dresser.Dress }

local Dressing = {}

local LOOK_EVERY_MS = 500
local worn: { [Model]: Worn } = {}
local stepping: RBXScriptConnection? = nil
local waited = math.huge
local leaving: { [Player]: RBXScriptConnection } = {}

local function undress(character: Model)
	local held = worn[character]
	if held then
		worn[character] = nil
		held.dress.clear()
	end
end

local function review()
	local camera = workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else Vector3.zero
	local far = math.clamp(Quality.preset.detailDistance * 0.6, 80, 260)
	local seen: { [Model]: boolean } = {}
	for _, player in Players:GetPlayers() do
		if not leaving[player] then
			-- off before the body goes, so the parts can be worn again
			leaving[player] = player.CharacterRemoving:Connect(undress)
		end
		local character = player.Character
		local look = player:GetAttribute("Look")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if
			not (character and root and root:IsA("BasePart"))
			or type(look) ~= "string"
			or (player ~= Players.LocalPlayer and (root.Position - eye).Magnitude > far)
		then
			continue
		end
		seen[character] = true
		local held = worn[character]
		if held == nil or held.look ~= look then
			undress(character)
			local dress = Dresser.dress(character, look)
			if dress then
				worn[character] = { look = look, dress = dress }
			end
		end
	end
	for character in worn do
		if not seen[character] then
			undress(character)
		end
	end
	for player, connection in leaving do
		if player.Parent == nil then
			connection:Disconnect()
			leaving[player] = nil
		end
	end
end

local function step(dt: number)
	waited += dt
	if waited >= Ms.seconds(LOOK_EVERY_MS) then
		waited = 0
		review()
	end
	if not ConserveMotion.isOn() then
		local now = os.clock()
		for _, held in worn do
			held.dress.spin(now)
		end
	end
end

function Dressing.start()
	if not stepping then
		stepping = RunService.Heartbeat:Connect(step)
	end
end

function Dressing.stop()
	if stepping then
		stepping:Disconnect()
		stepping = nil
	end
	for character in worn do
		undress(character)
	end
	for _, connection in leaving do
		connection:Disconnect()
	end
	table.clear(leaving)
	waited = math.huge
end

function Dressing.count(): number
	local n = 0
	for _ in worn do
		n += 1
	end
	return n
end

return Dressing
