--!strict
--[[
	The people of the game: spectators on the stands of the arena in front of the player, louder and livelier the better the
	fight (Shared/HypeModel), and a few who stroll at the shrine and take notice when somebody shows off. How many depends on
	the graphics preset; none are drawn where nobody is looking.

	A stroll goes only where there is ground under every step (Shared/World/Footing, asked once when the world is there): from
	one end of a walk to the other, a while of standing about, and back. Nobody crosses a railing, a drop or water. They watch
	who casts near them, shy from what comes close, and point at an Awakening on the far side of the valley.

	One spectator, always the same one, holds up a small sign. It is put away under reduced motion and on Low.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ConserveMotion = require("../Settings/ConserveMotion")
local DuelState = require("../Duel/DuelState")
local EmoteFx = require("../Duel/EmoteFx")
local Figures = require("./Figures")
local Footing = require(ReplicatedStorage.Shared.World.Footing)
local HypeModel = require(ReplicatedStorage.Shared.HypeModel)
local Ms = require(ReplicatedStorage.Shared.Ms)
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local Quality = require("./Quality")
local QualityPresets = require(ReplicatedStorage.Shared.World.QualityPresets)
local SfxController = require("../Audio/SfxController")
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)

type Seat = { frame: CFrame, sign: string?, order: number }
type Seated = { seat: Seat, figure: Figures.Figure, beat: number }
type Walker = {
	figure: Figures.Figure,
	walk: { Footing.Spot },
	at: number, -- steps along the walk, and which way
	speed: number,
	facing: number, -- radians, turned toward where they go
	stride: number, -- 0 standing, 1 at full step: a stop and a start are eased
	restUntil: number,
	reactUntil: number,
	react: string,
	toward: Vector3?, -- what they look at meanwhile; nil: this player
}

local CrowdFx = {}

local ARENA_FAR = 150
local WALK_FAR = 170
local WALK_NEAR = 75
local SEATS: { [string]: number } =
	{ Low = 10, Medium = 22, High = 40, Ultra = 54, [QualityPresets.SHOWCASE] = 54 }
local WALKERS: { [string]: number } =
	{ Low = 2, Medium = 3, High = 4, Ultra = 6, [QualityPresets.SHOWCASE] = 8 }
local PACE = 2.9 -- studs a second
local TURN = 5 -- how quickly they turn: the share of the way still to go, a second
local EASE = 1 / 0.45 -- of a stop or a start, a second
local REVIEW_MS = 400
local CHEER_AT = 0.62
local SEEN_FROM, WATCHED_FROM, SHIED_FROM = 1400, 60, 16 -- studs

local seats: { Seat } = {}
local walks: { { Footing.Spot } } = {}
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

	local begin = if walks[1] then walks[1][1] else nil
	local near = begin ~= nil
		and (Vector3.new(begin.x, begin.y, begin.z) - eye).Magnitude < WALK_FAR + 80
	local many = if near
		then math.ceil((WALKERS[Quality.preset.name] or 4) * Quality.extra())
		else 0
	while #walkers > many do
		Figures.give((table.remove(walkers) :: Walker).figure)
	end
	while #walkers < many do
		local n = #walkers
		local walk = walks[n % #walks + 1]
		table.insert(walkers, {
			figure = Figures.take(true),
			walk = walk,
			at = 1 + (0.2 + n * 0.37 % 0.6) * (#walk - 1),
			speed = (if n % 2 == 0 then 1 else -1) * (PACE + n % 4 * 0.35),
			facing = 0,
			stride = 0,
			restUntil = 0,
			reactUntil = 0,
			react = "",
			toward = nil,
		})
	end
end

-- Where this far along a walk is, and which way it goes on.
local function place(walk: { Footing.Spot }, at: number): (Vector3, Vector3)
	local i = math.clamp(math.floor(at), 1, #walk - 1)
	local a, b = walk[i], walk[i + 1]
	local from, to = Vector3.new(a.x, a.y, a.z), Vector3.new(b.x, b.y, b.z)
	return from:Lerp(to, math.clamp(at - i, 0, 1)), to - from
end

local function yawOf(way: Vector3): number
	return math.atan2(-way.X, -way.Z)
end

-- Somebody who stands about: looks to one side and the other, and does what their trade does, each in their own time.
local function atRest(life: Figures.Life, walker: Walker, i: number, now: number)
	local quiet = 1 - walker.stride
	if quiet <= 0 then
		return
	end
	local own = now * 0.7 + i * 1.9
	life.yaw = math.sin(own) * math.max(0, math.sin(own * 0.43)) * 0.8 * quiet
	life.nod = math.sin(own * 0.61) * 0.1 * quiet
	-- a hand to the brow, the pack hitched up, the lantern held out: for a second and a half in every seven
	local busy = (now + i * 2.3) % 7
	if busy < 1.5 then
		local up = math.sin(busy / 1.5 * math.pi) * quiet
		life.right = (if walker.figure.trade == 1 then 0.72 else 0.34) * up
	end
end

-- Everybody near enough turns to see. `kind` is how they take it; a cast near by takes nobody's eyes off anything.
local function notice(at: Vector3, reach: number, kind: string, seconds: number)
	for i, walker in walkers do
		local spot = place(walker.walk, walker.at)
		local busy = clock < walker.reactUntil
		if (spot - at).Magnitude < reach and not (busy and kind == "watch") then
			walker.react = kind
			walker.reactUntil = clock + seconds + i % 3 * 0.35
			walker.toward = at
		end
	end
end

local function moveWalkers(dt: number, still: boolean)
	local camera = workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else Vector3.zero
	for i, walker in walkers do
		local reacting = clock < walker.reactUntil
		local going = not reacting and clock >= walker.restUntil
		walker.stride = math.clamp(walker.stride + (if going then EASE else -EASE) * dt, 0, 1)
		-- slower toward the end of the walk, so that the stop there is no jolt
		local left = if walker.speed > 0 then #walker.walk - walker.at else walker.at - 1
		walker.stride = math.min(walker.stride, 0.15 + math.max(0, left) * 0.5)
		walker.at += walker.speed * walker.stride * dt
		if
			walker.speed < 0 and walker.at <= 1
			or walker.speed > 0 and walker.at >= #walker.walk
		then
			-- the end of the walk: look about for a while, then turn round
			walker.at = math.clamp(walker.at, 1, #walker.walk)
			walker.speed = -walker.speed
			walker.restUntil = clock + 2 + i % 4
			walker.stride = 0
		end
		local spot, along = place(walker.walk, walker.at)
		-- somebody far away is drawn a quarter as often: nobody can tell
		if (spot - eye).Magnitude > WALK_NEAR and (frame // 2 + i) % 4 ~= 0 then
			continue
		end
		local toward = yawOf(if walker.speed < 0 then -along else along)
		if reacting then
			local mine = Players.LocalPlayer.Character
			local at = walker.toward or (if mine then mine:GetPivot().Position else nil)
			if at then
				toward = yawOf(at - spot)
			end
		end
		if reacting or going then
			local round = (toward - walker.facing + math.pi) % (math.pi * 2) - math.pi
			walker.facing += round * math.min(1, TURN * dt)
		end
		local ground = CFrame.new(spot) * CFrame.Angles(0, walker.facing, 0)
		local arms, hop, lean = 0, 0, 0
		local life: Figures.Life = {}
		if reacting then
			if walker.react == "point" then
				-- one arm up toward the light over the hills, and the head back
				arms, life.right, life.nod = 0, 0.62, 0.3
			elseif walker.react == "watch" then
				arms, life.nod, lean = 0.12, 0.06, 0.05
			elseif walker.react == "clap" then
				arms = 0.45 + (if still then 0 else 0.05 * math.sin(clock * 22))
			elseif walker.react == "flinch" then
				arms, lean = 0.55, -0.28
			else
				arms = 0.35 -- the stance, copied
				lean = 0.1
			end
		elseif not still then
			hop = math.abs(math.sin(clock * 5 + i)) * 0.08 * walker.stride
			life.swing = math.sin(clock * 5 + i) * 0.55 * walker.stride
			atRest(life, walker, i, clock)
		end
		Figures.pose(walker.figure, ground, arms, hop, lean, life)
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

-- What somebody does out in the valley, as those who stroll there see it: a cast near by is watched and one at their feet
-- shied from, a wave through the ground makes them duck, and an Awakening is pointed at from the other side of the hills.
local function passers(event: Presentation.Event, characterOf: (id: number) -> Model?)
	if
		#walkers == 0
		or not (event.kind == "Cast" or event.kind == "Shockwave" or event.kind == "Awakened")
	then
		return
	end
	local body = characterOf(event.who :: number)
	if not body then
		return
	end
	local at = body:GetPivot().Position
	if event.kind == "Awakened" then
		notice(at, SEEN_FROM, "point", 3.2)
	elseif event.kind == "Cast" then
		notice(at, WATCHED_FROM, "watch", 1.6)
	end
	notice(at, SHIED_FROM, "flinch", 1.1)
end

-- The fight in front of this crowd.
function CrowdFx.onEvent(event: Presentation.Event, characterOf: (id: number) -> Model?)
	local who = event.who
	if who == nil then
		return
	elseif DuelState.of(who) == nil then
		passers(event, characterOf)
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

-- What the built world is like underfoot (Shared/World/Footing).
local function probe(world: Instance): Footing.Probe
	local solid = RaycastParams.new()
	solid.FilterType = Enum.RaycastFilterType.Include
	solid.FilterDescendantsInstances = { world, workspace.Terrain }
	solid.RespectCanCollide = true
	solid.IgnoreWater = false -- water is no ground: they stop before it
	local room = OverlapParams.new()
	room.FilterType = Enum.RaycastFilterType.Include
	room.FilterDescendantsInstances = { world }
	room.RespectCanCollide = true
	return {
		ground = function(x, y, z)
			local hit = workspace:Raycast(Vector3.new(x, y + 4, z), Vector3.new(0, -9, 0), solid)
			return if hit and hit.Material ~= Enum.Material.Water then hit.Position.Y else nil
		end,
		free = function(x, ground, z)
			local middle = CFrame.new(x, ground + 3.1, z)
			return #workspace:GetPartBoundsInBox(middle, Vector3.new(2, 4.2, 2), room) == 0
		end,
		open = function(_, _, _, _, _, far)
			return far -- nobody arrives here
		end,
	}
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
	local points: { { index: number, at: Footing.Spot } } = {}
	for _, part in CollectionService:GetTagged(WorldConfig.TAGS.path) do
		local index = part:GetAttribute("Index")
		if part:IsA("BasePart") and part:IsDescendantOf(world) and type(index) == "number" then
			local at = part.CFrame.Position
			table.insert(points, { index = index, at = { x = at.X, y = at.Y, z = at.Z } })
		end
	end
	table.sort(points, function(a, b)
		return a.index < b.index
	end)
	local round = {}
	for _, point in points do
		table.insert(round, point.at)
	end
	walks = if #round >= 3 then Footing.walks(round, probe(world)) else {}
	EmoteFx.onEmote(function(character, id)
		local at = character:GetPivot().Position
		for i, walker in walkers do
			local spot = place(walker.walk, walker.at)
			if (spot - at).Magnitude < 34 then
				walker.reactUntil = clock + 1.8 + i % 3 * 0.3
				walker.toward = at
				walker.react = if id == "roar"
					then "flinch"
					elseif id == "ignite" and i % 2 == 0 then "stance"
					else "clap"
			end
		end
	end)
	ready = true
end

-- Where the strollers are now, on their feet.
function CrowdFx.strollers(): { Vector3 }
	local out = {}
	for _, walker in walkers do
		table.insert(out, (place(walker.walk, walker.at)))
	end
	return out
end

-- How the strollers take what they see now: "" for one who minds their own business.
function CrowdFx.reactions(): { string }
	local out = {}
	for _, walker in walkers do
		table.insert(out, if clock < walker.reactUntil then walker.react else "")
	end
	return out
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
	walks = {}
	Figures.clearAll()
	hype = HypeModel.new()
	ready = false
end

return CrowdFx
