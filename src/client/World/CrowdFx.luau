--!strict
--[[
	The people of the game: spectators on the stands of the arena in front of the player, louder and livelier the better the
	fight (Shared/HypeModel), and a few who walk their round at the shrine and take notice when somebody shows off. How many
	depends on the graphics preset; none are drawn where nobody is looking.

	One spectator, always the same one, holds up a small sign. It is put away under reduced motion and on Low.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ConserveMotion = require("../Settings/ConserveMotion")
local DuelState = require("../Duel/DuelState")
local EmoteFx = require("../Duel/EmoteFx")
local Figures = require("./Figures")
local HypeModel = require(ReplicatedStorage.Shared.HypeModel)
local Ms = require(ReplicatedStorage.Shared.Ms)
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local Quality = require("./Quality")
local QualityPresets = require(ReplicatedStorage.Shared.World.QualityPresets)
local SfxController = require("../Audio/SfxController")
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)

type Seat = { frame: CFrame, sign: string?, order: number }
type Seated = { seat: Seat, figure: Figures.Figure, beat: number }
type Walker =
	{ figure: Figures.Figure, at: number, speed: number, reactUntil: number, react: string }

local CrowdFx = {}

local ARENA_FAR = 150
local WALK_FAR = 170
local WALK_NEAR = 75
local SEATS: { [string]: number } =
	{ Low = 10, Medium = 22, High = 40, Ultra = 54, [QualityPresets.SHOWCASE] = 54 }
local WALKERS: { [string]: number } =
	{ Low = 2, Medium = 4, High = 7, Ultra = 9, [QualityPresets.SHOWCASE] = 12 }
local REVIEW_MS = 400
local CHEER_AT = 0.62

local seats: { Seat } = {}
local path: { Vector3 } = {}
local seated: { Seated } = {}
local walkers: { Walker } = {}
local signs: { [Seated]: BasePart? } = {}
local hype = HypeModel.new()
local waited, clock, frame = 0, 0, 0
local cheeredAt = -math.huge
local ready = false

function CrowdFx.hype(): number
	return hype.value
end

local function giveSeat(entry: Seated)
	local sign = signs[entry]
	if sign then
		signs[entry] = nil
		sign:Destroy()
	end
	Figures.give(entry.figure)
end

local function raiseSign(entry: Seated, words: string)
	local board = Instance.new("Part")
	board.Name = "CrowdSign"
	board.Anchored, board.CanCollide, board.CanQuery, board.CanTouch, board.CastShadow =
		true, false, false, false, false
	board.Size = Vector3.new(2.4, 1.1, 0.12)
	board.Color = Color3.fromRGB(240, 232, 214)
	board.Material = Enum.Material.Wood
	local face = Instance.new("SurfaceGui")
	face.Face = Enum.NormalId.Front
	face.CanvasSize = Vector2.new(240, 110)
	face.Parent = board
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamBlack
	text.TextScaled = true
	text.TextColor3 = Color3.fromRGB(40, 26, 24)
	text.Text = words
	text.Parent = face
	board.Parent = workspace
	signs[entry] = board
end

-- Who should be sitting where now.
local function review()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	-- the arena a duel is fought in, if the player is in it or watching it
	local busy: DuelState.Duel? = nil
	for _, duel in DuelState.get().duels do
		if (Vector3.new(duel.x, duel.y, duel.z) - eye).Magnitude < ARENA_FAR then
			busy = duel
		end
	end
	local wanted: { Seat } = {}
	if busy then
		local middle = Vector3.new(busy.x, busy.y, busy.z)
		local most = (SEATS[Quality.preset.name] or 22) * Quality.extra()
		for _, seat in seats do
			if (seat.frame.Position - middle).Magnitude < 90 and seat.order % 54 < most then
				table.insert(wanted, seat)
			end
		end
		-- the sign's holder always has a place
		for _, seat in seats do
			if
				seat.sign
				and (seat.frame.Position - middle).Magnitude < 90
				and not table.find(wanted, seat)
				and Quality.preset.name ~= "Low"
			then
				table.insert(wanted, seat)
			end
		end
	end
	local kept: { Seated } = {}
	for _, entry in seated do
		local index = table.find(wanted, entry.seat)
		if index then
			table.remove(wanted, index)
			table.insert(kept, entry)
		else
			giveSeat(entry)
		end
	end
	for _, seat in wanted do
		table.insert(kept, { seat = seat, figure = Figures.take(), beat = math.random() * 6 })
	end
	seated = kept
	local signsUp = not ConserveMotion.isOn() and Quality.preset.name ~= "Low"
	for _, entry in seated do
		if entry.seat.sign and signsUp and not signs[entry] then
			raiseSign(entry, entry.seat.sign)
		elseif not signsUp then
			local sign: BasePart? = signs[entry]
			if sign then
				sign:Destroy()
				signs[entry] = nil
			end
		end
	end

	local near = #path >= 3 and (path[1] - eye).Magnitude < WALK_FAR + 80
	local many = if near
		then math.ceil((WALKERS[Quality.preset.name] or 4) * Quality.extra())
		else 0
	while #walkers > many do
		Figures.give((table.remove(walkers) :: Walker).figure)
	end
	while #walkers < many do
		table.insert(walkers, {
			figure = Figures.take(),
			at = #walkers / math.max(1, many) * #path,
			speed = (if #walkers % 2 == 0 then 1 else -1) * (0.13 + (#walkers % 4) * 0.02),
			reactUntil = 0,
			react = "",
		})
	end
end

local function place(at: number): (Vector3, Vector3)
	local n = #path
	local i = math.floor(at) % n
	local a, b = path[i + 1], path[(i + 1) % n + 1]
	return a:Lerp(b, at % 1), b - a
end

local function moveWalkers(dt: number, still: boolean)
	local camera = workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else Vector3.zero
	for i, walker in walkers do
		local reacting = clock < walker.reactUntil
		if not reacting then
			walker.at = (walker.at + walker.speed * dt) % #path
		end
		local spot, along = place(walker.at)
		-- somebody far away is drawn a quarter as often: nobody can tell
		if (spot - eye).Magnitude > WALK_NEAR and (frame // 2 + i) % 4 ~= 0 then
			continue
		end
		if walker.speed < 0 then
			along = -along
		end
		local ground = CFrame.lookAt(spot, spot + along)
		local arms, hop, lean = 0.06 * math.sin(clock * 5 + walker.at), 0, 0
		if reacting then
			local mine = Players.LocalPlayer.Character
			if mine then
				local at = mine:GetPivot().Position
				ground = CFrame.lookAt(spot, Vector3.new(at.X, spot.Y, at.Z))
			end
			if walker.react == "clap" then
				arms = 0.45 + (if still then 0 else 0.05 * math.sin(clock * 22))
			elseif walker.react == "flinch" then
				arms, lean = 0.55, -0.28
			else
				arms = 0.35 -- the stance, copied
				lean = 0.1
			end
		elseif not still then
			hop = math.abs(math.sin(clock * 5 + walker.at)) * 0.08
		end
		Figures.pose(walker.figure, ground, arms, hop, lean)
	end
end

local function moveCrowd(still: boolean)
	local lively = hype.value
	for _, entry in seated do
		local beat = clock * (3 + lively * 6) + entry.beat
		local up = if still then 0 else math.max(0, math.sin(beat))
		-- not everybody stands up at once: each has a mark at which the fight gets to them
		local caught = math.clamp((lively - (entry.beat % 1) * 0.6) * 3, 0, 1)
		local holding = signs[entry] ~= nil
		Figures.pose(
			entry.figure,
			entry.seat.frame,
			if holding then 0.95 else 0.08 + caught * (0.55 + 0.35 * up),
			caught * up * 0.5,
			0.05 + caught * 0.08
		)
		local sign = signs[entry]
		if sign then
			sign.CFrame = entry.seat.frame * CFrame.new(0, 6.3 + caught * up * 0.5, -0.2)
		end
	end
end

function CrowdFx.step(dt: number)
	if not ready then
		return
	end
	clock += dt
	waited += dt
	frame += 1
	HypeModel.step(hype, dt)
	if waited >= Ms.seconds(REVIEW_MS) then
		waited = 0
		review()
	end
	if #seated + #walkers == 0 then
		return
	end
	-- half of the frames is plenty for people in the background
	if frame % 2 == 0 then
		local still = ConserveMotion.isOn()
		moveWalkers(dt * 2, still)
		moveCrowd(still)
		Figures.flush()
	end
	if #seated > 0 and hype.value > CHEER_AT and clock - cheeredAt > 3.5 then
		cheeredAt = clock
		SfxController.playAtPosition(
			"CrowdCheer",
			seated[1].seat.frame.Position,
			{ volume = 0.6 + hype.value * 0.4 }
		)
	end
end

-- The fight in front of this crowd.
function CrowdFx.onEvent(event: Presentation.Event, characterOf: (id: number) -> Model?)
	local who = event.who
	if who == nil or DuelState.of(who) == nil then
		return
	end
	if event.kind == "Hit" and event.by then
		if event.guard == "Parry" then
			HypeModel.lift(hype, "parry", who)
		elseif event.guard == "Break" then
			HypeModel.lift(hype, "guardBreak", event.by)
		elseif not event.blocked then
			HypeModel.lift(hype, if (event.amount :: number) >= 9 then "heavy" else "hit", event.by)
			local attacker = characterOf(event.by)
			local left = attacker and attacker:GetAttribute("CombatHealth")
			if type(left) == "number" and left < 30 then
				HypeModel.lift(hype, "comeback", event.by)
			end
		end
	elseif event.kind == "Awakened" then
		HypeModel.lift(hype, "awakened", who)
	elseif event.kind == "Defeat" then
		HypeModel.lift(hype, "knockout", event.by)
		SfxController.play("CrowdRoar")
	end
end

function CrowdFx.clash()
	HypeModel.lift(hype, "clash")
	if #seated > 0 then
		SfxController.play("CrowdRoar")
	end
end

function CrowdFx.start(world: Instance)
	for i, part in CollectionService:GetTagged(WorldConfig.TAGS.seat) do
		if part:IsA("BasePart") and part:IsDescendantOf(world) then
			local sign = part:GetAttribute("Sign")
			table.insert(seats, {
				frame = part.CFrame * CFrame.new(0, -0.5, 0),
				sign = if type(sign) == "string" then sign else nil,
				order = i * 7,
			})
		end
	end
	local points: { { index: number, at: Vector3 } } = {}
	for _, part in CollectionService:GetTagged(WorldConfig.TAGS.path) do
		local index = part:GetAttribute("Index")
		if part:IsA("BasePart") and part:IsDescendantOf(world) and type(index) == "number" then
			table.insert(points, { index = index, at = part.CFrame.Position })
		end
	end
	table.sort(points, function(a, b)
		return a.index < b.index
	end)
	for _, point in points do
		table.insert(path, point.at)
	end
	EmoteFx.onEmote(function(character, id)
		local at = character:GetPivot().Position
		for i, walker in walkers do
			local spot = place(walker.at)
			if (spot - at).Magnitude < 34 then
				walker.reactUntil = clock + 1.8 + i % 3 * 0.3
				walker.react = if id == "roar"
					then "flinch"
					elseif id == "ignite" and i % 2 == 0 then "stance"
					else "clap"
			end
		end
	end)
	ready = true
end

function CrowdFx.counts(): (number, number)
	return #seated, #walkers
end

function CrowdFx.clearAll()
	for _, entry in seated do
		giveSeat(entry)
	end
	table.clear(seated)
	table.clear(walkers)
	table.clear(seats)
	table.clear(path)
	Figures.clearAll()
	hype = HypeModel.new()
	ready = false
end

return CrowdFx
