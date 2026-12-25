--!strict
--[[
	One class leaving and another arriving (Server/ClassService: SwapPhase "Exit", then "Enter", on the body). The body
	itself stands where it stood, held and untouchable, all along; it is only not drawn between the two. What is seen going
	and coming is a likeness of it, its larger parts in the class's light (Vfx/FxParts).

	  Inferno  goes up on a column of embers; comes down like a stone, and the ground rings
	  Volt     folds into a line and snaps into the ground; is struck back out of the sky, a little out of register
	  Rime     comes apart in a gust, slivers and all; skates in down a ribbon of ice that bends round to where he stands
	  Dawn     is lifted in a pillar of light, slowly; is set down the same way
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Afterimage = require("./Afterimage")
local CharacterWatch = require("./CharacterWatch")
local FloorFx = require("./FloorFx")
local FxParts = require("./FxParts")
local FxTint = require("./FxTint")
local GroundFx = require("./GroundFx")
local Ms = require(ReplicatedStorage.Shared.Ms)
local OwnerLook = require("./OwnerLook")
local SfxController = require("../Audio/SfxController")
local Timings = require(ReplicatedStorage.Shared.Config.Timings)

type Ink = { core: Color3, glow: Color3, accent: Color3 }
type Limb = { size: Vector3, offset: CFrame }
type Scene = {
	exit: (body: { Limb }, root: CFrame, ground: Vector3, ink: Ink, character: Model) -> (),
	enter: (body: { Limb }, root: CFrame, ground: Vector3, ink: Ink, character: Model) -> (),
}

local MOST_LIMBS = 11 -- enough of a body to know it by
local UP = Vector3.yAxis

local SwapFx = {}

local hidden: { [Model]: boolean } = {}
local hiding: RBXScriptConnection? = nil
local stopWatching: (() -> ())? = nil

local function likeness(character: Model, root: BasePart): { Limb }
	local parts: { BasePart } = {}
	for _, child in character:GetChildren() do
		if child:IsA("BasePart") and child ~= root then
			table.insert(parts, child)
		end
	end
	table.sort(parts, function(a, b)
		local one, two = a.Size.X * a.Size.Y * a.Size.Z, b.Size.X * b.Size.Y * b.Size.Z
		return if one ~= two then one > two else a.Name < b.Name
	end)
	local out: { Limb } = {}
	for i = 1, math.min(MOST_LIMBS, #parts) do
		table.insert(out, {
			size = parts[i].Size,
			offset = root.CFrame:ToObjectSpace(parts[i].CFrame),
		})
	end
	return out
end

-- The likeness carried from one place to another.
local function carry(
	body: { Limb },
	from: CFrame,
	to: CFrame,
	ink: Ink,
	ms: number,
	wait: number,
	ease: FxParts.Ease,
	grow: Vector3?
)
	for i, limb in body do
		FxParts.show({
			shape = "Block",
			color = if i % 3 == 0 then ink.core else ink.glow,
			from = from * limb.offset,
			to = to * limb.offset,
			size = limb.size,
			grow = if grow then limb.size * grow else limb.size,
			alpha = 0.15,
			ms = ms,
			waitMs = wait,
			ease = ease,
		})
	end
end

local function round(at: Vector3, angle: number, radius: number): Vector3
	return at + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
end

local SCENES: { [string]: Scene } = {
	InfernoBrawler = {
		exit = function(body, root, ground, ink)
			FloorFx.flame(ground, 7, ink.glow, 420, 0.4)
			carry(body, root, root + UP * 70, ink, 430, 90, "in", Vector3.new(0.6, 1.6, 0.6))
			for i = 1, 18 do
				local at = round(ground, i * 1.7, 1 + i % 3 * 0.7)
				FxParts.show({
					shape = "Block",
					color = if i % 3 == 0 then ink.core else ink.accent,
					from = CFrame.new(at) * CFrame.Angles(i, i, 0),
					to = CFrame.new(at + UP * (8 + i % 5 * 4)) * CFrame.Angles(i * 3, 0, i),
					size = Vector3.one * 0.9,
					grow = Vector3.one * 0.12,
					ms = 620,
					waitMs = 60 + i * 14,
				})
			end
		end,
		enter = function(body, root, ground, ink)
			local fall = Timings.swapEnterMs * 0.45
			carry(body, root + UP * 80, root, ink, fall, 0, "in")
			FloorFx.flame(ground, 11, ink.glow, 460, 0.35, fall)
			FloorFx.flame(ground, 6, ink.core, 340, 0.35, fall + 40)
			for i = 1, 10 do
				local angle = i / 10 * math.pi * 2
				FxParts.show({
					shape = "Wedge",
					color = ink.accent,
					from = CFrame.new(ground) * CFrame.Angles(i, 0, 0),
					to = CFrame.new(round(ground, angle, 7) + UP * (2 + i % 3))
						* CFrame.Angles(i, i, i),
					size = Vector3.one * 0.9,
					grow = Vector3.one * 0.1,
					ms = 520,
					waitMs = fall,
				})
			end
		end,
	},
	VoltHerald = {
		exit = function(body, root, ground, ink, character)
			Afterimage.glitch(character, ink.glow, ink.core)
			carry(
				body,
				root,
				CFrame.new(ground) * root.Rotation,
				ink,
				170,
				130,
				"in",
				Vector3.new(0.08, 2.4, 0.08)
			)
			for i = 1, 6 do
				FxParts.bar(
					ground + UP * 0.2,
					round(ground, i * 1.05 + 0.3, 6) + UP * 0.2,
					0.2,
					ink.glow,
					240,
					0.1,
					260 + i * 12
				)
			end
		end,
		enter = function(body, root, ground, ink, character)
			local top = ground + UP * 90 + Vector3.new(6, 0, -4)
			local from = top
			for i = 1, 8 do
				local to = if i == 8
					then ground
					else top:Lerp(ground, i / 8) + Vector3.new(
						math.random() - 0.5,
						0,
						math.random() - 0.5
					) * 7
				FxParts.bar(from, to, 0.9, ink.glow, 260, 0, 60)
				FxParts.bar(from, to, 0.35, ink.core, 320, 0, 60)
				from = to
			end
			FloorFx.fork(ground, 8, ink.core, 300, 0.4, 70)
			for i, off in { -1.6, 1.1, -0.5 } do
				carry(body, root + root.RightVector * off, root, ink, 110, 90 + i * 70, "line")
			end
			task.delay(Ms.seconds(320), Afterimage.glitch, character, ink.glow, ink.core)
		end,
	},
	RimeWarden = {
		exit = function(body, root, ground, ink)
			local gust = root.RightVector
			for i, limb in body do
				local at = root * limb.offset
				for k = 0, 1 do
					FxParts.show({
						shape = "Wedge",
						color = if (i + k) % 2 == 0 then ink.core else ink.glow,
						from = at * CFrame.Angles(k, i, 0),
						to = CFrame.new(at.Position + gust * (7 + i % 4 * 2) + UP * (1.5 + k * 2))
							* CFrame.Angles(i, k * 3, i),
						size = limb.size * 0.6,
						grow = limb.size * 0.05,
						alpha = 0.25,
						ms = 700,
						waitMs = i * 22 + k * 60,
						material = Enum.Material.Glass,
					})
				end
			end
			FloorFx.frost(ground, 5, ink.glow, 600, 0.6)
		end,
		enter = function(body, root, ground, ink)
			-- a bend of ice from behind and above, and one long glide down it
			local seconds = Timings.swapEnterMs * 0.8
			local pieces = 7
			local function on(share: number): Vector3
				local angle = (1 - share) * 2.6
				local out = 15 * (1 - share)
				return ground
					+ root.LookVector * (-math.cos(angle) * out)
					+ root.RightVector * (math.sin(angle) * out)
					+ UP * (11 * (1 - share) ^ 2)
			end
			local rise = root.Position.Y - ground.Y
			for i = 0, pieces - 1 do
				local a, b = on(i / pieces), on((i + 1) / pieces)
				local begins = seconds * i / pieces
				FxParts.show({
					shape = "Block",
					color = ink.glow,
					from = CFrame.lookAt((a + b) / 2, b),
					size = Vector3.new(2.6, 0.2, (b - a).Magnitude + 0.3),
					grow = Vector3.new(1.6, 0.1, (b - a).Magnitude),
					alpha = 0.35,
					ms = seconds,
					waitMs = math.max(0, begins - 120),
					material = Enum.Material.Glass,
				})
				local level = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
				local way = if level.Magnitude > 0.1 then level.Unit else root.LookVector
				local from = CFrame.lookAt(a + UP * rise, a + UP * rise + way)
				local to = CFrame.lookAt(b + UP * rise, b + UP * rise + way)
				-- half the body for each piece of the way: a glide, and no more of the ring than it needs
				local half: { Limb } = {}
				for k, limb in body do
					if k <= 6 then
						table.insert(half, limb)
					end
				end
				carry(half, from, to, ink, seconds / pieces * 1.5, begins, "line")
			end
			FloorFx.frost(ground, 5, ink.core, 500, 0.5, seconds)
		end,
	},
	DawnTemplar = {
		exit = function(body, root, ground, ink)
			FxParts.pillar(ground, 40, 6, ink.glow, 900, 0.6)
			carry(body, root, root + UP * 16, ink, 650, 60, "in", Vector3.new(0.5, 1.2, 0.5))
			for i = 1, 3 do
				FloorFx.rosette(ground + UP * i * 1.2, 4, ink.core, 600, 0.6, i * 90)
			end
		end,
		enter = function(body, root, ground, ink)
			local down = Timings.swapEnterMs * 0.85
			FxParts.pillar(ground, 34, 5, ink.glow, down + 200, 0.62)
			carry(body, root + UP * 14, root, ink, down, 0, "out")
			for i = 1, 8 do
				local at = round(ground, i / 8 * math.pi * 2, 3)
				FxParts.show({
					shape = "Ball",
					color = ink.core,
					from = CFrame.new(at),
					to = CFrame.new(at + UP * 5),
					size = Vector3.one * 0.3,
					grow = Vector3.one * 0.05,
					ms = down,
					waitMs = i * 50,
				})
			end
			FloorFx.rosette(ground, 6, ink.core, 520, 0.5, down)
		end,
	},
}

local function inkOf(player: Player, classId: string): Ink
	-- its own colours of both classes: the one leaving is no longer, or not yet, what the player's attributes say
	local tint = FxTint.forClass(classId, player)
	return { core = tint.core, glow = tint.glow, accent = tint.accent }
end

local function draw(character: Model, on: boolean)
	for _, item in character:GetDescendants() do
		if item:IsA("BasePart") or item:IsA("Decal") then
			(item :: any).LocalTransparencyModifier = if on then 0 else 1
		end
	end
end

local function hide(character: Model, on: boolean)
	if on then
		hidden[character] = true
		if hiding == nil then
			-- Roblox's own camera writes this property every frame for the local body: ours has to come after it
			hiding = RunService.RenderStepped:Connect(function()
				for body in hidden do
					if body.Parent then
						draw(body, false)
					else
						hidden[body] = nil
					end
				end
			end)
		end
		draw(character, false)
		return
	end
	if hidden[character] then
		hidden[character] = nil
		draw(character, true)
	end
	if next(hidden) == nil and hiding then
		hiding:Disconnect()
		hiding = nil
	end
end

function SwapFx.isHidden(character: Model): boolean
	return hidden[character] == true
end

-- What each part of the scene sounds like: the class's own rush going, its own landing coming.
local CUES = { Exit = "RushCast", Enter = "ClassLanding" }

local function react(player: Player, character: Model)
	local phase = character:GetAttribute("SwapPhase")
	local root = character:FindFirstChild("HumanoidRootPart")
	if phase ~= "Exit" and phase ~= "Enter" or not (root and root:IsA("BasePart")) then
		hide(character, false)
		return
	end
	local id = character:GetAttribute(if phase == "Exit" then "SwapFrom" else "SwapTo")
	local classId = if type(id) == "string" and SCENES[id] then id else "InfernoBrawler"
	local scene = SCENES[classId]
	local ground = GroundFx.groundPoint(root.Position) + UP * 0.15
	local body = likeness(character, root)
	local ink = inkOf(player, classId)
	if phase == "Exit" then
		SfxController.stopBody(character) -- the body stays, but whoever made its sounds leaves
	end
	SfxController.at(character, "Root", OwnerLook.voiceOf(classId)(CUES[phase]))
	if phase == "Exit" then
		scene.exit(body, root.CFrame, ground, ink, character)
		hide(character, true)
	else
		hide(character, true)
		scene.enter(body, root.CFrame, ground, ink, character)
		-- the likeness hands over to the body a moment before the server lets it go
		task.delay(Ms.seconds(Timings.swapEnterMs * 0.88), function()
			if character:GetAttribute("SwapPhase") == "Enter" then
				hide(character, false)
			end
		end)
	end
end

function SwapFx.start()
	if stopWatching then
		return
	end
	stopWatching = CharacterWatch.start(function(player, character)
		character:GetAttributeChangedSignal("SwapPhase"):Connect(function()
			react(player, character)
		end)
		if character:GetAttribute("SwapPhase") ~= nil then
			hide(character, character:GetAttribute("SwapPhase") == "Exit")
		end
	end)
end

function SwapFx.clearAll()
	if stopWatching then
		stopWatching()
		stopWatching = nil
	end
	for character in hidden do
		hide(character, false)
	end
	if hiding then
		hiding:Disconnect()
		hiding = nil
	end
end

return SwapFx
