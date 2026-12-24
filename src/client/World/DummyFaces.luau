--!strict
--[[
	A chalked board in front of every training dummy's head, and on it how the dummy feels (World/MoodModel): at peace,
	cross, or seeing stars, and for a moment what it made of the last blow: a wince, a shock, crossed eyes, or awe. Both kinds have one: the straw figures of the world, whose blows arrive as the attribute HitSeq,
	and the fighters of the training floor (Server/TrainingDummy), whose blows arrive as Hit events. Everybody hears the
	same blows, so everybody sees the same face.

	The faces are line drawings of the icon set (Hud/IconData): frames, no image. A board belongs to one body: a new body
	starts calm, and one that goes takes its board and its mood along. Only near ones are drawn.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ConserveMotion = require("../Settings/ConserveMotion")
local FxParts = require("../Vfx/FxParts")
local FxPool = require("./FxPool")
local HudKit = require("../Hud/HudKit")
local Icons = require("../Hud/Icons")
local MoodModel = require("./MoodModel")
local Palette = require("../Hud/Palette")
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local Quality = require("./Quality")
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)

type Face = {
	head: BasePart,
	offset: CFrame, -- of the board, from the head
	mood: MoodModel.State,
	shown: MoodModel.Look?,
	-- made when somebody first comes near, and kept
	board: Part?,
	gui: SurfaceGui?,
	sheet: Frame?,
	drawings: { [string]: Frame },
	starAt: number,
	connections: { RBXScriptConnection },
}

local DummyFaces = {}

local FIGHTERS = "TrainingDummies" -- Server/TrainingDummy's folder
local MARK = "MoodFace" -- the attribute it puts on a body that has a face
local NEAR = 85 -- studs from the camera
local BOARD = Vector3.new(1.15, 1.15, 0.08)
local PIXELS = 240
local STAR_EVERY = 0.28
local WAVE = 0.25 -- seconds after a shockwave in which its blows arrive
local LOOKS: { MoodModel.Look } =
	{ "Calm", "Annoyed", "Dizzy", "Wince", "Shock", "Blown", "Awe", "Glad" }

local faces: { [Model]: Face } = {}
local waves: { [number]: number } = {} -- by whom, when: only the last of each, and only while the world stands
local parent: Instance? = nil
local lasting: { RBXScriptConnection } = {}
local folderWatch: RBXScriptConnection? = nil

local function forget(model: Model)
	local face = faces[model]
	if face then
		faces[model] = nil
		for _, connection in face.connections do
			connection:Disconnect()
		end
		if face.board then
			face.board:Destroy()
		end
	end
end

local function add(model: Instance, head: Instance?, offset: CFrame): Face?
	if not model:IsA("Model") or faces[model] or not (head and head:IsA("BasePart")) then
		return nil
	end
	local face: Face = {
		head = head,
		offset = offset,
		mood = MoodModel.new(),
		shown = nil,
		board = nil,
		gui = nil,
		sheet = nil,
		drawings = {},
		starAt = 0,
		connections = {},
	}
	faces[model] = face
	table.insert(
		face.connections,
		model.Destroying:Once(function()
			forget(model)
		end)
	)
	return face
end

-- What the server says struck a straw figure (Shared/World/ImpactRules), as the figure sees it.
local KINDS: { [string]: MoodModel.Kind } = {
	Strike = "Light",
	Dash = "Heavy",
	Cast = "Heavy",
	Slam = "Shockwave",
	SkyLanding = "Shockwave",
	Ultimate = "Awakened",
	Awaken = "Awakened",
}
DummyFaces.KINDS = KINDS

local function addStraw(model: Instance)
	-- its head is a ball of rope; the front of a figure is its own forward
	local head = model:FindFirstChild("DummyHead")
	if not (head and head:IsA("BasePart")) then
		return
	end
	local arms = model:FindFirstChild("DummyArms")
	local forward = if arms and arms:IsA("BasePart") then arms.CFrame else head.CFrame
	-- the arms run along their own X, so their Z is where the figure looks; the ball itself is turned any way
	local look = forward.LookVector * Vector3.new(1, 0, 1)
	local way = if look.Magnitude > 0.1 then look.Unit else Vector3.new(0, 0, -1)
	local place =
		CFrame.lookAt(head.Position + way * (head.Size.Z / 2 + 0.05), head.Position + way * 9)
	local face = add(model, head, head.CFrame:ToObjectSpace(place))
	if face then
		table.insert(
			face.connections,
			model:GetAttributeChangedSignal("HitSeq"):Connect(function()
				local kind: MoodModel.Kind = KINDS[tostring(model:GetAttribute("HitKind"))]
					or "Light"
				local now = os.clock()
				MoodModel.hit(face.mood, MoodModel.STRAW, kind == "Awakened", now)
				MoodModel.react(face.mood, kind, now)
			end)
		)
		table.insert(
			face.connections,
			model:GetAttributeChangedSignal("BowSeq"):Connect(function()
				MoodModel.react(face.mood, "Bow", os.clock())
			end)
		)
	end
end

local function addFighter(model: Instance)
	if model:GetAttribute(MARK) == true then
		add(model, model:FindFirstChild("Head"), CFrame.new(0, 0.05, -0.68))
	end
end

local function draw(face: Face): Part
	local board = FxPool.plain("MoodBoard")
	board.Size = BOARD
	board.Color = Color3.fromRGB(46, 38, 36)
	board.Material = Enum.Material.Wood
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Mood"
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(PIXELS, PIXELS)
	gui.LightInfluence = 0.6
	gui.Parent = board
	local sheet = HudKit.frame(gui, "Sheet", UDim2.fromScale(0.5, 0.5), UDim2.fromScale(1, 1))
	sheet.AnchorPoint = Vector2.new(0.5, 0.5)
	for _, mood in LOOKS do
		local icon = Icons.draw(
			sheet,
			"Face" .. mood,
			UDim2.fromOffset(PIXELS * 0.08, PIXELS * 0.08),
			PIXELS * 0.84,
			Palette.TEXT,
			if mood == "Calm" then Palette.TEXT else Palette.GOLD
		)
		icon.frame.Visible = false
		face.drawings[mood] = icon.frame
	end
	face.board, face.gui, face.sheet = board, gui, sheet
	return board
end

local function show(face: Face, now: number)
	local mood: MoodModel.Look = MoodModel.look(face.mood, now)
	if mood ~= face.shown then
		face.shown = mood
		for name, drawing in face.drawings do
			drawing.Visible = name == mood
		end
	end
	local sheet = face.sheet
	if not sheet then
		return
	end
	local turn, x = 0, 0
	if not ConserveMotion.isOn() then
		if mood == "Dizzy" then
			turn, x = math.sin(now * 3.4) * 14, math.sin(now * 1.7) * 0.05
		elseif mood ~= "Calm" and mood ~= "Glad" then
			-- a shudder just after each blow
			local since = now - face.mood.hitAt
			turn = math.sin(now * 40) * 4 * math.max(0, 1 - since * 2.5)
		end
	end
	sheet.Rotation = turn
	sheet.Position = UDim2.fromScale(0.5 + x, 0.5)
end

-- Two stars going round a head that spins.
local function stars(face: Face, now: number)
	if now < face.starAt or not Quality.preset.ambientParticles then
		return
	end
	face.starAt = now + STAR_EVERY
	local crown = face.head.Position + Vector3.new(0, 1.05, 0)
	for i = 0, 1 do
		local angle = now * 3 + i * math.pi
		local function at(turn: number): CFrame
			return CFrame.new(crown + Vector3.new(math.cos(turn) * 1.1, 0, math.sin(turn) * 1.1))
				* CFrame.Angles(turn, turn, 0.8)
		end
		FxParts.show({
			shape = "Block",
			color = Palette.GOLD,
			from = at(angle),
			to = at(angle + 0.9),
			size = Vector3.one * 0.18,
			grow = Vector3.one * 0.1,
			alpha = 0.1,
			ms = 330,
			ease = "line",
		})
	end
end

local function watchFighters(folder: Instance)
	if folder.Name ~= FIGHTERS or not folder:IsA("Folder") then
		return
	end
	if folderWatch then
		folderWatch:Disconnect()
	end
	folderWatch = folder.ChildAdded:Connect(addFighter)
	for _, model in folder:GetChildren() do
		addFighter(model)
	end
end

-- The router's events: a blow on one of the fighters.
function DummyFaces.onEvent(event: Presentation.Event, characterOf: (id: number) -> Model?)
	if event.kind == "Shockwave" and event.who then
		waves[event.who] = os.clock()
		return
	elseif event.kind ~= "Hit" and event.kind ~= "Defeat" then
		return
	end
	local target = characterOf(event.who :: number)
	local face = if target then faces[target] else nil
	if not face then
		return
	end
	if event.kind == "Defeat" then
		face.mood = MoodModel.new()
		return
	end
	local by = if event.by then characterOf(event.by) else nil
	local untilTime = by and by:GetAttribute(Presentation.awakeningUntilAttribute())
	local awakened = type(untilTime) == "number" and untilTime > workspace:GetServerTimeNow()
	local now = os.clock()
	local wave = event.by ~= nil and now - (waves[event.by] or -math.huge) < WAVE
	MoodModel.hit(face.mood, event.amount or 0, awakened, now)
	if by then -- a burn that goes on is no blow
		MoodModel.react(face.mood, MoodModel.kindOf(event.amount or 0, awakened, wave), now)
	end
end

function DummyFaces.start(effects: Instance)
	parent = effects
	for _, model in CollectionService:GetTagged(WorldConfig.TAGS.dummy) do
		addStraw(model)
	end
	table.insert(
		lasting,
		CollectionService:GetInstanceRemovedSignal(WorldConfig.TAGS.dummy):Connect(function(model)
			forget(model :: Model)
		end)
	)
	table.insert(lasting, workspace.ChildAdded:Connect(watchFighters))
	local folder = workspace:FindFirstChild(FIGHTERS)
	if folder then
		watchFighters(folder)
	end
end

function DummyFaces.step(dt: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	local now = os.clock()
	for model, face in faces do
		if not model.Parent or not face.head.Parent then
			forget(model)
			continue
		end
		MoodModel.step(face.mood, dt, now) -- also when nobody looks
		if (face.head.Position - eye).Magnitude > NEAR then
			if face.board then
				face.board.Parent = nil
			end
			continue
		end
		local board = face.board or draw(face)
		board.CFrame = face.head.CFrame * face.offset
		if board.Parent == nil then
			board.Parent = parent
		end
		show(face, now)
		if face.mood.mood == "Dizzy" then
			stars(face, now)
		end
	end
end

-- What is on this dummy's face now, or nil for one without.
function DummyFaces.lookOf(model: Model): MoodModel.Look?
	local face = faces[model]
	return if face then MoodModel.look(face.mood, os.clock()) else nil
end

-- How this dummy feels now, or nil for one without a face.
function DummyFaces.moodOf(model: Model): MoodModel.Mood?
	local face = faces[model]
	return if face then face.mood.mood else nil
end

function DummyFaces.count(): number
	local n = 0
	for _ in faces do
		n += 1
	end
	return n
end

function DummyFaces.clearAll()
	for model in faces do
		forget(model)
	end
	for _, connection in lasting do
		connection:Disconnect()
	end
	table.clear(lasting)
	table.clear(waves)
	if folderWatch then
		folderWatch:Disconnect()
		folderWatch = nil
	end
	parent = nil
end

return DummyFaces
