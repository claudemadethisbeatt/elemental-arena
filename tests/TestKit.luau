--!strict
-- Minimal assertions for tests/*.spec.luau. Not a spec itself (no .spec suffix).

export type Suite = { [string]: () -> () }

local TestKit = {}

function TestKit.equal(actual: unknown, expected: unknown, message: string?)
	if actual ~= expected then
		error(
			string.format(
				"%sexpected %s, got %s",
				if message then message .. ": " else "",
				tostring(expected),
				tostring(actual)
			),
			2
		)
	end
end

function TestKit.truthy(value: unknown, message: string)
	if not value then
		error(message, 2)
	end
end

function TestKit.falsy(value: unknown, message: string)
	if value then
		error(message, 2)
	end
end

return TestKit
