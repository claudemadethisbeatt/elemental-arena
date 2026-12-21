--!strict
--[[
	The hit counter: how many hits in a row the local fighter has landed, counted only from the server's Hit events
	(Shared/HitCount: by them, not blocked). The HUD's biggest number, floating on the world with no backing: the
	count, HITS under it (HIT COMBO from 5, HIT COMBO! from 10, the number turning gold there), and a thin bar that
	drains over the time left for the next hit. Each counted hit pops and flashes the count; a hit that raises the
	tier pops it harder. When the combo ends it all fades out. Presentation only: nothing here changes combat.

	Everything sits beside the slot's CanvasGroup, not in it, so a pop is never clipped; it mirrors the group's
	transparency. At rest (no combo) it is hidden and a frame of `update` writes nothing. While the layout editor is
	open an empty slot shows a sample count, so the player sees what they place; a slot the layout hides stays hidden
	(the controller owns the slot's visibility; this only draws inside it).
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

-- The block sits in the slot's box (200 x 84 before the widget's scale; HudLayoutModel), pinned to its right edge:
-- the number, its words and the window bar, on one left edge.
local BLOCK_W, BLOCK_H = 120, 84
local NUMBER_SIZE, NUMBER_H = 64, 58
local WORDS_SIZE, WORDS_H = 16, 18
local WINDOW_H = 4
-- How much bigger the count pops on a counted hit, and on one that raises the tier.
local POP_GROW = 0.12
local TIER_GROW = 0.22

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

	local number = HudKit.outline(HudKit.text(block, FACE.NUMBER, NUMBER_SIZE, STYLE.TEXT))
	number.Name = "Count"
	-- Anchored at its middle, so the pop grows it in place.
	number.AnchorPoint = Vector2.new(0.5, 0.5)
	number.Position = UDim2.fromOffset(BLOCK_W / 4, NUMBER_H / 2)
	number.Size = UDim2.fromOffset(BLOCK_W / 2, NUMBER_H)
	local popScale = Instance.new("UIScale")
	popScale.Parent = number

	-- A white copy over the count for the hit's flash; it pops with its parent.
	local flash = HudKit.text(number, FACE.NUMBER, NUMBER_SIZE, Color3.new(1, 1, 1))
	flash.Name = "Flash"
	flash.Size = UDim2.fromScale(1, 1)
	flash.TextTransparency = 1

	local words = HudKit.outline(HudKit.text(block, FACE.TITLE, WORDS_SIZE, STYLE.TEXT))
	words.Name = "HitsLabel"
	words.Position = UDim2.fromOffset(0, NUMBER_H)
	words.Size = UDim2.fromOffset(BLOCK_W, WORDS_H)

	-- The window: a bar in the style's highlight over a track, draining as the gap runs out.
	local window = HudKit.slantBar(block, BLOCK_W, WINDOW_H, "Window")
	window.group.Position = UDim2.fromOffset(0, NUMBER_H + WORDS_H + 4)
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
	local drawnFlash = 0
	local drawnDrain = -1
	local grow = POP_GROW
	local lastCharacter: Model? = nil
	local lastStyle: unknown = nil
	local accent = HudKit.accent(nil)

	local function paintTier(tier: number)
		number.TextColor3 = if tier >= 3 then accent.highlight else STYLE.TEXT
		words.Text = if tier >= 3 then "HIT COMBO!" elseif tier == 2 then "HIT COMBO" else "HITS"
		words.TextColor3 = if tier >= 2 then accent.highlight else STYLE.TEXT
		drain.frame.BackgroundColor3 = accent.highlight
	end

	-- `fade` is the combo's fade and the slot's own transparency together.
	local function paintFade(fade: number)
		local stroke = HudStyle.TEXT_STROKE + (1 - HudStyle.TEXT_STROKE) * fade
		number.TextTransparency = fade
		number.TextStrokeTransparency = stroke
		words.TextTransparency = fade
		words.TextStrokeTransparency = stroke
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
			-- A new count: pop harder when it lifts the tier.
			grow = if view.tier > drawnTier and drawnTier > 0 then TIER_GROW else POP_GROW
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
			drain.setPixels(0, reach)
		end
		if intensity <= 0 then
			return
		end
		local scale = 1 + grow * intensity * HudMotion.pulse(view.pop * HitCount.POP, HitCount.POP)
		if scale ~= drawnScale then
			drawnScale = scale
			popScale.Scale = scale
		end
		local bright = math.floor(HitCount.flash(view.pop) * intensity * (1 - total) * 100 + 0.5)
			/ 100
		if bright ~= drawnFlash then
			drawnFlash = bright
			flash.TextTransparency = 1 - bright
		end
	end

	return { update = update }
end

return HitCounter
