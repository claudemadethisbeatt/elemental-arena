--!strict
-- Asserts every row of the combat interaction matrix (tests/CombatMatrix.luau) against the real pure rules.
-- docs/COMBAT_INTERACTION_MATRIX.md lists the same rows by id.

local CombatMatrix = require("./CombatMatrix")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

suite["every request in every state does what the matrix says"] = function()
	TestKit.truthy(#CombatMatrix.rows >= 40, "the matrix has lost rows")
	for _, row in CombatMatrix.rows do
		local scene = row.build()
		local label = row.id .. " (" .. row.request .. ", " .. row.situation .. ")"
		local result = CombatMatrix.apply(scene, row.request)
		TestKit.equal(result.outcome, row.expected.outcome, label .. ": outcome")
		TestKit.equal(result.reason, row.expected.reason, label .. ": reason")
		if row.expected.stage ~= nil then
			TestKit.equal(result.stage, row.expected.stage, label .. ": stage")
		end
	end
end

suite["every hit on every state leaves the victim as the matrix says"] = function()
	TestKit.truthy(#CombatMatrix.hits >= 13, "the matrix has lost rows")
	for _, hit in CombatMatrix.hits do
		local scene = hit.build()
		local label = hit.id .. " (" .. hit.situation .. ", from the " .. hit.side .. ")"
		CombatMatrix.receive(scene, hit.side, hit.damage, hit.stun)
		TestKit.equal(scene.fighter.state, hit.state, label .. ": state")
		TestKit.equal(scene.fighter.health, hit.health, label .. ": health")
	end
end

suite["row ids are unique, and a request that starts one action ends the combo"] = function()
	local seen: { [string]: boolean } = {}
	for _, row in CombatMatrix.rows do
		TestKit.falsy(seen[row.id], "duplicate id " .. row.id)
		seen[row.id] = true
	end
	for _, hit in CombatMatrix.hits do
		TestKit.falsy(seen[hit.id], "duplicate id " .. hit.id)
		seen[hit.id] = true
	end
	-- Starting a dash or a block forgets the combo, so the next light attack is stage 1 again.
	for _, request in { "Dash", "BlockStart" } do
		local scene = CombatMatrix.rows[1].build()
		local combo = scene.combo
		combo.stage = 3
		combo.swingEndsAt = 0
		CombatMatrix.apply(scene, request :: any)
		TestKit.equal(combo.stage, 0, request .. " ends the combo")
	end
end

return suite
