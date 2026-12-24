--!strict
--[[
	The player's settings, bindings and HUD layout on this client: the one place they are changed and read. It starts from
	the defaults, takes the saved ones when the server's first profile arrives, tells every listener about each change,
	and sends the whole set back after a quiet moment (Timings.settingsSaveDebounceMs). The server cleans and saves it.

	A change made before the profile arrived is kept: it wins over the saved value of the same key.

	One option of one setting is behind a gate (Config/Settings `gated`): `set` refuses it, `pass` takes the gate.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ms = require(ReplicatedStorage.Shared.Ms)
local Profile = require("../Profile")
local QualityGate = require(ReplicatedStorage.Shared.QualityGate)
local Requests = require("../Requests")
local Settings = require(ReplicatedStorage.Shared.Config.Settings)
local SettingsRules = require(ReplicatedStorage.Shared.SettingsRules)
local Timings = require(ReplicatedStorage.Shared.Config.Timings)

export type Listener = (values: SettingsRules.Values, changed: string?) -> ()

local SettingsStore = {}

local values: SettingsRules.Values = SettingsRules.defaults()
local keybinds: SettingsRules.Keybinds = {}
local layout: { [string]: any } = {}
local touched: { [string]: boolean } = {} -- changed here before the save arrived
local listeners: { Listener } = {}
local sendToken = 0
local classId: string? = nil -- whose layout this is: each class keeps its own
local started = false

local function announce(changed: string?)
	for _, listener in listeners do
		task.spawn(listener, values, changed)
	end
end

local function saveSoon()
	sendToken += 1
	local mine = sendToken
	task.delay(Ms.seconds(Timings.settingsSaveDebounceMs), function()
		if mine == sendToken then
			Requests.fire("SettingsRequest", {
				settings = values,
				keybinds = keybinds,
				layout = layout,
			})
		end
	end)
end

function SettingsStore.get(key: string): any
	return values[key]
end

local function put(key: string, value: any)
	local clean = SettingsRules.clean(key, value)
	if clean == nil or clean == values[key] then
		return
	end
	values[key] = clean
	touched[key] = true
	announce(key)
	saveSoon()
end

function SettingsStore.set(key: string, value: any)
	local field = Settings.byKey[key]
	if field and field.gated ~= nil and field.gated == value then
		return
	end
	put(key, value)
end

-- Choose the gated option of `key`, with a gate that every sheet of was answered. False, and nothing changed, otherwise.
function SettingsStore.pass(key: string, gate: QualityGate.Gate): boolean
	local field = Settings.byKey[key]
	if field == nil or field.gated == nil or not QualityGate.spend(gate) then
		return false
	end
	put(key, field.gated)
	return true
end

function SettingsStore.keybinds(): SettingsRules.Keybinds
	return keybinds
end

-- Bind `action` to "Device:Code", or back to its default with nil. An input another action already had is taken from it.
-- Returns false for an input nobody may take.
function SettingsStore.bind(action: string, binding: string?): boolean
	if binding ~= nil and not SettingsRules.isBinding(binding) then
		return false
	end
	local next_ = table.clone(keybinds)
	if binding ~= nil then
		for other, held in next_ do
			if held == binding and other ~= action then
				next_[other] = nil
			end
		end
	end
	if binding ~= nil then
		next_[action] = binding
	else
		next_[action] = nil
	end
	keybinds = SettingsRules.sanitizeKeybinds(next_)
	touched.keybinds = true
	announce("keybinds")
	saveSoon()
	return true
end

function SettingsStore.layout(): { [string]: any }
	return layout
end

function SettingsStore.setLayout(serialized: { [string]: any })
	layout = serialized
	touched.layout = true
	saveSoon()
end

-- Everything back to how the game ships: settings, bindings and layout.
function SettingsStore.reset()
	values = SettingsRules.defaults()
	keybinds = {}
	layout = {}
	for _, key in { "keybinds", "layout" } do
		touched[key] = true
	end
	announce(nil)
	saveSoon()
end

-- Called at once with the current values, and after every change. `changed` is the key, "keybinds" or "layout"; nil when
-- everything may have.
function SettingsStore.onChanged(listener: Listener)
	table.insert(listeners, listener)
	task.spawn(listener, values, nil)
end

function SettingsStore.start()
	if started then
		return
	end
	started = true
	Profile.onChanged(function(state, first)
		local other = classId ~= nil and state.classId ~= classId
		classId = state.classId
		if not first then
			-- later messages only echo what this client sent, but another class brings its own layout
			if other then
				layout = if type(state.layout) == "table" then state.layout else {}
				announce("layout")
			end
			return
		end
		local saved = SettingsRules.sanitize(state.settings)
		for key, value in saved do
			if not touched[key] then
				values[key] = value
			end
		end
		if not touched.keybinds then
			keybinds = SettingsRules.sanitizeKeybinds(state.keybinds)
		end
		if not touched.layout and type(state.layout) == "table" then
			layout = state.layout
		end
		announce(nil)
		if next(touched) then
			saveSoon()
		end
	end)
end

return SettingsStore
