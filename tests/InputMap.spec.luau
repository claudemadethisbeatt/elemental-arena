--!strict
local Contract = require("../src/shared/Net/Contract")
local InputConfig = require("../src/shared/Config/Input")
local InputMap = require("../src/shared/InputMap")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local function config(bindings: any, actions: any, slots: any?): InputConfig.InputConfig
	return { bindings = bindings, actions = actions, slots = slots or {} }
end

suite["the shipped config is frozen and builds a map"] = function()
	TestKit.truthy(table.isfrozen(InputConfig), "config")
	TestKit.truthy(table.isfrozen(InputConfig.bindings), "bindings")
	TestKit.truthy(table.isfrozen(InputConfig.actions), "actions")
	for action, bindings in InputConfig.bindings do
		TestKit.truthy(table.isfrozen(bindings), action .. " bindings")
		for _, binding in bindings do
			TestKit.truthy(table.isfrozen(binding), action .. " binding")
		end
	end
	local map = InputMap.new(InputConfig)
	TestKit.equal(map.resolve("Mouse", "MouseButton1"), "LightAttack")
end

suite["every shipped semantic action sends a real Contract action"] = function()
	local map = InputMap.new(InputConfig)
	for action, requests in InputConfig.actions do
		local sent = 0
		for _, phase in { "press", "release" } do
			local request = map.requestFor(action, phase :: any)
			if request ~= nil then
				sent += 1
				TestKit.truthy(Contract.ACTIONS[request], action .. " sends unknown " .. request)
			end
		end
		TestKit.truthy(
			sent > 0 ~= map.isUi(action),
			action .. " sends something, or is the client's own"
		)
		TestKit.truthy(table.isfrozen(requests), action .. " requests")
	end
	TestKit.equal(map.requestFor("LightAttack", "press"), "LightAttack")
end

suite["the shipped bindings: left click attacks, Q dashes, each on press only"] = function()
	local map = InputMap.new(InputConfig)
	TestKit.equal(map.resolve("Mouse", "MouseButton1"), "LightAttack")
	TestKit.equal(map.resolve("Keyboard", "Q"), "Dash")
	TestKit.equal(map.requestFor("Dash", "press"), "Dash")
	TestKit.equal(map.requestFor("Dash", "release"), nil, "a dash is one press, nothing to release")
end

suite["the shipped block is held: F raises it on press and lowers it on release"] = function()
	local map = InputMap.new(InputConfig)
	TestKit.equal(map.resolve("Keyboard", "F"), "Block")
	TestKit.equal(map.requestFor("Block", "press"), "BlockStart")
	TestKit.equal(map.requestFor("Block", "release"), "BlockEnd")
end

suite["the shipped Awaken key is G, on press only"] = function()
	local map = InputMap.new(InputConfig)
	TestKit.equal(map.resolve("Keyboard", "G"), "Awaken")
	TestKit.equal(map.requestFor("Awaken", "press"), "Awaken")
	TestKit.equal(map.requestFor("Awaken", "release"), nil, "one press")
end

suite["an unbound or unknown physical input resolves to nothing"] = function()
	local map = InputMap.new(InputConfig)
	TestKit.equal(map.resolve("Mouse", "MouseButton2"), nil, "unbound button")
	TestKit.equal(map.resolve("Keyboard", "MouseButton1"), nil, "right code, wrong device")
	TestKit.equal(map.resolve("Gamepad", "ButtonR2"), nil, "unbound pad")
	TestKit.equal(map.resolve("", ""), nil, "empty")
	TestKit.equal(map.resolve("Mouse", "MouseButton1 "), nil, "no fuzzy matching")
end

suite["an action with no request for a phase sends nothing on it"] = function()
	local map = InputMap.new(InputConfig)
	TestKit.equal(map.requestFor("LightAttack", "release"), nil, "a tap has no release request")
	TestKit.equal(map.requestFor("NoSuchAction", "press"), nil, "unknown action")
end

suite["bindings are configurable: another device and a second binding for one action"] = function()
	local map = InputMap.new(config({
		LightAttack = {
			{ device = "Keyboard", code = "E" },
			{ device = "Gamepad", code = "ButtonR2" },
		},
	}, {
		LightAttack = { press = "LightAttack" },
	}))
	TestKit.equal(map.resolve("Keyboard", "E"), "LightAttack")
	TestKit.equal(map.resolve("Gamepad", "ButtonR2"), "LightAttack")
	TestKit.equal(map.resolve("Mouse", "MouseButton1"), nil, "the default is gone in this map")
end

suite["a hold action can send a request on release"] = function()
	local map = InputMap.new(config({
		Block = { { device = "Keyboard", code = "F" } },
	}, {
		Block = { press = "BlockStart", release = "BlockEnd" },
	}))
	TestKit.equal(map.requestFor("Block", "press"), "BlockStart")
	TestKit.equal(map.requestFor("Block", "release"), "BlockEnd")
end

suite["an action without a binding is allowed (touch buttons call it directly)"] = function()
	local map = InputMap.new(config({}, { LightAttack = { press = "LightAttack" } }))
	TestKit.equal(map.requestFor("LightAttack", "press"), "LightAttack")
end

suite["two actions on one input are rejected"] = function()
	local ok, err = pcall(
		InputMap.new,
		config({
			LightAttack = { { device = "Mouse", code = "MouseButton1" } },
			Dash = { { device = "Mouse", code = "MouseButton1" } },
		}, {
			LightAttack = { press = "LightAttack" },
			Dash = { press = "Dash" },
		})
	)
	TestKit.falsy(ok, "a conflict must error")
	TestKit.truthy(
		string.find(tostring(err), "share one input") ~= nil,
		"the error names the conflict"
	)
end

suite["one action listing the same input twice is rejected"] = function()
	local ok = pcall(
		InputMap.new,
		config({
			LightAttack = {
				{ device = "Keyboard", code = "E" },
				{ device = "Keyboard", code = "E" },
			},
		}, { LightAttack = { press = "LightAttack" } })
	)
	TestKit.falsy(ok, "a repeated binding must error")
end

suite["malformed configuration errors instead of silently misbehaving"] = function()
	local function rejects(bindings: any, actions: any, label: string)
		TestKit.falsy((pcall(InputMap.new, config(bindings, actions))), label)
	end
	rejects(
		{ Ghost = { { device = "Mouse", code = "MouseButton1" } } },
		{},
		"binding for an unknown action"
	)
	rejects(
		{ LightAttack = { { device = "Toaster", code = "X" } } },
		{ LightAttack = { press = "LightAttack" } },
		"unknown device"
	)
	rejects(
		{ LightAttack = { { device = "Keyboard", code = "" } } },
		{ LightAttack = { press = "LightAttack" } },
		"empty code"
	)
	rejects(
		{ LightAttack = { { device = "Keyboard", code = 5 } } },
		{ LightAttack = { press = "LightAttack" } },
		"non-string code"
	)
	rejects({}, { Cheat = { press = "DealDamage" } }, "a request that is not in the Contract")
	rejects({}, { LightAttack = { hold = "LightAttack" } }, "an unknown phase")
	rejects({}, { LightAttack = {} }, "an action that sends nothing on any phase")
	rejects(
		{ LightAttack = { { device = "Mouse", code = "MouseButton4" } } },
		{ LightAttack = { press = "LightAttack" } },
		"a mouse input the client adapter never reports"
	)
end

suite["the shipped abilities: One and Two send an Ability, each with its own slot"] = function()
	local map = InputMap.new(InputConfig)
	TestKit.equal(map.resolve("Keyboard", "One"), "Ability1", "One")
	TestKit.equal(map.resolve("Keyboard", "Two"), "Ability2", "Two")
	TestKit.equal(map.resolve("Keyboard", "Three"), "Ability3", "Three")
	TestKit.equal(map.requestFor("Ability1", "press"), "Ability", "press sends Ability")
	TestKit.equal(map.requestFor("Ability1", "release"), nil, "release sends nothing")
	TestKit.equal(map.slotFor("Ability1"), 1, "slot 1")
	TestKit.equal(map.slotFor("Ability2"), 2, "slot 2")
	TestKit.equal(map.slotFor("Ability3"), 3, "slot 3")
	TestKit.equal(map.slotFor("Dash"), nil, "a dash has no slot")
	TestKit.equal(map.slotFor("Nothing"), nil, "an unknown action has no slot")
end

suite["slots must be a whole number in range, on an Ability action, and an Ability needs one"] = function()
	local ability = { Cast = { press = "Ability" } }
	local function rejects(actions: any, slots: any, label: string)
		TestKit.falsy((pcall(InputMap.new, config({}, actions, slots))), label)
	end
	TestKit.truthy((pcall(InputMap.new, config({}, ability, { Cast = 1 }))), "the good case")
	rejects(ability, nil, "an Ability with no slot")
	rejects(ability, { Cast = 0 }, "slot 0")
	rejects(ability, { Cast = 4 }, "past the last slot")
	rejects(ability, { Cast = 1.5 }, "a fraction")
	rejects(ability, { Cast = "1" }, "a string")
	rejects({ Dash = { press = "Dash" } }, { Dash = 1 }, "a slot on a dash")
	rejects(ability, { Cast = 1, Ghost = 2 }, "a slot for an action that does not exist")
end

return suite
