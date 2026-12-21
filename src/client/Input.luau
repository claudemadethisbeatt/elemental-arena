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
local RunService = game:GetService("RunService")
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

-- While set, the next key or mouse button goes here instead of to the game (the settings panel's "press a key"). It
-- returns true when it is satisfied and lets go.
local capture: ((device: string, code: string) -> boolean)? = nil

function Input.capture(handler: ((device: string, code: string) -> boolean)?)
	capture = handler
end

-- Right Shift with a number is the Studio console's (Dev/StudioDebug): it must not also cast an ability.
local function isDebugChord(): boolean
	return RunService:IsStudio() and UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
end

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

	-- Who holds each action, physical inputs and on-screen controls together: Block held on F and on a button is
	-- released when the last of them lets go, not when the first does. A press is always reported (as ever); only
	-- a release waits for the last holder.
	local holds = HeldActions.new()

	-- physical input object -> the semantic action its press reported
	local held: { [InputObject]: string } = {}

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		local device, code = describe(input)
		local listener = capture
		if listener and device and code then
			if listener(device, code) then
				capture = nil
			end
			return
		end
		if gameProcessed or device == nil or code == nil or isDebugChord() then
			return
		end
		local action = resolve(device, code)
		if action == nil then
			return
		end
		held[input] = action
		HeldActions.press(holds, action, input)
		onIntent(action, "press")
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		local action = held[input]
		if action == nil then
			return
		end
		held[input] = nil
		if HeldActions.release(holds, action, input) then
			onIntent(action, "release")
		end
	end)

	-- Losing focus can swallow the release (alt-tab with a button down): release everything held.
	UserInputService.WindowFocusReleased:Connect(function()
		table.clear(held)
		for _, action in HeldActions.releaseAll(holds) do
			onIntent(action, "release")
		end
	end)

	return {
		press = function(action, owner)
			if HeldActions.press(holds, action, owner) then
				onIntent(action, "press")
			end
		end,
		release = function(action, owner)
			if HeldActions.release(holds, action, owner) then
				onIntent(action, "release")
			end
		end,
		releaseOwner = function(owner)
			for _, action in HeldActions.releaseOwner(holds, owner) do
				onIntent(action, "release")
			end
		end,
	}
end

return Input
