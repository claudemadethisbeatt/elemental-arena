--!strict
--[[
	Puts a look (Config/Cosmetics) on a body: one small part per block, welded to its limb, or placed once for a figure in a
	window. The parts exist only on this screen. They have no mass and nothing can touch or hit them, so a fighter in a
	seven-piece armour is exactly the fighter the server knows. Parts that come off are kept and worn again.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local Config = require(ReplicatedStorage.Shared.Config.Cosmetics)

export type Dress = {
	spin: (now: number) -> (),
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

local Dresser = {}

local MOST_SPARE = 220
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

type Paint = { color: Color3, material: Enum.Material, transparency: number }

local function material(name: string): Enum.Material
	return (Enum.Material :: any)[name]
end

local function paints(look: Config.Look): { [string]: Paint }
	local class = Classes[look.classId]
	local glow, accent = Color3.fromHex(class.palette.glow), Color3.fromHex(class.palette.accent)
	local finish = look.finish
	local toward = Color3.fromHex(finish.toward)
	local black = Color3.new(0.04, 0.035, 0.04)
	return {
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
end

-- Has this body every limb the look hangs on? A body arrives on a client piece by piece, and what is dressed too early
-- goes without the rest for its whole life.
function Dresser.ready(body: Model, lookId: string): boolean
	local look = Config.BY_ID[lookId]
	if not look then
		return false
	end
	for _, block in look.set.blocks do
		if body:FindFirstChild(block.limb) == nil then
			return false
		end
	end
	return true
end

-- `still`: the body stands in a window, where nothing simulates; parts are anchored where they belong.
function Dresser.dress(body: Model, lookId: string, still: boolean?): Dress?
	local look = Config.BY_ID[lookId]
	if not look then
		return nil
	end
	local colours = paints(look)
	local folder = Instance.new("Folder")
	folder.Name = "Look"
	local worn: { Part } = {}
	local limbs: { [BasePart]: boolean } = {}
	local turning: { Turning } = {}
	local laid: { Laid } = {}
	for _, block in look.set.blocks do
		local limb = body:FindFirstChild(block.limb)
		if not (limb and limb:IsA("BasePart")) then
			continue
		end
		limbs[limb] = true
		local paint = colours[block.role]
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
		local set: (CFrame) -> ()
		if still then
			table.insert(laid, { part = part, limb = limb, at = place })
			set = function(frame)
				part.CFrame = limb.CFrame * frame
			end
		else
			local weld = Instance.new("Weld")
			weld.Part0, weld.Part1 = limb, part
			weld.C0 = place
			weld.Parent = part
			set = function(frame)
				weld.C0 = frame
			end
		end
		part:SetAttribute("Limb", block.limb)
		part.Parent = folder
		table.insert(worn, part)
		if block.spin then
			table.insert(turning, { set = set, at = place, turns = block.spin })
		end
	end
	local function tint()
		for _, name in CLOTHED do
			local limb = body:FindFirstChild(name)
			if limb and limb:IsA("BasePart") and limb.Color ~= colours.cloth.color then
				limb.Color = colours.cloth.color
			end
		end
	end
	tint()
	folder.Parent = body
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
		clear = function()
			if not gone then
				watching:Disconnect()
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
