--!strict
--[[
	Reads the whole client for sounds: every cue, every pool, every place that asks for one. It answers four questions the
	eye cannot: is there a cue nothing plays, a call for a cue that is not there, a cue with no sound at all, and a sound
	made outside the mixer. `lune run audio` writes docs/AUDIO_AUDIT.md from it; tests/AudioAudit.spec keeps both honest.

	"Verified" here means the id was reported for this very cue by a human and is well formed. No tool can hear it: only a
	Studio session can say that Roblox still serves the file.
]]

local fs = require("@lune/fs")

local AssetManifest = require("../../src/client/Config/AssetManifest")
local ClassVoice = require("../../src/client/Audio/ClassVoice")
local SfxConfig = require("../../src/client/Audio/SfxConfig")
local Style = require("../../src/shared/Config/Style")

export type Status = "Verified" | "Silent Fallback" | "Missing ID" | "Broken Call" | "Orphaned"
export type Row = { cue: string, where: { string }, status: Status, action: string }

local AudioAudit = {}

-- Ids nobody may use: plugins and old uploads that broke the output before, and anything of a private cloud drive.
AudioAudit.FORBIDDEN = { "203785492", "278039453", "251346607", "319094400", "707865303", "cloud_" }

local DEFINES = { "Config/AssetManifest", "Audio/SfxConfig" }
-- The calls whose first string is a cue.
local CALLS = {
	"SfxController%.play",
	"SfxController%.playAtPosition",
	"SfxController%.at",
	"SfxController%.stopCue",
	"SfxController%.resolve",
	"playCue",
	"playSfx",
}

local function walk(dir: string, visit: (string, string) -> ())
	local names = fs.readDir(dir)
	table.sort(names) -- the disk decides the order otherwise: alphabetical on Windows, any on Linux
	for _, name in names do
		local path = dir .. "/" .. name
		if fs.isDir(path) then
			walk(path, visit)
		elseif string.sub(name, -5) == ".luau" then
			visit(path, fs.readFile(path))
		end
	end
end

local function lineAt(source: string, position: number): number
	local _, breaks = string.gsub(string.sub(source, 1, position), "\n", "")
	return breaks + 1
end

-- Comments out, every other character where it was, so line numbers hold.
local function code(source: string): string
	local function blank(text: string): string
		return (string.gsub(text, "[^\n]", " "))
	end
	local out = string.gsub(source, "%-%-%[%[.-%]%]", blank)
	return (string.gsub(out, "%-%-[^\n]*", blank))
end

function AudioAudit.run(): { Row }
	local where: { [string]: { string } } = {}
	local broken: { [string]: { string } } = {}
	local function note(list: { [string]: { string } }, cue: string, path: string, line: number)
		local places = list[cue] or {}
		list[cue] = places
		table.insert(places, string.gsub(path, "^src/", "") .. ":" .. line)
	end
	walk("src", function(path, source)
		for _, own in DEFINES do
			if string.find(path, own, 1, true) then
				return
			end
		end
		local text = code(source)
		for at, word in string.gmatch(text, '()"(%u%w+)"') do
			if SfxConfig.SOUNDS[word] then
				note(where, word, path, lineAt(text, at :: any))
			end
		end
		for _, call in CALLS do
			for at, word in string.gmatch(text, "()" .. call .. '%(%s*"(%w+)"') do
				if SfxConfig.SOUNDS[word] == nil then
					note(broken, word, path, lineAt(text, at :: any))
				end
			end
		end
	end)
	-- named by data, not by a call: a class's voice answers a general cue, a style names its own
	for _, prefix in ClassVoice.PREFIX do
		for _, voice in ClassVoice.VOICES do
			local cue = prefix .. voice
			if SfxConfig.SOUNDS[cue] == nil then
				note(broken, cue, "src/client/Audio/ClassVoice.luau", 1)
			else
				note(where, cue, "src/client/Audio/ClassVoice.luau", 1)
			end
		end
	end
	for key, def in Style.profile.sounds do
		if def.cue and SfxConfig.SOUNDS[def.cue] == nil then
			note(broken, def.cue, "src/shared/Config/Style.luau (" .. key .. ")", 1)
		end
	end

	local rows: { Row } = {}
	for cue, entry in SfxConfig.SOUNDS do
		local pool = SfxConfig.POOLS[cue]
		local places = where[cue] or {}
		local status: Status, action: string
		if #places == 0 then
			status, action = "Orphaned", "nothing plays it: wire it or remove it"
		elseif entry.soundId == "" and pool == nil then
			status, action = "Missing ID", "upload a sound and fill SOUNDS." .. cue
		elseif entry.soundId == "" and pool and pool.standIn then
			status, action = "Silent Fallback", "borrows a reported sound; upload its own"
		else
			status, action = "Verified", "none"
		end
		table.insert(rows, { cue = cue, where = places, status = status, action = action })
	end
	for cue, places in broken do
		table.insert(rows, {
			cue = cue,
			where = places,
			status = "Broken Call",
			action = "no such cue: fix the name",
		})
	end
	table.sort(rows, function(a, b)
		return a.cue < b.cue
	end)
	return rows
end

-- Ids that are malformed, zero, forbidden, or listed twice in one pool.
function AudioAudit.badIds(): { string }
	local bad = {}
	local function check(where: string, id: string)
		if not AssetManifest.isValidAssetId(id) or string.match(id, "//0+$") then
			table.insert(bad, where .. ": " .. id)
		end
		for _, forbidden in AudioAudit.FORBIDDEN do
			if string.find(id, forbidden, 1, true) then
				table.insert(bad, where .. " uses a forbidden id: " .. id)
			end
		end
	end
	for cue, entry in SfxConfig.SOUNDS do
		if entry.soundId ~= "" then
			check(cue, entry.soundId)
		end
	end
	for cue, pool in SfxConfig.POOLS do
		local seen = { [pool.primary] = true }
		check(cue .. " pool", pool.primary)
		for _, id in pool.alternates do
			check(cue .. " pool", id)
			if seen[id] then
				table.insert(bad, cue .. " pool lists twice: " .. id)
			end
			seen[id] = true
		end
	end
	return bad
end

-- Sounds that would escape the mixer: made anywhere but in the four modules that put them on a bus.
AudioAudit.MAKERS = table.freeze({
	"src/client/Audio/SfxController.luau",
	"src/client/Audio/VoicePool.luau",
	"src/client/Audio/Beds.luau",
	"src/client/Feedback/Sounds.luau",
})
function AudioAudit.strayMakers(): { string }
	local stray = {}
	walk("src", function(path, source)
		if
			string.find(code(source), 'Instance%.new%("Sound"')
			and not table.find(AudioAudit.MAKERS, path)
		then
			table.insert(stray, path)
		end
	end)
	return stray
end

function AudioAudit.count(rows: { Row }): { [string]: number }
	local out = {}
	for _, row in rows do
		out[row.status] = (out[row.status] or 0) + 1
	end
	return out
end

function AudioAudit.summary(rows: { Row }): string
	local count = AudioAudit.count(rows)
	return string.format(
		"%d cues: %d verified, %d silent fallback, %d missing an id, %d broken calls, %d orphaned",
		#rows,
		count.Verified or 0,
		count["Silent Fallback"] or 0,
		count["Missing ID"] or 0,
		count["Broken Call"] or 0,
		count.Orphaned or 0
	)
end

function AudioAudit.document(rows: { Row }): string
	local out = {
		"# Audio audit",
		"",
		"Written by `lune run audio` from the source; `tests/AudioAudit.spec.luau` fails when it is out of date. Do not edit.",
		"",
		"- **Verified**: a human reported this id for this cue, and it is well formed. Whether Roblox still serves it, only a Studio session can tell.",
		"- **Silent Fallback**: the cue's own slot is empty; it plays a re-pitched sound reported for another cue.",
		"- **Missing ID**: nothing is heard. **Broken Call**: code asks for a cue that does not exist. **Orphaned**: nothing plays it.",
		"",
		AudioAudit.summary(rows) .. ".",
		"",
		"| Cue / Pool Name | File:Line | Status | Action Needed |",
		"|---|---|---|---|",
	}
	for _, row in rows do
		local places = table.concat(row.where, ", ", 1, math.min(3, #row.where))
		if #row.where > 3 then
			places ..= " +" .. (#row.where - 3)
		end
		table.insert(
			out,
			string.format(
				"| %s | %s | %s | %s |",
				row.cue,
				if places == "" then "-" else places,
				row.status,
				row.action
			)
		)
	end
	return table.concat(out, "\n") .. "\n"
end

return AudioAudit
