--!strict
--[[
	The shield of a guard, on every fighter and dummy, for exactly as long as the guard is up. The server's CombatState is
	the only thing that keeps it: no timer, no pool and no crowd can take it down while that says "Blocking", and it goes
	the moment it says anything else (let go, broken, stunned, defeated) or the body does. The fighter who pressed sees it
	at once, a moment before the server's word.

	It stands before the chest and turns with the body, thin enough to see a blow coming through it. Each class has its own:

	  Inferno  three slabs of banked heat, leaning into the blow
	  Volt     a cage of rods, no two the same height, with a bolt across it
	  Rime     one cut face of ice with four facets folded back from it
	  Dawn     an eight-sided ring round an upright cross of light

	GuardFx draws what happens to a guard; this is the guard.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Clarity = require("../Settings/Clarity")
local FxTint = require("../Vfx/FxTint")
local OwnerLook = require("../Vfx/OwnerLook")
local RemotePoser = require("../Animation/RemotePoser")

-- One plate: where its middle is from the shield's, how it is turned (degrees) and its size.
type Plate = { at: { number }, turn: { number }, size: { number }, edge: boolean? }
type Shield = {
	class: string,
	parts: { Part },
	plates: { Plate },
	shown: number, -- 0 to 1: how far it is up
	pressedAt: number, -- when its fighter raised it on this screen, ahead of the server
}

local GuardShield = {}

local REACH = 2.1 -- studs before the chest
local RISE, FALL = 1 / 0.09, 1 / 0.12 -- a second
local GRACE = 0.45 -- the server's word may take this long to arrive (as for a charge, Vfx/ChargeFx)
local PANE, EDGE = 0.62, 0.3 -- how much one sees through
local OWN_EYES = 0.9 -- and through one's own eyes
local LEAST = 0.45 -- a guard is something to see, however faint others' effects are set
local HOLD_SECONDS = 6 -- of a dummy's arms, before they are taken up afresh

local function ring(count: number, radius: number): { Plate }
	local out: { Plate } = {}
	for i = 1, count do
		local angle = i / count * math.pi * 2
		table.insert(out, {
			at = { math.sin(angle) * radius, math.cos(angle) * radius, 0 },
			turn = { 0, 0, -math.deg(angle) },
			size = { 2 * radius * math.tan(math.pi / count), 0.14, 0.1 },
			edge = true,
		})
	end
	return out
end

local dawn = ring(8, 1.75)
table.insert(dawn, { at = { 0, 0, 0 }, turn = { 0, 0, 0 }, size = { 0.5, 2.9, 0.06 } })
table.insert(dawn, { at = { 0, 0.45, 0 }, turn = { 0, 0, 0 }, size = { 2.1, 0.5, 0.06 } })

local SHAPES: { [string]: { Plate } } = {
	InfernoBrawler = {
		{ at = { 0, 1.05, 0.25 }, turn = { -16, 0, 4 }, size = { 2.5, 1.05, 0.08 } },
		{ at = { 0, 0.05, 0 }, turn = { -16, 0, -3 }, size = { 3.1, 1.15, 0.08 } },
		{ at = { 0, -1, 0.25 }, turn = { -16, 0, 5 }, size = { 2.3, 0.95, 0.08 } },
		{ at = { 0, 1.6, 0.05 }, turn = { -16, 0, 4 }, size = { 2.3, 0.1, 0.1 }, edge = true },
		{ at = { 0, 0.62, -0.18 }, turn = { -16, 0, -3 }, size = { 2.9, 0.1, 0.1 }, edge = true },
		{ at = { 0, -0.52, 0.08 }, turn = { -16, 0, 5 }, size = { 2.1, 0.1, 0.1 }, edge = true },
	},
	VoltHerald = {
		{ at = { -1.5, 0.1, 0.5 }, turn = { 0, 28, 0 }, size = { 0.12, 2.4, 0.12 }, edge = true },
		{ at = { -0.75, 0.3, 0.12 }, turn = { 0, 14, 0 }, size = { 0.12, 3.3, 0.12 }, edge = true },
		{ at = { 0, -0.1, 0 }, turn = { 0, 0, 0 }, size = { 0.12, 2.7, 0.12 }, edge = true },
		{ at = { 0.75, 0.4, 0.12 }, turn = { 0, -14, 0 }, size = { 0.12, 3.5, 0.12 }, edge = true },
		{ at = { 1.5, 0, 0.5 }, turn = { 0, -28, 0 }, size = { 0.12, 2.2, 0.12 }, edge = true },
		{ at = { -0.75, 0.55, 0.1 }, turn = { 0, 0, 24 }, size = { 1.7, 0.1, 0.08 }, edge = true },
		{ at = { 0.75, 0.35, 0.1 }, turn = { 0, 0, -38 }, size = { 1.8, 0.1, 0.08 }, edge = true },
		{ at = { 0, 0.1, 0.2 }, turn = { 0, 0, 0 }, size = { 2.8, 2.2, 0.05 } },
	},
	RimeWarden = {
		{ at = { 0, 0.05, 0 }, turn = { 0, 0, 45 }, size = { 1.9, 1.9, 0.1 } },
		{ at = { -1.15, 0.95, 0.3 }, turn = { 18, 30, 45 }, size = { 1.1, 1.5, 0.08 } },
		{ at = { 1.15, 0.95, 0.3 }, turn = { 18, -30, -45 }, size = { 1.1, 1.5, 0.08 } },
		{ at = { -1.15, -0.85, 0.3 }, turn = { -18, 30, -45 }, size = { 1.1, 1.5, 0.08 } },
		{ at = { 1.15, -0.85, 0.3 }, turn = { -18, -30, 45 }, size = { 1.1, 1.5, 0.08 } },
		{ at = { 0, 1.45, 0.05 }, turn = { 0, 0, 0 }, size = { 0.12, 0.9, 0.12 }, edge = true },
		{ at = { 0, -1.35, 0.05 }, turn = { 0, 0, 0 }, size = { 0.12, 0.9, 0.12 }, edge = true },
	},
	DawnTemplar = dawn,
}

local shields: { [Model]: Shield } = {}
local spare: { Part } = {}
local folder: Folder? = nil
local stepping: RBXScriptConnection? = nil

local function take(): Part
	local parent = folder
	if parent == nil or parent.Parent == nil then
		local made = Instance.new("Folder")
		made.Name = "GuardShields"
		made.Parent = workspace
		folder, parent = made, made
		table.clear(spare) -- whatever was kept went with the old folder
	end
	local kept = table.remove(spare)
	if kept then
		return kept
	end
	local part = Instance.new("Part")
	part.Name = "ShieldPlate"
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
	part.Parent = parent
	return part
end

local function give(shield: Shield)
	for _, part in shield.parts do
		part.Transparency = 1
		table.insert(spare, part)
	end
	table.clear(shield.parts)
end

local function dressIn(shield: Shield, class: string)
	give(shield)
	shield.class = class
	shield.plates = SHAPES[class] or SHAPES.InfernoBrawler
	for i, plate in shield.plates do
		local part = take()
		part.Material = if plate.edge then Enum.Material.Neon else Enum.Material.ForceField
		shield.parts[i] = part
	end
end

local function drop(character: Model)
	local shield = shields[character]
	if shield then
		give(shield)
		shields[character] = nil
	end
end

local function isUp(character: Model, shield: Shield, now: number): boolean
	return character:GetAttribute("CombatState") == "Blocking"
		or now - shield.pressedAt < GRACE and character:GetAttribute("CombatState") == "Idle"
end

local function draw(character: Model, shield: Shield, root: BasePart)
	local mine = character == Players.LocalPlayer.Character
	local tint = FxTint.forCharacter(character)
	local solid = if mine then 1 else math.max(LEAST, Clarity.enemyVfx)
	if mine then
		local camera = workspace.CurrentCamera
		local head = character:FindFirstChild("Head")
		if
			camera
			and head
			and head:IsA("BasePart")
			and (camera.CFrame.Position - head.Position).Magnitude < 1.5
		then
			solid = 1 - OWN_EYES
		end
	end
	local size = 0.7 + 0.3 * shield.shown
	local at = root.CFrame * CFrame.new(0, 0.35, -REACH)
	for i, plate in shield.plates do
		local part = shield.parts[i]
		local offset, turn, wide = plate.at, plate.turn, plate.size
		part.Size = Vector3.new(wide[1] * size, wide[2] * size, wide[3])
		part.Color = if plate.edge then tint.core else tint.glow
		part.Transparency = 1 - (1 - (if plate.edge then EDGE else PANE)) * solid * shield.shown
		part.CFrame = at
			* CFrame.new(offset[1] * size, offset[2] * size, offset[3])
			* CFrame.Angles(math.rad(turn[1]), math.rad(turn[2]), math.rad(turn[3]))
	end
end

local function step(dt: number)
	local now = os.clock()
	for character, shield in shields do
		local root = if character.Parent then character:FindFirstChild("HumanoidRootPart") else nil
		if
			root == nil
			or character:GetAttribute("RagdollSeq") ~= nil
			or not root:IsA("BasePart")
		then
			drop(character) -- there is nobody left to hold it
			continue
		end
		local up = isUp(character, shield, now)
		shield.shown = math.clamp(shield.shown + dt * (if up then RISE else -FALL), 0, 1)
		if not up and shield.shown <= 0 then
			drop(character)
			continue
		end
		local class = OwnerLook.classOf(character) or "InfernoBrawler"
		if class ~= shield.class then
			dressIn(shield, class)
		end
		draw(character, shield, root)
		-- a player's arms are Animation/RemoteAnimator's; a dummy has nobody else
		if
			up
			and Players:GetPlayerFromCharacter(character) == nil
			and not RemotePoser.isPlaying(character)
		then
			RemotePoser.play(character, "Block", HOLD_SECONDS)
		end
	end
	if next(shields) == nil and stepping then
		stepping:Disconnect()
		stepping = nil
	end
end

local function raise(character: Model, pressedAt: number)
	local shield = shields[character]
	if shield == nil then
		local made: Shield = {
			class = "",
			parts = {},
			plates = {},
			shown = 0,
			pressedAt = pressedAt,
		}
		shields[character] = made
	else
		shield.pressedAt = math.max(shield.pressedAt, pressedAt)
	end
	if stepping == nil then
		stepping = RunService.Heartbeat:Connect(step)
	end
end

-- The local fighter pressed: up now, and staying up only if the server agrees.
function GuardShield.press(character: Model)
	raise(character, os.clock())
end

-- Follow one body for as long as it exists: the connection is on it and goes with it.
function GuardShield.watch(character: Model)
	local function look()
		if character:GetAttribute("CombatState") == "Blocking" then
			raise(character, -math.huge)
		elseif shields[character] and Players:GetPlayerFromCharacter(character) == nil then
			RemotePoser.stop(character)
		end
	end
	character:GetAttributeChangedSignal("CombatState"):Connect(look)
	look()
end

function GuardShield.isUp(character: Model): boolean
	local shield = shields[character]
	return shield ~= nil and shield.shown > 0
end

-- Shields drawn now, and the plates that exist for them.
function GuardShield.counts(): (number, number)
	local n, plates = 0, #spare
	for _, shield in shields do
		n += 1
		plates += #shield.parts
	end
	return n, plates
end

function GuardShield.clearAll()
	if stepping then
		stepping:Disconnect()
		stepping = nil
	end
	table.clear(shields)
	table.clear(spare)
	if folder then
		folder:Destroy()
		folder = nil
	end
end

return GuardShield
