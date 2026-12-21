--!strict
local Contract = require("../src/shared/Net/Contract")
local PlayerLevel = require("../src/shared/PlayerLevel")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

-- Contract: the new remotes' payload checks -----------------------------------------------------

suite["StudioDebugRequest validates every field and needs at least one"] = function()
	local validate =
		assert(Contract.remotes.StudioDebugRequest.validate, "StudioDebugRequest has no validator")
	TestKit.truthy(validate({ level = PlayerLevel.MAX }))
	TestKit.truthy(validate({ level = 250, fireUlt = true }))
	TestKit.truthy(validate({ classId = "StoneWarden" }))
	TestKit.truthy(validate({ serverTier = "Sky" }))
	for _, bad in
		{
			{},
			{ level = 0 },
			{ level = PlayerLevel.MAX + 1 },
			{ level = 2.5 },
			{ level = "250" },
			{ classId = "" },
			{ classId = string.rep("x", 33) },
			{ classId = 5 },
			{ fireUlt = "yes" },
			{ resetUlt = true }, -- the Awakening meter is Combat's, never a debug request's
			{ cheat = true },
			{ level = 5, extra = 1 },
			"level",
		}
	do
		TestKit.falsy(validate(bad), "should reject")
	end
end

suite["the sky-drop requests carry nothing, and the old parallel combat remotes are gone"] = function()
	for _, name in { "SkyDropRequest", "DropBlastRequest" } do
		local remote = Contract.remotes[name]
		TestKit.equal(remote.direction, "ClientToServer", name)
		local validate = assert(remote.validate, name .. " has no validator")
		TestKit.truthy(validate(nil), name .. " accepts no payload")
		TestKit.truthy(validate({}), name .. " accepts an empty table")
		TestKit.falsy(validate({ x = 1 }), name .. " rejects a key")
		TestKit.falsy(validate({ damage = 99 }), name .. " rejects a client-chosen number")
		TestKit.falsy(validate(5), name .. " rejects a number")
	end
	for _, gone in
		{ "RequestUltCast", "SpawnDummy", "HitConfirm", "ShockHit", "RequestSkyDrop", "DropBlast" }
	do
		TestKit.equal(Contract.remotes[gone], nil, gone .. " belongs to the retired runtime")
	end
	TestKit.equal(Contract.remotes.StudioDebugRequest.direction, "ClientToServer")
end

return suite
