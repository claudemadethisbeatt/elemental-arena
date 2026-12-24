--!strict
-- What nobody uses goes: a module no entry point loads, a function nobody calls, an attribute nobody reads, a clip nobody
-- plays. The source is read as text, without its comments, so that a mention is not a use.
local fs = require("@lune/fs")

local Engine = require("./support/Engine")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local function read(folder: string, into: { [string]: string })
	for _, name in fs.readDir(folder) do
		local path = folder .. "/" .. name
		if fs.isDir(path) then
			read(path, into)
		elseif string.sub(name, -5) == ".luau" then
			local text = string.gsub(fs.readFile(path), "%-%-%[(=*)%[.-%]%1%]", "")
			into[path] = string.gsub(text, "%-%-[^\n]*", "")
		end
	end
end

local SOURCE: { [string]: string }, TESTS: { [string]: string } = {}, {}
read("src", SOURCE)
read("tests", TESTS)

-- "src/client/Hud/Hud" for its file, and "src/client/World" for World/init.
local function nameOf(path: string): string
	local name = string.gsub(path, "%.luau$", "")
	name = string.gsub(name, "%.%l+$", "")
	return (string.gsub(name, "/init$", ""))
end

local function parentOf(name: string): string
	return string.match(name, "(.*)/") or ""
end

-- The modules a file requires, by name.
local function needs(path: string): { string }
	local list = {}
	local own = nameOf(path)
	for quoted in string.gmatch(SOURCE[path], 'require%(%s*"([^"]+)"') do
		local at = parentOf(own)
		for part in string.gmatch(quoted, "[^/]+") do
			at = if part == ".." then parentOf(at) elseif part == "." then at else at .. "/" .. part
		end
		table.insert(list, at)
	end
	for call in string.gmatch(SOURCE[path], "require(%b())") do
		local steps = string.gsub(call, ':WaitForChild%("(%w+)"%)', ".%1")
		local at = nil :: string?
		for step in string.gmatch(string.gsub(steps, '"[^"]*"', ""), "[%w_]+") do
			if at == nil then
				at = if step == "script"
					then own
					elseif step == "shared" then "src/shared"
					elseif step == "ReplicatedStorage" or step == "game" then "src"
					else nil
			elseif step == "Parent" then
				at = parentOf(at)
			elseif step ~= "ServerScriptService" then
				at ..= "/" .. (if at == "src" then string.lower(step) else step)
			end
		end
		if at then
			table.insert(list, at)
		end
	end
	return list
end

suite["every module is loaded by the server or the client, or bakes the valley"] = function()
	local files = {}
	for path in SOURCE do
		files[nameOf(path)] = path
	end
	local open = {
		"src/server/init.server.luau",
		"src/client/init.client.luau",
		"src/server/World/Bake.luau", -- lune run build
	}
	local seen = {}
	while #open > 0 do
		local path = table.remove(open) :: string
		if not seen[path] then
			seen[path] = true
			for _, name in needs(path) do
				if files[name] then
					table.insert(open, files[name])
				end
			end
		end
	end
	local alone = {}
	for path in SOURCE do
		if not seen[path] then
			table.insert(alone, path)
		end
	end
	table.sort(alone)
	TestKit.equal(table.concat(alone, "\n      "), "")
end

suite["every function a module gives away is called by somebody"] = function()
	local uses: { [string]: number } = {}
	for _, list in { SOURCE, TESTS } do
		for _, text in list do
			for word in string.gmatch(text, "[%a_][%w_]*") do
				uses[word] = (uses[word] or 0) + 1
			end
		end
	end
	local idle = {}
	for path, text in SOURCE do
		for name in string.gmatch(text, "\nfunction [%w_]+%.([%w_]+)") do
			if uses[name] == 1 then
				table.insert(idle, path .. " " .. name)
			end
		end
	end
	table.sort(idle)
	TestKit.equal(table.concat(idle, "\n      "), "")
end

suite["every value a module publishes is read by somebody"] = function()
	local reads: { [string]: number } = {}
	for _, list in { SOURCE, TESTS } do
		for _, text in list do
			for name in string.gmatch(text, "[%.:]([%a_][%w_]*)") do
				reads[name] = (reads[name] or 0) + 1
			end
			for name in string.gmatch(text, '"([%w_]+)"') do
				reads[name] = (reads[name] or 0) + 1
			end
		end
	end
	local idle = {}
	for path, text in SOURCE do
		for name in string.gmatch(text, "\n%u[%w_]*%.([%a_][%w_]*)%s*=[^=]") do
			if reads[name] == 1 then
				table.insert(idle, path .. " " .. name)
			end
		end
	end
	table.sort(idle)
	TestKit.equal(table.concat(idle, "\n      "), "")
end

-- Hooks a person reads in Studio (docs/STUDIO_TEST_PLAN.md S2 and S3).
local FOR_PEOPLE = { ServerReady = true, ClientReady = true }

suite["every attribute that is written is read"] = function()
	local mentions: { [string]: number } = {}
	for _, text in SOURCE do
		for quoted in string.gmatch(text, '"([%w_]+)"') do
			mentions[quoted] = (mentions[quoted] or 0) + 1
		end
	end
	local writes: { [string]: number } = {}
	for _, text in SOURCE do
		for name in string.gmatch(text, ':SetAttribute%(%s*"([%w_]+)"') do
			writes[name] = (writes[name] or 0) + 1
		end
	end
	local unread = {}
	for name, count in writes do
		if mentions[name] == count and not FOR_PEOPLE[name] then
			table.insert(unread, name)
		end
	end
	table.sort(unread)
	TestKit.equal(table.concat(unread, ", "), "")
end

-- Where clips are made; what only stands here is asked for by nobody.
local MAKERS =
	{ "ClipLibrary", "ClipFamilies", "ClassClips", "ClassMoves", "PlaceClips", "ExpressionClips" }

-- shortcut: any text that is the clip's name counts as asking for it; upgrade when a clip hides behind a word again.
suite["every clip is played by its name somewhere"] = function()
	local asked: { [string]: boolean } = {}
	for path, text in SOURCE do
		if not table.find(MAKERS, string.match(path, "([%w_]+)%.luau$") or "") then
			for quoted in string.gmatch(text, '"([%w_]+)"') do
				asked[quoted] = true
			end
		end
	end
	local families = Engine.new().client("Animation/ClipFamilies")
	for _, chained in families.CHAINS do
		asked[chained] = true
	end
	local idle, count = {}, 0
	for _, name in families.getClipNames() do
		-- "VoltHerald.MeleeHit1.Low" is MeleeHit1
		local base = string.gsub(string.gsub(name, "%.Mid$", ""), "%.Low$", "")
		base = string.match(base, "([%w_]+)$") or base
		count += 1
		if not asked[base] then
			table.insert(idle, name)
		end
	end
	TestKit.truthy(count > 100, "the clips were read")
	TestKit.equal(table.concat(idle, ", "), "")
end

return suite
