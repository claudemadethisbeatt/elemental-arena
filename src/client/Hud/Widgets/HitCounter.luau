--!strict
--[[
	The hit counter: how many hits in a row the local fighter has landed, counted only from the server's Hit events
	(Shared/HitCount: by them, not blocked). A big italic two-digit number with a small HITS label on a charcoal
	backing at the right edge of its slot, a COMBO tag from 5 hits (stronger from 10), and a slanted accent underline
	that drains over the time left for the next hit. Each counted hit pops the block; a hit that raises the tier pops it
	harder. When the combo ends the block fades out. Presentation only: nothing here changes combat.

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

-- The block, pinned to the slot's right edge (pixels before the widget's scale).
local BLOCK_W = 116
local BLOCK_H = 50
local NUMBER_SIZE = 40
local LABEL_W = 44
local UNDERLINE_H = 4
local TAG_W = 46
local TAG_H = 14
-- The charcoal backing stops above the underline, so the drain reads on its own.
local BACKING_H = BLOCK_H - UNDERLINE_H - 2
-- How much bigger the block pops on a counted hit, and on one that raises the tier.
local POP_GROW = 0.14
local TIER_GROW = 0.28
-- Seconds for the shimmer of the strongest tier to cross the number once.
local SHIMMER_PERIOD = 1.8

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

	local backing = HudKit.plate(block, "Backing")
	backing.Size = UDim2.new(1, 0, 0, BACKING_H)

	local number =
		HudKit.text(block, FACE.DISPLAY, NUMBER_SIZE, STYLE.TEXT, Enum.TextXAlignment.Right)
	number.Name = "Count"
	number.AnchorPoint = Vector2.new(1, 1)
	number.Position = UDim2.new(1, -LABEL_W, 0, BACKING_H)
	number.Size = UDim2.fromOffset(BLOCK_W - LABEL_W - 4, BACKING_H)
	-- The strongest tier's shimmer: a band of the accent's highlight across the number, off below that tier.
	local shimmer = Instance.new("UIGradient")
	shimmer.Enabled = false
	shimmer.Parent = number

	local hits =
		HudKit.text(block, FACE.TITLE, HudStyle.TEXT.TITLE, STYLE.MUTED, Enum.TextXAlignment.Left)
	hits.Name = "HitsLabel"
	hits.AnchorPoint = Vector2.new(1, 1)
	hits.Position = UDim2.new(1, -2, 0, BACKING_H - 6)
	hits.Size = UDim2.fromOffset(LABEL_W - 4, 16)
	hits.Text = "HITS"

	local tag = HudKit.slantBar(block, TAG_W, TAG_H, "ComboTag")
	tag.group.AnchorPoint = Vector2.new(1, 0)
	tag.group.Position = UDim2.new(1, -2, 0, 4)
	tag.group.Visible = false
	local tagFill = tag.layer("Fill", STYLE.TEXT)
	local tagText = HudKit.text(
		tag.group,
		FACE.LABEL,
		HudStyle.TEXT.LABEL,
		STYLE.INK,
		Enum.TextXAlignment.Center
	)
	tagText.Size = UDim2.fromScale(1, 1)
	tagText.Text = "COMBO"

	local underline = HudKit.slantBar(block, BLOCK_W - 4, UNDERLINE_H, "Window")
	underline.group.AnchorPoint = Vector2.new(1, 1)
	underline.group.Position = UDim2.fromScale(1, 1)
	underline.layer("Track", STYLE.SURFACE)
	local drain = underline.layer("Drain", STYLE.TEXT)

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
		number.TextColor3 = if tier == 2 then accent.highlight else STYLE.TEXT
		hits.TextColor3 = if tier >= 2 then STYLE.TEXT else STYLE.MUTED
		tag.group.Visible = tier >= 2
		tagFill.frame.BackgroundColor3 = if tier >= 3 then accent.highlight else accent.base
		tagText.FontFace = if tier >= 3 then FACE.DISPLAY else FACE.LABEL
		drain.frame.BackgroundColor3 = if tier >= 2 then accent.highlight else accent.base
		shimmer.Enabled = tier >= 3
		shimmer.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, accent.base),
			ColorSequenceKeypoint.new(0.5, accent.highlight),
			ColorSequenceKeypoint.new(1, accent.base),
		})
	end

	local function paintFade(fade: number)
		local plate = HudStyle.PLATE_TRANSPARENCY
		backing.BackgroundTransparency = plate + (1 - plate) * fade
		number.TextTransparency = fade
		hits.TextTransparency = fade
		tag.group.GroupTransparency = fade
		underline.group.GroupTransparency = fade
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
		local reach = math.floor(view.window * underline.span + 0.5)
		if reach ~= drawnDrain then
			drawnDrain = reach
			drain.setPixels(underline.span - reach, reach)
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
			-- The band sweeps from off the left edge to off the right, at a slow, even pace.
			local offset = math.floor((phase * 2 - 1) * intensity * 100 + 0.5) / 100
			if offset ~= drawnShimmer then
				drawnShimmer = offset
				shimmer.Offset = Vector2.new(offset, 0)
			end
		end
	end

	return { update = update }
end

return HitCounter
