--!strict
-- Every sound the game asks for exists, is heard somehow, goes through the mixer, and is asked for by something.
local AudioAudit = require("./support/AudioAudit")
local TestKit = require("./TestKit")
local fs = require("@lune/fs")
local suite: TestKit.Suite = {}

local rows = AudioAudit.run()

suite["no broken call, no orphan, no cue without a sound"] = function()
	TestKit.truthy(#rows > 80, "it found the cues")
	local wrong = {}
	for _, row in rows do
		if row.status ~= "Verified" and row.status ~= "Silent Fallback" then
			table.insert(wrong, row.status .. " " .. row.cue)
		end
	end
	TestKit.equal(table.concat(wrong, ", "), "")
end

suite["no malformed, forbidden or doubled id, and no sound outside the mixer"] = function()
	TestKit.equal(table.concat(AudioAudit.badIds(), "\n"), "")
	TestKit.equal(table.concat(AudioAudit.strayMakers(), "\n"), "")
end

suite["docs/AUDIO_AUDIT.md is what the source says (lune run audio writes it)"] = function()
	local written = string.gsub(fs.readFile("docs/AUDIO_AUDIT.md"), "\r\n", "\n")
	-- lines move with every edit; what is audited does not
	local function still(text: string): string
		return (string.gsub(text, "%.luau:%d+", ".luau"))
	end
	TestKit.truthy(still(written) == still(AudioAudit.document(rows)), "run: lune run audio")
end

return suite
