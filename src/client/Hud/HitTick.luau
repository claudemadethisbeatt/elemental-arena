--!strict
--[[
	Four short strokes round the middle of the screen as a blow lands. Between the fist and the server's word there is a
	round trip, so a swing whose reach held somebody at the moment it strikes is ticked at once, faintly; the server's Hit
	then lights it fully, or it simply fades. It is paint: the same rule the server uses (Shared/Hit), asked about what this
	screen sees, and nothing is sent or decided by it. The very middle is never covered.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatActions = require("../CombatActions")
local ConserveMotion = require("../Settings/ConserveMotion")
local Fighters = require("../Feedback/Fighters")
local Hit = require(ReplicatedStorage.Shared.Hit)
local HudKit = require("./HudKit")
local Palette = require("./Palette")
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local Tokens = require("./Tokens")

export type HitTick = { step: (dt: number) -> (), onEvent: (Presentation.Event) -> () }

local HitTick = {}

HitTick.CLEAR = 7 -- pixels round the middle that nothing touches
HitTick.LIFE = 0.2 -- seconds
HitTick.GUESS = 0.45 -- how strongly a blow is shown before the server has spoken
local LONG = 8
local OPEN = 4 -- how far the strokes jump out and come back

-- Would a swing of this reach, from here, find somebody on this screen?
function HitTick.reaches(character: Model, volume: Hit.Volume): boolean
	local root = character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return false
	end
	local targets: { Hit.Target } = {}
	for i, other in Fighters.all() do
		local body = other:FindFirstChild("HumanoidRootPart")
		if other ~= character and body and body:IsA("BasePart") then
			local at = body.Position
			table.insert(targets, {
				id = i,
				position = { x = at.X, y = at.Y, z = at.Z },
				alive = other:GetAttribute("CombatState") ~= "Dead"
					and other:GetAttribute("Invulnerable") ~= true,
			})
		end
	end
	local at, look = root.Position, root.CFrame.LookVector
	return #Hit.select(
		{ x = at.X, y = at.Y, z = at.Z },
		{ x = look.X, y = look.Y, z = look.Z },
		targets,
		volume,
		1,
		-1
	) > 0
end

function HitTick.build(parent: Instance): HitTick
	local frame = HudKit.frame(parent, "HitTick", UDim2.fromScale(0.5, 0.5), UDim2.new())
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	local strokes: { { bar: Frame, x: number, y: number } } = {}
	for _, x in { -1, 1 } do
		for _, y in { -1, 1 } do
			local bar = HudKit.frame(
				frame,
				"Stroke",
				UDim2.new(),
				UDim2.fromOffset(LONG, Tokens.ICON_STROKE),
				Palette.TEXT,
				1
			)
			bar.AnchorPoint = Vector2.new(0.5, 0.5)
			bar.Rotation = 45 * x * y
			table.insert(strokes, { bar = bar, x = x, y = y })
		end
	end
	local left, strong = 0, 0

	local function draw()
		local share = math.max(0, left)
		local jump = if ConserveMotion.isOn() then 0 else OPEN * share
		-- along the diagonal: half a stroke past what must stay free
		local out = (HitTick.CLEAR + LONG / 2 + jump) * 0.7071
		for _, stroke in strokes do
			stroke.bar.Position = UDim2.fromOffset(stroke.x * out, stroke.y * out)
			stroke.bar.BackgroundTransparency = 1 - strong * math.min(1, share * 1.6)
		end
		frame.Visible = share > 0
	end
	local function light(strength: number, color: Color3)
		-- a guess never dims what the server has confirmed
		if strength < strong and left > 0.4 then
			return
		end
		left, strong = 1, strength
		for _, stroke in strokes do
			stroke.bar.BackgroundColor3 = color
		end
		draw()
	end
	draw()

	CombatActions.onSwing(function(volume, after)
		task.delay(after, function()
			local character = Players.LocalPlayer.Character
			if character and HitTick.reaches(character, volume) then
				light(HitTick.GUESS, Palette.TEXT)
			end
		end)
	end)

	return {
		onEvent = function(event)
			if
				event.kind == "Hit"
				and event.by == Players.LocalPlayer.UserId
				and event.who ~= event.by
				and event.blocked ~= true
				and (event.amount or 0) > 0
			then
				light(
					1,
					if event.lethal == true
						then Palette.CRIMSON
						elseif (event.amount or 0) >= 9 then Palette.GOLD
						else Palette.TEXT
				)
			end
		end,
		step = function(dt)
			if left > 0 then
				left -= dt / HitTick.LIFE
				draw()
			end
		end,
	}
end

return HitTick
