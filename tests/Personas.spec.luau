--!strict
-- Who the four classes are: each a person of its own, on limbs that exist, with nothing over the eyes; and in the running
-- game a face that lives, clothes that trail, and room made for armour. And how it is all put on: one joint to a piece, no
-- two layers on one plane, slimmer limbs that weigh what they weighed, and a waist left free for the sign of rank.
local Clothing = require("../src/shared/Config/Clothing")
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
				TestKit.truthy(side >= 0.05 and side <= 2.4, class .. " a side of " .. side)
			end
			TestKit.truthy(
				math.abs(block.at[1]) + math.abs(block.at[2]) + math.abs(block.at[3]) < 3.6,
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
				local joint = part:FindFirstChildOfClass("Motor6D")
				if joint then
					far = math.max(far, (joint.C0 * joint.Transform).Position.Z)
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

-- The fifteen limbs of a square R15 body where they are when it stands still: middle and size.
local STANDING: { [string]: { number } } = {
	Head = { 0, 1.5, 0, 1.2, 1.2, 1.2 },
	UpperTorso = { 0, 0.2, 0, 2, 1.6, 1 },
	LowerTorso = { 0, -0.8, 0, 2, 0.4, 1 },
}
for name, side in { Left = -1, Right = 1 } do
	STANDING[name .. "UpperArm"] = { 1.5 * side, 0.4, 0, 1, 1.17, 1 }
	STANDING[name .. "LowerArm"] = { 1.5 * side, -0.2, 0, 1, 1.05, 1 }
	STANDING[name .. "Hand"] = { 1.5 * side, -0.8, 0, 1, 0.3, 1 }
	STANDING[name .. "UpperLeg"] = { 0.5 * side, -1.2, 0, 1, 1.22, 1 }
	STANDING[name .. "LowerLeg"] = { 0.5 * side, -2, 0, 1, 1.19, 1 }
	STANDING[name .. "Foot"] = { 0.5 * side, -2.8, 0, 1, 0.3, 1 }
end

local function standing(engine: any): any
	local model = Engine.roblox.Instance.new("Model")
	for name, at in STANDING do
		local limb = Engine.roblox.Instance.new("Part")
		limb.Name = name
		limb.Size = Vector3.new(at[4], at[5], at[6])
		limb.CFrame = Engine.roblox.CFrame.new(at[1], at[2], at[3])
		limb.Parent = model
	end
	model.Parent = engine.workspace
	return model
end

-- One look of every set there is.
local function sets(): { Cosmetics.Look }
	local out, seen = {}, {}
	for _, look in Cosmetics.LOOKS do
		if not seen[look.set.id] then
			seen[look.set.id] = true
			table.insert(out, look)
		end
	end
	return out
end

suite["no two faces of cloth, armour, hair or skin lie on one plane, in any set, with any hair and any extra"] = function()
	local engine = Engine.new()
	local dresser = engine.client("Cosmetics/Dresser")
	local planes = engine.server("World/Builder/Planes")
	local HEADGEAR = { band = true, horns = true, visor = true, crown = true, sunCrest = true }
	local tried, first = 0, {}
	local function try(look: Cosmetics.Look, outfit: any, name: string)
		local model = standing(engine)
		local dress = dresser.dress(model, look.id, true, true, outfit)
		local parts = Engine.baseParts(model)
		for _, clash in planes.clashes(planes.index(parts), 0.0075) do
			local a, b = clash.a.part, clash.b.part
			error(
				string.format(
					"%s: %s (%s) and %s (%s), %.4f apart",
					name,
					a:GetAttribute("Limb") or a.Name,
					tostring(a.Size),
					b:GetAttribute("Limb") or b.Name,
					tostring(b.Size),
					clash.gap
				)
			)
		end
		tried += 1
		dress.clear()
		model:Destroy()
	end
	for _, look in sets() do
		try(look, {}, look.set.name)
		local onHead = not first[look.classId]
		first[look.classId] = true
		for _, piece in look.set.pieces do
			onHead = onHead or HEADGEAR[piece] == true
		end
		if onHead then
			for hair in Personas.STYLES do
				try(look, { hair = hair }, look.set.name .. " with " .. hair)
			end
		end
		for _, extra in Cosmetics.EXTRAS do
			if #extra.blocks > 0 then
				try(look, { extra = extra.id }, look.set.name .. " with " .. extra.id)
			end
		end
	end
	TestKit.truthy(tried > 500, "tried on: " .. tried)
end

suite["every piece hangs on its limb by one joint, weighs nothing, and is in nobody's way; only what moves has a motor"] = function()
	local engine = Engine.new()
	local dresser = engine.client("Cosmetics/Dresser")
	for _, look in sets() do
		local model = standing(engine)
		local dress = dresser.dress(model, look.id)
		local held, moving = 0, 0
		for _, part in model.Look:GetChildren() do
			TestKit.falsy(part.CanCollide or part.CanQuery or part.CanTouch, look.id .. " is solid")
			TestKit.truthy(part.Massless, look.id .. " weighs something")
			TestKit.falsy(part.Anchored, look.id .. " is nailed to the air")
			local joints = part:GetChildren()
			TestKit.equal(#joints, 1, look.id .. ": one joint to a piece")
			local joint = joints[1]
			TestKit.equal(joint.Part0, model:FindFirstChild(part:GetAttribute("Limb")), "its limb")
			TestKit.equal(joint.Part1, part, "and itself")
			TestKit.truthy(joint.ClassName == "Weld" or joint.ClassName == "Motor6D")
			held += 1
			moving += if joint.ClassName == "Motor6D" then 1 else 0
		end
		TestKit.equal(held, dress.parts, look.id .. ": none is loose")
		-- a face, and what hangs or turns: far from everything
		TestKit.truthy(moving >= 12 and moving < held * 0.5, look.id .. " moves " .. moving)
		-- what is moved is moved by the motor; no joint's own offset is ever written again
		local offsets = {}
		for _, part in model.Look:GetChildren() do
			offsets[part] = part:GetChildren()[1].C0
		end
		for i = 1, 40 do
			dress.live(50 + i / 10, if i % 3 == 0 then "fierce" else "calm", i)
			dress.spin(50 + i / 10)
		end
		for part, offset in offsets do
			TestKit.equal(part:GetChildren()[1].C0, offset, look.id .. ": an offset was rewritten")
		end
		dress.clear()
		model:Destroy()
	end
end

suite["arms and legs are drawn slimmer and weigh the same, and are put back when the clothes come off"] = function()
	local engine = Engine.new()
	local model = standing(engine)
	local before = {}
	for name in STANDING do
		before[name] = model[name].Size
	end
	local look = Cosmetics.LOOKS[1]
	local dresser = engine.client("Cosmetics/Dresser")
	for _ = 1, 3 do
		local dress = dresser.dress(model, look.id)
		for name, size in before do
			local limb = model[name]
			local measure = Clothing.SLIM[string.gsub(string.gsub(name, "Left", ""), "Right", "")]
			TestKit.equal(limb.Size.Y, size.Y, name .. " is as long as it was")
			if measure then
				TestKit.truthy(limb.Size.X < size.X and limb.Size.Z < size.Z, name .. " is slimmer")
				local was = size.X * size.Y * size.Z * 0.7
				local now = limb.Size.X * limb.Size.Y * limb.Size.Z
				TestKit.truthy(
					math.abs(now * limb.CustomPhysicalProperties.Density - was) < 0.01,
					name .. " weighs what it did"
				)
			else
				TestKit.equal(limb.Size, size, name .. " is left alone")
			end
		end
		dress.clear()
		for name, size in before do
			TestKit.equal(model[name].Size, size, name .. " is itself again")
			TestKit.equal(model[name].CustomPhysicalProperties, nil, name)
		end
	end
end

suite["layers: each further out than the last on every side, never into the chest, and a hem goes with its cloth"] = function()
	for limb in Clothing.SLIM do
		local lastOut, lastIn, lastDeep = 0, 0, 0
		for layer = 1, Clothing.LAYERS do
			local out, inner, deep = Clothing.reach(limb, layer)
			TestKit.truthy(out > lastOut + 0.02 and deep > lastDeep + 0.02, limb .. " " .. layer)
			TestKit.truthy(inner > lastIn + 0.0075, limb .. " " .. layer .. ", toward the body")
			lastOut, lastIn, lastDeep = out, inner, deep
			-- an arm's middle is half a stud outside the chest, a leg's half a stud from the other leg's side
			TestKit.truthy(inner <= 0.53, limb .. " " .. layer .. " grows into the body")
		end
	end
	for _, class in FOUR do
		local _, model, dress = dressed(class)
		local persona = Personas.BY_CLASS[class]
		local hems = 0
		for _, block in persona.blocks do
			if block.lead then
				hems += 1
				TestKit.equal(block.limb, block.lead.limb, "sewn on")
				TestKit.equal(block.under, block.lead.under, "and gone with it")
			end
		end
		TestKit.truthy(hems >= 2, class .. " has hems: " .. hems)
		-- the distance between a hem and the end of its cloth never changes
		local function frames(): { any }
			local out = {}
			for _, part in model.Look:GetChildren() do
				local joint = part:FindFirstChildOfClass("Motor6D")
				if joint and part:GetAttribute("Limb") == "LowerTorso" then
					table.insert(out, joint.C0 * joint.Transform)
				end
			end
			return out
		end
		dress.live(10, "calm", 0)
		local still = frames()
		dress.live(10.3, "calm", 26)
		local running = frames()
		TestKit.truthy(#still >= 2, class)
		local kept = 0
		for i = 1, #still - 1 do
			for k = i + 1, #still do
				local was = (still[i]:Inverse() * still[k]).Position
				local is = (running[i]:Inverse() * running[k]).Position
				kept += if (was - is).Magnitude < 1e-3 then 1 else 0
			end
		end
		TestKit.truthy(kept >= 1, class .. ": every hem came off its cloth")
		dress.clear()
	end
end

suite["the waist is left free in front, for what is worn there to show a rank"] = function()
	local waist = Clothing.WAIST
	local _, _, deep = Clothing.reach(waist.limb, waist.layer)
	local function look(name: string, block: any)
		if block.limb ~= waist.limb then
			return
		end
		local low, high = block.at[2] - block.size[2] / 2, block.at[2] + block.size[2] / 2
		if high > waist.low + 0.02 and low < waist.high then
			TestKit.truthy(
				-(block.at[3] - block.size[3] / 2) <= deep + 1e-6,
				string.format("%s stands out in front of the waist", name)
			)
		end
	end
	for _, class in FOUR do
		for _, block in Personas.BY_CLASS[class].blocks do
			look(class, block)
		end
	end
	for _, item in sets() do
		for _, block in item.set.blocks do
			look(item.set.name .. " " .. block.piece, block)
		end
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
	local sash = { level = other:GetAttribute("PlayerLevel") }
	TestKit.equal(#other.Character.Look:GetChildren(), count(look, true, sash))
	Play.go(engine, other, Vector3.new(110, 3, 8))
	engine.advance(1)
	TestKit.equal(#other.Character.Look:GetChildren(), count(look, false, sash), "far off")
	other.Character:SetAttribute("CombatState", "Stunned")
	engine.advance(0.2)
	TestKit.truthy(me.Character.Look, "one's own is always whole")
	sash = { level = me:GetAttribute("PlayerLevel") }
	TestKit.equal(#me.Character.Look:GetChildren(), count(me:GetAttribute("Look"), true, sash))
	for _, part in me.Character.Look:GetChildren() do
		TestKit.truthy(part:GetAttribute("Limb"), "first person knows what it is part of")
		TestKit.falsy(part.CanCollide or part.CanQuery or part.CanTouch, "nobody can touch it")
	end
end

return suite
