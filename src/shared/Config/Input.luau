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
-- `ui` marks one the client keeps to itself (a menu): it sends nothing and can be rebound like the rest.
export type Requests = { press: string?, release: string?, ui: boolean? }

export type InputConfig = {
	bindings: { [string]: { Binding } },
	actions: { [string]: Requests },
	-- The slot an action that sends an Ability names: its place in the player's ability list.
	slots: { [string]: number },
	-- What the settings panel calls each action, in the order it lists them.
	labels: { { action: string, label: string } },
}

local InputConfig: InputConfig = {
	bindings = table.freeze({
		LightAttack = table.freeze({
			table.freeze({ device = "Mouse", code = "MouseButton1" } :: Binding),
		}),
		Dash = table.freeze({
			table.freeze({ device = "Keyboard", code = "Q" } :: Binding),
		}),
		Slide = table.freeze({
			table.freeze({ device = "Keyboard", code = "C" } :: Binding),
		}),
		-- Not the right mouse button: Roblox's default camera uses it to look around.
		Block = table.freeze({
			table.freeze({ device = "Keyboard", code = "F" } :: Binding),
		}),
		-- Inferno Awakening (docs/AWAKENING_AND_INTERACTIONS.md, Proposed).
		Awaken = table.freeze({
			table.freeze({ device = "Keyboard", code = "G" } :: Binding),
		}),
		-- Elemental Energy: hold to charge (Provisional, the project lead's 2026-12-20 brief). A touch button
		-- sends the same press and release (InputMap's phases), so mobile needs no other request.
		Charge = table.freeze({
			table.freeze({ device = "Keyboard", code = "R" } :: Binding),
		}),
		-- Hold to sprint. Roblox's own shift lock is switched off in default.project.json, so the key is free.
		Sprint = table.freeze({
			table.freeze({ device = "Keyboard", code = "LeftShift" } :: Binding),
		}),
		-- Awakened flight only (Config/UltModes): the way up is Roblox's own jump key, and does nothing else here.
		Rise = table.freeze({
			table.freeze({ device = "Keyboard", code = "Space" } :: Binding),
		}),
		Sink = table.freeze({
			table.freeze({ device = "Keyboard", code = "LeftControl" } :: Binding),
		}),
		Travel = table.freeze({
			table.freeze({ device = "Keyboard", code = "M" } :: Binding),
		}),
		Settings = table.freeze({
			table.freeze({ device = "Keyboard", code = "O" } :: Binding),
		}),
		Photo = table.freeze({
			table.freeze({ device = "Keyboard", code = "P" } :: Binding),
		}),
		Profile = table.freeze({
			table.freeze({ device = "Keyboard", code = "B" } :: Binding),
		}),
		Wardrobe = table.freeze({
			table.freeze({ device = "Keyboard", code = "N" } :: Binding),
		}),
		Slots = table.freeze({
			table.freeze({ device = "Keyboard", code = "J" } :: Binding),
		}),
		View = table.freeze({
			table.freeze({ device = "Keyboard", code = "V" } :: Binding),
		}),
		Lock = table.freeze({
			table.freeze({ device = "Keyboard", code = "T" } :: Binding),
		}),
		Leaders = table.freeze({
			table.freeze({ device = "Keyboard", code = "L" } :: Binding),
		}),
		Emotes = table.freeze({
			table.freeze({ device = "Keyboard", code = "H" } :: Binding),
		}),
		Spectate = table.freeze({
			table.freeze({ device = "Keyboard", code = "K" } :: Binding),
		}),
		-- The number row, Provisional (decision sheet row 4).
		Ability1 = table.freeze({
			table.freeze({ device = "Keyboard", code = "One" } :: Binding),
		}),
		Ability2 = table.freeze({
			table.freeze({ device = "Keyboard", code = "Two" } :: Binding),
		}),
		Ability3 = table.freeze({
			table.freeze({ device = "Keyboard", code = "Three" } :: Binding),
		}),
	}),
	actions = table.freeze({
		LightAttack = table.freeze({ press = "LightAttack" } :: Requests),
		Dash = table.freeze({ press = "Dash" } :: Requests),
		Slide = table.freeze({ press = "Slide" } :: Requests),
		Block = table.freeze({ press = "BlockStart", release = "BlockEnd" } :: Requests),
		Awaken = table.freeze({ press = "Awaken" } :: Requests),
		Charge = table.freeze({ press = "ChargeStart", release = "ChargeEnd" } :: Requests),
		Sprint = table.freeze({ press = "SprintStart", release = "SprintEnd" } :: Requests),
		Rise = table.freeze({ press = "RiseStart", release = "RiseEnd" } :: Requests),
		Sink = table.freeze({ press = "SinkStart", release = "SinkEnd" } :: Requests),
		Travel = table.freeze({ ui = true } :: Requests),
		Settings = table.freeze({ ui = true } :: Requests),
		Photo = table.freeze({ ui = true } :: Requests),
		Profile = table.freeze({ ui = true } :: Requests),
		Wardrobe = table.freeze({ ui = true } :: Requests),
		Slots = table.freeze({ ui = true } :: Requests),
		View = table.freeze({ ui = true } :: Requests),
		Lock = table.freeze({ ui = true } :: Requests),
		Leaders = table.freeze({ ui = true } :: Requests),
		Emotes = table.freeze({ ui = true } :: Requests),
		Spectate = table.freeze({ ui = true } :: Requests),
		Ability1 = table.freeze({ press = "Ability" } :: Requests),
		Ability2 = table.freeze({ press = "Ability" } :: Requests),
		Ability3 = table.freeze({ press = "Ability" } :: Requests),
	}),
	slots = table.freeze({ Ability1 = 1, Ability2 = 2, Ability3 = 3 }),
	labels = table.freeze({
		{ action = "LightAttack", label = "Light attack" },
		{ action = "Block", label = "Block / parry" },
		{ action = "Dash", label = "Dash" },
		{ action = "Slide", label = "Slide" },
		{ action = "Sprint", label = "Sprint" },
		{ action = "Ability1", label = "Ability 1" },
		{ action = "Ability2", label = "Ability 2" },
		{ action = "Ability3", label = "Ability 3" },
		{ action = "Awaken", label = "Awakening" },
		{ action = "Charge", label = "Charge energy" },
		{ action = "Rise", label = "Fly up (Awakened)" },
		{ action = "Sink", label = "Fly down (Awakened)" },
		{ action = "Travel", label = "Shrines and travel" },
		{ action = "Settings", label = "Settings" },
		{ action = "Photo", label = "Photo mode" },
		{ action = "Profile", label = "Profile" },
		{ action = "Wardrobe", label = "Wardrobe" },
		{ action = "Slots", label = "Fighters and saves" },
		{ action = "View", label = "First or third person" },
		{ action = "Lock", label = "Hold on to a target" },
		{ action = "Leaders", label = "Leaderboard" },
		{ action = "Emotes", label = "Gestures" },
		{ action = "Spectate", label = "Watch a duel" },
	}),
}

return table.freeze(InputConfig)
