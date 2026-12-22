--!strict
--[[
	The small movements of the shrine: the board that shows who fights now and lets anybody watch, birds that go up when
	somebody Awakens, ribbons of wind that drift toward a pad where somebody waits, a gong and a bell that swing when they
	are struck, and the little things that are only there to be found.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local ConserveMotion = require("../Settings/ConserveMotion")
local Courses = require(ReplicatedStorage.Shared.Config.Courses)
local DuelShots = require("../Duel/DuelShots")
local DuelState = require("../Duel/DuelState")
local FxParts = require("../Vfx/FxParts")
local FxPool = require("./FxPool")
local HudKit = require("../Hud/HudKit")
local Palette = require("../Hud/Palette")
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local Quality = require("./Quality")
local SfxController = require("../Audio/SfxController")
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)
local WorldShape = require(ReplicatedStorage.Shared.World.WorldShape)

type BoardRow = {
	frame: Frame,
	names: TextLabel,
	place: TextLabel,
	watch: TextButton,
	id: number?,
}
type Chime = {
	parts: { { part: BasePart, at: CFrame } },
	centre: Vector3,
	kind: string,
	rungAt: number,
	heard: unknown,
}
type Bird = { part: Part, home: Vector3, way: Vector3, away: number }

local HubLife = {}

local ROWS = 4
local BIRDS_A_PERCH = 5
local SCATTER_REACH = 130
local BACK_AFTER = 14 -- seconds until the birds are back
local WAITING_REACH = 90

local chimes: { Chime } = {}
local birds: { Bird } = {}
local pads: { { model: Instance, at: Vector3 } } = {}
local secrets: { { kind: string, at: Vector3, model: Instance, near: boolean } } = {}
local summits: { [string]: boolean } = {}
local PAPER = { Palette.GOLD, Palette.FLAME, Color3.fromRGB(150, 236, 226), Palette.TEXT }
local clock, ribbonAt, rippleAt = 0, 0, 0
local stillSince, lastAt = 0, Vector3.zero

local function buildBoard(model: Instance)
	local face: BasePart? = nil
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part:GetAttribute("Face") then
			face = part
		end
	end
	if not face then
		return
	end
	local gui = Instance.new("SurfaceGui")
	gui.Name = "NowFighting"
	gui.Adornee = face
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(960, 600)
	gui.LightInfluence = 0.3
	gui.MaxDistance = 90
	gui.ResetOnSpawn = false
	gui.Parent = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	HudKit.label(
		gui,
		"Heading",
		"NOW FIGHTING",
		64,
		Palette.GOLD,
		UDim2.fromOffset(40, 24),
		UDim2.new(1, -80, 0, 76),
		nil,
		HudKit.DISPLAY
	)
	local empty = HudKit.label(
		gui,
		"Empty",
		"",
		34,
		Palette.MUTED,
		UDim2.fromOffset(40, 130),
		UDim2.new(1, -80, 0, 80)
	)
	empty.TextWrapped = true
	local rows: { BoardRow } = {}
	for i = 1, ROWS do
		local frame = HudKit.frame(
			gui,
			"Row" .. i,
			UDim2.fromOffset(40, 120 + (i - 1) * 112),
			UDim2.new(1, -80, 0, 100),
			Palette.INK,
			0.4
		)
		local row: BoardRow
		row = {
			frame = frame,
			names = HudKit.label(
				frame,
				"Names",
				"",
				36,
				Palette.TEXT,
				UDim2.fromOffset(20, 10),
				UDim2.new(1, -260, 0, 44),
				nil,
				HudKit.STRONG
			),
			place = HudKit.label(
				frame,
				"Place",
				"",
				26,
				Palette.MUTED,
				UDim2.fromOffset(20, 56),
				UDim2.new(1, -260, 0, 32)
			),
			watch = HudKit.button(
				frame,
				"Watch",
				"WATCH",
				UDim2.new(1, -220, 0, 20),
				UDim2.fromOffset(200, 60),
				function()
					if row.id then
						DuelShots.watch(row.id)
					end
				end
			),
			id = nil,
		}
		row.watch.TextSize = 28
		rows[i] = row
	end
	DuelState.onChanged(function(state)
		empty.Text = if #state.duels > 0
			then ""
			elseif state.waiting > 0 then "Somebody waits on a pad for an opponent"
			else "Step on a pad to wait for a duel"
		for i, row in rows do
			local duel = state.duels[i]
			row.frame.Visible = duel ~= nil
			row.id = if duel then duel.id else nil
			if duel then
				row.names.Text = string.format(
					"%s  %d - %d  %s",
					duel.a.name,
					duel.winsA,
					duel.winsB,
					duel.b.name
				)
				row.place.Text = string.format(
					"%s   %s against %s",
					duel.arena,
					(Classes[duel.a.classId or ""] or Classes.InfernoBrawler).element,
					(Classes[duel.b.classId or ""] or Classes.InfernoBrawler).element
				)
			end
		end
	end)
	empty.Text = "Step on a pad to wait for a duel"
	for _, row in rows do
		row.frame.Visible = false
	end
end

local function each(world: Instance, tag: string, take: (Instance) -> ())
	for _, item in CollectionService:GetTagged(tag) do
		if item:IsDescendantOf(world) then
			take(item)
		end
	end
end

function HubLife.start(world: Instance)
	each(world, WorldConfig.TAGS.duelBoard, buildBoard)
	each(world, WorldConfig.TAGS.queuePad, function(model)
		local at = model:GetAttribute("Centre")
		if typeof(at) == "Vector3" then
			table.insert(pads, { model = model, at = at })
		end
	end)
	each(world, WorldConfig.TAGS.chime, function(model)
		local at = model:GetAttribute("Centre")
		if typeof(at) ~= "Vector3" then
			return
		end
		local parts = {}
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") and part:GetAttribute("Swings") then
				table.insert(parts, { part = part, at = part.CFrame })
			end
		end
		table.insert(chimes, {
			parts = parts,
			centre = at,
			kind = tostring(model:GetAttribute("Kind")),
			rungAt = -math.huge,
			heard = model:GetAttribute("RungAt"),
		})
		local chime = chimes[#chimes]
		model:GetAttributeChangedSignal("RungAt"):Connect(function()
			chime.rungAt = clock
			local gong = chime.kind == "Gong"
			SfxController.playAtPosition(if gong then "HubGong" else "HubBell", chime.centre)
			FxParts.ring(chime.centre, if gong then 9 else 6, Palette.GOLD, 900, 0.55)
		end)
	end)
	each(world, WorldConfig.TAGS.secret, function(model)
		local at = model:GetAttribute("Centre")
		if typeof(at) == "Vector3" then
			table.insert(secrets, {
				kind = tostring(model:GetAttribute("Kind")),
				at = at,
				model = model,
				near = false,
			})
		end
	end)
	if Quality.preset.ambientParticles then
		local folder = Instance.new("Folder")
		folder.Name = "ElementalBirds"
		folder.Parent = workspace
		each(world, WorldConfig.TAGS.perch, function(perch)
			if not perch:IsA("BasePart") then
				return
			end
			for i = 1, BIRDS_A_PERCH do
				local part = Instance.new("Part")
				part.Name = "Bird"
				part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow =
					true, false, false, false, false
				part.Size = Vector3.new(0.9, 0.24, 0.5)
				part.Color = Color3.fromRGB(44, 40, 48)
				part.Material = Enum.Material.SmoothPlastic
				local home = perch.CFrame.Position + Vector3.new((i - 3) * 1.1, 0.2, i % 2 * 0.7)
				part.CFrame = CFrame.new(home)
				part.Parent = folder
				table.insert(birds, { part = part, home = home, way = Vector3.yAxis, away = -1 })
			end
		end)
	end
end

function HubLife.onEvent(event: Presentation.Event, characterOf: (id: number) -> Model?)
	if event.kind ~= "Awakened" or event.who == nil then
		return
	end
	local character = characterOf(event.who)
	if not character then
		return
	end
	local from = character:GetPivot().Position
	local flew = false
	for i, bird in birds do
		if bird.away < 0 and (bird.home - from).Magnitude < SCATTER_REACH then
			bird.away = 0
			local out = (bird.home - from) * Vector3.new(1, 0, 1)
			bird.way = (if out.Magnitude > 1 then out.Unit else Vector3.xAxis) * 14
				+ Vector3.new(math.sin(i * 2.4) * 6, 9 + i % 4, math.cos(i * 1.7) * 6)
			flew = true
		end
	end
	if flew then
		SfxController.playAtPosition("HubWings", birds[1].home)
	end
end

local function stepChimes()
	for _, chime in chimes do
		local passed = clock - chime.rungAt
		if passed < 5 then
			local swing = if ConserveMotion.isOn()
				then 0
				else math.sin(passed * 5) * 0.16 * math.exp(-passed * 0.8)
			for _, piece in chime.parts do
				local about = CFrame.new(chime.centre + Vector3.new(0, 3, 0))
				piece.part.CFrame = about
					* CFrame.Angles(swing, 0, swing * 0.3)
					* about:Inverse()
					* piece.at
			end
		end
	end
end

local function stepBirds(dt: number)
	for i, bird in birds do
		if bird.away >= 0 then
			bird.away += dt
			if bird.away > BACK_AFTER then
				bird.away = -1
				bird.part.CFrame = CFrame.new(bird.home)
				bird.part.Transparency = 0
			else
				local at = bird.home + bird.way * bird.away
				local flap = math.sin(clock * 18 + i) * 0.5
				bird.part.CFrame = CFrame.lookAt(at, at + bird.way) * CFrame.Angles(0, 0, flap)
				bird.part.Transparency = math.clamp((bird.away - 4) / 2, 0, 1)
			end
		end
	end
end

local function stepRibbons(own: Vector3)
	if clock - ribbonAt < 0.35 / Quality.extra() or ConserveMotion.isOn() then
		return
	end
	ribbonAt = clock
	for _, pad in pads do
		local waiting = pad.model:GetAttribute("Waiting")
		if
			type(waiting) == "number"
			and waiting > 0
			and (pad.at - own).Magnitude < WAITING_REACH
		then
			local angle = math.random() * math.pi * 2
			local from = pad.at
				+ Vector3.new(math.cos(angle) * 14, 1 + math.random() * 5, math.sin(angle) * 14)
			local to = pad.at + Vector3.new(0, 1.4, 0)
			FxParts.show({
				shape = "Block",
				color = Palette.TEXT,
				from = CFrame.lookAt(from, to),
				to = CFrame.lookAt(from:Lerp(to, 0.86), to),
				size = Vector3.new(0.06, 0.06, 3.4),
				grow = Vector3.new(0.02, 0.02, 0.8),
				alpha = 0.55,
				ms = 1300,
				ease = "line",
			})
		end
	end
end

-- Petals and paper for whoever comes to the end of a climb; again only after they have left it.
local function stepSummits(own: Vector3)
	for _, course in Courses do
		local to = course.to
		local dx, dz = own.X - to.x, own.Z - to.z
		local here = dx * dx + dz * dz < to.radius * to.radius
			and own.Y > to.y - 2
			and own.Y < to.y + to.height
		if here and not summits[course.id] then
			local at = Vector3.new(to.x, to.y + 3, to.z)
			FxPool.burst("Leaves", at, 40, Color3.fromRGB(246, 186, 200))
			for i = 1, 24 do
				local angle = i * 0.9
				local out = Vector3.new(math.cos(angle) * 9, 6 + i % 5, math.sin(angle) * 9)
				FxParts.show({
					shape = "Block",
					color = PAPER[i % #PAPER + 1],
					from = CFrame.new(at) * CFrame.Angles(i, i * 2, 0),
					to = CFrame.new(at + out) * CFrame.Angles(i * 3, i, 2),
					size = Vector3.new(0.4, 0.05, 0.26),
					ms = 1500 + i % 4 * 200,
				})
			end
			SfxController.playAtPosition("WorldTreasure", at)
		end
		summits[course.id] = here
	end
end

local function stepSecrets(own: Vector3)
	for _, secret in secrets do
		local near = (secret.at - own).Magnitude < 9
		if near and not secret.near then
			secret.near = true
			if secret.kind == "Rune" then
				SfxController.playAtPosition("WorldShrine", secret.at)
				FxParts.ring(secret.at, 5, Color3.fromRGB(88, 224, 214), 900, 0.4)
			elseif secret.kind == "Sleeper" then
				SfxController.playAtPosition("HubSnore", secret.at)
			end
		elseif not near then
			secret.near = false
		end
	end
end

-- Standing still where the water is, for a while: the light spreads out from the feet.
local function stepStillness(own: Vector3)
	if (own - lastAt).Magnitude > 0.6 then
		lastAt, stillSince = own, clock
		return
	end
	local level = WorldShape.waterLevel(own.X, own.Z)
	if level and own.Y - 3.4 < level and clock - stillSince > 3 and clock - rippleAt > 1.6 then
		rippleAt = clock
		FxParts.ring(
			Vector3.new(own.X, level + 0.08, own.Z),
			7,
			Color3.fromRGB(150, 236, 226),
			1800,
			0.6
		)
	end
end

function HubLife.step(dt: number)
	clock += dt
	stepChimes()
	stepBirds(dt)
	local character = Players.LocalPlayer.Character
	if character then
		local own = character:GetPivot().Position
		stepRibbons(own)
		stepSecrets(own)
		stepSummits(own)
		stepStillness(own)
	end
end

function HubLife.birdsAway(): number
	local n = 0
	for _, bird in birds do
		n += if bird.away >= 0 then 1 else 0
	end
	return n
end

return HubLife
