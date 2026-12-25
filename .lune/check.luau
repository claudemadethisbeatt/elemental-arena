--!strict
--[[
	Runs every check CI runs, in the same order. Usage (from the repo root): lune run check
	  1. StyLua format check (src, tests, .lune)
	  2. Selene lint
	  3. Rojo sourcemap, then luau-lsp type analysis of src/ with pinned Roblox definitions
	     (tests/ and .lune/ use Lune's @lune libraries, which the Roblox platform does not know)
	  4. Unit tests (lune run test)
	Pass --fix to format with StyLua instead of only checking. Every step runs even if one fails.
	Pass --without-tests to leave out step 4: CI runs it beside the others, on machines of its own.
]]

local fs = require("@lune/fs")
local net = require("@lune/net")
local process = require("@lune/process")

-- Keep equal to the luau-lsp pin in rokit.toml.
local LUAU_LSP_VERSION = "1.70.1"
local DEFINITIONS_URL = string.format(
	"https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/%s/scripts/globalTypes.d.luau",
	LUAU_LSP_VERSION
)
local DEFINITIONS_PATH = string.format(".cache/globalTypes-%s.d.luau", LUAU_LSP_VERSION)
local LUAU_PATHS = { "src", "tests", ".lune" }

local fix = table.find(process.args, "--fix") ~= nil
local withoutTests = table.find(process.args, "--without-tests") ~= nil

local function run(title: string, program: string, args: { string }): boolean
	print(string.format("\n== %s ==", title))
	local result = process.exec(program, args, { stdio = "inherit" })
	if not result.ok then
		print(string.format("!! %s failed (exit %d)", title, result.code))
	end
	return result.ok
end

local function ensureDefinitions(): boolean
	if fs.isFile(DEFINITIONS_PATH) then
		return true
	end
	print("Downloading Roblox type definitions for luau-lsp " .. LUAU_LSP_VERSION)
	local response = net.request(DEFINITIONS_URL)
	if not response.ok then
		print(
			string.format(
				"!! download failed: HTTP %d from %s",
				response.statusCode,
				DEFINITIONS_URL
			)
		)
		return false
	end
	if not fs.isDir(".cache") then
		fs.writeDir(".cache")
	end
	fs.writeFile(DEFINITIONS_PATH, response.body)
	return true
end

local styluaArgs = if fix then {} else { "--check" }
for _, path in LUAU_PATHS do
	table.insert(styluaArgs, path)
end

local results = {}
table.insert(
	results,
	{ "format", run(if fix then "stylua (fix)" else "stylua", "stylua", styluaArgs) }
)
table.insert(results, { "lint", run("selene", "selene", LUAU_PATHS) })

local typesOk = run(
	"rojo sourcemap",
	"rojo",
	{ "sourcemap", "default.project.json", "-o", "sourcemap.json" }
) and ensureDefinitions() and run("luau-lsp analyze", "luau-lsp", {
	"analyze",
	"--platform=roblox",
	"--sourcemap=sourcemap.json",
	"--definitions=" .. DEFINITIONS_PATH,
	"--base-luaurc=.luaurc",
	"src",
})
table.insert(results, { "types", typesOk })
if withoutTests then
	print("\n== unit tests == left out (--without-tests)")
else
	table.insert(results, { "tests", run("unit tests", "lune", { "run", "test" }) })
end

print("\n== summary ==")
local allOk = true
for _, entry in results do
	print(string.format("%-6s %s", entry[1], if entry[2] then "ok" else "FAILED"))
	allOk = allOk and entry[2]
end
if not allOk then
	process.exit(1)
end
