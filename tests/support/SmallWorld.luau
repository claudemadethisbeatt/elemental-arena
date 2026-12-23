--!strict
--[[
	A little valley with one of everything that lives, made by the real builder modules in a fresh mock engine, for tests
	that run the world's server and client halves. The whole valley takes seconds to build; this takes none.
]]
local Engine = require("./Engine")

local SmallWorld = {}

local Vector3 = Engine.roblox.Vector3
local CFrame = Engine.roblox.CFrame

SmallWorld.FAR = Vector3.new(0, 3, 8) -- on the shrine's floor, away from everything

local function build(engine: any): any
	local folder = Engine.roblox.Instance.new("Folder")
	folder.Name = "Valley"
	folder:SetAttribute("Version", engine.shared("World/WorldConfig").VERSION)
	folder:SetAttribute("Origin", Vector3.zero)
	local kit = engine.server("World/Builder/Kit")
	local make = engine.server("World/Builder/Interactives")
	local props = engine.server("World/Builder/Props")
	local stone = engine.server("World/Builder/Architecture").SHRINE
	local flora = engine.server("World/Builder/Flora")
	local glow = kit.SKIN.warmGlow
	local social = engine.server("World/Builder/Zones/Social")
	local arenas = engine.server("World/Builder/Zones/Arenas")
	kit.begin(Vector3.zero)
	props.pillar(folder, CFrame.new(-30, 0, 0), 8, 2.4, stone)
	props.barrel(folder, CFrame.new(-30, 0, 20), 1)
	props.stoneLantern(folder, CFrame.new(-30, 0, 34), 1, glow, true)
	props.dummy(folder, CFrame.new(-30, 0, -20))
	make.gate(folder, "Test Vault", "TEST VAULT", CFrame.new(40, 0, 40), 10, 10, glow, 2)
	make.brazier(folder, CFrame.new(46, 0, 30), 1, glow, stone, {
		gate = "Test Vault",
		action = "Light",
	})
	make.resonancePad(folder, CFrame.new(60, 0, 30), glow, "Test Vault")
	make.beacon(folder, "Confluence", CFrame.new(0, 0, -40), glow, stone)
	make.beacon(folder, "Moon", CFrame.new(-60, 0, -40), glow, stone)
	make.beacon(folder, "ForgeSanctum", CFrame.new(300, 0, 0), glow, stone)
	make.treasure(folder, "HubTerrace", CFrame.new(30, 0, -40))
	make.updraft(folder, 70, 0, 0, 5, 40, 56)
	make.launchPad(folder, 90, 0, 20, Vector3.new(90, 0, -30), 9)
	make.falls(folder, Vector3.new(80, 20, 60), 0, 8, 0)
	arenas.plain(folder, Vector3.new(0, 640, 250))
	social.pad(folder, CFrame.new(-14, 0, 30))
	social.sparRing(folder, Vector3.new(20, 0, 60))
	social.dojo(folder, CFrame.new(-50, 0, 60))
	social.gong(folder, CFrame.new(-20, 0, 60))
	social.bell(folder, Vector3.new(0, 17, 70))
	engine
		.server("World/Builder/Architecture")
		.lantern(folder, Vector3.new(-45, 7.5, 20), 1, 1, glow, true)
	flora.shrub(folder, 10, 8, 4, flora.JADE)
	flora.grass(folder, 14, 8, 4, flora.JADE)
	for _, part in Engine.baseParts(folder) do
		part.Position = part.CFrame.Position -- the mock keeps the two apart
	end
	return folder
end

-- An engine whose server builds this little world when it is asked for the valley. Remotes and requests are live.
function SmallWorld.engine(options: any?): any
	local engine = Engine.new(options)
	engine.Players.CharacterAutoLoads = false
	engine.replace("src/server/World/Builder/Main", {
		build = function()
			return build(engine), { parts = 1, trim = 0, props = 3, voxels = 0, seconds = 0 }
		end,
		clear = function() end,
	})
	if not (options and options.raw) then
		engine.server("Network").start()
	end
	-- a module first loaded inside a mock thread would suspend that thread, so load them here
	for _, name in
		{ "Kit", "Interactives", "Props", "Architecture", "Flora", "Zones/Social", "Zones/Arenas" }
	do
		engine.server("World/Builder/" .. name)
	end
	return engine
end

function SmallWorld.startServer(engine: any): any
	engine.server("ProfileService").start()
	local world = engine.server("World")
	world.start()
	engine.advance(0.1)
	return engine.workspace:FindFirstChild("Valley")
end

function SmallWorld.startClient(engine: any)
	local remotes = engine.game:GetService("ReplicatedStorage"):FindFirstChild("Remotes")
	engine.client("Requests").start(remotes:FindFirstChild("ActionRequest"))
	engine.client("World").start()
	engine.advance(0.1)
end

function SmallWorld.tagged(engine: any, tag: string): { any }
	local list = {}
	for _, item in engine.workspace:GetDescendants() do
		if item:HasTag(tag) then
			table.insert(list, item)
		end
	end
	return list
end

return SmallWorld
