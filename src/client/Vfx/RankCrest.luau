--!strict
--[[
	The rank of a fighter, worn lightly: a small insignia (Hud/RankMark) that floats beside the shoulder of whoever is at
	peace. It replaced the rings of light that used to turn round everybody past level 250.

	It must never be in the way of a fight. It stands to one side of the body as the camera sees it, so it is never over the
	silhouette; it is gone within a quarter of a second of a blow given or taken, a duel, a dive or an Awakening; it cannot be
	hit, and there is none past REACH or for more than MOST fighters at once. After a duel the winner's is shown larger for a
	moment (`flourish`). Looks only: it reads the level the server publishes and nothing reads it.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CombatLock = require(ReplicatedStorage.Shared.CombatLock)
local ConserveMotion = require("../Settings/ConserveMotion")
local FirstPerson = require("../Feedback/FirstPerson")
local HudKit = require("../Hud/HudKit")
local PlayerLevel = require(ReplicatedStorage.Shared.PlayerLevel)
local Quality = require("../World/Quality")
local RankMark = require("../Hud/RankMark")

type Crest = {
	gui: BillboardGui,
	group: CanvasGroup,
	scale: UIScale?,
	drawn: string, -- the class and rank on it
	shown: number, -- 0 to 1
	phase: number,
}

local RankCrest = {}

RankCrest.REACH = 60 -- studs from the camera
RankCrest.MOST = 10
local SIZE = 1.25 -- studs across
local BESIDE = Vector3.new(2.15, 1.35, 0) -- from the middle of the body, as the camera sees it
local PIXELS = 72 -- it is drawn at this size, and scaled to what a square of its studs takes up on the screen
local COME, GO = 0.6, 0.25 -- seconds
local CLEAR = 0.12 -- how much of the world shows through it when it is all there
local FLOURISH_SECONDS, FLOURISH_SIZE = 3, 2.1

local crests: { [Model]: Crest } = {}
local proud: { [Model]: number } = {} -- until when a winner's is large
local hidden = false
local stepping: RBXScriptConnection? = nil

local function remove(character: Model)
	local crest = crests[character]
	if crest then
		crests[character] = nil
		crest.gui:Destroy()
	end
end

local function make(root: BasePart): Crest
	local gui = Instance.new("BillboardGui")
	gui.Name = "RankCrest"
	gui.Adornee = root
	gui.Size = UDim2.fromScale(SIZE, SIZE)
	gui.StudsOffset = BESIDE
	gui.MaxDistance = RankCrest.REACH
	gui.AlwaysOnTop = false
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false
	local group = Instance.new("CanvasGroup")
	group.Name = "Crest"
	group.BackgroundTransparency = 1
	group.Size = UDim2.fromScale(1, 1)
	group.GroupTransparency = 1
	group.Parent = gui
	gui.Parent = root
	return {
		gui = gui,
		group = group,
		scale = nil,
		drawn = "",
		shown = 0,
		phase = math.random() * 6,
	}
end

-- The insignia on it, drawn anew only when the class or the rank is another.
local function paint(crest: Crest, player: Player)
	local class = player:GetAttribute("ClassId")
	local classId = if type(class) == "string" then class else "InfernoBrawler"
	local level = PlayerLevel.get(player)
	local wanted = RankMark.key(classId, level)
	if crest.drawn == wanted then
		return
	end
	crest.drawn = wanted
	crest.group:ClearAllChildren()
	local content = HudKit.frame(
		crest.group,
		"Content",
		UDim2.fromScale(0.5, 0.5),
		UDim2.fromOffset(PIXELS, PIXELS)
	)
	content.AnchorPoint = Vector2.new(0.5, 0.5)
	crest.scale = HudKit.scale(content)
	-- room for the stars, which stand over the edge of the mark
	RankMark.draw(content, classId, level, UDim2.fromOffset(6, 9), PIXELS - 12)
end

local function wantedFor(player: Player, character: Model, now: number, clock: number): number
	local mine = player == Players.LocalPlayer
	if hidden or (mine and FirstPerson.isActive()) then
		return 0
	elseif (proud[character] or 0) > clock then
		return 1
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local alive = humanoid ~= nil and humanoid.Health > 0
	local reason = CombatLock.reason(CombatLock.read(character, alive, now))
	return if reason == nil then 1 else 0
end

local function step(dt: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local eye, now, clock = camera.CFrame.Position, workspace:GetServerTimeNow(), os.clock()
	local seen: { [Model]: boolean } = {}
	local count = 0
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if
			not (character and root and root:IsA("BasePart"))
			or (root.Position - eye).Magnitude > RankCrest.REACH
			or count >= RankCrest.MOST
		then
			continue
		end
		local wanted = wantedFor(player, character, now, clock)
		local crest = crests[character]
		if crest == nil then
			if wanted == 0 then
				continue
			end
			crest = make(root)
			crests[character] = crest
		end
		count += 1
		seen[character] = true
		local own: Crest = crest
		own.shown = math.clamp(own.shown + (if wanted > 0 then dt / COME else -dt / GO), 0, 1)
		if own.shown <= 0 then
			remove(character)
			continue
		end
		paint(own, player)
		own.group.GroupTransparency = 1 - own.shown * (1 - CLEAR)
		local large = if (proud[character] or 0) > clock then FLOURISH_SIZE else SIZE
		local size = own.gui.Size.X.Scale
		size += (large - size) * math.min(1, dt * 7)
		own.gui.Size = UDim2.fromScale(size, size)
		local far = math.max(1, (root.Position - eye).Magnitude)
		local scale = own.scale
		if scale then
			local studs = 2 * far * math.tan(math.rad(camera.FieldOfView) / 2)
			scale.Scale = size * camera.ViewportSize.Y / studs / PIXELS
		end
		local bob = if ConserveMotion.isOn() then 0 else math.sin(clock * 1.3 + own.phase) * 0.09
		local more = size - SIZE
		own.gui.StudsOffset = BESIDE + Vector3.new(more * 0.5, more * 0.6 + bob, 0)
	end
	for character in crests do
		if not seen[character] then
			remove(character)
		end
	end
	for character, till in proud do
		if till <= clock or not character.Parent then
			proud[character] = nil
		end
	end
end

-- The winner of a duel: theirs is shown whatever else holds, larger, for a moment.
function RankCrest.flourish(character: Model)
	proud[character] = os.clock() + FLOURISH_SECONDS
end

-- With the names over heads (the "Name tags" setting).
function RankCrest.setHidden(on: boolean)
	hidden = on
end

function RankCrest.count(): number
	local n = 0
	for _ in crests do
		n += 1
	end
	return n
end

function RankCrest.start()
	if stepping == nil then
		stepping = RunService.Heartbeat:Connect(Quality.paced(step))
	end
end

function RankCrest.clearAll()
	if stepping then
		stepping:Disconnect()
		stepping = nil
	end
	for character in crests do
		remove(character)
	end
	table.clear(proud)
end

return RankCrest
