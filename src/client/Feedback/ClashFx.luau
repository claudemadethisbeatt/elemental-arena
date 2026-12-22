--!strict
--[[
	Two attacks locked together: sparks between the two, the camera drawn in, the poses slowed, and for the two themselves a
	prompt to answer as fast as they can (the strike button, or a tap anywhere). Then one of them flies. The count is the
	server's; the bar here only shows that the taps are felt.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cinema = require("../Vfx/Cinema")
local Fighters = require("./Fighters")
local FxParts = require("../Vfx/FxParts")
local FxTint = require("../Vfx/FxTint")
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
	phase: "begin" | "end",
	a: number,
	b: number,
	kind: string,
	winner: number?,
	x: number,
	y: number,
	z: number,
	endsAt: number,
}

local ClashFx = {}

local NEAR = 140
local running: Clash? = nil
local mine = false
local taps = 0
local sparkAt = 0
local prompt: Frame? = nil
local bar: HudKit.Bar? = nil

function ClashFx.isMine(): boolean
	return mine
end

-- The strike button while locked. True when it was an answer and nothing else should come of it.
function ClashFx.tap(): boolean
	if not mine then
		return false
	end
	taps += 1
	Requests.fire("ClashRequest")
	SfxController.play("ClashSpark")
	if bar then
		bar.set(math.min(1, taps / 14))
	end
	return true
end

function ClashFx.build(parent: Instance)
	local frame =
		HudKit.plate(parent, "ClashPrompt", UDim2.fromScale(0.5, 0.62), UDim2.fromOffset(260, 64))
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Visible = false
	HudKit.label(
		frame,
		"Text",
		"STRIKE",
		28,
		Palette.GOLD,
		UDim2.fromOffset(0, 8),
		UDim2.new(1, 0, 0, 32),
		Enum.TextXAlignment.Center,
		HudKit.DISPLAY
	)
	bar = HudKit.bar(
		frame,
		"Taps",
		UDim2.fromOffset(16, 48),
		UDim2.new(1, -32, 0, 5),
		Palette.EMBER,
		Palette.GOLD
	)
	if bar then
		bar.trail.Visible = false
	end
	prompt = frame
end

local function pose(id: number, clip: string)
	local character = Fighters.characterOf(id)
	if character == Players.LocalPlayer.Character then
		ProceduralAnimator.play(clip)
	elseif character then
		RemoteAnimator.play(character, clip)
	end
end

function ClashFx.receive(clash: Clash)
	local camera = workspace.CurrentCamera
	local at = Vector3.new(clash.x, clash.y, clash.z)
	local near = camera ~= nil and (camera.CFrame.Position - at).Magnitude < NEAR
	local me = Players.LocalPlayer.UserId
	if clash.phase == "begin" then
		running = clash
		mine = clash.a == me or clash.b == me
		taps = 0
		if prompt and bar then
			prompt.Visible = mine
			bar.set(0)
		end
		for _, id in { clash.a, clash.b } do
			pose(id, if clash.kind == "beam" then "Fire3FlameUpper" else "MeleeHit4")
		end
		if near then
			Cinema.zoom(1.2)
			if mine then
				Cinema.impact()
			end
			Tempo.slow(0.16, Ms.seconds(Timings.clashMs))
			SfxController.playAtPosition("ClashLock", at)
		end
		return
	end
	running = nil
	mine = false
	if prompt then
		prompt.Visible = false
	end
	if near then
		FxParts.ring(at - Vector3.new(0, 2.6, 0), 14, Palette.TEXT, 420, 0.25)
		FxParts.ring(at, 8, Palette.GOLD, 320, 0.2, 40)
		Cinema.zoom(1)
		SfxController.playAtPosition("ClashBreak", at)
	end
	for _, id in { clash.a, clash.b } do
		pose(id, if clash.winner == id then "MeleeHit4" else "HitHeavy")
	end
end

function ClashFx.step()
	local clash = running
	if not clash then
		return
	end
	if workspace:GetServerTimeNow() > clash.endsAt + 1 then
		running, mine = nil, false -- the end never came: let go
		if prompt then
			prompt.Visible = false
		end
		return
	end
	local now = os.clock()
	if now - sparkAt < 0.05 then
		return
	end
	sparkAt = now
	local at = Vector3.new(clash.x, clash.y + 0.6, clash.z)
	for i, id in { clash.a, clash.b } do
		local tint = FxTint.forPlayer(Players:GetPlayerByUserId(id))
		local way = Vector3.new(math.random() - 0.5, math.random() * 0.9, math.random() - 0.5)
		FxParts.bar(
			at,
			at + way * (4 + i),
			0.14,
			if math.random() > 0.5 then tint.glow else tint.core,
			170
		)
	end
end

return ClashFx
