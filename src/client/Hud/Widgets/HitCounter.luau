--!strict
--[[
	The hit counter: how many hits in a row the local fighter has landed, counted only from the server's Hit events
	(Shared/HitCount: by them, not blocked). The HUD's biggest number, floating on the world with no backing: a bold
	italic two-digit count filled with the local fighter's style colors and an ink outline, a tracked HITS beside it,
	a slanted COMBO chip from 5 hits (hotter from 10), and a slanted bar in the style's highlight that drains over the
	time left for the next hit. Each counted hit pops, flashes and tilts the count; a hit that raises the tier pops it
	harder and throws a ring around it. When the combo ends it all fades out. Presentation only: nothing here changes
	combat.

	The tiers are told by more than color: tier 1 is a light number alone, tier 2 adds the COMBO chip under a full
	style gradient, tier 3 deepens the gradient, makes the chip read COMBO! and speeds up the number's shimmer.

	Everything sits beside the slot's CanvasGroup, not in it, so a pop or a tilt is never clipped; it mirrors the
	group's transparency. At rest (no combo) it is hidden and a frame of `update` writes nothing. While the layout
	editor is open an empty slot shows a sample count, so the player sees what they place; a slot the layout hides
	stays hidden (the controller owns the slot's visibility; this only draws inside it).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HitCount = require(ReplicatedStorage.Shared.HitCount)
local HudFeed = require(ReplicatedStorage.Shared.HudFeed)
local HudKit = require("../HudKit")
local HudMotion = require("../HudMotion")
local HudStyle = require("../HudStyle")
local Presentation = require(ReplicatedStorage.Shared.Presentation)

local STYLE = HudKit.STYLE
local FACE = HudKit.FACE

-- The block fills the slot's box (200 x 84 before the widget's scale; HudLayoutModel), pinned to its right edge.
local BLOCK_W = 200
local BLOCK_H = 84
-- The column right of the number: HITS over the COMBO chip.
local COLUMN_W = 84
local COLUMN_GAP = 6
local NUMBER_W = BLOCK_W - COLUMN_W - COLUMN_GAP
-- The window bar along the bottom, and the height above it that the number is centered in.
local WINDOW_H = 5
local NUMBER_H = BLOCK_H - WINDOW_H
-- The engine's largest TextSize, above TEXT.HERO: the digits fill only the middle of the text's line, so they still
-- clear the window bar at rest.
local NUMBER_SIZE = 100
local HITS_SIZE = 22
local HITS_H = 24
local TAG_H = 26
local TAG_TEXT_SIZE = 20
-- How much bigger the count pops on a counted hit, and on one that raises the tier, and its lean in degrees.
local POP_GROW = 0.12
local TIER_GROW = 0.22
local TILT = 6
-- The ring thrown on a new tier: its diameter from and to, and its stroke. At its widest it stays above the bar.
local RING_FROM = 44
local RING_TO = 72
local RING_STROKE = 3
-- Seconds for the number's gradient to rise and settle once, and how far it moves (a share of the number's
-- height): a slow breath of heat, faster and deeper at the top tier.
local SHIMMER_PERIOD = 2.8
local SHIMMER_REACH = 0.1
local TOP_PERIOD = 1.8
local TOP_REACH = 0.2
-- The gradients multiply the fill they sit on, so the fills under them are pure white.
local WHITE = Color3.new(1, 1, 1)

-- What the editor shows in an empty slot.
local PREVIEW: HitCount.View = table.freeze({
	visible = true,
	text = "07",
	tier = 2,
	pop = 1,
	window = 0.6,
	fade = 0,
})

local HitCounter = {}

function HitCounter.build(host: HudKit.Host): HudKit.Widget
	local _, group = host.register("HitCounter")
	local intensity = HudStyle.MOTION.INTENSITY

	local block = Instance.new("Frame")
	block.Name = "Block"
	block.AnchorPoint = Vector2.new(1, 0.5)
	block.Position = UDim2.fromScale(1, 0.5)
	block.Size = UDim2.fromOffset(BLOCK_W, BLOCK_H)
	block.BackgroundTransparency = 1
	block.Visible = false
	-- The slot's root, so the group's clip does not apply.
	block.Parent = group.Parent

	local center = UDim2.fromOffset(NUMBER_W / 2, NUMBER_H / 2)

	-- Under the number, so it never covers the count.
	local ring = Instance.new("Frame")
	ring.Name = "TierRing"
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = center
	ring.BackgroundTransparency = 1
	ring.Visible = false
	ring.Parent = block
	HudKit.corner(ring, UDim.new(1, 0))
	local ringStroke = HudKit.stroke(ring, WHITE, RING_STROKE, 1)

	-- The count, filled top to bottom by the style's gradient (its one UIGradient, which also carries the shimmer).
	local number = HudKit.outline(
		HudKit.text(block, FACE.DISPLAY, NUMBER_SIZE, WHITE, Enum.TextXAlignment.Center)
	)
	number.Name = "Count"
	number.AnchorPoint = Vector2.new(0.5, 0.5)
	number.Position = center
	number.Size = UDim2.fromOffset(NUMBER_W, NUMBER_SIZE)
	number.ZIndex = 2
	-- The pop grows the count about its middle.
	local popScale = Instance.new("UIScale")
	popScale.Parent = number
	local fill = Instance.new("UIGradient")
	fill.Rotation = 90
	fill.Parent = number

	-- A white copy over the count for the hit's flash; it pops and tilts with its parent.
	local flash = HudKit.text(number, FACE.DISPLAY, NUMBER_SIZE, WHITE, Enum.TextXAlignment.Center)
	flash.Name = "Flash"
	flash.Size = UDim2.fromScale(1, 1)
	flash.TextTransparency = 1

	local hits = HudKit.outline(
		HudKit.text(block, FACE.LABEL, HITS_SIZE, STYLE.TEXT, Enum.TextXAlignment.Center)
	)
	hits.Name = "HitsLabel"
	hits.AnchorPoint = Vector2.new(1, 0)
	hits.Position = UDim2.new(1, 0, 0, 16)
	hits.Size = UDim2.fromOffset(COLUMN_W, HITS_H)
	-- A TextLabel has no letter spacing, so the text carries the tracking.
	hits.Text = "H I T S"

	-- The COMBO chip: a slanted shape filled deep to base (base to highlight at the top tier), ink italic text.
	local tag = HudKit.slantBar(block, COLUMN_W, TAG_H, "ComboTag")
	tag.group.AnchorPoint = Vector2.new(1, 0)
	tag.group.Position = UDim2.new(1, 0, 0, 44)
	tag.group.Visible = false
	local tagFill = tag.layer("Fill", WHITE)
	local tagBlend = HudKit.blend(tagFill.frame, WHITE, WHITE)
	local tagText =
		HudKit.text(tag.group, FACE.DISPLAY, TAG_TEXT_SIZE, STYLE.INK, Enum.TextXAlignment.Center)
	tagText.Size = UDim2.fromScale(1, 1)

	-- The window: a slanted bar in the style's highlight over a track, draining as the gap runs out. Over everything,
	-- so nothing the pop grows can cover it: the window is information.
	local window = HudKit.slantBar(block, BLOCK_W, WINDOW_H, "Window")
	window.group.AnchorPoint = Vector2.new(1, 1)
	window.group.Position = UDim2.fromScale(1, 1)
	window.group.ZIndex = 3
	window.layer("Track", STYLE.BG, HudStyle.TRACK_TRANSPARENCY)
	local drain = window.layer("Drain", STYLE.TEXT)

	local state = HitCount.new()
	local localId = Players.LocalPlayer.UserId
	host.onEvent(function(event)
		HitCount.register(state, event, localId, workspace:GetServerTimeNow())
	end)

	-- What is drawn, so a frame where nothing moved writes nothing.
	local drawnVisible = false
	local drawnText = ""
	local drawnTier = 0
	local drawnFade = -1
	local drawnScale = 1
	local drawnTilt = 0
	local drawnFlash = 0
	local drawnRing = 0
	local drawnDrain = -1
	local drawnShimmer = -1
	local grow = POP_GROW
	local raised = false
	local lastCharacter: Model? = nil
	local lastStyle: unknown = nil
	local accent = HudKit.accent(nil)

	local function paintTier(tier: number)
		if tier >= 3 then
			-- Hotter: the hot top runs down into the deep end of the style.
			fill.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, accent.hot),
				ColorSequenceKeypoint.new(0.5, accent.base),
				ColorSequenceKeypoint.new(1, accent.deep),
			})
		elseif tier == 2 then
			fill.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, accent.hot),
				ColorSequenceKeypoint.new(0.45, accent.highlight),
				ColorSequenceKeypoint.new(1, accent.base),
			})
		else
			-- Lighter: a warm white tinted toward the highlight.
			fill.Color = ColorSequence.new(accent.hot, accent.highlight)
		end
		fill.Offset = Vector2.zero
		drawnShimmer = 0
		tag.group.Visible = tier >= 2
		tagBlend.Color = if tier >= 3
			then ColorSequence.new(accent.base, accent.highlight)
			else ColorSequence.new(accent.deep, accent.base)
		tagText.Text = if tier >= 3 then "COMBO!" else "COMBO"
		hits.TextColor3 = accent.highlight
		ringStroke.Color = accent.hot
		drain.frame.BackgroundColor3 = accent.highlight
	end

	-- `fade` is the combo's fade and the slot's own transparency together.
	local function paintFade(fade: number)
		local stroke = HudStyle.TEXT_STROKE + (1 - HudStyle.TEXT_STROKE) * fade
		number.TextTransparency = fade
		number.TextStrokeTransparency = stroke
		hits.TextTransparency = fade
		hits.TextStrokeTransparency = stroke
		tag.group.GroupTransparency = fade
		window.group.GroupTransparency = fade
	end

	local function update(ctx: HudKit.Ctx)
		local now = ctx.serverNow
		local character = ctx.character
		-- A death or a new life ends the combo (the fade still plays).
		if character ~= lastCharacter then
			lastCharacter = character
			HitCount.finish(state, now)
		elseif character and character:GetAttribute("CombatState") == "Dead" then
			HitCount.finish(state, now)
		end

		local view = HitCount.view(state, now)
		if not view.visible and host.isEditing() then
			view = PREVIEW
		end
		if not view.visible then
			if drawnVisible then
				drawnVisible = false
				block.Visible = false
			end
			return
		end
		if not drawnVisible then
			drawnVisible = true
			block.Visible = true
		end

		local styleId = if character
			then character:GetAttribute(Presentation.styleAttribute())
			else nil
		if styleId ~= lastStyle then
			lastStyle = styleId
			accent = HudKit.accent(HudFeed.element(styleId))
			drawnTier = 0
		end
		if view.text ~= drawnText then
			-- A new count: pop harder, with a ring, when it lifts the tier.
			raised = view.tier > drawnTier and drawnTier > 0
			grow = if raised then TIER_GROW else POP_GROW
			drawnText = view.text
			number.Text = view.text
			flash.Text = view.text
		end
		if view.tier ~= drawnTier then
			drawnTier = view.tier
			paintTier(view.tier)
		end
		local total = 1 - (1 - view.fade) * (1 - group.GroupTransparency)
		if total ~= drawnFade then
			drawnFade = total
			paintFade(total)
		end
		-- The window is information, so it drains whatever the motion intensity; whole pixels, so it writes only
		-- when it visibly moves.
		local reach = math.floor(view.window * window.span + 0.5)
		if reach ~= drawnDrain then
			drawnDrain = reach
			drain.setPixels(window.span - reach, reach)
		end
		if intensity <= 0 then
			return
		end
		local scale = 1 + grow * intensity * HudMotion.pulse(view.pop * HitCount.POP, HitCount.POP)
		if scale ~= drawnScale then
			drawnScale = scale
			popScale.Scale = scale
		end
		local flashed, leaned = HitCount.reaction(view.pop)
		-- Tenths of a degree and hundredths of opacity, so each writes only on a visible step.
		local tilt = math.floor(-TILT * leaned * intensity * 10 + 0.5) / 10
		if tilt ~= drawnTilt then
			drawnTilt = tilt
			number.Rotation = tilt
		end
		local bright = math.floor(flashed * intensity * (1 - total) * 100 + 0.5) / 100
		if bright ~= drawnFlash then
			drawnFlash = bright
			flash.TextTransparency = 1 - bright
		end
		local halo = if raised then (1 - view.pop) * intensity * (1 - total) else 0
		halo = math.floor(halo * 100 + 0.5) / 100
		if halo ~= drawnRing then
			drawnRing = halo
			ring.Visible = halo > 0
			ringStroke.Transparency = 1 - halo
			local side = math.floor(RING_FROM + (RING_TO - RING_FROM) * view.pop + 0.5)
			ring.Size = UDim2.fromOffset(side, side)
		end
		if view.fade == 0 then
			local top = view.tier >= 3
			local period = if top then TOP_PERIOD else SHIMMER_PERIOD
			local swing = if top then TOP_REACH else SHIMMER_REACH
			-- The gradient's stops slide up and back along its axis, in hundredths so it writes only when it moves.
			local offset = math.floor(
				math.sin((now % period) / period * 2 * math.pi) * swing * intensity * 100 + 0.5
			) / 100
			if offset ~= drawnShimmer then
				drawnShimmer = offset
				-- Both components: the gradient runs top to bottom, and the same offset on both axes moves it
				-- along that axis whichever space the engine applies Offset in (the cross axis has no effect).
				fill.Offset = Vector2.new(offset, offset)
			end
		end
	end

	return { update = update }
end

return HitCounter
