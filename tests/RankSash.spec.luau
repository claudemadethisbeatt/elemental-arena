--!strict
-- The rank worn round the waist: raw linen in one knot at the beginning, a layered obi at the end, each rank told from the
-- last; never on one plane with anything else that is worn; and always that of the class being played, as it is played.
local Clothing = require("../src/shared/Config/Clothing")
local Cosmetics = require("../src/shared/Config/Cosmetics")
local Engine = require("./support/Engine")
local Play = require("./support/Play")
local RankSash = require("../src/shared/Config/RankSash")
local Ranks = require("../src/shared/Config/Ranks")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local Vector3 = Engine.roblox.Vector3
local FOUR = { "InfernoBrawler", "VoltHerald", "RimeWarden", "DawnTemplar" }

local function paints(sash: RankSash.Sash): { [string]: number }
	local out: { [string]: number } = {}
	for _, block in sash.blocks do
		out[block.paint] = (out[block.paint] or 0) + 1
	end
	return out
end

suite["fourteen ranks, fourteen sashes: each richer than the last, all of it on the hips and small enough to draw"] = function()
	local last, seen = 0, {}
	for i, entry in Ranks.ALL do
		local sash = RankSash.of("InfernoBrawler", entry.minLevel)
		TestKit.truthy(#sash.blocks > last, entry.rank.tag .. " is no richer than the one before")
		TestKit.truthy(#sash.blocks <= RankSash.MOST, entry.rank.tag .. ": " .. #sash.blocks)
		last = #sash.blocks
		-- one level less is still the rank before
		if i > 1 then
			local before = RankSash.of("InfernoBrawler", entry.minLevel - 1)
			TestKit.truthy(#before.blocks < #sash.blocks, entry.rank.tag .. " begins too early")
		end
		local rows = {}
		for _, block in sash.blocks do
			TestKit.equal(block.limb, Clothing.WAIST.limb, "a sash hangs on the hips")
			TestKit.truthy(
				sash.palette[block.paint],
				entry.rank.tag .. ": no colour " .. block.paint
			)
			for _, side in block.size do
				TestKit.truthy(side >= 0.05 and side <= 2.6, entry.rank.tag .. " has " .. side)
			end
			for _, number in block.at do
				TestKit.truthy(number == number and math.abs(number) < 60, "a place that is none")
			end
			table.insert(rows, table.concat(block.size, " ") .. "|" .. table.concat(block.at, " "))
		end
		local key = table.concat(rows, "\n")
		TestKit.falsy(seen[key], entry.rank.tag .. " is another's")
		seen[key] = true
	end
end

suite["the make goes up with the order: a knot, then a dyed cloth with a line, a cord, seams of metal, a clasp, one lit thread"] = function()
	for _, class in FOUR do
		for _, entry in Ranks.ALL do
			local order, tag = entry.rank.order, class .. " " .. entry.rank.tag
			local sash = RankSash.of(class, entry.minLevel)
			local has = paints(sash)
			TestKit.truthy((has.sash or 0) >= 4, tag .. ": a band, a knot, two ends")
			TestKit.equal(has.sashCord ~= nil, order >= 3, tag .. ": the cord")
			TestKit.equal(has.sashUnder ~= nil, order >= 4, tag .. ": the second layer")
			TestKit.equal(has.sashMetal ~= nil, order >= 3, tag .. ": metal, on the cord")
			TestKit.equal(has.sashSheen ~= nil, order >= 6, tag .. ": light")
			TestKit.truthy((has.sashSheen or 0) <= 2, tag .. ": a thread and a sign, no more")
			for _, block in sash.blocks do
				local paint = sash.palette[block.paint]
				if paint.material == "Neon" then
					local tallest = math.min(block.size[1], block.size[2])
					TestKit.truthy(tallest < 0.2, tag .. ": a glowing thread, not a lamp")
				end
			end
			if order == 1 then
				TestKit.equal(sash.palette, RankSash.of(FOUR[1], 1).palette, "raw for everybody")
			end
		end
	end
	-- from the second order on it is the class's own
	local cloth = {}
	for _, class in FOUR do
		local hex = RankSash.of(class, 100).palette.sash.hex
		TestKit.falsy(cloth[hex], class .. " wears another's colour")
		cloth[hex] = true
	end
	-- a level that is none is the first
	for _, level in { 0 / 0, -4, "x", math.huge * -1 } :: { any } do
		TestKit.equal(RankSash.of("VoltHerald", level).blocks, RankSash.of("VoltHerald", 1).blocks)
	end
end

-- The fifteen limbs of a square body where they stand, dressed by the real dresser.
local LIMBS: { [string]: { number } } = {
	Head = { 0, 1.5, 0, 1.2, 1.2, 1.2 },
	UpperTorso = { 0, 0.2, 0, 2, 1.6, 1 },
	LowerTorso = { 0, -0.8, 0, 2, 0.4, 1 },
}
for name, side in { Left = -1, Right = 1 } do
	LIMBS[name .. "UpperArm"] = { 1.5 * side, 0.4, 0, 1, 1.17, 1 }
	LIMBS[name .. "LowerArm"] = { 1.5 * side, -0.2, 0, 1, 1.05, 1 }
	LIMBS[name .. "Hand"] = { 1.5 * side, -0.8, 0, 1, 0.3, 1 }
	LIMBS[name .. "UpperLeg"] = { 0.5 * side, -1.2, 0, 1, 1.22, 1 }
	LIMBS[name .. "LowerLeg"] = { 0.5 * side, -2, 0, 1, 1.19, 1 }
	LIMBS[name .. "Foot"] = { 0.5 * side, -2.8, 0, 1, 0.3, 1 }
end

local function body(engine: any): any
	local model = Engine.roblox.Instance.new("Model")
	for name, at in LIMBS do
		local limb = Engine.roblox.Instance.new("Part")
		limb.Name = name
		limb.Size = Vector3.new(at[4], at[5], at[6])
		limb.CFrame = Engine.roblox.CFrame.new(at[1], at[2], at[3])
		limb.Parent = model
	end
	model.Parent = engine.workspace
	return model
end

suite["every rank with every set of armour and what hangs at the hip: no two faces on one plane, and one sash to a waist"] = function()
	local engine = Engine.new()
	local dresser = engine.client("Cosmetics/Dresser")
	local planes = engine.server("World/Builder/Planes")
	local tried = 0
	local function try(look: Cosmetics.Look, level: number, extra: string?)
		local model = body(engine)
		local dress = dresser.dress(model, look.id, true, true, { level = level, extra = extra })
		local clashes = planes.clashes(planes.index(Engine.baseParts(model)), 0.0075)
		if clashes[1] then
			local a, b = clashes[1].a.part, clashes[1].b.part
			error(
				string.format(
					"%s at %d: %s %s and %s %s, %.4f apart",
					look.set.name,
					level,
					a:GetAttribute("Limb") or a.Name,
					tostring(a.Size),
					b:GetAttribute("Limb") or b.Name,
					tostring(b.Size),
					clashes[1].gap
				)
			)
		end
		tried += 1
		dress.clear()
		model:Destroy()
	end
	local done: { [string]: boolean } = {}
	for _, look in Cosmetics.LOOKS do
		if not done[look.set.id] then
			done[look.set.id] = true
			for _, entry in Ranks.ALL do
				try(look, entry.minLevel)
			end
			try(look, 1000, "Satchel")
			try(look, 1000, "Lantern")
		end
	end
	TestKit.truthy(tried > 500, "tried on: " .. tried)
	-- armour with a belt or a sash of its own leaves it off
	for _, look in Cosmetics.LOOKS do
		if table.find(look.set.pieces, "belt") then
			local with = dresser.count(look.id, true, { level = 1 })
			local without = dresser.count(look.id)
			local own = 0
			for _, block in look.set.blocks do
				own += if block.piece == "belt" then 1 else 0
			end
			TestKit.equal(with, without - own + #RankSash.of(look.classId, 1).blocks, look.id)
			break
		end
	end
end

suite["it hangs safely: one joint to a piece on the hips, ends that swing with their bars, and nothing left when it comes off"] = function()
	local engine = Engine.new()
	local dresser = engine.client("Cosmetics/Dresser")
	for _, entry in Ranks.ALL do
		local model = body(engine)
		local before = #model:GetDescendants()
		local outfit = { level = entry.minLevel }
		local dress = dresser.dress(model, "DawnTemplar.1.Brass", false, true, outfit)
		local hanging = 0
		for _, part in model.Look:GetChildren() do
			if part:GetAttribute("Limb") ~= "LowerTorso" then
				continue
			end
			local joints = part:GetChildren()
			TestKit.equal(#joints, 1, entry.rank.tag)
			TestKit.equal(joints[1].Part0, model.LowerTorso)
			TestKit.truthy(part.Massless and not part.CanCollide and not part.Anchored)
			hanging += if joints[1].ClassName == "Motor6D" then 1 else 0
		end
		TestKit.truthy(hanging >= 2, entry.rank.tag .. ": its ends are loose")
		for i = 1, 60 do
			dress.live(i / 7, "fierce", i % 34)
			for _, part in model.Look:GetChildren() do
				local joint = part:FindFirstChildOfClass("Motor6D")
				if joint then
					local at = (joint.C0 * joint.Transform).Position
					TestKit.truthy(at.Magnitude == at.Magnitude and at.Magnitude < 5, "it flew off")
				end
			end
		end
		dress.clear()
		TestKit.equal(#model:GetDescendants(), before, entry.rank.tag .. " leaves something behind")
		model:Destroy()
	end
end

--------------------------------------------------------------------------------
-- In the game
--------------------------------------------------------------------------------

local function sashOf(character: any): { [string]: number }
	local out: { [string]: number } = {}
	for _, part in character.Look:GetChildren() do
		if part:GetAttribute("Limb") == "LowerTorso" then
			local key = part.Material.Name
			out[key] = (out[key] or 0) + 1
		end
	end
	return out
end

suite["in the game: every fighter wears their own, a new rank is put on at once, a level within one changes nothing"] = function()
	local g = Play.boot()
	Play.start(g)
	local engine, me = g.engine, g.player
	local profiles = engine.server("ProfileService")
	local other = Play.join(engine, "Other", Vector3.new(6, 3, 8))
	engine.advance(1)
	local dresser = engine.client("Cosmetics/Dresser")
	local function worn(player: any): number
		return #player.Character.Look:GetChildren()
	end
	local function wanted(player: any): number
		return dresser.count(player:GetAttribute("Look"), true, {
			level = player:GetAttribute("PlayerLevel"),
			hair = player:GetAttribute("Hair"),
			extra = player:GetAttribute("Extra"),
		})
	end
	TestKit.equal(worn(me), wanted(me), "at level " .. me:GetAttribute("PlayerLevel"))
	TestKit.falsy(sashOf(me.Character).Neon, "nothing glows on a beginner")
	local plain = worn(other)
	profiles.previewLevel(me, 1000)
	engine.advance(0.1)
	TestKit.equal(worn(me), wanted(me), "a legend's, at once")
	TestKit.truthy(sashOf(me.Character).Neon, "with its lit thread")
	TestKit.equal(worn(other), plain, "nobody else's changed")
	-- within a rank it is not even taken off
	profiles.previewLevel(me, 880)
	engine.advance(0.1)
	local folder = me.Character.Look
	profiles.previewLevel(me, 990)
	engine.advance(1)
	TestKit.equal(me.Character.Look, folder, "the same rank, the same sash")
	-- no badge hangs in the air beside anybody
	for _, player in { me, other } do
		for _, item in player.Character:GetDescendants() do
			local hangs = item:IsA("BillboardGui") and not string.find(item.Name, "ametag")
			TestKit.falsy(hangs, item:GetFullName())
		end
	end
end

suite["another class is another waist: the sash of the class one plays, at its own level, and the first one's on the way back"] = function()
	local g = Play.boot()
	Play.start(g)
	local engine, me = g.engine, g.player
	local profiles = engine.server("ProfileService")
	local LevelCurve = engine.shared("LevelCurve")
	local first = me:GetAttribute("ClassId")
	profiles.addXp(me, LevelCurve.totalFor(300), "test")
	engine.advance(0.8)
	TestKit.truthy(me:GetAttribute("PlayerLevel") >= 300)
	local high = sashOf(me.Character)
	TestKit.truthy(high.Metal, "metal at the end of its cord")
	local function become(class: string)
		TestKit.truthy(profiles.setClass(me, class) ~= false, class)
		-- never a moment in which the new class wears the old one's rank
		local tall = 0
		for _ = 1, 60 do
			engine.advance(1 / 60)
			local look = me.Character:FindFirstChild("Look")
			if look and string.find(me:GetAttribute("Look"), class, 1, true) then
				tall = math.max(tall, sashOf(me.Character).Metal or 0)
			end
		end
		return tall
	end
	local second = if first == "VoltHerald" then "RimeWarden" else "VoltHerald"
	become(second)
	TestKit.equal(me:GetAttribute("PlayerLevel"), 1, "a class never played")
	local raw = RankSash.of(second, 1)
	local hips = 0
	for _, part in me.Character.Look:GetChildren() do
		if part:GetAttribute("Limb") == "LowerTorso" and part.Material.Name == "Fabric" then
			local hex = part.Color:ToHex()
			hips += if string.upper(hex) == raw.palette.sash.hex then 1 else 0
		end
	end
	TestKit.truthy(hips >= 4, "raw linen, a band, a knot and two ends: " .. hips)
	TestKit.falsy(sashOf(me.Character).Metal, "and no metal of the other class")
	become(first)
	TestKit.truthy(me:GetAttribute("PlayerLevel") >= 300)
	TestKit.equal(sashOf(me.Character).Metal, high.Metal, "the first one's again")
end

return suite
