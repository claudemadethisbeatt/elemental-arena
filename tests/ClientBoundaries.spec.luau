--!strict
-- The client presents; the server decides (AGENTS.md rules 1, 2 and 5; DECISIONS D-024). This reads the source of
-- every client module and fails on the patterns a second runtime would need: moving or healing a fighter, talking
-- to the server outside Requests, taking the camera, writing joints or the Animate script outside Animation/, and
-- progression. The patterns are the ones Developer 2's pull request #31 uses; the rules are the ones its
-- integration pull request has to meet (docs/DEVELOPER2_INTEGRATION_BRIEF.md). A legitimate new owner is added to
-- the allow list below, in a pull request both developers can see; it is not worked around.
local TestKit = require("./TestKit")
local fs = require("@lune/fs")
local suite: TestKit.Suite = {}

local CLIENT = "src/client"

-- Luau string patterns. `[^=]` after an assignment keeps `==` comparisons out.
type Rule = {
	why: string,
	patterns: { string },
	-- Path prefixes (from the repository root) that may use them.
	allowed: { string },
}

local RULES: { [string]: Rule } = {
	noFighterMotion = {
		why = "movement, jumps and health belong to the server (Server/Movement, Server/Combat)",
		patterns = {
			"%f[%a]LinearVelocity",
			"BodyVelocity",
			"ApplyImpulse",
			"ChangeState",
			"AssemblyLinearVelocity%s*=[^=]",
			"WalkSpeed%s*=[^=]",
			"JumpPower%s*=[^=]",
			"JumpHeight%s*=[^=]",
			"%.Health%s*=[^=]",
		},
		allowed = {},
	},
	oneRemoteUser = {
		why = "only Requests sends intent, through the one ActionRequest remote (Net/Contract)",
		patterns = { "FireServer", "InvokeServer" },
		allowed = { "src/client/Requests.luau" },
	},
	noRemoteCreation = {
		why = "remotes are declared in Net/Contract and created only by Server/Network",
		patterns = { 'Instance%.new%(%s*"Remote' },
		allowed = {},
	},
	oneCameraOwner = {
		why = "one camera owner (Feedback/CameraFeel); a menu or HUD asks it, it does not take the camera",
		patterns = { "CameraType%s*=[^=]", "CameraSubject%s*=[^=]" },
		allowed = { "src/client/Feedback/CameraFeel.luau" },
	},
	oneAnimationOwner = {
		why = "one animation owner per character (Animation/): joints and the Animate script are its alone",
		patterns = { "%.Transform%s*=[^=]", '"Animate"' },
		allowed = { "src/client/Animation/" },
	},
	noProgression = {
		why = "levels, cooldown reduction and banners are not approved scope (docs/PHASE3_PLAN.md)",
		patterns = { "require%([^)]*Progression" },
		allowed = {},
	},
}

-- Comments say why a rule exists and may name what it forbids.
local function stripComments(source: string): string
	local text = string.gsub(source, "%-%-%[(=*)%[.-%]%1%]", "")
	text = string.gsub(text, "%-%-[^\n]*", "")
	return text
end

local function violations(source: string, rule: Rule): { string }
	local found = {}
	local text = stripComments(source)
	for _, pattern in rule.patterns do
		if string.find(text, pattern) then
			table.insert(found, pattern)
		end
	end
	return found
end

local function isAllowed(path: string, rule: Rule): boolean
	for _, prefix in rule.allowed do
		if string.sub(path, 1, #prefix) == prefix then
			return true
		end
	end
	return false
end

local function collect(dir: string, out: { string })
	for _, name in fs.readDir(dir) do
		local path = dir .. "/" .. name
		if fs.isDir(path) then
			collect(path, out)
		elseif string.sub(name, -5) == ".luau" then
			table.insert(out, path)
		end
	end
end

local function clientFiles(): { string }
	local files = {}
	collect(CLIENT, files)
	table.sort(files)
	TestKit.truthy(#files > 0, "no client modules found")
	return files
end

local function breaches(ruleName: string): { string }
	local rule = RULES[ruleName]
	local out = {}
	for _, path in clientFiles() do
		if isAllowed(path, rule) then
			continue
		end
		for _, pattern in violations(fs.readFile(path), rule) do
			table.insert(out, path .. " uses " .. pattern)
		end
	end
	return out
end

local function expectClean(ruleName: string)
	local out = breaches(ruleName)
	TestKit.equal(#out, 0, RULES[ruleName].why .. ":\n      " .. table.concat(out, "\n      "))
end

suite["the scanner finds a planted violation, and ignores comments"] = function()
	local rule = RULES.noFighterMotion
	TestKit.equal(
		#violations('local lv = Instance.new("LinearVelocity")', rule),
		1,
		"a planted LinearVelocity is found"
	)
	TestKit.equal(#violations("humanoid.WalkSpeed = 0", rule), 1, "a WalkSpeed write is found")
	TestKit.equal(
		#violations("if humanoid.WalkSpeed == 0 then", rule),
		0,
		"a comparison is not a write"
	)
	TestKit.equal(#violations("-- no LinearVelocity here", rule), 0, "a line comment is ignored")
	TestKit.equal(
		#violations("--[[ ChangeState\nApplyImpulse ]]\nlocal x = 1", rule),
		0,
		"a block comment is ignored"
	)
	TestKit.equal(
		#violations('local p = require("../Config/ProgressionModel")', RULES.noProgression),
		1,
		"a progression require is found"
	)
end

suite["no client module moves, launches or heals a fighter"] = function()
	expectClean("noFighterMotion")
end

suite["only Requests sends to the server, and no client creates a remote"] = function()
	expectClean("oneRemoteUser")
	expectClean("noRemoteCreation")
end

suite["only CameraFeel takes the camera"] = function()
	expectClean("oneCameraOwner")
end

suite["only Animation/ writes joints or touches the Animate script"] = function()
	expectClean("oneAnimationOwner")
end

suite["no client module requires progression"] = function()
	expectClean("noProgression")
end

return suite
