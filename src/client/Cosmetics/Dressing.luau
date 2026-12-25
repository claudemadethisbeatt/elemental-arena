--!strict
--[[
	Dresses every fighter on this screen in what the server says it wears (the Player's Look, Hair and Extra attributes) and in
	the sash of its rank (its PlayerLevel, which is that of the class it plays),
	takes it off when the body goes, and leaves far bodies bare. One loop: twice a second it looks at who is near, at once
	when one of them or a body changes, and each frame it turns the halos of those who are, and lets their faces and clothes
	live. A body that is not all there yet is dressed as soon as it is; one whose limbs were replaced is dressed again.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ConserveMotion = require("../Settings/ConserveMotion")
local Dresser = require("./Dresser")
local Ms = require(ReplicatedStorage.Shared.Ms)
local PlayerLevel = require(ReplicatedStorage.Shared.PlayerLevel)
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local Quality = require("../World/Quality")
local Ranks = require(ReplicatedStorage.Shared.Config.Ranks)

-- `outfit`: everything it was dressed in, as one word
type Worn = { outfit: string, fine: boolean, dress: Dresser.Dress, heading: number? }

local Dressing = {}

local LOOK_EVERY_MS = 500
local UNREADY_MS = 100 -- how soon to look again at a body that still lacks a limb
local FINE, COARSE = 70, 86 -- studs from the camera: the small pieces of a face come at one and go at the other
-- What a fighter's face says of what it is doing (the server's CombatState).
local FIERCE: { [string]: boolean } = {
	Attacking = true,
	Casting = true,
	Dashing = true,
	Sliding = true,
	Charging = true,
	Blocking = true,
}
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

local function moodOf(character: Model): Dresser.Mood
	local state = character:GetAttribute("CombatState")
	if state == "Stunned" or state == "Dead" then
		return "hurt"
	end
	local awake = character:GetAttribute(Presentation.awakeningUntilAttribute())
	if
		type(state) == "string" and FIERCE[state]
		or type(awake) == "number" and awake > workspace:GetServerTimeNow()
	then
		return "fierce"
	end
	return "calm"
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
				player:GetAttributeChangedSignal("Hair"):Connect(soon),
				player:GetAttributeChangedSignal("Extra"):Connect(soon),
				player:GetAttributeChangedSignal(PlayerLevel.PRIMARY_ATTRIBUTE):Connect(soon),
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
		local level = PlayerLevel.get(player)
		local beside: Dresser.Outfit = {
			hair = player:GetAttribute("Hair"),
			extra = player:GetAttribute("Extra"),
			level = level,
		}
		-- a level within the same rank changes nothing that is worn
		local outfit = table.concat({
			look,
			tostring(beside.hair),
			tostring(beside.extra),
			Ranks.forLevel(level).tag,
		}, "|")
		seen[character] = true
		local held = worn[character]
		local away = (root.Position - eye).Magnitude
		local fine = player == Players.LocalPlayer
			or Quality.preset.ambientParticles
				and away < (if held and held.fine then COARSE else FINE)
		if held == nil or held.outfit ~= outfit or held.fine ~= fine or not held.dress.whole() then
			if not Dresser.ready(character, look, beside) then
				waited = Ms.seconds(LOOK_EVERY_MS - UNREADY_MS)
				continue
			end
			undress(character)
			local dress = Dresser.dress(character, look, false, fine, beside)
			if dress then
				worn[character] = { outfit = outfit, fine = fine, dress = dress }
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
		for character, held in worn do
			held.dress.spin(now)
			local root = if character.Parent
				then character:FindFirstChild("HumanoidRootPart")
				else nil
			if root and root:IsA("BasePart") then
				local speed = (root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude
				local look = root.CFrame.LookVector
				local heading, before = math.atan2(-look.X, -look.Z), held.heading
				local turned = if before
					then (heading - before + math.pi) % (2 * math.pi) - math.pi
					else 0
				held.heading = heading
				held.dress.live(now, moodOf(character), speed, if dt > 0 then turned / dt else 0)
			end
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
