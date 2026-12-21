--!strict
--[[
	Cleans settings, pure. What comes in may be an old save, a newer one, or a client's payload: every value is checked
	against Config/Settings, a bad or missing one becomes its default, and an unknown key is dropped. It never errors.

	Key bindings travel as "Device:Code" strings per action ("Keyboard:Q"). Only actions the game has and codes
	that look like Roblox's names are kept, and no two actions may share one input.
]]

local InputConfig = require("./Config/Input")
local Settings = require("./Config/Settings")

export type Values = { [string]: any }
export type Keybinds = { [string]: string }

local DEVICES: { [string]: boolean } = { Keyboard = true, Mouse = true, Gamepad = true }
-- Inputs the game or Roblox needs: a player cannot bind an action over them.
local RESERVED: { [string]: boolean } = {
	["Keyboard:Escape"] = true,
	["Keyboard:Slash"] = true,
	["Keyboard:W"] = true,
	["Keyboard:A"] = true,
	["Keyboard:S"] = true,
	["Keyboard:D"] = true,
	["Mouse:MouseButton2"] = true,
}

local SettingsRules = {}

function SettingsRules.defaults(): Values
	local out: Values = {}
	for _, field in Settings.fields do
		out[field.key] = field.default
	end
	return out
end

-- One value, made valid. An unknown key gives nil.
function SettingsRules.clean(key: string, value: unknown): any
	local field = Settings.byKey[key]
	if field == nil then
		return nil
	end
	if field.kind == "toggle" then
		return if type(value) == "boolean" then value else field.default
	elseif field.kind == "choice" then
		local options = field.options :: { string }
		return if type(value) == "string" and table.find(options, value)
			then value
			else field.default
	end
	if type(value) ~= "number" or value ~= value then
		return field.default
	end
	local min, max, step = field.min :: number, field.max :: number, field.step :: number
	local snapped = min + math.round((math.clamp(value, min, max) - min) / step) * step
	return math.clamp(snapped, min, max)
end

function SettingsRules.sanitize(raw: unknown): Values
	local source: { [string]: unknown } = if type(raw) == "table" then raw :: any else {}
	local out: Values = {}
	for _, field in Settings.fields do
		out[field.key] = SettingsRules.clean(field.key, source[field.key])
	end
	return out
end

function SettingsRules.isBinding(value: unknown): boolean
	if type(value) ~= "string" or #value > 40 or RESERVED[value] then
		return false
	end
	local device, code = string.match(value, "^(%a+):([%w]+)$")
	return device ~= nil and code ~= nil and DEVICES[device] == true
end

-- The bindings a player changed, without the bad ones. The rest keep the game's defaults.
function SettingsRules.sanitizeKeybinds(raw: unknown): Keybinds
	local out: Keybinds = {}
	if type(raw) ~= "table" then
		return out
	end
	local source = raw :: { [unknown]: unknown }
	local taken: { [string]: boolean } = {}
	-- in a fixed order, so which of two clashing entries survives does not depend on the table
	local actions: { string } = {}
	for action in InputConfig.actions do
		table.insert(actions, action)
	end
	table.sort(actions)
	for _, action in actions do
		local value = source[action]
		if SettingsRules.isBinding(value) and not taken[value :: string] then
			taken[value :: string] = true
			out[action] = value :: string
		end
	end
	return out
end

return table.freeze(SettingsRules)
