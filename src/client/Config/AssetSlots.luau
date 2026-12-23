--!strict
--[[
	Every place in the game that waits for an uploaded asset, gathered from the configs that own them: what stands in for
	it now, and where the id goes. Pure. It feeds one line at startup (AssetReport) and docs/ASSET_SLOTS.md, which
	tests/AssetSlots.spec keeps equal to this list. Nothing here holds an id.
]]

export type Status = "uploaded" | "stand-in" | "covered" | "silent"

export type Slot = {
	kind: "Animation" | "Sound" | "Effect",
	key: string,
	status: Status,
	now: string, -- what a player sees or hears today
	path: string, -- where the id goes
}

export type Sources = {
	manifest: any, -- Config/AssetManifest
	sfx: any, -- Audio/SfxConfig
	animations: any, -- Shared/Config/Animations
	style: any, -- Shared/Config/Style
}

local PROCEDURAL = "procedural pose (Animation/ProceduralAnimator)"

local AssetSlots = {}

local function sorted(source: { [string]: any }): { string }
	local keys: { string } = {}
	for key in source do
		table.insert(keys, key)
	end
	table.sort(keys)
	return keys
end

function AssetSlots.collect(sources: Sources): { Slot }
	local out: { Slot } = {}
	local function add(kind: any, key: string, status: Status, now: string, path: string)
		table.insert(out, { kind = kind, key = key, status = status, now = now, path = path })
	end

	-- animations: the server-driven tracks, then the predicted ones
	local moves = sources.animations.moves
	for _, key in sorted(moves) do
		local entry = moves[key]
		add(
			"Animation",
			key,
			if entry.id then "uploaded" else "covered",
			if entry.id then entry.id else PROCEDURAL,
			"src/shared/Config/Animations.luau, moves." .. key .. ".id"
		)
	end
	for _, name in { "ANIMATIONS", "DASH_DIRECTIONAL" } do
		local list = sources.manifest[name]
		for _, key in sorted(list) do
			local id = list[key]
			add(
				"Animation",
				key,
				if id ~= "" then "uploaded" else "covered",
				if id ~= "" then id else PROCEDURAL,
				"src/client/Config/AssetManifest.luau, " .. name .. "." .. key
			)
		end
	end

	local cues = sources.manifest.SOUNDS
	for _, key in sorted(cues) do
		local path = "src/client/Config/AssetManifest.luau, SOUNDS." .. key
		local pool = sources.sfx.POOLS[key]
		if cues[key] ~= "" then
			add("Sound", key, "uploaded", cues[key], path)
		elseif pool and not pool.standIn then
			add("Sound", key, "uploaded", "its own reported pool", path)
		elseif pool then
			add("Sound", key, "stand-in", "another cue's sound, re-pitched and shortened", path)
		else
			add("Sound", key, "silent", "nothing", path)
		end
	end
	for _, group in { "sounds", "effects" } do
		local list = sources.style.profile[group]
		local kind = if group == "sounds" then "Sound" else "Effect"
		for _, key in sorted(list) do
			local def = list[key]
			local path = "src/shared/Config/Style.luau, " .. group .. "." .. key .. ".id"
			if def.id then
				add(kind, "Style " .. key, "uploaded", def.id, path)
			elseif def.cue then
				add(kind, "Style " .. key, "covered", "cue " .. def.cue, path)
			elseif def.covered then
				add(kind, "Style " .. key, "covered", def.covered, path)
			else
				add(kind, "Style " .. key, "silent", "nothing", path)
			end
		end
	end
	local textures = sources.manifest.VFX
	for _, key in sorted(textures) do
		local id = textures[key]
		add(
			"Effect",
			key,
			if id ~= "" then "uploaded" else "covered",
			if id ~= "" then id else "plain parts and the engine's own particle textures",
			"src/client/Config/AssetManifest.luau, VFX." .. key
		)
	end
	return out
end

-- One line for the output: how many slots wait, and the few that are really empty.
function AssetSlots.summary(slots: { Slot }): string
	local waiting, silent = 0, {} :: { string }
	for _, slot in slots do
		if slot.status ~= "uploaded" then
			waiting += 1
		end
		if slot.status == "silent" then
			table.insert(silent, slot.key)
		end
	end
	return string.format(
		"%d of %d asset slots wait for an upload; every one has something in its place%s. The list: docs/ASSET_SLOTS.md",
		waiting,
		#slots,
		if #silent > 0 then " except " .. table.concat(silent, ", ") else ""
	)
end

-- docs/ASSET_SLOTS.md, whole.
function AssetSlots.document(slots: { Slot }): string
	local lines = {
		"# Asset slots",
		"",
		"Every animation, sound and effect that waits for an uploaded asset, what plays in its place, and where its id goes.",
		"Generated from the configs by `lune run slots`; do not edit it by hand (`tests/AssetSlots.spec` compares them).",
		"",
		"An id is written `rbxassetid://<number>` and goes in only after a human uploaded the asset and reported its number",
		"(AGENTS.md, Assets). `uploaded` has its own asset, `stand-in` borrows another cue's reported sound, `covered` is drawn",
		"or heard through something else, `silent` has nothing.",
	}
	for _, kind in { "Animation", "Sound", "Effect" } do
		table.insert(lines, "")
		table.insert(lines, "## " .. kind .. "s")
		table.insert(lines, "")
		table.insert(lines, "| Slot | Status | Now | Where the id goes |")
		table.insert(lines, "|---|---|---|---|")
		for _, slot in slots do
			if slot.kind == kind then
				table.insert(
					lines,
					string.format(
						"| %s | %s | %s | `%s` |",
						slot.key,
						slot.status,
						slot.now,
						slot.path
					)
				)
			end
		end
	end
	table.insert(lines, "")
	return table.concat(lines, "\n")
end

return table.freeze(AssetSlots)
