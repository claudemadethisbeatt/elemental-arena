--!strict
-- Who the four classes are: each a person of its own, on limbs that exist, with nothing over the eyes; and in the running
-- game a face that lives, clothes that trail, and room made for armour.
local Cosmetics = require("../src/shared/Config/Cosmetics")
local Engine = require("./support/Engine")
local Personas = require("../src/shared/Config/Personas")
local Play = require("./support/Play")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local Vector3 = Engine.roblox.Vector3
local FOUR = { "InfernoBrawler", "VoltHerald", "RimeWarden", "DawnTemplar" }
local LIMBS = { "Head", "UpperTorso", "LowerTorso" }
for _, side in { "Left", "Right" } do
	for _, limb in { "UpperArm", "LowerArm", "Hand", "UpperLeg", "LowerLeg", "Foot" } do
		table.insert(LIMBS, side .. limb)
	end
end

suite["four whole people: eyes, lids, brows, a mouth, hair and clothes, on limbs that exist, few enough to draw"] = function()
	for _, class in FOUR do
		local persona = Personas.BY_CLASS[class]
		TestKit.truthy(persona, class)
		TestKit.truthy(#persona.blocks <= Personas.MOST, class .. ": " .. #persona.blocks)
		local kinds: { [string]: number } = {}
		for _, block in persona.blocks do
			TestKit.truthy(table.find(LIMBS, block.limb), class .. " on " .. block.limb)
			TestKit.truthy(persona.palette[block.paint], class .. " painted " .. block.paint)
			for _, side in block.size do
				TestKit.truthy(side >= 0.05 and side <= 2.2, class .. " a side of " .. side)
			end
			TestKit.truthy(
				math.abs(block.at[1]) + math.abs(block.at[2]) + math.abs(block.at[3]) < 3,
				class .. ": near the body"
			)
			kinds[block.part or block.paint] = (kinds[block.part or block.paint] or 0) + 1
		end
		TestKit.equal(kinds.eye, 8, class .. ": two eyes of white, iris, pupil and light")
		for _, kind in { "lid", "brow" } do
			TestKit.equal(kinds[kind], 2, class .. " " .. kind)
		end
		TestKit.equal(kinds.mouth, 1, class)
		TestKit.truthy((kinds.hair or 0) >= 4, class .. " has hair")
		TestKit.truthy((kinds.tail or 0) >= 2, class .. ": something of it hangs")
		for _, name in { "skin", "cloth", "wear", "boots" } do
			TestKit.truthy(persona.palette[name], class .. " has no " .. name)
		end
	end
end

suite["nothing hangs over an eye"] = function()
	for _, class in FOUR do
		local persona = Personas.BY_CLASS[class]
		for _, eye in persona.blocks do
			if eye.part ~= "eye" then
				continue
			end
			for _, block in persona.blocks do
				local before = block.at[3] - block.size[3] / 2 < eye.at[3] - 0.05
				if block.limb ~= "Head" or block.part or not before then
					continue
				end
				-- turned pieces are taken as wide and as tall as they can reach
				local turn = math.rad(math.abs(block.at[6]))
				local wide = block.size[1] * math.cos(turn) + block.size[2] * math.sin(turn)
				local tall = block.size[2] * math.cos(turn) + block.size[1] * math.sin(turn)
				local clear = math.abs(block.at[1] - eye.at[1]) >= wide / 2
					or math.abs(block.at[2] - eye.at[2]) >= tall / 2
				TestKit.truthy(clear, class .. ": a piece of " .. block.paint .. " over an eye")
			end
		end
	end
end

suite["told apart as a shape alone, and no colour is another class's"] = function()
	local shapes, hair, skin = {}, {}, {}
	for _, class in FOUR do
		local persona = Personas.BY_CLASS[class]
		local out = {}
		for _, block in persona.blocks do
			if not block.part or block.part == "tail" then
				table.insert(
					out,
					table.concat(block.size, " ") .. "|" .. table.concat(block.at, " ")
				)
			end
		end
		table.sort(out)
		for other, theirs in shapes do
			local same = 0
			for _, row in out do
				same += if table.find(theirs, row) then 1 else 0
			end
			TestKit.truthy(same <= 3, class .. " and " .. other .. " share " .. same)
		end
		shapes[class] = out
		TestKit.falsy(hair[persona.palette.hair.hex], class .. ": somebody else's hair")
		TestKit.falsy(skin[persona.palette.skin.hex], class .. ": somebody else's skin")
		hair[persona.palette.hair.hex], skin[persona.palette.skin.hex] = true, true
	end
end

suite["armour takes the place of what would stick out of it, and never of the face or the hair"] = function()
	for _, look in Cosmetics.LOOKS do
		local persona = Personas.BY_CLASS[look.classId]
		local shown = Personas.shown(persona, look.set.pieces, true)
		TestKit.truthy(#shown <= #persona.blocks)
		local head = 0
		for _, block in shown do
			head += if block.limb == "Head" then 1 else 0
			for _, piece in block.under do
				TestKit.falsy(
					table.find(look.set.pieces, piece),
					look.id .. ": " .. block.paint .. " under " .. piece
				)
			end
		end
		local whole = 0
		for _, block in persona.blocks do
			whole += if block.limb == "Head" then 1 else 0
		end
		TestKit.equal(head, whole, look.id .. ": the head stays whole")
	end
	local all = Personas.shown(Personas.BY_CLASS.RimeWarden, {}, true)
	local far = Personas.shown(Personas.BY_CLASS.RimeWarden, {}, false)
	TestKit.truthy(#far < #all, "less of it from afar")
	for _, block in Personas.BY_CLASS.RimeWarden.blocks do
		if block.under[1] then
			TestKit.truthy(type(block.under[1]) == "string")
		end
	end
end

--------------------------------------------------------------------------------

-- A body with every limb, dressed as a class.
local function dressed(class: string): (any, any, any)
	local engine = Engine.new()
	local dresser = engine.client("Cosmetics/Dresser")
	local model = Engine.roblox.Instance.new("Model")
	for _, name in LIMBS do
		local limb = Engine.roblox.Instance.new("Part")
		limb.Name = name
		limb.Parent = model
	end
	local painted = Engine.roblox.Instance.new("Decal")
	painted.Name = "face"
	painted.Parent = model.Head
	model.Parent = engine.workspace
	local id = ""
	for _, look in Cosmetics.LOOKS do
		if look.classId == class then
			id = look.id
			break
		end
	end
	return engine, model, dresser.dress(model, id)
end

local function eyesOpen(model: any): number
	local tall = 0
	for _, part in model.Look:GetChildren() do
		if part:GetAttribute("Limb") == "Head" and part.Size.Z < 0.06 and part.Color.R > 0.9 then
			tall = math.max(tall, part.Size.Y)
		end
	end
	return tall
end

suite["the face lives: it blinks now and then, hardens in a fight, and shuts its eyes at a blow"] = function()
	for _, class in FOUR do
		local _, model, dress = dressed(class)
		TestKit.equal(model.Head.face.Transparency, 1, "Roblox's own face is gone")
		dress.live(100, "calm", 0)
		local open, shut, blinks, now = eyesOpen(model), 0, 0, 100
		TestKit.truthy(open > 0.15, class .. ": open")
		local was = false
		for _ = 1, 30 * 30 do
			now += 1 / 30
			dress.live(now, "calm", 0)
			local closed = eyesOpen(model) < open * 0.5
			shut += if closed then 1 / 30 else 0
			blinks += if closed and not was then 1 else 0
			was = closed
		end
		TestKit.truthy(
			blinks >= 4 and blinks <= 11,
			class .. " blinks in half a minute: " .. blinks
		)
		TestKit.truthy(shut < 2.5, "each time for a moment")
		dress.live(now + 0.001, "hurt", 0)
		TestKit.truthy(eyesOpen(model) < open * 0.5, "a blow")
		dress.live(now + 0.002, "calm", 0)
		dress.live(now + 1, "calm", 0)
		dress.clear()
		TestKit.equal(model:FindFirstChild("Look"), nil, "nothing of it stays")
	end
end

suite["what hangs trails behind a runner and comes down again, always outward"] = function()
	for _, class in FOUR do
		local _, model, dress = dressed(class)
		local function back(): number
			local far = 0
			for _, part in model.Look:GetChildren() do
				local weld = part:FindFirstChildOfClass("Weld")
				if weld and weld.C0.Position.Z > 0.5 then
					far = math.max(far, weld.C0.Position.Z)
				end
			end
			return far
		end
		dress.live(10, "calm", 0)
		local still = back()
		dress.live(10, "calm", 28)
		local running = back()
		TestKit.truthy(running > still + 0.15, class .. ": " .. still .. " to " .. running)
		dress.live(10, "calm", 0)
		TestKit.truthy(math.abs(back() - still) < 1e-6, class .. ": down again")
		dress.clear()
	end
end

suite["in the game: every fighter near by has a face, one far off is spared the small of it, and first person hides it"] = function()
	local g = Play.boot()
	Play.start(g)
	local engine, me = g.engine, g.player
	local other = Play.join(engine, "Other", Vector3.new(20, 3, 8))
	local function limbs(player: any)
		for _, name in LIMBS do
			if not player.Character:FindFirstChild(name) then
				local limb = Engine.roblox.Instance.new("Part")
				limb.Name = name
				limb.Parent = player.Character
			end
		end
	end
	limbs(me)
	limbs(other)
	engine.advance(1.2)
	local count = engine.client("Cosmetics/Dresser").count
	local look = other:GetAttribute("Look")
	TestKit.equal(#other.Character.Look:GetChildren(), count(look, true))
	Play.go(engine, other, Vector3.new(110, 3, 8))
	engine.advance(1)
	TestKit.equal(#other.Character.Look:GetChildren(), count(look, false), "far off")
	other.Character:SetAttribute("CombatState", "Stunned")
	engine.advance(0.2)
	TestKit.truthy(me.Character.Look, "one's own is always whole")
	TestKit.equal(#me.Character.Look:GetChildren(), count(me:GetAttribute("Look"), true))
	for _, part in me.Character.Look:GetChildren() do
		TestKit.truthy(part:GetAttribute("Limb"), "first person knows what it is part of")
		TestKit.falsy(part.CanCollide or part.CanQuery or part.CanTouch, "nobody can touch it")
	end
end

return suite
