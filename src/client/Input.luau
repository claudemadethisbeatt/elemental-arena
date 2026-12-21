--!strict
--[[
	The physical input layer: reads the keyboard, mouse and gamepad and reports semantic actions
	("LightAttack"), never keys. Which input means which action is data (Shared/Config/Input),
	resolved by Shared/InputMap. On-screen controls (touch buttons) call the same callback through the
	`Controls` that `start` returns, with no physical input: one input owner, one set of rules.

	Input the UI already used (typing in a text box, clicking a button) is ignored on press. A
	release is always reported for an action whose press was reported, even if the UI took the
	release or the window lost focus, so a held action cannot get stuck.

	Connections live as long as this script, which is as long as the player is in the server.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local HeldActions = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HeldActions"))

-- What an on-screen control calls. `owner` is the control or finger holding the action: see Shared/HeldActions for
-- when a press or release is sent.
export type Controls = {
	press: (action: string, owner: any) -> (),
	release: (action: string, owner: any) -> (),
	-- The control went away (hidden, destroyed) while it may still hold actions.
	releaseOwner: (owner: any) -> (),
}

local Input = {}

local started = false

-- Device and code strings as Shared/Config/Input names them, or nil for input the game ignores.
local function describe(input: InputObject): (string?, string?)
	local inputType = input.UserInputType
	if inputType == Enum.UserInputType.Keyboard then
		return "Keyboard", input.KeyCode.Name
	elseif
		inputType == Enum.UserInputType.MouseButton1
		or inputType == Enum.UserInputType.MouseButton2
		or inputType == Enum.UserInputType.MouseButton3
	then
		return "Mouse", inputType.Name
	elseif string.sub(inputType.Name, 1, 7) == "Gamepad" then
		return "Gamepad", input.KeyCode.Name
	end
	return nil, nil
end

-- `resolve` is InputMap's resolve: a device and code in, a semantic action or nil out.
function Input.start(
	resolve: (device: string, code: string) -> string?,
	onIntent: (action: string, phase: "press" | "release") -> ()
): Controls
	assert(not started, "Input.start was already called")
	started = true

	-- on-screen control holds, apart from `held` (physical input objects): the same action can be held by both
	local screenHeld = HeldActions.new()

	-- physical input object -> the semantic action its press reported
	local held: { [InputObject]: string } = {}

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end
		local device, code = describe(input)
		if device == nil or code == nil then
			return
		end
		local action = resolve(device, code)
		if action == nil then
			return
		end
		held[input] = action
		onIntent(action, "press")
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		local action = held[input]
		if action == nil then
			return
		end
		held[input] = nil
		onIntent(action, "release")
	end)

	-- Losing focus can swallow the release (alt-tab with a button down): release everything held.
	UserInputService.WindowFocusReleased:Connect(function()
		local released: { string } = {}
		for input, action in held do
			table.insert(released, action)
			held[input] = nil
		end
		for _, action in released do
			onIntent(action, "release")
		end
		for _, action in HeldActions.releaseAll(screenHeld) do
			onIntent(action, "release")
		end
	end)

	return {
		press = function(action, owner)
			if HeldActions.press(screenHeld, action, owner) then
				onIntent(action, "press")
			end
		end,
		release = function(action, owner)
			if HeldActions.release(screenHeld, action, owner) then
				onIntent(action, "release")
			end
		end,
		releaseOwner = function(owner)
			for _, action in HeldActions.releaseOwner(screenHeld, owner) do
				onIntent(action, "release")
			end
		end,
	}
end

return Input
