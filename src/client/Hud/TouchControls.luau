--!strict
--[[
	The on-screen buttons for a finger: strike, guard, dash, sprint, charge and jump. Each presses and releases the same
	actions as the keys (Input's Controls), so there is one set of rules. A finger that slides off still releases what it
	held; Sprint is a toggle, because a thumb cannot hold it and aim.
]]

local HudKit = require("./HudKit")
local Input = require("../Input")
local Palette = require("./Palette")

local LABELS: { [string]: string } = {
	LightAttack = "STRIKE",
	Block = "GUARD",
	Dash = "DASH",
	Sprint = "SPRINT",
	Charge = "CHARGE",
	Jump = "JUMP",
}

local TouchControls = {}

TouchControls.IDS = { "LightAttack", "Block", "Dash", "Sprint", "Charge", "Jump" }

-- Fill `frame` with the button for `id`. Everything goes when the frame does.
function TouchControls.build(frame: Frame, id: string, controls: Input.Controls)
	local button = Instance.new("TextButton")
	button.Name = "Button"
	button.Size = UDim2.fromScale(1, 1)
	button.AutoButtonColor = false
	button.BackgroundColor3 = Palette.INK
	button.BackgroundTransparency = 0.35
	button.BorderSizePixel = 0
	button.Font = HudKit.STRONG
	button.TextSize = 11
	button.TextColor3 = Palette.TEXT
	button.Text = LABELS[id] or id
	button.Parent = frame
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(1, 0)
	round.Parent = button
	local edge = HudKit.hairline(button, Palette.EMBER, 45)
	local on = false

	local function show(active: boolean)
		button.BackgroundColor3 = if active then Palette.EMBER else Palette.INK
		button.TextColor3 = if active then Palette.INK else Palette.TEXT
		edge.Transparency = if active then 0 else 0.25
	end

	button.InputBegan:Connect(function(input)
		if
			input.UserInputType ~= Enum.UserInputType.Touch
			and input.UserInputType ~= Enum.UserInputType.MouseButton1
		then
			return
		end
		if id == "Sprint" then
			on = not on
			show(on)
			if on then
				controls.press(id, button)
			else
				controls.release(id, button)
			end
			return
		end
		show(true)
		controls.press(id, button)
	end)
	button.InputEnded:Connect(function(input)
		if
			id ~= "Sprint"
			and (
				input.UserInputType == Enum.UserInputType.Touch
				or input.UserInputType == Enum.UserInputType.MouseButton1
			)
		then
			show(false)
			controls.release(id, button)
		end
	end)
	button.Destroying:Once(function()
		controls.releaseOwner(button)
	end)
	-- a hidden button cannot be let go of
	frame:GetPropertyChangedSignal("Visible"):Connect(function()
		if not frame.Visible then
			on = false
			show(false)
			controls.releaseOwner(button)
		end
	end)
end

return TouchControls
