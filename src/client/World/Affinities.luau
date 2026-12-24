--!strict
--[[
	What a land is to who walks there. Fire draws the embers of the Caldera to it and warms its hands in the snow; frost
	steams where it is hot; lightning jumps to the nearest lantern; the light of dawn is seen where it is dark. Only for the
	eye: nobody is faster, stronger or safer anywhere, and nothing here is known to the server.

	Shown for fighters near the camera who are left in peace: a duel, a fight or an Awakening is never decorated, and neither
	is a slide, a dash or a strike, whose own effects have the ground to themselves. Everything comes from the shared pools (Vfx/FxParts, World/FxPool) but the Templars' glow, of which there are LIGHTS.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AmbientCulling = require("./AmbientCulling")
local BiomeController = require("./BiomeController")
local CombatLock = require(ReplicatedStorage.Shared.CombatLock)
local FighterSensor = require(ReplicatedStorage.Shared.World.FighterSensor)
local FxParts = require("../Vfx/FxParts")
local FxPool = require("./FxPool")
local FxTint = require("../Vfx/FxTint")
local OwnerLook = require("../Vfx/OwnerLook")
local ProceduralAnimator = require("../Animation/ProceduralAnimator")
local Quality = require("./Quality")
local RemoteAnimator = require("../Animation/RemoteAnimator")
local Rig = require("../Feedback/Rig")
local SfxController = require("../Audio/SfxController")

export type Feeling = "Home" | "Odds"
type Someone = { nextAt: number, gestureAt: number, realm: string, beat: number }
type Glow = { light: PointLight, on: boolean, wanted: boolean }
type Ink = { core: Color3, glow: Color3 }
-- One sign of it; returns the seconds until the next.
type Sign = (
	character: Model,
	root: BasePart,
	feeling: Feeling?,
	realm: string,
	beat: number,
	ink: Ink
) -> number

local Affinities = {}

local FEELINGS: { [string]: { [string]: Feeling } } = {
	InfernoBrawler = {
		Caldera = "Home",
		Dunes = "Home",
		Flats = "Home",
		Frost = "Odds",
		Mere = "Odds",
		Cascades = "Odds",
	},
	VoltHerald = {
		Skybreak = "Home",
		Moor = "Home",
		Flats = "Home",
		Fen = "Odds",
		Mere = "Odds",
		Hollow = "Odds",
	},
	RimeWarden = {
		Frost = "Home",
		Mere = "Home",
		Cascades = "Home",
		Caldera = "Odds",
		Dunes = "Odds",
	},
	DawnTemplar = {
		Shrine = "Home",
		Vale = "Home",
		Dunes = "Home",
		Hollow = "Odds",
		Cavern = "Odds",
		Fen = "Odds",
	},
}
local GESTURE: { [string]: string } = { Home = "AtHome", Odds = "AtOdds" }
local NEAR = 70 -- studs from the camera
local MOST = 8 -- fighters looked at
local LOOK_EVERY = 0.2
local CALM = 0.9 -- settled this far before a gesture
local FIRST, AGAIN = 4, 16 -- seconds in a land before the first, and between two (half as much again by chance)
local ARC = 15 -- studs a spark jumps to a lantern
local LIGHTS, SHINE, WARMING = 3, 0.95, 0.8 -- of the Templars' glow: how many, how bright, seconds to come and go
local DARK: { [string]: boolean } = { Hollow = true, Cavern = true, Fen = true }
local WATER: { [string]: boolean } = { Mere = true, Cascades = true, Shrine = true }
local STEAM, FROST = Color3.fromRGB(232, 238, 242), Color3.fromRGB(214, 240, 255)

local people: { [Model]: Someone } = {}
local glows: { [Model]: Glow } = {}
local waited = 0
local held = false -- this player's body is somebody else's for a moment (World/Arrivals)

-- How a land is to a class, or nil when it is all one to them.
function Affinities.feeling(classId: string?, realm: string): Feeling?
	local own = FEELINGS[classId or ""]
	return if own then own[realm] else nil
end

-- The gesture that goes with it (Animation/PlaceClips), or nil.
function Affinities.gesture(classId: string?, realm: string): string?
	local feeling = Affinities.feeling(classId, realm)
	return if feeling then GESTURE[feeling] else nil
end

local function near(root: BasePart, reach: number, low: number, high: number): Vector3
	local angle, far = math.random() * math.pi * 2, reach * math.sqrt(math.random())
	return root.Position
		+ Vector3.new(
			math.cos(angle) * far,
			low + (high - low) * math.random(),
			math.sin(angle) * far
		)
end

local function mote(
	from: Vector3,
	to: Vector3,
	size: number,
	color: Color3,
	ms: number,
	waitMs: number?
)
	FxParts.show({
		shape = "Block",
		color = color,
		from = CFrame.new(from) * CFrame.Angles(math.random() * 3, math.random() * 3, 0),
		to = CFrame.new(to) * CFrame.Angles(math.random() * 6, math.random() * 6, 0),
		size = Vector3.one * size,
		grow = Vector3.one * size * 0.25,
		alpha = 0.2,
		ms = ms,
		waitMs = waitMs,
	})
end

local function hand(character: Model, root: BasePart, side: string): Vector3
	local point = Rig.point(character, side .. "Hand")
	return if point then point.WorldPosition else root.Position
end

local SIGNS: { [string]: Sign } = {
	InfernoBrawler = function(character, root, feeling, _, beat, ink)
		if feeling == "Home" then
			-- what still glows in the ground comes to him
			for i = 1, 2 do
				local from = near(root, 6, -2.8, -2)
				local to = root.Position + Vector3.new(0, 0.6, 0)
				mote(from, to, 0.15, if i == 1 then ink.core else ink.glow, 1300)
			end
			return 0.7
		elseif feeling == "Odds" then
			-- two small flames in the hands, for a breath or two
			for _, side in { "Left", "Right" } do
				local at = hand(character, root, side)
				for i = 1, 4 do
					local up = Vector3.new(math.random() * 0.4 - 0.2, 0.7 + math.random() * 0.4, 0)
					local color = if i % 2 == 0 then ink.core else ink.glow
					mote(at, at + up, 0.24 - i * 0.03, color, 420, i * 170)
				end
			end
			return if beat % 4 == 0 then 5 else 0.75
		end
		return 2
	end,
	VoltHerald = function(character, root, _, _, _, ink)
		local lamp = AmbientCulling.lampNear(root.Position, ARC)
		if not lamp then
			return 1
		end
		local from = hand(character, root, if math.random() < 0.5 then "Left" else "Right")
		-- a crooked line in four pieces, and the lantern is glad of it
		local last = from
		for i = 1, 4 do
			local stray = if i < 4
				then Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 1.6
				else Vector3.zero
			local to = from:Lerp(lamp, i / 4) + stray
			FxParts.bar(last, to, 0.07, if i % 2 == 0 then ink.core else ink.glow, 130, 0.1)
			last = to
		end
		AmbientCulling.flare(lamp, 1.5, 0.9)
		SfxController.playAtPosition("VoltIdle", lamp, { volume = 0.6 })
		return 3 + math.random() * 3
	end,
	RimeWarden = function(_, root, feeling, _, beat, _)
		if feeling == "Home" then
			mote(near(root, 3, 2.5, 4), near(root, 3, -2.6, -1.5), 0.12, FROST, 1900)
			return 0.8
		elseif feeling == "Odds" then
			FxPool.burst("Mist", root.Position + Vector3.new(0, 1.2, 0), 1, STEAM)
			if beat % 5 == 0 then
				-- an ember that came too near
				local at = near(root, 2.2, -2.4, 0)
				FxPool.burst("Dust", at, 2, STEAM)
				SfxController.playAtPosition("SteamHiss", at, { volume = 0.12, pitch = 1.3 })
			end
			return 0.9
		end
		return 2
	end,
	DawnTemplar = function(_, root, _, realm, _, ink)
		if WATER[realm] then
			-- the light finds the water, and comes back up
			local from = near(root, 5, -2.8, -2.4)
			mote(from, from + Vector3.new(0, 2.2, 0), 0.11, ink.core, 1700)
			return 0.9
		end
		return 2
	end,
}

-- Somebody to whom a place may be something: alive, on the ground of the valley, and left alone.
local function atPeace(character: Model, now: number): boolean
	local facts = CombatLock.read(character, character:GetAttribute("CombatState") ~= "Dead", now)
	facts.combatState = nil
	return CombatLock.reason(facts) == nil
end

local function gesture(character: Model, name: string): boolean
	if character == Players.LocalPlayer.Character then
		if held or ProceduralAnimator.getCalm() < CALM or ProceduralAnimator.isPlaying("") then
			return false
		end
		return ProceduralAnimator.play(name)
	elseif RemoteAnimator.calmOf(character) < CALM then
		return false
	end
	RemoteAnimator.play(character, name)
	return true
end

local function visit(character: Model, root: BasePart, now: number)
	local class = OwnerLook.classOf(character) or "InfernoBrawler"
	local realm = BiomeController.at(root.Position)
	local someone = people[character]
	if someone == nil or someone.realm ~= realm then
		someone = { nextAt = now, gestureAt = now + FIRST, realm = realm, beat = 0 }
		people[character] = someone
	end
	local feeling: Feeling? = Affinities.feeling(class, realm)
	if feeling and now >= someone.gestureAt then
		if gesture(character, GESTURE[feeling]) then
			someone.gestureAt = now + AGAIN * (1 + math.random() * 0.5)
		else
			someone.gestureAt = now + 1
		end
	end
	-- the glow stays through a move, or it would flicker; a sign waits until the move is over
	local state = character:GetAttribute("CombatState")
	local moving = state ~= nil and state ~= "Idle"
	if now >= someone.nextAt and not moving and Quality.preset.ambientParticles then
		someone.beat += 1
		local ink = FxTint.forCharacter(character)
		someone.nextAt = now + SIGNS[class](character, root, feeling, realm, someone.beat, ink)
	end
	if class == "DawnTemplar" and DARK[realm] and Quality.preset.combatLights > 0 then
		local glow = glows[character]
		if glow == nil then
			local lit = 0
			for _ in glows do
				lit += 1
			end
			if lit >= LIGHTS then
				return
			end
			local light = Instance.new("PointLight")
			light.Name = "DawnGlow"
			light.Color = FxTint.forCharacter(character).core
			light.Range, light.Brightness, light.Shadows = 18, 0, false
			light.Parent = root
			glow = { light = light, on = true, wanted = true }
			glows[character] = glow
		end
		glow.wanted = true
	end
end

function Affinities.hold(on: boolean)
	held = on
end

function Affinities.step(dt: number)
	for character, glow in glows do
		if character.Parent == nil then
			glows[character] = nil -- the light went with the body
			continue
		end
		local change = dt / WARMING * SHINE
		glow.light.Brightness =
			math.clamp(glow.light.Brightness + (if glow.on then change else -change), 0, SHINE)
		if not glow.on and glow.light.Brightness <= 0 then
			glow.light:Destroy()
			glows[character] = nil
		end
	end
	waited += dt
	local camera = workspace.CurrentCamera
	if waited < LOOK_EVERY or not camera then
		return
	end
	waited = 0
	for _, glow in glows do
		glow.wanted = false
	end
	local eye, now, server = camera.CFrame.Position, os.clock(), workspace:GetServerTimeNow()
	local seen = 0
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character and seen < MOST then
			local humanoid, root = FighterSensor.parts(character)
			if
				humanoid
				and humanoid.Health > 0
				and root
				and (root.Position - eye).Magnitude < NEAR
				and atPeace(character, server)
			then
				seen += 1
				visit(character, root, now)
			end
		end
	end
	for _, glow in glows do
		glow.on = glow.wanted
	end
	for character in people do
		if character.Parent == nil then
			people[character] = nil
		end
	end
end

-- How many are watched, and how many Templars shine.
function Affinities.count(): (number, number)
	local n, lit = 0, 0
	for _ in people do
		n += 1
	end
	for _ in glows do
		lit += 1
	end
	return n, lit
end

function Affinities.clearAll()
	for character, glow in glows do
		if character.Parent then
			glow.light:Destroy()
		end
	end
	table.clear(glows)
	table.clear(people)
	held = false
end

return Affinities
