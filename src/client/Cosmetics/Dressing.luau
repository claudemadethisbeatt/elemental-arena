--!strict
--[[
	Dresses every fighter on this screen in what the server says it wears (the Player's Look attribute), takes it off when
	the body goes, and leaves far bodies bare. One loop: twice a second it looks at who is near, at once when a look or a
	body changes, and each frame it turns the halos of those who are. A body that is not all there yet is dressed as soon
	as it is; one whose limbs were replaced is dressed again.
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
local UNREADY_MS = 100 -- how soon to look again at a body that still lacks a limb
local worn: { [Model]: Worn } = {}
local stepping: RBXScriptConnection? = nil
local waited = math.huge
local watching: { [Player]: { RBXScriptConnection } } = {}

local function undress(character: Model)
	local held = worn[character]
	if held then
		worn[character] = nil
		held.dress.clear()
	end
end

local function soon()
	waited = math.huge
end

local function review()
	local camera = workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else Vector3.zero
	local far = math.clamp(Quality.preset.detailDistance * 0.6, 80, 260)
	local seen: { [Model]: boolean } = {}
	for _, player in Players:GetPlayers() do
		if not watching[player] then
			watching[player] = {
				-- off before the body goes, so the parts can be worn again
				player.CharacterRemoving:Connect(undress),
				player.CharacterAdded:Connect(soon),
				player:GetAttributeChangedSignal("Look"):Connect(soon),
			}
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
		if held == nil or held.look ~= look or not held.dress.whole() then
			if not Dresser.ready(character, look) then
				waited = Ms.seconds(LOOK_EVERY_MS - UNREADY_MS)
				continue
			end
			undress(character)
			local dress = Dresser.dress(character, look)
			if dress then
				worn[character] = { look = look, dress = dress }
			end
		else
			held.dress.tint()
		end
	end
	for character in worn do
		if not seen[character] then
			undress(character)
		end
	end
	for player, connections in watching do
		if player.Parent == nil then
			for _, connection in connections do
				connection:Disconnect()
			end
			watching[player] = nil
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
		stepping = RunService.Heartbeat:Connect(Quality.paced(step))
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
	for _, connections in watching do
		for _, connection in connections do
			connection:Disconnect()
		end
	end
	table.clear(watching)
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
