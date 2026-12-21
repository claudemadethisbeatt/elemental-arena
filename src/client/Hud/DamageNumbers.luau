--!strict
--[[
	Floating damage numbers: a small number that rises and fades over a fighter when a Hit event involves the local
	player (dealt by them, or taken by them), from the server's published amount only. Bold italic with an ink outline,
	so it reads over a bright sky or a fire. Dealt damage is off-white, a big dealt hit is larger and in the local
	fighter's style highlight, damage taken is health red, a blocked hit is a small muted tracked BLOCK
	(Hud/DamageNumberModel decides which and what). Each tone also differs in size or text, not by color alone.

	A fixed pool of BillboardGuis made at start, reused oldest first, with at most DamageNumberModel.PER_SECOND new
	numbers a second, so a crowded fight never floods the screen. They sit under PlayerGui (a BillboardGui does not
	draw inside the HUD's ScreenGui) and this module owns them: `destroy` removes every one when the HUD stops. Not a
	layout widget: it has no slot, so the layout editor does not place or hide it. When no number is alive a frame of
	`update` writes nothing.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DamageNumberModel = require("./DamageNumberModel")
local Fighters = require("../Feedback/Fighters")
local HudFeed = require(ReplicatedStorage.Shared.HudFeed)
local HudKit = require("./HudKit")
local HudMotion = require("./HudMotion")
local HudStyle = require("./HudStyle")
local Presentation = require(ReplicatedStorage.Shared.Presentation)

-- The hook for a future player setting: false turns the numbers off (nothing is built, nothing listens).
local ENABLED = true

local STYLE = HudKit.STYLE
local FACE = HudKit.FACE

-- Studs above the fighter's head a number starts at, how far it rises, and the side step between consecutive pool
-- slots so numbers landing together do not sit on top of each other.
local START_HEIGHT = 2.4
local RISE_STUDS = 1.6
local SIDE_STEP = 0.8
-- How much bigger a number starts before it settles (scaled by the motion intensity).
local POP_GROW = 0.35
-- The ink outline at full strength (the HUD's floating-text outline).
local OUTLINE = HudStyle.TEXT_STROKE
-- Text sizes by tone. A big hit is a quarter larger than a plain one, BLOCK about half. These may belong in
-- HudStyle.TEXT if another widget needs them.
local BIG_SIZE = 28
local BLOCK_SIZE = 12

type Slot = {
	gui: BillboardGui,
	label: TextLabel,
	scale: UIScale,
	side: number,
	-- What it floats over while it lives (the BillboardGui keeps its Adornee until the slot is reused).
	part: BasePart?,
	startedAt: number,
	live: boolean,
	drawnFade: number,
}

local DamageNumbers = {}

-- The part a number floats over: the head, or the model's primary part (a training dummy may have no head).
local function anchorOf(model: Model): BasePart?
	local head = model:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		return head
	end
	return model.PrimaryPart
end

function DamageNumbers.build(host: HudKit.Host, parent: Instance): HudKit.Widget
	if not ENABLED then
		return { update = function() end }
	end
	local intensity = HudStyle.MOTION.INTENSITY
	local takenColor = HudKit.color(HudStyle.HEALTH.LOW)

	local pool: { Slot } = {}
	for index = 1, DamageNumberModel.POOL do
		local gui = Instance.new("BillboardGui")
		gui.Name = "DamageNumber"
		gui.Size = UDim2.fromOffset(96, 32)
		gui.AlwaysOnTop = true
		gui.LightInfluence = 0
		gui.MaxDistance = 150
		-- Kept across lives: the pool is made once, and a respawn must not take it away.
		gui.ResetOnSpawn = false
		gui.Enabled = false
		gui.Parent = parent
		local label = HudKit.text(
			gui,
			FACE.DISPLAY,
			HudStyle.TEXT.DISPLAY,
			STYLE.TEXT,
			Enum.TextXAlignment.Center
		)
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		label.Position = UDim2.fromScale(0.5, 0.5)
		label.Size = UDim2.fromScale(1, 1)
		HudKit.outline(label)
		local scale = Instance.new("UIScale")
		scale.Parent = label
		table.insert(pool, {
			gui = gui,
			label = label,
			scale = scale,
			-- -1, 0, 1, -1, ...: neighbors in the pool start apart.
			side = ((index - 1) % 3 - 1) * SIDE_STEP,
			part = nil,
			startedAt = 0,
			live = false,
			drawnFade = -1,
		})
	end

	local state = DamageNumberModel.new()
	local live = 0
	local localId = Players.LocalPlayer.UserId

	-- A big hit wears the local fighter's style highlight, read from the style they have now (cached by style id).
	local lastStyle: unknown = nil
	local highlight = HudKit.accent(nil).highlight
	local function bigColor(): Color3
		local character = Players.LocalPlayer.Character
		local styleId = if character
			then character:GetAttribute(Presentation.styleAttribute())
			else nil
		if styleId ~= lastStyle then
			lastStyle = styleId
			highlight = HudKit.accent(HudFeed.element(styleId)).highlight
		end
		return highlight
	end

	host.onEvent(function(event)
		local label = DamageNumberModel.label(event, localId)
		if not label then
			return
		end
		local model = Fighters.characterOf(label.who)
		local part = if model then anchorOf(model) else nil
		if not part then
			return
		end
		local now = workspace:GetServerTimeNow()
		local index = DamageNumberModel.admit(state, now)
		if not index then
			return
		end
		local slot = pool[index]
		if not slot.live then
			live += 1
		end
		slot.live = true
		slot.startedAt = now
		slot.drawnFade = -1
		local tone = label.tone
		slot.label.Text = label.text
		slot.label.TextColor3 = if tone == "taken"
			then takenColor
			elseif tone == "block" then STYLE.MUTED
			elseif tone == "big" then bigColor()
			else STYLE.TEXT
		slot.label.FontFace = if tone == "block" then FACE.LABEL else FACE.DISPLAY
		slot.label.TextSize = if tone == "block"
			then BLOCK_SIZE
			elseif tone == "big" then BIG_SIZE
			else HudStyle.TEXT.DISPLAY
		slot.part = part
		slot.gui.Adornee = part
		slot.gui.StudsOffset = Vector3.new(slot.side, START_HEIGHT, 0)
		slot.gui.Enabled = true
	end)

	local function update(ctx: HudKit.Ctx)
		if live == 0 then
			return
		end
		for _, slot in pool do
			if not slot.live then
				continue
			end
			local motion = DamageNumberModel.motion(ctx.serverNow - slot.startedAt)
			-- A number whose fighter left the world ends with it.
			local part = slot.part
			if not (motion.alive and part and part:IsDescendantOf(workspace)) then
				slot.live = false
				slot.part = nil
				live -= 1
				slot.gui.Enabled = false
				continue
			end
			if motion.fade ~= slot.drawnFade then
				slot.drawnFade = motion.fade
				slot.label.TextTransparency = motion.fade
				slot.label.TextStrokeTransparency = OUTLINE + (1 - OUTLINE) * motion.fade
			end
			if intensity > 0 then
				slot.gui.StudsOffset =
					Vector3.new(slot.side, START_HEIGHT + RISE_STUDS * intensity * motion.rise, 0)
				local scale = 1 + POP_GROW * intensity * HudMotion.pulse(motion.pop, 1)
				if scale ~= slot.scale.Scale then
					slot.scale.Scale = scale
				end
			end
		end
	end

	return {
		update = update,
		destroy = function()
			for _, slot in pool do
				slot.gui:Destroy()
			end
			table.clear(pool)
			live = 0
		end,
	}
end

return DamageNumbers
