--!strict
--[[
	Where a blow came from: a thin bright arc on a ring round the middle of the screen, on the side its sender stands, seen
	from the camera. It follows the camera while it lasts, is gone in under a second, and there are never more than a few:
	another blow from the same fighter lights theirs again. The middle of the screen stays free.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudKit = require("../HudKit")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Palette = require("../Palette")
local Presentation = require(ReplicatedStorage.Shared.Presentation)

export type DamageArc = {
	step: (dt: number) -> (),
	onEvent: (Presentation.Event, characterOf: (id: number) -> Model?) -> (),
}

local DamageArc = {}

DamageArc.MOST = 4
DamageArc.LIFE_MS = 850
DamageArc.RADIUS = 96 -- pixels from the middle
local PIECES = 7
local SPREAD = 38 -- degrees from one end to the other
local HOLD = 0.35 -- of its life at full strength

type Arc = {
	frame: Frame,
	pieces: { Frame },
	from: Vector3,
	by: number?,
	left: number, -- 1 lit .. 0 gone
	strong: number,
}

-- Degrees clockwise from straight ahead to `from`, for a camera at `eye` that looks along `look`.
function DamageArc.bearing(look: Vector3, eye: Vector3, from: Vector3): number
	local flat, away = look * Vector3.new(1, 0, 1), (from - eye) * Vector3.new(1, 0, 1)
	if flat.Magnitude < 1e-3 or away.Magnitude < 1e-3 then
		return 0
	end
	local ahead = flat:Dot(away)
	local right = flat.X * away.Z - flat.Z * away.X
	return math.deg(math.atan2(right, ahead))
end

function DamageArc.build(parent: Instance): DamageArc
	local ring = HudKit.frame(parent, "DamageArcs", UDim2.fromScale(0.5, 0.5), UDim2.new())
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	local arcs: { Arc } = {}
	for i = 1, DamageArc.MOST do
		local frame = HudKit.frame(
			ring,
			"Arc" .. i,
			UDim2.fromScale(0.5, 0.5),
			UDim2.fromOffset(DamageArc.RADIUS * 2, DamageArc.RADIUS * 2)
		)
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.Visible = false
		local pieces: { Frame } = {}
		local each = SPREAD / PIECES
		for k = 1, PIECES do
			local turn = math.rad((k - (PIECES + 1) / 2) * each)
			local long = 2 * DamageArc.RADIUS * math.tan(math.rad(each) / 2) + 1
			-- thickest in the middle, where it points
			local thick = 5 - math.abs(k - (PIECES + 1) / 2)
			local piece = HudKit.frame(
				frame,
				"Piece" .. k,
				UDim2.new(
					0.5,
					math.sin(turn) * DamageArc.RADIUS,
					0.5,
					-math.cos(turn) * DamageArc.RADIUS
				),
				UDim2.fromOffset(long, thick),
				Palette.CRIMSON,
				0
			)
			piece.AnchorPoint = Vector2.new(0.5, 0.5)
			piece.Rotation = math.deg(turn)
			pieces[k] = piece
		end
		arcs[i] =
			{ frame = frame, pieces = pieces, from = Vector3.zero, by = nil, left = 0, strong = 1 }
	end

	local function place(arc: Arc)
		local camera = workspace.CurrentCamera
		if camera then
			arc.frame.Rotation =
				DamageArc.bearing(camera.CFrame.LookVector, camera.CFrame.Position, arc.from)
		end
		-- held, then gone
		local shown = math.clamp(arc.left / (1 - HOLD), 0, 1) * arc.strong
		for _, piece in arc.pieces do
			piece.BackgroundTransparency = 1 - shown
		end
	end

	return {
		onEvent = function(event, characterOf)
			if
				event.kind ~= "Hit"
				or event.who ~= Players.LocalPlayer.UserId
				or type(event.by) ~= "number"
				or event.by == event.who
				or not ((event.amount or 0) > 0)
			then
				return
			end
			local sender = characterOf(event.by :: number)
			if not sender then
				return
			end
			-- theirs again, else a free one, else the oldest
			local chosen = arcs[1]
			for _, arc in arcs do
				if arc.left > 0 and arc.by == event.by then
					chosen = arc
					break
				elseif arc.left < chosen.left then
					chosen = arc
				end
			end
			chosen.by = event.by :: number
			chosen.from = sender:GetPivot().Position
			chosen.left = 1
			chosen.strong = if event.blocked == true then 0.6 else 1
			local color = if event.blocked == true then Palette.GOLD else Palette.FLAME
			for k, piece in chosen.pieces do
				piece.BackgroundColor3 = if k == (PIECES + 1) / 2 then Palette.TEXT else color
			end
			chosen.frame.Visible = true
			place(chosen)
		end,
		step = function(dt)
			for _, arc in arcs do
				if arc.left > 0 then
					arc.left = math.max(0, arc.left - dt / Ms.seconds(DamageArc.LIFE_MS))
					arc.frame.Visible = arc.left > 0
					place(arc)
				end
			end
		end,
	}
end

return DamageArc
