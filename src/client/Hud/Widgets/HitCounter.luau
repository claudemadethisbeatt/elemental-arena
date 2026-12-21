--!strict
--[[
	The hit counter: how many hits in a row the local fighter has landed, counted only from the server's Hit events
	(Shared/HitCount: by them, not blocked). The HUD's biggest number, floating on the world with no backing: a bold
	italic two-digit count filled with the local fighter's style colors and an ink outline, a small tracked HITS
	beside it, a slanted COMBO chip from 5 hits (hotter from 10), and a thin slanted bar in the style's highlight that
	drains over the time left for the next hit. Each counted hit pops the block; a hit that raises the tier pops it
	harder. When the combo ends the block fades out. Presentation only: nothing here changes combat.

	The tiers are told by more than color: tier 1 is a light number alone, tier 2 adds the COMBO chip under a full
	style gradient, tier 3 deepens the gradient, brightens the chip and adds a slow shimmer.

	At rest (no combo) the block is hidden and a frame of `update` writes nothing. While the layout editor is open an
	empty slot shows a sample count, so the player sees what they place; a slot the layout hides stays hidden (the
	controller owns the slot's visibility; this only draws inside it).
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

-- The block fills the slot's box (150 x 56 before the widget's scale; HudLayoutModel), pinned to its right edge.
local BLOCK_W = 150
local BLOCK_H = 56
-- The column right of the number: HITS over the COMBO chip.
local COLUMN_W = 52
local COLUMN_GAP = 4
local LABEL_SIZE = 12
local TAG_H = 16
-- The window bar along the bottom, and the number's height above it.
local WINDOW_H = 4
local NUMBER_H = BLOCK_H - WINDOW_H - 2
-- How much bigger the block pops on a counted hit, and on one that raises the tier.
local POP_GROW = 0.14
local TIER_GROW = 0.28
-- Seconds for the strongest tier's shimmer to rise and settle once, and how far it moves the gradient (a share of
-- the number's height): a slow breath of heat, not a flash.
local SHIMMER_PERIOD = 1.8
local SHIMMER_REACH = 0.15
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
	block.Parent = group
	-- The pop grows the block from its right edge, where it is pinned.
	local popScale = Instance.new("UIScale")
	popScale.Parent = block

	-- The count: the HUD's hero size, filled top to bottom by the style's gradient (its one UIGradient, which also
	-- carries the shimmer).
	local number = HudKit.outline(
		HudKit.text(block, FACE.DISPLAY, HudStyle.TEXT.HERO, WHITE, Enum.TextXAlignment.Right)
	)
	number.Name = "Count"
	number.Size = UDim2.fromOffset(BLOCK_W - COLUMN_W - COLUMN_GAP, NUMBER_H)
	local fill = Instance.new("UIGradient")
	fill.Rotation = 90
	fill.Parent = number

	local hits = HudKit.outline(
		HudKit.text(block, FACE.LABEL, LABEL_SIZE, STYLE.TEXT, Enum.TextXAlignment.Left)
	)
	hits.Name = "HitsLabel"
	hits.AnchorPoint = Vector2.new(1, 1)
	hits.Position = UDim2.new(1, 0, 0, NUMBER_H - TAG_H - 8)
	hits.Size = UDim2.fromOffset(COLUMN_W, LABEL_SIZE + 4)
	-- A TextLabel has no letter spacing, so the text carries the tracking.
	hits.Text = "H I T S"

	-- The COMBO chip: a slanted shape filled deep to base (base to highlight at the top tier), ink italic text.
	local tag = HudKit.slantBar(block, COLUMN_W, TAG_H, "ComboTag")
	tag.group.AnchorPoint = Vector2.new(1, 1)
	-- Its bottom stays above the window bar even at the peak of a tier pop (the block grows about its middle).
	tag.group.Position = UDim2.new(1, 0, 0, NUMBER_H - 4)
	tag.group.Visible = false
	local tagFill = tag.layer("Fill", WHITE)
	local tagBlend = HudKit.blend(tagFill.frame, WHITE, WHITE)
	local tagText = HudKit.text(
		tag.group,
		FACE.DISPLAY,
		HudStyle.TEXT.LABEL,
		STYLE.INK,
		Enum.TextXAlignment.Center
	)
	tagText.Size = UDim2.fromScale(1, 1)
	tagText.Text = "C O M B O"

	-- The window: a thin slanted bar in the style's highlight over a track, draining as the gap runs out. It sits on
	-- the widget's group, not the popping block, so a pop never pushes it out of the box while the combo runs.
	local window = HudKit.slantBar(group, BLOCK_W, WINDOW_H, "Window")
	window.group.AnchorPoint = Vector2.new(1, 1)
	window.group.Position = UDim2.fromScale(1, 1)
	window.group.Visible = false
	-- Over the block: at the peak of a tier pop the COMBO chip reaches it, and the window is information.
	window.group.ZIndex = 2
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
	local drawnDrain = -1
	local drawnShimmer = -1
	local grow = POP_GROW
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
		drain.frame.BackgroundColor3 = accent.highlight
	end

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
				window.group.Visible = false
			end
			return
		end
		if not drawnVisible then
			drawnVisible = true
			block.Visible = true
			window.group.Visible = true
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
			-- A new count: pop harder when it lifts the tier.
			grow = if view.tier > drawnTier and drawnTier > 0 then TIER_GROW else POP_GROW
			drawnText = view.text
			number.Text = view.text
		end
		if view.tier ~= drawnTier then
			drawnTier = view.tier
			paintTier(view.tier)
		end
		if view.fade ~= drawnFade then
			drawnFade = view.fade
			paintFade(view.fade)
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
		if view.tier >= 3 and view.fade == 0 then
			local phase = (now % SHIMMER_PERIOD) / SHIMMER_PERIOD
			-- The gradient's stops slide up and back along its axis, in hundredths so it writes only when it moves.
			local offset = math.floor(
				math.sin(phase * 2 * math.pi) * SHIMMER_REACH * intensity * 100 + 0.5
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
