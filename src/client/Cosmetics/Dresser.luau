--!strict
--[[
	Puts a person (Config/Personas: a face, hair, clothes), the sash of their rank (Config/RankSash) and over it a look and one extra (Config/Cosmetics) on a body: one
	small part per block, joined to its limb, or placed once for a figure in a window. The parts exist only on this screen. They have no mass and nothing can touch or hit them, so a fighter in a
	seven-piece armour is exactly the fighter the server knows. Parts that come off are kept and worn again.

	Arms and legs are drawn slimmer than they are (Config/Clothing), so that sleeves have room beside the chest. Their joints
	and their mass do not change, and the server never hears of it.

	Every piece has one joint, to its limb, and nothing pulls it from two sides (Animation/WornJoints).

	A person lives (`live`): the eyes blink, lids, brows and mouth go with the mood of the moment, and what hangs from the
	head, the shoulders and the hips swings, and trails behind somebody who runs.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local Clothing = require(ReplicatedStorage.Shared.Config.Clothing)
local Config = require(ReplicatedStorage.Shared.Config.Cosmetics)
local Personas = require(ReplicatedStorage.Shared.Config.Personas)
local RankSash = require(ReplicatedStorage.Shared.Config.RankSash)
local WornJoints = require("../Animation/WornJoints")

-- What is worn beside the look: another style of hair (Config/Hairs), one of Cosmetics.EXTRAS, and the sash that belongs to a
-- `level` of the look's class.
export type Outfit = { hair: string?, extra: string?, level: number? }

export type Mood = "calm" | "fierce" | "hurt"

export type Dress = {
	spin: (now: number) -> (),
	-- the face and whatever hangs, for a body in this mood that moves at `speed` studs a second and turns at `turn` radians a
	-- second, to the left positive
	live: (now: number, mood: Mood, speed: number, turn: number?) -> (),
	-- in a window, where nothing is welded: every piece back on its limb, after the limbs were moved
	follow: () -> (),
	clear: () -> (),
	-- is every piece still on the limb it was put on? A limb the game replaced leaves its armour behind
	whole: () -> boolean,
	-- colours the cloth under the armour again, where something else has coloured it since
	tint: () -> (),
	parts: number,
}

type Laid = { part: Part, limb: BasePart, at: CFrame }
type Turning = { set: (CFrame) -> (), at: CFrame, turns: number }
type Living = {
	kind: Personas.Part,
	part: Part,
	set: (CFrame) -> (),
	at: CFrame,
	size: Vector3,
	side: number, -- of the face: 1 right, -1 left
	-- a tail turns about its upper end, outward from the body
	upper: Vector3,
	out: number,
	phase: number,
	-- a hem: it goes wherever this one goes
	lead: Living?,
	now: CFrame,
}
type Feature = {
	open: number,
	browDown: number,
	browTurn: number,
	mouthTall: number,
	mouthWide: number,
}

local Dresser = {}

local MOST_SPARE = 420
local MOODS: { [string]: Feature } = {
	calm = { open = 1, browDown = 0, browTurn = 0, mouthTall = 1, mouthWide = 1 },
	fierce = { open = 0.78, browDown = 0.05, browTurn = 9, mouthTall = 1.8, mouthWide = 1.15 },
	hurt = { open = 0.2, browDown = -0.03, browTurn = -15, mouthTall = 2.2, mouthWide = 0.7 },
}
local BLINK_SECONDS = 0.13
local BLINK_EVERY = 3.1 -- and up to as much again by chance
local SHUT = 0.12 -- of an eye's height, closed
local MOST_LIFT = 42 -- degrees a tail flies up behind a runner
local MOST_SWING = 24 -- and swings aside in a turn, or forward when the runner stops
local GIVES = 6 -- how quickly cloth takes up what the body does, a second
local spare: { Part } = {}

local SHAPES: { [string]: Enum.PartType } = {
	Block = Enum.PartType.Block,
	Wedge = Enum.PartType.Wedge,
	Ball = Enum.PartType.Ball,
	Cylinder = Enum.PartType.Cylinder,
}
-- Cloth of the body under the armour.
local CLOTHED =
	{ "UpperTorso", "LowerTorso", "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg" }
local CHEST = { "UpperTorso" } -- where a person wears no shirt, or another than the trousers' cloth
local SHOD = { "LeftFoot", "RightFoot" }
local BARE = {
	"Head",
	"LeftUpperArm",
	"RightUpperArm",
	"LeftLowerArm",
	"RightLowerArm",
	"LeftHand",
	"RightHand",
}

local function take(): Part
	local part = table.remove(spare)
	if part then
		return part
	end
	local made = Instance.new("Part")
	made.Name = "Worn"
	made.CanCollide, made.CanQuery, made.CanTouch, made.CastShadow = false, false, false, false
	made.Massless = true
	return made
end

local function give(part: Part)
	part.Parent = nil
	part:ClearAllChildren()
	if #spare < MOST_SPARE then
		table.insert(spare, part)
	else
		part:Destroy()
	end
end

-- Draws arms and legs at the width clothes are made for. What they weigh stays the same. Returns what puts them back.
local function slim(body: Model): () -> ()
	local before: { [BasePart]: { size: Vector3, physics: PhysicalProperties? } } = {}
	for name, measure in Clothing.SLIM do
		for _, side in { "Left", "Right" } do
			local limb = body:FindFirstChild(side .. name)
			if not (limb and limb:IsA("BasePart")) then
				continue
			end
			local size = limb.Size
			local wanted = Vector3.new(measure[1], size.Y, measure[2])
			if (size - wanted).Magnitude < 1e-3 then
				continue -- a copy of a body that was slimmed already
			end
			before[limb] = { size = size, physics = limb.CustomPhysicalProperties }
			-- a body is plastic to the server, whatever cloth its limbs are painted as here
			local own = limb.CustomPhysicalProperties
				or PhysicalProperties.new(Enum.Material.Plastic)
			local share = size.X * size.Z / (wanted.X * wanted.Z)
			limb.CustomPhysicalProperties = PhysicalProperties.new(
				own.Density * share,
				own.Friction,
				own.Elasticity,
				own.FrictionWeight,
				own.ElasticityWeight
			)
			limb.Size = wanted
		end
	end
	return function()
		for limb, was in before do
			if limb.Parent then
				local own: any = limb -- most had no properties of their own, but their material's: nil puts that back
				own.Size, own.CustomPhysicalProperties = was.size, was.physics
			end
		end
	end
end

type Paint = { color: Color3, material: Enum.Material, transparency: number }

local function material(name: string): Enum.Material
	return (Enum.Material :: any)[name]
end

local function addPalette(
	colours: { [string]: Paint },
	palette: { [string]: Personas.Paint }
): { [string]: Paint }
	for name, paint in palette do
		colours["own " .. name] = {
			color = Color3.fromHex(paint.hex),
			material = material(paint.material),
			transparency = 0,
		}
	end
	return colours
end

local function paints(look: Config.Look): { [string]: Paint }
	local persona: Personas.Persona? = Personas.BY_CLASS[look.classId]
	local class = Classes[look.classId]
	local glow, accent = Color3.fromHex(class.palette.glow), Color3.fromHex(class.palette.accent)
	local finish = look.finish
	local toward = Color3.fromHex(finish.toward)
	local black = Color3.new(0.04, 0.035, 0.04)
	local colours: { [string]: Paint } = {
		plate = {
			color = accent:Lerp(toward, finish.bend):Lerp(black, finish.dark * 0.6),
			material = material(finish.plate),
			transparency = 0,
		},
		trim = {
			color = if finish.trim == "Neon" then glow else glow:Lerp(toward, 0.55),
			material = material(finish.trim),
			transparency = 0,
		},
		cloth = {
			color = accent:Lerp(black, 0.45 + finish.dark * 0.3),
			material = Enum.Material.Fabric,
			transparency = 0,
		},
		glow = { color = glow, material = Enum.Material.Neon, transparency = 0.08 },
	}
	if persona then
		addPalette(colours, persona.palette)
		-- a darker finish has darker cloth
		local wear = colours["own wear"]
		wear.color = wear.color:Lerp(black, finish.dark * 0.35)
		colours.cloth = wear
	end
	return colours
end

local EXTRAS: { [string]: Config.Extra } = {}
for _, extra in Config.EXTRAS do
	EXTRAS[extra.id] = extra
end

-- What of a look the sash of a rank takes the place of: one waist, one thing round it.
local GIRDLES = { "belt", "sash" }

-- What is put on for a look: the person it belongs to, as far as the armour leaves room, the sash, the armour, as far as the
-- extra does, and the extra. Without `fine` the small pieces of face and cloth are left out.
local function piecesOf(look: Config.Look, fine: boolean, outfit: Outfit?): { any }
	local persona: Personas.Persona? = Personas.BY_CLASS[look.classId]
	local level = if outfit then outfit.level else nil
	local pieces = look.set.pieces
	if level then
		pieces = table.clone(pieces)
		for _, girdle in GIRDLES do
			local at = table.find(pieces, girdle)
			if at then
				table.remove(pieces, at)
			end
		end
	end
	local out: { any } = if persona
		then Personas.shown(
			persona :: Personas.Persona,
			pieces,
			fine,
			if outfit then outfit.hair else nil
		)
		else {}
	if level then
		for _, block in RankSash.of(look.classId, level).blocks do
			if fine or not block.fine then
				table.insert(out, block)
			end
		end
	end
	local extra: Config.Extra? = if outfit and outfit.extra then EXTRAS[outfit.extra] else nil
	for _, block in look.set.blocks do
		if
			table.find(pieces, block.piece)
			and not (extra and table.find(extra.instead, block.piece))
		then
			table.insert(out, block)
		end
	end
	if extra then
		table.move(extra.blocks, 1, #extra.blocks, #out + 1, out)
	end
	return out
end

-- How many pieces that is.
function Dresser.count(lookId: string, fine: boolean?, outfit: Outfit?): number
	local look = Config.BY_ID[lookId]
	return if look then #piecesOf(look, fine ~= false, outfit) else 0
end

-- Has this body every limb the look hangs on? A body arrives on a client piece by piece, and what is dressed too early
-- goes without the rest for its whole life.
function Dresser.ready(body: Model, lookId: string, outfit: Outfit?): boolean
	local look = Config.BY_ID[lookId]
	if not look then
		return false
	end
	for _, block in piecesOf(look, true, outfit) do
		if body:FindFirstChild(block.limb) == nil then
			return false
		end
	end
	return true
end

-- `still`: the body stands in a window, where nothing simulates; parts are anchored where they belong. `fine` false: seen
-- from afar.
function Dresser.dress(
	body: Model,
	lookId: string,
	still: boolean?,
	fine: boolean?,
	outfit: Outfit?
): Dress?
	local look = Config.BY_ID[lookId]
	if not look then
		return nil
	end
	local colours = paints(look)
	if outfit and outfit.level then
		addPalette(colours, RankSash.of(look.classId, outfit.level).palette)
	end
	local persona: Personas.Persona? = Personas.BY_CLASS[look.classId]
	local folder = Instance.new("Folder")
	folder.Name = "Look"
	local worn: { Part } = {}
	local limbs: { [BasePart]: boolean } = {}
	local turning: { Turning } = {}
	local living: { Living } = {}
	local laid: { Laid } = {}
	local hung: { [any]: Living } = {}
	local broaden = slim(body)
	for _, block in piecesOf(look, fine ~= false, outfit) do
		local limb = body:FindFirstChild(block.limb)
		if not (limb and limb:IsA("BasePart")) then
			continue
		end
		limbs[limb] = true
		local paint = if block.paint then colours["own " .. block.paint] else colours[block.role]
		local at = block.at
		local place = CFrame.new(at[1], at[2], at[3])
			* CFrame.Angles(math.rad(at[4]), math.rad(at[5]), math.rad(at[6]))
		local part = take()
		part.Shape = SHAPES[block.shape]
		part.Size = Vector3.new(block.size[1], block.size[2], block.size[3])
		part.Color, part.Material, part.Transparency =
			paint.color, paint.material, paint.transparency
		part.Anchored = still == true
		part.LocalTransparencyModifier = 0
		part.CFrame = limb.CFrame * place
		local set: ((CFrame) -> ())? = nil
		if still then
			local own: Laid = { part = part, limb = limb, at = place }
			table.insert(laid, own)
			set = function(frame)
				own.at = frame
				part.CFrame = limb.CFrame * frame
			end
		else
			local moves = block.part ~= nil or block.spin ~= nil
			set = WornJoints.hang(limb, part, place, moves)
		end
		part:SetAttribute("Limb", block.limb)
		part.Parent = folder
		table.insert(worn, part)
		if block.spin and set then
			table.insert(turning, { set = set, at = place, turns = block.spin })
		end
		if block.part and set then
			-- the upper end of what hangs, however the piece itself is turned
			local half = Vector3.new(0, part.Size.Y / 2, 0)
			local own: Living = {
				kind = block.part,
				part = part,
				set = set,
				at = place,
				size = part.Size,
				side = if at[1] < 0 then -1 else 1,
				upper = if place.UpVector.Y < 0 then -half else half,
				out = if at[3] < 0 then 1 else -1,
				phase = #living * 0.7,
				lead = if block.lead then hung[block.lead] else nil,
				now = place,
			}
			hung[block] = own
			table.insert(living, own)
		end
	end
	local function cover(names: { string }, paint: Paint?)
		if paint == nil then
			return
		end
		for _, name in names do
			local limb = body:FindFirstChild(name)
			if limb and limb:IsA("BasePart") and limb.Color ~= paint.color then
				limb.Color, limb.Material = paint.color, paint.material
			end
		end
	end
	local function tint()
		cover(CLOTHED, colours["own cloth"] or colours.cloth)
		cover(CHEST, colours["own shirt"])
		cover(BARE, colours["own skin"])
		cover(SHOD, colours["own boots"])
	end
	tint()
	-- the face Roblox paints on a head would look out from under the one that is put there
	local head = body:FindFirstChild("Head")
	if persona and head then
		for _, item in head:GetChildren() do
			if item:IsA("Decal") then
				item.Transparency = 1
			end
		end
	end
	folder.Parent = body
	local blinkAt, shownFace = 0, ""
	local function look_(now: number, mood: Mood)
		if now > blinkAt + BLINK_SECONDS then
			blinkAt = now + BLINK_EVERY * (1 + math.random())
		end
		local blinks = now >= blinkAt and mood ~= "hurt"
		local key = mood .. (if blinks then " shut" else "")
		if key == shownFace then
			return
		end
		shownFace = key
		local feature = MOODS[mood]
		local open = if blinks then SHUT else feature.open
		local tall = 0
		for _, piece in living do
			tall = math.max(tall, if piece.kind == "eye" then piece.size.Y else 0)
		end
		for _, piece in living do
			local size = piece.size
			if piece.kind == "eye" then
				piece.part.Size = Vector3.new(size.X, math.max(0.05, size.Y * open), size.Z)
			elseif piece.kind == "lid" then
				piece.set(CFrame.new(0, -tall / 2 * (1 - open), 0) * piece.at)
			elseif piece.kind == "brow" then
				piece.set(
					CFrame.new(0, -feature.browDown, 0)
						* piece.at
						* CFrame.Angles(0, 0, math.rad(feature.browTurn * piece.side))
				)
			elseif piece.kind == "mouth" then
				piece.part.Size =
					Vector3.new(size.X * feature.mouthWide, size.Y * feature.mouthTall, size.Z)
			end
		end
	end
	-- cloth is always a moment behind the body: the pace and the turn as it has them so far. No physics: two numbers that follow
	local had, aside, last = 0, 0, nil :: number?
	local function trail(now: number, speed: number, turn: number)
		local dt = math.clamp(now - (last or now), 0, 0.1)
		last = now
		local catch = 1 - math.exp(-dt * GIVES)
		had += (speed - had) * catch
		aside += (math.clamp(turn * 6, -MOST_SWING, MOST_SWING) - aside) * catch
		local brake = math.clamp((had - speed) * 1.2, 0, MOST_SWING)
		local lift, fast = math.min(MOST_LIFT, speed * 1.4), math.min(1, speed / 26)
		for _, piece in living do
			local lead = piece.lead
			if lead then
				piece.set(lead.now * lead.at:Inverse() * piece.at)
			elseif piece.kind == "tail" then
				local flutter = math.sin(now * 1.7 + piece.phase) * 1.8 * (1 - fast)
					+ math.sin(now * 11 + piece.phase) * 5 * fast
				-- in front of the legs cloth is blown against them: it hangs and stirs, and swings out when they stop
				local behind = piece.at.Position.Z > 0
				local flown = if behind then math.max(0, lift - brake) else brake
				piece.now = piece.at
					* CFrame.new(piece.upper)
					* CFrame.Angles(
						math.rad((flown + flutter) * piece.out),
						0,
						math.rad(if behind then -aside else aside)
					)
					* CFrame.new(-piece.upper)
				piece.set(piece.now)
			end
		end
	end
	-- a body that is destroyed takes its parts with it: they cannot be worn again
	local gone = false
	local watching = body.Destroying:Once(function()
		gone = true
	end)
	return {
		parts = #worn,
		tint = tint,
		whole = function()
			if gone or folder.Parent ~= body then
				return false
			end
			for limb in limbs do
				if limb.Parent ~= body then
					return false
				end
			end
			return true
		end,
		follow = function()
			for _, piece in laid do
				piece.part.CFrame = piece.limb.CFrame * piece.at
			end
		end,
		spin = function(now)
			for _, piece in turning do
				piece.set(piece.at * CFrame.Angles(0, 0, now * piece.turns / 60 * math.pi * 2))
			end
		end,
		live = function(now, mood, speed, turn)
			look_(now, mood)
			trail(now, speed, turn or 0)
		end,
		clear = function()
			table.clear(living)
			if not gone then
				watching:Disconnect()
				broaden()
				for _, part in worn do
					give(part)
				end
				folder:Destroy()
			end
			table.clear(worn)
			table.clear(turning)
			table.clear(laid)
			table.clear(limbs)
		end,
	}
end

function Dresser.spareParts(): number
	return #spare
end

return Dresser
