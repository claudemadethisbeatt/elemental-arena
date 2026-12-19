--!strict
--[[
	Input bindings and what each semantic action sends: data only, so rebinding is a data change.
	The client resolves a physical input (device and code, from Shared/InputMap) to a semantic
	action, and the semantic action to an ActionRequest action. No other code names a key.

	Devices: Keyboard and Mouse now. Gamepad is already a valid device; touch buttons will call the
	same semantic actions without a physical code. Codes are the names of Roblox's Enum.KeyCode
	(Keyboard, Gamepad) and Enum.UserInputType (Mouse), kept as strings so this file stays pure.

	Bindings are Provisional defaults (docs/ARCHITECTURE.md section 14); nobody has playtested them.
	Each task adds the semantic actions it implements: an action without a server handler is not bound.
]]

export type Binding = { device: "Keyboard" | "Mouse" | "Gamepad", code: string }

-- The ActionRequest action a semantic action sends on each phase of the physical input.
export type Requests = { press: string?, release: string? }

export type InputConfig = {
	bindings: { [string]: { Binding } },
	actions: { [string]: Requests },
}

local InputConfig: InputConfig = {
	bindings = table.freeze({
		LightAttack = table.freeze({
			table.freeze({ device = "Mouse", code = "MouseButton1" } :: Binding),
		}),
		Dash = table.freeze({
			table.freeze({ device = "Keyboard", code = "Q" } :: Binding),
		}),
		-- Not the right mouse button: Roblox's default camera uses it to look around.
		Block = table.freeze({
			table.freeze({ device = "Keyboard", code = "F" } :: Binding),
		}),
	}),
	actions = table.freeze({
		LightAttack = table.freeze({ press = "LightAttack" } :: Requests),
		Dash = table.freeze({ press = "Dash" } :: Requests),
		Block = table.freeze({ press = "BlockStart", release = "BlockEnd" } :: Requests),
	}),
}

return table.freeze(InputConfig)
