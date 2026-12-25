--!strict
--[[
	The whole game in one mock engine, ready to play: both real entry points started, PLAY pressed, the first dive
	landed. For tests that press keys and buttons and look at what the server and the screen say.
]]
local Engine = require("./Engine")
local SmallWorld = require("./SmallWorld")

local Play = {}

local Enum = Engine.roblox.Enum
local Vector3 = Engine.roblox.Vector3

export type Game = { engine: any, player: any }

Play.FAR = SmallWorld.FAR

-- Start both halves; what the client sends arrives at the server, and the other way round. The window is in the background as
-- far as the valley's decoration goes, which then moves 25 times a second instead of 60 (World/Quality.paced): every test
-- that is not about it runs a fifth faster for that. One that is starts its game with `Play.watched`.
function Play.boot(options: any?): Game
	local engine = SmallWorld.engine(options or { raw = true, studio = false })
	local player = engine.join("A", SmallWorld.FAR)
	engine.startServer()
	engine.advance(0.5)
	engine.wire(player)
	engine.startClient()
	engine.advance(0.5)
	engine.client("World/Quality").away = true
	return { engine = engine, player = player }
end

-- The same with somebody looking: everything there is to see moves with every frame.
function Play.watched(options: any?): Game
	local g = Play.boot(options)
	g.engine.client("World/Quality").away = false
	return g
end

function Play.press(engine: any, key: string, kind: string?): any
	local input = {
		UserInputType = Enum.UserInputType[kind or "Keyboard"],
		KeyCode = if kind then nil else Enum.KeyCode[key],
		Position = Vector3.new(0, 0, 0),
	}
	engine.input.InputBegan:Fire(input, false)
	return input
end

function Play.release(engine: any, input: any)
	engine.input.InputEnded:Fire(input, false)
end

function Play.tap(engine: any, key: string, kind: string?)
	local input = Play.press(engine, key, kind)
	engine.advance(0.05)
	Play.release(engine, input)
end

function Play.find(root: any, name: string): any
	return root:FindFirstChild(name, true)
end

function Play.click(button: any)
	assert(button, "no such button")
	Engine.signalOf(button, "Activated"):Fire()
	Engine.signalOf(button, "MouseButton1Click"):Fire()
end

-- Put a player somewhere as the server would: the movement check lets it stand.
function Play.go(engine: any, player: any, at: any)
	player.Character:SetAttribute("TeleportedAt", engine.now())
	player.place(at)
	engine.advance(0.4)
end

-- Bring a diving player down to the floor and let the landing pass. Nobody looks at the valley meanwhile.
function Play.land(engine: any, player: any, at: any?)
	local quality = engine.client("World/Quality")
	local away = quality.away
	quality.away = true
	for _ = 1, 200 do
		if player.Character:GetAttribute("SpawnDropState") ~= "Diving" then
			break
		end
		local now = player.root.Position
		player.place(Vector3.new(now.X, math.max(3, now.Y - 6), now.Z), Vector3.new(0, -60, 0))
		engine.advance(0.05)
	end
	player.place(at or SmallWorld.FAR)
	engine.advance(4)
	quality.away = away
end

-- Another player who has joined, pressed PLAY and landed, and stands at `at`. A player who only joins is still behind the
-- start menu: nobody can hurt them and no duel takes them (Server/SpawnDropService).
function Play.join(engine: any, name: string, at: any): any
	local player = engine.join(name, at)
	for _ = 1, 40 do
		if player.Character then
			break
		end
		engine.advance(0.25)
	end
	assert(player.Character, name .. " has no body")
	engine.advance(0.5)
	engine.request(player, "SkyDropRequest", nil)
	engine.advance(0.3)
	Play.land(engine, player, at)
	return player
end

-- Press PLAY and, as a new player must, choose a class: the drop is asked for only then. Leaves them in the air.
function Play.enter(g: Game)
	Play.click(Play.find(g.player.screen, "PlayButton"))
	g.engine.advance(0.3)
	local card = Play.find(g.player.screen, "Card_InfernoBrawler")
	if card then
		Play.click(card:FindFirstChild("Pick"))
		g.engine.advance(0.3)
	end
end

-- The first step into a land shows it (World/Arrivals). This ends that, as any key would, for all the tests that are about
-- something else, and puts the camera behind the player, where Roblox's own script would have it: the mock has none.
function Play.arrived(engine: any, player: any)
	engine.client("World/Arrivals").skip()
	-- a shot that is over with its first frame, in place of a camera that takes a second to ease back
	engine.client("Feedback/CameraFeel").play({
		frame = function()
			return nil
		end,
	})
	engine.advance(1 / 30)
	local at = player.root.Position
	engine.workspace.CurrentCamera.CFrame =
		Engine.roblox.CFrame.lookAt(at + Vector3.new(0, 5, 12), at + Vector3.new(0, 1, 0))
end

function Play.start(g: Game)
	Play.enter(g)
	Play.land(g.engine, g.player)
	Play.arrived(g.engine, g.player)
end

return Play
