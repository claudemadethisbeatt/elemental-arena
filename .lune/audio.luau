--!strict
-- Audits every sound the game asks for and writes docs/AUDIO_AUDIT.md. Usage (from the repo root): lune run audio
local fs = require("@lune/fs")
local process = require("@lune/process")

local AudioAudit = require("../tests/support/AudioAudit")

local rows = AudioAudit.run()
fs.writeFile("docs/AUDIO_AUDIT.md", AudioAudit.document(rows))
print(AudioAudit.summary(rows))

local wrong = 0
for _, row in rows do
	if row.status ~= "Verified" and row.status ~= "Silent Fallback" then
		wrong += 1
		print(row.status, row.cue, table.concat(row.where, ", "))
	end
end
for _, list in { AudioAudit.badIds(), AudioAudit.strayMakers() } do
	for _, line in list do
		wrong += 1
		print("Bad", line)
	end
end
if wrong > 0 then
	process.exit(1)
end
