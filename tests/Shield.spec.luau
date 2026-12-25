--!strict
-- The shield is there for exactly as long as the guard is: through the real key and server for the local fighter, and by
-- the server's published state for everybody else. Nothing else may take it away, and nothing may leave it behind.
local Engine = require("./support/Engine")
local Play = require("./support/Play")
local QualityPresets = require("../src/shared/World/QualityPresets")
local TestKit = require("./TestKit")
local suite: TestKit.Suite = {}

local Vector3 = Engine.roblox.Vector3
local FIELD = Vector3.new(200, 3, 100)

local function pair(): (any, any, any, any)
	local g = Play.watched()
	Play.start(g)
	local foe = Play.join(g.engine, "B", FIELD + Vector3.new(0, 0, -6))
	Play.go(g.engine, g.player, FIELD)
	g.engine.workspace.CurrentCamera.CFrame =
		Engine.roblox.CFrame.new(FIELD + Vector3.new(0, 8, 20))
	g.engine.advance(0.5)
	return g.engine, g.player, foe, g.engine.client("Feedback/GuardShield")
end

-- The plates on the screen that can be seen, and the nearest and farthest of them from a body.
local function seen(engine: any, player: any): (number, number)
	local folder = engine.workspace:FindFirstChild("GuardShields")
	local n, far = 0, 0
	for _, part in if folder then folder:GetChildren() else {} do
		if part.Transparency < 0.95 then
			n += 1
			far = math.max(far, (part.CFrame.Position - player.root.Position).Magnitude)
		end
	end
	return n, far
end

suite["held, it stays as long as the server blocks, turns with the body, and goes when the key is let go"] = function()
	local engine, player, _, shield = pair()
	local held = Play.press(engine, "F")
	engine.advance(0.05)
	TestKit.truthy(shield.isUp(player.Character), "at once")
	for second = 1, 4 do -- the server itself ends a guard after five
		engine.advance(1)
		TestKit.equal(player.Character:GetAttribute("CombatState"), "Blocking")
		local n, far = seen(engine, player)
		TestKit.truthy(n >= 5 and far < 4.5, second .. " s: " .. n .. " plates, " .. far)
	end
	player.place(FIELD + Vector3.new(9, 0, 0), nil, Vector3.new(1, 0, 0))
	engine.advance(1 / 30)
	local folder = engine.workspace:FindFirstChild("GuardShields")
	local middle, n = Vector3.zero, 0
	for _, part in folder:GetChildren() do
		if part.Transparency < 0.95 then
			middle += part.CFrame.Position
			n += 1
		end
	end
	local way = middle / n - player.root.Position
	TestKit.truthy(way.X > 1.5 and math.abs(way.Z) < 0.6, "before the chest, where it looks")
	Play.release(engine, held)
	engine.advance(0.4)
	TestKit.falsy(shield.isUp(player.Character), "down with the key")
	TestKit.equal(seen(engine, player), 0)
end

suite["somebody else's guard is seen on every preset, however long, and however faint others are set"] = function()
	local engine, _, foe, shield = pair()
	engine.client("Settings/Clarity").enemyVfx = 0.05
	foe.Character:SetAttribute("CombatState", "Blocking")
	for _, preset in QualityPresets.ORDER do
		engine.client("World/Graphics").setPreset(preset)
		engine.advance(7)
		TestKit.truthy(shield.isUp(foe.Character), preset)
		TestKit.truthy(seen(engine, foe) >= 5, preset .. ": and one can see it")
	end
	foe:SetAttribute("ClassId", "DawnTemplar")
	engine.advance(0.1)
	TestKit.equal(seen(engine, foe), 13, "the class changed under it: its own ring")
	foe.Character:SetAttribute("CombatState", "Idle")
	engine.advance(0.3)
	TestKit.equal(shield.counts(), 0, "down with the server's word")
	local _, plates = shield.counts()
	for _ = 1, 20 do
		foe.Character:SetAttribute("CombatState", "Blocking")
		engine.advance(0.1)
		foe.Character:SetAttribute("CombatState", "Idle")
		engine.advance(0.2)
	end
	local _, after = shield.counts()
	TestKit.equal(after, plates, "the same plates every time")
	engine.client("Settings/Clarity").enemyVfx = 1
end

suite["stunned, defeated, respawned or gone: no shield is left, on anybody"] = function()
	local engine, player, foe, shield = pair()
	local held = Play.press(engine, "F")
	engine.advance(0.5)
	engine.server("Combat").stun(player, 1)
	engine.advance(0.3)
	TestKit.falsy(shield.isUp(player.Character), "broken")
	engine.advance(1.5)
	TestKit.truthy(shield.isUp(player.Character), "the key is still down: up again")
	local old = player.Character
	engine.server("Combat").damage(player, 1000)
	engine.advance(0.2)
	TestKit.falsy(shield.isUp(old), "a fallen body holds nothing")
	Play.release(engine, held)
	engine.advance(12)
	TestKit.falsy(shield.isUp(player.Character), "nor does the next")
	engine.server("Combat").blockStart(foe)
	engine.advance(0.3)
	TestKit.truthy(shield.isUp(foe.Character), "theirs")
	engine.leave(foe)
	engine.advance(0.1)
	TestKit.equal(shield.counts(), 0, "gone with them")
	TestKit.equal(seen(engine, player), 0)
end

-- How the plates of a guard are now: how far before the chest on average, how wide, how solid, and their first colour.
local function shape(engine: any, player: any): (number, number, number, any)
	local before, wide, solid, n = 0, 0, 0, 0
	local color = nil
	for _, part in engine.workspace:FindFirstChild("GuardShields"):GetChildren() do
		if part.Transparency < 0.95 then
			local off = player.root.CFrame:PointToObjectSpace(part.CFrame.Position)
			before -= off.Z
			wide = math.max(wide, math.abs(off.X), off.Y)
			solid += 1 - part.Transparency
			color = color or part.Color
			n += 1
		end
	end
	return before / n, wide, solid / n, color
end

suite["a blow drives it back and lights it, once, with the arms behind it; then it stands as before"] = function()
	local engine, player, foe = pair()
	local combat = engine.server("Combat")
	local animator = engine.client("Animation/ProceduralAnimator")
	local held = Play.press(engine, "F")
	engine.advance(1)
	local before, _, solid = shape(engine, player)
	combat.areaHit(foe, player.UserId, foe.root.Position, 20, 0, true)
	engine.advance(1 / 60)
	local back, _, lit = shape(engine, player)
	TestKit.truthy(back < before - 0.15, "driven at the body: " .. before .. " to " .. back)
	TestKit.truthy(lit > solid, "and lit")
	TestKit.truthy(animator.isPlaying("BlockHit"), "the arms give as well")
	TestKit.equal(player.Character:GetAttribute("CombatState"), "Blocking")
	engine.advance(0.7)
	local after = shape(engine, player)
	TestKit.truthy(math.abs(after - before) < 0.02, "out again")
	TestKit.truthy(
		animator.isPlaying("Block") and not animator.isPlaying("BlockHit"),
		"and up again"
	)
	Play.release(engine, held)
end

suite["what a guard has left is to be seen in it: whole while fresh, apart and another colour when nearly broken"] = function()
	local engine, player, foe, shield = pair()
	TestKit.equal(shield.strain(100), 0)
	TestKit.equal(shield.strain(60), 0, "nothing to see before it matters")
	TestKit.truthy(shield.strain(30) > 0.4 and shield.strain(30) < 0.6)
	TestKit.equal(shield.strain(0), 1)
	local combat = engine.server("Combat")
	local held = Play.press(engine, "F")
	engine.advance(1)
	local _, fresh, _, first = shape(engine, player)
	local guard = 0
	while player.Character:GetAttribute("CombatStamina") > 30 and guard < 20 do
		combat.areaHit(foe, player.UserId, foe.root.Position, 10, 0, true)
		engine.advance(0.1)
		guard += 1
	end
	engine.advance(0.3)
	TestKit.equal(player.Character:GetAttribute("CombatState"), "Blocking", "worn, not broken")
	local _, worn, _, last = shape(engine, player)
	TestKit.truthy(worn > fresh * 1.04, "wider: " .. fresh .. " to " .. worn)
	TestKit.truthy(last ~= first, "another colour")
	Play.release(engine, held)
end

suite["a press the server refuses shows for a moment only"] = function()
	local engine, player, _, shield = pair()
	shield.press(player.Character) -- nothing was sent: the server never blocks
	engine.advance(0.2)
	TestKit.truthy(shield.isUp(player.Character), "ahead of the server's word")
	engine.advance(0.8)
	TestKit.equal(shield.counts(), 0, "which never came")
end

suite["a dummy keeps its arms up behind its shield, and gets them back after"] = function()
	local engine, _, _, shield = pair()
	local poser = engine.client("Animation/RemotePoser")
	local body = engine.body(FIELD + Vector3.new(4, 0, 0))
	body.Parent = engine.workspace
	shield.watch(body)
	body:SetAttribute("CombatState", "Blocking")
	engine.advance(20)
	TestKit.truthy(shield.isUp(body) and poser.isPlaying(body), "twenty seconds")
	body:SetAttribute("CombatState", "Idle")
	engine.advance(0.6)
	TestKit.falsy(shield.isUp(body) or poser.isPlaying(body), "and down")
	body:Destroy()
end

return suite
