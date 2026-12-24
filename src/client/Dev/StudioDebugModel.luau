--!strict
--[[
	Pure parser and guards for the Studio-only debug commands (see StudioDebug.luau).
	Nothing here touches Roblox, so Lune tests it. `isStudio` is passed in: when it is false every
	input is refused, so the whole feature is inert on live servers.

	Commands (case-insensitive, any extra spaces):
	  /lvl N, /level N      set PlayerLevel and Level (clamped 1..1000)
	  /cd, /nocd            zero every cooldown, fill the ult charge
	  /ult                  fire the heavy/light ult now (bypasses charge and cooldown)
	  /domain               the level cap + reset cooldowns + fire the ult
	  /class ID             an element's look, HUD accent and (when it has one) fighting style. Inferno Brawler and Tidal
	                        Duelist really fight as themselves; Tempest Dancer, Stone Warden, Eclipse Sovereign, Volt
	                        Herald, Rime Warden and Dawn Templar are preview looks
	  /xp N                 add progression XP on the server (1..1000000)
	  /discover             discover every shrine, to try fast travel
	  /reclaim              forget claimed XP treasures, to collect them again
	  /clearance X          accessory clearance 0..1
	  /servertier T         Novice | Sky | Domain: pretend this server is that tier (server logs the gate verdict)
	  /emote ignite|roar    Fist-Ignite Smirk / Dragon Roar Flex (Inferno Brawler presentation only)
]]

export type Command =
	{ kind: "lvl", level: number }
	| { kind: "cd" }
	| { kind: "ult" }
	| { kind: "domain" }
	| { kind: "class", classId: string }
	| { kind: "clearance", value: number }
	| { kind: "servertier", tierId: string }
	| { kind: "emote", emoteId: string }
	| { kind: "xp", amount: number }
	| { kind: "discover" }
	| { kind: "reclaim" }

export type Result = { ok: boolean, command: Command?, error: string? }

-- Config/Classes (each entry has at least `id` and `name`); `any` because table types are invariant
export type ClassList = { [string]: any }

local MAX_INPUT_LENGTH = 64

local StudioDebugModel = {}

StudioDebugModel.HOTKEYS = table.freeze({
	One = "/lvl 1",
	Two = "/lvl 100",
	Three = "/lvl 250",
	Four = "/lvl 500",
	Zero = "/lvl 1000",
	Five = "/ult",
	Six = "/domain",
	Seven = "/cd",
	Eight = "/emote ignite",
	Nine = "/emote roar",
})

StudioDebugModel.EMOTES = table.freeze({ ignite = true, roar = true })

local function fail(message: string): Result
	return { ok = false, command = nil, error = message }
end

local function isFinite(value: number): boolean
	return value == value and value ~= math.huge and value ~= -math.huge
end

local function normalize(text: string): string
	return (string.gsub(string.lower(text), "[%s_%-]", ""))
end

-- Exact id/name first ("inferno brawler", "InfernoBrawler"), then a unique prefix ("tidal")
function StudioDebugModel.resolveClass(query: string, classes: ClassList): string?
	local wanted = normalize(query)
	if wanted == "" then
		return nil
	end
	local prefixMatch: string? = nil
	local prefixCount = 0
	for key, class in classes do
		-- class lists are keyed by id, tier lists are arrays: the entry's own id is the truth
		local id: string = if type(class.id) == "string" then class.id else tostring(key)
		if normalize(id) == wanted or normalize(class.name) == wanted then
			return id
		end
		if string.sub(normalize(id), 1, #wanted) == wanted then
			prefixMatch = id
			prefixCount += 1
		end
	end
	return if prefixCount == 1 then prefixMatch else nil
end

function StudioDebugModel.parse(
	text: unknown,
	isStudio: boolean,
	classes: ClassList,
	tiers: ClassList?
): Result
	if not isStudio then
		return fail("debug commands only run in Studio")
	end
	if type(text) ~= "string" or #text == 0 or #text > MAX_INPUT_LENGTH then
		return fail("not a command")
	end
	local body = string.match(text, "^%s*(/.-)%s*$")
	if body == nil then
		return fail("not a command")
	end
	local name, rest = string.match(body, "^/(%a+)%s*(.*)$")
	if name == nil then
		return fail("not a command")
	end
	name = string.lower(name)
	local args: string = rest or ""

	if name == "lvl" or name == "level" then
		local n = tonumber(args)
		if n == nil or not isFinite(n) then
			return fail("usage: /lvl <number>")
		end
		return { ok = true, command = { kind = "lvl", level = math.floor(n) }, error = nil }
	elseif name == "cd" or name == "nocd" then
		return { ok = true, command = { kind = "cd" }, error = nil }
	elseif name == "xp" then
		local n = tonumber(args)
		if n == nil or not isFinite(n) or n < 1 or n > 1000000 then
			return fail("usage: /xp <1-1000000>")
		end
		return { ok = true, command = { kind = "xp", amount = math.floor(n) }, error = nil }
	elseif name == "discover" then
		return { ok = true, command = { kind = "discover" }, error = nil }
	elseif name == "reclaim" then
		return { ok = true, command = { kind = "reclaim" }, error = nil }
	elseif name == "ult" then
		return { ok = true, command = { kind = "ult" }, error = nil }
	elseif name == "domain" then
		return { ok = true, command = { kind = "domain" }, error = nil }
	elseif name == "class" then
		local id = StudioDebugModel.resolveClass(args, classes)
		if id == nil then
			return fail(
				"unknown class (try: Inferno, Tidal, Tempest, Stone, Eclipse, Volt, Rime, Dawn)"
			)
		end
		return { ok = true, command = { kind = "class", classId = id }, error = nil }
	elseif name == "clearance" then
		local n = tonumber(args)
		if n == nil or not isFinite(n) then
			return fail("usage: /clearance <0-1>")
		end
		return {
			ok = true,
			command = { kind = "clearance", value = math.clamp(n, 0, 1) },
			error = nil,
		}
	end
	if name == "emote" then
		local id = string.lower(string.match(args, "^%s*(%a+)") or "")
		if StudioDebugModel.EMOTES[id] == nil then
			return fail("usage: /emote <ignite|roar>")
		end
		return { ok = true, command = { kind = "emote", emoteId = id }, error = nil }
	end
	if name == "servertier" then
		local id = StudioDebugModel.resolveClass(args, tiers or {})
		if id == nil then
			return fail("usage: /servertier <Novice|Sky|Domain>")
		end
		return { ok = true, command = { kind = "servertier", tierId = id }, error = nil }
	end
	return fail("not a command")
end

return StudioDebugModel
