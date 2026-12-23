--!strict
--[[
	Two attacks locked together. Each fighter drives a beam of their own light into the point where they meet, a small sun
	that is pushed toward whoever is losing; it throws sparks, a ring every half second, and light on everything near. For
	the two themselves there is a prompt and a bar that shows the same point: strike as fast as you can, or hold the button
	for a slower, steady push. Then one of them flies.

	The count, the point and the end are the server's (Server/ClashService): this draws the last it was told, and lets go
	by itself if the end never comes.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CameraFx = require("../Vfx/CameraFx")
local Cinema = require("../Vfx/Cinema")
local Fighters = require("./Fighters")
local FxParts = require("../Vfx/FxParts")
local FxTint = require("../Vfx/FxTint")
local GroundFx = require("../Vfx/GroundFx")
local HudKit = require("../Hud/HudKit")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Palette = require("../Hud/Palette")
local ProceduralAnimator = require("../Animation/ProceduralAnimator")
local RemoteAnimator = require("../Animation/RemoteAnimator")
local Requests = require("../Requests")
local SfxController = require("../Audio/SfxController")
local Tempo = require("../Animation/Tempo")
local Timings = require(ReplicatedStorage.Shared.Config.Timings)

export type Clash = {
	-- "off": one of the two is gone, and only `a`, `b` and `kind` are told
	phase: "begin" | "tug" | "end" | "off",
	a: number,
	b: number,
	kind: string,
	winner: number?,
	lean: number?, -- -1 at a, 1 at b
	x: number?,
	y: number?,
	z: number?,
	endsAt: number?,
}

local ClashFx = {}

local NEAR = 140
local HOLD_EVERY_MS = 170 -- a held button answers this often
local SPARK_EVERY, RING_EVERY = 0.05, 0.5
local BAR = Vector2.new(320, 8)

local running: Clash? = nil
local mine = false
local holding = false
local heldAt = 0
local lean, shownLean = 0, 0
local sparkAt, ringAt = 0, 0
local prompt: Frame? = nil
local fill: Frame? = nil
local knob: Frame? = nil
local lamp: Part? = nil

function ClashFx.isMine(): boolean
	return mine
end

local function answer()
	heldAt = os.clock()
	Requests.fire("ClashRequest")
	SfxController.play("ClashSpark")
	CameraFx.kick(-0.6)
end

-- The strike button while locked. True when it was an answer and nothing else should come of it.
function ClashFx.tap(): boolean
	if not mine then
		return false
	end
	holding = true
	answer()
	return true
end

-- The strike button let go.
function ClashFx.letGo()
	holding = false
end

function ClashFx.build(parent: Instance)
	local frame =
		HudKit.plate(parent, "ClashPrompt", UDim2.fromScale(0.5, 0.66), UDim2.fromOffset(352, 78))
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Visible = false
	HudKit.label(
		frame,
		"Text",
		"STRIKE",
		26,
		Palette.GOLD,
		UDim2.fromOffset(0, 6),
		UDim2.new(1, 0, 0, 30),
		Enum.TextXAlignment.Center,
		HudKit.DISPLAY
	)
	HudKit.label(
		frame,
		"How",
		"Tap fast, or hold",
		12,
		Palette.MUTED,
		UDim2.fromOffset(0, 35),
		UDim2.new(1, 0, 0, 14),
		Enum.TextXAlignment.Center
	)
	-- the player is always on the left: what is lit is theirs
	local track = HudKit.frame(
		frame,
		"Tug",
		UDim2.new(0.5, 0, 0, 58),
		UDim2.fromOffset(BAR.X, BAR.Y),
		Palette.ASH,
		0.2
	)
	track.AnchorPoint = Vector2.new(0.5, 0)
	HudKit.corner(track, 4)
	local lit = HudKit.frame(track, "Mine", UDim2.new(), UDim2.fromScale(0.5, 1), Palette.GOLD, 0)
	HudKit.corner(lit, 4)
	local point = HudKit.frame(
		track,
		"Point",
		UDim2.fromScale(0.5, 0.5),
		UDim2.fromOffset(14, 14),
		Palette.TEXT,
		0
	)
	point.AnchorPoint = Vector2.new(0.5, 0.5)
	HudKit.corner(point, 7)
	prompt, fill, knob = frame, lit, point
end

local function pose(id: number, clip: string)
	local character = Fighters.characterOf(id)
	if character == Players.LocalPlayer.Character then
		ProceduralAnimator.play(clip)
	elseif character then
		RemoteAnimator.play(character, clip)
	end
end

local function chestOf(id: number): Vector3?
	local character = Fighters.characterOf(id)
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position + Vector3.new(0, 0.6, 0) else nil
end

local function dark()
	if lamp then
		lamp:Destroy()
		lamp = nil
	end
end

local function letGo()
	running, mine, holding = nil, false, false
	lean, shownLean = 0, 0
	if prompt then
		prompt.Visible = false
	end
	dark()
end

local function isNear(at: Vector3): boolean
	local camera = workspace.CurrentCamera
	return camera ~= nil and (camera.CFrame.Position - at).Magnitude < NEAR
end

local function blast(clash: Clash, at: Vector3)
	local heavy = clash.kind == "beam"
	local ground = GroundFx.groundPoint(at) + Vector3.new(0, 0.2, 0)
	local size = if heavy then 20 else 12
	FxParts.ring(ground, size, Palette.TEXT, 460, 0.45)
	FxParts.ring(ground, size * 0.6, Palette.GOLD, 340, 0.4, 40)
	local winner = clash.winner
	if winner then
		-- along the way the loser goes, in the winner's light
		local from = chestOf(winner)
		local to = chestOf(if winner == clash.a then clash.b else clash.a)
		local tint = FxTint.forPlayer(Players:GetPlayerByUserId(winner))
		if from and to and (to - from).Magnitude > 0.5 then
			local way = (to - from).Unit
			for i = 1, if heavy then 14 else 7 do
				local off =
					Vector3.new(math.random() - 0.5, math.random() * 0.8, math.random() - 0.5)
				FxParts.bar(
					at + off,
					at + way * (9 + i % 5 * 3) + off * 7,
					if heavy then 0.4 else 0.22,
					if i % 2 == 0 then tint.core else tint.glow,
					320,
					0.05,
					i * 8
				)
			end
		end
		if heavy then
			GroundFx.crack(at, 1.8, tint.glow)
		end
	end
	Cinema.zoom(1)
	SfxController.playAtPosition("ClashBreak", at)
	if heavy then
		SfxController.playAtPosition("ImpactBass", at)
	end
	if mine then
		Cinema.edge(0.6, 0.3)
		CameraFx.impact(if heavy then 1.3 else 0.8)
	end
end

function ClashFx.receive(clash: Clash)
	if clash.phase == "off" then
		local now = running
		if now and now.a == clash.a and now.b == clash.b then
			letGo()
		end
		return
	end
	local at = Vector3.new(clash.x or 0, clash.y or 0, clash.z or 0)
	local me = Players.LocalPlayer.UserId
	local own = clash.a == me or clash.b == me
	if clash.phase == "tug" then
		local now = running
		if now and now.a == clash.a and now.b == clash.b then
			lean = clash.lean or 0
		end
		return
	end
	if clash.phase == "begin" then
		if running and mine and not own then
			return -- one's own is the one to look at
		end
		running, mine, holding = clash, own, false
		lean, shownLean = 0, 0
		if prompt then
			prompt.Visible = own
		end
		for _, id in { clash.a, clash.b } do
			pose(id, if clash.kind == "beam" then "Fire3FlameUpper" else "MeleeHit4")
		end
		if isNear(at) then
			Cinema.zoom(1.2)
			if own then
				Cinema.impact()
			end
			Tempo.slow(
				0.16,
				Ms.seconds(if clash.kind == "beam" then Timings.clashHeavyMs else Timings.clashMs)
			)
			SfxController.playAtPosition("ClashLock", at)
		end
		return
	end
	if isNear(at) then
		blast(clash, at)
	end
	for _, id in { clash.a, clash.b } do
		pose(id, if clash.winner == id then "MeleeHit4" else "HitHeavy")
	end
	local now = running
	if now and now.a == clash.a and now.b == clash.b then
		letGo()
	end
end

local function lampAt(at: Vector3, color: Color3, bright: number)
	local ball: Part
	if lamp then
		ball = lamp
	else
		local part = Instance.new("Part")
		part.Name = "ClashLight"
		part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow =
			true, false, false, false, false
		part.Shape = Enum.PartType.Ball
		part.Material = Enum.Material.Neon
		part.Transparency = 0.1
		local light = Instance.new("PointLight")
		light.Range = 18
		light.Parent = part
		part.Parent = workspace
		lamp = part
		ball = part
	end
	ball.CFrame = CFrame.new(at)
	ball.Size = Vector3.one * bright * 1.2
	ball.Color = color
	local light = ball:FindFirstChildOfClass("PointLight")
	if light then
		light.Color = color
		light.Brightness = bright * 1.6
	end
end

function ClashFx.step(dt: number)
	local clash = running
	if not clash then
		return
	end
	if workspace:GetServerTimeNow() > (clash.endsAt or 0) + 1 then
		letGo() -- the end never came
		return
	end
	local now = os.clock()
	if mine and holding and now - heldAt > Ms.seconds(HOLD_EVERY_MS) then
		answer()
	end
	shownLean += (lean - shownLean) * math.min(1, dt * 12)
	if mine and fill and knob then
		local share = 0.5
			+ 0.5 * (if clash.a == Players.LocalPlayer.UserId then shownLean else -shownLean)
		fill.Size = UDim2.fromScale(share, 1)
		knob.Position = UDim2.fromScale(share, 0.5)
	end
	if now - sparkAt < SPARK_EVERY then
		return
	end
	sparkAt = now
	local a, b = chestOf(clash.a), chestOf(clash.b)
	local middle = Vector3.new(clash.x or 0, clash.y or 0, clash.z or 0)
	if not (a and b) or not isNear(middle) then
		dark()
		return
	end
	-- never quite inside either of them
	local at = a:Lerp(b, 0.5 + shownLean * 0.38)
	local heavy = clash.kind == "beam"
	local colors: { FxTint.Tint } = {
		FxTint.forPlayer(Players:GetPlayerByUserId(clash.a)),
		FxTint.forPlayer(Players:GetPlayerByUserId(clash.b)),
	}
	for i, from in { a, b } do
		local tint = colors[i]
		local wide = (if heavy then 0.7 else 0.32) * (0.8 + math.random() * 0.4)
		FxParts.bar(from, at, wide, tint.glow, 90, 0.2)
		FxParts.bar(from, at, wide * 0.4, tint.core, 90, 0)
		local way = Vector3.new(math.random() - 0.5, math.random() * 0.9, math.random() - 0.5)
		FxParts.bar(
			at,
			at + way * (4 + i),
			0.14,
			if math.random() > 0.5 then tint.glow else tint.core,
			170
		)
	end
	lampAt(
		at,
		colors[1].core:Lerp(colors[2].core, 0.5 - shownLean * 0.5),
		(if heavy then 1.7 else 1) * (0.85 + math.random() * 0.3)
	)
	if now - ringAt > RING_EVERY then
		ringAt = now
		FxParts.ring(
			GroundFx.groundPoint(at) + Vector3.new(0, 0.2, 0),
			if heavy then 9 else 6,
			colors[if shownLean >= 0 then 1 else 2].glow,
			420,
			0.6
		)
		if mine then
			CameraFx.shake(0.25, 0.4)
		end
	end
end

return ClashFx
