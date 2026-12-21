--!strict
--[[
	Turns a physical input into a semantic action, and a semantic action into the ActionRequest
	action to send. Pure: it never sees a UserInputService, so rebinding and conflicts are testable
	without Roblox. The client adapter (src/client/Input.luau) feeds it device and code strings.

	The layers, in order: physical input (client adapter) -> semantic action (this map) ->
	network request (src/client/Requests.luau) -> server validation (Contract, Sequence) ->
	combat execution (server). Each layer knows only its neighbours.
]]

local Contract = require("./Net/Contract")
local InputConfig = require("./Config/Input")

export type Phase = "press" | "release"

export type InputMap = {
	-- The semantic action bound to this physical input, or nil.
	resolve: (device: string, code: string) -> string?,
	-- The ActionRequest action to send for a semantic action on this phase, or nil if it sends none.
	requestFor: (action: string, phase: Phase) -> string?,
	-- The ability slot to send with an Ability request, or nil for every other action.
	slotFor: (action: string) -> number?,
	-- Whether the client handles this action itself.
	isUi: (action: string) -> boolean,
	-- The keyboard or mouse input bound to an action, for a key plate; nil if it has none.
	inputFor: (action: string) -> InputConfig.Binding?,
}

local DEVICES: { [string]: boolean } =
	table.freeze({ Keyboard = true, Mouse = true, Gamepad = true })
-- The client adapter reports these mouse inputs and no others, so a binding to another would never fire.
-- Keyboard and Gamepad codes are Roblox KeyCode names: too many to list here, and an unknown one
-- simply never matches.
local MOUSE_CODES: { [string]: boolean } =
	table.freeze({ MouseButton1 = true, MouseButton2 = true, MouseButton3 = true })

local InputMap = {}

-- The bindings with a player's own on top. `keybinds` maps an action to "Device:Code" (Shared/SettingsRules has cleaned
-- it): that input replaces the action's keyboard and mouse bindings, its gamepad ones stay. An action whose default
-- input somebody else has been given keeps none, rather than two actions sharing one.
function InputMap.rebound(
	config: InputConfig.InputConfig,
	keybinds: { [string]: string }
): InputConfig.InputConfig
	local taken: { [string]: string } = {}
	for action, input in keybinds do
		if config.actions[action] then
			taken[input] = action
		end
	end
	local bindings: { [string]: { InputConfig.Binding } } = {}
	for action, defaults in config.bindings do
		local own = keybinds[action]
		local kept: { InputConfig.Binding } = {}
		if own then
			local device, code = string.match(own, "^(%a+):(%w+)$")
			table.insert(kept, { device = device :: any, code = code :: string })
		end
		for _, binding in defaults do
			local key = binding.device .. ":" .. binding.code
			local replaced = own ~= nil and binding.device ~= "Gamepad"
			if not replaced and (taken[key] == nil or taken[key] == action) then
				table.insert(kept, binding)
			end
		end
		bindings[action] = kept
	end
	return {
		bindings = bindings,
		actions = config.actions,
		slots = config.slots,
		labels = config.labels,
	}
end

-- Errors on a bad configuration (a programmer error), never on a player's input.
function InputMap.new(config: InputConfig.InputConfig): InputMap
	for action, requests in config.actions do
		local sends = if requests.ui then 1 else 0
		for phase, request in requests :: { [string]: any } do
			if phase == "ui" then
				assert(request == true, action .. ": ui is true or absent")
				continue
			end
			assert(phase == "press" or phase == "release", action .. ": unknown phase " .. phase)
			assert(Contract.ACTIONS[request], action .. ": not a Contract action: " .. request)
			sends += 1
		end
		assert(sends > 0, action .. ": sends no request on any phase")
	end

	for action, slot in config.slots do
		local requests = config.actions[action]
		assert(
			requests and (requests.press == "Ability" or requests.release == "Ability"),
			action .. ": a slot on an action that does not send an Ability"
		)
		assert(
			type(slot) == "number" and slot % 1 == 0 and slot >= 1 and slot <= Contract.MAX_SLOT,
			action .. ": slot must be an integer from 1 to " .. Contract.MAX_SLOT
		)
	end
	for action, requests in config.actions do
		if requests.press == "Ability" or requests.release == "Ability" then
			assert(config.slots[action], action .. ": an Ability request needs a slot")
		end
	end

	local lookup: { [string]: string } = {}
	for action, bindings in config.bindings do
		assert(config.actions[action], "binding for an action that sends nothing: " .. action)
		for _, binding in bindings do
			assert(
				DEVICES[binding.device],
				action .. ": unknown device " .. tostring(binding.device)
			)
			assert(
				type(binding.code) == "string" and binding.code ~= "",
				action .. ": binding code must be a non-empty string"
			)
			assert(
				binding.device ~= "Mouse" or MOUSE_CODES[binding.code],
				action .. ": not a supported mouse input: " .. binding.code
			)
			local key = binding.device .. ":" .. binding.code
			assert(lookup[key] == nil, "two actions share one input: " .. key)
			lookup[key] = action
		end
	end

	local function resolve(device: string, code: string): string?
		return lookup[device .. ":" .. code]
	end

	local function requestFor(action: string, phase: Phase): string?
		local requests = config.actions[action]
		return if requests then (requests :: any)[phase] else nil
	end

	local function slotFor(action: string): number?
		return config.slots[action]
	end

	local function isUi(action: string): boolean
		local requests = config.actions[action]
		return requests ~= nil and requests.ui == true
	end

	local function inputFor(action: string): InputConfig.Binding?
		local bindings: { InputConfig.Binding }? = config.bindings[action]
		if bindings then
			for _, binding in bindings do
				if binding.device ~= "Gamepad" then
					return binding
				end
			end
		end
		return nil
	end

	return {
		resolve = resolve,
		requestFor = requestFor,
		slotFor = slotFor,
		isUi = isUi,
		inputFor = inputFor,
	}
end

return table.freeze(InputMap)
