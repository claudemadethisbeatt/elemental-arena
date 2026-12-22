--!strict
--[[
	Four small corners round the fighter in front of the camera, or closed tight round the one the player holds on to. Off
	until switched on in the settings; holding on to somebody always shows it. It measures the target on the screen each
	frame and draws nothing else.
]]

local HudKit = require("./HudKit")
local Palette = require("./Palette")
local SettingsStore = require("../Settings/SettingsStore")
local SoftTarget = require("../Feedback/SoftTarget")
local Tokens = require("./Tokens")

local Reticle = {}

local ARM = 8

function Reticle.build(parent: Instance): (dt: number) -> ()
	local frame = HudKit.frame(parent, "Reticle", UDim2.new(), UDim2.fromOffset(40, 60))
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Visible = false
	local arms: { Frame } = {}
	for _, x in { 0, 1 } do
		for _, y in { 0, 1 } do
			for _, flat in { true, false } do
				local arm = HudKit.frame(
					frame,
					"Arm",
					UDim2.fromScale(x, y),
					if flat
						then UDim2.fromOffset(ARM, Tokens.ICON_STROKE)
						else UDim2.fromOffset(Tokens.ICON_STROKE, ARM),
					Palette.TEXT,
					0.2
				)
				arm.AnchorPoint = Vector2.new(x, y)
				table.insert(arms, arm)
			end
		end
	end
	local shownLocked: boolean? = nil
	return function()
		local held = SoftTarget.locked()
		local target = held or (if SettingsStore.get("reticle") then SoftTarget.pick() else nil)
		local camera = workspace.CurrentCamera
		if not (target and camera) then
			frame.Visible = false
			return
		end
		local at = target:GetPivot().Position
		local top, seen = camera:WorldToViewportPoint(at + Vector3.new(0, 2.6, 0))
		local bottom = camera:WorldToViewportPoint(at - Vector3.new(0, 2.8, 0))
		if not seen or top.Z <= 0 then
			frame.Visible = false
			return
		end
		local height = math.clamp(math.abs(bottom.Y - top.Y), 28, 420)
		local grow = if held then 1 else 1.18
		frame.Position = UDim2.fromOffset((top.X + bottom.X) / 2, (top.Y + bottom.Y) / 2)
		frame.Size = UDim2.fromOffset(height * 0.62 * grow, height * grow)
		frame.Visible = true
		if shownLocked ~= (held ~= nil) then
			shownLocked = held ~= nil
			for _, arm in arms do
				arm.BackgroundColor3 = if held then Palette.GOLD else Palette.TEXT
				arm.BackgroundTransparency = if held then 0 else 0.45
			end
		end
	end
end

return Reticle
